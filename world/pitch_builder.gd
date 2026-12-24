class_name PitchBuilder
extends RefCounted
## Builds a half-pitch training area in code: grass with mowing stripes (they
## help you judge speed), regulation markings, one goal and low boards.
## Coordinates: x across (-34..34), z along; goal line z = -52.5, halfway z = 0.

const HALF_WIDTH := 34.0
const GOAL_LINE_Z := -52.5
const HALFWAY_Z := 0.0
const LINE_W := 0.12

## Where the boards sit (XZ rect: x, z, width, depth).
const BOARDS := Rect2(-38.0, -56.0, 76.0, 60.0)


static func build(root: Node3D) -> void:
	var pitch := Node3D.new()
	pitch.name = "Pitch"
	root.add_child(pitch)
	_grass(pitch)
	_markings(pitch)
	_goal(pitch)
	_boards(pitch)


static func _grass(parent: Node3D) -> void:
	var a := _mat(Color(0.20, 0.46, 0.20))
	var b := _mat(Color(0.23, 0.52, 0.23))
	var stripe := 5.25
	var z := BOARDS.end.y
	var i := 0
	while z > BOARDS.position.y:
		var depth := minf(stripe, z - BOARDS.position.y)
		_box(parent, Vector3(0, -0.05, z - depth * 0.5), Vector3(BOARDS.size.x, 0.1, depth), a if i % 2 == 0 else b)
		z -= depth
		i += 1


static func _markings(parent: Node3D) -> void:
	var w := _mat(Color(0.95, 0.95, 0.95))
	var hw := HALF_WIDTH
	# Touchlines, goal line, halfway line.
	_line(parent, Vector3(-hw, 0, GOAL_LINE_Z), Vector3(-hw, 0, HALFWAY_Z), w)
	_line(parent, Vector3(hw, 0, GOAL_LINE_Z), Vector3(hw, 0, HALFWAY_Z), w)
	_line(parent, Vector3(-hw, 0, GOAL_LINE_Z), Vector3(hw, 0, GOAL_LINE_Z), w)
	_line(parent, Vector3(-hw, 0, HALFWAY_Z), Vector3(hw, 0, HALFWAY_Z), w)
	# Penalty area 40.32 x 16.5, goal area 18.32 x 5.5.
	_rect(parent, 20.16, GOAL_LINE_Z, GOAL_LINE_Z + 16.5, w)
	_rect(parent, 9.16, GOAL_LINE_Z, GOAL_LINE_Z + 5.5, w)
	# Penalty spot and arc (radius 9.15, outside the box only).
	var spot := Vector3(0, 0, GOAL_LINE_Z + 11.0)
	_disc(parent, spot, 0.12, w)
	var limit := acos(5.5 / 9.15)
	_arc(parent, spot, 9.15, -limit, limit, 16, w)
	# Centre circle (half) and centre spot.
	_arc(parent, Vector3(0, 0, HALFWAY_Z), 9.15, PI * 0.5, PI * 1.5, 32, w)
	_disc(parent, Vector3(0, 0, HALFWAY_Z), 0.15, w)


static func _goal(parent: Node3D) -> void:
	var w := _mat(Color(1, 1, 1))
	var half := 3.66
	var h := 2.44
	var r := 0.06
	_cyl(parent, Vector3(-half, h * 0.5, GOAL_LINE_Z), r, h, Vector3.ZERO, w)
	_cyl(parent, Vector3(half, h * 0.5, GOAL_LINE_Z), r, h, Vector3.ZERO, w)
	_cyl(parent, Vector3(0, h, GOAL_LINE_Z), r, half * 2.0, Vector3(0, 0, PI * 0.5), w)
	# Simple translucent net box behind the line.
	var net := _mat(Color(1, 1, 1, 0.18))
	net.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_box(parent, Vector3(0, h * 0.5, GOAL_LINE_Z - 1.0), Vector3(half * 2.0, h, 2.0), net)


static func _boards(parent: Node3D) -> void:
	var m := _mat(Color(0.12, 0.14, 0.2))
	var r := BOARDS
	var hgt := 0.6
	var t := 0.2
	_box(parent, Vector3(r.position.x, hgt * 0.5, r.get_center().y), Vector3(t, hgt, r.size.y), m)
	_box(parent, Vector3(r.end.x, hgt * 0.5, r.get_center().y), Vector3(t, hgt, r.size.y), m)
	_box(parent, Vector3(0, hgt * 0.5, r.position.y), Vector3(r.size.x, hgt, t), m)
	_box(parent, Vector3(0, hgt * 0.5, r.end.y), Vector3(r.size.x, hgt, t), m)


static func _rect(parent: Node3D, half_w: float, z0: float, z1: float, m: Material) -> void:
	_line(parent, Vector3(-half_w, 0, z0), Vector3(-half_w, 0, z1), m)
	_line(parent, Vector3(half_w, 0, z0), Vector3(half_w, 0, z1), m)
	_line(parent, Vector3(-half_w, 0, z1), Vector3(half_w, 0, z1), m)


## Arc in the XZ plane; angle 0 points to +Z.
static func _arc(parent: Node3D, c: Vector3, radius: float, a0: float, a1: float, segs: int, m: Material) -> void:
	var prev := c + Vector3(sin(a0), 0, cos(a0)) * radius
	for i in range(1, segs + 1):
		var a := lerpf(a0, a1, float(i) / segs)
		var p := c + Vector3(sin(a), 0, cos(a)) * radius
		_line(parent, prev, p, m)
		prev = p


static func _line(parent: Node3D, a: Vector3, b: Vector3, m: Material) -> void:
	var d := b - a
	var length := d.length()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(LINE_W, 0.01, length + LINE_W)
	mi.mesh = bm
	mi.material_override = m
	mi.position = (a + b) * 0.5 + Vector3(0, 0.006, 0)
	mi.rotation.y = atan2(d.x, d.z)
	parent.add_child(mi)


static func _disc(parent: Node3D, c: Vector3, radius: float, m: Material) -> void:
	_cyl(parent, c + Vector3(0, 0.006, 0), radius, 0.01, Vector3.ZERO, m)


static func _cyl(parent: Node3D, pos: Vector3, radius: float, height: float, rot: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)


static func _box(parent: Node3D, pos: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m
