extends "res://tests/test_case.gd"
## Integration checks through PlayerStep (the same code path the game runs).
## Guards feel regressions like losing the ball on a straight run or a hard turn.

const FWD := Vector3(0, 0, -1)
const BOUNDS := Rect2(-1000, -1000, 2000, 2000)

var t := MovementTuning.new()


class Sim:
	var body := PlayerStep.Body.new()
	var ball := BallPhysics.BallState.new()
	var max_dist := 0.0
	var lost := false

	func _init(tuning: MovementTuning) -> void:
		ball.position = Vector3(0, BallPhysics.RADIUS, -tuning.foot_offset)
		body.dribble.mode = DribbleController.Mode.SETTLED

	func run(dir: Vector3, gait: Locomotion.Gait, seconds: float, tuning: MovementTuning,
			stop := false) -> void:
		var dt := 1.0 / 120.0
		for i in int(round(seconds * 120.0)):
			var stopping := stop and body.loco.speed() > 0.05
			PlayerStep.tick(body, ball, dir, gait, stopping, stop and i == 0, BOUNDS, tuning, dt)
			BallPhysics.integrate(ball, dt)
			max_dist = maxf(max_dist, dist())
			if not body.dribble.has_ball():
				lost = true

	func dist() -> float:
		return Vector3(ball.position.x - body.position.x, 0, ball.position.z - body.position.z).length()


func test_jog_dribble_keeps_ball_close() -> void:
	var s := Sim.new(t)
	s.run(FWD, Locomotion.Gait.JOG, 4.0, t)
	check(not s.lost, "never lost")
	check(s.max_dist < 1.3, "jog: ball never more than 1.3 m away (max %.2f)" % s.max_dist)
	check(s.body.dribble.touch_count >= 8, "touches happen regularly (%d)" % s.body.dribble.touch_count)


func test_sprint_dribble_keeps_possession() -> void:
	var s := Sim.new(t)
	s.run(FWD, Locomotion.Gait.SPRINT, 5.0, t)
	check(not s.lost, "never lost")
	check(s.max_dist < t.lose_ball_distance, "sprint: max %.2f m" % s.max_dist)


func test_releasing_sprint_keeps_possession() -> void:
	var s := Sim.new(t)
	s.run(FWD, Locomotion.Gait.SPRINT, 2.5, t)
	s.run(FWD, Locomotion.Gait.JOG, 2.0, t)
	check(not s.lost, "sprint -> jog keeps the ball (max %.2f m)" % s.max_dist)
	check_near(s.body.loco.speed(), t.jog_speed, 0.6, "settles back to jog pace")


func test_hard_turns_keep_possession() -> void:
	var s := Sim.new(t)
	s.run(FWD, Locomotion.Gait.SPRINT, 2.5, t)
	s.run(Vector3(1, 0, 0), Locomotion.Gait.SPRINT, 1.5, t)
	check(not s.lost, "keeps ball through a 90° turn at sprint")
	s.run(Vector3(-1, 0, 0), Locomotion.Gait.JOG, 1.5, t)
	check(not s.lost, "keeps ball through a 180° turn")


func test_stop_ball_settles_at_feet() -> void:
	var s := Sim.new(t)
	s.run(FWD, Locomotion.Gait.SPRINT, 2.0, t)
	s.run(Vector3.ZERO, Locomotion.Gait.JOG, 1.0, t, true)
	check(s.body.dribble.mode == DribbleController.Mode.SETTLED, "settled after stop ball")
	check_near(s.dist(), t.foot_offset, 0.1, "ball at the feet")
	check_near(s.body.loco.speed(), 0.0, 0.01, "player stopped")


func test_loose_ball_is_collected() -> void:
	var s := Sim.new(t)
	s.body.dribble.mode = DribbleController.Mode.LOOSE
	s.ball.position = Vector3(0, BallPhysics.RADIUS, -6)
	s.run(FWD, Locomotion.Gait.JOG, 2.0, t)
	check(s.body.dribble.has_ball(), "ran onto the loose ball and collected it")
