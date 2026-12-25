class_name DragAction
extends RefCounted
## The sole drag-back (movement Stage A1): at walking pace or slower, with the
## ball at the feet, the stick pulled back. The foot reaches over the ball, its
## sole comes down on top and rolls it back past the planted foot, and the
## player turns after it on the spot to run onto it. Pure logic, like
## KickAction; the character draws it (ActionLayer) from one football clip
## made of two captures (DragClip: Rohr's D02 drag, then GASP's standing
## 180-degree turn).
##
## The simulation stays in charge of the ball (M3C), and plays it at the clip's
## markers (DribbleController):
## - SOLE_ON: the sole lands on top of the ball and stops it. The ball must be
##   where the sole meets it, else the drag is called off.
## - PULL: the sole rolls it back at PULL_SPEED, a little off straight back
##   toward the dragging foot's side (PULL_OUT), so it rolls clear of both feet
##   through the turn (measured on the clip at the paces below).
## What the clip decides is where the body is and how it turns:
## - Before SOLE_ON the player steps in, so that the ball is SOLE_AHEAD in front
##   and SOLE_SIDE to the dragging foot's side as the sole lands. The weight goes
##   onto the support foot; its step is the clip's, the body moved to fit
##   (ActionLayer holds a planted foot where it was put down).
## - From SOLE_ON the clip moves and turns the player (TRAVEL, YAW), so the
##   planted feet stay planted. Its turn is scaled to end on the stick at
##   TURN_TO.
## - At HAND, before that, the player is turned to face the rolling ball (about
##   20 degrees short of the stick): the dribble takes the ball back and runs on
##   to it, the clip blending out by END. The swing of the dragging foot round
##   the support foot becomes the first running step, so the body sets off while
##   the ball is still close instead of standing to finish the turn.
## The clip is the right foot's drag, turning right; the left foot's plays it
## mirrored, turning left.

## HOOK: the hook turn's contact (HookAction).
enum Event { NONE, SOLE_ON, PULL, HAND, HOOK }

const CLIP := &"drag"
const CLIP_MIRRORED := &"drag_left"
const CLIP_FOOT := GaitClock.Foot.RIGHT

## Markers in the clip (s), measured on our character (DragClip, played in place).
## SOLE_ON: the sole is down on the ball's top, toe up 18 degrees. PULL: it rolls
## the ball back. TURN_FROM: the dragging foot is down again and the turn begins.
## TURN_TO: that foot lands after stepping round; the turn is scaled to end on
## the stick here. HAND: the player faces the rolling ball, the support foot is
## planted and the other swings through, so the dribble takes over and that swing
## becomes the first running step. END: blended out.
const SOLE_ON := 0.40
const PULL := 0.45
const TURN_FROM := 0.80
const TURN_TO := 1.40
const HAND := 1.20
const END := 1.40

## Pace (multiples of the clip's own). Up to SOLE_ON: set as the drag starts,
## for the step in that asks least of the body (REACH_RATE_MIN..MAX, the clip's
## own pace preferred). Then DRAG_RATE; from TURN_FROM, TURN_RATE: the captured
## turn is unhurried, and a footballer turning after the ball goes quicker.
## Each change eases over RATE_EASE clip s.
const REACH_RATE_MIN := 0.9
const REACH_RATE_MAX := 1.6
const DRAG_RATE := 1.0
const TURN_RATE := 1.4
const RATE_EASE := 0.06

## The ball's centre relative to the body as the sole lands (m): ahead, and to
## the dragging foot's side.
const SOLE_AHEAD := 0.44
const SOLE_SIDE := 0.25
## The pull (m/s), and its angle off straight back toward the dragging foot's
## side (rad): PULL_OUT (15 deg) for a full turn, up to PULL_OUT_MAX (40 deg) for
## a MIN_TURN one, so the ball rolls more nearly where the player turns to.
const PULL_SPEED := 2.6
const PULL_OUT := 0.262
const PULL_OUT_MAX := 0.698

## Played at MAX_SPEED (m/s) or slower, for a stick MIN_TURN (deg) or more off
## the facing. Within NEAR_BACK (deg) of straight back, the dragging foot is the
## one on the ball's side (else the stick's side, which it turns to).
const MAX_SPEED := 2.4
const MIN_TURN := 135.0
const NEAR_BACK := 170.0
## The step in accelerates the body by at most ACCEL_MAX (m/s²). Its pace is the
## one nearest REACH_RATE_PREF that asks no more than ACCEL_EASY, else the one that
## asks least.
const ACCEL_MAX := 14.0
const ACCEL_EASY := 10.0
const REACH_RATE_PREF := 1.1
## At SOLE_ON the ball's centre must be within this (m) of where the sole meets it.
const MISS := 0.22
## Blend in (s) and out when called off (s).
const BLEND_IN := 0.1
const CANCEL_OUT := 0.15
## The sole IK (ActionLayer) holds the dragging foot on the ball's top: in from
## IK_FROM to SOLE_ON, out from IK_OFF to IK_GONE (clip s).
const IK_FROM := 0.28
const IK_OFF := 0.50
const IK_GONE := 0.60

