class_name GaitClock
extends RefCounted
## The running rhythm, kept by the simulation: where each foot is in its stride.
## Dribble touches are timed by it, and the rigged character plays its run cycle
## at this phase, so the foot that touches the ball is the one that reaches it.
##
## phase counts cycles (0..1). Every moving clip starts on the left foot: the left
## foot lands at phase 0 and the right at 0.5. Cadence is ground speed over
## stride, with the stride blended by posture exactly as the animation blends its
## clips, so the planted foot keeps pace with the ground.

enum Foot { LEFT, RIGHT }

## Walk, jog and sprint cycles: the speed each sits at in the animation blend
## (m/s; jog and sprint are the game's jog and sprint speeds) and the metres
## travelled per cycle with no foot slip, measured on the character.
const WALK_SPEED := 1.02
const JOG_SPEED := 5.2
const SPRINT_SPEED := 8.2
const WALK_STRIDE := 1.36
const JOG_STRIDE := 5.74
const SPRINT_STRIDE := 6.14
## The same for GASP's run and sprint (movement Phase 2, see GaspClip).
const GASP_JOG_STRIDE := 3.308
const GASP_SPRINT_STRIDE := 3.715
## Phase at which each foot meets the ball (left, right): the end of its swing,
## just before it lands.
const CONTACT_PHASE: Array[float] = [0.99, 0.49]
## Where the ball's centre is at that moment, ahead of the body (m), in the walk,
## jog and sprint cycles: the swing foot's reach with its toe pointed at the ball.
const CONTACT_WALK := 0.48
const CONTACT_JOG := 0.68
const CONTACT_SPRINT := 0.56
## The same for GASP's run and sprint, whose feet land under the body rather
## than out in front of it.
const GASP_CONTACT_JOG := 0.38
const GASP_CONTACT_SPRINT := 0.40
## Which run and sprint the rigged character plays: GASP's (true, when they are
## in the project) or UAL's jog and sprint, the fallback (false). F4 switches.
## The walk is UAL's either way.
static var gasp := GaspClip.available()
## How far the posture lags behind ground speed (s), as in the animation.
const SMOOTHING := 0.12

var phase := 0.0
var prev_phase := 0.0  ## phase one tick earlier, to draw frames between ticks
## Blend position (m/s): smoothed ground speed, held to the jog clip while jogging.
var posture := 0.0
## Timing adjustment (1 = natural cadence). The dribble nudges it so that a foot
## comes through just as the ball arrives.
var rate_scale := 1.0
## The gait is a jog: its fastest posture is the jog clip, however fast it runs.
var jog_only := true


## One tick. Returns the foot that passed its contact phase during it, or -1.
func advance(speed: float, jog: bool, dt: float) -> int:
	jog_only = jog
	posture = next_posture(posture, speed, jog_only, dt)
	prev_phase = phase
	var u := phase + cadence(speed, posture) * rate_scale * dt
	var crossed := -1
	for f in 2:
		if floorf(u - CONTACT_PHASE[f]) > floorf(phase - CONTACT_PHASE[f]):
			crossed = f
	phase = fposmod(u, 1.0)
	return crossed


## Puts the rhythm so `foot` comes through after about `seconds`, at `rate`
## cycles per second (by default, setting off from standing). Only where the
## run cycle is not on show yet.
func cue(foot: int, seconds: float, rate := 0.45) -> void:
	phase = fposmod(CONTACT_PHASE[foot] - rate * seconds, 1.0)
	prev_phase = phase


## The phase to draw this frame: between the last two ticks.
func render_phase(fraction: float) -> float:
	var d := fposmod(phase - prev_phase + 0.5, 1.0) - 0.5
	return fposmod(prev_phase + d * fraction, 1.0)


static func next_posture(p: float, speed: float, jog_only: bool, dt: float) -> float:
	var cap := JOG_SPEED if jog_only else SPRINT_SPEED
	return lerpf(p, minf(speed, cap), 1.0 - exp(-dt / SMOOTHING))


## Cycles per second.
static func cadence(speed: float, p: float) -> float:
	return maxf(speed, WALK_SPEED * 0.5) / stride(p)


static func stride(p: float) -> float:
	if gasp:
		return _by_posture(p, WALK_STRIDE, GASP_JOG_STRIDE, GASP_SPRINT_STRIDE)
	return _by_posture(p, WALK_STRIDE, JOG_STRIDE, SPRINT_STRIDE)


static func contact_distance(p: float) -> float:
	if gasp:
		return _by_posture(p, CONTACT_WALK, GASP_CONTACT_JOG, GASP_CONTACT_SPRINT)
	return _by_posture(p, CONTACT_WALK, CONTACT_JOG, CONTACT_SPRINT)


static func _by_posture(p: float, walk: float, jog: float, sprint: float) -> float:
	var x := clampf(p, WALK_SPEED, SPRINT_SPEED)
	if x <= JOG_SPEED:
		return lerpf(walk, jog, (x - WALK_SPEED) / (JOG_SPEED - WALK_SPEED))
	return lerpf(jog, sprint, (x - JOG_SPEED) / (SPRINT_SPEED - JOG_SPEED))
