class_name MotionLayer
extends RefCounted
## Procedural layer over the run cycle (M3D): the weight transfer and balance
## that the clips lack (neither animation pack has turn or stop clips). Visual
## only. It reads how the character moves from its drawn (interpolated)
## transform, then bends the pose the AnimationTree has just set, every
## rendered frame:
## - Lean: the whole body tilts over its feet, into a turn (from speed and turn
##   rate) and back or forward when braking or driving off. Springs drive it, so
##   the weight shifts, overshoots a little and settles instead of snapping.
##   Jog turns cut low and tight; sprint turns bank more and drop less.
## - The hips drop under hard braking and in cuts, and the planted knee bends.
## - Carriage: running, the player is lower and more compact than the clips'
##   fitness jog (knees bent, trunk forward, arms a little out), as in the
##   reference footage and the Rohr dribble takes.
## - The upper body leads: chest, neck and head turn toward the stick before the
##   hips get there. The head stays nearly level when the body leans.
## - Arms: the outside arm goes out in a cut, and both come forward when braking.
## - Feet: a foot on the ground stays where it landed, sole flat however the
##   body leans, and pivots on its ball as the body turns. If the body turns or
##   moves too far from it, it steps.
## Footballer calls pose_body() right after advancing its AnimationTree, then
## pose_feet() after the dribble's foot-to-ball reach (that foot is left alone).

## The body's turn follows the run direction through a critically damped spring
## (rad/s): a sharp turn takes the body a few frames longer than the run
## direction, the hips trailing and the upper body leading, instead of the
## whole body snapping round. At most MAX_LAG (rad) behind.
const YAW_FREQ := 30.0
const MAX_LAG := 0.8  # 46°
## Lean limits (rad), and the accelerations (m/s²) that give about 3/4 of them.
const MAX_ROLL := 0.26  # 15°
const MAX_PITCH_FWD := 0.24  # 14°
const MAX_PITCH_BACK := 0.3  # 17°
const LAT_REF := 25.0
const LON_REF := 14.0
## Lean springs: natural frequency (rad/s) and damping ratio.
const ROLL_FREQ := 18.0
const ROLL_DAMP := 0.85
const PITCH_FREQ := 12.0
const PITCH_DAMP := 0.6
## Hips lowered (m): fully when braking at BRAKE_REF m/s², or turning at
## CUT_REF m/s² sideways; eased in and out.
const DROP_MAX := 0.05
const BRAKE_REF := 22.0
const CUT_REF := 80.0
const DROP_EASE := 0.08
## Jog turns against sprint turns: at JOG_SPEED and below, the lean into a turn
## is ROLL_JOG of the full lean and a cut drops the hips CUT_JOG times as far;
## both reach the full sprint values at SPRINT_SPEED.
const JOG_SPEED := 5.2
const ROLL_JOG := 0.7
const CUT_JOG := 1.6
## Carriage: hips CARRY_DROP (m) lower, trunk CARRY_PITCH (rad) further forward
## (CARRY_SHARE: how the spine shares it; the neck and head take part of it
## back, so the eyes stay up), arms ARM_CARRY (rad) out from the body. It comes
## in from CARRY_FROM to CARRY_FULL m/s, and eases to CARRY_SPRINT of itself at
## sprint speed, where the clip leans in already.
const CARRY_DROP := 0.03
const CARRY_PITCH := 0.12  # 7°
const CARRY_SHARE := [["Spine", 0.5], ["Chest", 0.5], ["Neck", -0.3], ["Head", -0.3]]
const ARM_CARRY := 0.12  # 7°
const CARRY_FROM := 1.0
const CARRY_FULL := 4.0
const CARRY_SPRINT := 0.4
## Time constant (s) the carriage follows the speed with: it holds through the
## dip in speed of a sharp turn, and straightens up as the player stops.
const CARRY_EASE := 0.25
## Upper-body lead toward the stick: at most TWIST_MAX (rad) standing, down to
## TWIST_SPRINT (rad) at SPRINT_SPEED; a critically damped spring, shared out
## from the waist up.
const TWIST_MAX := 0.7  # 40°
const TWIST_SPRINT := 0.35  # 20°
const SPRINT_SPEED := 8.2
const TWIST_FREQ := 22.0
const TWIST_SHARE := [["Spine", 0.12], ["Chest", 0.18], ["UpperChest", 0.2], ["Neck", 0.22], ["Head", 0.28]]
## Share of the body's lean that the neck and head take back.
const HEAD_LEVEL := 0.55
## Outside arm raised (rad) per rad of lean into a turn; both arms forward (rad)
## per rad of leaning back.
const ARM_OUT := 0.5
const ARM_FWD := 0.8
## Feet, by the height (m) of the ball of the foot (toe joint) in the clip: below
## TOE_DOWN it is on the ground, above TOE_UP it has lifted, above AIR it is
## clear of the ground.
const TOE_DOWN := 0.07
const TOE_UP := 0.1
const AIR := 0.25
## A planted foot steps when the body moves this far off it (m), or turns this
## far over it (rad). A step takes STEP_TIME s and lifts the foot STEP_LIFT m.
const MAX_DRIFT := 0.3
const MAX_PIVOT := 0.87  # 50°
const STEP_TIME := 0.16
const STEP_LIFT := 0.07
## A foot that lifts rejoins its clip with this time constant (s).
const REJOIN := 0.03
## Time (s) to fade the whole layer out for a skill move, and back in after.
const FADE := 0.15

