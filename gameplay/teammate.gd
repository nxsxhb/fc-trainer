class_name Teammate
extends Node3D
## A simple AI teammate used as a pass target. Moves onto the ball's line (or
## runs onto a through ball, or under a lob), controls it, then plays it back to
## the user so practice keeps flowing. No dribbling, no decisions.

enum State { IDLE, RECEIVING, RUNNING, HOLDING }

const HOLD_TIME := 0.8  # s before returning the ball
const TRAP_RADIUS := 0.9  # m
const TRAP_HEIGHT := 1.3  # m: chest/thigh control for lobs
## Rigged look: the teammates' kit (lighter than the user's, like the procedural
## bodies) and a hair colour and style each (by id), so they can be told apart.
const SHIRT := Color(0.45, 0.75, 1.0)
const HAIR := [[Color(0.05, 0.04, 0.035), "buzzed"], [Color(0.33, 0.2, 0.1), "parted"],
	[Color(0.75, 0.6, 0.35), "buzzed"]]

var id := 1
var label := "ST"
var home := Vector3.ZERO
var state: State = State.IDLE
var loco := Locomotion.State.new()
var tuning: MovementTuning
var user: TrainingPlayer

var gait: Locomotion.Gait = Locomotion.Gait.JOG
## The rigged character (M3); _body is the procedural fallback (F2).
var rigged: Footballer

var _target := Vector3.ZERO
var _hold := 0.0
var _ignore := 0.0
var _body: Node3D


func setup(mate_id: int, mate_label: String, home_pos: Vector3, t: MovementTuning, user_player: TrainingPlayer) -> void:
	id = mate_id
	label = mate_label
	home = home_pos
	tuning = t
	user = user_player
	position = home_pos


func reset() -> void:
	position = home
	loco = Locomotion.State.new()
	state = State.IDLE
	_ignore = 0.0
	if rigged:
		rigged.reset_motion()
	reset_physics_interpolation()


## Don't touch the ball for a while (e.g. a shot flying past).
func ignore_ball(seconds: float) -> void:
	_ignore = maxf(_ignore, seconds)
	if state == State.RECEIVING or state == State.RUNNING:
		state = State.IDLE


## Called by the passer: a pass is coming to `point` (run = through ball).
func expect_pass(point: Vector3, run: bool) -> void:
	state = State.RUNNING if run else State.RECEIVING
	_target = Vector3(point.x, 0, point.z)


func _ready() -> void:
	_build_visual()
	if Footballer.available():
		rigged = Footballer.new()
		rigged.shirt_color = SHIRT
		rigged.socks_color = SHIRT
		var look: Array = HAIR[(id - 1) % HAIR.size()]
		rigged.hair_color = look[0]
		rigged.hair_style = look[1]
		add_child(rigged)
		rigged.basis = _body.basis
	set_rigged(Footballer.enabled)


func set_rigged(on: bool) -> void:
	var use := on and rigged != null
	_body.visible = not use
	if rigged:
		rigged.visible = use


func _process(delta: float) -> void:
	if rigged and rigged.visible:
		rigged.update(loco.speed(), delta, gait)


