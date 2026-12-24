class_name TrainingBall
extends Node3D
## Visual and owner of the ball's BallState. Simulation lives in BallPhysics.

var state := BallPhysics.BallState.new()
var bounds := Rect2(-38, -56, 76, 60)  # XZ training-area boards; set by main
var _mesh: Node3D
var _trail_mesh: MeshInstance3D
var _trail_im := ImmediateMesh.new()
var _trail_mat := StandardMaterial3D.new()
var _trail := PackedVector3Array()
var _trail_time := 0.0


func _ready() -> void:
	# Flight trail: each pass/shot type has its own colour so they're easy to tell apart.
	_trail_mesh = MeshInstance3D.new()
	_trail_mesh.top_level = true
	_trail_mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_trail_mesh.mesh = _trail_im
	_trail_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add_child(_trail_mesh)
	_mesh = Node3D.new()
	add_child(_mesh)
	var sphere := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = BallPhysics.RADIUS
	sm.height = BallPhysics.RADIUS * 2.0
	sphere.mesh = sm
	sphere.material_override = _mat(Color(0.97, 0.97, 0.97))
	_mesh.add_child(sphere)
	# X-ray ghost: drawn through the player's body so the ball is never hidden
	# when the end-on camera looks over the player's back.
	var ghost := MeshInstance3D.new()
	ghost.mesh = sm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1, 1, 1, 0.45)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.no_depth_test = true
	gm.render_priority = 1
	ghost.material_override = gm
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ghost)
	# Dark patches so the roll is visible.
	var patch_mat := _mat(Color(0.08, 0.08, 0.1))
	for p: Vector3 in [Vector3(1, 0, 0), Vector3(-0.5, 0.8, 0.3), Vector3(-0.3, -0.6, -0.75)]:
		var patch := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 0.045
		pm.height = 0.09
		patch.mesh = pm
		patch.material_override = patch_mat
		patch.position = p.normalized() * (BallPhysics.RADIUS - 0.02)
		_mesh.add_child(patch)


func simulate(dt: float) -> void:
	BallPhysics.integrate(state, dt)
	BallPhysics.keep_in_bounds(state, bounds)
	# Roll from total movement since last tick, so a choreographed ball
	# (skill moves) rolls visually too.
	_roll_visual(state.position - position)
	position = state.position
	_update_trail(dt)


func start_trail(color: Color) -> void:
	_trail.clear()
	_trail_time = 2.5
	_trail_mat.albedo_color = color


func _update_trail(dt: float) -> void:
	if _trail_time <= 0.0:
		return
	_trail_time -= dt
	if state.holder != 0 or _trail_time <= 0.0:
		_trail_time = 0.0
		_trail.clear()
	else:
		_trail.append(state.position)
	_trail_im.clear_surfaces()
	if _trail.size() >= 2:
		_trail_im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, _trail_mat)
		for p in _trail:
			_trail_im.surface_add_vertex(p)
		_trail_im.surface_end()


func place(p: Vector3) -> void:
	state.position = Vector3(p.x, BallPhysics.RADIUS, p.z)
	state.velocity = Vector3.ZERO
	state.holder = 0
	state.clear_spin()
	_trail_time = 0.0
	_trail.clear()
	if _trail_im:
		_trail_im.clear_surfaces()
	position = state.position
	reset_physics_interpolation()


func _roll_visual(moved: Vector3) -> void:
	var h := Vector3(moved.x, 0, moved.z)
	var d := h.length()
	if d < 0.00001 or not state.on_ground():
		return
	var axis := Vector3.UP.cross(h / d)
	_mesh.basis = (Basis(axis, d / BallPhysics.RADIUS) * _mesh.basis).orthonormalized()


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m
