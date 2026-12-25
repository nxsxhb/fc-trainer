class_name ActionLayer
extends RefCounted
## The action layer (movement Phase 1): football mocap actions with contact
## markers (KickAction) drawn over everything else the character's
## AnimationTree plays, body part by body part:
## - the whole body, for an action played standing;
## - the kicking leg (a node for each side, filtered to that leg) and the upper
##   body (spine, arms, head), for one played on the run, over the run cycle's
##   hips and other leg.
## Each part has its own player of the clip, seeked to the action's time every
## frame, as close control's are. The clip plays in place (InPlaceClip), and
## mirrored for a left-foot kick: our skeleton is left-right symmetric, so
## swapping the Left and Right tracks and reflecting them across the body's
## middle plane gives the same kick off the other foot.
## The kicking foot follows the clip's own foot path (reach): where the clip has
## the ankle and how it turns the foot, relative to the ground under the body,
## by leg IK. On the run the leg hangs from the run cycle's hips, not the clip's
## (opened for the side-foot), so its joint rotations alone would put the foot
## elsewhere. Around the contact, the path is moved by what the ball's centre and
## the clip's contact point differ by, so the inside of the foot meets the ball
## on the contact frame.
## The drag-back (DragAction, Stage A1) plays on the whole-body part. Its
## dragging foot's sole is held on the ball's top around the contact (leg IK,
## the hips following if the ball is out of reach), and a foot the clip has
## planted stays where it was put down while the body steps in to the ball or
## turns more or less than the capture did (reach_drag).
## The hook turn (HookAction, Stage A2) plays the same way, its hooking foot's
## inside held onto the ball around the contact instead of the sole.

