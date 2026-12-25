class_name InPlaceClip
extends RefCounted
## A mocap clip made to play in place (close control): the travel it has through
## the capture volume is taken out of its hips, so only the simulation moves the
## player. The root is the hips' path over the floor, smoothed over about a
## stride. Its heading is the direction of travel when the clip moves, so the
## steps stay along the player's run and the body keeps the angle it had to its
## run; nearly still, it is the hips' own heading. The hips keep their sway, bob
## and turn relative to that root.

const HZ := 60.0
const SMOOTH := 0.2  ## s: the root's smoothing (Gaussian sigma)
## Root speed (m/s) where the heading starts to follow the travel, and where it
## follows it fully.
const TRAVEL_FROM := 0.2
const TRAVEL_FULL := 0.5


## The root path of `src` (a clip retargeted to our skeleton; its hips position
## track in units of the skeleton's motion_scale) sampled at HZ from t = 0:
## "pos" (PackedVector2Array: x, z on the floor, m) and "yaw" (heading from +Z
## toward +X, rad, unwrapped). With follow_travel off the heading is the
## hips' own throughout (an action that turns on the spot, see DragClip).
static func root_path(src: Animation, motion_scale: float, follow_travel := true) -> Dictionary:
	var pt := _hips_track(src, Animation.TYPE_POSITION_3D)
	var rt := _hips_track(src, Animation.TYPE_ROTATION_3D)
	var n := int(src.length * HZ) + 1
	var raw := PackedVector2Array()
	var hips := PackedFloat32Array()
	for k in n:
		var t := minf(k / HZ, src.length)
		var p := src.position_track_interpolate(pt, t) * motion_scale
		raw.append(Vector2(p.x, p.z))
		var z := Basis(src.rotation_track_interpolate(rt, t)) * Vector3(0, 0, 1)
		hips.append(atan2(z.x, z.z))
	var pos := _smooth_points(raw)
	var yaw := PackedFloat32Array()
	for k in n:
		var a := maxi(k - 1, 0)
		var b := mini(k + 1, n - 1)
		var v := (pos[b] - pos[a]) * HZ / float(maxi(b - a, 1))
		var w := smoothstep(TRAVEL_FROM, TRAVEL_FULL, v.length()) if follow_travel else 0.0
		var y := hips[k] + wrapf(atan2(v.x, v.y) - hips[k], -PI, PI) * w
		if k > 0:
			y = yaw[k - 1] + wrapf(y - yaw[k - 1], -PI, PI)
		yaw.append(y)
	return {"pos": pos, "yaw": _smooth_values(yaw)}


## The root at clip time t: [position (Vector2 x, z, m), yaw].
static func root_at(path: Dictionary, t: float) -> Array:
	var pos: PackedVector2Array = path.pos
	var yaw: PackedFloat32Array = path.yaw
	var f := clampf(t * HZ, 0.0, pos.size() - 1.0)
	var i := mini(int(f), pos.size() - 2)
	var w := f - i
	return [pos[i].lerp(pos[i + 1], w), lerpf(yaw[i], yaw[i + 1], w)]


## A copy of `src` that plays in place: hips position relative to the root, in
## the root's heading; hips rotation turned by the root's heading.
## follow_travel: see root_path.
static func make(src: Animation, motion_scale: float, follow_travel := true) -> Animation:
	var path := root_path(src, motion_scale, follow_travel)
	var a := src.duplicate(true) as Animation
	var pt := _hips_track(a, Animation.TYPE_POSITION_3D)
	var rt := _hips_track(a, Animation.TYPE_ROTATION_3D)
	for i in a.track_get_key_count(pt):
		var r := root_at(path, a.track_get_key_time(pt, i))
		var p: Vector3 = a.track_get_key_value(pt, i)
		var rel := Vector3(p.x - r[0].x / motion_scale, 0.0, p.z - r[0].y / motion_scale).rotated(Vector3.UP, -r[1])
		a.track_set_key_value(pt, i, Vector3(rel.x, p.y, rel.z))
	for i in a.track_get_key_count(rt):
		var r := root_at(path, a.track_get_key_time(rt, i))
		var q: Quaternion = a.track_get_key_value(rt, i)
		a.track_set_key_value(rt, i, Quaternion(Vector3.UP, -r[1]) * q)
	return a


static func _hips_track(a: Animation, kind: int) -> int:
	for i in a.get_track_count():
		if a.track_get_type(i) == kind and String(a.track_get_path(i)).ends_with(":Hips"):
			return i
	return -1


static func _weights() -> PackedFloat32Array:
	var s := SMOOTH * HZ
	var w := PackedFloat32Array()
	for j in range(-int(3.0 * s), int(3.0 * s) + 1):
		w.append(exp(-0.5 * j * j / (s * s)))
	return w


static func _smooth_points(v: PackedVector2Array) -> PackedVector2Array:
	var w := _weights()
	var half := w.size() / 2
	var out := PackedVector2Array()
	for k in v.size():
		var sum := Vector2.ZERO
		var total := 0.0
		for j in w.size():
			var i := k + j - half
			if i >= 0 and i < v.size():
				sum += v[i] * w[j]
				total += w[j]
		out.append(sum / total)
	return out


static func _smooth_values(v: PackedFloat32Array) -> PackedFloat32Array:
	var w := _weights()
	var half := w.size() / 2
	var out := PackedFloat32Array()
	for k in v.size():
		var sum := 0.0
		var total := 0.0
		for j in w.size():
			var i := k + j - half
			if i >= 0 and i < v.size():
				sum += v[i] * w[j]
				total += w[j]
		out.append(sum / total)
	return out
