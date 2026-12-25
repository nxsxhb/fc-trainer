class_name DragClip
extends RefCounted
## The sole drag-back (movement Stage A1) as one football action, built once
## for our skeleton from two captures:
## - Rohr's D02 drag: the right foot reaches over the ball, its sole comes down
##   on top, pulls the ball back and lets go, while the left foot is planted
##   beside the ball and the body sits back over it;
## - Epic's GASP standing 180-degree turn to the right (Stand_Turn_180_R): the
##   right foot pivots, the left steps across, the right steps round.
## The two captures don't share a stance, so they are joined on the planted
## left foot: the turn is turned and moved so that, at the join, its hips face
## where D02's do and its left foot is where D02's is. Then the two cross-fade
## over BLEND, the right foot coming down from the pull onto the turn's pivot.
## The joined clip plays in place (InPlaceClip, its heading from the hips
## throughout: the body barely travels, and turns); its root path is the body's
## travel and turn, which DragAction moves the player by (its TRAVEL and YAW
## tables are measured from it). The left foot's drag plays it mirrored
## (ActionLayer.mirrored).
## The turn's Root bone carries its rotation (GASP's root motion); it is folded
## into the hips, so the joined clip has no Root track.

const D02_PATH := "res://assets/animations/rohr_soccer/02_Dribble_02.fbx"
const TURN_PATH := "res://assets/animations/gasp/M_Neutral_Stand_Turn_180_R.fbx"
## In D02 (s): FROM, the left foot has just landed and the right heel lifts;
## JOIN, the sole has let go of the ball and the foot is on its way back down.
const FROM := 3.50
const JOIN := 4.10
## The cross-fade into the turn (s), and how much of the turn follows the join.
const BLEND := 0.2
const TURN_LENGTH := 1.5
const HZ := 60.0


static func available() -> bool:
	return ResourceLoader.exists(D02_PATH) and ResourceLoader.exists(TURN_PATH)


## The joined clip for the skeleton `sk`, in place (right foot's drag).
static func make(sk: Skeleton3D) -> Animation:
	return InPlaceClip.make(joined(sk), sk.motion_scale, false)


## The joined clip with the body's travel and turn still in its hips (the
## capture's own frame), as InPlaceClip takes it.
static func joined(sk: Skeleton3D) -> Animation:
	var d02 := (load(D02_PATH) as AnimationLibrary).get_animation(&"clip")
	var lib: AnimationLibrary = load(TURN_PATH)
	var turn := lib.get_animation(lib.get_animation_list()[0])
	var ms := sk.motion_scale
	var hips := sk.find_bone("Hips")
	var root_q := _track(turn, &"Root", Animation.TYPE_ROTATION_3D)
	var folds := {}
	for f: Array in GaspClip.FOLD:
		var t := _track(turn, f[0], Animation.TYPE_ROTATION_3D)
		if t >= 0:
			folds[f[1]] = t
	# The bones either capture turns (ours only), and where D02 keys them.
	var bones: Array[int] = []
	for a: Animation in [d02, turn]:
		for i in a.get_track_count():
			if a.track_get_type(i) != Animation.TYPE_ROTATION_3D:
				continue
			var b := sk.find_bone(String(a.track_get_path(i)).get_slice(":", 1))
			if b >= 0 and b != sk.find_bone("Root") and not bones.has(b):
				bones.append(b)
	var node := String(d02.track_get_path(0)).get_slice(":", 0)

	# The turn placed on D02 at the join: its hips facing where D02's do, its
	# left foot where D02's is.
	var at := JOIN - FROM
	var d_pose := _pose(sk, bones, d02, JOIN, -1, {})
	var t_pose := _pose(sk, bones, turn, 0.0, root_q, folds)
	var d_glob := _globals(sk, d_pose)
	var t_glob := _globals(sk, t_pose)
	var turn_by := _heading(sk, d_glob) - _heading(sk, t_glob)
	var spin := Quaternion(Vector3.UP, turn_by)
	var d_foot := _sole(sk, d_glob, "LeftFoot")
	var t_foot := _sole(sk, t_glob, "LeftFoot")
	var shift := d_foot - spin * t_foot  # m, skeleton space

	var a := Animation.new()
	var n := int(ceilf((at + TURN_LENGTH) * HZ)) + 1
	a.length = (n - 1) / HZ
	var tracks := {}
	for b in bones:
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, NodePath(node + ":" + sk.get_bone_name(b)))
		tracks[b] = t
	var pos_track := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(pos_track, NodePath(node + ":Hips"))
	for k in n:
		var c := k / HZ
		var w := smoothstep(0.0, BLEND, c - at) if c > at else 0.0
		var dp := _pose(sk, bones, d02, FROM + c, -1, {}) if w < 1.0 else {}
		var tp := _pose(sk, bones, turn, c - at, root_q, folds) if w > 0.0 else {}
		if w > 0.0:  # the turn, placed
			var h: Array = tp[hips]
			tp[hips] = [spin * (h[0] as Quaternion), spin * (h[1] as Vector3) + shift / ms]
		for b in bones:
			var q: Quaternion
			if w <= 0.0:
				q = dp[b][0]
			elif w >= 1.0:
				q = tp[b][0]
			else:
				q = (dp[b][0] as Quaternion).slerp(tp[b][0], w)
			a.rotation_track_insert_key(tracks[b], c, q.normalized())
		var p: Vector3
		if w <= 0.0:
			p = dp[hips][1]
		elif w >= 1.0:
			p = tp[hips][1]
		else:
			p = (dp[hips][1] as Vector3).lerp(tp[hips][1], w)
		a.position_track_insert_key(pos_track, c, p)
	return a


