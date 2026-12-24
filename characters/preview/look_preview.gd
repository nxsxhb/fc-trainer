extends Node3D
## Review scene for the player's modelled look (see PlayerLook). Not used by
## the game. He stands, runs or kicks on the spot under the game's own light;
## one key swaps in the old painted look for comparison.
##
## Run: godot --path . res://characters/preview/look_preview.tscn
## Keys: drag left mouse = orbit, drag right mouse = move, wheel = zoom
##       1-8 = front, side, back, chest, name and number, shorts, boot outside, boot inside
##       9, 0, - = face from the front, from three-quarters, from the side
##       Space = next motion, P = pause, Z = slow motion
##       O = new / old look, L = light follows the view / stays put, Esc = quit

const LOOK := "ronaldo_2008"
## Name, camera yaw (0 = in front of him, 90 = on his left) and pitch (above
## him), the point looked at, the height of the picture there (m), and the bone
## it follows. The views of the head also turn with it.
const VIEWS := [
	["Front", 0.0, 4.0, Vector3(0, 0.93, 0), 2.1, ""],
	["Side", 90.0, 4.0, Vector3(0, 0.93, 0), 2.1, ""],
	["Back", 180.0, 4.0, Vector3(0, 0.93, 0), 2.1, ""],
	["Chest", 12.0, 4.0, Vector3(0, 1.33, 0), 0.65, ""],
	["Name and number", 180.0, 4.0, Vector3(0, 1.24, 0), 0.8, ""],
	["Shorts", 15.0, 4.0, Vector3(0, 0.84, 0), 0.65, ""],
	["Boot, outside", 80.0, 12.0, Vector3(0, -0.02, -0.03), 0.3, "LeftFoot"],
	["Boot, inside", 95.0, 12.0, Vector3(0, -0.02, -0.03), 0.3, "RightFoot"],
	["Face, front", 0.0, 0.0, Vector3(0, 0.09, 0), 0.34, "Head"],
	["Face, three-quarter", 38.0, 0.0, Vector3(0, 0.09, -0.01), 0.34, "Head"],
	["Face, side", 90.0, 0.0, Vector3(0, 0.09, -0.02), 0.34, "Head"],
]
## Speeds (m/s) play the game's own animation; the rest are mocap clips.
const MOTIONS := [["Standing", 0.0], ["Walk", 1.4], ["Jog", 5.2], ["Sprint", 8.2],
	["Dribble clip", "03_Dribble_03"], ["Side-foot kick clip", "08_Side_Foot_Kick"],
	["Power kick clip", "09_Power_Kick"], ["Penalty clip", "10_Penalty_Kick_01"]]
const CLIPS := "res://assets/animations/rohr_soccer/%s.fbx"

var player: Footballer
var view := 0
var motion := 0
var old_look := false
var paused := false
var slow := false
var light_follows := true

var _cam := Camera3D.new()
var _sun := DirectionalLight3D.new()
var _hud := Label.new()
var _yaw := 0.0
var _pitch := 0.0
var _height := 2.0
var _target := Vector3.ZERO
var _bone := ""


func _ready() -> void:
	_stage()
	set_view(0)
	_spawn()


func set_view(i: int) -> void:
	view = i
	_yaw = VIEWS[i][1]
	_pitch = VIEWS[i][2]
	_target = VIEWS[i][3]
	_height = VIEWS[i][4]
	_bone = VIEWS[i][5]


func set_motion(i: int) -> void:
	motion = i
	_spawn()


## A fresh player each time, so nothing of the last motion or look stays behind.
func _spawn() -> void:
	if player:
		player.queue_free()
	player = Footballer.new()
	player.look = "" if old_look else LOOK
	add_child(player)
	var clip: Variant = MOTIONS[motion][1]
	if clip is String and ResourceLoader.exists(CLIPS % clip):
		player.tree.active = false
		var src := load(CLIPS % clip) as AnimationLibrary
		var anim := InPlaceClip.make(src.get_animation(&"clip"), player.skeleton.motion_scale)
		anim.loop_mode = Animation.LOOP_LINEAR
		var lib := AnimationLibrary.new()
		lib.add_animation(&"clip", anim)
		var ap := AnimationPlayer.new()
		player.model.add_child(ap)
		ap.root_node = ap.get_path_to(player.model)
		ap.add_animation_library(&"look", lib)
		ap.play(&"look/clip")


