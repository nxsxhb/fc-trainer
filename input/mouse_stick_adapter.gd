class_name MouseStickAdapter
extends RefCounted
## Experiment: hold the right mouse button and drag to use the mouse as the
## right stick. While held, the cursor is captured and movement deflects the
## stick, clamped to the rim like a stick's gate. Holding still keeps the
## deflection; releasing the button returns the stick to centre.

var radius_px := 70.0  ## mouse travel for full deflection; lower = more sensitive
var active := false
var _offset := Vector2.ZERO


func handle_event(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_RIGHT:
		active = mb.pressed
		_offset = Vector2.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if active else Input.MOUSE_MODE_VISIBLE
		return
	var mm := e as InputEventMouseMotion
	if mm and active:
		_offset = (_offset + mm.relative).limit_length(radius_px)


## Overrides the keyboard right stick while the button is held.
func sample(pad: VirtualPad) -> void:
	if active:
		pad.rs = Vector2(_offset.x, -_offset.y) / radius_px
