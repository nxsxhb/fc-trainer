class_name KickSystem
extends RefCounted
## Passing and shooting, FC26 Classic preset (docs/controls-spec.md):
##   ✕ ground pass          R1 + ✕ driven ground pass
##   △ through ball         □ lob pass
##   ◯ shot                 R1 + ◯ finesse shot       L1 + ◯ chip shot
##   ◯ held to power up, released, then ◯ again before contact = low driven
##   (R1 + ◯ ... ◯ = low driven finesse). Chip has no low-driven variant.
##
## Power: hold to charge (full after CHARGE_TIME), release to kick; full charge
## kicks automatically. Direction: left stick at release (facing if neutral).
## Passes snap to the teammate closest to the stick direction within ASSIST_CONE,
## like FC's assisted passing; otherwise they go into space. Power still decides
## pace and distance, so passes can be under- or over-hit.
## Pressing before the ball arrives buffers the kick: first-time pass or shot.
##
## Movement Phase 1: a ground pass with the ball at the feet is played by the
## kick action (KickAction, run by PlayerState's KICK state). Once released it
## waits (awaiting) for the moment the kicking foot reaches the ball, and the
## state machine calls contact() then. Everything about the ball (direction,
## pace, error, the teammate) is worked out exactly as before, at that moment.
## The other kicks, first-time passes, and a ground pass that no foot is coming
## to (the ball being slowed or trapped: see fallback), keep the fixed wind-up
## for now.

enum Kind { GROUND, DRIVEN, THROUGH, LOB, SHOT, FINESSE, CHIP, LOW_DRIVEN, LOW_FINESSE }

const NAMES := ["Ground pass", "Driven pass", "Through ball", "Lob pass",
	"Shot", "Finesse shot", "Chip shot", "Low driven shot", "Low driven finesse"]
const COLORS := [Color(1, 1, 1), Color(0.3, 0.9, 1), Color(0.4, 1, 0.4), Color(1, 0.9, 0.2),
	Color(1, 0.5, 0.15), Color(0.8, 0.45, 1), Color(1, 0.45, 0.8), Color(1, 0.2, 0.2), Color(0.95, 0.3, 0.6)]

const CHARGE_TIME := 1.0  # s to full power (FC's curve is unpublished: O4)
const PASS_WINDUP := 0.12  # s from release to contact
const SHOT_WINDUP := 0.25  # s; a second ◯ press in here = low driven
const BUFFER_TIME := 1.0  # s a released kick waits for the ball (first-time)
const ASSIST_CONE := 45.0  # deg
const CONTACT_REACH := 1.2  # m, ball must be this close to the kicker

const GOAL_LINE_Z := -52.5
const GOAL_HALF_WIDTH := 3.66
const GOAL_HEIGHT := 2.44

var teammates: Array = []  # Teammate nodes

var charging := false
var charge := 0.0
var charge_name := ""
var last_kick: Dictionary = {}
var kick_serial := 0
var shot_in_flight := false
## A released ground pass is waiting for the kick action's contact (see above).
var awaiting := false

var _button: VirtualPad.Btn = VirtualPad.Btn.CROSS
var _r1 := false
var _l1 := false
var _pending := false
var _kind: Kind = Kind.GROUND
var _power := 0.0
var _aim := Vector3.ZERO
var _windup := 0.0
var _wait := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func cancel() -> void:
	charging = false
	_pending = false
	awaiting = false


## The kick action's contact: the kicking foot is at the ball now.
func contact(body: PlayerStep.Body, ball: TrainingBall, t: MovementTuning) -> void:
	awaiting = false
	_contact(body, ball, t)


## The kick action cannot meet the ball (no foot is coming to it, or the ball
## was lost): the released kick goes back to the wind-up above, as before Phase
## 1, within what is left of its BUFFER_TIME (none left: it is dropped).
func fallback() -> void:
	awaiting = false


## Where the released pass will go from `from` (world, flat, unit): to the
## teammate it picks, else along the aim.
func pass_dir(from: Vector3) -> Vector3:
	var mate := _pick_teammate(from, _aim)
	if mate:
		var d := _flat(mate.position - from)
		if d.length_squared() > 0.01:
			return d.normalized()
	return _aim


