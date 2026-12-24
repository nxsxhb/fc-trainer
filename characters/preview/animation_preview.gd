extends Node3D
## M3 step 2: locomotion animation preview. Not used by the game.
## The new character runs on a long grid floor. Its movement comes from the
## game's own Locomotion.step and MovementTuning (read-only), so speeds and
## accelerations match the game. The animation only receives the ground speed.
##
## Scripted mode loops: idle, walk, jog, controlled sprint, sprint, stop, then
## turns and runs back. Manual mode drives it with the game's input (WASD +
## Shift / E, or a controller).
##
## Run: godot --path . res://characters/preview/animation_preview.tscn
## Keys: T scripted / manual   1-4 camera: side / chase / game / front
##       F foot lock on/off   Z slow motion   Space pause   Esc quit

const PROGRAM := [
	["Idle", 0.0, Locomotion.Gait.JOG, 2.5],
	["Walk", 0.2, Locomotion.Gait.JOG, 3.0],
	["Jog", 1.0, Locomotion.Gait.JOG, 3.5],
	["Controlled sprint", 1.0, Locomotion.Gait.CONTROLLED_SPRINT, 2.0],
	["Sprint", 1.0, Locomotion.Gait.SPRINT, 3.0],
	["Stop", 0.0, Locomotion.Gait.JOG, 2.5],
]
const CAMERAS := ["Side", "Chase", "Game camera", "Front"]
const STEADY_AFTER := 0.8  ## s into a phase before it counts toward the slip table

var scripted := true
var paused := false
var camera := 0
var phase := 0
var phase_time := 0.0
var program_time := 0.0
var direction := -1.0  ## run toward -Z, then back toward +Z

var tuning := MovementTuning.new()
var loco := Locomotion.State.new()
var gait: Locomotion.Gait = Locomotion.Gait.JOG
var footballer: Footballer

var _cam: Camera3D
var _hud: Label
var _slip := 0.0  ## smoothed planted-foot slip, m/s
var _last_contact := {}  ## foot index -> world position last frame
var _stats := {}  ## phase name -> [slip x time, planted time, speed x time, time]


func _ready() -> void:
	_environment()
	_floor()
	loco.facing = Vector3(0, 0, -1)
	footballer = Footballer.new()
	add_child(footballer)
	footballer.position = Vector3(0, 0, 38)
	_cam = Camera3D.new()
	add_child(_cam)
	var ui := CanvasLayer.new()
	add_child(ui)
	_hud = Label.new()
	_hud.position = Vector2(14, 12)
	_hud.add_theme_font_size_override("font_size", 15)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.07, 0.1, 0.75)
	bg.set_corner_radius_all(6)
	bg.set_content_margin_all(10)
	_hud.add_theme_stylebox_override("normal", bg)
	ui.add_child(_hud)


func set_camera(i: int) -> void:
	camera = i


func _physics_process(dt: float) -> void:
	if paused:
		return
	var move := Vector3.ZERO
	if scripted:
		var p: Array = PROGRAM[phase]
		move = Vector3(0, 0, direction) * float(p[1])
		gait = p[2]
		phase_time += dt
		program_time += dt
		if phase_time >= float(p[3]):
			phase_time = 0.0
			phase += 1
			if phase >= PROGRAM.size():
				phase = 0
				program_time = 0.0
				direction = -direction
				_print_stats()
	else:
		var pad := PadInput.current
		move = Vector3(pad.ls.x, 0, -pad.ls.y)
		if pad.is_down(VirtualPad.Btn.R1):
			gait = Locomotion.Gait.CONTROLLED_SPRINT
		elif pad.is_down(VirtualPad.Btn.R2):
			gait = Locomotion.Gait.SPRINT
		else:
			gait = Locomotion.Gait.JOG
	Locomotion.step(loco, move, gait, false, tuning, dt)
	footballer.position += loco.velocity * dt
	footballer.basis = Basis.looking_at(loco.facing, Vector3.UP)


func _process(dt: float) -> void:
	footballer.update(0.0 if paused else loco.speed(), 0.0 if paused else dt, gait)
	_measure_slip(dt)
	_place_camera()
	var w := footballer.weights
	_hud.text = "\n".join(PackedStringArray([
		"%s   %s" % ["SCRIPTED: " + PROGRAM[phase][0] if scripted else "MANUAL (WASD + Shift / E, or controller)", "PAUSED" if paused else ""],
		"Ground speed %.2f m/s   gait %s" % [loco.speed(), ["Jog", "Controlled sprint", "Sprint"][gait]],
		"Animation speed %.2f m/s   cycles %.2f /s   foot lock %s" % [footballer.anim_speed, footballer.cycle_rate, "ON" if footballer.foot_lock else "OFF"],
		"Blend  idle %3d%%   walk %3d%%   jog %3d%%   sprint %3d%%" % [w.idle * 100, w.walk * 100, w.jog * 100, w.sprint * 100],
		"Planted-foot slip %.2f m/s" % _slip,
		"Camera: %s   time x%.2f   FPS %d" % [CAMERAS[camera], Engine.time_scale, Engine.get_frames_per_second()],
		"",
		"[T] scripted / manual  [1-4] side / chase / game / front",
		"[F] foot lock  [Z] slow motion  [Space] pause  [Esc] quit",
	]))


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not k or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_T:
			scripted = not scripted
		KEY_1, KEY_2, KEY_3, KEY_4:
			camera = k.physical_keycode - KEY_1
		KEY_F:
			footballer.foot_lock = not footballer.foot_lock
		KEY_Z:
			Engine.time_scale = 0.25 if Engine.time_scale > 0.5 else 1.0
		KEY_SPACE:
			paused = not paused
		KEY_ESCAPE:
			get_tree().quit()