enum Plant { FREE, PLANTED, STEPPING }

## false: the plain clips (the layer fades out).
var active := true
## Where the player is told to go (world, unit length or zero), and whether a
## skill move is running (the layer fades out for those).
var intent := Vector3.ZERO
var in_skill := false
## Extra hips lowering (m) the caller asks for, e.g. a crouched controlled
## sprint; eased like the rest of the drop.
var crouch := 0.0
## How much of the running carriage to add (0..1). GASP's run and sprint
## (movement Phase 2) are already low and leaning, so they take none.
var carriage := 1.0

## Read-outs: lean into the turn (rad, + right), lean forward (rad), hips
## lowered (m), upper-body lead (rad, + left), the body's turn behind the run
## direction (rad, + left), the carriage (0..1), and the sensed speed (m/s) and
## change of speed (m/s²).
var roll := 0.0
var pitch := 0.0
var drop := 0.0
var carry := 0.0
var twist := 0.0
var yaw_lag := 0.0
var speed: float:
	get: return _speed
var accel: float:
	get: return _accel

var _sk: Skeleton3D
var _root := -1
var _hips := -1
var _spine := -1
var _neck := -1
var _head := -1
var _twist_bones: Array = []  # [bone, share]
var _carry_bones := {}  # bone: share of CARRY_PITCH
var _arms: Array[int] = []  # left, right upper arm
var _legs: Array = []  # left, right: [upper leg, lower leg, foot, toes]

var _primed := false
var _prev_pos := Vector3.ZERO
var _prev_fwd := Vector3.FORWARD
var _fwd := Vector3.FORWARD
var _speed := 0.0
var _turn := 0.0  # rad/s, + = to the left
var _accel := 0.0  # m/s² of speed
var _yaw := 0.0  # rad, accumulated
var _vis_yaw := 0.0  # the body's, following _yaw
var _vis_yaw_v := 0.0
var _vis_turn := 0.0  # rad/s
var _roll_v := 0.0
var _pitch_v := 0.0
var _twist_v := 0.0
var _weight := 1.0

# Per foot (left, right). As the clip posed it, skeleton space, before the layer:
var _anim_ankle: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _anim_toe: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _anim_foot: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
# Planting (world, horizontal):
var _plant: Array[int] = [Plant.FREE, Plant.FREE]
var _lock: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # where the ball of the foot is planted
var _lock_yaw: Array[float] = [0.0, 0.0]
var _offset: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  # planted minus as animated
var _step_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _step_t: Array[float] = [0.0, 0.0]
var _lift: Array[float] = [0.0, 0.0]


## Finds the bones. false: not the expected humanoid skeleton (no layer).
func setup(sk: Skeleton3D) -> bool:
	_sk = sk
	_root = sk.find_bone("Root")
	_hips = sk.find_bone("Hips")
	_spine = sk.find_bone("Spine")
	_neck = sk.find_bone("Neck")
	_head = sk.find_bone("Head")
	var all: Array[int] = [_root, _hips, _spine, _neck, _head]
	for s: Array in TWIST_SHARE:
		var b := sk.find_bone(s[0])
		_twist_bones.append([b, s[1]])
		all.append(b)
	for s: Array in CARRY_SHARE:
		var b := sk.find_bone(s[0])
		_carry_bones[b] = s[1]
		all.append(b)
	_arms =[sk.find_bone("LeftUpperArm"), sk.find_bone("RightUpperArm")]
	all.append_array(_arms)
	for side: String in ["Left", "Right"]:
		var ids: Array[int] = []
		for part: String in ["UpperLeg", "LowerLeg", "Foot", "Toes"]:
			ids.append(sk.find_bone(side + part))
		_legs.append(ids)
		all.append_array(ids)
	return not all.has(-1)