func update(body: PlayerStep.Body, ball: TrainingBall, stick_world: Vector3,
		t: MovementTuning, dt: float) -> void:
	var pad := PadInput.current
	if not charging and not _pending:
		for b: VirtualPad.Btn in [VirtualPad.Btn.CROSS, VirtualPad.Btn.TRIANGLE, VirtualPad.Btn.SQUARE, VirtualPad.Btn.CIRCLE]:
			if PadInput.just_pressed(b):
				charging = true
				charge = 0.0
				_button = b
				_r1 = false
				_l1 = false
				break

	if charging:
		_r1 = _r1 or pad.is_down(VirtualPad.Btn.R1)
		_l1 = _l1 or pad.is_down(VirtualPad.Btn.L1)
		charge = minf(1.0, charge + dt / CHARGE_TIME)
		charge_name = NAMES[_kind_for(_button)]
		if not pad.is_down(_button) or charge >= 1.0:
			charging = false
			_pending = true
			_kind = _kind_for(_button)
			_power = charge
			var dir := stick_world if stick_world.length_squared() > 0.01 else body.loco.facing
			_aim = Vector3(dir.x, 0, dir.z).normalized()
			_windup = SHOT_WINDUP if _is_shot(_kind) else PASS_WINDUP
			_wait = BUFFER_TIME
			awaiting = _kind == Kind.GROUND and body.dribble.has_ball() and KickAction.available()

	if awaiting:
		_wait -= dt
		return  # the kick action plays it (contact)
	if _pending:
		if _windup > 0.0 and PadInput.just_pressed(VirtualPad.Btn.CIRCLE):
			if _kind == Kind.SHOT:
				_kind = Kind.LOW_DRIVEN
			elif _kind == Kind.FINESSE:
				_kind = Kind.LOW_FINESSE
		_windup -= dt
		_wait -= dt
		if _windup <= 0.0 and _can_contact(body, ball.state):
			_contact(body, ball, t)
		elif _wait <= 0.0:
			_pending = false


func _kind_for(b: VirtualPad.Btn) -> Kind:
	match b:
		VirtualPad.Btn.CROSS:
			return Kind.DRIVEN if _r1 else Kind.GROUND
		VirtualPad.Btn.TRIANGLE:
			return Kind.THROUGH
		VirtualPad.Btn.SQUARE:
			return Kind.LOB
	if _l1 and not _r1:
		return Kind.CHIP
	return Kind.FINESSE if _r1 and not _l1 else Kind.SHOT


static func _is_shot(k: Kind) -> bool:
	return k >= Kind.SHOT


func _can_contact(body: PlayerStep.Body, b: BallPhysics.BallState) -> bool:
	var d := Vector2(b.position.x - body.position.x, b.position.z - body.position.z).length()
	if body.dribble.has_ball():
		return d <= CONTACT_REACH
	# First-time: a loose ball arriving at the feet.
	return b.holder == 0 and d <= CONTACT_REACH and b.position.y < 0.8


func _contact(body: PlayerStep.Body, ball: TrainingBall, t: MovementTuning) -> void:
	_pending = false
	var b := ball.state
	b.position.y = BallPhysics.RADIUS
	b.clear_spin()
	var speed_t := clampf((body.loco.speed() - t.jog_speed) / (t.sprint_speed - t.jog_speed), 0.0, 1.0)
	var turn_t := clampf(rad_to_deg(body.loco.facing.angle_to(_aim)) / 90.0, 0.0, 1.0)
	var info := _shot(b, body, speed_t, turn_t) if _is_shot(_kind) else _pass(b, body, speed_t, turn_t)

	body.dribble.release()
	b.holder = 0
	shot_in_flight = _is_shot(_kind)
	if shot_in_flight:
		for m: Teammate in teammates:
			m.ignore_ball(1.5)
	ball.start_trail(COLORS[_kind])
	info["kind"] = NAMES[_kind]
	info["power"] = _power
	info["speed"] = b.velocity.length()
	last_kick = info
	kick_serial += 1


# --- Passing -----------------------------------------------------------------

func _pass(b: BallPhysics.BallState, body: PlayerStep.Body, speed_t: float, turn_t: float) -> Dictionary:
	var a := BallPhysics.ROLLING_DECEL
	var mate: Teammate = _pick_teammate(body.position, _aim)
	var dir := _aim
	var info := {"target": mate.label if mate else "space"}
	# Pass error grows when sprinting or passing across the body.
	var err := deg_to_rad(_rng.randfn(0.0, 0.5 + 2.0 * speed_t + 2.5 * turn_t))

	match _kind:
		Kind.GROUND, Kind.DRIVEN:
			var dest := mate.position + mate.loco.velocity * 0.5 if mate else Vector3.ZERO
			var v: float
			if mate:
				var d := _flat(dest - b.position)
				dir = d.normalized()
				var v_reach := sqrt(9.0 + 2.0 * a * d.length())  # arrives at ~3 m/s
				if _kind == Kind.GROUND:
					v = lerpf(0.8 * v_reach, maxf(1.6 * v_reach, 18.0), _power)
				else:
					v = lerpf(maxf(1.15 * v_reach, 13.0), 27.0, _power)
			else:
				v = lerpf(6.0, 18.0, _power) if _kind == Kind.GROUND else lerpf(13.0, 27.0, _power)
			v += _momentum(body, dir)
			b.velocity = dir.rotated(Vector3.UP, err) * v
			if _kind == Kind.DRIVEN:
				b.velocity.y = 1.2  # skims low and fast
			if mate:
				mate.expect_pass(dest, false)
		Kind.THROUGH:
			if mate:
				# Into space ahead of the receiver, along the stick direction.
				var run_dir := (_aim + Vector3(0, 0, -0.6)).normalized()
				var lead := mate.position + run_dir * lerpf(4.0, 15.0, _power)
				var time := 0.3 + _flat(lead - mate.position).length() / 7.5
				var vel := BallPhysics.touch_velocity(b.position, lead, time)
				var v := clampf(vel.length(), 7.0, 24.0)
				dir = vel.normalized()
				b.velocity = dir.rotated(Vector3.UP, err) * v
				mate.expect_pass(lead, true)
			else:
				b.velocity = dir.rotated(Vector3.UP, err) * (lerpf(8.0, 20.0, _power) + _momentum(body, dir))
		Kind.LOB:
			var land: Vector3
			if mate:
				var dest := mate.position + mate.loco.velocity * 0.8
				# Power decides the landing distance: ~0.5 is right, less falls short, more overhits.
				var d := _flat(dest - b.position)
				land = b.position + d * lerpf(0.75, 1.25, _power)
				mate.expect_pass(land, false)
			else:
				land = b.position + dir * lerpf(10.0, 40.0, _power)
			var off := _flat(land - b.position).rotated(Vector3.UP, err)
			var flight := lerpf(1.2, 2.6, clampf(off.length() / 40.0, 0.0, 1.0))
			b.velocity = BallPhysics.ballistic(b.position, b.position + off, flight)
	return info


