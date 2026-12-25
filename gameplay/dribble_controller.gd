class_name DribbleController
extends RefCounted
## Possession and dribble touches. Pure logic over Locomotion.State, GaitClock
## and BallState.
##
## The ball is not glued to the foot, and a foot never plays it from a distance:
## a touch happens when the ball is at the swing foot as that foot comes through
## (its contact phase on the gait clock). Each touch rolls the ball on to meet a
## foot again some steps later, as many as the gait calls for (see _steps_for):
## sprint knocks run further ahead than jog touches, and controlled sprint keeps
## the ball tightest. In between, the ball rolls freely under
## BallPhysics, and the clock's timing is nudged so that a foot comes through
## just as the ball arrives. A sharp stick change brings an "effort touch" in the
## new direction (FC26 adds effort touches on drastic turns), taken by the next
## foot to come forward. With no stick input and low speed, the ball settles at
## the feet. At a slow stick pace, close control (CloseControl) takes over the
## touches: their timing and place come from a football mocap clip's contacts.

## SLOWING: stick released mid-dribble. The ball keeps some momentum; the player
## follows it and calms it to rest at the feet over a couple of steps.
## RECOVERING: a touch was missed and the ball got away from the feet (behind
## them, or beside them closer than they can turn at their speed). The player
## goes back to it at a pace a foot can take it from, no faster than lets them
## turn onto it, and the next foot to come forward plays it on.
enum Mode { LOOSE, DRIBBLING, SETTLED, STOPPING, SLOWING, RECOVERING }

## A foot coming through takes the ball when the ball's centre is up to SLACK
## beyond the contact distance, or nearer in down to MIN_REACH (m). Up to STRETCH
## beyond it, the foot stretches for the ball when waiting a step would bring it
## more than CROWD inside the contact distance.
const SLACK := 0.06
const STRETCH := 0.14
const CROWD := 0.2
const MIN_REACH := 0.22
## Widest the ball may be to the side for a foot to take it (m).
const SIDE_REACH := 0.38
## An effort touch is taken by the next foot that is forward in its swing (this
## part of the cycle before its contact phase): at least EFFORT_LEAD s ahead, so
## the foot can be brought onto the ball, and at most EFFORT_MAX_WAIT s.
const SWING_WINDOW := 0.27
const EFFORT_LEAD := 0.1
const EFFORT_MAX_WAIT := 0.24
## Shortest time between two touches (s).
const MIN_GAP := 0.15
## Chasing a ball that ran further ahead than the touch planned: close the gap
## over about this long (s).
const CATCH_TIME := 0.7
## The forecast of the run: how far ahead it looks (s), and its step (s).
const HORIZON := 2.6
const FORECAST_DT := 1.0 / 40.0
## After a skill move, the first foot to meet the ball is at least this far off
## (s): time for a foot to come through, and no hard knock to get it there.
const HANDOVER_LEAD := 0.25
## RECOVERING: slowest pace while going back to the ball (m/s), so the player
## keeps turning onto it and a foot keeps coming through.
const RECOVER_CREEP := 0.3

var mode: Mode = Mode.LOOSE
var touch_timer := 0.0
var effort_cooldown := 0.0
var touch_count := 0
var last_touch := ""
var no_collect_timer := 0.0  # after a pass or shot, don't instantly re-collect it

## For the animation: the touch the dribble expects next, by which foot
## (GaitClock.Foot, -1 for none) and in how many seconds.
var next_foot := -1
var next_eta := INF
## The last touch: a serial number that counts up, its foot (-1: none shown, as
## when collecting a loose ball) and the ball's centre when it was played.
var touch_serial := 0
var touch_foot := -1
var touch_point := Vector3.ZERO
## Close control: slow dribbling with mocap footwork (see CloseControl).
var cc := CloseControl.new()
## The next contact belongs to a kick (PlayerState's KICK). The touch that comes
## next is planned and timed as usual, but not played: kick_due goes true on
## its tick instead, by kick_foot, for the kick to play the ball. A settled ball
## is left lying meanwhile.
var kick_next := false
var kick_due := false
var kick_foot := -1
## This tick's forecast of the next foot crossings while dribbling (empty in
## other modes): [s from now, foot, ball ahead, ball to the right, contact
## distance] each (see _run_ahead). The kick picks its step from it.
var forecast: Array = []
## The drag-back (DragAction, movement Stage A1): the stick pulled back at
## walking pace or slower. While it has the ball, it plays it at its markers
## (see _drag) and the dribble's own touches wait.
var drag := DragAction.new()
## The hook turn (HookAction, movement Stage A2): the stick pulled back on the
## run. Its hook is the next planned touch; while it has the ball, it plays it at
## its markers (see _hook) and the dribble's own touches wait.
var hook := HookAction.new()
## The facing before this tick's locomotion step (PlayerStep sets it; zero:
## unknown). That step has already begun turning the body toward the stick, so
## a drag-back plans its own turn from here.
var step_facing := Vector3.ZERO

var _effort_due := -1.0  # >= 0: an effort touch is taken in this many seconds
var _effort_foot := -1
var _planned_peak := 0.0  # furthest ahead of the body the current knock runs (m)
## Where the current knock expects the player when the ball comes back to the
## foot, along which direction, and in how many seconds (< 0: no plan).
var _meet_point := Vector3.ZERO
var _meet_dir := Vector3.ZERO
var _meet_time := -1.0
var _plan_dir := Vector3.ZERO  # stick direction the last touch played the ball for
var _next_kind := "touch"
var _handover := false  # a skill move has just released the ball (see hand_over)
var _retime := false  # the run cycle has just been swapped (see retime)
var _gait: Locomotion.Gait = Locomotion.Gait.JOG  # the gait held this tick (see _steps_for)
var _drag_wait := 0.0  # s before another drag-back may start (one was just called off)
var _hook_wait := 0.0  # the same for the hook turn
var _hook_held := 0.0  # s the hook turn has been waiting for the next touch to come in range


func has_ball() -> bool:
	return mode != Mode.LOOSE


