class_name SkillSystem
extends RefCounted
## Right-stick skill moves: converts RS into the reference frame, feeds the
## GestureRecognizer, starts SkillMoves, and records attempts for feedback.
##
## Reference frame (O1 in docs/controls-spec.md). Working assumption: RS
## directions are relative to the player's facing (EA describes inputs as
## "Forward/Back/Left/Right"). To keep this predictable on a keyboard:
##  - the frame is snapped to the nearest quarter of the screen (up/down/left/
##    right), with hysteresis, so a diagonal run doesn't put targets between keys;
##  - the frame is locked when the stick leaves neutral and held for the whole
##    gesture, so turning mid-input can't change what a direction means.
## SCREEN mode (G key) ignores facing: ↑ is always up the screen.

enum Frame { PLAYER, SCREEN }

const SNAP_DEG := 90.0
const SNAP_HYSTERESIS := 15.0  # deg past the halfway point before the frame flips

var frame_mode := Frame.PLAYER
## The player's forward direction in screen-stick degrees (90 = up the screen).
## Locked during a gesture.
var frame_angle := 90.0
var _snapped := 90.0

var recognizer := GestureRecognizer.new()
var active: SkillMove = null
var target_id := "roulette_right"

var last_event: Dictionary = {}
var event_serial := 0  # bumps on every new event, so the UI knows to refresh
var live_rs := Vector2.ZERO  # raw RS on screen
var attempts := 0
var successes := 0
var streak := 0
var best_streak := 0
var _success_time := 0.0


func _init() -> void:
	recognizer.patterns = SkillLibrary.patterns()


func target() -> Dictionary:
	return SkillLibrary.find(target_id)


func update(rs: Vector2, rig: CameraRig, body: PlayerStep.Body, ball: BallPhysics.BallState,
		t: MovementTuning, dt: float) -> void:
	if active:
		return
	if not recognizer.in_episode():
		frame_angle = _frame_for(rig, body.loco.facing)
	live_rs = rs
	var ev := recognizer.push(to_frame(rs), dt)
	if ev.is_empty():
		return
	ev["frame"] = frame_angle
	if ev["type"] == "fired":
		if body.dribble.has_ball():
			_start(ev["pattern"], body, ball, t)
		else:
			ev["no_ball"] = true
	_record(ev)


## Returns true while a move is running (the caller then skips normal movement).
func step_active(body: PlayerStep.Body, ball: BallPhysics.BallState, t: MovementTuning, dt: float) -> bool:
	if not active:
		return false
	if active.step(body, ball, t, dt):
		active = null
		recognizer.reset()
		body.dribble.mode = DribbleController.Mode.DRIBBLING
		body.dribble.touch_timer = 0.0
	return true


## Learn stage: perform the target move automatically and show its ideal input.
func demo(body: PlayerStep.Body, ball: BallPhysics.BallState, t: MovementTuning) -> void:
	if active or not body.dribble.has_ball():
		return
	var p := target()
	_start(p, body, ball, t)
	_record({"type": "demo", "pattern": p, "trace": SkillCoach.ideal_trace(p), "frame": frame_angle})


func toggle_frame_mode() -> void:
	frame_mode = Frame.SCREEN if frame_mode == Frame.PLAYER else Frame.PLAYER
	_snapped = 90.0
	recognizer.reset()


func cancel() -> void:
	active = null
	recognizer.reset()


func reset_stats() -> void:
	attempts = 0
	successes = 0
	streak = 0
	best_streak = 0
	_success_time = 0.0


func average_success_time() -> float:
	return _success_time / successes if successes > 0 else 0.0


## Screen stick -> reference frame (x = right, y = forward).
func to_frame(rs: Vector2) -> Vector2:
	return rs.rotated(-deg_to_rad(frame_angle - 90.0))


## Reference frame -> screen stick, for a given frame angle.
static func to_screen(v: Vector2, frame: float) -> Vector2:
	return v.rotated(deg_to_rad(frame - 90.0))


func _frame_for(rig: CameraRig, facing: Vector3) -> float:
	if frame_mode == Frame.SCREEN or rig == null:
		return 90.0
	var raw := rad_to_deg(rig.world_to_stick(facing).angle())
	if absf(GestureRecognizer.angle_diff(raw, _snapped)) > SNAP_DEG * 0.5 + SNAP_HYSTERESIS:
		_snapped = wrapf(roundf(raw / SNAP_DEG) * SNAP_DEG, -180.0, 180.0)
	return _snapped


func _start(p: Dictionary, body: PlayerStep.Body, ball: BallPhysics.BallState, t: MovementTuning) -> void:
	active = SkillMove.roulette(p["side"], body.position, body.loco.facing, ball.position,
		body.loco.velocity, p["name"], t)


func _record(ev: Dictionary) -> void:
	var fb := SkillCoach.evaluate(ev, target())
	ev["feedback"] = fb
	if ev["type"] != "demo":
		attempts += 1
		if fb["ok"]:
			successes += 1
			streak += 1
			best_streak = maxi(best_streak, streak)
			_success_time += float(ev.get("duration", 0.0))
		else:
			streak = 0
	last_event = ev
	event_serial += 1
