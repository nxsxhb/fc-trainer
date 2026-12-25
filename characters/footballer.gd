class_name Footballer
extends Node3D
## The imported Quaternius character with its locomotion animation and a
## painted-on kit (M3). Visual only. Set the look (kit, hair) before adding it to
## the tree, then call update() with the player's ground speed and gait every
## rendered frame: it blends, times and advances idle / walk / jog / sprint.
## Faces -Z, like TrainingPlayer.
##
## The tree: idle -> mix(in 0); walk / jog / sprint -> blend space by speed ->
## time scale -> seek -> drive(in 0) -> mix(in 1), where drive blends in the jog
## clip's upper body when driving off (M3D). The three moving clips are stretched to a
## common 1-cycle timeline and start on the same (left) foot, so they blend in
## step. The time scale is then "cycles per second": ground speed / stride, so
## the planted foot keeps pace with the ground. When the simulation keeps a gait
## clock (the user's player), the cycle is instead seeked to the clock's phase
## every frame, and the foot that plays the ball reaches onto it (leg IK). The
## jog and sprint are Epic's GASP run and sprint (movement Phase 2, see
## GaspClip); UAL's own are the fallback (F4).
## On top of the clips, a MotionLayer (M3D) adds lean, a leading upper body,
## arm balance and planted feet; coming to a stop, the run cycle finishes its
## step and settles into idle (see _run_cycle). In close control (slow
## dribbling, see CloseControl), a football mocap clip played in place takes
## over from all of that, its contacts on the dribble's touches. Over
## everything, the action layer (ActionLayer) plays a pass from mocap, its
## contact frame on the moment the simulation plays the ball.

const MODEL := "res://assets/characters/quaternius_base_male/Superhero_Male_FullBody.gltf"
const LIBRARY := "res://assets/animations/quaternius_ual1/UAL1_Standard.glb"
const KIT_SHADER := "res://characters/kit.gdshader"
const HAIRS := {
	"parted": "res://assets/characters/quaternius_base_male/hair/Hair_SimpleParted.gltf",
	"buzzed": "res://assets/characters/quaternius_base_male/hair/Hair_Buzzed.gltf",
}

## Moving clips. "speed": where the clip sits in the blend (m/s). Jog and sprint
## sit at the game's jog and sprint speeds, so those gaits show the pure clip.
## Their strides (metres travelled per cycle with no foot slip, measured on this
## character: planted-foot sweep speed x cycle length) live in GaitClock, which
## the simulation shares. Jog and sprint play GASP's run and sprint ("gasp",
## movement Phase 2, see GaspClip) while GaitClock.gasp is on, else UAL's
## clips, the fallback (F4).
const WALK := {"clip": "ual/Walk", "speed": GaitClock.WALK_SPEED}
const JOG := {"clip": "ual/Jog_Fwd", "gasp": "gasp/Run", "speed": GaitClock.JOG_SPEED}
const SPRINT := {"clip": "ual/Sprint", "gasp": "gasp/Sprint", "speed": GaitClock.SPRINT_SPEED}
const IDLE_CLIP := "ual/Idle"

## Dribble contact (M3C): the foot that plays the ball reaches it, toe onto the
## back of the ball a little below its centre, the heel-to-toe line pointed down
## at it. The reach blends in over the last REACH_IN s before the touch and out
## over REACH_OUT s after it, so the touch is the moment foot and ball meet.
const REACH_IN := 0.16
const REACH_OUT := 0.14
const TOE_TIP := 0.073  ## boot tip, along the toe bone from its joint (m)
const TOE_DOWN := 0.61  ## heel-to-toe line below level at contact (rad, 35°)
const BALL_BACK := 0.092  ## the toe tip touches this far behind the ball's centre (m)
const BALL_BELOW := 0.06  ## and this far below it (m)
## Up to jog pace the touch is a nudge with the outside of the foot instead: the
## foot turned in by OUTSIDE_TURN, its toes down by OUTSIDE_DOWN and its sole
## rolled inward by OUTSIDE_ROLL (rad), so that the outer edge of the boot
## (OUTSIDE_EDGE m out from the toe tip, OUTSIDE_BACK m back along the foot)
## meets the ball where the toe tip would. From jog to sprint pace it gives way
## to the toe poke above.
const OUTSIDE_TURN := 0.3
const OUTSIDE_DOWN := 0.79
const OUTSIDE_ROLL := 0.45
const OUTSIDE_EDGE := 0.035
const OUTSIDE_BACK := 0.03