## A skill move has finished and released the ball (SkillSystem): the next
## update plays it on as a planned touch on the stick's run, so a foot meets it
## again. The knock plan from before the move is dropped: the move took the ball
## somewhere else, and its timers stood still while it ran.
func hand_over() -> void:
	mode = Mode.DRIBBLING
	touch_timer = 0.0
	_effort_due = -1.0
	_meet_time = -1.0
	_plan_dir = Vector3.ZERO
	_handover = true


## The run cycle has been swapped for the other clips (F4): its rhythm no longer
## fits the touch in play, so the next update sets it afresh, as when close
## control hands back (see _rephase). The swap itself hides the jump.
func retime() -> void:
	_retime = true


## The ball is out of play (in the net, which stops it dead, so no touch could
## roll it on to a foot): possession ends and it is not collected again while
## this is called, until the restart.
func out_of_play(clock: GaitClock) -> void:
	no_collect_timer = maxf(no_collect_timer, 0.1)
	if mode == Mode.LOOSE:
		return
	mode = Mode.LOOSE
	last_touch = "in the net"
	_effort_due = -1.0
	next_foot = -1
	end_close_control(clock)
	drag.cancel()
	hook.cancel()


## The ball has been passed or shot: let it go.
func release() -> void:
	mode = Mode.LOOSE
	no_collect_timer = 0.35
	last_touch = "kick"
	_effort_due = -1.0
	next_foot = -1
	cc.active = false
	kick_next = false
	drag.cancel()
	hook.cancel()


## player_pos: body centre on the ground. clock: the player's gait clock, already
## advanced this tick; crossed: the foot that passed its contact phase in it, or -1.
## stick_dir: world XZ direction, length 0..1. intended_velocity: stick direction
## times the gait's max speed (used to predict). gait: the sprint button held,
## which sets the touch rhythm (see _steps_for).
func update(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock, crossed: int,
		stick_dir: Vector3, intended_velocity: Vector3, stop_requested: bool,
		ball: BallPhysics.BallState, t: MovementTuning, dt: float,
		gait: Locomotion.Gait = Locomotion.Gait.JOG) -> void:
	_gait = gait
	touch_timer -= dt
	effort_cooldown -= dt
	no_collect_timer -= dt
	_meet_time -= dt
	next_foot = -1
	next_eta = INF
	kick_due = false
	forecast = []
	var handover := _handover
	_handover = false
	var retime := _retime
	_retime = false
	_drag_wait -= dt
	_hook_wait -= dt
	if drag.active and not drag.in_control():
		drag.advance(dt)  # handed back or called off: the clip plays out
	if hook.active and not hook.in_control():
		hook.advance(dt)

	var to_ball := _flat(ball.position - player_pos)
	var dist := to_ball.length()
	var has_stick := stick_dir.length_squared() > 0.0001
	var ball_low := ball.position.y < 0.5
	if cc.active and (mode != Mode.DRIBBLING or not ball_low):
		end_close_control(clock)

	if mode == Mode.LOOSE:
		if dist <= t.collect_distance and ball_low and no_collect_timer <= 0.0 and ball.holder == 0:
			mode = Mode.DRIBBLING
			_touch(player_pos, loco, clock, intended_velocity, ball, t, -1, "collect")
		return

	if dist > t.lose_ball_distance:
		mode = Mode.LOOSE
		last_touch = "lost"
		_effort_due = -1.0
		drag.cancel()
		hook.cancel()
		return

	if drag.in_control():
		_drag(player_pos, has_stick, ball, t, dt)
		return
	if hook.in_control():
		_hook(player_pos, has_stick, ball, t, dt)
		return

	if stop_requested and (mode == Mode.DRIBBLING or mode == Mode.SLOWING or mode == Mode.RECOVERING):
		mode = Mode.STOPPING
		_effort_due = -1.0
	if mode != Mode.DRIBBLING:
		_plan_dir = Vector3.ZERO  # the ball is being calmed: no knock in play

	match mode:
		Mode.STOPPING:
			# Trap: the player reaches for the ball and kills its pace.
			var k := exp(-10.0 * dt)
			ball.velocity.x *= k
			ball.velocity.z *= k
			_pull_to_foot(player_pos, loco, ball, t, dt, 6.0)
			if has_stick:
				mode = Mode.DRIBBLING
				touch_timer = 0.0
			elif loco.speed() < 0.3:
				mode = Mode.SETTLED
				last_touch = "stop"
		Mode.SETTLED:
			if has_stick:
				mode = Mode.DRIBBLING
				if _start_drag(player_pos, loco, clock, stick_dir, ball):
					return
				_next_kind = "start"
				# Setting off: the right foot's first step plays the ball.
				if loco.speed() < 0.4:
					clock.cue(GaitClock.Foot.RIGHT, 0.14)
			elif not kick_next:
				_pull_to_foot(player_pos, loco, ball, t, dt, 14.0)
		Mode.SLOWING:
			if has_stick:
				mode = Mode.DRIBBLING
				return
			var k := exp(-t.release_ball_damping * dt)
			ball.velocity.x *= k
			ball.velocity.z *= k
			var ball_speed := _flat(ball.velocity).length()
			if ball_speed < 0.3 and dist <= t.foot_offset + 0.35:
				mode = Mode.SETTLED
				last_touch = "settle"
		Mode.DRIBBLING:
			if not has_stick:
				mode = Mode.SLOWING
				_effort_due = -1.0
				return
			if not ball_low:
				return
			if handover:
				_hand_over_touch(player_pos, loco, clock, intended_velocity, ball, t)
			elif not cc.active and _missed(player_pos, loco, ball, t):
				mode = Mode.RECOVERING
				_meet_time = -1.0
				_plan_dir = Vector3.ZERO
				_recover(player_pos, loco, clock, stick_dir, intended_velocity, ball, t, dt)
			else:
				_dribble(player_pos, loco, clock, crossed, stick_dir, intended_velocity, ball, t, dt, retime)
		Mode.RECOVERING:
			if not has_stick:
				mode = Mode.SLOWING
				_effort_due = -1.0
				return
			if ball_low:
				_recover(player_pos, loco, clock, stick_dir, intended_velocity, ball, t, dt)