func _pick_teammate(from: Vector3, dir: Vector3) -> Teammate:
	var best: Teammate = null
	var best_angle := ASSIST_CONE
	for m: Teammate in teammates:
		var to := _flat(m.position - from)
		if to.length() < 2.0:
			continue
		var ang := rad_to_deg(to.angle_to(dir))
		if ang < best_angle:
			best_angle = ang
			best = m
	return best


# --- Shooting ----------------------------------------------------------------

func _shot(b: BallPhysics.BallState, body: PlayerStep.Body, speed_t: float, turn_t: float) -> Dictionary:
	var goal := Vector3(0, 0, GOAL_LINE_Z)
	var to_goal := _flat(goal - b.position)
	# Aim: the stick's angle from the goal-centre direction picks the spot,
	# 45° either side = just inside a post (works with 8-way keys).
	var delta := rad_to_deg(to_goal.signed_angle_to(_aim, Vector3.UP))
	var aim_x := -clampf(delta / 45.0, -1.0, 1.0) * GOAL_HALF_WIDTH * 0.8

	var speed: float
	var height: float
	var curl := 0.0
	match _kind:
		Kind.SHOT:
			speed = lerpf(15.0, 30.0, _power)
			height = lerpf(0.3, 2.0, _power) + maxf(0.0, _power - 0.8) * 5.0
		Kind.FINESSE:
			speed = lerpf(12.0, 21.0, _power)
			height = lerpf(0.5, 1.7, _power) + maxf(0.0, _power - 0.85) * 4.0
			curl = 6.0
		Kind.CHIP:
			speed = lerpf(7.0, 13.0, _power)
			height = lerpf(1.0, 2.0, _power) + maxf(0.0, _power - 0.6) * 3.0
		Kind.LOW_DRIVEN:
			speed = lerpf(18.0, 28.0, _power)
			height = 0.2
		Kind.LOW_FINESSE:
			speed = lerpf(15.0, 23.0, _power)
			height = 0.25
			curl = 5.0

	# Error from sprinting, shooting across the body, and power (more = wilder).
	var err_deg := 1.0 + 3.5 * speed_t + 4.0 * turn_t + 2.0 * _power * _power
	var target := Vector3(aim_x, height, GOAL_LINE_Z)
	var dist := _flat(target - b.position).length()
	target.x += tan(deg_to_rad(_rng.randfn(0.0, err_deg))) * dist
	target.y = maxf(0.1, target.y + _rng.randfn(0.0, 0.12 + 0.35 * speed_t))

	var dir := _flat(target - b.position).normalized()
	speed += _momentum(body, dir)
	var flight := dist / speed
	var extra := Vector3.ZERO
	if curl > 0.0:
		# Curl toward the middle of the goal: start outside the target, bend back in.
		var side := Vector3.UP.cross(dir)  # points to the shooter's left
		var sign := 1.0 if target.x < 0.0 else -1.0
		if absf(target.x) < 0.5:
			sign = 1.0
		# Left-side targets curl back toward +x, i.e. to the shooter's right.
		extra = side * (-sign) * curl
		b.curve = extra
		b.curve_time = flight
	b.velocity = BallPhysics.ballistic(b.position, target, flight, extra)
	return {"target": "goal x %.1f h %.1f" % [aim_x, height]}


func _momentum(body: PlayerStep.Body, dir: Vector3) -> float:
	return 0.3 * maxf(0.0, body.loco.velocity.dot(dir))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
