class_name SkillCoach
extends RefCounted
## Turns recognizer events into practice feedback: correct or not, and why.

const SECTORS := ["Right", "Forward-Right", "Forward", "Forward-Left",
	"Left", "Back-Left", "Back", "Back-Right"]
const ARROWS := ["→", "↗", "↑", "↖", "←", "↙", "↓", "↘"]


static func sector(angle: float) -> String:
	return SECTORS[int(round(wrapf(angle, 0.0, 360.0) / 45.0)) % 8]


static func arrow(angle: float) -> String:
	return ARROWS[int(round(wrapf(angle, 0.0, 360.0) / 45.0)) % 8]


static func rotation_word(dir: int) -> String:
	return "anticlockwise" if dir > 0 else "clockwise"


## Returns {"ok": bool, "title": String, "lines": PackedStringArray}.
static func evaluate(ev: Dictionary, target: Dictionary) -> Dictionary:
	match ev["type"]:
		"demo":
			return {"ok": true, "title": "Demo: %s" % target["name"],
				"lines": PackedStringArray(["Yellow path = the input. Now try it yourself."])}
		"fired":
			return _fired(ev, target)
	return _miss(ev, target)


static func _fired(ev: Dictionary, target: Dictionary) -> Dictionary:
	var p: Dictionary = ev["pattern"]
	var lines := PackedStringArray()
	var dur: float = ev["duration"]
	lines.append("Time %.2f s (window %.2f s)   rotation %d°" % [dur, p["max_time"], int(ev["sweep"])])
	if p["id"] != target["id"]:
		lines.append("You rotated %s (Back to %s). %s goes %s (Back to %s)." % [
			rotation_word(p["dir"]), sector(p["to"]), target["name"],
			rotation_word(target["dir"]), sector(target["to"])])
		return {"ok": false, "title": "✗ %s, but the target is %s" % [p["name"], target["name"]], "lines": lines}

	var start_err := absf(GestureRecognizer.angle_diff(ev["start"], p["from"]))
	var end_err := absf(GestureRecognizer.angle_diff(ev["end"], p["to"]))
	var notes := PackedStringArray()
	if start_err > 15.0:
		notes.append("started a little off Back (%s)" % sector(ev["start"]))
	if dur > p["max_time"] * 0.75:
		notes.append("close to the time limit")
	if notes.is_empty():
		lines.append("Clean input.")
	else:
		lines.append("Accepted, but " + ", ".join(notes) + ".")
	if ev.get("no_ball", false):
		lines.append("Input correct, but you need the ball to perform it.")
	return {"ok": true, "title": "✓ %s" % p["name"], "lines": lines}


static func _miss(ev: Dictionary, target: Dictionary) -> Dictionary:
	var lines := PackedStringArray()
	var sweep: float = ev["sweep"]
	var dir := 1 if sweep >= 0.0 else -1
	var dur: float = ev["duration"]
	var want: String = "Back to %s" % sector(target["to"])

	if ev["jump"]:
		lines.append("The stick jumped through the centre. Roll it around the edge instead.")
	elif absf(sweep) < 30.0:
		lines.append("No rotation: you pushed %s. %s is a quarter-circle, %s." % [sector(ev["end"]), target["name"], want])
	elif dir != target["dir"]:
		lines.append("You rotated %s. %s rotates %s (%s)." % [rotation_word(dir), target["name"], rotation_word(target["dir"]), want])
	elif absf(GestureRecognizer.angle_diff(ev["start"], target["from"])) > target["start_tol"]:
		lines.append("You started at %s. Start at Back." % sector(ev["start"]))
	elif absf(sweep) < target["sweep_min"]:
		lines.append("You stopped at %s after %d°. Carry on round to %s." % [sector(ev["end"]), int(absf(sweep)), sector(target["to"])])
	elif absf(sweep) > target["sweep_max"] or absf(GestureRecognizer.angle_diff(ev["end"], target["to"])) > target["end_tol"]:
		lines.append("You went past %s to %s. Stop at %s." % [sector(target["to"]), sector(ev["end"]), sector(target["to"])])
	elif dur > target["max_time"]:
		lines.append("Too slow: %.2f s. The window is %.2f s." % [dur, target["max_time"]])
	elif ev["max_drop"] > GestureRecognizer.MAX_REVERSE:
		lines.append("The rotation wobbled backwards. Keep moving one way.")
	else:
		lines.append("Shape was close but not accepted. Try a cleaner quarter-circle.")
	lines.append("Measured: %s to %s, %d° %s, %.2f s" % [
		sector(ev["start"]), sector(ev["end"]), int(absf(sweep)), rotation_word(dir), dur])
	return {"ok": false, "title": "✗ Not recognised", "lines": lines}


## The ideal stick path for a pattern, for the demo trace.
static func ideal_trace(p: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var sweep := wrapf((float(p["to"]) - float(p["from"])) * p["dir"], 0.0, 360.0)
	for k in 13:
		var a := deg_to_rad(float(p["from"]) + p["dir"] * sweep * k / 12.0)
		out.append(Vector2(cos(a), sin(a)))
	return out
