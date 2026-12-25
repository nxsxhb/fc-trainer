class_name TrainingPlayer
extends Node3D
## The user-controlled player. Reads PadInput (a VirtualPad), maps the left stick
## through the camera, decides gait and stop-ball, then runs PlayerStep.

var tuning: MovementTuning
var camera_rig: CameraRig
var bounds := Rect2(-37.5, -55.5, 75, 59)  # XZ; set by main

var body := PlayerStep.Body.new()
## Which system drives the player this tick (movement Phase 1).
var state := PlayerState.new()
var skills := SkillSystem.new()
var kicks := KickSystem.new()
var gait: Locomotion.Gait = Locomotion.Gait.JOG
var stopping := false
var stick_world := Vector3.ZERO

var loco: Locomotion.State:
	get: return body.loco
var dribble: DribbleController:
	get: return body.dribble

## The rigged character (M3). The procedural body below stays as the fallback:
## shown instead when Footballer.enabled is off (F2) or the assets are missing.
var rigged: Footballer
var _ball: TrainingBall  # for the rigged character's foot-to-ball contact

var _body: Node3D
var _hips: Array[Node3D] = []
var _shoulders: Array[Node3D] = []
var _stride_phase := 0.0
var _stride_amp := 0.0
var _leg_q: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _leg_len: Array[float] = [1.0, 1.0]
var _arm_q: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _pose_blend := 0.0
var _was_skill := false


func _ready() -> void:
	_build_visual()
	if Footballer.available():
		rigged = Footballer.new()  # its default kit is this player's
		rigged.look = "ronaldo_2008"
		add_child(rigged)
	set_rigged(Footballer.enabled)


func set_rigged(on: bool) -> void:
	var use := on and rigged != null
	_body.visible = not use
	if rigged:
		rigged.visible = use


## The rigged character animates every rendered frame from the last tick's motion:
## its run cycle at the gait clock's phase, its feet meeting the dribble's touches.
func _process(delta: float) -> void:
	if rigged and rigged.visible:
		var stick := stick_world.normalized() if stick_world.length_squared() > 0.0001 else Vector3.ZERO
		rigged.set_intent(stick, skills.active != null, dribble.has_ball())
		if _ball:
			var d := dribble
			rigged.set_contact(d.next_foot, d.next_eta, _ball.get_global_transform_interpolated().origin,
				d.touch_serial, d.touch_foot, d.touch_point)
		rigged.set_close_control(dribble.cc, loco.velocity)
		rigged.set_action(body.action)
		rigged.set_drag(dribble.hook if dribble.hook.active else dribble.drag)
		rigged.update(loco.speed(), delta, gait, body.clock)


func simulate(dt: float, ball: TrainingBall) -> void:
	var pad := PadInput.current
	body.position = position
	_ball = ball
	state.time += dt

	# Right stick: skill moves. A running move drives player and ball itself.
	# None starts while a pass or a drag-back is being played.
	if state.state != PlayerState.State.KICK and not dribble.drag.in_control() and not dribble.hook.in_control():
		skills.update(pad.rs, camera_rig, body, ball.state, tuning, dt)
	var move := skills.active  # captured before step_active may finish it
	if skills.step_active(body, ball.state, tuning, dt):
		state.enter(PlayerState.State.SKILL)
		body.clock.advance(loco.speed(), gait == Locomotion.Gait.JOG, dt)
		dribble.end_close_control(body.clock)
		dribble.next_foot = -1
		stopping = false
		position = body.position
		_update_visual()
		_animate_skill(dt, move, ball)
		return

	stick_world = camera_rig.stick_to_world(pad.ls) if camera_rig else Vector3(pad.ls.x, 0, -pad.ls.y)
	var has_stick := stick_world.length_squared() > 0.0001

	# Classic preset: R1 = controlled sprint, R2 = sprint. R1 wins if both are held.
	if pad.is_down(VirtualPad.Btn.R1):
		gait = Locomotion.Gait.CONTROLLED_SPRINT
	elif pad.is_down(VirtualPad.Btn.R2):
		gait = Locomotion.Gait.SPRINT
	else:
		gait = Locomotion.Gait.JOG

	# Stop ball: release LS + press R2.
	var stop_requested := not has_stick and PadInput.just_pressed(VirtualPad.Btn.R2) and dribble.has_ball()
	if stop_requested:
		stopping = true
	if has_stick or loco.speed() < 0.05:
		stopping = false

	# A pass on its way to the ball holds the stick until the contact.
	var stick := state.stick_for(body, kicks, stick_world)
	PlayerStep.tick(body, ball.state, stick, gait, stopping, stop_requested, bounds, tuning, dt)
	kicks.update(body, ball, stick_world, tuning, dt)
	state.kick(body, ball, kicks, stick_world, tuning, dt)
	state.settle(body)
	position = body.position
	_update_visual()
	_animate_stride(dt)


func place(p: Vector3, facing: Vector3) -> void:
	body = PlayerStep.Body.new()
	state = PlayerState.new()
	skills.cancel()
	kicks.cancel()
	body.position = Vector3(p.x, 0, p.z)
	body.loco.facing = facing.normalized()
	position = body.position
	stopping = false
	_update_visual()
	if rigged:
		rigged.reset_motion()
	reset_physics_interpolation()


func _update_visual() -> void:
	var lean := deg_to_rad(7.0) * clampf(loco.speed() / tuning.sprint_speed, 0.0, 1.0)
	_body.basis = Basis.looking_at(loco.facing, Vector3.UP) * Basis(Vector3.RIGHT, -lean)
	if rigged:
		rigged.basis = Basis.looking_at(loco.facing, Vector3.UP)  # its clips lean by themselves


