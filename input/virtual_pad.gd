class_name VirtualPad
extends RefCounted
## Controller-shaped snapshot of input for one physics tick.
## Every device adapter (keyboard, mouse, gamepad) writes into this.
## Gameplay code only ever reads VirtualPad, never a device.
##
## Stick convention: x = right, y = forward (stick pushed away from you). Magnitude 0..1.
## Triggers are digital: the gamepad adapter turns trigger travel into pressed/released.

enum Btn { CROSS, CIRCLE, SQUARE, TRIANGLE, L1, R1, L2, R2, L3, R3 }

var tick: int = 0
var ls: Vector2 = Vector2.ZERO
var rs: Vector2 = Vector2.ZERO
var _buttons: int = 0


func is_down(b: Btn) -> bool:
	return ((_buttons >> b) & 1) == 1


func set_down(b: Btn, down: bool) -> void:
	if down:
		_buttons |= (1 << b)
	else:
		_buttons &= ~(1 << b)


func clear() -> void:
	ls = Vector2.ZERO
	rs = Vector2.ZERO
	_buttons = 0


func is_idle() -> bool:
	return _buttons == 0 and ls == Vector2.ZERO and rs == Vector2.ZERO


## Combines another device into this one: buttons add up, and each stick takes
## whichever device is deflected further, so two devices can stay plugged in.
func merge_from(other: VirtualPad) -> void:
	_buttons |= other._buttons
	if other.ls.length_squared() > ls.length_squared():
		ls = other.ls
	if other.rs.length_squared() > rs.length_squared():
		rs = other.rs


func copy_from(other: VirtualPad) -> void:
	tick = other.tick
	ls = other.ls
	rs = other.rs
	_buttons = other._buttons
