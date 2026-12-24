class_name GamepadMapper
extends RefCounted
## F8 wizard for controllers whose numbering Godot does not know (typically a
## DirectInput pad). Asks for each stick direction and button in turn and
## records what the controller sends. Works on any controller, so it can also
## correct a recognised one. The controller does nothing in gameplay meanwhile.

const STEPS := [
	["ls_x", "Push the LEFT stick to the RIGHT"],
	["ls_y", "Push the LEFT stick UP"],
	["rs_x", "Push the RIGHT stick to the RIGHT"],
	["rs_y", "Push the RIGHT stick UP"],
	["CROSS", "Press the BOTTOM face button  (✕ / A)"],
	["CIRCLE", "Press the RIGHT face button  (◯ / B)"],
	["SQUARE", "Press the LEFT face button  (□ / X)"],
	["TRIANGLE", "Press the TOP face button  (△ / Y)"],
	["L1", "Press the LEFT bumper  (L1 / LB)"],
	["R1", "Press the RIGHT bumper  (R1 / RB)"],
	["L2", "Pull the LEFT trigger  (L2 / LT)"],
	["R2", "Pull the RIGHT trigger  (R2 / RT)"],
	["L3", "Click the LEFT stick in  (L3)"],
	["R3", "Click the RIGHT stick in  (R3)"],
]
const MAX_BUTTONS := 40
const MAX_AXES := 10
const STICK_HIT := 0.7     ## stick travel from rest that counts as pushed
const TRIGGER_HIT := 0.6   ## trigger travel from rest that counts as pulled
const NEUTRAL_TOL := 0.3   ## everything must be back near rest before the next step
const NEUTRAL_HOLD := 0.15

var running := false
var done := false          ## finished; the adapter saves `map` and clears this
var step := 0
var device := -1           ## locked to the first controller that answers
var map := {}
var waiting_release := false

var _candidates: Array = []
var _rest := {}            ## device id -> resting axis values, captured at start
var _neutral_time := 0.0
var _used := {}            ## inputs already assigned: "b5", "a2" (stick), "a4+" (trigger)


func start(ids: Array) -> void:
	running = true
	done = false
	step = 0
	device = -1
	map = {}
	_used = {}
	_candidates = ids.duplicate()
	_rest = {}
	for id: int in ids:
		var r := PackedFloat32Array()
		for a in MAX_AXES:
			r.append(Input.get_joy_axis(id, a as JoyAxis))
		_rest[id] = r
	waiting_release = true
	_neutral_time = 0.0


func cancel() -> void:
	running = false
	done = false


## Leaves the current input unmapped (the controller does not have it).
func skip() -> void:
	if running:
		_advance()


func prompt() -> String:
	return STEPS[step][1]


func update(dt: float) -> void:
	if not running:
		return
	var ids: Array = [device] if device >= 0 else _candidates
	if waiting_release:
		if _all_neutral(ids):
			_neutral_time += dt
			waiting_release = _neutral_time < NEUTRAL_HOLD
		else:
			_neutral_time = 0.0
		return
	var key: String = STEPS[step][0]
	for id: int in ids:
		var hit := _detect(id, key)
		if not hit.is_empty():
			device = id
			map[key] = hit
			_advance()
			return


func _advance() -> void:
	step += 1
	waiting_release = true
	_neutral_time = 0.0
	if step >= STEPS.size():
		running = false
		done = true


func _detect(id: int, key: String) -> Array:
	var rest: PackedFloat32Array = _rest.get(id, PackedFloat32Array())
	if key.begins_with("ls_") or key.begins_with("rs_"):
		for a in MAX_AXES:
			var dv := Input.get_joy_axis(id, a as JoyAxis) - _rest_of(rest, a)
			if not _used.has("a%d" % a) and absf(dv) > STICK_HIT:
				_used["a%d" % a] = true
				return [a, signf(dv)]
		return []
	for b in MAX_BUTTONS:
		if not _used.has("b%d" % b) and Input.is_joy_button_pressed(id, b as JoyButton):
			_used["b%d" % b] = true
			return ["b", b]
	# Triggers that report as an axis. One axis may carry both triggers
	# (one each way), so a trigger claims only its direction.
	for a in MAX_AXES:
		var r := _rest_of(rest, a)
		var dv := Input.get_joy_axis(id, a as JoyAxis) - r
		var tag := "a%d%s" % [a, "+" if dv > 0.0 else "-"]
		if not _used.has("a%d" % a) and not _used.has(tag) and absf(dv) > TRIGGER_HIT:
			_used[tag] = true
			return ["a", a, r, signf(dv)]
	return []


func _all_neutral(ids: Array) -> bool:
	for id: int in ids:
		var rest: PackedFloat32Array = _rest.get(id, PackedFloat32Array())
		for b in MAX_BUTTONS:
			if Input.is_joy_button_pressed(id, b as JoyButton):
				return false
		for a in MAX_AXES:
			if absf(Input.get_joy_axis(id, a as JoyAxis) - _rest_of(rest, a)) > NEUTRAL_TOL:
				return false
	return true


func _rest_of(rest: PackedFloat32Array, a: int) -> float:
	return rest[a] if a < rest.size() else 0.0
