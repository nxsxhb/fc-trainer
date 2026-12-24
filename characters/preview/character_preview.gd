extends Node3D
## M3 step 1: standalone preview of the imported Quaternius character.
## Not used by the game. Shows the model under neutral lighting next to the
## current procedural player and a ball, with a height ruler, a 1 m floor grid,
## a skeleton overlay and checks of the import (bones, axes, scale, textures).
##
## Run: godot --path . res://characters/preview/character_preview.tscn
## Keys: drag left mouse = orbit, wheel = zoom, 1-4 = front / side / back / 3-4 view,
##       M = textured / clay, B = skeleton overlay, H = hairstyle, K = test pose, Esc = quit.

const CHARACTER := "res://assets/characters/quaternius_base_male/Superhero_Male_FullBody.gltf"
const HAIR := [
	"res://assets/characters/quaternius_base_male/hair/Hair_SimpleParted.gltf",
	"res://assets/characters/quaternius_base_male/hair/Hair_Buzzed.gltf",
]
## Camera yaw and look-at x: front, side (from the left, clear of the old player), back, three-quarter.
const VIEWS := [[0.0, 0.45], [-90.0, 0.0], [180.0, 0.45], [35.0, 0.45]]

var character: Node3D
var skeleton: Skeleton3D
var clay := false
var show_bones := true
var hair_index := 0
var test_pose := false

var _hair: MeshInstance3D
var _ruler_root := Node3D.new()
var _clay_mat := StandardMaterial3D.new()
var _bone_mesh := ImmediateMesh.new()
var _info: Label
var _report := ""
var _cam: Camera3D
var _yaw := 35.0
var _target_x := 0.45
var _pitch := -8.0
var _dist := 3.6
var _dragging := false


func _ready() -> void:
	_environment()
	_floor()
	_ruler()

	character = (load(CHARACTER) as PackedScene).instantiate()
	add_child(character)
	skeleton = character.find_children("*", "Skeleton3D", true, false)[0]
	_set_hair(0)

	# Current procedural player and the ball, for scale. Display only: nothing
	# simulates them here. Turned to face the camera like the new model.
	var old := TrainingPlayer.new()
	add_child(old)
	old.position = Vector3(1.3, 0, 0)
	old.rotation.y = PI
	var ball := TrainingBall.new()
	add_child(ball)
	ball.place(Vector3(0.25, 0, 0.45))

	_clay_mat.albedo_color = Color(0.72, 0.72, 0.72)
	_clay_mat.roughness = 0.75
	var bone_view := MeshInstance3D.new()
	bone_view.mesh = _bone_mesh
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.no_depth_test = true
	bm.vertex_color_use_as_albedo = true
	bone_view.material_override = bm
	add_child(bone_view)

	_cam = Camera3D.new()
	_cam.fov = 40.0
	add_child(_cam)
	_info = Label.new()
	_info.anchor_left = 1.0
	_info.anchor_right = 1.0
	_info.offset_left = -430
	_info.offset_right = -12
	_info.offset_top = 12
	_info.add_theme_font_size_override("font_size", 14)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.07, 0.1, 0.75)
	bg.set_corner_radius_all(6)
	bg.set_content_margin_all(10)
	_info.add_theme_stylebox_override("normal", bg)
	var ui := CanvasLayer.new()
	ui.add_child(_info)
	add_child(ui)
	_report = _inspect()
	print(_report)


func set_view(i: int) -> void:
	_yaw = VIEWS[i][0]
	_target_x = VIEWS[i][1]
	_pitch = -8.0
	_ruler_root.visible = i != 1  # the ruler would sit in front of the side camera
	_dist = 3.6


func set_clay(on: bool) -> void:
	clay = on
	for mi: MeshInstance3D in character.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _clay_mat if clay else null


func _set_hair(i: int) -> void:
	hair_index = i
	if _hair:
		_hair.queue_free()
		_hair = null
	if i >= HAIR.size():
		return
	# The hair is skinned to the same skeleton (bones bound by name), so its
	# mesh moves onto the character's skeleton.
	var src: Node = (load(HAIR[i]) as PackedScene).instantiate()
	_hair = src.find_children("*", "MeshInstance3D", true, false)[0]
	_hair.owner = null
	_hair.get_parent().remove_child(_hair)
	skeleton.add_child(_hair)
	_hair.skeleton = NodePath("..")
	_hair.material_override = _clay_mat if clay else null
	src.free()