## While SLOWING: the velocity that brings the player up to the ball so it ends
## at the feet: match the ball's pace, plus close the remaining gap.
func slowing_velocity(player_pos: Vector3, ball: BallPhysics.BallState,
		t: MovementTuning) -> Vector3:
	var to_ball := _flat(ball.position - player_pos)
	var dist := to_ball.length()
	if dist < 0.01:
		return Vector3.ZERO
	var ball_speed := _flat(ball.velocity).length()
	var desired := maxf(0.0, ball_speed + t.release_catch_gain * (dist - t.foot_offset))
	return to_ball / dist * desired


## While RECOVERING: the velocity that takes the player back to the ball, to be
## behind it on the way they will face when a foot meets it: with the ball, if
## it rolls on the way they face (they ran past it, so they check their stride
## and let it come back to the feet instead of turning round), else at it. At
## the ball's own pace there, plus enough to close the gap to the middle of the
## touch window, but never back against a ball that is coming to them; no faster
## than the stick's pace, nor than lets them turn onto it. With a foot coming
## forward to take it, they arrive as it does (as for an effort touch).
func recover_velocity(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		intended_velocity: Vector3, ball: BallPhysics.BallState, t: MovementTuning) -> Vector3:
	var to_ball := _flat(ball.position - player_pos)
	var dist := to_ball.length()
	if dist < 0.01:
		return Vector3.ZERO
	var dir := to_ball / dist
	var bv := _flat(ball.velocity)
	var c := GaitClock.contact_distance(clock.posture)
	var u := dir
	var v: Vector3
	if _effort_due >= 0.0:
		v = dir * maxf(0.0, bv.dot(dir) + maxf(0.0, dist - 0.8 * c) / maxf(_effort_due, 0.05))
	else:
		if bv.length() > 1.0 and bv.dot(loco.facing) > 0.0:
			u = bv.normalized()
		var side := u.cross(Vector3.UP)
		var rel := -to_ball  # the player from the ball
		var gain := t.release_catch_gain
		var pace := maxf(0.0, bv.dot(u) - gain * (rel.dot(u) + 0.5 * (MIN_REACH + c)))
		v = u * pace - side * (gain * rel.dot(side))
	var speed := minf(v.length(), intended_velocity.length())
	if speed > 0.001:
		speed = minf(speed, _turnable_speed(dist, loco.facing.angle_to(v), t))
	if speed < RECOVER_CREEP:
		return u * RECOVER_CREEP
	return v.normalized() * speed


## While DRIBBLING the player stays with the ball: they run at it, at the stick's
## pace, until a touch takes it where the stick points (a foot can only change
## the ball's direction when it reaches it). With an effort touch coming they
## keep on to the ball so the foot can take it, arriving as the foot does; and
## with the stick pointing away from a ball that is out of reach, they hurry to
## it. Zero when the ball is at the feet: the stick moves them directly.
func follow_velocity(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		stick_dir: Vector3, intended_velocity: Vector3, ball: BallPhysics.BallState,
		t: MovementTuning) -> Vector3:
	# In close control the player goes where the stick says: each touch plays the
	# ball to where the clip's next contact will be on that run.
	if mode != Mode.DRIBBLING or stick_dir.length_squared() < 0.0001 or cc.active:
		return Vector3.ZERO
	var to_ball := _flat(ball.position - player_pos)
	var dist := to_ball.length()
	if dist < 0.3:
		return Vector3.ZERO
	var dir := to_ball / dist
	if _effort_due >= 0.0:
		var along := _flat(ball.velocity).dot(dir)
		var gap := maxf(0.0, dist - 0.8 * GaitClock.contact_distance(clock.posture))
		return dir * clampf(along + gap / maxf(_effort_due, 0.05), 0.0, t.sprint_speed)
	var speed := intended_velocity.length()
	var reach := _reach(clock)
	if dist > reach and rad_to_deg(to_ball.angle_to(stick_dir)) > 60.0:
		speed = maxf(speed, _flat(ball.velocity).length() + t.release_catch_gain * (dist - reach * 0.6))
	return dir * minf(speed, t.sprint_speed)


## Speed the player must hold to reach their own touch, while the ball is roughly
## where the stick points and the player runs at it. A knock is a commitment:
## until the ball is back at the foot, the player keeps the pace that meets it
## there (sprint released after a long knock: the player chases it down, then
## slows with the next touch). And if the ball has still run further ahead than
## planned: its pace plus enough to close the gap. 0 when not needed; never
## during a turn, which keeps its own braking.
func carry_speed(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		stick_dir: Vector3, ball: BallPhysics.BallState, t: MovementTuning) -> float:
	if mode != Mode.DRIBBLING or stick_dir.length_squared() < 0.0001:
		return 0.0
	var to_ball := _flat(ball.position - player_pos)
	if rad_to_deg(to_ball.angle_to(stick_dir)) > 60.0 or rad_to_deg(to_ball.angle_to(loco.facing)) > 40.0:
		return 0.0
	var pace := 0.0
	if _meet_time > 0.0 and loco.facing.dot(_meet_dir) > 0.87:
		# Up to the touch itself: easing off before it leaves the ball beyond reach.
		pace = (_meet_point - player_pos).dot(_meet_dir) / maxf(_meet_time, 1.0 / 120.0)
	var ahead := to_ball.length()
	var c := GaitClock.contact_distance(clock.posture)
	if ahead > maxf(_planned_peak + 0.05, c + 0.3):
		pace = maxf(pace, _flat(ball.velocity).length() + (ahead - c) / CATCH_TIME)
	return pace


