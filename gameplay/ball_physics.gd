class_name BallPhysics
extends RefCounted
## Pure ball simulation (no engine physics): gravity, bounce, rolling friction,
## and the touch solver used by dribbling. No nodes, unit-testable headless.
## Spin and curve arrive with passing and shooting in M2.

const RADIUS := 0.11
const GRAVITY := 9.81
const ROLLING_DECEL := 1.6  # m/s² on grass
const RESTITUTION := 0.55
const BOUNCE_FRICTION := 0.85  # horizontal speed kept on each bounce
const MIN_BOUNCE_SPEED := 0.6  # below this vertical speed the ball settles


class BallState:
	var position: Vector3 = Vector3(0, RADIUS, 0)
	var velocity: Vector3 = Vector3.ZERO
	## Who has the ball: 0 = nobody (loose), -1 = the user, n > 0 = teammate n.
	var holder := 0
	## Sideways acceleration from spin (finesse curl), applied for curve_time s.
	var curve := Vector3.ZERO
	var curve_time := 0.0

	func on_ground() -> bool:
		return position.y <= RADIUS + 0.001 and velocity.y <= 0.0

	func clear_spin() -> void:
		curve = Vector3.ZERO
		curve_time = 0.0


## Launch velocity that reaches `to` after `time` s under gravity plus an optional
## constant extra acceleration (curl). Exact for the integrator's flight phase.
static func ballistic(from: Vector3, to: Vector3, time: float, extra := Vector3.ZERO) -> Vector3:
	var accel := Vector3(0, -GRAVITY, 0) + extra
	return (to - from - 0.5 * accel * time * time) / time


static func integrate(b: BallState, dt: float) -> void:
	if b.curve_time > 0.0:
		b.velocity += b.curve * dt
		b.curve_time -= dt
	if b.on_ground():
		b.position.y = RADIUS
		b.velocity.y = 0.0
		var h := Vector3(b.velocity.x, 0, b.velocity.z)
		var spd := h.length()
		if spd > 0.0:
			var new_spd := maxf(0.0, spd - ROLLING_DECEL * dt)
			h *= new_spd / spd
		b.velocity = h
		b.position += b.velocity * dt
		return

	b.velocity.y -= GRAVITY * dt
	b.position += b.velocity * dt
	if b.position.y < RADIUS:
		b.position.y = RADIUS
		if -b.velocity.y > MIN_BOUNCE_SPEED:
			b.velocity.y = -b.velocity.y * RESTITUTION
			b.velocity.x *= BOUNCE_FRICTION
			b.velocity.z *= BOUNCE_FRICTION
		else:
			b.velocity.y = 0.0


## Ground velocity that rolls the ball from `from` to `to`, arriving after `time` s.
## If the distance is too short to still be rolling then, the ball stops at `to`.
static func touch_velocity(from: Vector3, to: Vector3, time: float) -> Vector3:
	var delta := Vector3(to.x - from.x, 0, to.z - from.z)
	var d := delta.length()
	if d < 0.0001:
		return Vector3.ZERO
	var dir := delta / d
	var v0: float
	if d >= 0.5 * ROLLING_DECEL * time * time:
		v0 = d / time + 0.5 * ROLLING_DECEL * time
	else:
		v0 = sqrt(2.0 * ROLLING_DECEL * d)
	return dir * v0


static func rolling_distance(speed: float) -> float:
	return speed * speed / (2.0 * ROLLING_DECEL)


## Bounce off the training-area boards. bounds is the XZ rectangle (x, z).
static func keep_in_bounds(b: BallState, bounds: Rect2) -> void:
	var min_x := bounds.position.x + RADIUS
	var max_x := bounds.end.x - RADIUS
	var min_z := bounds.position.y + RADIUS
	var max_z := bounds.end.y - RADIUS
	if b.position.x < min_x:
		b.position.x = min_x
		b.velocity.x = absf(b.velocity.x) * 0.5
	elif b.position.x > max_x:
		b.position.x = max_x
		b.velocity.x = -absf(b.velocity.x) * 0.5
	if b.position.z < min_z:
		b.position.z = min_z
		b.velocity.z = absf(b.velocity.z) * 0.5
	elif b.position.z > max_z:
		b.position.z = max_z
		b.velocity.z = -absf(b.velocity.z) * 0.5