const PARTS := ["act_full", "act_leg_l", "act_leg_r", "act_upper"]
const LEGS := [["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "ball_leaf_l"],
	["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes", "ball_leaf_r"]]
## Not the upper body: the hips, the ground root and the legs.
const LOWER := ["Root", "Hips", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "ball_leaf_l",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes", "ball_leaf_r"]
## The most the foot IK moves the kicking foot off the clip's path (m).
const MAX_SHIFT := 0.3
## The foot paths are sampled at PATH_HZ from PATH_FROM s to the clip's END.
const PATH_FROM := 1.0
const PATH_HZ := 120.0
## Drag-back: a foot is planted in the clip while its sole is below PLANT_LOW..
## PLANT_HIGH (m) and moves slower than PLANT_SLOW..PLANT_FAST (m/s) over the
## capture's floor (the in-place clip plus its root path); sampled at PLANT_HZ.
## A foot is held while it is more than half planted. As the clip lifts it, it
## eases from there onto the clip's own path over LET_GO (clip s), the step it
## takes. If the body gets more than PIN_MAX (m) from where it is held, it takes
## a quick step (LET_GO, lifted STEP_LIFT m) to where the clip has it.
const PLANT_LOW := 0.03
const PLANT_HIGH := 0.06
const PLANT_SLOW := 0.3
const PLANT_FAST := 0.6
const PLANT_HZ := 60.0
const PIN_MAX := 0.35
const LET_GO := 0.12
const STEP_LIFT := 0.06
const FEET := ["LeftFoot", "RightFoot"]  ## GaitClock.Foot order

static var _lib: AnimationLibrary
## Per clip: the kicking foot's path in skeleton space, [ankle positions
## (PackedVector3Array), foot rotations (Array of Quaternion)].
static var _paths := {}
## Per drag-back clip: per foot (GaitClock.Foot order), how planted it is
## (0..1, PackedFloat32Array at PLANT_HZ from 0).
static var _plants := {}

var _tree: AnimationTree
var _bt: AnimationNodeBlendTree
var _shown := &""
## Drag-back: per foot, the sole point and its outward normal in the foot
## bone's frame (DragClip); whether it is held, where (world) and how far off
## the clip's pose that is; and as it is let go, that offset and when.
var _sole_at: Array[Vector3] = []
var _sole_n: Array[Vector3] = []
## Hook turn: per foot, the inside of the boot and out of it (HookClip.inside).
var _inside_at: Array[Vector3] = []
var _inside_n: Array[Vector3] = []
var _pinned: Array[bool] = [false, false]
var _pins: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _held: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _let_go: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _let_go_at: Array[float] = [0.0, 0.0]
var _stepping: Array[bool] = [false, false]


## Adds the layer's nodes over `below` (the node that fed the output). Returns
## the node to feed the output from now: the layer's top, or `below` when the
## clip is not in the project.
func build(tree: AnimationTree, bt: AnimationNodeBlendTree, below: StringName,
		skeleton: Skeleton3D) -> StringName:
	var lib := _library(skeleton)
	if lib == null:
		return below
	_tree = tree
	_bt = bt
	_sole_at.clear()
	_sole_n.clear()
	_inside_at.clear()
	_inside_n.clear()
	for f: String in FEET:
		_sole_at.append(DragClip.sole_point(skeleton, f))
		_sole_n.append(DragClip.sole_normal(skeleton, f))
		var ins: Array = HookClip.inside(skeleton, f)
		_inside_at.append(ins[0])
		_inside_n.append(ins[1])
	tree.add_animation_library("act", lib)
	var src := lib.get_animation(KickAction.CLIP)
	var prev := below
	for part: String in PARTS:
		var clip := AnimationNodeAnimation.new()
		clip.animation = "act/" + String(KickAction.CLIP_MIRRORED if part == "act_leg_l" else KickAction.CLIP)
		bt.add_node(part + "_clip", clip)
		bt.add_node(part + "_seek", AnimationNodeTimeSeek.new())
		bt.connect_node(part + "_seek", 0, part + "_clip")
		var blend := AnimationNodeBlend2.new()
		if part != "act_full":
			blend.filter_enabled = true
			for i in src.get_track_count():
				var path := src.track_get_path(i)
				var bone := String(path).get_slice(":", 1)
				var on := false
				match part:
					"act_leg_l":
						on = bone in LEGS[0]
					"act_leg_r":
						on = bone in LEGS[1]
					"act_upper":
						on = not bone in LOWER
				if on:
					blend.set_filter_path(path, true)
		bt.add_node(part, blend)
		bt.connect_node(part, 0, prev)
		bt.connect_node(part, 1, part + "_seek")
		prev = part
	_shown = KickAction.CLIP
	return prev


## This frame's weights and clip time, `behind` s before the simulation's tick.
func apply(a: KickAction, behind: float) -> void:
	if _tree == null:
		return
	var on := a != null and a.active
	var left := on and a.foot == GaitClock.Foot.LEFT
	var leg := a.leg if on else 0.0
	_tree.set("parameters/act_full/blend_amount", a.full if on else 0.0)
	_tree.set("parameters/act_leg_l/blend_amount", leg if left else 0.0)
	_tree.set("parameters/act_leg_r/blend_amount", 0.0 if left else leg)
	_tree.set("parameters/act_upper/blend_amount", a.upper if on else 0.0)
	if not on:
		return
	var clip := a.clip_name()
	if clip != _shown:
		_shown = clip
		for part: String in ["act_full", "act_upper"]:
			(_bt.get_node(part + "_clip") as AnimationNodeAnimation).animation = "act/" + String(clip)
	var t := a.drawn_time(behind)
	for part: String in PARTS:
		_tree.set("parameters/%s_seek/seek_request" % part, t)


## The kicking foot on the clip's path, onto the ball (after the tree and the
## motion layer's lean): the clip's ankle and foot turn at the drawn time,
## shifted by where the ball's centre is against where the clip's contact point
## puts it (eased in over the last moments before the contact and out after it,
## and lowered to the ball if the clip has it higher); all of it by the kicking
## leg's weight. legs: per foot, [upper leg, lower leg, foot, toes] bone ids.
func reach(sk: Skeleton3D, legs: Array, a: KickAction, behind: float) -> void:
	if a == null or not a.active or legs.size() != 2:
		return
	var w := maxf(a.full, a.leg)
	if a.leg > 0.001:
		w = maxf(w, a.ik_weight(behind))  # the leg hands back only once off the ball
	var path: Array = _paths.get(a.clip_name(), [])
	if w < 0.001 or path.is_empty():
		return
	var at: PackedVector3Array = path[0]
	var turns: Array = path[1]
	var k := clampf((a.drawn_time(behind) - PATH_FROM) * PATH_HZ, 0.0, at.size() - 1.001)
	var i := int(k)
	var ankle_goal := at[i].lerp(at[i + 1], k - i)
	var foot_goal: Quaternion = (turns[i] as Quaternion).slerp(turns[i + 1], k - i)
	var fwd := Vector3(a.facing_at.x, 0.0, a.facing_at.z).normalized()
	var right := fwd.cross(Vector3.UP)
	var c := a.contact_point()
	var shift := a.ball_at - (a.body_at + fwd * c.x + right * c.y)
	shift.y = minf(KickAction.ANKLE_AT_BALL - c.z, 0.0)
	shift = shift.limit_length(MAX_SHIFT) * a.ik_weight(behind)
	var to_sk := sk.get_global_transform_interpolated().affine_inverse()
	ankle_goal += to_sk.basis * shift
	var ids: Array = legs[a.foot]
	var ankle := sk.get_bone_global_pose(ids[2])
	var goal := ankle.origin.lerp(ankle_goal, w)
	_hips_to(sk, ids, goal)
	MotionLayer.solve_leg(sk, ids, goal, ankle.basis.get_rotation_quaternion().slerp(foot_goal, w),
		(to_sk.basis * fwd).normalized())


## The drag-back (see DragAction): its clip on the whole body at its time as
## drawn, `behind` s before the simulation's tick. The kick's parts stand down.
func apply_drag(d: DragAction, behind: float) -> void:
	var clip := d.clip_name()
	if _tree == null or not _lib.has_animation(clip):
		return
	_tree.set("parameters/act_full/blend_amount", d.full)
	_tree.set("parameters/act_leg_l/blend_amount", 0.0)
	_tree.set("parameters/act_leg_r/blend_amount", 0.0)
	_tree.set("parameters/act_upper/blend_amount", 0.0)
	if clip != _shown:
		_shown = clip
		for part: String in ["act_full", "act_upper"]:
			(_bt.get_node(part + "_clip") as AnimationNodeAnimation).animation = "act/" + String(clip)
	_tree.set("parameters/act_full_seek/seek_request", d.drawn_time(behind))


## The drag-back's feet (after the tree): the dragging foot's sole onto the
## ball's top (centre `ball`, world, as drawn), shifted from where the clip has
## it by up to MAX_SHIFT and eased in and out around the contact
## (DragAction.ik_weight); the hips follow if the ball is beyond the leg. Then a
## foot the clip has planted is held where it was put down (world, along the
## ground), so the body's step in to the ball, or a turn more or less than the
## capture's, swings the leg over it instead of sliding it. fwd: the body's
## facing (world, flat), the way the knees bend.
func reach_drag(sk: Skeleton3D, legs: Array, d: DragAction, behind: float, ball: Vector3,
		fwd: Vector3) -> void:
	if d == null or not d.active or d.full < 0.001 or legs.size() != 2 or _sole_at.size() != 2:
		for foot in 2:
			_pinned[foot] = false
			_stepping[foot] = false
			_let_go[foot] = Vector3.ZERO
		return
	var from_sk := sk.get_global_transform_interpolated()
	var to_sk := from_sk.affine_inverse()
	var knee := (to_sk.basis * fwd).normalized()
	var w := d.ik_weight(behind) * d.full
	var f := d.foot
	if w > 0.001:
		var ids: Array = legs[f]
		var ankle := sk.get_bone_global_pose(ids[2])
		var hook := d is HookAction
		var sole := ankle * (_inside_at[f] if hook else _sole_at[f])
		var n := (ankle.basis * (_inside_n[f] if hook else _sole_n[f])).normalized()
		var r := BallPhysics.RADIUS * (to_sk.basis * Vector3.UP).length()
		var shift := ((to_sk * ball - n * r) - sole).limit_length(MAX_SHIFT) * w
		var goal := ankle.origin + shift
		_hips_to(sk, ids, goal)
		MotionLayer.solve_leg(sk, ids, goal, ankle.basis.get_rotation_quaternion(), knee)
	var plants: Array = _plants.get(d.clip_name(), [])
	if plants.size() != 2:
		return
	var c := d.drawn_time(behind)
	# Held from the first frame, where the foot is drawn (so blending in does not
	# slide it); everything eases out as the clip blends out.
	var hold := d.full if d.fading() else 1.0
	for foot in 2:
		if foot == f and w > 0.001:
			_pinned[foot] = false  # on the ball
			_let_go[foot] = Vector3.ZERO
			continue
		var ids: Array = legs[foot]
		var ankle := sk.get_bone_global_pose(ids[2])
		var sole := from_sk * (ankle * _sole_at[foot])
		var s := (c - _let_go_at[foot]) / LET_GO
		var easing := _let_go[foot] * (1.0 - smoothstep(0.0, 1.0, s))
		var off := easing
		var lift := 0.0
		if _plant_at(plants[foot], c) > 0.5:
			if _stepping[foot] and s < 1.0:
				lift = STEP_LIFT * sin(PI * s)  # a quick step, under way
			else:
				_stepping[foot] = false
				if not _pinned[foot]:  # put down: held where it is drawn
					_pinned[foot] = true
					_pins[foot] = sole + easing
				off = _pins[foot] - sole
				off.y = 0.0
				_held[foot] = off
				if off.length() > PIN_MAX:
					# The body has gone past the foot (braking into the drag from a
					# run): it takes a quick step to where the clip has it.
					_pinned[foot] = false
					_stepping[foot] = true
					_let_go[foot] = off
					_let_go_at[foot] = c
		elif _pinned[foot]:  # lifted: it steps from there onto the clip's path
			_pinned[foot] = false
			_let_go[foot] = _held[foot]
			_let_go_at[foot] = c
			off = _held[foot]
		off *= hold
		if off.length_squared() > 1e-8 or lift > 0.0:
			MotionLayer.solve_leg(sk, ids, ankle.origin + to_sk.basis * (off + Vector3.UP * lift * hold),
				ankle.basis.get_rotation_quaternion(), knee)


static func _plant_at(track: PackedFloat32Array, c: float) -> float:
	if track.is_empty():
		return 0.0
	var k := clampf(c * PLANT_HZ, 0.0, track.size() - 1.001)
	var i := int(k)
	return lerpf(track[i], track[i + 1], k - i)


## A foot goal out of the leg's reach from the hips (on the run they are the run
## cycle's, not the clip's, which drop and come forward into the kick): the hips
## go toward it by what the leg is short, as a footballer's do.
static func _hips_to(sk: Skeleton3D, ids: Array, goal: Vector3) -> void:
	const REACH := 0.98  ## of the leg's length: not quite locked straight
	var hip := sk.get_bone_global_pose(ids[0]).origin
	var knee := sk.get_bone_global_pose(ids[1]).origin
	var ankle := sk.get_bone_global_pose(ids[2]).origin
	var to_goal := goal - hip
	var short := to_goal.length() - REACH * (hip.distance_to(knee) + knee.distance_to(ankle))
	if short <= 0.0:
		return
	var hips := sk.get_bone_parent(ids[0])
	var parent := sk.get_bone_parent(hips)
	var to_parent := sk.get_bone_global_pose(parent).basis.inverse() if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_position(hips, sk.get_bone_pose_position(hips) + to_parent * (to_goal.normalized() * short))


## The kick, in place, and mirrored, with their foot paths, and the drag-back
## (DragClip) and its mirror with how planted their feet are (built once,
## shared); null if the kick's clip is not in the project.
static func _library(skeleton: Skeleton3D) -> AnimationLibrary:
	if _lib == null and KickAction.available():
		var src := (load(KickAction.CLIP_PATH) as AnimationLibrary).get_animation(&"clip")
		var right := InPlaceClip.make(src, skeleton.motion_scale)
		var left := mirrored(right)
		_lib = AnimationLibrary.new()
		_lib.add_animation(KickAction.CLIP, right)
		_lib.add_animation(KickAction.CLIP_MIRRORED, left)
		_paths[KickAction.CLIP] = _foot_path(skeleton, right, "RightFoot")
		_paths[KickAction.CLIP_MIRRORED] = _foot_path(skeleton, left, "LeftFoot")
		if DragAction.available():
			var drag := DragClip.make(skeleton)
			var drag_left := mirrored(drag)
			_lib.add_animation(DragAction.CLIP, drag)
			_lib.add_animation(DragAction.CLIP_MIRRORED, drag_left)
			_plants[DragAction.CLIP] = _plant_tracks(skeleton, drag, 1.0)
			_plants[DragAction.CLIP_MIRRORED] = _plant_tracks(skeleton, drag_left, -1.0)
		if HookClip.available():
			for h: Array in HookClip.build(skeleton):
				_lib.add_animation(h[0], h[1])
				_plants[h[0]] = h[2]
	return _lib


## How planted each foot is through drag-back clip `a` (side -1: the mirrored
## one): its sole point's height in place, and its speed over the capture's
## floor, the in-place clip carried along DragAction's travel and turn.
static func _plant_tracks(sk: Skeleton3D, a: Animation, side: float) -> Array:
	var out := []
	for f: String in FEET:
		var path := _foot_path(sk, a, f, 0.0, a.length, PLANT_HZ)
		var at: PackedVector3Array = path[0]
		var turns: Array = path[1]
		var sole := DragClip.sole_point(sk, f)
		var ground := PackedVector3Array()
		var height := PackedFloat32Array()
		for k in at.size():
			var c := k / PLANT_HZ
			var tr := DragAction.travel(c)
			var p: Vector3 = at[k] + (turns[k] as Quaternion) * sole
			height.append(p.y)
			# Skeleton space: +Z forward, +X to the left; the mirror flips the turn
			# and the drift.
			var q := p.rotated(Vector3.UP, DragAction.yaw(c) * side)
			ground.append(Vector3(q.x + tr.y * side, 0.0, q.z + tr.x))
		var track := PackedFloat32Array()
		for k in ground.size():
			var j := mini(k + 1, ground.size() - 1)
			var i := maxi(j - 1, 0)
			var speed := ground[j].distance_to(ground[i]) * PLANT_HZ
			var low := 1.0 - smoothstep(PLANT_LOW, PLANT_HIGH, height[k])
			track.append(low * (1.0 - smoothstep(PLANT_SLOW, PLANT_FAST, speed)))
		out.append(track)
	return out


## Where clip `a` has `foot_bone` (skeleton space), sampled at `hz` (PATH_HZ)
## from `from` (PATH_FROM) to `to` (the kick's END): the bone's chain from the
## skeleton's root, each bone posed by its tracks (else its rest). Position
## tracks are in units of the skeleton's motion_scale, as the animation mixer
## applies them.
static func _foot_path(sk: Skeleton3D, a: Animation, foot_bone: String, from := PATH_FROM,
		to := KickAction.END, hz := PATH_HZ) -> Array:
	var chain: Array[int] = []
	var b := sk.find_bone(foot_bone)
	while b >= 0:
		chain.push_front(b)
		b = sk.get_bone_parent(b)
	var tracks := {}  # "bone/type" -> track
	for i in a.get_track_count():
		tracks["%s/%d" % [String(a.track_get_path(i)).get_slice(":", 1), a.track_get_type(i)]] = i
	var at := PackedVector3Array()
	var turns: Array[Quaternion] = []
	for k in int((to - from) * hz) + 2:
		var t := minf(from + k / hz, a.length)
		var g := Transform3D.IDENTITY
		for id in chain:
			var bone := sk.get_bone_name(id)
			var rest := sk.get_bone_rest(id)
			var q := rest.basis.get_rotation_quaternion()
			var p := rest.origin
			var s := rest.basis.get_scale()
			var r: int = tracks.get("%s/%d" % [bone, Animation.TYPE_ROTATION_3D], -1)
			if r >= 0:
				q = a.rotation_track_interpolate(r, t)
			var m: int = tracks.get("%s/%d" % [bone, Animation.TYPE_POSITION_3D], -1)
			if m >= 0:
				p = a.position_track_interpolate(m, t) * sk.motion_scale
			var n: int = tracks.get("%s/%d" % [bone, Animation.TYPE_SCALE_3D], -1)
			if n >= 0:
				s = a.scale_track_interpolate(n, t)
			g = g * Transform3D(Basis(q) * Basis.from_scale(s), p)
		at.append(g.origin)
		turns.append(g.basis.get_rotation_quaternion())
	return [at, turns]


## The clip off the other foot: Left and Right tracks swapped, and every pose
## reflected across the body's middle plane (x -> -x in skeleton space). For a
## bone's local rotation that is (x, y, z, w) -> (x, -y, -z, w); for the hips'
## position, x -> -x. Exact for a skeleton whose rest is symmetric, as ours is.
static func mirrored(src: Animation) -> Animation:
	var a := src.duplicate(true) as Animation
	for i in a.get_track_count():
		var path := String(a.track_get_path(i))
		var node := path.get_slice(":", 0)
		var bone := path.get_slice(":", 1)
		var other := _other_side(bone)
		if other != bone:
			a.track_set_path(i, NodePath(node + ":" + other))
		match a.track_get_type(i):
			Animation.TYPE_ROTATION_3D:
				for k in a.track_get_key_count(i):
					var q: Quaternion = a.track_get_key_value(i, k)
					a.track_set_key_value(i, k, Quaternion(q.x, -q.y, -q.z, q.w))
			Animation.TYPE_POSITION_3D:
				for k in a.track_get_key_count(i):
					var p: Vector3 = a.track_get_key_value(i, k)
					a.track_set_key_value(i, k, Vector3(-p.x, p.y, p.z))
	return a


static func _other_side(bone: String) -> String:
	if bone.begins_with("Left"):
		return "Right" + bone.substr(4)
	if bone.begins_with("Right"):
		return "Left" + bone.substr(5)
	if bone.ends_with("_l"):
		return bone.left(-2) + "_r"
	if bone.ends_with("_r"):
		return bone.left(-2) + "_l"
	return bone