## After a teleport: no motion carried over, feet free.
func reset() -> void:
	_primed = false
	roll = 0.0
	pitch = 0.0
	drop = 0.0
	carry = 0.0
	twist = 0.0
	yaw_lag = 0.0
	_roll_v = 0.0
	_pitch_v = 0.0
	_twist_v = 0.0
	_vis_yaw = _yaw
	_vis_yaw_v = 0.0
	_vis_turn = 0.0
	for f in 2:
		_plant[f] = Plant.FREE
		_offset[f] = Vector3.ZERO
		_lift[f] = 0.0


## Call before the animation tree runs. The locomotion clips don't key Root or
## Spine, so last frame's lean and lead would still be on them: back to rest.
## A clip that does key Spine (close control) then poses it, and keeps it.
func clear_lean() -> void:
	_sk.set_bone_pose_rotation(_root, _sk.get_bone_rest(_root).basis.get_rotation_quaternion())
	_sk.set_bone_pose_rotation(_spine, _sk.get_bone_rest(_spine).basis.get_rotation_quaternion())


## Lean, hips, upper body and arms. body_xf: the character's drawn transform
## (its -Z is where it faces); sk_xf: its skeleton's.
func pose_body(body_xf: Transform3D, sk_xf: Transform3D, dt: float) -> void:
	for f in 2:
		var ankle := _sk.get_bone_global_pose(_legs[f][2])
		_anim_ankle[f] = ankle.origin
		_anim_foot[f] = ankle.basis.get_rotation_quaternion()
		_anim_toe[f] = _sk.get_bone_global_pose(_legs[f][3]).origin
	if dt <= 0.0:
		return
	_sense(body_xf, dt)
	_weight = move_toward(_weight, 0.0 if (in_skill or not active) else 1.0, dt / FADE)

	var y := _spring(_vis_yaw, _vis_yaw_v, _yaw, YAW_FREQ, 1.0, dt)
	var lag := clampf(y.x - _yaw, -MAX_LAG, MAX_LAG)
	_vis_turn = (_yaw + lag - _vis_yaw) / dt
	_vis_yaw = _yaw + lag
	_vis_yaw_v = y.y
	yaw_lag = lag

	# Leaning into a turn balances the sideways (centripetal) acceleration of the
	# body's own turn; leaning forward or back balances speeding up or braking.
	var lat := -_speed * _vis_turn  # m/s², + = toward the right
	var fast := smoothstep(JOG_SPEED, SPRINT_SPEED, _speed)
	var carry_goal := smoothstep(CARRY_FROM, CARRY_FULL, _speed) * lerpf(1.0, CARRY_SPRINT, fast) * carriage
	carry = lerpf(carry, carry_goal, 1.0 - exp(-dt / CARRY_EASE))
	var roll_goal := MAX_ROLL * tanh(lat / LAT_REF) * lerpf(ROLL_JOG, 1.0, fast)
	var pitch_goal := (MAX_PITCH_FWD if _accel > 0.0 else MAX_PITCH_BACK) * tanh(_accel / LON_REF)
	var r := _spring(roll, _roll_v, roll_goal, ROLL_FREQ, ROLL_DAMP, dt)
	roll = r.x
	_roll_v = r.y
	var p := _spring(pitch, _pitch_v, pitch_goal, PITCH_FREQ, PITCH_DAMP, dt)
	pitch = p.x
	_pitch_v = p.y
	var cut := absf(lat) / CUT_REF * lerpf(CUT_JOG, 1.0, fast)
	var effort := clampf(maxf(-_accel, 0.0) / BRAKE_REF + cut, 0.0, 1.0)
	drop = lerpf(drop, DROP_MAX * effort + crouch + CARRY_DROP * carry, 1.0 - exp(-dt / DROP_EASE))
	var lead := 0.0
	if intent.length_squared() > 0.0001:
		var most := lerpf(TWIST_MAX, TWIST_SPRINT, clampf(_speed / SPRINT_SPEED, 0.0, 1.0))
		var body_dir := _fwd.rotated(Vector3.UP, lag)
		lead = clampf(body_dir.signed_angle_to(intent, Vector3.UP), -most, most)
	var tw := _spring(twist, _twist_v, lead, TWIST_FREQ, 1.0, dt)
	twist = tw.x
	_twist_v = tw.y
	if _weight < 0.001:
		return

	var w := _weight
	var to_sk := sk_xf.basis.inverse()
	var up := (to_sk * Vector3.UP).normalized()
	var fwd := (to_sk * _fwd).normalized()
	var right := fwd.cross(up).normalized()
	# The whole body turns and tilts about the ground under it (Root sits at
	# the feet). The feet's clip pose turns with it (see pose_feet).
	var turn := Quaternion(up, lag * w)
	for f in 2:
		_anim_ankle[f] = turn * _anim_ankle[f]
		_anim_toe[f] = turn * _anim_toe[f]
		_anim_foot[f] = turn * _anim_foot[f]
	var lean := turn * Quaternion(right, -pitch * w) * Quaternion(fwd, roll * w)
	_sk.set_bone_pose_rotation(_root, lean * _sk.get_bone_rest(_root).basis.get_rotation_quaternion())
	_sk.set_bone_pose_position(_hips, _sk.get_bone_pose_position(_hips) + Vector3(0.0, -drop * w, 0.0))
	var body_up := lean * up
	var body_fwd := lean * fwd
	var body_right := lean * right
	for tb: Array in _twist_bones:
		var q := Quaternion(body_up, twist * w * tb[1])
		if tb[0] == _neck or tb[0] == _head:
			q = Quaternion(body_fwd, -roll * w * HEAD_LEVEL * 0.5) * q
		# Carriage: about the body's right axis, - bends forward.
		q = Quaternion(body_right, -CARRY_PITCH * carry * w * _carry_bones.get(tb[0], 0.0)) * q
		_rotate(tb[0], q)
	# Rolling about the forward axis by + raises the left arm, by - the right.
	var out := ARM_OUT * roll * w
	var spread := ARM_CARRY * carry * w
	var forward := Quaternion(body_right, ARM_FWD * maxf(-pitch, 0.0) * w)
	_rotate(_arms[0], forward * Quaternion(body_fwd, maxf(out, 0.0) + spread))
	_rotate(_arms[1], forward * Quaternion(body_fwd, minf(out, 0.0) - spread))