## Each bone's local [rotation, position (track units)] in clip `a` at t. The
## turn's Root rotation (root_q >= 0) is folded into the hips; `folds` are the
## GASP spine and neck bones our skeleton lacks (GaspClip.FOLD).
static func _pose(sk: Skeleton3D, bones: Array[int], a: Animation, t: float, root_q: int,
		folds: Dictionary) -> Dictionary:
	var out := {}
	var hips := sk.find_bone("Hips")
	for b in bones:
		var name := sk.get_bone_name(b)
		var rest := sk.get_bone_rest(b)
		var q := rest.basis.get_rotation_quaternion()
		var r := _track(a, StringName(name), Animation.TYPE_ROTATION_3D)
		if r >= 0:
			q = GaspClip._rotation(a, r, folds.get(StringName(name), -1), t)
		var p := rest.origin / sk.motion_scale
		var m := _track(a, StringName(name), Animation.TYPE_POSITION_3D)
		if m >= 0:
			p = a.position_track_interpolate(m, t)
		if b == hips and root_q >= 0:
			var rq := a.rotation_track_interpolate(root_q, t)
			q = rq * q
			p = rq * p
		out[b] = [q, p]
	return out


## Every bone's transform in skeleton space for a pose from _pose (bones it
## doesn't hold at rest), positions in m.
static func _globals(sk: Skeleton3D, pose: Dictionary) -> Array[Transform3D]:
	var g: Array[Transform3D] = []
	g.resize(sk.get_bone_count())
	for b in sk.get_bone_count():  # parents come before their children
		var local := sk.get_bone_rest(b)
		if pose.has(b):
			local = Transform3D(Basis(pose[b][0] as Quaternion), (pose[b][1] as Vector3) * sk.motion_scale)
		var parent := sk.get_bone_parent(b)
		g[b] = g[parent] * local if parent >= 0 else local
	return g


## Where the hips face (rad, from +Z toward +X): square to the line between the hips joints.
static func _heading(sk: Skeleton3D, g: Array[Transform3D]) -> float:
	var right := g[sk.find_bone("RightUpperLeg")].origin - g[sk.find_bone("LeftUpperLeg")].origin
	right.y = 0.0
	var fwd := Vector3.UP.cross(right.normalized())
	return atan2(fwd.x, fwd.z)


## The sole under the ball of `foot` (LeftFoot or RightFoot): the point that is
## on the ground under the toe joint at rest, carried with the foot.
static func _sole(sk: Skeleton3D, g: Array[Transform3D], foot: String) -> Vector3:
	return g[sk.find_bone(foot)] * sole_point(sk, foot)


## The sole point of `foot` in the foot bone's own frame (see _sole).
static func sole_point(sk: Skeleton3D, foot: String) -> Vector3:
	var f := _rest_global(sk, sk.find_bone(foot))
	var toe := _rest_global(sk, sk.find_bone(foot.replace("Foot", "Toes")))
	return f.affine_inverse() * Vector3(toe.origin.x, 0.0, toe.origin.z)


## Out of the sole (down, standing) in the foot bone's own frame.
static func sole_normal(sk: Skeleton3D, foot: String) -> Vector3:
	return (_rest_global(sk, sk.find_bone(foot)).basis.inverse() * Vector3.DOWN).normalized()


static func _rest_global(sk: Skeleton3D, b: int) -> Transform3D:
	var g := Transform3D.IDENTITY
	while b >= 0:
		g = sk.get_bone_rest(b) * g
		b = sk.get_bone_parent(b)
	return g


static func _track(a: Animation, bone: StringName, kind: int) -> int:
	for i in a.get_track_count():
		if a.track_get_type(i) == kind and String(a.track_get_path(i)).get_slice(":", 1) == String(bone):
			return i
	return -1