## Stopping (M3D). Below SETTLE_SPEED (m/s) with the stick released, the run
## cycle finishes its step, at least SETTLE_RATE cycles/s, to a phase where the
## free foot passes the planted one (SETTLE_PHASES), then blends into idle over
## SETTLE_BLEND s. Moving off again, the cycle rejoins the clock with time
## constant CATCH_UP (s). The run cycle's weight against idle comes in with time
## constant MIX_IN and goes with MIX_OUT (s).
const SETTLE_SPEED := 0.6
const SETTLE_RATE := 3.0
const SETTLE_PHASES: Array[float] = [0.22, 0.72]
const SETTLE_BLEND := 0.2
const CATCH_UP := 0.08
const MIX_IN := 0.04
const MIX_OUT := 0.1
## Braking (M3D). Slowing down with the stick released and no ball at the feet
## (with one, the dribble's touches keep the legs on the clock), the
## legs keep up to BRAKE_RATE cycles/s (all of it from BRAKE_ACCEL m/s² of
## braking) instead of slowing with the speed, so a hard stop takes quick
## braking steps rather than hanging a foot in the air. The cycle runs ahead of
## the clock meanwhile; the settle, or the catch-up, takes it back. Catching up
## from ahead, the legs keep at least CATCH_UP_MIN of the clock's rate, so they
## never run backwards.
const BRAKE_ACCEL := 8.0
const BRAKE_RATE := 1.6
const CATCH_UP_MIN := 0.3
## Driving off (M3D): speeding up at walking posture, the upper body (spine,
## arms, head) takes the jog clip's at the same phase, fully at DRIVE_ACCEL
## m/s², so a standing start looks driven instead of like a walk; eased in and
## out with time constant DRIVE_EASE (s). LOWER_BODY keeps the run blend.
const DRIVE_ACCEL := 6.0
const DRIVE_EASE := 0.08
const LOWER_BODY := ["Root", "Hips", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"ball_leaf_l", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes", "ball_leaf_r"]
## Close control (see CloseControl): its clip, played in place, takes over from
## the run cycle over CC_BLEND s as close control takes over the touches, and
## hands back over the same; a cut between its segments cross-fades over CC_CUT
## s. At a contact the foot playing the ball keeps the clip's own placement and
## shifts onto the ball by up to CC_SHIFT m (what the player's run and the clip's
## differ by).
const CC_BLEND := 0.2
const CC_CUT := 0.18
const CC_SHIFT := 0.25
## Controlled sprint (M3D): hips lowered this much (m), on top of the motion
## layer's running carriage, for a compact, crouched run. Between the jog and sprint clips the blend also leans toward the sprint
## clip (an ease-out), so the controlled sprint's 6.6 m/s shows a driven run
## rather than half a bounding jog. The two strides differ by 7%, and the
## planted feet absorb what little slip that leaves.
const CONTROLLED_CROUCH := 0.015

## Where the kit goes on the body's rest pose: a T-pose facing +Z with the arms
## along X, in metres. The collar follows the neck's skin weights instead.
const WAIST := 1.0  ## shirt above, shorts below
const SHORTS_HEM := 0.64  ## mid-thigh (the knee is at 0.54)
const SLEEVE := 0.36  ## |x| where the sleeves end (shoulder 0.21, elbow 0.46)
const SOCK_TOP := 0.47  ## just below the knee
const BOOT_TOP := 0.11  ## just above the ankle (0.09)
const SEAM_BAND := 0.04  ## m over which a kit channel ramps from 0 to 1

## false: TrainingPlayer and Teammate show their procedural bodies instead (F2).
static var enabled := true

## Look. Set before the node enters the tree. A modelled look (see PlayerLook)
## replaces the painted kit, the colours and the hair below; "" keeps them.
var look := ""
var shirt_color := Color(0.15, 0.35, 0.9)
var shorts_color := Color(0.95, 0.95, 0.95)
var socks_color := Color(0.15, 0.35, 0.9)
var boots_color := Color(0.06, 0.06, 0.07)
var hair_color := Color(0.2, 0.13, 0.08)
var hair_style := "parted"

## Animation speed follows ground speed with this lag (s), so sudden gait
## changes and stops blend over a few frames instead of popping.
var smoothing := 0.12
## true: playback rate from stride (planted feet). false: each clip's own rate.
var foot_lock := true

## Read-outs for the preview.
var anim_speed := 0.0
var posture := 0.0  ## blend-space position, m/s
var cycle_rate := 0.0
var weights := {"idle": 1.0, "walk": 0.0, "jog": 0.0, "sprint": 0.0}

var model: Node3D
var skeleton: Skeleton3D
var tree: AnimationTree
var _native_rate := {}  ## clip -> cycles per second at its authored speed

## Contact (see set_contact). Per foot (GaitClock.Foot order): the leg's bones
## [upper leg, lower leg, foot, toes], how far it reaches for the ball (0..1), and
## the ball centre it reaches for (world).
var _legs: Array = []
var _reach: Array[float] = [0.0, 0.0]
var _reach_to: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _next_foot := -1
var _next_eta := INF
var _ball := Vector3.ZERO
var _serial := 0
var _touch_foot := -1
var _touch_point := Vector3.ZERO
var _since_touch := INF

## M3D: the procedural layer (null if the skeleton isn't the expected one), the
## stick (see set_intent), and the run cycle as drawn with a gait clock: its
## phase, its weight against idle, how far it still has to go to settle (-1:
## not settling) and how far it trails the clock after settling.
var _motion: MotionLayer
var _intent := Vector3.ZERO
var _in_skill := false
var _with_ball := false
var _phase := 0.0
var _mix := 0.0
var _settle_left := -1.0
var _phase_lag := 0.0
var _drive := 0.0

## Close control: the simulation's (null if none), the player's velocity, its
## clip's weight over the run cycle, which of the two clip players is in use and
## the cross-fade between them, each player's clip time and rate, and the last
## cut seen.
var _cc: CloseControl
var _cc_velocity := Vector3.ZERO
var _has_cc := false
var _cc_len := 0.0
var _cc_weight := 0.0
var _cc_slot := 0
var _cc_x := 0.0
var _cc_time: Array[float] = [0.0, 0.0]
var _cc_rate: Array[float] = [1.0, 1.0]
var _cc_cut := -1
static var _cc_lib: AnimationLibrary
## GASP's run and sprint, made once for this skeleton (see GaspClip).
static var _gasp_lib: AnimationLibrary

## The action layer (movement Phase 1): football actions over all of the above,
## and the simulation's action (null or inactive for none); and its drag-back
## (Stage A1), played on the same layer.
var _actions := ActionLayer.new()
var _action: KickAction
var _drag: DragAction

## Shared by every Footballer: the body mesh with the kit mask baked in, and its material.
static var _kit_mesh: ArrayMesh
static var _kit_material: ShaderMaterial


## The model, animations and kit shader are all present.
static func available() -> bool:
	return ResourceLoader.exists(MODEL) and ResourceLoader.exists(LIBRARY) \
		and ResourceLoader.exists(KIT_SHADER)


func _ready() -> void:
	add_to_group(&"footballers")  # see rebuild()
	model = (load(MODEL) as PackedScene).instantiate()
	model.rotation.y = PI  # the model faces +Z; the game's forward is -Z
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for side: String in ["Left", "Right"]:
		var ids := []
		for part: String in ["UpperLeg", "LowerLeg", "Foot", "Toes"]:
			ids.append(skeleton.find_bone(side + part))
		if not ids.has(-1):
			_legs.append(ids)
	if _legs.size() != 2:
		_legs.clear()  # not the expected skeleton: no contact reach
	_motion = MotionLayer.new()
	if not _motion.setup(skeleton):
		_motion = null
	_dress()
	_attach_hair()
	_build_tree()


## gait: a Locomotion.Gait, or -1 for none. In a jog the jog clip is the fastest
## posture shown, even when the jog runs above 5.2 m/s (the dribble's speed
## floor); the cadence still follows the real speed, so the feet stay planted.
## clock: the simulation's GaitClock, if it keeps one. The run cycle then plays
## at the clock's phase and posture, so the feet are where the dribble's touches
## expect them; set_contact() then says which foot plays the ball and when.
func update(ground_speed: float, dt: float, gait: int = -1, clock: GaitClock = null) -> void:
	var k := 1.0 - exp(-dt / maxf(smoothing, 0.001))
	anim_speed = lerpf(anim_speed, ground_speed, k)
	if clock:
		posture = clock.posture
	else:
		var cap: float = JOG.speed if gait == Locomotion.Gait.JOG else SPRINT.speed
		posture = lerpf(posture, minf(ground_speed, cap), k)
	var moving := clampf(anim_speed / WALK.speed, 0.0, 1.0)
	var pos := clampf(posture, WALK.speed, SPRINT.speed)

	var a: Dictionary = WALK if pos <= JOG.speed else JOG
	var b: Dictionary = JOG if pos <= JOG.speed else SPRINT
	var w: float = (pos - a.speed) / (b.speed - a.speed)
	if a == JOG:
		w = 1.0 - (1.0 - w) * (1.0 - w)
		pos = lerpf(JOG.speed, SPRINT.speed, w)
	if _motion:
		_motion.crouch = CONTROLLED_CROUCH if gait == Locomotion.Gait.CONTROLLED_SPRINT else 0.0
	if clock:
		cycle_rate = GaitClock.cadence(ground_speed, posture) * clock.rate_scale
		moving = _run_cycle(clock, ground_speed, dt)
		tree.set("parameters/seek/seek_request", _phase)
		tree.set("parameters/drive_seek/seek_request", _phase)
		var drive := 0.0
		if _motion and _intent != Vector3.ZERO:
			var walking := 1.0 - clampf((posture - WALK.speed) / (JOG.speed - WALK.speed), 0.0, 1.0)
			drive = clampf(_motion.accel / DRIVE_ACCEL, 0.0, 1.0) * walking
		_drive = lerpf(_drive, drive, 1.0 - exp(-dt / DRIVE_EASE))
	elif foot_lock:
		# Real ground speed, not the smoothed one: the blend may lag behind a
		# hard stop, but the planted foot must still sweep at ground speed.
		cycle_rate = maxf(ground_speed, WALK.speed * 0.5) / GaitClock.stride(pos)
	else:
		cycle_rate = lerpf(_native_rate[_key(a)], _native_rate[_key(b)], w)

	tree.set("parameters/loco/blend_position", pos)
	tree.set("parameters/rate/scale", cycle_rate)
	tree.set("parameters/mix/blend_amount", moving)
	tree.set("parameters/drive/blend_amount", _drive if clock else 0.0)

	weights = {"idle": 1.0 - moving, "walk": 0.0, "jog": 0.0, "sprint": 0.0}
	weights[_key(a)] += moving * (1.0 - w)
	weights[_key(b)] += moving * w
	_play_close_control(dt)
	_play_action()
	if _motion:
		_motion.clear_lean()
	tree.advance(dt)
	if _motion:
		_motion.pose_body(get_global_transform_interpolated(), skeleton.get_global_transform_interpolated(), dt)
	_reach_for_ball(dt)
	if _motion:
		var feet: Array[float] = [_reach[0], _reach[1]]
		if _acting() > 0.001:
			feet[_action.foot] = 1.0  # the kicking leg is the action's
			if _action.full > 0.001:
				feet[1 - _action.foot] = 1.0  # and standing, the plant foot too
		if _dragging() > 0.001:
			feet[0] = 1.0  # both the drag-back's (see ActionLayer.reach_drag)
			feet[1] = 1.0
		_motion.pose_feet(skeleton.get_global_transform_interpolated(), feet, dt)


## Where the player is told to go (world, unit length or zero), whether a
## skill move is running (the M3D layer fades out for those) and whether the
## player has the ball. Call before update(). The upper body leads toward it;
## with no stick the run cycle can settle into idle.
func set_intent(dir: Vector3, skill: bool, with_ball := false) -> void:
	_intent = dir
	_in_skill = skill
	_with_ball = with_ball
	if _motion:
		_motion.intent = dir
		_motion.in_skill = skill


## The run cycle with a gait clock: sets _phase and returns its weight against
## idle. Moving, the cycle is at the clock's phase, so the feet are where the
## dribble's touches expect them. Coming to a stop with the stick released, it
## finishes the step to where the free foot passes the planted one, stops there
## and blends into idle, so the legs don't keep stepping once the body has
## stopped. Moving off again, it rejoins the clock.
func _run_cycle(clock: GaitClock, ground_speed: float, dt: float) -> float:
	var clock_phase := clock.render_phase(Engine.get_physics_interpolation_fraction())
	if _intent == Vector3.ZERO and ground_speed < SETTLE_SPEED and not _in_skill:
		if _settle_left < 0.0:
			_settle_left = 1.0
			for p in SETTLE_PHASES:
				_settle_left = minf(_settle_left, fposmod(p - _phase, 1.0))
		var step := minf(maxf(cycle_rate, SETTLE_RATE) * dt, _settle_left)
		_phase = fposmod(_phase + step, 1.0)
		_settle_left -= step
		if _settle_left <= 0.0:
			_mix = maxf(0.0, _mix - dt / SETTLE_BLEND)
		return _mix
	if _settle_left >= 0.0:
		_settle_left = -1.0
		# Mid-blend: ease back onto the clock. Already idle: just pick it up.
		_phase_lag = wrapf(_phase - clock_phase, -0.5, 0.5) if _mix > 0.3 else 0.0
	var brake := 0.0
	if _motion and _intent == Vector3.ZERO and not _with_ball and not _in_skill:
		brake = clampf(-_motion.accel / BRAKE_ACCEL, 0.0, 1.0)
	if brake > 0.0 and cycle_rate < BRAKE_RATE:
		_phase_lag += (BRAKE_RATE - cycle_rate) * brake * dt
	else:
		_phase_lag = wrapf(_phase_lag, -0.5, 0.5)
		var back := _phase_lag * (1.0 - exp(-dt / CATCH_UP))
		_phase_lag -= minf(back, (1.0 - CATCH_UP_MIN) * cycle_rate * dt)
	_phase = fposmod(clock_phase + _phase_lag, 1.0)
	var target := clampf(ground_speed / WALK.speed, 0.0, 1.0)
	_mix = lerpf(_mix, target, 1.0 - exp(-dt / (MIX_IN if target > _mix else MIX_OUT)))
	return _mix


## Dribble contact for this frame (M3C), from the simulation: the foot expected
## to play the ball next (GaitClock.Foot, -1 for none) and in how many seconds,
## the ball's centre as drawn this frame, and the last touch (its serial number,
## foot, and the ball's centre when played). Call before update().
func set_contact(next_foot: int, eta: float, ball_centre: Vector3, serial: int,
		touch_foot: int, touch_point: Vector3) -> void:
	# The simulation is one tick ahead of what is drawn.
	var behind := (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
	_next_foot = next_foot
	_next_eta = eta + behind
	_ball = ball_centre
	if serial != _serial:
		if serial > _serial and touch_foot >= 0:
			_touch_foot = touch_foot
			_touch_point = touch_point
			_since_touch = -behind
		_serial = serial


## Close control from the simulation (see CloseControl), if it runs one, and the
## player's velocity. Call before update().
func set_close_control(cc: CloseControl, velocity: Vector3) -> void:
	_cc = cc
	_cc_velocity = velocity


## The simulation's kick action (see KickAction), if it runs one. Call before
## update().
func set_action(action: KickAction) -> void:
	_action = action


## The simulation's drag-back (see DragAction), if it runs one. Call before
## update().
func set_drag(drag: DragAction) -> void:
	_drag = drag


## After a teleport (reset): stand still at once instead of blending down.
func reset_motion() -> void:
	anim_speed = 0.0
	posture = 0.0
	_cc_weight = 0.0
	_reach = [0.0, 0.0]
	_serial = 0
	_touch_foot = -1
	_next_foot = -1
	_mix = 0.0
	_settle_left = -1.0
	_phase_lag = 0.0
	if _motion:
		_motion.reset()


## After GaitClock.gasp changes (F4): the animation tree again, with the other
## run and sprint. Every Footballer is in the "footballers" group for this.
func rebuild() -> void:
	if tree:
		tree.free()
	_native_rate.clear()
	_build_tree()


## Each foot reaches for the ball as its touch comes, then lets go after it.
func _reach_for_ball(dt: float) -> void:
	if _legs.is_empty():
		return
	_since_touch += dt
	for foot in 2:
		var w := 0.0
		if foot == _touch_foot and _since_touch < REACH_OUT:
			w = 1.0 - smoothstep(0.0, REACH_OUT, maxf(_since_touch, 0.0))
			_reach_to[foot] = _touch_point
		if foot == _next_foot and _next_eta < REACH_IN:
			var w_in := 1.0 - smoothstep(0.0, REACH_IN, _next_eta)
			if w_in >= w:
				w = w_in
				_reach_to[foot] = _ball
		# Eased: a reach that is called off lets go over a few frames.
		_reach[foot] = clampf(w, _reach[foot] - dt * 8.0, _reach[foot] + dt * 12.0)
		# Close control and the kick action have their own contact.
		var run_w := _reach[foot] * (1.0 - _cc_weight) * _free(foot)
		if run_w > 0.001:
			_reach_foot(_legs[foot], run_w, _reach_to[foot], foot)
	if _cc_weight > 0.0:
		_cc_reach()
	_actions.reach(skeleton, _legs, _action, _behind())
	var fwd := -get_global_transform_interpolated().basis.z
	_actions.reach_drag(skeleton, _legs, _drag, _behind(), _ball, Vector3(fwd.x, 0, fwd.z).normalized())


## How much of the kicking leg the action layer has (0..1).
func _acting() -> float:
	if _action == null or not _action.active:
		return 0.0
	return maxf(_action.full, _action.leg)


## How much of the body the drag-back has (0..1).
func _dragging() -> float:
	return _drag.full if _drag and _drag.active else 0.0


## How much of a foot is left to the dribble's contact: none of the kicking
## foot while the action plays it, nor of either foot in a drag-back.
func _free(foot: int) -> float:
	var w := 1.0 - _acting() if _action and foot == _action.foot else 1.0
	return w * (1.0 - _dragging())


## The simulation is one tick ahead of what is drawn: by this much (s).
static func _behind() -> float:
	return (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second


## Close control's contact: the foot playing the ball keeps the clip's own
## placement (its angle, the surface it plays with) and shifts by what the
## ball's position and the clip's contact differ by: eased in over REACH_IN
## before the touch (onto where the ball is sent to meet it) and out over
## REACH_OUT after it (from where it was played).
func _cc_reach() -> void:
	if _cc == null:
		return
	var xf := get_global_transform_interpolated()
	var fwd := -xf.basis.z
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	var right := fwd.cross(Vector3.UP)
	var shift: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var w: Array[float] = [0.0, 0.0]
	if _cc.active and _next_foot >= 0 and _next_eta < REACH_IN:
		var off := _cc.end_offset()
		var body := xf.origin + _cc_velocity * _next_eta
		shift[_next_foot] = _cc.target - (body + fwd * off.x + right * off.y)
		w[_next_foot] = 1.0 - smoothstep(0.0, REACH_IN, _next_eta)
	if _cc.active and _touch_foot >= 0 and _since_touch < REACH_OUT:
		# After a cut the old clip player still shows the contact the touch was
		# taken with: from that contact to the new segment's first as it fades.
		var off := _cc.touched_offset().lerp(_cc.start_offset(), 1.0 - absf(_cc_x - float(_cc_slot)))
		var body := xf.origin - _cc_velocity * maxf(_since_touch, 0.0)
		var w_out := 1.0 - smoothstep(0.0, REACH_OUT, maxf(_since_touch, 0.0))
		if w_out > w[_touch_foot]:
			w[_touch_foot] = w_out
			shift[_touch_foot] = _touch_point - (body + fwd * off.x + right * off.y)
	var to_sk := skeleton.get_global_transform_interpolated().affine_inverse()
	var n := (to_sk.basis * fwd).normalized()
	for foot in 2:
		var k := w[foot] * _cc_weight * _free(foot)
		if k < 0.001:
			continue
		var d := Vector3(shift[foot].x, 0.0, shift[foot].z).limit_length(CC_SHIFT)
		var ids: Array = _legs[foot]
		var ankle := skeleton.get_bone_global_pose(ids[2])
		MotionLayer.solve_leg(skeleton, ids, ankle.origin + to_sk.basis * (d * k),
			ankle.basis.get_rotation_quaternion(), n)


## Close control (see CloseControl): its clip, in place, at the segment's time
## as drawn; eased in over CC_BLEND as close control takes over and out as it
## hands back (the clip playing on meanwhile), a cut cross-fading to the other
## clip player over CC_CUT. The M3D layer stands down while it plays: the
## mocap has its own lean, arms and balance.
func _play_close_control(dt: float) -> void:
	if not _has_cc:
		return
	var on := _cc != null and _cc.active and not _in_skill
	if _motion and on:
		_motion.in_skill = true
	if on and _cc.cut != _cc_cut:
		_cc_cut = _cc.cut
		if _cc_weight > 0.01:
			_cc_slot = 1 - _cc_slot  # already showing: cross-fade to the other player
	_cc_weight = move_toward(_cc_weight, 1.0 if on else 0.0, dt / CC_BLEND)
	for slot in 2:
		_cc_time[slot] = minf(_cc_time[slot] + _cc_rate[slot] * dt, _cc_len)
	if on:
		var behind := (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
		_cc_time[_cc_slot] = _cc.clip_time(behind)
		_cc_rate[_cc_slot] = _cc.rate()
	_cc_x = move_toward(_cc_x, float(_cc_slot), dt / CC_CUT)
	tree.set("parameters/cc_a_seek/seek_request", _cc_time[0])
	tree.set("parameters/cc_b_seek/seek_request", _cc_time[1])
	tree.set("parameters/cc_x/blend_amount", _cc_x)
	tree.set("parameters/cc_mix/blend_amount", _cc_weight)


## The kick action (see ActionLayer): its clip at the action's time as drawn,
## body part by body part. Played standing (the whole body), the M3D layer
## stands down, as for close control. A drag-back plays on the same layer (the
## two never overlap): the whole body, the M3D layer standing down too.
func _play_action() -> void:
	if _drag and _drag.active:
		_actions.apply_drag(_drag, _behind())
		if _motion and _drag.full > 0.01:
			_motion.in_skill = true
		return
	_actions.apply(_action, _behind())
	if _motion and _action and _action.active and _action.full > 0.01:
		_motion.in_skill = true


## Two-bone leg IK, weight w: `foot` (GaitClock.Foot) onto the back of the
## ball (centre `ball` in world space), pitched down at it: the toe tip, or up
## to jog pace the outer edge of the boot (see OUTSIDE_TURN). The knee bends in
## the plane the animation gave it; the hips and the other leg are untouched.
func _reach_foot(ids: Array, w: float, ball: Vector3, foot: int) -> void:
	var to_sk := skeleton.get_global_transform_interpolated().affine_inverse()
	var fwd := -get_global_transform_interpolated().basis.z
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	var up := (to_sk.basis * Vector3.UP).normalized()
	var n := (to_sk.basis * fwd).normalized()
	var goal := to_sk * (ball - fwd * BALL_BACK - Vector3.UP * BALL_BELOW)
	var right := fwd.cross(Vector3.UP)
	var inward := (to_sk.basis * (-right if foot == GaitClock.Foot.RIGHT else right)).normalized()
	var outside := 1.0 - smoothstep(JOG.speed, SPRINT.speed, posture)

	var ankle := skeleton.get_bone_global_pose(ids[2])
	var tip := skeleton.get_bone_global_pose(ids[3]) * Vector3(0, TOE_TIP, 0)

	# The foot keeps its heading (turned in, for the outside of the foot) and
	# pitches so heel-to-toe points down at the ball.
	var heel_toe := tip - ankle.origin
	var level := heel_toe - up * heel_toe.dot(up)
	if level.length_squared() < 1e-6:
		level = n
	level = level.normalized()
	var across := inward - up * inward.dot(up) - level * inward.dot(level)
	across = across.normalized() if across.length_squared() > 1e-6 else inward
	var turn := OUTSIDE_TURN * outside
	var down := lerpf(TOE_DOWN, OUTSIDE_DOWN, outside)
	var aim := (level * cos(turn) + across * sin(turn)) * cos(down) - up * sin(down)
	var q := Quaternion(heel_toe.normalized(), aim)
	# The sole rolled inward: the top of the foot tilts out, about heel-to-toe.
	q = Quaternion(aim, OUTSIDE_ROLL * outside * signf(aim.cross(up).dot(-across))) * q
	# The point that meets the ball, carried with the foot.
	var contact := tip + (-across * OUTSIDE_EDGE - heel_toe.normalized() * OUTSIDE_BACK) * outside
	var foot_q := ankle.basis.get_rotation_quaternion()
	var foot_goal := foot_q.slerp(q * foot_q, w)
	var ankle_goal := ankle.origin.lerp(goal - q * (contact - ankle.origin), w)
	MotionLayer.solve_leg(skeleton, ids, ankle_goal, foot_goal, n)


func _key(c: Dictionary) -> String:
	return "walk" if c == WALK else ("jog" if c == JOG else "sprint")


func _build_tree() -> void:
	tree = AnimationTree.new()
	model.add_child(tree)
	tree.root_node = tree.get_path_to(model)
	var lib: AnimationLibrary = load(LIBRARY)
	tree.add_animation_library("ual", lib)
	if GaitClock.gasp:
		tree.add_animation_library("gasp", _gasp_library())
	if _motion:
		_motion.carriage = 0.0 if GaitClock.gasp else 1.0  # GASP's clips carry themselves

	var bt := AnimationNodeBlendTree.new()
	var idle := AnimationNodeAnimation.new()
	idle.animation = IDLE_CLIP
	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = WALK.speed
	loco.max_space = SPRINT.speed
	loco.sync = true  # clips with no weight keep running, so they stay in step
	for c: Dictionary in [WALK, JOG, SPRINT]:
		var n := AnimationNodeAnimation.new()
		n.animation = _clip(c)
		n.use_custom_timeline = true
		n.timeline_length = 1.0  # one cycle
		n.stretch_time_scale = true
		n.loop_mode = Animation.LOOP_LINEAR
		loco.add_blend_point(n, c.speed, -1, _key(c))
		_native_rate[_key(c)] = 1.0 / tree.get_animation(_clip(c)).length
	# Driving off (M3D): the jog clip at the cycle's phase, for the upper body only.
	var drive_clip := AnimationNodeAnimation.new()
	drive_clip.animation = _clip(JOG)
	drive_clip.use_custom_timeline = true
	drive_clip.timeline_length = 1.0
	drive_clip.stretch_time_scale = true
	drive_clip.loop_mode = Animation.LOOP_LINEAR
	var drive := AnimationNodeBlend2.new()
	drive.filter_enabled = true
	var jog_anim := tree.get_animation(_clip(JOG))
	for t in jog_anim.get_track_count():
		var path := jog_anim.track_get_path(t)
		if not String(path).get_slice(":", 1) in LOWER_BODY:
			drive.set_filter_path(path, true)
	bt.add_node("idle", idle)
	bt.add_node("loco", loco)
	bt.add_node("rate", AnimationNodeTimeScale.new())
	bt.add_node("seek", AnimationNodeTimeSeek.new())  # idle unless a gait clock drives the cycle
	bt.add_node("drive_clip", drive_clip)
	bt.add_node("drive_seek", AnimationNodeTimeSeek.new())
	bt.add_node("drive", drive)
	bt.add_node("mix", AnimationNodeBlend2.new())
	bt.connect_node("rate", 0, "loco")
	bt.connect_node("seek", 0, "rate")
	bt.connect_node("drive_seek", 0, "drive_clip")
	bt.connect_node("drive", 0, "seek")
	bt.connect_node("drive", 1, "drive_seek")
	bt.connect_node("mix", 0, "idle")
	bt.connect_node("mix", 1, "drive")
	# Close control: its clip in place, on two players so that a cut between its
	# segments can cross-fade; over the rest of the tree by its weight.
	var top := &"mix"
	var cc_lib := _close_control_library()
	if cc_lib:
		tree.add_animation_library("cc", cc_lib)
		_cc_len = cc_lib.get_animation(CloseControl.CLIP).length
		for slot: String in ["cc_a", "cc_b"]:
			var clip := AnimationNodeAnimation.new()
			clip.animation = "cc/" + CloseControl.CLIP
			bt.add_node(slot, clip)
			bt.add_node(slot + "_seek", AnimationNodeTimeSeek.new())
			bt.connect_node(slot + "_seek", 0, slot)
		bt.add_node("cc_x", AnimationNodeBlend2.new())
		bt.connect_node("cc_x", 0, "cc_a_seek")
		bt.connect_node("cc_x", 1, "cc_b_seek")
		bt.add_node("cc_mix", AnimationNodeBlend2.new())
		bt.connect_node("cc_mix", 0, "mix")
		bt.connect_node("cc_mix", 1, "cc_x")
		top = &"cc_mix"
		_has_cc = true
	# The action layer (Phase 1): football actions over everything else.
	top = _actions.build(tree, bt, top, skeleton)
	bt.connect_node("output", 0, top)
	tree.tree_root = bt
	# Advanced from update(), so the pose always matches this frame's speed.
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true


## The clip a moving gait plays: GASP's while GaitClock.gasp is on, else UAL's.
static func _clip(c: Dictionary) -> String:
	return c.gasp if GaitClock.gasp and c.has("gasp") else c.clip


## GASP's run and sprint as one-cycle loops (built once, shared).
func _gasp_library() -> AnimationLibrary:
	if _gasp_lib == null:
		_gasp_lib = GaspClip.library(skeleton)
	return _gasp_lib


## Close control's clip, played in place (built once, shared); null if the clip
## is not in the project.
func _close_control_library() -> AnimationLibrary:
	if _cc_lib == null and CloseControl.available():
		var src := (load(CloseControl.CLIP_PATH) as AnimationLibrary).get_animation(&"clip")
		_cc_lib = AnimationLibrary.new()
		_cc_lib.add_animation(CloseControl.CLIP, InPlaceClip.make(src, skeleton.motion_scale))
	return _cc_lib


## Paints the kit on the body (one shared mesh and material; the colours are
## per-instance shader parameters) and tints the eyebrows like the hair.
func _dress() -> void:
	if PlayerLook.dress(model, skeleton, look):
		return
	var body := model.find_child("SuperHero_Male", true, false) as MeshInstance3D
	if body:
		if _kit_mesh == null:
			var src := body.mesh as ArrayMesh
			_kit_mesh = _kit_mask(src, body.skin)
			var base := src.surface_get_material(0) as StandardMaterial3D
			_kit_material = ShaderMaterial.new()
			_kit_material.shader = load(KIT_SHADER)
			_kit_material.set_shader_parameter("albedo_tex", base.albedo_texture)
			_kit_material.set_shader_parameter("normal_tex", base.normal_texture)
			_kit_material.set_shader_parameter("roughness_tex", base.roughness_texture)
		body.mesh = _kit_mesh
		body.material_override = _kit_material
		body.set_instance_shader_parameter("shirt_color", shirt_color)
		body.set_instance_shader_parameter("shorts_color", shorts_color)
		body.set_instance_shader_parameter("socks_color", socks_color)
		body.set_instance_shader_parameter("boots_color", boots_color)
	var brows := model.find_child("Eyebrows", true, false) as MeshInstance3D
	if brows:
		brows.material_override = _tinted(brows.mesh.surface_get_material(0))


## A copy of the body mesh with the kit regions in its vertex colours (white and
## unused in the original): r shirt, g shorts, b socks, a boots. Each channel is
## a linear ramp that crosses 0.5 on the seam, so the shader cuts a clean edge
## through any triangle.
static func _kit_mask(src: ArrayMesh, skin: Skin) -> ArrayMesh:
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var bone_w: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var wide := src.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	var per := 8 if wide else 4
	var head: Array[int] = []  # skin binds of the neck and head: bare skin
	for i in skin.get_bind_count():
		if skin.get_bind_name(i) in [&"Neck", &"Head"]:
			head.append(i)
	var colors := PackedColorArray()
	colors.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var neck := 0.0
		for j in per:
			if bones[i * per + j] in head:
				neck += bone_w[i * per + j]
		var shirt := minf(minf(v.y - WAIST, SLEEVE - absf(v.x)), (0.5 - neck) * 0.1)
		var shorts := minf(WAIST - v.y, v.y - SHORTS_HEM)
		var socks := minf(SOCK_TOP - v.y, v.y - BOOT_TOP)
		colors[i] = Color(_ramp(shirt), _ramp(shorts), _ramp(socks), _ramp(BOOT_TOP - v.y))
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, wide)
	return mesh


static func _ramp(d: float) -> float:
	return clampf(0.5 + d / SEAM_BAND, 0.0, 1.0)


func _tinted(src: Material) -> Material:
	var m := src.duplicate() as StandardMaterial3D
	if m == null:
		return src
	m.albedo_color = hair_color
	return m


## The hair is a separate file skinned to the same skeleton; its mesh moves onto
## the character's skeleton and binds to the bones by name.
func _attach_hair() -> void:
	if PlayerLook.available(look):
		return  # it brings its own
	var src: Node = (load(HAIRS.get(hair_style, HAIRS["parted"])) as PackedScene).instantiate()
	var hair: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
	hair.owner = null
	hair.get_parent().remove_child(hair)
	skeleton.add_child(hair)
	hair.skeleton = NodePath("..")
	hair.material_override = _tinted(hair.mesh.surface_get_material(0))
	src.free()