## Planted feet (see the class notes). reach: per foot, how far the dribble's
## touch has it reaching for the ball (that foot is left to the touch).
func pose_feet(sk_xf: Transform3D, reach: Array[float], dt: float) -> void:
	if dt <= 0.0:
		return
	var to_sk := sk_xf.affine_inverse()
	var fwd := (to_sk.basis * _fwd).normalized()
	for f in 2:
		if reach[f] > 0.001 or _weight < 0.001:
			_plant[f] = Plant.FREE
			_offset[f] = Vector3.ZERO
			_lift[f] = 0.0
			continue
		var toe := _anim_toe[f]
		var toe_w := sk_xf * toe
		var flat := Vector3(toe_w.x, 0.0, toe_w.z)
		match _plant[f]:
			Plant.FREE:
				_offset[f] *= exp(-dt / REJOIN)
				_lift[f] = 0.0
				if toe.y < TOE_DOWN:
					_plant[f] = Plant.PLANTED
					_lock[f] = flat + _offset[f]
					_lock_yaw[f] = _yaw
			Plant.PLANTED:
				_offset[f] = _lock[f] - flat
				if toe.y > TOE_UP:
					_plant[f] = Plant.FREE
				elif (_offset[f].length() > MAX_DRIFT or absf(_yaw - _lock_yaw[f]) > MAX_PIVOT) \
						and _plant[1 - f] != Plant.STEPPING:
					_plant[f] = Plant.STEPPING
					_step_from[f] = _offset[f]
					_step_t[f] = 0.0
			Plant.STEPPING:
				_step_t[f] = minf(_step_t[f] + dt / STEP_TIME, 1.0)
				var s := _step_t[f]
				_offset[f] = _step_from[f] * (1.0 - smoothstep(0.0, 1.0, s))
				_lift[f] = STEP_LIFT * sin(PI * s)
				if s >= 1.0:
					_lift[f] = 0.0
					_offset[f] = Vector3.ZERO
					_plant[f] = Plant.FREE
					if toe.y < TOE_DOWN:
						_plant[f] = Plant.PLANTED
						_lock[f] = flat
						_lock_yaw[f] = _yaw
				elif toe.y > TOE_UP:
					_plant[f] = Plant.FREE  # the clip lifts it anyway
		var ground := 1.0 if _plant[f] != Plant.FREE else 1.0 - smoothstep(TOE_DOWN, AIR, toe.y)
		var w := ground * _weight
		if w < 0.001:
			continue
		# Where the clip has the foot relative to the ground (no lean), moved to
		# where it is planted.
		var toe_goal := to_sk * (toe_w + _offset[f] + Vector3.UP * _lift[f])
		var ankle_goal := toe_goal - (toe - _anim_ankle[f])
		var ankle := _sk.get_bone_global_pose(_legs[f][2])
		solve_leg(_sk, _legs[f], ankle.origin.lerp(ankle_goal, w),
			ankle.basis.get_rotation_quaternion().slerp(_anim_foot[f], w), fwd)