## The clip's travel, from its in-place root path (InPlaceClip): [clip s, m
## forward, m to the left], in the heading at 0, for the right foot's drag.
## The body drifts toward the ball as the sole lands and pulls, then barely moves
## through the turn.
const TRAVEL := [[0.00, 0.000, 0.000], [0.05, 0.007, -0.005], [0.10, 0.014, -0.011],
	[0.15, 0.020, -0.019], [0.20, 0.027, -0.027], [0.25, 0.033, -0.036], [0.30, 0.037, -0.046],
	[0.35, 0.040, -0.057], [0.40, 0.041, -0.070], [0.45, 0.039, -0.084], [0.50, 0.034, -0.100],
	[0.55, 0.027, -0.117], [0.60, 0.018, -0.135], [0.65, 0.007, -0.155], [0.70, -0.005, -0.175],
	[0.75, -0.016, -0.195], [0.80, -0.026, -0.214], [0.85, -0.032, -0.231], [0.90, -0.036, -0.246],
	[0.95, -0.036, -0.259], [1.00, -0.034, -0.269], [1.05, -0.029, -0.277], [1.10, -0.022, -0.282],
	[1.15, -0.015, -0.285], [1.20, -0.008, -0.286], [1.25, -0.001, -0.285], [1.30, 0.005, -0.282],
	[1.35, 0.011, -0.277], [1.40, 0.016, -0.272], [1.45, 0.020, -0.265], [1.50, 0.023, -0.258],
	[1.55, 0.026, -0.251], [1.60, 0.029, -0.245], [1.65, 0.032, -0.240], [1.70, 0.033, -0.235]]
## The clip's turn: [clip s, deg to the left] (the right foot's drag turns right).
const YAW := [[0.00, 0.0], [0.05, 0.3], [0.10, 0.6], [0.15, 1.0], [0.20, 1.5], [0.25, 1.9],
	[0.30, 2.2], [0.35, 2.3], [0.40, 1.9], [0.45, 0.9], [0.50, -1.2], [0.55, -4.5], [0.60, -9.3],
	[0.65, -15.9], [0.70, -24.2], [0.75, -34.2], [0.80, -45.6], [0.85, -58.1], [0.90, -71.2],
	[0.95, -84.5], [1.00, -97.5], [1.05, -109.8], [1.10, -121.1], [1.15, -131.2], [1.20, -139.9],
	[1.25, -147.4], [1.30, -153.5], [1.35, -158.5], [1.40, -162.6], [1.45, -165.7], [1.50, -168.1],
	[1.55, -169.9], [1.60, -171.2], [1.65, -172.0], [1.70, -172.5]]

## false: the drag-back is off and a sharp turn is the dribble's effort touch (F5).
static var enabled := true
static var _available := -1

var active := false
var foot := CLIP_FOOT
## Where the clip is (s), and how fast it runs (clip s per s).
var clip_time := 0.0
var rate := 1.0
## The clip's weight over the rest of the character this tick.
var full := 0.0
## From HAND: the dribble has the ball again; the clip is blending out.
var handed_back := false
## The body's facing this tick (see drive).
var facing := Vector3.FORWARD
## Read-out: "step in", "sole on", "pull", "turn", "hand-back", "called off".
var phase := ""

var _side := 1.0  ## +1: the right foot's drag (turning right); -1: the left's
var _facing0 := Vector3.FORWARD  ## the facing at the start, and its right
var _right0 := Vector3.RIGHT
var _k := 1.0  ## the clip's turn scaled to end on the stick
var _out := PULL_OUT
var _reach_rate := 1.0
var _shown := 0.0  ## s since the start
var _cancel := -1.0  ## >= 0: fading out, this far


## The clip's two captures are in the project.
static func available() -> bool:
	if _available < 0:
		_available = 1 if DragClip.available() else 0
	return _available == 1


