extends Node
## Autoload "PadInput". Samples all devices once per physics tick into one
## VirtualPad, before any gameplay runs that tick (process_physics_priority = -100).
## Keyboard, mouse and controllers all feed the same pad and can be used together;
## `active` (the device used last) only decides which button prompts are shown.

signal prompts_changed  ## active device or prompt style changed

var current := VirtualPad.new()
var previous := VirtualPad.new()
var keyboard := KeyboardAdapter.new()
var mouse := MouseStickAdapter.new()
var gamepad := GamepadAdapter.new()
var active := "keyboard"  ## "keyboard" (keyboard + mouse) or "gamepad"
var _tick := 0
var _kb := VirtualPad.new()
var _gp := VirtualPad.new()
var _style := ""


func _ready() -> void:
	process_physics_priority = -100
	process_mode = Node.PROCESS_MODE_ALWAYS
	gamepad.devices_changed.connect(_on_devices_changed)
	gamepad.setup()
	if not gamepad.devices.is_empty():
		active = "gamepad"
	_style = prompt_style() + device_label()


func _input(event: InputEvent) -> void:
	mouse.handle_event(event)
	var k := event as InputEventKey
	if k and k.pressed and not k.echo:
		if k.physical_keycode == KEY_F8:
			gamepad.toggle_mapper()
			get_viewport().set_input_as_handled()
		elif k.physical_keycode == KEY_BACKSPACE and gamepad.mapper.running:
			gamepad.mapper.skip()
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	previous.copy_from(current)
	current.clear()
	_tick += 1
	current.tick = _tick
	_kb.clear()
	keyboard.sample(_kb)
	_gp.clear()
	gamepad.sample(_gp, delta)
	current.merge_from(_kb)
	current.merge_from(_gp)
	mouse.sample(current)

	var kb_used := not _kb.is_idle() or mouse.active
	var gp_used := not _gp.is_idle()
	if gp_used and not kb_used:
		active = "gamepad"
	elif kb_used and not gp_used:
		active = "keyboard"
	_check_style()


func is_down(b: VirtualPad.Btn) -> bool:
	return current.is_down(b)


func just_pressed(b: VirtualPad.Btn) -> bool:
	return current.is_down(b) and not previous.is_down(b)


func just_released(b: VirtualPad.Btn) -> bool:
	return previous.is_down(b) and not current.is_down(b)


# --- Prompts -----------------------------------------------------------------

## "keyboard", "xbox" or "playstation".
func prompt_style() -> String:
	if active == "gamepad" and gamepad.last_used:
		return "playstation" if gamepad.last_used.playstation else "xbox"
	return "keyboard"


func device_label() -> String:
	if active == "gamepad" and gamepad.last_used:
		return gamepad.last_used.label()
	return "Keyboard & Mouse"


## On-screen name of a pad button for the active device.
func btn(b: VirtualPad.Btn) -> String:
	var style := prompt_style()
	if style == "keyboard":
		return OS.get_keycode_string(keyboard.buttons[b]) if keyboard.buttons.has(b) else "-"
	var labels := GamepadAdapter.PS_LABELS if style == "playstation" else GamepadAdapter.XBOX_LABELS
	return labels[VirtualPad.Btn.keys()[b]]


func stick(right: bool) -> String:
	if prompt_style() == "keyboard":
		return "arrow keys / right-mouse drag" if right else "WASD"
	return "right stick" if right else "left stick"


func _on_devices_changed() -> void:
	active = "gamepad" if not gamepad.devices.is_empty() else "keyboard"
	_check_style()


func _check_style() -> void:
	var s := prompt_style() + device_label()
	if s != _style:
		_style = s
		prompts_changed.emit()
