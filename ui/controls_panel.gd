class_name ControlsPanel
extends CanvasLayer
## Every control on one screen: what each key, mouse and controller input does.
## Tab shows or hides it; a hint in the bottom-left corner says so. Gameplay keys
## are read from the live bindings (KeyboardAdapter, the controller button
## names), so they stay right if a key is rebound. The practice and game keys
## are main.gd's and SkillPanel's: keep these rows in step with them.

const TOGGLE := KEY_TAB
const COL_W := [210.0, 250.0, 190.0]  # action, keyboard & mouse, controller

var _panel: PanelContainer


func _ready() -> void:
	layer = 6
	var hint := Label.new()
	hint.text = "Tab  controls"
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 16
	hint.offset_top = -34
	hint.modulate = Color(1, 1, 1, 0.7)
	_style(hint, 15)
	add_child(hint)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.06, 0.09)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(20)
	_panel.add_theme_stylebox_override("panel", bg)
	add_child(_panel)
	_build()
	_panel.visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == TOGGLE:
		_panel.visible = not _panel.visible
		get_viewport().set_input_as_handled()


func _build() -> void:
	var kb: KeyboardAdapter = PadInput.keyboard
	var move := "%s %s %s %s" % [_key(kb.ls_up), _key(kb.ls_left), _key(kb.ls_down), _key(kb.ls_right)]
	var sprint := _kb(VirtualPad.Btn.R2)
	var r1 := _kb(VirtualPad.Btn.R1)
	var l1 := _kb(VirtualPad.Btn.L1)
	var x := _kb(VirtualPad.Btn.CROSS)
	var o := _kb(VirtualPad.Btn.CIRCLE)
	var sq := _kb(VirtualPad.Btn.SQUARE)
	var tr := _kb(VirtualPad.Btn.TRIANGLE)
	var po := _pad(VirtualPad.Btn.CIRCLE)
	var down := _arrow(kb.rs_down)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Controls"
	_style(title, 24)
	box.add_child(title)
	var note := Label.new()
	note.text = "Passes and shots: hold for power, release to kick, aim with %s / the left stick. Controller: Xbox / PlayStation names. Tab closes." % move
	note.modulate = Color(1, 1, 1, 0.75)
	_style(note, 14)
	box.add_child(note)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 36)
	box.add_child(cols)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for c: VBoxContainer in [left, right]:
		c.add_theme_constant_override("separation", 14)
		cols.add_child(c)

	_section(left, "Movement", [
		["Move (jog)", move, "Left stick"],
		["Sprint (hold)", sprint, _pad(VirtualPad.Btn.R2)],
		["Controlled sprint (hold)", r1, _pad(VirtualPad.Btn.R1)],
		["Stop the ball", "Let go of %s, then tap %s" % [move, sprint], "Let go of the left stick, then tap %s" % _pad(VirtualPad.Btn.R2)],
		["Close control (slow dribble)", "No key yet", "Tilt the left stick gently (under about half way)"],
		["Drag-back and turn", "From standing or slowing: press away from where you face", "Standing or dribbling slowly: pull the left stick back"],
		["Hook turn (brake, inside hook, pivot)", "Running with the ball: press away from where you face (with Shift: the sprint turn)", "Running with the ball: pull the left stick back (with R2: the sprint turn)"],
	])
	_section(left, "Passing and shooting", [
		["Ground pass", x, _pad(VirtualPad.Btn.CROSS)],
		["Driven pass", "%s + %s" % [r1, x], _pad2(VirtualPad.Btn.R1, VirtualPad.Btn.CROSS)],
		["Through ball", tr, _pad(VirtualPad.Btn.TRIANGLE)],
		["Lob pass", sq, _pad(VirtualPad.Btn.SQUARE)],
		["Shot", o, po],
		["Finesse shot", "%s + %s" % [r1, o], _pad2(VirtualPad.Btn.R1, VirtualPad.Btn.CIRCLE)],
		["Chip shot", "%s + %s" % [l1, o], _pad2(VirtualPad.Btn.L1, VirtualPad.Btn.CIRCLE)],
		["Low driven shot", "%s, release, %s again quickly" % [o, o], "Shot, release, shot again quickly"],
		["Low driven finesse", "%s + %s, release, %s again quickly" % [r1, o, o], "Finesse, release, shot again quickly"],
		["First-time pass or shot", "Press before the ball arrives", "Press before the ball arrives"],
	])
	_section(right, "Skill moves (right stick, directions relative to the player)", [
		["Right stick", "%s, or hold the right mouse button and drag" % _rs_keys(kb), "Right stick"],
		["Roulette Right", "Hold %s, press %s, release %s" % [down, _arrow(kb.rs_left), down], "%s, rotate to %s" % ["↓", "←"]],
		["Roulette Left", "Hold %s, press %s, release %s" % [down, _arrow(kb.rs_right), down], "%s, rotate to %s" % ["↓", "→"]],
	])
	_section(right, "Practice (keyboard)", [
		["Practise Roulette Right / Left", "1 / 2", "–"],
		["Demo the move", "P", "–"],
		["Learn text on / off", "H", "–"],
		["Directions: player / screen", "G", "–"],
		["Reset practice stats", "X", "–"],
	])
	_section(right, "Game (keyboard)", [
		["Reset player and ball", "R", "–"],
		["Camera: behind / side-on", "C", "–"],
		["Debug readout", "F1", "–"],
		["Rigged / fallback character", "F2", "–"],
		["Close-control footwork on / off", "F3", "–"],
		["Run and sprint: GASP mocap / old clips", "F4", "–"],
		["Drag-back on / off", "F5", "–"],
		["Hook turn on / off", "F6", "–"],
		["Controller button setup", "F8 (Backspace skips a step)", "–"],
		["This list", "Tab", "–"],
		["Quit", "Esc", "–"],
	])


