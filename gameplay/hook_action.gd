class_name HookAction
extends DragAction
## The braking inside-foot hook turn (movement Stage A2): the stick pulled back
## while running with the ball. Pure logic, as the drag-back (DragAction, which
## it extends so the character draws it the same way: its clip on the whole
## body, its planted feet held, its contact foot by IK).
##
## The hook is the dribble's next planned touch: the clip (HookClip, GASP's run
## or sprint 180-degree turn, by the sprint button held) starts so that its
## hooking foot lands as that touch was due, and the hooking foot is the one that
## was to play it. The turn goes away from it (the left foot's hook turns right).
## - Up to hook, the player runs in, brakes and plants as the capture does. The
##   body follows the capture's travel plus what it takes, spread over the time
##   left, to have the ball at the hooking foot's inside as it lands.
## - At hook, the foot (held onto the ball by IK) takes the ball back: it rolls
##   to arrive LEAD ahead of where the capture has the player when it hands back.
## - From hook, the capture's own travel and turn move the player (so its planted
##   feet stay planted), its turn scaled to end on the stick; at hand, the dribble
##   takes over, the player running onto the ball.
## Its timing is the capture's own (rate 1).

## false: the stick pulled back on the run is the dribble's effort touch (F6).
static var on := true

## Played from MIN_SPEED (m/s) up, for a stick DragAction.MIN_TURN (deg) or more
## off the facing; the next touch at least LEAD_MIN s away (and no further than
## the capture runs in before the hook).
const MIN_SPEED := 1.8
const LEAD_MIN := 0.12
## The body's correction onto the ball, spread over the time to the hook, is at
## most CORRECT_MAX (m/s), else the hook does not start; and the body's change of
## velocity is at most ACCEL (m/s²).
const CORRECT_MAX := 3.0
const ACCEL := 30.0
## The turn's scale (of the capture's) it may take to end on the stick.
const K_MIN := 0.7
const K_MAX := 1.3
## At hook the ball's centre must be within MISS (m) of the hooking foot's inside.
const HOOK_MISS := 0.25
## The ball arrives LEAD (m) ahead of the player as the dribble takes over.
const LEAD := 0.7
## Per clip, the ball is met SPOT_OUT (m) further to the side the turn goes than
## the capture's foot has it (the hooking foot reaching for it by IK), so it
## leaves the hook clear of the foot the player pivots on. Set by measuring that
## clearance in play (the run and sprint captures differ, so it differs in sign).
const SPOT_OUT := {
	&"hook_run_l": 0.25, &"hook_run_r": 0.35,
	&"hook_sprint_l": -0.15, &"hook_sprint_r": -0.15,
}
## The hooking foot's IK onto the ball: in over IK_IN (s) before the hook, out
## over IK_OUT after.
const IK_IN := 0.14
const IK_OUT := 0.1
const HOOK_BLEND_IN := 0.12

var spec := {}
var sprint := false
## The clip time the hook started from.
var started_at := 0.0
var _name := &""


static func hook_available() -> bool:
	return not HookClip.specs.is_empty()


## Starts the hook if it can be played: the stick (world XZ) pulled MIN_TURN or
## more off the facing at MIN_SPEED or faster, and the dribble's next touch (by
## `touch_foot` in `eta` s) where the capture's hooking foot lands. False if not.
func start(pos: Vector3, vel: Vector3, body_facing: Vector3, stick: Vector3,
		ball_pos: Vector3, ball_vel: Vector3, touch_foot: int, eta: float, sprinting: bool) -> bool:
	if active or not (on and hook_available()) or touch_foot < 0:
		return false
	var f := _flat(body_facing).normalized()
	var s := _flat(stick)
	if s.length_squared() < 0.0001 or f == Vector3.ZERO or _flat(vel).length() < MIN_SPEED:
		return false
	var signed := f.signed_angle_to(s, Vector3.UP)  # + to the left
	if absf(signed) < deg_to_rad(MIN_TURN):
		return false
	var name := StringName("hook_%s_%s" % ["sprint" if sprinting else "run", "l" if touch_foot == 0 else "r"])
	var sp: Dictionary = HookClip.specs.get(name, {})
	if sp.is_empty():
		return false
	var hook: float = sp.hook
	if eta < LEAD_MIN or eta > hook:
		return false
	# The turn the capture's way (the left foot's hook turns right), to the stick.
	var cap := _yaw_of(sp, sp.turn_to)
	var need := signed
	if cap < 0.0 and need > 0.0:
		need -= TAU
	elif cap > 0.0 and need < 0.0:
		need += TAU
	var k := need / cap
	if k < K_MIN or k > K_MAX:
		return false
	spec = sp
	_name = name
	_k = k
	_side = 1.0
	clip_time = hook - eta
	# The start frame: so the clip's heading where it starts is the body's facing.
	_facing0 = f.rotated(Vector3.UP, -_yaw_of(sp, clip_time) * k)
	_right0 = _facing0.cross(Vector3.UP)
	if _correction(pos, ball_pos, ball_vel).length() / eta > CORRECT_MAX:
		return false
	active = true
	foot = touch_foot
	sprint = sprinting
	started_at = clip_time
	rate = 1.0
	_shown = 0.0
	_cancel = -1.0
	handed_back = false
	full = 0.0
	facing = f
	phase = "brake"
	return true


