class_name GamepadAdapter
extends RefCounted
## Reads every connected controller into a VirtualPad.
##
## Godot (through SDL) talks to XInput and DirectInput controllers itself and
## reports connects and disconnects while the game runs. Controllers it
## recognises arrive in one standard layout (bottom face button = 0, and so on)
## whatever the brand. An unrecognised DirectInput pad arrives in its own raw
## numbering. For those, the F8 wizard (GamepadMapper) records a mapping, which is
## saved per controller model in user://controller_maps.cfg.
##
## Deadzones are in user://controller.cfg, which is re-read while the game runs.

signal notice(text: String, good: bool)  ## connect / disconnect / mapping messages
signal devices_changed

const SETTINGS_PATH := "user://controller.cfg"
const MAPS_PATH := "user://controller_maps.cfg"
const BTN_NAMES := ["CROSS", "CIRCLE", "SQUARE", "TRIANGLE", "L1", "R1", "L2", "R2", "L3", "R3"]

## Map entries: stick axis = [axis, sign] (sign makes + = right / up);
## button = ["b", index]; analogue trigger = ["a", axis, rest value, full value].

## Godot's standard layout: what XInput pads and recognised DirectInput pads send.
const STANDARD := {
	"ls_x": [JOY_AXIS_LEFT_X, 1.0], "ls_y": [JOY_AXIS_LEFT_Y, -1.0],
	"rs_x": [JOY_AXIS_RIGHT_X, 1.0], "rs_y": [JOY_AXIS_RIGHT_Y, -1.0],
	"CROSS": ["b", JOY_BUTTON_A], "CIRCLE": ["b", JOY_BUTTON_B],
	"SQUARE": ["b", JOY_BUTTON_X], "TRIANGLE": ["b", JOY_BUTTON_Y],
	"L1": ["b", JOY_BUTTON_LEFT_SHOULDER], "R1": ["b", JOY_BUTTON_RIGHT_SHOULDER],
	"L2": ["a", JOY_AXIS_TRIGGER_LEFT, 0.0, 1.0], "R2": ["a", JOY_AXIS_TRIGGER_RIGHT, 0.0, 1.0],
	"L3": ["b", JOY_BUTTON_LEFT_STICK], "R3": ["b", JOY_BUTTON_RIGHT_STICK],
}

## Best guess for an unrecognised DirectInput pad: the common generic "USB
## gamepad" numbering. Marked as unverified on screen until F8 replaces it.
const GENERIC_DINPUT := {
	"ls_x": [0, 1.0], "ls_y": [1, -1.0], "rs_x": [2, 1.0], "rs_y": [3, -1.0],
	"TRIANGLE": ["b", 0], "CIRCLE": ["b", 1], "CROSS": ["b", 2], "SQUARE": ["b", 3],
	"L1": ["b", 4], "R1": ["b", 5], "L2": ["b", 6], "R2": ["b", 7],
	"L3": ["b", 10], "R3": ["b", 11],
}

const XBOX_LABELS := {"CROSS": "A", "CIRCLE": "B", "SQUARE": "X", "TRIANGLE": "Y",
	"L1": "LB", "R1": "RB", "L2": "LT", "R2": "RT", "L3": "LS click", "R3": "RS click"}
const PS_LABELS := {"CROSS": "✕", "CIRCLE": "◯", "SQUARE": "□", "TRIANGLE": "△",
	"L1": "L1", "R1": "R1", "L2": "L2", "R2": "R2", "L3": "L3", "R3": "R3"}


class Device:
	var id := -1
	var name := ""
	var guid := ""
	var xinput := false
	var known := false        ## Godot recognises the model: standard layout
	var custom := false       ## mapping recorded with F8
	var playstation := false  ## prompt style
	var map: Dictionary = {}
	var raw_ls := Vector2.ZERO  ## before the deadzone, for the F1 readout
	var raw_rs := Vector2.ZERO
	var pad := VirtualPad.new()
	var held := {}  ## trigger name -> pressed last tick (hysteresis)

	func api() -> String:
		return "XInput" if xinput else "DirectInput"

	func label() -> String:
		return "%s (%s)" % [name, api()]

	func needs_mapping() -> bool:
		return not known and not custom

	func layout() -> String:
		if custom:
			return "custom mapping (F8 to redo)"
		if known:
			return "standard layout"
		return "unrecognised layout, buttons guessed: press F8 to map them"


