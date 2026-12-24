class_name SkillMove
extends RefCounted
## A skill move being performed. Like FC, the move is choreographed: player
## position, facing and the ball follow fixed curves until it ends, then normal
## control resumes. Numbers are simulator estimates (FC publishes none).
##
## Roulette = two sole drags. Foot A (the side you move to) steps on the ball and
## pulls it back and across while the body turns its back to the defender; foot B
## then rolls it on as the 360° completes. Entry momentum carries through the move
## (decaying), and part of it is kept on exit, so it doesn't stop you dead.

const EXIT_RATIO := 0.45  ## share of entry speed still carried at the end
const CONTACT_A := Vector2(0.08, 0.45)  ## progress range: first sole on the ball
const CONTACT_B := Vector2(0.52, 0.90)  ## second sole on the ball

var display_name := ""
var duration := 0.7
var elapsed := 0.0

var _start_pos: Vector3
var _ball_start: Vector3
var _facing: Vector3
var _right: Vector3
var _side := 1.0
var _v0 := 0.0  # entry speed along the facing
var _lateral := 1.3  # m sideways
var _forward := 0.35  # m forwards from the footwork itself


## side: +1 = to the player's right (spins clockwise seen from above), -1 = left.
static func roulette(side: float, pos: Vector3, facing: Vector3, ball_pos: Vector3,
		entry_velocity: Vector3, label: String, t: MovementTuning) -> SkillMove:
	var m := SkillMove.new()
	m.display_name = label
	m._side = side
	m._start_pos = pos
	m._ball_start = ball_pos
	m._facing = facing.normalized()
	m._right = m._facing.cross(Vector3.UP)
	m._v0 = maxf(0.0, entry_velocity.dot(m._facing))
	# A little quicker from a run than from standing.
	m.duration = lerpf(0.70, 0.58, clampf(m._v0 / t.sprint_speed, 0.0, 1.0))
	return m


func progress() -> float:
	return elapsed / duration


## Which foot is on the ball right now: +1 right, -1 left, 0 none.
func contact_foot() -> int:
	var u := progress()
	if u >= CONTACT_A.x and u <= CONTACT_A.y:
		return int(_side)
	if u >= CONTACT_B.x and u <= CONTACT_B.y:
		return -int(_side)
	return 0


## Returns true when the move has finished.
func step(body: PlayerStep.Body, ball: BallPhysics.BallState, t: MovementTuning, dt: float) -> bool:
	elapsed = minf(elapsed + dt, duration)
	var u := elapsed / duration

	# Momentum: speed decays linearly from entry speed to EXIT_RATIO of it.
	var drift := _v0 * duration * (u - (1.0 - EXIT_RATIO) * u * u * 0.5)
	var body_lat := smoothstep(0.0, 1.0, u)
	var pos := _start_pos + _right * (_lateral * _side * body_lat) + _facing * (_forward * body_lat + drift)
	body.loco.velocity = (pos - body.position) / dt
	body.position = pos
	# The spin is driven by the two drags: 180° per sole.
	var spin := 0.5 * smoothstep(0.05, 0.47, u) + 0.5 * smoothstep(0.50, 0.92, u)
	body.loco.facing = _facing.rotated(Vector3.UP, -_side * TAU * spin)

	# Ball: moves sideways only while a sole is on it, and is pulled back behind
	# the body mid-spin (shielded from the defender in front), then out in front.
	var drag := 0.5 * smoothstep(CONTACT_A.x, CONTACT_A.y, u) + 0.5 * smoothstep(CONTACT_B.x, CONTACT_B.y, u)
	var fwd := t.foot_offset * (1.0 - 1.6 * sin(PI * u))
	var ideal := pos + _facing * fwd + _right * (_side * _lateral * (drag - body_lat))
	var carried := _ball_start + _facing * drift  # where the ball was, carried on
	var bp := carried.lerp(ideal, smoothstep(0.0, 0.25, u))
	ball.position = Vector3(bp.x, BallPhysics.RADIUS, bp.z)
	ball.velocity = Vector3.ZERO
	ball.clear_spin()

	if elapsed >= duration:
		var exit := _facing * maxf(_v0 * EXIT_RATIO, 1.5)
		body.loco.facing = _facing
		body.loco.velocity = exit
		ball.velocity = exit
		return true
	return false