func drive(pos: Vector3, vel: Vector3, ball_pos: Vector3, ball_vel: Vector3, dt: float) -> Vector3:
	var next := minf(clip_time + dt, float(spec.end))
	facing = _facing_at(next)
	var v := (_travel_world(next) - _travel_world(clip_time)) / dt
	if clip_time < float(spec.hook):
		# The capture's run in, plus the correction onto the ball spread over the
		# time left; the body's velocity changing no faster than ACCEL.
		var tau := maxf(float(spec.hook) - clip_time, 0.08)
		v += _correction(pos, ball_pos, ball_vel) / tau
		return _flat(vel).move_toward(v, ACCEL * dt)
	return v


func advance(dt: float) -> Event:
	if not active:
		return Event.NONE
	_shown += dt
	var was := clip_time
	clip_time = minf(clip_time + dt, float(spec.end))
	var ev := Event.NONE
	if _cancel >= 0.0:
		_cancel += dt
		if _cancel >= CANCEL_OUT:
			active = false
	elif was < float(spec.hook) and clip_time >= float(spec.hook):
		ev = Event.HOOK
	elif was < float(spec.hand) and clip_time >= float(spec.hand):
		ev = Event.HAND
		handed_back = true
	_weights()
	if clip_time >= float(spec.end):
		active = false
	return ev


## Where the ball's centre should be as the hooking foot lands, for the body at
## `pos` then.
func hook_spot(pos: Vector3) -> Vector3:
	var s := _spot()
	return _flat(pos) + _facing0 * s.x - _right0 * s.y


## The ball's velocity off the hook, from `ball` (centre) with the body at
## `pos`: rolling to arrive LEAD ahead of where the capture has the player at
## hand, facing the way it has them then.
func hook_velocity(pos: Vector3, ball: Vector3) -> Vector3:
	var hand: float = spec.hand
	var at := _flat(pos) + _travel_world(hand) - _travel_world(clip_time)
	var out := _facing_at(hand)
	var target := at + out * LEAD
	var d := target - _flat(ball)
	var time := maxf(hand - clip_time, 0.1)
	var a := BallPhysics.ROLLING_DECEL
	var speed := (d.length() + 0.5 * a * time * time) / time
	return d.normalized() * speed


func clip_name() -> StringName:
	return _name


func drawn_time(back: float) -> float:
	return maxf(clip_time - back, started_at)


func ik_weight(back := 0.0) -> float:
	if not active or _cancel >= 0.0 or spec.is_empty():
		return 0.0
	var c := drawn_time(back)
	var h: float = spec.hook
	return smoothstep(h - IK_IN, h, c) * (1.0 - smoothstep(h, h + IK_OUT, c))


## Started this tick (PlayerStep sets the body's facing from it).
func just_started() -> bool:
	return active and _shown == 0.0


## What the body must move, beyond the capture's own run in, to have the ball
## (centre, velocity: where it will have rolled) at the hooking foot's inside as
## it lands.
func _correction(pos: Vector3, ball_pos: Vector3, ball_vel: Vector3) -> Vector3:
	var hook: float = spec.hook
	var tau := maxf(hook - clip_time, 0.0)
	var s := _spot()
	var body_then := _flat(ball_pos + _rolled(ball_vel, tau)) - _facing0 * s.x + _right0 * s.y
	return (body_then - _flat(pos)) - (_travel_world(hook) - _travel_world(clip_time))


func _facing_at(c: float) -> Vector3:
	return _facing0.rotated(Vector3.UP, _yaw_of(spec, c) * _k).normalized()


func _travel_world(c: float) -> Vector3:
	var d := _sample2(spec.travel, c)
	return _facing0 * d.x - _right0 * d.y


func _weights() -> void:
	var w := smoothstep(0.0, HOOK_BLEND_IN, _shown) * (1.0 - smoothstep(float(spec.hand), float(spec.end), clip_time))
	if _cancel >= 0.0:
		w *= 1.0 - smoothstep(0.0, CANCEL_OUT, _cancel)
	full = w
	if _cancel >= 0.0:
		phase = "called off"
	elif handed_back:
		phase = "hand-back"
	elif clip_time < float(spec.hook):
		phase = "brake"
	elif clip_time < float(spec.hook) + 0.12:
		phase = "hook"
	else:
		phase = "pivot"


static func _yaw_of(sp: Dictionary, c: float) -> float:
	var y: PackedFloat32Array = sp.yaw
	var f := clampf(c * HookClip.HZ, 0.0, y.size() - 1.001)
	var i := int(f)
	return lerpf(y[i], y[i + 1], f - i)


static func _sample2(v: PackedVector2Array, c: float) -> Vector2:
	var f := clampf(c * HookClip.HZ, 0.0, v.size() - 1.001)
	var i := int(f)
	return v[i].lerp(v[i + 1], f - i)


## The ball's centre at the hook from the root (m ahead, m to the left, in the
## start heading), SPOT_OUT toward the side the turn goes.
func _spot() -> Vector2:
	var s: Vector2 = spec.spot
	return Vector2(s.x, s.y + float(SPOT_OUT.get(_name, 0.0)) * signf(_yaw_of(spec, spec.turn_to)))
