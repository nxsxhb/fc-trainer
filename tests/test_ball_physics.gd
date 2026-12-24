extends "res://tests/test_case.gd"

const DT := 1.0 / 120.0


func _roll(b: BallPhysics.BallState, seconds: float) -> void:
	for i in int(round(seconds / DT)):
		BallPhysics.integrate(b, DT)


func test_touch_arrives_on_time() -> void:
	var b := BallPhysics.BallState.new()
	var target := Vector3(2.0, BallPhysics.RADIUS, -3.0)
	b.velocity = BallPhysics.touch_velocity(b.position, target, 0.5)
	_roll(b, 0.5)
	check_near(b.position.distance_to(target), 0.0, 0.05, "ball reaches target at t")


func test_short_touch_stops_at_target() -> void:
	var b := BallPhysics.BallState.new()
	var target := Vector3(0.1, BallPhysics.RADIUS, 0)
	b.velocity = BallPhysics.touch_velocity(b.position, target, 1.0)
	_roll(b, 2.0)
	check_near(b.position.distance_to(target), 0.0, 0.02, "short touch stops at target")
	check_near(b.velocity.length(), 0.0, 0.001, "ball at rest")


func test_rolling_distance_matches_formula() -> void:
	var b := BallPhysics.BallState.new()
	b.velocity = Vector3(5, 0, 0)
	_roll(b, 5.0)
	check_near(b.position.x, BallPhysics.rolling_distance(5.0), 0.05, "roll distance")


func test_dropped_ball_bounces_and_settles() -> void:
	var b := BallPhysics.BallState.new()
	b.position = Vector3(0, 2.0, 0)
	var peak_after_bounce := 0.0
	var bounced := false
	for i in 600:
		BallPhysics.integrate(b, DT)
		if b.velocity.y > 0:
			bounced = true
		if bounced:
			peak_after_bounce = maxf(peak_after_bounce, b.position.y)
	check(bounced, "ball bounced")
	check(peak_after_bounce < 2.0 * 0.5, "bounce loses height")
	check(b.on_ground(), "ball settles on ground")


func test_boards_reflect() -> void:
	var b := BallPhysics.BallState.new()
	b.position = Vector3(9.99, BallPhysics.RADIUS, 0)
	b.velocity = Vector3(4, 0, 0)
	BallPhysics.integrate(b, DT)
	BallPhysics.keep_in_bounds(b, Rect2(-10, -10, 20, 20))
	check(b.velocity.x < 0.0, "bounced back off the board")