## How fast the planted foot slides over the ground. The contact point of each
## foot is the lower of ankle and ball of foot; the foot is planted when that
## point is within 5 cm of the floor and it is the lower foot.
func _measure_slip(dt: float) -> void:
	if dt <= 0.0:
		return
	var sk := footballer.skeleton
	var xf := sk.get_global_transform_interpolated()
	var best := -1
	var best_y := 1e9
	var pts := []
	for side in 2:
		var a := xf * sk.get_bone_global_pose(sk.find_bone(["LeftFoot", "RightFoot"][side])).origin
		var b := xf * sk.get_bone_global_pose(sk.find_bone(["LeftToes", "RightToes"][side])).origin
		var c := a if a.y < b.y else b
		pts.append(c)
		if c.y < best_y:
			best_y = c.y
			best = side
	var slip := -1.0
	if best_y < 0.05 and _last_contact.has(best):
		var d: Vector3 = pts[best] - _last_contact[best]
		slip = Vector2(d.x, d.z).length() / dt
		_slip = lerpf(_slip, slip, 1.0 - exp(-dt / 0.3))
	_last_contact = {0: pts[0], 1: pts[1]} if best_y < 0.05 else {}
	if scripted and phase_time > STEADY_AFTER:
		var name: String = PROGRAM[phase][0]
		if not _stats.has(name):
			_stats[name] = [0.0, 0.0, 0.0, 0.0]
		var s: Array = _stats[name]
		if slip >= 0.0:
			s[0] += slip * dt
			s[1] += dt
		s[2] += loco.speed() * dt
		s[3] += dt


func _print_stats() -> void:
	print("--- slip per phase (steady part), foot lock %s" % ("ON" if footballer.foot_lock else "OFF"))
	for p: Array in PROGRAM:
		var s: Array = _stats.get(p[0], [0.0, 0.0, 0.0, 0.0])
		if s[3] > 0.0:
			print("  %-18s speed %.2f m/s   planted %3d%% of time   mean slip %.2f m/s" % [
				p[0], s[2] / s[3], int(100.0 * s[1] / s[3]), s[0] / s[1] if s[1] > 0.0 else 0.0])
	_stats.clear()


func _place_camera() -> void:
	var p := footballer.get_global_transform_interpolated().origin
	var fwd := loco.facing
	match camera:
		0:  # side, square to the run
			_cam.fov = 40.0
			_cam.look_at_from_position(p + Vector3(6.5, 1.0, 0), p + Vector3(0, 0.85, 0))
		1:  # chase, behind and to the right
			_cam.fov = 45.0
			var right := fwd.cross(Vector3.UP)
			_cam.look_at_from_position(p - fwd * 4.0 + right * 2.2 + Vector3(0, 1.7, 0), p + fwd * 1.5 + Vector3(0, 0.9, 0))
		2:  # the game's default end-on camera
			_cam.fov = 55.0
			_cam.look_at_from_position(p + Vector3(0, 8.0, 9.5), p + Vector3(0, 0, -2.5))
		3:  # front, facing the runner
			_cam.fov = 40.0
			_cam.look_at_from_position(p + fwd * 6.0 + Vector3(0, 1.2, 0), p + Vector3(0, 0.9, 0))


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.31, 0.33)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.82, 0.85)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	for l: Array in [[Vector3(-40, 30, 0), 1.3, Color(1, 0.97, 0.92), true],
			[Vector3(-20, -50, 0), 0.45, Color(0.85, 0.9, 1), false],
			[Vector3(-30, 170, 0), 0.8, Color(1, 1, 1), false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		d.shadow_enabled = l[3]
		d.directional_shadow_max_distance = 40.0
		add_child(d)


## Long floor with a 1 m grid (brighter line every 5 m), for judging foot slide.
func _floor() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float grid(vec2 p, float step) {
	vec2 g = abs(fract(p / step - 0.5) - 0.5) * step / fwidth(p);
	return 1.0 - min(min(g.x, g.y), 1.0);
}
void fragment() {
	vec3 c = mix(vec3(0.38), vec3(0.24), grid(wp.xz, 1.0));
	c = mix(c, vec3(0.75), grid(wp.xz, 5.0));
	ALBEDO = c;
	ROUGHNESS = 0.95;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 120)
	plane.mesh = pm
	plane.material_override = mat
	add_child(plane)
