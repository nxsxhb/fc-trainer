class_name PlayerStep
extends RefCounted
## One physics tick of a ball-carrying player: locomotion, position, gait clock,
## dribbling. Pure (no nodes): TrainingPlayer calls it in the game, tests call it
## headless, so both run the same code path.


class Body:
	var position := Vector3.ZERO
	var loco := Locomotion.State.new()
	var dribble := DribbleController.new()
	## The stride rhythm: dribble touches and the run animation both follow it.
	var clock := GaitClock.new()


## stick: world XZ direction (length 0..1). Returns nothing; mutates body and ball.
static func tick(body: Body, ball: BallPhysics.BallState, stick: Vector3,
		gait: Locomotion.Gait, stopping: bool, stop_requested: bool,
		bounds: Rect2, t: MovementTuning, dt: float) -> void:
	var intended := stick * Locomotion.max_speed(gait, t)
	var floor_speed := body.dribble.carry_speed(body.position, body.loco, body.clock, stick, ball, t)
	var move := stick
	var move_gait := gait
	if body.dribble.mode == DribbleController.Mode.SLOWING:
		# Stick released mid-dribble: follow the ball until it is calmed at the feet.
		move = (body.dribble.slowing_velocity(body.position, ball, t) / t.sprint_speed).limit_length(1.0)
		move_gait = Locomotion.Gait.SPRINT
	else:
		# Dribbling: stay with the ball until a touch takes it the stick's way.
		var follow := body.dribble.follow_velocity(body.position, body.loco, body.clock, stick, intended, ball, t)
		if follow != Vector3.ZERO:
			move = (follow / t.sprint_speed).limit_length(1.0)
			move_gait = Locomotion.Gait.SPRINT
	Locomotion.step(body.loco, move, move_gait, stopping, t, dt, floor_speed)

	var p := body.position + body.loco.velocity * dt
	p.x = clampf(p.x, bounds.position.x, bounds.end.x)
	p.z = clampf(p.z, bounds.position.y, bounds.end.y)
	body.position = Vector3(p.x, 0, p.z)
	var crossed := body.clock.advance(body.loco.speed(), gait == Locomotion.Gait.JOG, dt)

	body.dribble.update(body.position, body.loco, body.clock, crossed, stick, intended,
		stop_requested, ball, t, dt)
	if body.dribble.has_ball():
		ball.holder = -1
	elif ball.holder == -1:
		ball.holder = 0