func simulate(dt: float, ball: TrainingBall) -> void:
	var b := ball.state
	_ignore -= dt
	var move := Vector3.ZERO
	gait = Locomotion.Gait.JOG

	match state:
		State.IDLE:
			var to_home := _flat(home - position)
			if to_home.length() > 0.6:
				move = to_home.normalized() * 0.6
		State.RECEIVING:
			if b.holder != 0 and b.holder != id:
				state = State.IDLE
			else:
				var d := _flat(_intercept_point(b) - position)
				if d.length() > 0.25:
					move = d.normalized() * clampf(d.length() / 2.0, 0.3, 1.0)
					gait = Locomotion.Gait.SPRINT
		State.RUNNING:
			var d := _flat(_target - position)
			if d.length() > 0.4:
				move = d.normalized()
				gait = Locomotion.Gait.SPRINT
			else:
				state = State.RECEIVING
		State.HOLDING:
			_hold -= dt
			if _hold <= 0.0:
				_return_pass(ball)

	Locomotion.step(loco, move, gait, false, tuning, dt)
	position += loco.velocity * dt
	position.y = 0.0

	if state != State.HOLDING and b.holder == 0 and _ignore <= 0.0:
		var d := _flat(b.position - position).length()
		if d <= TRAP_RADIUS and b.position.y < TRAP_HEIGHT:
			state = State.HOLDING
			_hold = HOLD_TIME
			b.holder = id

	if state == State.HOLDING:
		var to_user := _flat(user.position - position)
		if to_user.length() > 0.1:
			loco.facing = to_user.normalized()
		var foot := position + loco.facing * 0.45
		b.position = Vector3(foot.x, BallPhysics.RADIUS, foot.z)
		b.velocity = Vector3.ZERO
		b.clear_spin()
	elif move == Vector3.ZERO:
		# Standing: turn to watch the ball.
		var to_ball := _flat(b.position - position)
		if to_ball.length() > 0.3:
			loco.facing = loco.facing.slerp(to_ball.normalized(), 1.0 - exp(-6.0 * dt)).normalized()

	_body.basis = Basis.looking_at(loco.facing, Vector3.UP)
	if rigged:
		rigged.basis = _body.basis


## Where to meet the ball: under a lob's landing point, or the closest point on a
## rolling ball's path (or where it will stop, if it stops first).
func _intercept_point(b: BallPhysics.BallState) -> Vector3:
	if b.position.y > 0.3 or b.velocity.y > 0.5:
		var vy := b.velocity.y
		var h := b.position.y - BallPhysics.RADIUS
		var t_land := (vy + sqrt(maxf(0.0, vy * vy + 2.0 * BallPhysics.GRAVITY * h))) / BallPhysics.GRAVITY
		return b.position + _flat(b.velocity) * t_land
	var v := _flat(b.velocity)
	var speed := v.length()
	if speed < 0.5:
		return b.position
	var dir := v / speed
	var along := (position - b.position).dot(dir)
	if along <= 0.0:
		return b.position
	return b.position + dir * minf(along, BallPhysics.rolling_distance(speed))


func _return_pass(ball: TrainingBall) -> void:
	var b := ball.state
	var lead := user.position + user.loco.velocity * 0.7
	var d := _flat(lead - b.position)
	var dist := d.length()
	if dist < 0.5:
		d = loco.facing
		dist = 1.0
	var v := clampf(sqrt(3.5 * 3.5 + 2.0 * BallPhysics.ROLLING_DECEL * dist), 4.0, 20.0)
	b.velocity = d / dist * v
	b.holder = 0
	_ignore = 0.8
	state = State.IDLE
	ball.start_trail(Color(0.75, 0.85, 1.0))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func _build_visual() -> void:
	_body = Node3D.new()
	add_child(_body)
	var shirt := StandardMaterial3D.new()
	shirt.albedo_color = Color(0.45, 0.75, 1.0)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.95, 0.95)
	var parts := [
		[CapsuleMesh.new(), Vector3(0, 1.25, 0), shirt, 0.2, 0.8],
		[CapsuleMesh.new(), Vector3(-0.11, 0.475, 0), white, 0.065, 0.95],
		[CapsuleMesh.new(), Vector3(0.11, 0.475, 0), white, 0.065, 0.95],
	]
	for p: Array in parts:
		var mi := MeshInstance3D.new()
		var cm: CapsuleMesh = p[0]
		cm.radius = p[3]
		cm.height = p[4]
		mi.mesh = cm
		mi.position = p[1]
		mi.material_override = p[2]
		_body.add_child(mi)
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.13
	hm.height = 0.26
	head.mesh = hm
	head.position.y = 1.8
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.85, 0.7, 0.55)
	head.material_override = skin
	_body.add_child(head)
	var tag := Label3D.new()
	tag.text = label
	tag.position.y = 2.25
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 48
	tag.outline_size = 8
	add_child(tag)