func _dribble(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock, crossed: int,
		stick_dir: Vector3, intended_velocity: Vector3, ball: BallPhysics.BallState,
		t: MovementTuning, dt: float, retime := false) -> void:
	# The stick pulled right back at walking pace: the sole drags the ball back.
	if _start_drag(player_pos, loco, clock, stick_dir, ball):
		return
	var handing_back := cc.active
	if cc.active and _close_control(player_pos, loco, clock, stick_dir, intended_velocity, ball, t, dt):
		return
	handing_back = (handing_back and not cc.active) or retime
	if handing_back:
		_meet_time = -1.0  # the last touch planned for the clip that was playing
	# A sharp change of direction: an effort touch. With the ball at the foot, the
	# next foot to come forward takes it; otherwise the player runs on to the ball
	# and the foot that meets it turns it.
	var turn := effort_cooldown <= 0.0 and touch_timer <= 0.0 and _needs_effort_touch(loco, stick_dir, ball, t)
	# Pulled back on the run: the hook turn takes it at the next planned touch
	# (started below, once that touch is in its range), not an effort touch.
	var hooking := _hook_wanted(loco, stick_dir, ball, dt)
	if _effort_due < 0.0 and turn and not hooking and _at_foot(player_pos, loco, clock, ball):
		_schedule_effort(loco, clock)
	if _effort_due >= 0.0:
		clock.rate_scale = move_toward(clock.rate_scale, 1.0, dt)
		_effort_due -= dt
		if _effort_due > 0.0:
			next_foot = _effort_foot
			next_eta = _effort_due
		else:
			_effort_due = -1.0
			if _at_foot(player_pos, loco, clock, ball):
				_effort_touch(player_pos, loco, clock, intended_velocity, ball, t)
		return

	# Regular touches: the swing foot meets the ball as it comes through.
	var rel := _flat(ball.position - player_pos)
	var run_dir := rel.normalized() if rel.length() > 0.3 else loco.facing  # following the ball
	var target_speed := maxf(intended_velocity.length(),
		minf(carry_speed(player_pos, loco, clock, stick_dir, ball, t), t.sprint_speed))
	var ahead := _forecast(player_pos, loco, clock, run_dir, target_speed, ball, t)
	if handing_back and _rephase(clock, ahead):
		ahead = _forecast(player_pos, loco, clock, run_dir, target_speed, ball, t)
	var crossings: Array = ahead["crossings"]
	forecast = crossings
	if crossed >= 0 and touch_timer <= 0.0:
		var now := [0.0, crossed, rel.dot(loco.facing), rel.dot(loco.facing.cross(Vector3.UP)),
			GaitClock.contact_distance(clock.posture)]
		if _takes(now, crossings[0] if crossings.size() > 0 else [], 0.0, not turn or hooking):
			if hooking:
				# Too close for the hook to brake into: carried on along the run,
				# and the hook takes the touch after.
				_touch(player_pos, loco, clock, loco.velocity, ball, t, crossed, _next_kind)
			elif turn:
				_effort_foot = crossed
				_effort_touch(player_pos, loco, clock, intended_velocity, ball, t)
			elif not _start_close_control(player_pos, loco, intended_velocity, ball, t, crossed):
				_touch(player_pos, loco, clock, intended_velocity, ball, t, crossed, _next_kind)
			return

	# Anticipation: which foot takes the ball next and when; and the rhythm is
	# nudged so that foot comes through just as the ball arrives.
	var desired := 1.0
	for k in crossings.size():
		if _takes(crossings[k], crossings[k + 1] if k + 1 < crossings.size() else [], crossings[k][0], not turn):
			next_foot = crossings[k][1]
			next_eta = crossings[k][0]
			var arrive: float = ahead["arrive"]
			if arrive < INF and arrive > 0.05:
				desired = clampf(clock.rate_scale * next_eta / arrive, 0.85, 1.18)
			break
	if next_foot < 0 and _meet_time > 0.0:
		# The straight-line forecast misses it (mid-turn, say): expect the touch at
		# the crossing the last touch planned for.
		for c: Array in crossings:
			if absf(c[0] - _meet_time) < 0.15:
				next_foot = c[1]
				next_eta = c[0]
				break
	if hooking and next_foot >= 0 and _start_hook(player_pos, loco, clock, stick_dir, ball, next_foot, next_eta):
		return
	clock.rate_scale = lerpf(clock.rate_scale, desired, 1.0 - exp(-dt / 0.12))


## Close control has just handed back to the run cycle, which is not on show
## yet (the clip still covers it), or the run cycle has just been swapped (F4,
## which hides the jump): its rhythm is set so that a foot comes through as the
## ball comes back to the contact distance. Close control (or the other clips'
## knock) leaves the ball further ahead than this run cycle meets it, and the
## player is speeding up onto it, so left to chance no step might find it in reach.
## Of the two feet, the one whose rhythm moves least. False if the ball does not
## come back within the forecast, or does before a touch may be taken again.
func _rephase(clock: GaitClock, ahead: Dictionary) -> bool:
	var arrive: float = ahead["arrive"]
	if arrive == INF or arrive < touch_timer:
		return false
	var gone: float = ahead["arrive_cycles"]
	var from := clock.phase
	var best := INF
	for foot in 2:
		var p := fposmod(GaitClock.CONTACT_PHASE[foot] - gone, 1.0)
		var shift := absf(wrapf(p - from, -0.5, 0.5))
		if shift < best:
			best = shift
			clock.phase = p
	clock.prev_phase = clock.phase
	return true


## Whether the foot at crossing `c` (see forecast) can reach the ball: the
## reach of a touch, stretching for it included.
static func reaches(c: Array, extra := 0.0) -> bool:
	return absf(c[3]) <= SIDE_REACH and c[2] >= MIN_REACH and c[2] <= c[4] + STRETCH + extra


## Whether the foot at crossing `c` ([time, foot, ball ahead, ball to the side,
## contact distance]) takes the ball; `after` is the crossing that follows it
## (empty if unknown), `at` how many seconds from now crossing `c` is. When
## `planned`, a crossing well before the one the last touch planned for is let
## go by, unless the ball is already crowding the feet, or the next crossing
## would find it out of reach (the player speeding up onto it).
func _takes(c: Array, after: Array, at := 0.0, planned := true) -> bool:
	var f: float = c[2]
	var reach: float = c[4]
	if absf(c[3]) > SIDE_REACH or f < MIN_REACH or f > reach + STRETCH:
		return false
	if planned and _meet_time - at > 0.2 and f >= reach - CROWD \
			and (after.is_empty() or after[2] >= MIN_REACH):
		return false
	if f <= reach + SLACK:
		return true
	# A little beyond: stretch for it if waiting a step would crowd the feet.
	return after.is_empty() or after[2] < after[4] - CROWD


