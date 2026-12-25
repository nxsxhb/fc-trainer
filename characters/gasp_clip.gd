class_name GaspClip
extends RefCounted
## The GASP locomotion loops (movement Phase 2): the run and sprint of Epic's
## Game Animation Sample, retargeted to our skeleton at import (see
## gasp_bone_map.tres; Fix Silhouette on the arms only, since the mannequin
## stands in an A-pose), made into one-cycle loops for the run cycle's blend
## (see Footballer). Each capture holds four strides; the cycle is the stretch
## whose two ends are most alike (found offline), so it loops with no visible
## seam. make() then:
## - starts it on the left foot's touchdown and puts the right foot's at half
##   the cycle, as GaitClock expects (each half is timed on its own);
## - folds the spine and neck bones our skeleton lacks into the next bone up,
##   so the trunk and head keep the capture's orientation;
## - straightens the trunk by the cycle's "upright" (rad), what our skeleton's
##   longer chest adds to the capture's lean;
## - plays it in place: the root's travel is taken out (the simulation moves
##   the player). The hips keep their place behind the root, which in the
##   capture follows the leaning body's centre of mass;
## - spreads what the two ends still differ by over the cycle.

const RUN_PATH := "res://assets/animations/gasp/M_Neutral_Run_Loop_F.fbx"
const SPRINT_PATH := "res://assets/animations/gasp/M_Neutral_Sprint_Loop_F.fbx"
## Each cycle in its capture (s): where it starts, how long it is, and where the
## left and right feet touch down (the ball of the foot or the ankle within 4 cm
## of its lowest, as measured for the UAL clips); and the trunk straightening
## (rad, 7.3° and 5.6°), which brings the hips-to-neck line back to the
## capture's own lean over the cycle: 25° running, 30° sprinting.
const RUN := {"path": RUN_PATH, "from": 0.6167, "length": 0.6417, "left": 0.6487, "right": 0.9572, "upright": 0.1274}
const SPRINT := {"path": SPRINT_PATH, "from": 0.1083, "length": 0.5083, "left": 0.5005, "right": 0.2522, "upright": 0.0977}
## Bones our skeleton lacks, each with the bone it folds into.
const FOLD := [[&"spine_01", &"Spine"], [&"spine_03", &"Chest"], [&"neck_02", &"Head"]]
const HZ := 60.0


static func available() -> bool:
	return ResourceLoader.exists(RUN_PATH) and ResourceLoader.exists(SPRINT_PATH)


## The library ("Run", "Sprint") for the skeleton `sk`.
static func library(sk: Skeleton3D) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	lib.add_animation(&"Run", make(RUN, sk))
	lib.add_animation(&"Sprint", make(SPRINT, sk))
	return lib


## One cycle of the capture `spec` describes (see RUN), for the skeleton `sk`.
static func make(spec: Dictionary, sk: Skeleton3D) -> Animation:
	var lib: AnimationLibrary = load(spec.path)
	var src := lib.get_animation(lib.get_animation_list()[0])
	var span: float = spec.length
	var from: float = spec.from
	var left := fposmod(float(spec.left) - from, span)  # in the cycle's own time
	var right := fposmod(float(spec.right) - float(spec.left), span)  # after the left
	var n := ceili(span * HZ)
	# Key k's time in the cycle (0..span from its start), so that the left foot
	# lands at key 0 and the right half way.
	var at := PackedFloat32Array()
	for k in n:
		var p := float(k) / n
		var s := right * p * 2.0 if p < 0.5 else right + (span - right) * (p - 0.5) * 2.0
		at.append(fposmod(left + s, span))
	var folds := {}
	for f: Array in FOLD:
		var t := _track(src, f[0], Animation.TYPE_ROTATION_3D)
		if t >= 0:
			folds[f[1]] = t
	var a := Animation.new()
	a.length = span
	a.loop_mode = Animation.LOOP_LINEAR
	for i in src.get_track_count():
		var kind := src.track_get_type(i)
		var path := src.track_get_path(i)
		var bone := StringName(String(path).get_slice(":", 1))
		if bone == &"Root" or sk.find_bone(bone) < 0:
			continue
		if kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_POSITION_3D and kind != Animation.TYPE_SCALE_3D:
			continue
		var t := a.add_track(kind)
		a.track_set_path(t, path)
		match kind:
			Animation.TYPE_ROTATION_3D:
				var fold: int = folds.get(bone, -1)
				var seam := _rotation(src, i, fold, from) * _rotation(src, i, fold, from + span).inverse()
				for k in n:
					var q := Quaternion.IDENTITY.slerp(seam, at[k] / span) * _rotation(src, i, fold, from + at[k])
					a.rotation_track_insert_key(t, span * k / n, q.normalized())
			Animation.TYPE_POSITION_3D:
				var seam := src.position_track_interpolate(i, from + span) - src.position_track_interpolate(i, from)
				for k in n:
					a.position_track_insert_key(t, span * k / n, src.position_track_interpolate(i, from + at[k]) - seam * (at[k] / span))
			Animation.TYPE_SCALE_3D:
				for k in n:
					a.scale_track_insert_key(t, span * k / n, src.scale_track_interpolate(i, from + at[k]))
	_straighten(a, sk, spec.upright)
	return a


## Turns the spine (and all above it) back by `angle` about the body's
## left-right axis (skeleton +X), whatever way the hips face.
static func _straighten(a: Animation, sk: Skeleton3D, angle: float) -> void:
	if angle == 0.0:
		return
	var spine := _track(a, &"Spine", Animation.TYPE_ROTATION_3D)
	var hips := _track(a, &"Hips", Animation.TYPE_ROTATION_3D)
	var root_rest := sk.get_bone_rest(sk.find_bone("Root")).basis.get_rotation_quaternion()
	var back := Quaternion(Vector3.RIGHT, -angle)
	for k in a.track_get_key_count(spine):
		var g := root_rest * a.rotation_track_interpolate(hips, a.track_get_key_time(spine, k))
		var q: Quaternion = a.track_get_key_value(spine, k)
		a.track_set_key_value(spine, k, (g.inverse() * back * g * q).normalized())


static func _rotation(src: Animation, track: int, fold: int, t: float) -> Quaternion:
	var q := src.rotation_track_interpolate(track, t)
	return src.rotation_track_interpolate(fold, t) * q if fold >= 0 else q


static func _track(a: Animation, bone: StringName, kind: int) -> int:
	for i in a.get_track_count():
		if a.track_get_type(i) == kind and String(a.track_get_path(i)).ends_with(":" + bone):
			return i
	return -1
