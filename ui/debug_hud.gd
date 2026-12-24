class_name DebugHud
extends CanvasLayer
## Live readout for tuning movement feel. F1 toggles it.

var player: TrainingPlayer
var ball: TrainingBall
var rig: CameraRig

var _label: Label


func _ready() -> void:
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 5)
	add_child(_label)


func _process(_delta: float) -> void:
	if not visible or not player:
		return
	var pad := PadInput.current
	var d := player.dribble
	var to_ball := ball.state.position - player.position
	to_ball.y = 0
	var gait_names := ["Jog", "Controlled sprint", "Sprint"]
	var mode_names := ["LOOSE", "DRIBBLING", "SETTLED", "STOPPING", "SLOWING"]
	var lines := PackedStringArray([
		"FPS %d   physics %d Hz" % [Engine.get_frames_per_second(), Engine.physics_ticks_per_second],
		"Camera: %s   [C] switch" % rig.mode_name(),
		"",
		"LS (%.2f, %.2f)   RS (%.2f, %.2f)%s   R1 %s   R2 %s" % [pad.ls.x, pad.ls.y, pad.rs.x, pad.rs.y,
			" [mouse]" if PadInput.mouse.active else "", _on(pad, VirtualPad.Btn.R1), _on(pad, VirtualPad.Btn.R2)],
		"Gait: %s%s" % [gait_names[player.gait], "   STOP" if player.stopping else ""],
		"Speed: %.2f m/s" % player.loco.speed(),
		"",
		"Ball: %s   dist %.2f m   speed %.2f m/s" % [mode_names[d.mode], to_ball.length(), ball.state.velocity.length()],
		"Touches: %d   last: %s" % [d.touch_count, d.last_touch],
		"",
		"%s move   %s sprint (R2)   %s controlled sprint (R1)" % [
			PadInput.stick(false), PadInput.btn(VirtualPad.Btn.R2), PadInput.btn(VirtualPad.Btn.R1)],
		"Release %s + tap %s = stop ball   R reset   F1 hide" % [PadInput.stick(false), PadInput.btn(VirtualPad.Btn.R2)],
	])
	var gp := PadInput.gamepad
	if gp.last_used:
		lines.append("")
		lines.append("Pad raw LS (%.2f, %.2f)   RS (%.2f, %.2f)" % [
			gp.last_used.raw_ls.x, gp.last_used.raw_ls.y, gp.last_used.raw_rs.x, gp.last_used.raw_rs.y])
		lines.append("Deadzones: LS %.2f   RS %.2f   trigger %.2f   (controller.cfg)" % [
			gp.ls_deadzone, gp.rs_deadzone, gp.trigger_deadzone])
	_label.text = "\n".join(lines)


func _on(pad: VirtualPad, b: VirtualPad.Btn) -> String:
	return "on " if pad.is_down(b) else "off"