## The next contact-phase crossings, stepping the run ahead in a straight line
## along dir (speed easing to target_speed as Locomotion does it, the rhythm as
## GaitClock does) with the ball rolling freely. "crossings": up to 7 of
## [time, foot, ball's centre ahead of the body, to its right, contact distance].
## "arrive": when the ball's centre comes back to the contact distance (s; INF
## if not within the horizon), "arrive_cycles" how far the rhythm runs by then.
func _forecast(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock, dir: Vector3,
		target_speed: float, ball: BallPhysics.BallState, t: MovementTuning) -> Dictionary:
	var right := dir.cross(Vector3.UP)
	var rel := _flat(ball.position - player_pos)
	var bv := _flat(ball.velocity)
	var u := bv.length()
	var bdir := bv / u if u > 0.01 else Vector3.ZERO
	return _run_ahead(loco.speed(), target_speed, clock, t, 7, -1.0,
		rel.dot(dir), rel.dot(right), u, bdir.dot(dir), bdir.dot(right))


## Steps the run ahead (see _forecast) with the clock's timing nudge `scale`
## (< 0: as it is now). The ball starts f0 ahead and l0 to the right, rolling at
## u along a direction with components bf ahead and bl right.
func _run_ahead(speed: float, target_speed: float, clock: GaitClock, t: MovementTuning,
		count: int, scale := -1.0, f0 := 0.0, l0 := 0.0, u := 0.0, bf := 0.0, bl := 0.0) -> Dictionary:
	if scale < 0.0:
		scale = clock.rate_scale
	var phase := clock.phase
	var posture := clock.posture
	var travel := 0.0
	var time := 0.0
	var out: Array = []
	var arrive := INF
	var arrive_cycles := 0.0
	var beyond := false
	var h := FORECAST_DT
	while time < HORIZON and out.size() < count:
		var was := travel
		if target_speed > speed:
			speed = minf(target_speed, speed + (t.accel_low_speed if speed < t.jog_speed else t.accel_high_speed) * h)
		else:
			speed = maxf(target_speed, speed - t.decel * h)
		travel += speed * h
		posture = GaitClock.next_posture(posture, speed, clock.jog_only, h)
		var c := GaitClock.contact_distance(posture)
		var next := phase + GaitClock.cadence(speed, posture) * scale * h
		for foot in 2:
			var pc: float = GaitClock.CONTACT_PHASE[foot]
			if floorf(next - pc) > floorf(phase - pc):
				var w := fposmod(pc - phase, 1.0) / (next - phase)
				var tc := time + w * h
				var rolled := _rolled(u, tc)
				out.append([tc, foot, f0 + bf * rolled - lerpf(was, travel, w), l0 + bl * rolled, c])
		phase = next
		time += h
		if arrive == INF:
			var f := f0 + bf * _rolled(u, time) - travel
			if f > c:
				beyond = true
			elif beyond:
				arrive = time
				arrive_cycles = phase - clock.phase
	return {"crossings": out, "arrive": arrive, "arrive_cycles": arrive_cycles, "travel": travel}


## How far a ball rolling at `speed` gets in `time` (it stops when its pace runs out).
static func _rolled(speed: float, time: float) -> float:
	var stop := speed / BallPhysics.ROLLING_DECEL
	if time >= stop:
		return speed * stop * 0.5
	return speed * time - 0.5 * BallPhysics.ROLLING_DECEL * time * time


## Plays the ball on so it meets a foot again `steps` contact phases later
## (-1: by speed): rolled to where the player will be then, plus the contact
## distance ahead of them.
func _touch(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		intended_velocity: Vector3, ball: BallPhysics.BallState, t: MovementTuning,
		foot: int, kind: String, steps := -1) -> void:
	if kick_next and foot >= 0:
		_kick_now(foot, ball)
		return
	if steps < 0:
		steps = _steps_for(intended_velocity.length(), _gait, t)
	var run := _plan_run(player_pos, loco, clock, intended_velocity, steps, t)
	var time: float = run[0]
	var meet: Vector3 = run[1]
	var facing: Vector3 = run[2]
	var reach: float = run[3]
	touch_point = ball.position
	_kick_to(ball, meet + facing * reach, time)
	_planned_peak = reach + BallPhysics.ROLLING_DECEL * time * time / 8.0
	_meet_point = meet
	_meet_dir = facing
	_meet_time = time
	_plan_dir = intended_velocity.normalized() if intended_velocity.length() > 0.1 else Vector3.ZERO
	touch_timer = MIN_GAP
	_played(foot, kind)


## Steps a copy of the player's locomotion ahead under the current stick (the
## same Locomotion model: braking, turning, accelerating), with the gait clock at
## its natural cadence, to the `steps`-th contact-phase crossing. Returns
## [time, position, facing, contact distance] there.
func _plan_run(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		intended_velocity: Vector3, steps: int, t: MovementTuning) -> Array:
	var s := Locomotion.State.new()
	s.velocity = loco.velocity
	s.facing = loco.facing
	var move := intended_velocity / t.sprint_speed  # sprint gait: the same top speed
	var pos := player_pos
	var phase := clock.phase
	var posture := clock.posture
	var time := 0.0
	var count := 0
	var h := 1.0 / 60.0
	while time < HORIZON:
		Locomotion.step(s, move, Locomotion.Gait.SPRINT, false, t, h)
		var was := pos
		pos += s.velocity * h
		posture = GaitClock.next_posture(posture, s.speed(), clock.jog_only, h)
		var next := phase + GaitClock.cadence(s.speed(), posture) * h
		for foot in 2:
			var pc: float = GaitClock.CONTACT_PHASE[foot]
			if floorf(next - pc) > floorf(phase - pc):
				count += 1
				if count == steps:
					var w := fposmod(pc - phase, 1.0) / (next - phase)
					return [time + w * h, was.lerp(pos, w), s.facing, GaitClock.contact_distance(posture)]
		phase = next
		time += h
	return [time, pos, s.facing, GaitClock.contact_distance(posture)]


