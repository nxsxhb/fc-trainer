class_name HookClip
extends RefCounted
## The braking inside-foot hook turn (movement Stage A2): Epic's GASP running
## and sprinting 180-degree turns, retargeted to our skeleton at import. In each,
## the outside foot of the turn plants well ahead as the body brakes, the body
## pivots on the other foot and sets off the way it came. The planting foot is
## the hooking foot: it lands just past the ball and its inside takes the ball
## back, so the turn goes away from it (the left foot's hook turns right). The
## captures with the inside foot planting would make it an outside hook, and are
## not used.
##
## Each clip is built once for our skeleton (build, from ActionLayer): the turn's
## Root bone carries GASP's root motion, folded into the hips, and the clip plays
## in place (InPlaceClip, its heading from the hips). Its root path is the body's
## travel and turn, which HookAction moves the player by. Its markers are read
## off the capture:
## - hook: the hooking foot lands (sole below HOOK_LOW m, slower than HOOK_SLOW
##   m/s). The ball's centre should then be at its inside (spot);
## - hand: the body is round (HAND_TURN deg or more) and running again
##   (HAND_SPEED m/s or faster): the dribble takes over;
## - turn_to: the turn is complete (TURN_DONE of its largest);
## - end: hand + BLEND_OUT, blended out.

const DIR := "res://assets/animations/gasp/"
## [clip name, capture, hooking foot (GaitClock.Foot), sprint]
const CLIPS := [
	[&"hook_run_l", "M_Neutral_Run_Turn_R_180_Lfoot", 0, false],
	[&"hook_run_r", "M_Neutral_Run_Turn_L_180_Rfoot", 1, false],
	[&"hook_sprint_l", "M_Neutral_Sprint_Turn_R_180_Lfoot", 0, true],
	[&"hook_sprint_r", "M_Neutral_Sprint_Turn_L_180_Rfoot", 1, true],
]
const FEET := ["LeftFoot", "RightFoot"]
const HZ := 60.0
const HOOK_FROM := 0.55
const HOOK_LOW := 0.03
const HOOK_SLOW := 3.0
const HAND_TURN := 150.0
const HAND_SPEED := 4.0
const TURN_DONE := 0.98
const BLEND_OUT := 0.2
## Half the foot's width (m): the inside of the foot from the sole's middle line.
const FOOT_HALF := 0.045
## The inside contact point's height over the sole (m).
const INSIDE_UP := 0.035

## name -> {foot, sprint, hook, hand, turn_to, end, spot (Vector2: m ahead, m to
## the left of the root at hook, in the heading at 0), travel (PackedVector2Array
## at HZ: m forward, m to the left), yaw (PackedFloat32Array at HZ: rad to the
## left), plants ([left, right] PackedFloat32Array at HZ, 0..1)}
static var specs := {}


static func available() -> bool:
	for c: Array in CLIPS:
		if not ResourceLoader.exists(DIR + String(c[1]) + ".fbx"):
			return false
	return true


## Builds the clips for the skeleton `sk` (once): [[name, in-place animation,
## plants]], and fills specs.
static func build(sk: Skeleton3D) -> Array:
	var out := []
	for c: Array in CLIPS:
		var lib: AnimationLibrary = load(DIR + String(c[1]) + ".fbx")
		var src := lib.get_animation(lib.get_animation_list()[0])
		var joined := _joined(sk, src)
		var anim := InPlaceClip.make(joined, sk.motion_scale, false)
		var spec := _measure(sk, anim, InPlaceClip.root_path(joined, sk.motion_scale, false), c[2])
		spec["sprint"] = c[3]
		specs[c[0]] = spec
		out.append([c[0], anim, spec.plants])
	return out


## The inside of `foot`'s boot in the foot bone's own frame: [the contact point,
## out of the inside face].
static func inside(sk: Skeleton3D, foot: String) -> Array:
	var b := sk.find_bone(foot)
	var rest := DragClip._rest_global(sk, b).basis.inverse()
	var medial := Vector3(-1, 0, 0) if foot == "LeftFoot" else Vector3(1, 0, 0)
	var n := (rest * medial).normalized()
	var up := (rest * Vector3.UP).normalized()
	return [DragClip.sole_point(sk, foot) + n * FOOT_HALF + up * INSIDE_UP, n]


