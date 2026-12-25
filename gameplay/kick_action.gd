class_name KickAction
extends RefCounted
## An action with contact markers (movement Phase 1): a football mocap clip
## whose contact frame is the moment the simulation plays the ball. Pure logic,
## like CloseControl; the character draws it (ActionLayer).
##
## The simulation stays in charge of the ball (M3C). The kick still sets the
## ball's velocity exactly as KickSystem always has. What the clip decides is
## when the foot gets there and what the body does around it: the clip is
## timed so that its contact frame lands on that moment. Before it, the swing
## runs faster or slower (RATE_MIN..RATE_MAX) to arrive just as the ball does.
## After it, the clip plays at its own pace into the follow-through, then
## hands back.
##
## It is played in one of two ways:
## - Standing (ball settled at the feet). The whole body plays the clip: the
##   plant foot comes down beside the ball, the leg swings through and follows
##   through. The clip's short step in moves the player (drive_velocity), so the
##   plant foot stays where it lands. The contact frame is the one where the
##   foot is at the ball once that step is taken.
## - On the run. The pass takes the dribble's next touch, so a foot is at the
##   ball when it comes (the dribble plans that), and that foot kicks. Only the
##   kicking leg and part of the upper body play the clip; the other leg keeps
##   running, for a pass in stride. A real plant at running pace would need a
##   running-pass clip: this one is a standing kick, and its plant foot would
##   slide. The contact frame slides along the swing to where the clip's foot is
##   at the ball's distance (CONTACT_AT).
## Either way, leg IK (ActionLayer) puts the inside of the foot on the ball. The
## clip is a right-foot kick; a left-foot kick plays it mirrored.

## Rohr's side-foot pass. Its tracks only: the clip is loaded by the character.
const CLIP_PATH := "res://assets/animations/rohr_soccer/08_Side_Foot_Kick.fbx"
const CLIP := &"side_foot"
const CLIP_MIRRORED := &"side_foot_left"
const CLIP_FOOT := GaitClock.Foot.RIGHT

## Markers in the clip (s), measured on our character with the clip played in place:
## - STAND_FROM: standing, the clip starts here. The plant (left) foot is in the
##   air coming down (it lands at about 1.26 s), and the kicking leg is back. It
##   is the earliest start that still meets a ball settled at the feet, once the
##   step in has been taken.
## - RUN_FROM: on the run, the earliest start. Before it the kicking foot is still
##   on the ground in the clip, and the body moves too fast to show that.
## - SWING_MIN: the least of the swing (clip s before the contact frame) that is shown.
## - FOLLOW to END: standing, the hand-back, as the follow-through comes down.
##   The actor turns away after END.
const STAND_FROM := 1.20
const RUN_FROM := 1.22
const SWING_MIN := 0.15
const FOLLOW := 1.56
const END := 1.76
## Where a ball meets the inside of the kicking foot, frame by frame through the
## low, fast part of the swing: [clip s, ahead of the body, to its right (m),
## ankle height (m)]. The point is the midfoot plus half the boot's width and the
## ball's radius toward the foot's inside. The foot is lowest and fastest
## (4.6 m/s) at 1.40 s and rising after about 1.43 s.
const CONTACT_AT := [
	[1.375, 0.269, -0.010, 0.120],
	[1.392, 0.344, -0.013, 0.114],
	[1.400, 0.383, -0.015, 0.113],
	[1.408, 0.422, -0.019, 0.115],
	[1.425, 0.499, -0.028, 0.122],
	[1.442, 0.572, -0.037, 0.136],
	[1.458, 0.639, -0.045, 0.155],
]
## The clip's own travel, from its in-place root path (InPlaceClip): [clip s, m
## forward, m to the left (of the right-foot kick)], from an arbitrary zero, in
## the heading at STAND_FROM. The step in, drifting a little to the left, then
## still from about 1.67 s.
const TRAVEL := [[1.06, 0.0, 0.0], [1.13, 0.056, -0.003], [1.20, 0.113, -0.003],
	[1.27, 0.167, 0.0], [1.33, 0.209, 0.005], [1.40, 0.252, 0.010], [1.47, 0.286, 0.016],
	[1.53, 0.307, 0.020], [1.60, 0.323, 0.023], [1.67, 0.330, 0.024], [1.80, 0.330, 0.024]]