## Starts the drag-back if it can be played: the stick (world XZ) pulled
## MIN_TURN or more off the facing, the body (position, velocity) at MAX_SPEED or
## slower, and the ball (centre, velocity) where the body can step in to it
## before the sole comes down. False if not.
func plan(pos: Vector3, vel: Vector3, body_facing: Vector3, stick: Vector3,
		ball_pos: Vector3, ball_vel: Vector3) -> bool:
	if active or not (enabled and available()):
		return false
	var f := _flat(body_facing).normalized()
	var s := _flat(stick)
	if s.length_squared() < 0.0001 or f == Vector3.ZERO or _flat(vel).length() > MAX_SPEED:
		return false
	var signed := f.signed_angle_to(s, Vector3.UP)  # + to the left
	if absf(signed) < deg_to_rad(MIN_TURN):
		return false
	var right := f.cross(Vector3.UP)
	var turn_right := signed < 0.0
	if absf(signed) > deg_to_rad(NEAR_BACK):
		turn_right = _flat(ball_pos - pos).dot(right) >= -0.03
	var side := 1.0 if turn_right else -1.0
	# The turn, measured the way it goes, ends on the stick.
	var turn := -signed if turn_right else signed
	if turn < 0.0:
		turn += TAU
	_side = side
	_facing0 = f
	_right0 = right
	# The pace of the step in: nearest the preferred one that comes easily, else
	# the one that asks least of the body.
	var best_easy := INF
	var best_rate := -1.0
	var least := INF
	var least_rate := -1.0
	var r := REACH_RATE_MIN
	while r <= REACH_RATE_MAX + 0.001:
		var a := _step_in_accel(pos, vel, ball_pos, ball_vel, r)
		if a <= ACCEL_EASY and absf(r - REACH_RATE_PREF) < best_easy:
			best_easy = absf(r - REACH_RATE_PREF)
			best_rate = r
		if a <= ACCEL_MAX and a < least:
			least = a
			least_rate = r
		r += 0.05
	if best_rate < 0.0:
		best_rate = least_rate
	if best_rate < 0.0:
		return false
	active = true
	foot = CLIP_FOOT if turn_right else GaitClock.Foot.LEFT
	_k = turn / deg_to_rad(-_yaw_at(TURN_TO))
	var t := clampf((turn - deg_to_rad(MIN_TURN)) / (PI - deg_to_rad(MIN_TURN)), 0.0, 1.0)
	_out = lerpf(PULL_OUT_MAX, PULL_OUT, t)
	_reach_rate = best_rate
	rate = best_rate
	clip_time = 0.0
	_shown = 0.0
	_cancel = -1.0
	handed_back = false
	full = 0.0
	facing = f
	phase = "step in"
	return true


## The body's velocity this tick, before the clip advances (PlayerStep), and
## its facing (facing). Before SOLE_ON: stepping in so the ball (centre,
## velocity) is where the sole lands; after: the clip's own travel and turn.
func drive(pos: Vector3, vel: Vector3, ball_pos: Vector3, ball_vel: Vector3, dt: float) -> Vector3:
	var next := minf(clip_time + _rate_at(clip_time) * dt, END)
	facing = _facing_at(next)
	if clip_time < SOLE_ON:
		# Re-planned every tick (the ball may not roll as forecast): a smooth move
		# that comes to rest on the spot as the sole lands.
		var tau := maxf((SOLE_ON - clip_time) / _reach_rate, dt)
		var d := _flat(_body_for(ball_pos + _rolled(ball_vel, tau)) - pos)
		var v := _flat(vel)
		var a := (d * 6.0 - v * 4.0 * tau) / (tau * tau)
		return v + a.limit_length(ACCEL_MAX) * dt
	return (_travel_world(next) - _travel_world(clip_time)) / dt


## One tick, after the body has moved: the clip advances. Returns the marker
## reached in it (the dribble plays the ball there).
func advance(dt: float) -> Event:
	if not active:
		return Event.NONE
	_shown += dt
	rate = _rate_at(clip_time)
	var was := clip_time
	clip_time = minf(clip_time + rate * dt, END)
	var ev := Event.NONE
	if _cancel >= 0.0:
		_cancel += dt
		if _cancel >= CANCEL_OUT:
			active = false
	elif was < SOLE_ON and clip_time >= SOLE_ON:
		ev = Event.SOLE_ON
	elif was < PULL and clip_time >= PULL:
		ev = Event.PULL
	elif was < HAND and clip_time >= HAND:
		ev = Event.HAND
		handed_back = true
	_weights()
	if clip_time >= END:
		active = false
	return ev


## No drag after all (the ball was not where the sole lands, or was lost): the
## clip fades out and the dribble carries on.
func cancel() -> void:
	if active and _cancel < 0.0:
		_cancel = 0.0
		_weights()


## The drag-back has the player and the ball (from the start to HAND).
func in_control() -> bool:
	return active and not handed_back and _cancel < 0.0


func drives_body() -> bool:
	return in_control()


## Handed back or called off: the clip is on its way out.
func fading() -> bool:
	return active and (handed_back or _cancel >= 0.0)


## Where the ball's centre should be as the sole lands, for the body at `pos` (world, on the ground).
func sole_spot(pos: Vector3) -> Vector3:
	return pos + _facing0 * SOLE_AHEAD + _right0 * SOLE_SIDE * _side