func _set_test_pose(on: bool) -> void:
	test_pose = on
	skeleton.reset_bone_poses()
	if not on:
		return
	# Arbitrary bends to check skin weights and that the hair follows the head.
	var pose := {
		"Head": Quaternion(Vector3.UP, deg_to_rad(35)),
		"LeftUpperArm": Quaternion(Vector3.FORWARD, deg_to_rad(-55)),
		"RightLowerArm": Quaternion(Vector3.RIGHT, deg_to_rad(-70)),
		"LeftUpperLeg": Quaternion(Vector3.RIGHT, deg_to_rad(-40)),
		"LeftLowerLeg": Quaternion(Vector3.RIGHT, deg_to_rad(60)),
		"Spine": Quaternion(Vector3.UP, deg_to_rad(-15)),
	}
	for b: String in pose:
		var i := skeleton.find_bone(b)
		skeleton.set_bone_pose_rotation(i, skeleton.get_bone_rest(i).basis.get_rotation_quaternion() * pose[b])


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = maxf(1.0, _dist * 0.9)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = minf(12.0, _dist * 1.1)
	var mm := event as InputEventMouseMotion
	if mm and _dragging:
		_yaw -= mm.relative.x * 0.4
		_pitch = clampf(_pitch - mm.relative.y * 0.3, -80.0, 30.0)
	var k := event as InputEventKey
	if k and k.pressed and not k.echo:
		match k.physical_keycode:
			KEY_1, KEY_2, KEY_3, KEY_4:
				set_view(k.physical_keycode - KEY_1)
			KEY_M:
				set_clay(not clay)
			KEY_B:
				show_bones = not show_bones
			KEY_H:
				_set_hair((hair_index + 1) % (HAIR.size() + 1))
			KEY_K:
				_set_test_pose(not test_pose)
			KEY_ESCAPE:
				get_tree().quit()


func _process(_delta: float) -> void:
	var target := Vector3(_target_x, 0.95, 0)
	var dir := Vector3(0, 0, 1).rotated(Vector3.RIGHT, deg_to_rad(_pitch)).rotated(Vector3.UP, deg_to_rad(_yaw))
	_cam.look_at_from_position(target + dir * _dist, target)
	_draw_bones()
	_info.text = _report + "\n\n%s   bones %s   hair %s   pose %s\n[drag] orbit  [wheel] zoom  [1-4] front / side / back / 3-4\n[M] clay  [B] bones  [H] hair  [K] test pose  [Esc] quit" % [
		"CLAY" if clay else "TEXTURED", "on" if show_bones else "off",
		HAIR[hair_index].get_file().get_basename().trim_prefix("Hair_") if hair_index < HAIR.size() else "none",
		"on" if test_pose else "off"]


func _draw_bones() -> void:
	_bone_mesh.clear_surfaces()
	if not show_bones:
		return
	_bone_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var xf := skeleton.global_transform
	for i in skeleton.get_bone_count():
		var p := skeleton.get_bone_parent(i)
		if p < 0:
			continue
		_bone_mesh.surface_set_color(Color(0.2, 1, 0.4) if skeleton.get_bone_name(i).begins_with("Left") else
			(Color(1, 0.35, 0.3) if skeleton.get_bone_name(i).begins_with("Right") else Color(1, 0.9, 0.2)))
		_bone_mesh.surface_add_vertex(xf * skeleton.get_bone_global_pose(p).origin)
		_bone_mesh.surface_add_vertex(xf * skeleton.get_bone_global_pose(i).origin)
	_bone_mesh.surface_end()