## Stick travel ignored around the centre, and the travel that counts as full.
var ls_deadzone := 0.15
var rs_deadzone := 0.20
var ls_outer := 0.95
var rs_outer := 0.95
## How far L2/R2 must be pulled to count as pressed.
var trigger_deadzone := 0.30

var devices := {}  ## device id -> Device
var last_used: Device = null  ## the controller that most recently gave input
var mapper := GamepadMapper.new()

var _maps := ConfigFile.new()
var _settings_mtime := -1
var _poll := 0.0


func setup() -> void:
	_load_settings()
	_maps.load(MAPS_PATH)  # a missing file just means no custom mappings yet
	print("Controller settings: ", ProjectSettings.globalize_path(SETTINGS_PATH))
	Input.joy_connection_changed.connect(_on_connection_changed)
	for id in Input.get_connected_joypads():
		_add(id, false)


func sample(pad: VirtualPad, dt: float) -> void:
	_poll -= dt
	if _poll <= 0.0:
		_poll = 1.0
		_load_settings()
	if mapper.running or mapper.done:
		# While mapping, the controller talks to the wizard, not to gameplay.
		mapper.update(dt)
		if mapper.done:
			mapper.done = false
			if mapper.device >= 0 and devices.has(mapper.device):
				save_map(mapper.device, mapper.map)
			else:
				notice.emit("Controller setup: nothing was mapped", false)
		return
	for d: Device in devices.values():
		_read(d)
		if not d.pad.is_idle():
			last_used = d
		pad.merge_from(d.pad)


func toggle_mapper() -> void:
	if mapper.running:
		mapper.cancel()
		notice.emit("Controller setup cancelled", false)
	elif devices.is_empty():
		notice.emit("No controller connected", false)
	else:
		mapper.start(devices.keys())


func save_map(id: int, map: Dictionary) -> void:
	var d: Device = devices[id]
	var section := "map_" + d.guid
	if _maps.has_section(section):
		_maps.erase_section(section)
	_maps.set_value(section, "_name", d.name)
	for k: String in map:
		_maps.set_value(section, k, map[k])
	_maps.save(MAPS_PATH)
	for other: Device in devices.values():
		if other.guid == d.guid:
			_apply_map(other)
	notice.emit("Controller mapped: " + d.label(), true)
	devices_changed.emit()


static func radial_deadzone(v: Vector2, inner: float, outer: float) -> Vector2:
	var m := v.length()
	if m <= inner:
		return Vector2.ZERO
	var k := clampf((m - inner) / maxf(outer - inner, 0.01), 0.0, 1.0)
	return v / m * k


func _read(d: Device) -> void:
	d.raw_ls = Vector2(_axis(d, "ls_x"), _axis(d, "ls_y"))
	d.raw_rs = Vector2(_axis(d, "rs_x"), _axis(d, "rs_y"))
	d.pad.clear()
	d.pad.ls = radial_deadzone(d.raw_ls, ls_deadzone, ls_outer)
	d.pad.rs = radial_deadzone(d.raw_rs, rs_deadzone, rs_outer)
	for n: String in BTN_NAMES:
		d.pad.set_down(VirtualPad.Btn[n], _pressed(d, n))


func _axis(d: Device, key: String) -> float:
	var e: Variant = d.map.get(key)
	if e == null:
		return 0.0
	return clampf(Input.get_joy_axis(d.id, e[0]) * float(e[1]), -1.0, 1.0)


