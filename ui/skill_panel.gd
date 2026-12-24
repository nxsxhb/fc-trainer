class_name SkillPanel
extends CanvasLayer
## M1 practice panel (right side): Learn text, a right-stick diagram, the verdict
## with the reason, and stats. The diagram is drawn in SCREEN directions (what to
## press right now); F/B/L/R show where the player's forward/back/left/right are.

var player: TrainingPlayer
var rig: CameraRig

var _learn: Label
var _title: Label
var _frame_info: Label
var _screen_hint: Label
var _stick: StickWidget
var _result: Label
var _detail: Label
var _stats: Label
var _help: Label
var _seen_serial := 0


class StickWidget:
	extends Control
	var frame := 90.0  # player forward in screen degrees
	var target_path := PackedVector2Array()  # screen space
	var trace := PackedVector2Array()  # screen space
	var trace_color := Color.WHITE
	var live := Vector2.ZERO  # screen space

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.4
		draw_circle(c, r, Color(0, 0, 0, 0.35))
		draw_arc(c, r, 0.0, TAU, 64, Color(1, 1, 1, 0.5), 2.0)
		draw_arc(c, r * GestureRecognizer.DEADZONE, 0.0, TAU, 40, Color(1, 1, 1, 0.15), 1.0)
		var font := get_theme_default_font()
		for lbl: Array in [["F", Vector2(0, 1)], ["B", Vector2(0, -1)], ["L", Vector2(-1, 0)], ["R", Vector2(1, 0)]]:
			var s := SkillSystem.to_screen(lbl[1], frame)
			var col := Color(1, 0.85, 0.1, 0.95) if lbl[0] == "F" else Color(1, 1, 1, 0.7)
			draw_string(font, c + Vector2(s.x, -s.y) * (r + 14.0) - Vector2(5, -5), lbl[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
		if target_path.size() >= 2:
			var pts := _to_px(target_path, c, r * 0.85)
			draw_polyline(pts, Color(1, 0.85, 0.1, 0.45), 9.0)
			draw_circle(pts[0], 6.0, Color(1, 0.85, 0.1, 0.8))
			var tip := pts[pts.size() - 1]
			var back := (pts[pts.size() - 2] - tip).normalized()
			var side := Vector2(-back.y, back.x)
			draw_colored_polygon(PackedVector2Array([tip - back * 4.0, tip + back * 14.0 + side * 9.0, tip + back * 14.0 - side * 9.0]), Color(1, 0.85, 0.1, 0.8))
		if trace.size() >= 2:
			draw_polyline(_to_px(trace, c, r), trace_color, 3.0)
		draw_circle(c + Vector2(live.x, -live.y) * r, 6.0, Color.WHITE)

	func _to_px(vs: PackedVector2Array, c: Vector2, r: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for v in vs:
			out.append(c + Vector2(v.x, -v.y) * r)
		return out


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -470.0
	panel.offset_right = -14.0
	panel.offset_top = 12.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.1, 0.72)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	_title = _label(box, 18)
	_learn = _label(box, 13)
	_learn.modulate = Color(0.85, 0.9, 1.0)
	_frame_info = _label(box, 13)
	_frame_info.modulate = Color(1, 0.9, 0.6)
	_screen_hint = _label(box, 16)
	_stick = StickWidget.new()
	_stick.custom_minimum_size = Vector2(200, 200)
	box.add_child(_stick)
	_result = _label(box, 22)
	_detail = _label(box, 14)
	_stats = _label(box, 14)
	_help = _label(box, 13)
	_help.modulate = Color(1, 1, 1, 0.65)
	_update_help()
	PadInput.prompts_changed.connect(_update_help)


func _update_help() -> void:
	_help.text = "RS: %s\n1 / 2 target Right / Left   P demo   H learn text   G direction mode   X reset stats" % PadInput.stick(true)


func toggle_learn() -> void:
	_learn.visible = not _learn.visible


func _label(parent: Control, font_size: int) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 430
	l.add_theme_font_size_override("font_size", font_size)
	parent.add_child(l)
	return l


func _process(_delta: float) -> void:
	if not player:
		return
	var s := player.skills
	var t := s.target()
	_title.text = "Practice: %s  (%d★)\nFC notation: %s" % [t["name"], t["stars"], t["notation"]]
	_learn.text = SkillLibrary.LEARN[t["move"]]
	if s.frame_mode == SkillSystem.Frame.PLAYER:
		_frame_info.text = "Directions: relative to the player's facing (O1 working assumption). Snapped to the nearest screen quarter and locked while you input, so run up the screen = FC notation as written; run down = flipped.   [G] switch to screen-relative"
	else:
		_frame_info.text = "Directions: screen-relative. ↑ is always up the screen, whatever way the player faces.   [G] switch to player-relative"

	var a := SkillSystem.to_screen(_unit(t["from"]), s.frame_angle)
	var b := SkillSystem.to_screen(_unit(t["to"]), s.frame_angle)
	_screen_hint.text = "Press now:  start %s, then rotate to %s   (yellow path)" % [
		SkillCoach.arrow(rad_to_deg(a.angle())), SkillCoach.arrow(rad_to_deg(b.angle()))]

	_stick.frame = s.frame_angle
	_stick.target_path = _screen_path(SkillCoach.ideal_trace(t), s.frame_angle)
	_stick.live = s.live_rs
	var live_trace := s.recognizer.live_trace()
	if live_trace.size() >= 2 and not s.active:
		_stick.trace = _screen_path(live_trace, s.frame_angle)
		_stick.trace_color = Color(1, 1, 1, 0.9)
	if s.event_serial != _seen_serial:
		_seen_serial = s.event_serial
		var ev := s.last_event
		var fb: Dictionary = ev["feedback"]
		_stick.trace = _screen_path(ev["trace"], ev.get("frame", s.frame_angle))
		_stick.trace_color = Color(0.3, 1, 0.4) if fb["ok"] else Color(1, 0.35, 0.3)
		_result.text = fb["title"]
		_result.modulate = Color(0.5, 1, 0.55) if fb["ok"] else Color(1, 0.55, 0.5)
		_detail.text = "\n".join(fb["lines"])
	var rate := 100.0 * s.successes / s.attempts if s.attempts > 0 else 0.0
	_stats.text = "Attempts %d   Correct %d (%d%%)   Streak %d (best %d)   Avg time %.2f s" % [
		s.attempts, s.successes, int(rate), s.streak, s.best_streak, s.average_success_time()]
	_stick.queue_redraw()


static func _unit(deg: float) -> Vector2:
	return Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)))


static func _screen_path(vs: PackedVector2Array, frame: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in vs:
		out.append(SkillSystem.to_screen(v, frame))
	return out