## Procedural run cycle driven by distance covered, so feet never slide:
## stride length and swing grow with speed (about 3 steps/s at jog, 3.7 at sprint).
func _animate_stride(dt: float) -> void:
	var speed := loco.speed()
	var st := clampf(speed / tuning.sprint_speed, 0.0, 1.0)
	var cycle_length := lerpf(1.6, 4.4, st)  # metres per two steps
	_stride_phase = fmod(_stride_phase + speed * dt / cycle_length * TAU, TAU)
	var target_amp := deg_to_rad(lerpf(15.0, 50.0, st)) if speed > 0.2 else 0.0
	_stride_amp = lerpf(_stride_amp, target_amp, 1.0 - exp(-10.0 * dt))
	var s := sin(_stride_phase)
	var k := _pose_blend_factor(false, dt)
	_apply_pose(0, Quaternion(Vector3.RIGHT, s * _stride_amp), 1.0, Quaternion(Vector3.RIGHT, -s * _stride_amp * 0.8), k)
	_apply_pose(1, Quaternion(Vector3.RIGHT, -s * _stride_amp), 1.0, Quaternion(Vector3.RIGHT, s * _stride_amp * 0.8), k)
	_body.position.y = absf(cos(_stride_phase)) * 0.06 * (_stride_amp / deg_to_rad(50.0))


## Skill footwork: the foot the move says is on the ball reaches onto its top
## (sole contact); the other leg is the planted pivot; arms go out for balance.
func _animate_skill(dt: float, move: SkillMove, ball: TrainingBall) -> void:
	var foot := move.contact_foot() if move else 0
	var k := _pose_blend_factor(true, dt)
	var ball_top := ball.state.position + Vector3(0, BallPhysics.RADIUS * 0.8, 0)
	var to_local := _body.basis.inverse()
	var origin := position + _body.position
	for i in 2:
		var side := -1 if i == 0 else 1
		var leg_q := Quaternion.IDENTITY
		var leg_len := 0.95  # pivot leg: slightly flexed
		if foot == side:
			var d := to_local * (ball_top - origin) - _hips[i].position
			var dist := d.length()
			if dist > 0.01:
				leg_q = Quaternion(Vector3.DOWN, d / dist)
				leg_len = clampf(dist / 0.95, 0.55, 1.0)
		_apply_pose(i, leg_q, leg_len, Quaternion(Vector3.BACK, side * deg_to_rad(40.0)), k)
	_body.position.y = lerpf(_body.position.y, -0.04, k)


## 1.0 = snap to the target pose; smaller = blend. Blends for 0.2 s after
## switching between running and a skill so limbs don't pop.
func _pose_blend_factor(in_skill: bool, dt: float) -> float:
	if in_skill != _was_skill:
		_was_skill = in_skill
		_pose_blend = 0.2
	if _pose_blend <= 0.0:
		return 1.0
	_pose_blend -= dt
	return 1.0 - exp(-25.0 * dt)


func _apply_pose(i: int, leg_q: Quaternion, leg_len: float, arm_q: Quaternion, k: float) -> void:
	_leg_q[i] = _leg_q[i].slerp(leg_q, k)
	_leg_len[i] = lerpf(_leg_len[i], leg_len, k)
	_arm_q[i] = _arm_q[i].slerp(arm_q, k)
	_hips[i].basis = Basis(_leg_q[i]) * Basis.from_scale(Vector3(1, _leg_len[i], 1))
	_shoulders[i].basis = Basis(_arm_q[i])


func _build_visual() -> void:
	_body = Node3D.new()
	add_child(_body)
	var shirt := _mat(Color(0.15, 0.35, 0.9))
	var skin := _mat(Color(0.85, 0.7, 0.55))

	# Torso on two thin legs, so the ball at the feet stays visible from behind.
	var torso := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.2
	cm.height = 0.8
	torso.mesh = cm
	torso.position.y = 1.25
	torso.material_override = shirt
	_body.add_child(torso)

	var shorts := _mat(Color(0.95, 0.95, 0.95))
	for side: float in [-1.0, 1.0]:
		# Legs and arms hang from pivots so they can swing.
		var hip := Node3D.new()
		hip.position = Vector3(0.11 * side, 0.95, 0)
		_body.add_child(hip)
		_hips.append(hip)
		var leg := MeshInstance3D.new()
		var lm := CapsuleMesh.new()
		lm.radius = 0.065
		lm.height = 0.95
		leg.mesh = lm
		leg.position = Vector3(0, -0.475, 0)
		leg.material_override = shorts
		hip.add_child(leg)

		var shoulder := Node3D.new()
		shoulder.position = Vector3(0.26 * side, 1.55, 0)
		_body.add_child(shoulder)
		_shoulders.append(shoulder)
		var arm := MeshInstance3D.new()
		var am := CapsuleMesh.new()
		am.radius = 0.05
		am.height = 0.62
		arm.mesh = am
		arm.position = Vector3(0, -0.29, 0)
		arm.material_override = shirt
		shoulder.add_child(arm)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.13
	hm.height = 0.26
	head.mesh = hm
	head.position.y = 1.8
	head.material_override = skin
	_body.add_child(head)

	# Chest marker: shows which way the player faces (local -Z is forward).
	var nose := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.14, 0.18)
	nose.mesh = bm
	nose.position = Vector3(0, 1.35, -0.2)
	nose.material_override = _mat(Color(1, 0.85, 0.1))
	_body.add_child(nose)

	# Controlled-player cursor on the ground (does not lean).
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.48
	tm.outer_radius = 0.56
	ring.mesh = tm
	ring.position.y = 0.02
	var rm := _mat(Color(1, 0.85, 0.1))
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = rm
	add_child(ring)


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m