## The inside of the foot meets the ball at about this ankle height (m).
const ANKLE_AT_BALL := 0.11

## Clip pace before the contact (multiples of its own).
const RATE_MIN := 0.8
const RATE_MAX := 1.6
## The least time to the contact an action starts with (s). The dribble's next
## touch any sooner is played as a touch, and the kick takes the one after.
const MIN_LEAD := 0.1
## On the run, the kick reaches this much (m) further for the ball than a
## dribble touch would: the leg stretches and the hips come forward into it.
const STRETCH := 0.2
## Blend in (s). On the run after the contact, the kicking leg hands back to the
## run in RUN_LEG_OUT so it lands for the next stride, and the upper body
## (RUN_UPPER of the clip at most) in RUN_UPPER_OUT.
const BLEND_IN := 0.08
const RUN_LEG_OUT := 0.14
const RUN_UPPER := 0.6
const RUN_UPPER_OUT := 0.3
## Standing below this speed (m/s), with the ball settled.
const STAND_SPEED := 0.5
## A released pass waits this long (s) for its contact, then is dropped
## (PlayerState). That covers a sprint knock (about 1.5 s to the next touch).
const WAIT := 1.6
## Standing, after the contact: pushing the stick hands back over this (s).
const STICK_OUT := 0.15
## Cancelled (ball lost, out of play, no contact in time): fades over this (s).
const CANCEL_OUT := 0.15

static var _available := -1

var active := false
var standing := false
var foot := CLIP_FOOT
## The clip's contact frame for this kick (s).
var contact_time := 1.40
## Where the clip is (s), and how fast it runs (clip s per s).
var clip_time := 0.0
var rate := 1.0
## s until the contact; 0 once played.
var eta := INF
var contacted := false
## s since the contact.
var since := 0.0
## Weights this tick: whole body (standing), kicking leg, upper body (on the run).
var full := 0.0
var leg := 0.0
var upper := 0.0
## Standing, after the contact: the stick took over.
var released := false
## For the foot IK (world): the ball's centre at the contact, the body there and
## its facing. Predicted before the contact, as played after it.
var ball_at := Vector3.ZERO
var body_at := Vector3.ZERO
var facing_at := Vector3.FORWARD
## Read-out: "waiting", "swing", "follow-through", "cancelled".
var phase := ""

var _shown := -1.0  ## s on show; < 0: not yet (on the run, too early to start)
var _rate_n := 1.0  ## the swing's pace, set as it starts
var _cancel := -1.0  ## >= 0: fading out, this far
var _released_for := 0.0  ## s since the stick took over


## The clip is in the project (the Rohr pack is not redistributed).
static func available() -> bool:
	if _available < 0:
		_available = 1 if ResourceLoader.exists(CLIP_PATH) else 0
	return _available == 1


## Standing: the ball (centre at ball_pos) lies still at the feet. The clip runs
## at its own pace from STAND_FROM, and contact comes where its foot is at the
## ball after the step in.
func start_standing(kick_foot: int, body_pos: Vector3, facing: Vector3, ball_pos: Vector3) -> void:
	_begin(kick_foot, true)
	var ahead := _flat(ball_pos - body_pos).dot(facing)
	contact_time = _contact_for(ahead, true)
	clip_time = STAND_FROM
	_rate_n = 1.0
	rate = 1.0
	_shown = 0.0
	eta = contact_time - STAND_FROM
	ball_at = Vector3(ball_pos.x, 0.0, ball_pos.z)
	body_at = body_pos + _moved(facing, _travel(contact_time) - _travel(STAND_FROM))
	facing_at = facing


## On the run: the dribble's next touch, by kick_foot in eta_s s, has the ball's
## centre `ahead` m in front of the body.
func start_run(kick_foot: int, eta_s: float, ahead: float) -> void:
	_begin(kick_foot, false)
	contact_time = _contact_for(ahead, false)
	eta = eta_s


