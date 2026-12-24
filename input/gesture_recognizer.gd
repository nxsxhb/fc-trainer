class_name GestureRecognizer
extends RefCounted
## Recognises right-stick rotation gestures (Roulette for now) from a stream of
## stick samples. Pure: no engine input access. Feed samples with push(), so it
## can be driven by the game or by a headless test.
##
## Samples are Vector2 in the caller's reference frame: x = right, y = forward.
## Angles are degrees: 0 = right, 90 = forward, ±180 = left, -90 = back.
##
## An "episode" runs from the stick leaving neutral until it has been neutral for
## longer than NEUTRAL_GAP (short gaps are allowed: keyboard key changes).
## A pattern fires the moment it is completed, not on release. An episode that
## ends without firing is returned as a "miss" with measurements for the coach.

const DEADZONE := 0.5
const NEUTRAL_GAP := 0.08  # s
const MAX_EPISODE := 1.5  # s of samples kept
const MAX_REVERSE := 25.0  # deg the stick may wobble backwards mid-rotation
const MAX_STEP := 135.0  # deg; a bigger jump between samples went through the centre


class Sample:
	var t: float
	var v: Vector2
	var angle: float

	func _init(time: float, vec: Vector2) -> void:
		t = time
		v = vec
		angle = rad_to_deg(atan2(vec.y, vec.x))


## Pattern dictionaries, see SkillLibrary.
var patterns: Array = []

var _time := 0.0
var _episode: Array[Sample] = []
var _neutral_since := -1.0
var _fired := false


## True while a gesture is in progress (stick deflected, or only briefly neutral).
func in_episode() -> bool:
	return not _episode.is_empty()


func reset() -> void:
	_episode.clear()
	_neutral_since = -1.0
	_fired = false


## Returns {} most ticks; {"type": "fired", ...} when a pattern completes;
## {"type": "miss", ...} when an episode ends without one.
func push(v: Vector2, dt: float) -> Dictionary:
	_time += dt
	if v.length() >= DEADZONE:
		_neutral_since = -1.0
		_episode.append(Sample.new(_time, v))
		while _episode.size() > 1 and _time - _episode[0].t > MAX_EPISODE:
			_episode.pop_front()
		if not _fired:
			for p: Dictionary in patterns:
				var m := _match(p)
				if not m.is_empty():
					_fired = true
					return m
		return {}

	if _episode.is_empty():
		return {}
	if _neutral_since < 0.0:
		_neutral_since = _time
	if _time - _neutral_since < NEUTRAL_GAP:
		return {}
	var ev := {} if _fired else _measure_miss()
	reset()
	return ev


func _match(p: Dictionary) -> Dictionary:
	var n := _episode.size()
	if n < 2:
		return {}
	var last := _episode[n - 1]
	if absf(angle_diff(last.angle, p["to"])) > p["end_tol"]:
		return {}
	# Try start points from newest to oldest within the time window.
	for j in range(n - 2, -1, -1):
		var s := _episode[j]
		if last.t - s.t > p["max_time"]:
			break
		if absf(angle_diff(s.angle, p["from"])) > p["start_tol"]:
			continue
		var path := _measure(j, n - 1, p["dir"])
		if path["valid"] and path["progress"] >= p["sweep_min"] and path["progress"] <= p["sweep_max"] \
				and path["max_drop"] <= MAX_REVERSE:
			return {
				"type": "fired", "pattern": p,
				"duration": last.t - s.t, "sweep": path["progress"],
				"start": s.angle, "end": last.angle, "trace": _trace(j),
			}
	return {}


## Progress (deg) in direction dir (+1 anticlockwise, -1 clockwise) from sample a to b.
func _measure(a: int, b: int, dir: int) -> Dictionary:
	var progress := 0.0
	var peak := 0.0
	var max_drop := 0.0
	var valid := true
	for i in range(a + 1, b + 1):
		var d := angle_diff(_episode[i].angle, _episode[i - 1].angle)
		if absf(d) > MAX_STEP:
			valid = false
			break
		progress += d * dir
		peak = maxf(peak, progress)
		max_drop = maxf(max_drop, peak - progress)
	return {"valid": valid, "progress": progress, "max_drop": max_drop}


func _measure_miss() -> Dictionary:
	var n := _episode.size()
	var first := _episode[0]
	var last := _episode[n - 1]
	# The rotation starts where the stick last sat near its first direction.
	var j := 0
	for i in n:
		if absf(angle_diff(_episode[i].angle, first.angle)) <= 20.0:
			j = i
	var ccw := _measure(j, n - 1, 1)
	var dir := 1 if ccw["progress"] >= 0.0 else -1
	var path := _measure(j, n - 1, dir)
	return {
		"type": "miss",
		"start": _episode[j].angle, "end": last.angle,
		"sweep": ccw["progress"],  # signed: + anticlockwise, - clockwise
		"duration": last.t - _episode[j].t,
		"jump": not _measure(0, n - 1, 1)["valid"],
		"max_drop": path["max_drop"],
		"trace": _trace(0),
	}


func _trace(from_index: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(from_index, _episode.size()):
		out.append(_episode[i].v)
	return out


func live_trace() -> PackedVector2Array:
	return _trace(0)


static func angle_diff(a: float, b: float) -> float:
	return wrapf(a - b, -180.0, 180.0)
