class_name CloseControl
extends RefCounted
## Close control (Stage 1): slow dribbling, at a stick pace from SLOWEST up to
## ENTER_SPEED, with the footwork of a football mocap clip (Rohr Dribble 03) in
## place of the run cycle. Pure logic, like the rest of the dribble.
##
## The simulation stays in charge: the player moves as the stick says, the ball
## rolls under BallPhysics, and a touch is a kick like any other. What the clip
## gives is the timing and the place of the touches: its contact frames are the
## touches. Each touch plays the ball to where the clip's next contact will be
## (ahead of and beside the player, where that foot meets the ball in the clip)
## at the moment it gets there. The clip runs from contact to contact in
## segments, each played faster or slower (within WARP_MIN..WARP_MAX) so its
## steps keep pace with the player. After a segment the next one starts on the
## foot that has just played the ball: the clip's own next segment if its pace
## suits, else the one whose pace is closest (a cut, which the animation
## cross-fades). Coming back by a cut, the next cut goes on back to the start of
## the section when its pace suits, so the loop plays the whole section, not
## just its last two touches.
##
## Only the clip's moving section is used (1.30-2.75 s, four pushes): before it
## the actor taps the ball standing, after it they slow down and straighten up
## to end the take, and neither looks like dribbling on the move.
##
## The contacts come from the clip's foot motion, since the mocap has no ball:
## late in each swing, as the foot comes down and slows through the ball. A ball
## rolled the game's way between them stays ahead of the feet, and no foot
## passes through it.

## F3: false = the regular run-cycle dribble at every pace.
static var enabled := true

const CLIP_PATH := "res://assets/animations/rohr_soccer/03_Dribble_03.fbx"
const CLIP := &"d03"
## Stick pace (m/s) at or below which close control takes over, at the next
## touch; above EXIT_SPEED it hands back to the regular dribble.
const ENTER_SPEED := 2.0
const EXIT_SPEED := 2.4
## Nor below this stick pace (m/s; it hands back below SLOWEST_EXIT): slower
## than WARP_MAX can stretch the section's slowest segment, the clip's steps
## would outrun the player and the feet would slide. The regular dribble walks
## the ball slower than that.
const SLOWEST := 0.65
const SLOWEST_EXIT := 0.5
## A segment plays between this fraction and this multiple of its own length.
const WARP_MIN := 0.8
const WARP_MAX := 1.3
## At a contact, the ball must be this close to where the clip's foot meets it
## (m), or close control lets the regular dribble take over.
const MISS := 0.35
## Preference for the clip's own next segment over a cut (in log pace ratio:
## about 30% slower or faster still follows on).
const FOLLOW_BIAS := 0.25
## Coming back by a cut, a segment within this of the stick's pace (log pace
## ratio: about 43% either way) suits as the place to go back to (see follow).
const SUITS := 0.36

## The contacts of the clip's moving section, in order: [clip time (s), foot
## (GaitClock.Foot), ball centre ahead of the player (m), and to their right
## (m)], in the clip played in place (InPlaceClip). (Not used: taps on the spot
## at 0.58 s and 0.82 s, and the take ending after 2.75 s.)
const CONTACTS := [
	[1.30, GaitClock.Foot.RIGHT, 0.511, -0.408],  # moving off
	[1.93, GaitClock.Foot.LEFT, 0.562, -0.379],
	[2.31, GaitClock.Foot.RIGHT, 0.688, -0.048],
	[2.75, GaitClock.Foot.LEFT, 0.581, -0.075],
]
## How far the clip's root travels from each contact to the next (m).
const TRAVEL := [0.52, 0.44, 0.67]

static var _available := -1

