class_name PlayerState
extends RefCounted
## What the user's player is doing, owned in one place (movement Phase 1).
## TrainingPlayer asks it each tick which system drives the player, and every
## change of state goes through enter(), with the handover between the two:
## - MOVE, DRIBBLE, CLOSE_CONTROL, RECOVER: PlayerStep drives the player
##   (locomotion and the dribble). Which of the four follows the dribble's own
##   mode: no ball; dribbling (or slowing, stopping, settled); close control;
##   getting back to a missed ball.
## - SKILL: SkillSystem drives player and ball. It ends by handing the ball to
##   the dribble as a planned touch (DribbleController.hand_over).
## - KICK: a released ground pass with its action clip (KickAction), from the
##   release to the end of the follow-through. Until the contact the dribble
##   keeps the ball but leaves its next contact to the kick
##   (DribbleController.kick_next). At the contact frame the kick plays the ball
##   (KickSystem.contact), with the foot at it. No skill move starts meanwhile.
## - DRAG: the drag-back (DragAction, Stage A1), from its start to its
##   hand-back: PlayerStep moves the player by the clip, and the dribble's drag
##   plays the ball. A pass asked for meanwhile waits for the hand-back; no skill
##   move starts.
## - HOOK: the hook turn (HookAction, Stage A2), the same way.
## Receiving and trapping join in Phase 3.

enum State { MOVE, DRIBBLE, CLOSE_CONTROL, RECOVER, SKILL, KICK, DRAG, HOOK }
const NAMES := ["MOVE", "DRIBBLE", "CLOSE CONTROL", "RECOVER", "SKILL", "KICK", "DRAG BACK", "HOOK TURN"]

## A standing pass is played with the foot whose inside faces where it goes: the
## left foot when that is more than this (deg) right of the facing, else the right.
const LEFT_FOOT_FROM := 20.0
## On the move, the kicking foot's crossing is the kick's step if the action
## expected it within this (s) of this tick. Crossings of one foot are a stride
## (over 0.7 s) apart.
const STEP_SLACK := 0.1

var state: State = State.MOVE
var time := 0.0  ## s in this state
var last_change := ""  ## the last change, "FROM > TO"

var _last_stick := Vector3.ZERO  ## the last stick pushed (world)


func label() -> String:
	return NAMES[state]


func enter(s: State) -> void:
	if s == state:
		return
	last_change = "%s > %s" % [NAMES[state], NAMES[s]]
	state = s
	time = 0.0


## The state PlayerStep is in, from the dribble's own mode.
static func free_state(d: DribbleController) -> State:
	if not d.has_ball():
		return State.MOVE
	if d.drag.in_control():
		return State.DRAG
	if d.hook.in_control():
		return State.HOOK
	if d.cc.active:
		return State.CLOSE_CONTROL
	if d.mode == DribbleController.Mode.RECOVERING:
		return State.RECOVER
	return State.DRIBBLE


## After a tick of PlayerStep: the dribble's state, unless a kick is on.
func settle(body: PlayerStep.Body) -> void:
	if state != State.KICK:
		enter(free_state(body.dribble))


## The stick PlayerStep gets this tick (stick: the player's). A pass on its way
## to the ball holds it: standing, at none (the clip moves the player); on the
## move, at the way the player was going if the stick is let go, so that the
## dribble's next touch, which the kick takes, still comes. A pass released on
## the move is played in stride.
func stick_for(body: PlayerStep.Body, kicks: KickSystem, stick: Vector3) -> Vector3:
	if body.action.holds_stick():
		return Vector3.ZERO
	if stick.length_squared() > 0.0001:
		_last_stick = stick
		return stick
	if state == State.KICK and kicks.awaiting and _on_the_move(body.dribble):
		return _last_stick
	return stick


## The KICK state's tick, after PlayerStep's and KickSystem's:
## - A pass just released (KickSystem.awaiting) gets its action. Standing, with
##   the ball settled at the feet, the action times itself. On the run it takes
##   the first step whose foot can reach the ball (_step_for), at least
##   KickAction.MIN_LEAD away; until there is one, it waits. With no foot coming
##   to the ball (it is being slowed or trapped, or is loose) the pass keeps the
##   old wind-up (KickSystem.fallback).
## - Up to the contact, the action follows that step. At the contact (the foot
##   comes through, or the dribble's touch there comes due) the kick plays the
##   ball.
## - It is called off (back to the wind-up) if the ball can no longer be met
##   that way, or no contact comes within KickAction.WAIT of the release.
## - After the contact (standing) a push of the stick hands the player back.
func kick(body: PlayerStep.Body, ball: TrainingBall, kicks: KickSystem, stick: Vector3,
		t: MovementTuning, dt: float) -> void:
	var a := body.action
	var d := body.dribble
	if d.drag.in_control() or d.hook.in_control():
		return  # a pass asked for now is played once the drag-back or hook turn hands back
	if kicks.awaiting:
		enter(State.KICK)
		if not a.active:
			if time > KickAction.WAIT:
				_call_off(body, kicks)
			else:
				_start(body, ball, kicks)
	if state != State.KICK:
		return
	if a.active and not a.contacted:
		if not kicks.awaiting or time > KickAction.WAIT or not _can_meet(a, d):
			_call_off(body, kicks)
		elif a.standing:
			var b := ball.state.position + ball.state.velocity * maxf(a.eta, 0.0)
			a.ball_at = Vector3(b.x, 0.0, b.z)
			if a.eta <= dt * 0.5:
				_play(body, ball, kicks, t, dt)
		elif d.kick_due or (body.crossed == a.foot and a.eta < dt + STEP_SLACK):
			_play(body, ball, kicks, t, dt)  # the step's foot has come through
		else:
			_track(body, ball, dt)
	elif a.active and a.contacted and stick.length_squared() > 0.0001:
		a.release()
	if a.active:
		a.advance(dt)
	if not a.active and not kicks.awaiting:
		d.kick_next = false
		enter(free_state(d))


