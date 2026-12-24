extends "res://tests/test_case.gd"

const DT := 1.0 / 120.0
const FWD := Vector3(0, 0, -1)

var t := MovementTuning.new()


func _run(s: Locomotion.State, dir: Vector3, gait: Locomotion.Gait, seconds: float) -> void:
	for i in int(round(seconds / DT)):
		Locomotion.step(s, dir, gait, false, t, DT)


func test_reaches_jog_speed_quickly() -> void:
	var s := Locomotion.State.new()
	_run(s, FWD, Locomotion.Gait.JOG, 0.5)
	check_near(s.speed(), t.jog_speed, 0.01, "jog speed within 0.5 s")


func test_sprint_takes_longer_than_jog() -> void:
	var s := Locomotion.State.new()
	_run(s, FWD, Locomotion.Gait.SPRINT, 0.5)
	check(s.speed() < t.sprint_speed - 0.5, "not at full sprint after 0.5 s")
	_run(s, FWD, Locomotion.Gait.SPRINT, 1.5)
	check_near(s.speed(), t.sprint_speed, 0.01, "full sprint after 2 s")


func test_release_stops_fast() -> void:
	var s := Locomotion.State.new()
	_run(s, FWD, Locomotion.Gait.SPRINT, 2.0)
	_run(s, Vector3.ZERO, Locomotion.Gait.JOG, 0.5)
	check_near(s.speed(), 0.0, 0.001, "stopped within 0.5 s of releasing")


func test_turn_is_slower_at_sprint() -> void:
	var slow := Locomotion.State.new()
	var fast := Locomotion.State.new()
	_run(fast, FWD, Locomotion.Gait.SPRINT, 2.0)
	var right := Vector3(1, 0, 0)
	Locomotion.step(slow, right, Locomotion.Gait.JOG, false, t, DT)
	Locomotion.step(fast, right, Locomotion.Gait.SPRINT, false, t, DT)
	check(FWD.angle_to(slow.facing) > FWD.angle_to(fast.facing), "standing turn rotates more per tick")


func test_reversal_at_sprint_brakes_then_recovers() -> void:
	var s := Locomotion.State.new()
	_run(s, FWD, Locomotion.Gait.SPRINT, 2.0)
	var min_speed := INF
	for i in 120:
		Locomotion.step(s, -FWD, Locomotion.Gait.SPRINT, false, t, DT)
		min_speed = minf(min_speed, s.speed())
	check(min_speed < t.sprint_speed * 0.6, "180° turn at sprint costs speed")
	check(s.facing.dot(-FWD) > 0.999, "facing reversed within 1 s")


func test_stop_ball_brakes_harder() -> void:
	var a := Locomotion.State.new()
	var b := Locomotion.State.new()
	_run(a, FWD, Locomotion.Gait.SPRINT, 2.0)
	_run(b, FWD, Locomotion.Gait.SPRINT, 2.0)
	for i in 12:
		Locomotion.step(a, Vector3.ZERO, Locomotion.Gait.JOG, false, t, DT)
		Locomotion.step(b, Vector3.ZERO, Locomotion.Gait.JOG, true, t, DT)
	check(b.speed() < a.speed(), "stopping decelerates faster than releasing")
