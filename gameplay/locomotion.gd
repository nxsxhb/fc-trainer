class_name Locomotion
extends RefCounted
## Pure player-movement model. No nodes, so it can be unit-tested headless.
## The player runs where they face; facing turns toward the stick at a
## speed-dependent rate, and sharp turns at speed cost speed.

enum Gait { JOG, CONTROLLED_SPRINT, SPRINT }


class State:
	var velocity: Vector3 = Vector3.ZERO  # XZ plane, y always 0
	var facing: Vector3 = Vector3(0, 0, -1)  # unit vector, XZ plane

	func speed() -> float:
		return velocity.length()


static func max_speed(gait: Gait, t: MovementTuning) -> float:
	match gait:
		Gait.SPRINT:
			return t.sprint_speed
		Gait.CONTROLLED_SPRINT:
			return t.controlled_sprint_speed
	return t.jog_speed


## move_dir: world-space XZ direction from the stick, length 0..1.
## stopping: stop-ball braking is active.
## speed_floor: minimum target speed while the stick is held (used so a dribbler
## keeps pace with their own touch after releasing sprint).
static func step(s: State, move_dir: Vector3, gait: Gait, stopping: bool,
		t: MovementTuning, dt: float, speed_floor := 0.0) -> void:
	var speed := s.speed()
	var target_speed := 0.0
	var mag := clampf(move_dir.length(), 0.0, 1.0)

	if mag > 0.01 and not stopping:
		var dir := move_dir / move_dir.length()
		var angle := s.facing.signed_angle_to(dir, Vector3.UP)
		var speed_t := clampf(speed / t.sprint_speed, 0.0, 1.0)
		var rate := deg_to_rad(lerpf(t.turn_rate_slow, t.turn_rate_fast, speed_t))
		var turn := clampf(angle, -rate * dt, rate * dt)
		s.facing = s.facing.rotated(Vector3.UP, turn).normalized()

		target_speed = max_speed(gait, t) * mag
		target_speed *= sharp_turn_factor(absf(angle), t)
		target_speed = maxf(target_speed, minf(speed_floor, t.sprint_speed))

	if target_speed > speed:
		var accel := t.accel_low_speed if speed < t.jog_speed else t.accel_high_speed
		speed = minf(target_speed, speed + accel * dt)
	else:
		var d := t.stop_decel if stopping else t.decel
		speed = maxf(target_speed, speed - d * dt)

	s.velocity = s.facing * speed


## 1.0 for gentle turns, down to sharp_turn_min_speed_factor at 180°.
static func sharp_turn_factor(abs_angle: float, t: MovementTuning) -> float:
	var start := deg_to_rad(t.sharp_turn_angle)
	if abs_angle <= start:
		return 1.0
	var k := (abs_angle - start) / (PI - start)
	return lerpf(1.0, t.sharp_turn_min_speed_factor, clampf(k, 0.0, 1.0))
