class_name ControllerOverlay
extends CanvasLayer
## Top centre: the active input device, controller connect / disconnect notices,
## and the F8 controller-mapping wizard.

var _device: Label
var _notice: Label
var _wizard: Label
var _notice_time := 0.0


func _ready() -> void:
	layer = 5
	_device = _label(14, 8)
	_device.modulate = Color(1, 1, 1, 0.8)
	_notice = _label(18, 32)
	_notice.visible = false
	_wizard = _label(24, 250)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.07, 0.1, 0.85)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(18)
	_wizard.add_theme_stylebox_override("normal", bg)
	_wizard.anchor_left = 0.5
	_wizard.anchor_right = 0.5
	_wizard.offset_left = -360
	_wizard.offset_right = 360
	_wizard.visible = false
	PadInput.gamepad.notice.connect(_on_notice)


func _label(font_size: int, top: float) -> Label:
	var l := Label.new()
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.offset_top = top
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	add_child(l)
	return l


func _on_notice(text: String, good: bool) -> void:
	_notice.text = text
	_notice.modulate = Color(0.6, 1, 0.6) if good else Color(1, 0.8, 0.45)
	_notice.visible = true
	_notice_time = 3.5


func _process(delta: float) -> void:
	var gp := PadInput.gamepad
	var text := "Input: " + PadInput.device_label()
	if PadInput.active == "gamepad" and gp.last_used:
		text += "   ·   " + gp.last_used.layout()
	elif not gp.devices.is_empty():
		text += "   ·   controller ready: use it to switch"
	_device.text = text

	if _notice_time > 0.0:
		_notice_time -= delta
		_notice.visible = _notice_time > 0.0

	var m := gp.mapper
	_wizard.visible = m.running
	if m.running:
		_wizard.text = "Controller setup   %d / %d\n\n%s\n\nBackspace: skip (not on this controller)      F8: cancel" % [
			m.step + 1, GamepadMapper.STEPS.size(), m.prompt()]
		_wizard.modulate = Color(1, 1, 1, 0.55) if m.waiting_release else Color.WHITE