## Checks of the import, shown on screen and printed to the console.
func _inspect() -> String:
	var lines := PackedStringArray()
	var prof := SkeletonProfileHumanoid.new()
	var found := 0
	var missing := []
	for i in prof.bone_size:
		if skeleton.find_bone(prof.get_bone_name(i)) >= 0:
			found += 1
		else:
			missing.append(prof.get_bone_name(i))
	lines.append("Skeleton '%s': %d bones" % [skeleton.name, skeleton.get_bone_count()])
	lines.append("Humanoid profile %d / %d   (absent: %s)" % [found, prof.bone_size, ", ".join(missing)])

	# Overwrite Axis check: each mapped bone's +Y should point at its child.
	var worst := 0.0
	var worst_bone := ""
	for b in ["Spine", "Chest", "LeftUpperArm", "LeftLowerArm", "RightUpperArm", "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg"]:
		var i := skeleton.find_bone(b)
		var c := skeleton.get_bone_children(i)[0]
		var g := skeleton.get_bone_global_rest(i)
		var to_child := (skeleton.get_bone_global_rest(c).origin - g.origin).normalized()
		var dev := rad_to_deg(g.basis.y.normalized().angle_to(to_child))
		if dev > worst:
			worst = dev
			worst_bone = b
	lines.append("Bone +Y along the bone: worst %.1f° (%s)" % [worst, worst_bone])

	var body: MeshInstance3D = null
	var tris := 0
	for mi: MeshInstance3D in character.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "SuperHero_Male":
			body = mi
		for s in mi.mesh.get_surface_count():
			tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var box := body.get_aabb()
	var hips := skeleton.get_bone_global_rest(skeleton.find_bone("Hips")).origin
	var head := skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin
	lines.append("Height %.2f m   soles at y %.2f   scale %s" % [
		box.end.y - box.position.y, box.position.y, character.scale])
	lines.append("Hips %.2f m   head bone %.2f m   arm span %.2f m" % [hips.y, head.y, box.size.x])

	var toe := skeleton.get_bone_global_rest(skeleton.find_bone("LeftToes")).origin
	var foot := skeleton.get_bone_global_rest(skeleton.find_bone("LeftFoot")).origin
	var left := skeleton.get_bone_global_rest(skeleton.find_bone("LeftUpperLeg")).origin
	lines.append("Faces %s, left side on %s  (game faces -Z)" % [
		"+Z" if toe.z > foot.z else "-Z", "+X" if left.x > 0.0 else "-X"])

	# Expected maps: body albedo + normal + roughness; eyes, eyebrows, hair albedo + normal.
	var have := 0
	var want := 0
	var absent := PackedStringArray()
	for mi: MeshInstance3D in character.find_children("*", "MeshInstance3D", true, false):
		var m := mi.mesh.surface_get_material(0) as StandardMaterial3D
		var maps := {"albedo": m.albedo_texture, "normal": m.normal_texture}
		if mi == body:
			maps["roughness"] = m.roughness_texture
		for k: String in maps:
			want += 1
			if maps[k]:
				have += 1
			else:
				absent.append("%s %s" % [mi.name, k])
	lines.append("Texture maps %d / %d loaded%s" % [have, want, ("   missing: " + ", ".join(absent)) if absent else ""])
	lines.append("Triangles %d (body, eyes, eyebrows, hair)" % tris)
	return "\n".join(lines)


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.31, 0.33)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.82, 0.85)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Three-point lighting: warm key with shadows, cool fill, rim from behind.
	for l: Array in [[Vector3(-40, 30, 0), 1.3, Color(1, 0.97, 0.92), true],
			[Vector3(-20, -50, 0), 0.45, Color(0.85, 0.9, 1), false],
			[Vector3(-30, 170, 0), 0.8, Color(1, 1, 1), false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		d.shadow_enabled = l[3]
		add_child(d)


func _floor() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = abs(fract(wp.xz - 0.5) - 0.5) / fwidth(wp.xz);
	float line = 1.0 - min(min(g.x, g.y), 1.0);
	ALBEDO = mix(vec3(0.38), vec3(0.22), line);
	ROUGHNESS = 0.95;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(16, 16)
	plane.mesh = pm
	plane.material_override = mat
	add_child(plane)


## Height ruler beside the models, marks every 0.25 m.
func _ruler() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.95, 0.95)
	add_child(_ruler_root)
	var x := -0.9
	var z := -0.6  # off the side-view line of sight
	var pole := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 2.0, 0.02)
	pole.mesh = bm
	pole.position = Vector3(x, 1.0, z)
	pole.material_override = mat
	_ruler_root.add_child(pole)
	for i in range(1, 9):
		var h := i * 0.25
		var tick := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.12 if i % 2 == 0 else 0.07, 0.008, 0.02)
		tick.mesh = tm
		tick.position = Vector3(x + 0.04, h, z)
		tick.material_override = mat
		_ruler_root.add_child(tick)
		if i % 2 == 0:
			var l := Label3D.new()
			l.text = "%.1f m" % h
			l.pixel_size = 0.0025
			l.position = Vector3(x - 0.16, h, z)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			_ruler_root.add_child(l)
