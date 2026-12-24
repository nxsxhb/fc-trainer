class_name KeyboardAdapter
extends RefCounted
## Emulates a controller with the keyboard: writes key state into a VirtualPad.
## Physical keys are used so bindings stay in place on non-QWERTY layouts.
## Rebind by editing the variables below.

## Resolves two opposing keys into one axis value. If both are held, the most
## recently pressed key wins (instead of cancelling to 0), so a quick A→D change
## of direction never passes through a dead stop.
class AxisResolver:
	var _neg_was := false
	var _pos_was := false
	var _last := 0.0  # -1 or +1: direction of the most recent press

	func resolve(neg: bool, pos: bool) -> float:
		if neg and not _neg_was:
			_last = -1.0
		if pos and not _pos_was:
			_last = 1.0
		_neg_was = neg
		_pos_was = pos
		if neg and pos:
			return _last
		if neg:
			return -1.0
		if pos:
			return 1.0
		return 0.0


var ls_up: Key = KEY_W
var ls_down: Key = KEY_S
var ls_left: Key = KEY_A
var ls_right: Key = KEY_D

var rs_up: Key = KEY_UP
var rs_down: Key = KEY_DOWN
var rs_left: Key = KEY_LEFT
var rs_right: Key = KEY_RIGHT

## VirtualPad.Btn -> Key. Only what the current milestone uses is bound.
var buttons: Dictionary = {
	VirtualPad.Btn.R2: KEY_SHIFT,  # sprint
	VirtualPad.Btn.R1: KEY_E,      # controlled sprint; modifier: driven pass, finesse
	VirtualPad.Btn.L1: KEY_Q,      # modifier: chip
	VirtualPad.Btn.CROSS: KEY_J,     # ground pass
	VirtualPad.Btn.CIRCLE: KEY_K,    # shoot
	VirtualPad.Btn.SQUARE: KEY_L,    # lob pass
	VirtualPad.Btn.TRIANGLE: KEY_I,  # through ball
}

var _x := AxisResolver.new()
var _y := AxisResolver.new()
var _rx := AxisResolver.new()
var _ry := AxisResolver.new()


func sample(pad: VirtualPad) -> void:
	pad.ls = stick_from_axes(
		_x.resolve(_key(ls_left), _key(ls_right)),
		_y.resolve(_key(ls_down), _key(ls_up)))
	pad.rs = stick_from_axes(
		_rx.resolve(_key(rs_left), _key(rs_right)),
		_ry.resolve(_key(rs_down), _key(rs_up)))
	for b: VirtualPad.Btn in buttons:
		pad.set_down(b, _key(buttons[b]))


## Digital axes -> stick vector. Diagonals are normalised so they are not faster.
static func stick_from_axes(x: float, y: float) -> Vector2:
	var v := Vector2(x, y)
	if v.length_squared() > 1.0:
		v = v.normalized()
	return v


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)