## The ball's velocity as the sole rolls it back.
func pull_velocity() -> Vector3:
	return (-_facing0 * cos(_out) + _right0 * sin(_out) * _side) * PULL_SPEED


func clip_name() -> StringName:
	return CLIP if foot == CLIP_FOOT else CLIP_MIRRORED


## Where the clip is `back` s before this tick, for drawing between ticks.
func drawn_time(back: float) -> float:
	return maxf(clip_time - rate * back, 0.0)


## How far the sole IK holds the dragging foot on the ball's top (0..1), as drawn.
func ik_weight(back := 0.0) -> float:
	if not active or _cancel >= 0.0:
		return 0.0
	var c := drawn_time(back)
	return smoothstep(IK_FROM, SOLE_ON, c) * (1.0 - smoothstep(IK_OFF, IK_GONE, c))


## The clip's travel at c: (forward, to the left), for the right foot's drag.
static func travel(c: float) -> Vector2:
	var row := _row(TRAVEL, c)
	return Vector2(row.x, row.y)


## The clip's turn at c (deg, to the left), for the right foot's drag.
static func _yaw_at(c: float) -> float:
	return _row(YAW, c).x


static func yaw(c: float) -> float:
	return deg_to_rad(_yaw_at(c))


## The body's peak acceleration (m/s²) stepping in from `pos` at `vel` so the
## ball is where the sole lands, with the clip at `r` until SOLE_ON.
func _step_in_accel(pos: Vector3, vel: Vector3, ball_pos: Vector3, ball_vel: Vector3, r: float) -> float:
	var tau := SOLE_ON / r
	var d := _flat(_body_for(ball_pos + _rolled(ball_vel, tau)) - pos)
	var v := _flat(vel)
	var a0 := (d * 6.0 - v * 4.0 * tau) / (tau * tau)
	var a1 := (-d * 6.0 + v * 2.0 * tau) / (tau * tau)
	return maxf(a0.length(), a1.length())


## Where the body must be for the ball's centre at `ball` as the sole lands.
func _body_for(ball: Vector3) -> Vector3:
	return _flat(ball) - _facing0 * SOLE_AHEAD - _right0 * SOLE_SIDE * _side


func _rate_at(c: float) -> float:
	if c < SOLE_ON:
		return _reach_rate
	var r := lerpf(_reach_rate, DRAG_RATE, smoothstep(SOLE_ON, SOLE_ON + RATE_EASE, c))
	return lerpf(r, TURN_RATE, smoothstep(TURN_FROM - RATE_EASE, TURN_FROM, c))


## The clip's facing at c: its turn, scaled to end on the stick, mirrored for the left foot.
func _facing_at(c: float) -> Vector3:
	return _facing0.rotated(Vector3.UP, yaw(c) * _k * _side).normalized()


## The clip's travel at c in the world, from where the drag started.
func _travel_world(c: float) -> Vector3:
	var d := travel(c)
	return _facing0 * d.x - _right0 * d.y * _side


func _weights() -> void:
	var w := smoothstep(0.0, BLEND_IN, _shown) * (1.0 - smoothstep(HAND, END, clip_time))
	if _cancel >= 0.0:
		w *= 1.0 - smoothstep(0.0, CANCEL_OUT, _cancel)
	full = w
	if _cancel >= 0.0:
		phase = "called off"
	elif handed_back:
		phase = "hand-back"
	elif clip_time < SOLE_ON:
		phase = "step in"
	elif clip_time < PULL:
		phase = "sole on"
	elif clip_time < TURN_FROM:
		phase = "pull"
	else:
		phase = "turn"


## A ball rolling at `v` over `time` s: how far it gets (it stops when its pace runs out).
static func _rolled(v: Vector3, time: float) -> Vector3:
	var u := _flat(v)
	var speed := u.length()
	if speed < 0.001:
		return Vector3.ZERO
	var stop := speed / BallPhysics.ROLLING_DECEL
	var t := minf(time, stop)
	return u / speed * (speed * t - 0.5 * BallPhysics.ROLLING_DECEL * t * t)


## Rows [t, a, (b)] linearly interpolated at t: (a, b).
static func _row(table: Array, t: float) -> Vector2:
	var first: Array = table[0]
	var last: Array = table[table.size() - 1]
	if t <= first[0]:
		return Vector2(first[1], first[2] if first.size() > 2 else 0.0)
	for i in table.size() - 1:
		var a: Array = table[i]
		var b: Array = table[i + 1]
		if t <= b[0]:
			var w := (t - float(a[0])) / (float(b[0]) - float(a[0]))
			return Vector2(lerpf(a[1], b[1], w), lerpf(a[2], b[2], w) if a.size() > 2 else 0.0)
	return Vector2(last[1], last[2] if last.size() > 2 else 0.0)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