## Two-bone leg IK in skeleton space: the ankle to ankle_goal and the foot to the
## rotation foot_goal. The knee bends in the plane the pose gave it (fwd: the
## way a straight leg bends). ids: [upper leg, lower leg, foot, toes].
static func solve_leg(sk: Skeleton3D, ids: Array, ankle_goal: Vector3, foot_goal: Quaternion,
		fwd: Vector3) -> void:
	var hip := sk.get_bone_global_pose(ids[0])
	var knee := sk.get_bone_global_pose(ids[1])
	var ankle := sk.get_bone_global_pose(ids[2])
	var a := hip.origin
	var b := knee.origin
	var c := ankle.origin
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var reach := ankle_goal - a
	var d := clampf(reach.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.999)
	var u := reach.normalized()
	var bend := (b - a) - u * (b - a).dot(u)
	if bend.length_squared() < 1e-8:
		bend = fwd - u * fwd.dot(u)  # straight leg: the knee bends forward
	bend = bend.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var knee_goal := a + (u * cos_a + bend * sqrt(1.0 - cos_a * cos_a)) * l1
	var q1 := Quaternion((b - a).normalized(), (knee_goal - a).normalized())
	var thigh_q := q1 * hip.basis.get_rotation_quaternion()
	var q2 := Quaternion((q1 * (c - b)).normalized(), (a + u * d - knee_goal).normalized())
	var shin_q := q2 * q1 * knee.basis.get_rotation_quaternion()
	var parent_q := sk.get_bone_global_pose(sk.get_bone_parent(ids[0])).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(ids[0], parent_q.inverse() * thigh_q)
	sk.set_bone_pose_rotation(ids[1], thigh_q.inverse() * shin_q)
	sk.set_bone_pose_rotation(ids[2], shin_q.inverse() * foot_goal)


## Speed, turn rate and acceleration from frame to frame, lightly smoothed.
func _sense(xf: Transform3D, dt: float) -> void:
	var pos := Vector3(xf.origin.x, 0.0, xf.origin.z)
	var fwd := Vector3(-xf.basis.z.x, 0.0, -xf.basis.z.z).normalized()
	if not _primed or pos.distance_to(_prev_pos) > 1.5:  # first frame, or a teleport
		_primed = true
		_prev_pos = pos
		_prev_fwd = fwd
		_fwd = fwd
		_speed = 0.0
		_turn = 0.0
		_accel = 0.0
		return
	var turned := _prev_fwd.signed_angle_to(fwd, Vector3.UP)
	_yaw += turned
	var k := 1.0 - exp(-dt / 0.03)
	var speed := lerpf(_speed, pos.distance_to(_prev_pos) / dt, k)
	_accel = lerpf(_accel, (speed - _speed) / dt, 1.0 - exp(-dt / 0.04))
	_speed = speed
	_turn = lerpf(_turn, turned / dt, k)
	_prev_pos = pos
	_prev_fwd = fwd
	_fwd = fwd


## Turns a bone by q (skeleton space) about its own joint.
func _rotate(bone: int, q: Quaternion) -> void:
	var g := _sk.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	var pq := _sk.get_bone_global_pose(_sk.get_bone_parent(bone)).basis.get_rotation_quaternion()
	_sk.set_bone_pose_rotation(bone, pq.inverse() * (q * g))


## One damped-spring step (substepped at low frame rates). Returns (x, velocity).
static func _spring(x: float, v: float, goal: float, freq: float, damp: float, dt: float) -> Vector2:
	var n := maxi(1, ceili(dt * 120.0))
	var h := dt / n
	for i in n:
		v += (freq * freq * (goal - x) - 2.0 * damp * freq * v) * h
		x += v * h
	return Vector2(x, v)