func _process(delta: float) -> void:
	if MOTIONS[motion][1] is float and not paused:
		player.update(MOTIONS[motion][1], delta)
	var at := _target
	var turn := Basis.IDENTITY
	if _bone:
		var skeleton := player.skeleton
		var i := skeleton.find_bone(_bone)
		var bone := skeleton.global_transform * skeleton.get_bone_global_pose(i)
		if _bone == "Head":  # a portrait camera: it turns and nods with the head
			var rest := skeleton.global_transform * skeleton.get_bone_global_rest(i)
			turn = (bone.basis * rest.basis.inverse()).orthonormalized()
		at = bone.origin + turn * _target
	var dir := turn * Vector3(0, 0, -1).rotated(Vector3.RIGHT, deg_to_rad(_pitch)).rotated(Vector3.UP, deg_to_rad(_yaw))
	_cam.look_at_from_position(at + dir * _height / 2.0 / tan(deg_to_rad(_cam.fov / 2.0)), at, turn.y)
	# In the game the sun stands behind the end-on camera's shoulder.
	_sun.rotation_degrees.y = 35.0 + (rad_to_deg(_cam.rotation.y) if light_follows else 0.0)
	_hud.text = "%s   |   %s%s   |   %s look   |   light %s\n[1-9, 0, -] views  [drag] orbit  [right drag] move  [wheel] zoom  [Space] motion  [P] pause  [Z] slow  [O] old look  [L] light" % [
		VIEWS[view][0], MOTIONS[motion][0], ", paused" if paused else (", slow" if slow else ""),
		"OLD" if old_look else "2008", "follows the view" if light_follows else "as on the pitch"]


func _unhandled_input(event: InputEvent) -> void:
	var move := event as InputEventMouseMotion
	if move and move.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw -= move.relative.x * 0.4
		_pitch = clampf(_pitch + move.relative.y * 0.3, -10.0, 80.0)
	elif move and move.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		var m := _height / get_viewport().get_visible_rect().size.y
		_target += _cam.basis * Vector3(-move.relative.x * m, move.relative.y * m, 0)
	var button := event as InputEventMouseButton
	if button and button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
		_height = maxf(0.12, _height * 0.9)
	elif button and button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_height = minf(6.0, _height * 1.1)
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		match key.physical_keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				set_view(key.physical_keycode - KEY_1)
			KEY_9, KEY_0, KEY_MINUS:
				set_view(8 + [KEY_9, KEY_0, KEY_MINUS].find(key.physical_keycode))
			KEY_SPACE:
				set_motion((motion + 1) % MOTIONS.size())
			KEY_P:
				paused = not paused
			KEY_Z:
				slow = not slow
			KEY_O:
				old_look = not old_look
				_spawn()
			KEY_L:
				light_follows = not light_follows
			KEY_ESCAPE:
				get_tree().quit()
		Engine.time_scale = 0.0 if paused else (0.2 if slow else 1.0)


## The light and sky colours of main.gd, on a piece of flat grass.
func _stage() -> void:
	_sun.rotation_degrees = Vector3(-55, 35, 0)
	_sun.light_energy = 1.1
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 12.0
	add_child(_sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.7, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.6
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var grass := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	grass.mesh = plane
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.16, 0.36, 0.13)
	green.roughness = 1.0
	grass.material_override = green
	grass.position.y = -0.01  # the studs sink into it
	add_child(grass)

	_cam.fov = 24.0
	add_child(_cam)
	var ui := CanvasLayer.new()
	add_child(ui)
	_hud.position = Vector2(14, 12)
	_hud.add_theme_font_size_override("font_size", 15)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 5)
	ui.add_child(_hud)
