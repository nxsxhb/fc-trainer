class_name ActionHud
extends CanvasLayer
## Bottom-centre: power bar while charging a pass/shot, the last kick, the
## shot result banner, and a tag while close control has the ball.

var player: TrainingPlayer

var _bar_bg: ColorRect
var _bar: ColorRect
var _bar_label: Label
var _last: Label
var _banner: Label
var _keys: Label
var _close: Label
var _banner_time := 0.0
var _seen_kick := 0

const BAR_W := 320.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_bar_bg = ColorRect.new()
	_bar_bg.color = Color(0, 0, 0, 0.55)
	_bar_bg.anchor_left = 0.5
	_bar_bg.anchor_right = 0.5
	_bar_bg.anchor_top = 1.0
	_bar_bg.anchor_bottom = 1.0
	_bar_bg.offset_left = -BAR_W * 0.5
	_bar_bg.offset_right = BAR_W * 0.5
	_bar_bg.offset_top = -120
	_bar_bg.offset_bottom = -100
	root.add_child(_bar_bg)
	_bar = ColorRect.new()
	_bar.size = Vector2(0, 20)
	_bar_bg.add_child(_bar)
	_bar_label = _label(root, 16, -146)
	_last = _label(root, 15, -92)
	_keys = _label(root, 13, -60)
	_keys.modulate = Color(1, 1, 1, 0.65)
	_update_keys()
	PadInput.prompts_changed.connect(_update_keys)
	_banner = _label(root, 44, -330)
	_banner.visible = false
	_close = _label(root, 22, -205)
	_close.text = "CLOSE CONTROL"
	_close.modulate = Color(0.55, 1.0, 0.65)
	_close.visible = false


## Key help in the active device's button names (keyboard keys or pad buttons).
func _update_keys() -> void:
	var x := PadInput.btn(VirtualPad.Btn.CROSS)
	var o := PadInput.btn(VirtualPad.Btn.CIRCLE)
	var sq := PadInput.btn(VirtualPad.Btn.SQUARE)
	var tr := PadInput.btn(VirtualPad.Btn.TRIANGLE)
	var r1 := PadInput.btn(VirtualPad.Btn.R1)
	var l1 := PadInput.btn(VirtualPad.Btn.L1)
	_keys.text = "%s ground pass   %s+%s driven   %s through   %s lob   %s shot   %s+%s finesse   %s+%s chip\n%s hold, release, then %s again before contact = low driven   (hold = power, aim with %s)" % [
		x, r1, x, tr, sq, o, r1, o, l1, o, o, o, PadInput.stick(false)]


func announce(text: String, good: bool) -> void:
	_banner.text = text
	_banner.modulate = Color(0.5, 1, 0.5) if good else Color(1, 0.75, 0.4)
	_banner.visible = true
	_banner_time = 2.0


func _label(root: Control, font_size: int, top: float) -> Label:
	var l := Label.new()
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = 1.0
	l.anchor_bottom = 1.0
	l.offset_top = top
	l.offset_bottom = top + font_size * 2.6
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	root.add_child(l)
	return l


func _process(delta: float) -> void:
	if not player:
		return
	var drag := player.dribble.drag.in_control()
	var hook := player.dribble.hook.in_control()
	_close.text = "HOOK TURN" if hook else ("DRAG BACK" if drag else "CLOSE CONTROL")
	_close.visible = player.dribble.cc.active or drag or hook
	var k := player.kicks
	_bar_bg.visible = k.charging
	_bar_label.visible = k.charging
	if k.charging:
		_bar.size = Vector2(BAR_W * k.charge, 20)
		_bar.color = Color(0.3, 1, 0.4).lerp(Color(1, 0.3, 0.2), k.charge)
		_bar_label.text = "%s   %d%%" % [k.charge_name, int(k.charge * 100.0)]
	if k.kick_serial != _seen_kick:
		_seen_kick = k.kick_serial
		var i := k.last_kick
		_last.text = "%s   power %d%%   %.1f m/s   → %s" % [i["kind"], int(i["power"] * 100.0), i["speed"], i["target"]]
	if _banner_time > 0.0:
		_banner_time -= delta
		_banner.visible = _banner_time > 0.0