var active := false
## The segment runs from CONTACTS[seg] to CONTACTS[seg + 1].
var seg := 0
var elapsed := 0.0  ## s since its first contact
var length := 0.0  ## s it lasts as played
## Counts the segments that do not follow on in the clip from the one before
## (the animation cross-fades into those).
var cut := 0
## Where the last touch sent the ball, to meet the next contact (world).
var target := Vector3.ZERO
## CONTACTS index of the contact the last touch was drawn with: after a cut, the
## old segment's end (still on show while the cut cross-fades), not seg.
var touched := 0
## The segment playing was reached by a cut.
var cut_in := false


## The clip is in the project (the Rohr pack is not redistributed).
static func available() -> bool:
	if _available < 0:
		_available = 1 if ResourceLoader.exists(CLIP_PATH) else 0
	return _available == 1


## The first segment, from a touch by `foot` at stick pace `speed`.
func start(foot: int, speed: float) -> void:
	active = true
	cut += 1
	cut_in = false
	_begin(_pick(foot, speed, -1), speed)
	touched = seg


## The segment has reached its last contact: the next one, from that foot. Time
## past the contact carries over. Coming back by a cut, it goes on back to the
## earliest segment from that foot whose pace suits, so that the loop runs
## through the whole section rather than round its last two touches.
func follow(speed: float) -> void:
	var over := maxf(elapsed - length, 0.0)
	touched = seg + 1
	var next := _pick(end_foot(), speed, seg + 1)
	if cut_in:
		var back := _earliest(end_foot(), speed)
		if back >= 0:
			next = back
	cut_in = next != seg + 1
	if cut_in:
		cut += 1
	_begin(next, speed)
	elapsed = over


## One tick. True when the segment reaches its last contact.
func advance(dt: float) -> bool:
	elapsed += dt
	return elapsed >= length


func end_foot() -> int:
	return CONTACTS[seg + 1][1]


## The ball's centre at the segment's last contact, relative to the player:
## (ahead, right), m.
func end_offset() -> Vector2:
	return Vector2(CONTACTS[seg + 1][2], CONTACTS[seg + 1][3])


## The same at its first contact (the touch that started it).
func start_offset() -> Vector2:
	return Vector2(CONTACTS[seg][2], CONTACTS[seg][3])


## The same for the contact the last touch was drawn with (see touched).
func touched_offset() -> Vector2:
	return Vector2(CONTACTS[touched][2], CONTACTS[touched][3])


func remaining() -> float:
	return maxf(length - elapsed, 0.0)


## Where the clip is (s), `back` s before the current tick.
func clip_time(back := 0.0) -> float:
	var t0: float = CONTACTS[seg][0]
	var t1: float = CONTACTS[seg + 1][0]
	return t0 + (t1 - t0) * clampf((elapsed - back) / maxf(length, 0.01), 0.0, 1.0)


## Clip seconds per second of play in this segment.
func rate() -> float:
	return duration(seg) / maxf(length, 0.01)


static func duration(s: int) -> float:
	return CONTACTS[s + 1][0] - CONTACTS[s][0]


static func pace(s: int) -> float:
	return TRAVEL[s] / duration(s)


func _begin(s: int, speed: float) -> void:
	seg = s
	elapsed = 0.0
	length = duration(s) * clampf(pace(s) / maxf(speed, 0.05), WARP_MIN, WARP_MAX)


## A segment that starts on `foot`: `after` (the clip's own next, -1 for none)
## if its pace suits `speed`, else the one with the closest pace.
func _pick(foot: int, speed: float, after: int) -> int:
	var best := -1
	var best_err := INF
	for s in CONTACTS.size() - 1:
		if CONTACTS[s][1] != foot:
			continue
		var err := absf(log(maxf(speed, 0.1) / pace(s)))
		if s == after:
			err -= FOLLOW_BIAS
		if err < best_err:
			best_err = err
			best = s
	return best


## The first segment that starts on `foot` with a pace that SUITS `speed`; -1
## if none does.
func _earliest(foot: int, speed: float) -> int:
	for s in CONTACTS.size() - 1:
		if CONTACTS[s][1] == foot and absf(log(maxf(speed, 0.1) / pace(s))) <= SUITS:
			return s
	return -1
