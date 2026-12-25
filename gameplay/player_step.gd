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
	## A pass being played with its action clip (PlayerState's KICK).
	var action := KickAction.new()
	## The foot whose contact phase the clock crossed this tick (-1: none).
	var crossed := -1


## stick: world XZ direction (length 0..1). Returns nothing; mutates body and ball.
static func tick(body: Body, ball: BallPhysics.BallState, stick: Vector3,
		gait: Locomotion.Gait, stopping: bool, stop_requested: bool,
		bounds: Rect2, t: MovementTuning, dt: float) -> void:
	var intended := stick * Locomotion.max_speed(gait, t)
	var floor_speed := body.dribble.carry_speed(body.position, body.loco, body.clock, stick, ball, t)
	body.dribble.step_facing = body.loco.facing
	var move := stick
	var move_gait := gait
	var turn_action: DragAction = body.dribble.hook if body.dribble.hook.drives_body() else body.dribble.drag
	var driven := body.action.drives_body() or turn_action.drives_body()
	if body.action.drives_body():
		# A standing pass: the clip's step in moves the player, so the plant foot
		# stays where it lands.
		body.loco.velocity = body.action.drive_velocity(body.loco.facing)
	elif driven:
		# A drag-back or hook turn: the player steps (or runs) in to the ball, then
		# the clip's own travel and turn move them, so the planted feet stay planted.
		body.loco.velocity = turn_action.drive(body.position, body.loco.velocity, ball.position, ball.velocity, dt)
		body.loco.facing = turn_action.facing
	elif body.dribble.mode == DribbleController.Mode.SLOWING:
		# Stick released mid-dribble: follow the ball until it is calmed at the feet.
		move = (body.dribble.slowing_velocity(body.position, ball, t) / t.sprint_speed).limit_length(1.0)
		move_gait = Locomotion.Gait.SPRINT
	elif body.dribble.mode == DribbleController.Mode.RECOVERING:
		# A missed touch: back to the ball at a pace a foot can take it from.
		move = (body.dribble.recover_velocity(body.position, body.loco, body.clock, intended, ball, t)
			/ t.sprint_speed).limit_length(1.0)
		move_gait = Locomotion.Gait.SPRINT
	else:
		# Dribbling: stay with the ball until a touch takes it the stick's way.
		var follow := body.dribble.follow_velocity(body.position, body.loco, body.clock, stick, intended, ball, t)
		if follow != Vector3.ZERO:
			move = (follow / t.sprint_speed).limit_length(1.0)
			move_gait = Locomotion.Gait.SPRINT
	if not driven:
		Locomotion.step(body.loco, move, move_gait, stopping, t, dt, floor_speed)

	var p := body.position + body.loco.velocity * dt
	p.x = clampf(p.x, bounds.position.x, bounds.end.x)
	p.z = clampf(p.z, bounds.position.y, bounds.end.y)
	body.position = Vector3(p.x, 0, p.z)
	var crossed := body.clock.advance(body.loco.speed(), gait == Locomotion.Gait.JOG, dt)
	body.crossed = crossed

	body.dribble.update(body.position, body.loco, body.clock, crossed, stick, intended,
		stop_requested, ball, t, dt, gait)
	var drag := body.dribble.drag
	if drag.in_control() and drag.clip_time == 0.0:
		# Started this tick: its turn begins from where the player faced, not
		# from where this tick's step had begun turning them.
		body.loco.facing = drag.facing
		body.loco.velocity = drag.facing * body.loco.velocity.dot(drag.facing)
	var hook := body.dribble.hook
	if hook.just_started():
		# The same for the hook turn (its first tick: the facing it set off from).
		body.loco.facing = hook.facing
	if body.dribble.has_ball():
		ball.holder = -1
	elif ball.holder == -1:
		ball.holder = 0