## The capture with its Root (rotation and travel) folded into the hips, for
## the bones our skeleton has (GASP's extra spine and neck bones folded too).
static func _joined(sk: Skeleton3D, src: Animation) -> Animation:
	var root_q := DragClip._track(src, &"Root", Animation.TYPE_ROTATION_3D)
	var root_p := DragClip._track(src, &"Root", Animation.TYPE_POSITION_3D)
	var folds := {}
	for f: Array in GaspClip.FOLD:
		var t := DragClip._track(src, f[0], Animation.TYPE_ROTATION_3D)
		if t >= 0:
			folds[f[1]] = t
	var bones: Array[int] = []
	for i in src.get_track_count():
		if src.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var b := sk.find_bone(String(src.track_get_path(i)).get_slice(":", 1))
		if b >= 0 and b != sk.find_bone("Root") and not bones.has(b):
			bones.append(b)
	var node := String(src.track_get_path(0)).get_slice(":", 0)
	var hips := sk.find_bone("Hips")
	var a := Animation.new()
	var n := int(src.length * HZ) + 1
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
		var pose := DragClip._pose(sk, bones, src, c, root_q, folds)
		for b in bones:
			a.rotation_track_insert_key(tracks[b], c, (pose[b][0] as Quaternion).normalized())
		var p: Vector3 = pose[hips][1]
		if root_p >= 0:
			p += src.position_track_interpolate(root_p, c)
		a.position_track_insert_key(pos_track, c, p)
	return a


## The root path as travel and turn from the start, how planted each foot is,
## and the markers (see the class notes).
static func _measure(sk: Skeleton3D, anim: Animation, path: Dictionary, hook_foot: int) -> Dictionary:
	var pos: PackedVector2Array = path.pos
	var yaw_raw: PackedFloat32Array = path.yaw
	var n := pos.size()
	var y0 := yaw_raw[0]
	var fwd := Vector2(sin(y0), cos(y0))
	var lft := Vector2(cos(y0), -sin(y0))
	var travel := PackedVector2Array()
	var yaw := PackedFloat32Array()
	for k in n:
		var d := pos[k] - pos[0]
		travel.append(Vector2(d.dot(fwd), d.dot(lft)))
		yaw.append(yaw_raw[k] - y0)
	# Each sole over the capture's floor (+Z forward, +X to the left at the start).
	var ground := [PackedVector3Array(), PackedVector3Array()]
	var medial := PackedVector3Array()
	for f in 2:
		var fp := ActionLayer._foot_path(sk, anim, FEET[f], 0.0, anim.length, HZ)
		var at: PackedVector3Array = fp[0]
		var turns: Array = fp[1]
		var sole := DragClip.sole_point(sk, FEET[f])
		var ins: Array = inside(sk, FEET[f])
		var g := PackedVector3Array()
		for k in mini(at.size(), n):
			var p: Vector3 = at[k] + (turns[k] as Quaternion) * sole
			var q := p.rotated(Vector3.UP, yaw[k])
			g.append(Vector3(q.x + travel[k].y, p.y, q.z + travel[k].x))
			if f == hook_foot:
				var m: Vector3 = ((turns[k] as Quaternion) * (ins[1] as Vector3)).rotated(Vector3.UP, yaw[k])
				medial.append(Vector3(m.x, 0.0, m.z).normalized())
		ground[f] = g  # packed arrays are values: stored once filled
	var m := mini(n, (ground[0] as PackedVector3Array).size())
	var plants := []
	var speeds := [PackedFloat32Array(), PackedFloat32Array()]
	for f in 2:
		var g: PackedVector3Array = ground[f]
		var track := PackedFloat32Array()
		var sp := PackedFloat32Array()
		for k in m:
			var j := mini(k + 1, m - 1)
			var i := maxi(j - 1, 0)
			var flat := Vector2(g[j].x - g[i].x, g[j].z - g[i].z)
			var speed := flat.length() * HZ
			sp.append(speed)
			var low := 1.0 - smoothstep(ActionLayer.PLANT_LOW, ActionLayer.PLANT_HIGH, g[k].y)
			track.append(low * (1.0 - smoothstep(ActionLayer.PLANT_SLOW, ActionLayer.PLANT_FAST, speed)))
		plants.append(track)
		speeds[f] = sp
	# The markers.
	var hook := -1
	var hg: PackedVector3Array = ground[hook_foot]
	for k in range(int(HOOK_FROM * HZ), m):
		if hg[k].y < HOOK_LOW and (speeds[hook_foot] as PackedFloat32Array)[k] < HOOK_SLOW:
			hook = k
			break
	var hand := -1
	for k in range(hook + int(0.3 * HZ), m - 1):
		var v := (travel[k + 1] - travel[k]).length() * HZ
		if absf(rad_to_deg(yaw[k])) >= HAND_TURN and v >= HAND_SPEED:
			hand = k
			break
	var most := 0.0
	var until := mini(m - 1, hand + int(0.6 * HZ))
	for k in range(hook, until):
		most = maxf(most, absf(yaw[k]))
	var turn_to := hand
	for k in range(hook, until):
		if absf(yaw[k]) >= TURN_DONE * most:
			turn_to = k
			break
	# The ball's centre at the hooking foot's inside as it lands, from the root.
	var ball := hg[hook] + medial[hook] * (FOOT_HALF + BallPhysics.RADIUS)
	var spot := Vector2(ball.z - travel[hook].x, ball.x - travel[hook].y)
	return {"foot": hook_foot, "hook": hook / HZ, "hand": hand / HZ, "turn_to": maxi(turn_to, hand) / HZ,
		"end": hand / HZ + BLEND_OUT, "spot": spot, "travel": travel, "yaw": yaw, "plants": plants}