## Steps between touches: one at walking pace; touch_steps_controlled_sprint
## on controlled sprint; otherwise from touch_steps_jog at jog speed up to
## touch_steps_sprint at full sprint.
static func _steps_for(target_speed: float, gait: Locomotion.Gait, t: MovementTuning) -> int:
	if target_speed < 0.6 * t.jog_speed:
		return 1
	if gait == Locomotion.Gait.CONTROLLED_SPRINT:
		return maxi(1, t.touch_steps_controlled_sprint)
	var k := clampf((target_speed - t.jog_speed) / (t.sprint_speed - t.jog_speed), 0.0, 1.0)
	return maxi(1, roundi(lerpf(t.touch_steps_jog, t.touch_steps_sprint, k)))


## The stick has turned sharply away from where the last touch sent the ball
## (with no touch to go by: from the ball's direction, or the facing).
func _needs_effort_touch(loco: Locomotion.State, stick_dir: Vector3,
		ball: BallPhysics.BallState, t: MovementTuning) -> bool:
	var from := _plan_dir
	if from == Vector3.ZERO:
		from = _flat(ball.velocity)
		if from.length() < 0.5:
			from = loco.facing  # ball barely moving: compare with where we face
	return rad_to_deg(from.angle_to(stick_dir)) > t.effort_touch_angle


## The ball is where a foot can reach it within a step: in front, not beyond
## the contact distance, not far to the side.
func _at_foot(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		ball: BallPhysics.BallState) -> bool:
	var rel := _flat(ball.position - player_pos)
	var f := rel.dot(loco.facing)
	return ball.position.y < 0.5 and f > -0.05 \
		and f <= GaitClock.contact_distance(clock.posture) + 0.1 \
		and absf(rel.dot(loco.facing.cross(Vector3.UP))) <= 0.45


func _reach(clock: GaitClock) -> float:
	return GaitClock.contact_distance(clock.posture) + 0.3


## Picks when and with which foot an effort touch is taken: the next foot that
## is forward in its swing, at least EFFORT_LEAD s from now.
func _schedule_effort(loco: Locomotion.State, clock: GaitClock) -> void:
	var rate := GaitClock.cadence(loco.speed(), clock.posture) * clock.rate_scale
	var at := clock.phase + rate * EFFORT_LEAD
	var best := INF
	for foot in 2:
		var start: float = GaitClock.CONTACT_PHASE[foot] - SWING_WINDOW
		var into := fposmod(at - start, 1.0)
		var wait := EFFORT_LEAD if into <= SWING_WINDOW else EFFORT_LEAD + (1.0 - into) / rate
		if wait < best:
			best = wait
			_effort_foot = foot
	_effort_due = minf(best, EFFORT_MAX_WAIT)


## The turn touch: the ball goes the new way, to meet the player's foot two
## contact phases on, wherever the turn (braking, turning, setting off) takes
## them by then.
func _effort_touch(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		intended_velocity: Vector3, ball: BallPhysics.BallState, t: MovementTuning) -> void:
	_touch(player_pos, loco, clock, intended_velocity, ball, t, _effort_foot, "effort", 2)
	effort_cooldown = t.effort_touch_cooldown


## The ball a skill move has just released: played on as a planned touch, to
## meet a foot again on the stick's run as any touch does, the first meeting at
## least HANDOVER_LEAD off. The contact is the move's, so no foot is drawn
## reaching for it.
func _hand_over_touch(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		intended_velocity: Vector3, ball: BallPhysics.BallState, t: MovementTuning) -> void:
	var steps := _steps_for(intended_velocity.length(), _gait, t)
	while steps < 8 and _plan_run(player_pos, loco, clock, intended_velocity, steps, t)[0] < HANDOVER_LEAD:
		steps += 1
	_touch(player_pos, loco, clock, intended_velocity, ball, t, -1, "skill", steps)


## DRIBBLING: the ball has got away from the feet. It is behind them, or beside
## them inside their turning circle, and no touch has it on its way to a foot
## (the last touch's plan, or an effort touch coming). Chasing it at the stick's
## pace from here, a player runs past it or round it.
func _missed(player_pos: Vector3, loco: Locomotion.State, ball: BallPhysics.BallState,
		t: MovementTuning) -> bool:
	if _effort_due >= 0.0 or touch_timer > 0.0:
		return false
	var rel := _flat(ball.position - player_pos)
	var dist := rel.length()
	if dist < 0.3:
		return false  # at the feet
	if _meet_time > 0.0 and rel.dot(_meet_dir) > 0.0:
		return false  # still on its way to where the last touch meets it
	if rel.dot(loco.facing) < MIN_REACH:
		return true
	return loco.speed() > _turnable_speed(dist, loco.facing.angle_to(rel), t)


## RECOVERING: once the ball is at the feet, the next foot to come forward in its
## swing takes it (timed as an effort touch is) and plays it on the stick's way;
## the dribble goes on from there.
func _recover(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		stick_dir: Vector3, intended_velocity: Vector3, ball: BallPhysics.BallState,
		t: MovementTuning, dt: float) -> void:
	clock.rate_scale = move_toward(clock.rate_scale, 1.0, dt)
	if _effort_due < 0.0:
		if touch_timer > 0.0 or not _at_foot(player_pos, loco, clock, ball):
			return
		_schedule_effort(loco, clock)
	_effort_due -= dt
	if _effort_due > 0.0:
		next_foot = _effort_foot
		next_eta = _effort_due
		return
	_effort_due = -1.0
	if not _at_foot(player_pos, loco, clock, ball):
		return
	var turn := _needs_effort_touch(loco, stick_dir, ball, t)
	_touch(player_pos, loco, clock, intended_velocity, ball, t, _effort_foot, "recover", 2 if turn else -1)
	if turn:
		effort_cooldown = t.effort_touch_cooldown
	mode = Mode.DRIBBLING