## On the run, before the contact: the touch the dribble now expects (it can
## shift a little as the stride is nudged). Before the swing is on show the foot
## and the contact frame can still change.
func track(kick_foot: int, eta_s: float, ahead: float, ball_pos: Vector3, body_pos: Vector3,
		facing: Vector3) -> void:
	if contacted:
		return
	if _shown < 0.0:
		foot = kick_foot
		contact_time = _contact_for(ahead, false)
	eta = eta_s
	ball_at = Vector3(ball_pos.x, 0.0, ball_pos.z)
	body_at = body_pos
	facing_at = facing


## The foot has reached the ball and the kick has played it: the clip is at its
## contact frame.
func contact(ball_pos: Vector3, body_pos: Vector3, facing: Vector3) -> void:
	contacted = true
	eta = 0.0
	since = 0.0
	clip_time = contact_time
	_shown = maxf(_shown, BLEND_IN)
	ball_at = Vector3(ball_pos.x, 0.0, ball_pos.z)
	body_at = body_pos
	facing_at = facing


## No contact after all: the clip fades out.
func cancel() -> void:
	if active and _cancel < 0.0:
		_cancel = 0.0


## Standing, after the contact: the stick takes the player back.
func release() -> void:
	if standing and contacted:
		released = true


## One tick, after the contact (if any) is known. False once finished.
func advance(dt: float) -> bool:
	if not active:
		return false
	if not contacted and standing:
		eta -= dt
	if _cancel >= 0.0:
		_cancel += dt
		if _cancel >= CANCEL_OUT:
			active = false
			return false
	if contacted:
		since += dt
		rate = 1.0
		clip_time = minf(clip_time + dt, END)
		if released:
			_released_for += dt
	elif _shown < 0.0:
		# On the run: start once the swing can reach the contact from RUN_FROM.
		if eta <= (contact_time - RUN_FROM) / RATE_MIN:
			var start := clampf(contact_time - eta, RUN_FROM, contact_time - SWING_MIN)
			_rate_n = clampf((contact_time - start) / maxf(eta, 0.001), RATE_MIN, RATE_MAX)
			clip_time = contact_time - eta * _rate_n
			_shown = 0.0
	else:
		# Before the contact: the clip follows the time left to it. It never runs
		# back (if the touch moves later it holds), and it stops at the contact
		# frame until the foot is really there.
		clip_time = clampf(contact_time - maxf(eta, 0.0) * _rate_n, clip_time, contact_time)
		rate = _rate_n
	if _shown >= 0.0:
		_shown += dt
	_weights()
	if contacted:
		if standing and (clip_time >= END or (released and _released_for >= STICK_OUT)):
			active = false
		elif not standing and since >= RUN_UPPER_OUT:
			active = false
	return active


## The swing is on show (on the run: its start has been reached).
func shown() -> bool:
	return active and _shown >= 0.0


## Standing: the clip's travel moves the player, until the stick takes over.
func drives_body() -> bool:
	return active and standing and not released and _cancel < 0.0


## Standing, until the contact: the stick waits (the pass is on its way).
func holds_stick() -> bool:
	return active and standing and not contacted and _cancel < 0.0


## Standing: the body's velocity that keeps the plant foot where it landed.
func drive_velocity(facing: Vector3) -> Vector3:
	var h := 1.0 / 60.0
	var v := (_travel(clip_time + h) - _travel(clip_time)) / h * rate
	return _moved(facing, Vector2(maxf(v.x, 0.0), v.y))


func clip_name() -> StringName:
	return CLIP if foot == CLIP_FOOT else CLIP_MIRRORED


## Where the clip is `back` s before this tick, for drawing between ticks.
func drawn_time(back: float) -> float:
	return maxf(clip_time - rate * back, 0.0)


## The ball's centre at the contact frame relative to the body: (ahead, right,
## ankle height there), for this kick's foot (mirrored for the left).
func contact_point() -> Vector3:
	var c := _contact_row(contact_time)
	return Vector3(c.x, c.y * (1.0 if foot == CLIP_FOOT else -1.0), c.z)


## How far the foot IK moves the kicking foot onto the ball (0..1): in over the
## last IK_IN s before the contact, out over IK_OUT s after it.
func ik_weight(back := 0.0) -> float:
	const IK_IN := 0.12
	const IK_OUT := 0.12
	if not active:
		return 0.0
	if not contacted:
		return 1.0 - smoothstep(0.0, IK_IN, eta + back)
	return 1.0 - smoothstep(0.0, IK_OUT, maxf(since - back, 0.0))