func _pressed(d: Device, n: String) -> bool:
	var e: Variant = d.map.get(n)
	if e == null:
		return false
	if e[0] == "b":
		return Input.is_joy_button_pressed(d.id, e[1])
	# Analogue trigger: pressed past the deadzone, released a little below it,
	# so a trigger resting near the threshold does not chatter.
	var t := clampf(inverse_lerp(float(e[2]), float(e[3]), Input.get_joy_axis(d.id, e[1])), 0.0, 1.0)
	var was: bool = d.held.get(n, false)
	var down := t > (trigger_deadzone * 0.7 if was else trigger_deadzone)
	d.held[n] = down
	return down


func _on_connection_changed(id: int, now_connected: bool) -> void:
	if now_connected:
		_add(id, true)
	elif devices.has(id):
		var d: Device = devices[id]
		devices.erase(id)
		if mapper.running and (mapper.device == id or devices.is_empty()):
			mapper.cancel()
		if last_used == d:
			last_used = devices.values()[0] if not devices.is_empty() else null
		notice.emit("Controller disconnected: " + d.label(), false)
		devices_changed.emit()


func _add(id: int, announce: bool) -> void:
	var info := Input.get_joy_info(id)
	var d := Device.new()
	d.id = id
	d.name = str(info.get("raw_name", Input.get_joy_name(id)))
	if d.name.is_empty():
		d.name = "Controller %d" % id
	d.guid = Input.get_joy_guid(id)
	var lower := (d.name + " " + Input.get_joy_name(id)).to_lower()
	d.xinput = info.has("xinput_index") or lower.contains("xinput") or lower.contains("xbox")
	d.known = Input.is_joy_known(id)
	d.playstation = str(info.get("vendor_id", "")) == "1356"  # Sony
	for w in ["playstation", "dualshock", "dualsense", "ps4", "ps5"]:
		d.playstation = d.playstation or lower.contains(w)
	_apply_map(d)
	devices[id] = d
	if announce or last_used == null:
		last_used = d
	if announce:
		if d.needs_mapping():
			notice.emit("Controller connected: %s\nUnrecognised layout: press F8 to map its buttons" % d.label(), false)
		else:
			notice.emit("Controller connected: " + d.label(), true)
	devices_changed.emit()


func _apply_map(d: Device) -> void:
	var section := "map_" + d.guid
	d.custom = _maps.has_section(section)
	if d.custom:
		d.map = {}
		for k in _maps.get_section_keys(section):
			if not k.begins_with("_"):
				d.map[k] = _maps.get_value(section, k)
	else:
		d.map = STANDARD if d.known else GENERIC_DINPUT


## Reads deadzones; creates the file with defaults the first time. Called every
## second, but only re-parses when the file has changed.
func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		_write_default_settings()
	var mtime := FileAccess.get_modified_time(SETTINGS_PATH)
	if mtime == _settings_mtime:
		return
	_settings_mtime = mtime
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		push_warning("Could not read " + SETTINGS_PATH)
		return
	ls_deadzone = clampf(float(cfg.get_value("deadzones", "left_stick", ls_deadzone)), 0.0, 0.9)
	rs_deadzone = clampf(float(cfg.get_value("deadzones", "right_stick", rs_deadzone)), 0.0, 0.9)
	ls_outer = clampf(float(cfg.get_value("deadzones", "left_stick_outer", ls_outer)), ls_deadzone + 0.05, 1.0)
	rs_outer = clampf(float(cfg.get_value("deadzones", "right_stick_outer", rs_outer)), rs_deadzone + 0.05, 1.0)
	trigger_deadzone = clampf(float(cfg.get_value("deadzones", "trigger", trigger_deadzone)), 0.02, 0.95)


func _write_default_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string("""; FC Trainer controller settings. Saved changes apply within a second, no restart.
;
; left_stick / right_stick: stick travel (0..1) ignored around the centre.
;   Raise it if a stick drifts: F1 shows the raw stick values at rest.
;   The right stick also needs 0.5 travel before a skill input starts.
; *_outer: stick travel that counts as fully pushed.
; trigger: how far L2 / R2 must be pulled to count as pressed.

[deadzones]
left_stick=%s
right_stick=%s
left_stick_outer=%s
right_stick_outer=%s
trigger=%s
""" % [ls_deadzone, rs_deadzone, ls_outer, rs_outer, trigger_deadzone])
	f.close()