func _section(parent: VBoxContainer, heading: String, rows: Array) -> void:
	var h := Label.new()
	h.text = heading
	h.modulate = Color(1, 0.85, 0.35)
	_style(h, 17)
	parent.add_child(h)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	parent.add_child(grid)
	var head := ["Action", "Keyboard & mouse", "Controller"]
	for i in 3:
		_cell(grid, head[i], i, Color(1, 1, 1, 0.55))
	for row: Array in rows:
		for i in 3:
			_cell(grid, row[i], i, Color.WHITE if i > 0 else Color(0.8, 0.88, 1.0))


func _cell(grid: GridContainer, text: String, col: int, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.modulate = color
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = COL_W[col]
	_style(l, 14)
	grid.add_child(l)


func _style(l: Label, font_size: int) -> void:
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)


static func _key(k: Key) -> String:
	return OS.get_keycode_string(k)


static func _kb(b: VirtualPad.Btn) -> String:
	var kb: KeyboardAdapter = PadInput.keyboard
	return _key(kb.buttons[b]) if kb.buttons.has(b) else "–"


## Xbox / PlayStation names, in words (the symbols may not be in the font).
static func _pad(b: VirtualPad.Btn) -> String:
	var n: String = VirtualPad.Btn.keys()[b]
	var ps := {"CROSS": "Cross", "CIRCLE": "Circle", "SQUARE": "Square", "TRIANGLE": "Triangle"}
	return "%s / %s" % [GamepadAdapter.XBOX_LABELS[n], ps.get(n, GamepadAdapter.PS_LABELS[n])]


static func _pad2(a: VirtualPad.Btn, b: VirtualPad.Btn) -> String:
	var pa := _pad(a).split(" / ")
	var pb := _pad(b).split(" / ")
	return "%s + %s / %s + %s" % [pa[0], pb[0], pa[1], pb[1]]


static func _arrow(k: Key) -> String:
	match k:
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
	return _key(k)


static func _rs_keys(kb: KeyboardAdapter) -> String:
	if [kb.rs_up, kb.rs_down, kb.rs_left, kb.rs_right] == [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		return "Arrow keys"
	return "%s %s %s %s" % [_key(kb.rs_up), _key(kb.rs_left), _key(kb.rs_down), _key(kb.rs_right)]
