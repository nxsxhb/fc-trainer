extends "res://tests/test_case.gd"


func test_diagonal_is_normalised() -> void:
	var v := KeyboardAdapter.stick_from_axes(1.0, 1.0)
	check_near(v.length(), 1.0, 0.0001, "diagonal length")


func test_single_axis() -> void:
	var v := KeyboardAdapter.stick_from_axes(0.0, 1.0)
	check(v == Vector2(0, 1), "W alone is straight forward")


func test_last_pressed_wins() -> void:
	var r := KeyboardAdapter.AxisResolver.new()
	check(r.resolve(true, false) == -1.0, "left held")
	check(r.resolve(true, true) == 1.0, "right pressed while left held -> right")
	check(r.resolve(true, false) == -1.0, "right released -> back to left")
	check(r.resolve(false, false) == 0.0, "nothing held")


func test_last_pressed_wins_other_order() -> void:
	var r := KeyboardAdapter.AxisResolver.new()
	r.resolve(false, true)
	check(r.resolve(true, true) == -1.0, "left pressed while right held -> left")


func test_virtual_pad_buttons() -> void:
	var p := VirtualPad.new()
	p.set_down(VirtualPad.Btn.R2, true)
	check(p.is_down(VirtualPad.Btn.R2), "R2 set")
	check(not p.is_down(VirtualPad.Btn.R1), "R1 untouched")
	p.set_down(VirtualPad.Btn.R2, false)
	check(not p.is_down(VirtualPad.Btn.R2), "R2 cleared")