## The fastest a player can run and still turn onto a point `dist` away at
## `bearing` (rad) off their facing, at Locomotion's speed-dependent turn rate.
## Any faster and the point is inside their turning circle, so running at it
## takes them round it: the radius v / turn rate must be at most
## dist / (2 sin bearing).
static func _turnable_speed(dist: float, bearing: float, t: MovementTuning) -> float:
	var s := sin(bearing)
	if s < 0.001:
		return INF
	var r := dist / (2.0 * s)
	var k := deg_to_rad(1.0)
	return r * k * t.turn_rate_slow / (1.0 + r * k * (t.turn_rate_slow - t.turn_rate_fast) / t.sprint_speed)


## A drag-back starts (DragAction): the stick pulled right back at walking pace
## or slower, the ball on the ground where the body can step in to it. Not while
## a kick waits for the ball or an effort touch is coming, nor just after one was
## called off. False if it does not start.
func _start_drag(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock, stick_dir: Vector3,
		ball: BallPhysics.BallState) -> bool:
	if kick_next or _effort_due >= 0.0 or _drag_wait > 0.0 or hook.active:
		return false
	if ball.position.y > BallPhysics.RADIUS + 0.05 or absf(ball.velocity.y) > 0.5:
		return false
	var facing := step_facing if step_facing != Vector3.ZERO else loco.facing
	if not drag.plan(player_pos, loco.velocity, facing, stick_dir, ball.position, ball.velocity):
		return false
	end_close_control(clock)
	mode = Mode.DRIBBLING
	_meet_time = -1.0
	_plan_dir = Vector3.ZERO
	next_foot = -1
	next_eta = INF
	return true


## The drag-back has the ball: its clip advances, and at its markers the sole
## plays the ball. SOLE_ON: the sole lands on top and stops it, if the ball is
## where the sole meets it (else the drag is called off and the dribble goes on,
## its effort touch taking the turn). PULL: it rolls the ball back. HAND: the
## dribble takes over again, the ball rolling in front of the turned player (or,
## with the stick let go, calmed as when slowing).
func _drag(player_pos: Vector3, has_stick: bool, ball: BallPhysics.BallState, t: MovementTuning,
		dt: float) -> void:
	match drag.advance(dt):
		DragAction.Event.SOLE_ON:
			if _flat(ball.position - drag.sole_spot(player_pos)).length() > DragAction.MISS \
					or ball.position.y > BallPhysics.RADIUS + 0.05:
				drag.cancel()
				_drag_wait = 0.5
				return
			ball.velocity = Vector3.ZERO
			ball.clear_spin()
			touch_point = ball.position
			touch_timer = MIN_GAP
			_played(drag.foot, "drag-back")
		DragAction.Event.PULL:
			ball.position.y = BallPhysics.RADIUS
			ball.velocity = drag.pull_velocity()
			ball.clear_spin()
			touch_point = ball.position
			touch_timer = MIN_GAP
			_planned_peak = 0.0
		DragAction.Event.HAND:
			mode = Mode.DRIBBLING if has_stick else Mode.SLOWING
			_retime = true  # the run cycle picks up the ball as it rolls (see _rephase)
			_effort_due = -1.0
			_meet_time = -1.0
			_plan_dir = Vector3.ZERO
			effort_cooldown = t.effort_touch_cooldown
	next_foot = -1
	next_eta = INF


## The hook turn is wanted (HookAction): it is on, the stick is pulled back
## (DragAction.MIN_TURN or more off the facing) at its pace, the ball on the
## ground, and no drag-back, kick or effort touch is under way. It waits for the
## next touch to come in its range, at most HOOK_HOLD s, then lets the effort
## touch take the turn.
const HOOK_HOLD := 0.6
func _hook_wanted(loco: Locomotion.State, stick_dir: Vector3, ball: BallPhysics.BallState,
		dt: float) -> bool:
	var facing := step_facing if step_facing != Vector3.ZERO else loco.facing
	var wanted := HookAction.on and HookAction.hook_available() and not hook.active and not drag.active \
		and not kick_next and _hook_wait <= 0.0 and _effort_due < 0.0 \
		and loco.speed() >= HookAction.MIN_SPEED \
		and ball.position.y <= BallPhysics.RADIUS + 0.05 and absf(ball.velocity.y) <= 0.5 \
		and stick_dir.length_squared() > 0.0001 \
		and rad_to_deg(_flat(facing).angle_to(_flat(stick_dir))) >= DragAction.MIN_TURN
	if not wanted:
		_hook_held = 0.0
		return false
	_hook_held += dt
	return _hook_held <= HOOK_HOLD


## The hook turn starts at the next planned touch (by `foot` in `eta` s). False
## if it does not (that touch not in its range yet, say).
func _start_hook(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock, stick_dir: Vector3,
		ball: BallPhysics.BallState, foot: int, eta: float) -> bool:
	var facing := step_facing if step_facing != Vector3.ZERO else loco.facing
	if not hook.start(player_pos, loco.velocity, facing, stick_dir, ball.position, ball.velocity,
			foot, eta, _gait == Locomotion.Gait.SPRINT):
		return false
	end_close_control(clock)
	mode = Mode.DRIBBLING
	_meet_time = -1.0
	_plan_dir = Vector3.ZERO
	_hook_held = 0.0
	next_foot = -1
	next_eta = INF
	return true


## The hook turn has the ball: its clip advances, and at its markers the foot
## plays the ball. HOOK: the hooking foot lands at the ball and its inside takes
## it back, rolling to meet the player as they come out of the turn (if the ball
## is not at the foot, the hook is called off and the dribble goes on). HAND: the
## dribble takes over again (or, with the stick let go, calms the ball).
func _hook(player_pos: Vector3, has_stick: bool, ball: BallPhysics.BallState, t: MovementTuning,
		dt: float) -> void:
	match hook.advance(dt):
		DragAction.Event.HOOK:
			if _flat(ball.position - hook.hook_spot(player_pos)).length() > HookAction.HOOK_MISS \
					or ball.position.y > BallPhysics.RADIUS + 0.05:
				hook.cancel()
				_hook_wait = 0.5
				return
			ball.position.y = BallPhysics.RADIUS
			ball.velocity = hook.hook_velocity(player_pos, ball.position)
			ball.clear_spin()
			touch_point = ball.position
			touch_timer = MIN_GAP
			_planned_peak = 0.0
			_played(hook.foot, "hook")
		DragAction.Event.HAND:
			mode = Mode.DRIBBLING if has_stick else Mode.SLOWING
			_retime = true
			_effort_due = -1.0
			_meet_time = -1.0
			_plan_dir = Vector3.ZERO
			effort_cooldown = t.effort_touch_cooldown
	next_foot = -1
	next_eta = INF