func _begin(kick_foot: int, stand: bool) -> void:
	active = true
	standing = stand
	foot = kick_foot
	contacted = false
	released = false
	_released_for = 0.0
	since = 0.0
	_shown = -1.0
	_cancel = -1.0
	full = 0.0
	leg = 0.0
	upper = 0.0
	rate = 1.0


func _weights() -> void:
	var w_in := smoothstep(0.0, BLEND_IN, _shown) if _shown >= 0.0 else 0.0
	var w_out := 1.0 - smoothstep(0.0, CANCEL_OUT, _cancel) if _cancel >= 0.0 else 1.0
	if standing:
		var w := w_in * w_out * (1.0 - smoothstep(FOLLOW, END, clip_time))
		if released:
			w *= 1.0 - smoothstep(0.0, STICK_OUT, _released_for)
		full = w
		leg = 0.0
		upper = 0.0
	else:
		full = 0.0
		leg = w_in * w_out * (1.0 - smoothstep(0.0, RUN_LEG_OUT, since))
		upper = RUN_UPPER * w_in * w_out * (1.0 - smoothstep(0.0, RUN_UPPER_OUT, since))
	if _cancel >= 0.0:
		phase = "cancelled"
	elif contacted:
		phase = "follow-through"
	elif _shown < 0.0:
		phase = "waiting"
	else:
		phase = "swing"


## The contact frame whose foot is at a ball `ahead` m in front of the body.
## Standing, the step in brings the body closer meanwhile (from STAND_FROM).
func _contact_for(ahead: float, stand: bool) -> float:
	var best: float = CONTACT_AT[0][0]
	for i in CONTACT_AT.size() - 1:
		var t0: float = CONTACT_AT[i][0]
		var t1: float = CONTACT_AT[i + 1][0]
		var f0: float = CONTACT_AT[i][1]
		var f1: float = CONTACT_AT[i + 1][1]
		if stand:
			f0 += _travel(t0).x - _travel(STAND_FROM).x
			f1 += _travel(t1).x - _travel(STAND_FROM).x
		if ahead <= f0:
			return best if i > 0 else t0
		if ahead <= f1:
			return lerpf(t0, t1, (ahead - f0) / maxf(f1 - f0, 0.001))
		best = t1
	return best


static func _contact_row(t: float) -> Vector3:
	var last: Array = CONTACT_AT[CONTACT_AT.size() - 1]
	if t <= CONTACT_AT[0][0]:
		return Vector3(CONTACT_AT[0][1], CONTACT_AT[0][2], CONTACT_AT[0][3])
	for i in CONTACT_AT.size() - 1:
		var a: Array = CONTACT_AT[i]
		var b: Array = CONTACT_AT[i + 1]
		if t <= b[0]:
			var w := (t - float(a[0])) / (float(b[0]) - float(a[0]))
			return Vector3(lerpf(a[1], b[1], w), lerpf(a[2], b[2], w), lerpf(a[3], b[3], w))
	return Vector3(last[1], last[2], last[3])


## The clip's travel at t: (forward, to the left), for the right-foot kick.
static func _travel(t: float) -> Vector2:
	var last: Array = TRAVEL[TRAVEL.size() - 1]
	if t <= TRAVEL[0][0]:
		return Vector2(TRAVEL[0][1], TRAVEL[0][2])
	for i in TRAVEL.size() - 1:
		var a: Array = TRAVEL[i]
		var b: Array = TRAVEL[i + 1]
		if t <= b[0]:
			var w := (t - float(a[0])) / (float(b[0]) - float(a[0]))
			return Vector2(lerpf(a[1], b[1], w), lerpf(a[2], b[2], w))
	return Vector2(last[1], last[2])


## A travel (forward, to the left of this kick's clip) in the world, for `facing`.
## The left-foot kick is mirrored: its drift is to the right.
func _moved(facing: Vector3, d: Vector2) -> Vector3:
	var side := 1.0 if foot == CLIP_FOOT else -1.0
	return facing * d.x + Vector3.UP.cross(facing) * d.y * side


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
