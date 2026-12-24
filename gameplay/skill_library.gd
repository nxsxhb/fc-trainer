class_name SkillLibrary
extends RefCounted
## FC26 skill-move inputs the simulator knows (source: docs/controls-spec.md).
## Gesture angles are in the player's frame, degrees: 0 = right, 90 = forward,
## 180 = left, -90 = back. dir: +1 anticlockwise, -1 clockwise (stick seen from above).
## Tolerances are the simulator's own (FC's windows are unpublished), set on the
## strict side so that a clean input here should be clean in FC.

const ROULETTE_TOLERANCE := {
	"start_tol": 30.0,  # deg around Back
	"end_tol": 25.0,  # deg around Left / Right
	"sweep_min": 75.0,  # deg of rotation required
	"sweep_max": 140.0,
	"max_time": 0.40,  # s from Back to the end point
}

const LEARN := {
	"roulette": "WHAT: a 360° spin that drags the ball across your body with the soles, carrying you sideways while your back shields the ball mid-spin.\nWHEN: to roll around a close defender who is square in front of you, or to switch lanes in tight space. It is slow and kills momentum, so it is a poor choice at full sprint or against a defender at distance.\nINPUT (3★): RS quarter-circle from Back (↓) to Left (←) for Roulette Right, or Back to Right (→) for Roulette Left. FC notation: \"R rotate ↓ through ←\".\nTIMING: the simulator accepts the quarter-circle within 0.40 s.\nKEYBOARD: hold ↓, press ←, release ↓.   MOUSE: hold right button, drag down, then sweep round.",
}


static func patterns() -> Array:
	return [
		_roulette("roulette_right", "Roulette Right", "R rotate ↓ through ←", 180.0, -1, 1.0),
		_roulette("roulette_left", "Roulette Left", "R rotate ↓ through →", 0.0, 1, -1.0),
	]


static func find(id: String) -> Dictionary:
	for p: Dictionary in patterns():
		if p["id"] == id:
			return p
	return {}


## side: +1 moves the player to their right, -1 to their left (simulator assumption).
static func _roulette(id: String, display: String, notation: String, to: float, dir: int, side: float) -> Dictionary:
	var p := {
		"id": id, "name": display, "notation": notation, "stars": 3, "move": "roulette",
		"from": -90.0, "to": to, "dir": dir, "side": side,
	}
	p.merge(ROULETTE_TOLERANCE)
	return p