## Close control takes over at a regular touch when the stick asks for a slow
## pace: this touch, by `foot`, is its first contact. False if it does not.
func _start_close_control(player_pos: Vector3, loco: Locomotion.State, intended_velocity: Vector3,
		ball: BallPhysics.BallState, t: MovementTuning, foot: int) -> bool:
	var pace := intended_velocity.length()
	if not (CloseControl.enabled and CloseControl.available()) or pace > CloseControl.ENTER_SPEED \
			or pace < CloseControl.SLOWEST or loco.speed() > CloseControl.EXIT_SPEED:
		return false
	cc.start(foot, pace)
	_cc_touch(player_pos, loco, intended_velocity, ball, t, foot)
	return true


## Close control running: its segment advances, and at each of its contacts the
## foot plays the ball on to the next. False when it hands back to the regular
## dribble: the stick asks for more pace, or for less than the clip can walk,
## or turns sharply (the regular effort touch takes that), or the ball is not
## where the clip's foot meets it.
func _close_control(player_pos: Vector3, loco: Locomotion.State, clock: GaitClock,
		stick_dir: Vector3, intended_velocity: Vector3, ball: BallPhysics.BallState,
		t: MovementTuning, dt: float) -> bool:
	var pace := intended_velocity.length()
	var sharp := effort_cooldown <= 0.0 and _needs_effort_touch(loco, stick_dir, ball, t)
	if not (CloseControl.enabled and CloseControl.available()) or pace > CloseControl.EXIT_SPEED \
			or pace < CloseControl.SLOWEST_EXIT or sharp:
		end_close_control(clock)
		return false
	if cc.advance(dt):
		var off := cc.end_offset()
		var meet := player_pos + loco.facing * off.x + loco.facing.cross(Vector3.UP) * off.y
		if _flat(ball.position - meet).length() > CloseControl.MISS:
			end_close_control(clock)
			return false
		var foot := cc.end_foot()
		cc.follow(pace)
		_cc_touch(player_pos, loco, intended_velocity, ball, t, foot)
	next_foot = cc.end_foot()
	next_eta = cc.remaining()
	return true


## Back to the regular dribble (also when a skill move starts): the run cycle
## picks up the footwork, its next foot coming through about when the clip's
## would have, at the cadence of the pace it is running at.
func end_close_control(clock: GaitClock) -> void:
	if not cc.active:
		return
	cc.active = false
	clock.cue(cc.end_foot(), clampf(cc.remaining(), 0.1, 0.4),
		GaitClock.cadence(clock.posture, clock.posture))


## A close-control touch by `foot`: the ball goes to where the clip's next
## contact foot meets it, arriving as the segment gets there.
func _cc_touch(player_pos: Vector3, loco: Locomotion.State, intended_velocity: Vector3,
		ball: BallPhysics.BallState, t: MovementTuning, foot: int) -> void:
	if kick_next:
		_kick_now(foot, ball)
		return
	var time := cc.length
	var run := _plan_time(player_pos, loco, intended_velocity, time, t)
	var at: Vector3 = run[0]
	var facing: Vector3 = run[1]
	var off := cc.end_offset()
	cc.target = at + facing * off.x + facing.cross(Vector3.UP) * off.y
	cc.target.y = BallPhysics.RADIUS
	touch_point = ball.position
	_kick_to(ball, cc.target, time)
	_planned_peak = off.length() + BallPhysics.ROLLING_DECEL * time * time / 8.0
	_meet_point = at
	_meet_dir = facing
	_meet_time = time
	_plan_dir = intended_velocity.normalized() if intended_velocity.length() > 0.1 else Vector3.ZERO
	touch_timer = MIN_GAP
	_played(foot, "close")


## Steps a copy of the player's locomotion `time` s ahead under the current
## stick (as _plan_run does). Returns [position, facing] then.
func _plan_time(player_pos: Vector3, loco: Locomotion.State, intended_velocity: Vector3,
		time: float, t: MovementTuning) -> Array:
	var s := Locomotion.State.new()
	s.velocity = loco.velocity
	s.facing = loco.facing
	var move := intended_velocity / t.sprint_speed  # sprint gait: the same top speed
	var pos := player_pos
	var left := time
	while left > 0.0:
		var h := minf(1.0 / 60.0, left)
		Locomotion.step(s, move, Locomotion.Gait.SPRINT, false, t, h)
		pos += s.velocity * h
		left -= h
	return [pos, s.facing]


func _kick_to(ball: BallPhysics.BallState, target: Vector3, time: float) -> void:
	ball.position.y = BallPhysics.RADIUS
	ball.velocity = BallPhysics.touch_velocity(ball.position, target, time)
	ball.clear_spin()


func _pull_to_foot(player_pos: Vector3, loco: Locomotion.State, ball: BallPhysics.BallState,
		t: MovementTuning, dt: float, sharpness: float) -> void:
	var foot := player_pos + loco.facing * t.foot_offset
	foot.y = BallPhysics.RADIUS
	var a := 1.0 - exp(-sharpness * dt)
	var new_pos := ball.position.lerp(foot, a)
	if mode == Mode.SETTLED:
		ball.velocity = Vector3.ZERO
	ball.position = new_pos


## The touch due now belongs to the kick (see kick_next): the foot is at the
## ball, and the kick plays it this tick. The ball is left as it is.
func _kick_now(foot: int, ball: BallPhysics.BallState) -> void:
	kick_due = true
	kick_foot = foot
	kick_next = false
	touch_point = ball.position
	touch_timer = MIN_GAP
	_effort_due = -1.0
	next_foot = -1
	next_eta = INF


func _played(foot: int, kind: String) -> void:
	touch_foot = foot
	touch_serial += 1
	touch_count += 1
	last_touch = kind
	_next_kind = "touch"


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)