func _start(body: PlayerStep.Body, ball: TrainingBall, kicks: KickSystem) -> void:
	var a := body.action
	var d := body.dribble
	if d.mode == DribbleController.Mode.SETTLED:
		if body.loco.speed() < KickAction.STAND_SPEED:  # else: wait until standing
			a.start_standing(_standing_foot(body.loco.facing, kicks.pass_dir(body.position)),
				body.position, body.loco.facing, ball.state.position)
			d.kick_next = true
	elif _on_the_move(d):
		if d.next_foot >= 0 and d.next_eta < KickAction.MIN_LEAD:
			return  # a touch is about to be taken: the kick takes a later step
		var c := _step_for(a, d, 0.0)
		if not c.is_empty():
			a.start_run(c[1], c[0], c[2])
			d.kick_next = true
		elif d.next_foot >= 0:
			a.start_run(d.next_foot, d.next_eta, _ahead(body))
			d.kick_next = true
	else:
		kicks.fallback()


## On the move, before the contact: which step the kick takes, and when.
func _track(body: PlayerStep.Body, ball: TrainingBall, dt: float) -> void:
	var a := body.action
	var d := body.dribble
	var c := _step_for(a, d, dt)
	if c.is_empty():
		if d.next_foot < 0:
			return  # nothing expected this tick: the clip holds
		c = [d.next_eta, d.next_foot, _ahead(body)]
	var eta: float = c[0]
	a.track(c[1], eta, c[2], ball.state.position + ball.state.velocity * eta,
		body.position + body.loco.velocity * eta, body.loco.facing)


## The step a kick on the move takes, from the dribble's forecast (empty if it
## has none): the first foot crossing at least KickAction.MIN_LEAD away at which
## the ball is within that foot's reach, whether or not the dribble's rhythm
## would take a touch there (at a sprint it lets several steps go by). Once the
## swing is on show, the crossing of its foot nearest the one it is timed for.
static func _step_for(a: KickAction, d: DribbleController, dt: float) -> Array:
	var best: Array = []
	for c: Array in d.forecast:
		if a.shown():
			if c[1] == a.foot and (best.is_empty() or absf(c[0] - (a.eta - dt)) < absf(best[0] - (a.eta - dt))):
				best = c
		elif c[0] >= KickAction.MIN_LEAD and DribbleController.reaches(c, KickAction.STRETCH):
			return c
	return best


## The foot is at the ball: the kick plays it, and the clip is at its contact
## frame. The ball is where the last tick left it; the body has already taken
## this tick's step, so the contact is drawn with it a step back.
func _play(body: PlayerStep.Body, ball: TrainingBall, kicks: KickSystem, t: MovementTuning,
		dt: float) -> void:
	var a := body.action
	if not a.standing and body.dribble.kick_due and body.dribble.kick_foot >= 0:
		a.foot = body.dribble.kick_foot  # the touch came to the other foot after all
	var at := ball.state.position
	kicks.contact(body, ball, t)
	a.contact(at, body.position - body.loco.velocity * dt, body.loco.facing)


## No contact this way: the clip fades out and the pass keeps the old wind-up.
func _call_off(body: PlayerStep.Body, kicks: KickSystem) -> void:
	body.action.cancel()
	body.dribble.kick_next = false
	kicks.fallback()


## The action can still meet the ball: standing, it lies at the feet; on the
## move, the dribble's touches go on.
static func _can_meet(a: KickAction, d: DribbleController) -> bool:
	if a.standing:
		return d.mode == DribbleController.Mode.SETTLED
	return _on_the_move(d)


## The dribble is taking touches as the player runs.
static func _on_the_move(d: DribbleController) -> bool:
	return d.mode == DribbleController.Mode.DRIBBLING or d.mode == DribbleController.Mode.RECOVERING


## How far ahead of the body the ball will be at the dribble's next touch.
static func _ahead(body: PlayerStep.Body) -> float:
	if body.dribble.cc.active:
		return body.dribble.cc.end_offset().x
	return GaitClock.contact_distance(body.clock.posture)


static func _standing_foot(facing: Vector3, aim: Vector3) -> int:
	if aim != Vector3.ZERO and facing.signed_angle_to(aim, Vector3.UP) < -deg_to_rad(LEFT_FOOT_FROM):
		return GaitClock.Foot.LEFT
	return GaitClock.Foot.RIGHT
