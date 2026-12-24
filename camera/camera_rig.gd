class_name CameraRig
extends Node3D
## FC-style gameplay camera. Its orientation is fixed to the pitch: it follows the
## action but never rotates with the player, so "LS up" always means the same
## direction on screen, as in FC.
##   END_ON:  behind and above, attacking up the screen.
##   SIDE_ON: broadcast-style side view, attacking right (like Co-op / Tele Broadcast).
## The pitch runs along Z; the attacking goal is at -Z.

enum Mode { END_ON, SIDE_ON }

const PRESETS := {
	Mode.END_ON: {"yaw": 0.0, "height": 8.0, "distance": 9.5, "fov": 55.0, "look_ahead": 2.5},
	Mode.SIDE_ON: {"yaw": PI / 2.0, "height": 14.0, "distance": 24.0, "fov": 38.0, "look_ahead": 2.0},
}

var mode: Mode = Mode.END_ON
var target: Node3D
var ball: Node3D
var follow_sharpness := 5.0  ## higher = tighter follow
var velocity_lead := 0.25  ## seconds of player velocity to frame ahead
var max_velocity_lead := 2.0  ## metres
var ball_weight := 0.3  ## 0 = frame the player, 1 = frame the ball
var max_ball_pull := 1.0  ## metres: a ball rolling away can't drag the camera off the player
var max_drift := 3.0  ## metres: hard leash, the player can never outrun the framing

var camera: Camera3D
var _focus := Vector3.ZERO
var _last_target_pos := Vector3.ZERO
var _target_vel := Vector3.ZERO


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.current = true


func toggle_mode() -> void:
	mode = Mode.SIDE_ON if mode == Mode.END_ON else Mode.END_ON
	snap()


func mode_name() -> String:
	return "End-on (behind)" if mode == Mode.END_ON else "Side-on (broadcast)"


func yaw() -> float:
	return PRESETS[mode]["yaw"]


## Left stick (x right, y forward) -> world XZ direction relative to the screen.
func stick_to_world(ls: Vector2) -> Vector3:
	var fwd := Vector3(0, 0, -1).rotated(Vector3.UP, yaw())
	var right := Vector3(1, 0, 0).rotated(Vector3.UP, yaw())
	return right * ls.x + fwd * ls.y


## Inverse of stick_to_world: world XZ direction -> stick direction on screen.
func world_to_stick(w: Vector3) -> Vector2:
	var fwd := Vector3(0, 0, -1).rotated(Vector3.UP, yaw())
	var right := Vector3(1, 0, 0).rotated(Vector3.UP, yaw())
	return Vector2(w.dot(right), w.dot(fwd))


func snap() -> void:
	if target:
		_last_target_pos = target.global_position
		_target_vel = Vector3.ZERO
		_focus = _desired_focus(target.global_position, ball.global_position if ball else target.global_position)
		_place_camera()


func _process(delta: float) -> void:
	if not target:
		return
	var p := target.get_global_transform_interpolated().origin
	var b := ball.get_global_transform_interpolated().origin if ball else p
	if delta > 0.0:
		var v := (p - _last_target_pos) / delta
		_target_vel = _target_vel.lerp(v, 1.0 - exp(-8.0 * delta))
	_last_target_pos = p
	var lead := (_target_vel * velocity_lead).limit_length(max_velocity_lead)
	lead.y = 0.0
	var desired := _desired_focus(p, b) + lead
	_focus = _focus.lerp(desired, 1.0 - exp(-follow_sharpness * delta))
	var anchor := _anchor(p)
	var off := _focus - anchor
	if off.length() > max_drift:
		_focus = anchor + off.limit_length(max_drift)
	_place_camera()


## Where the player should sit in frame: their position plus the preset's look-ahead.
func _anchor(p: Vector3) -> Vector3:
	return Vector3(p.x, 0, p.z) + Vector3(0, 0, -1) * float(PRESETS[mode]["look_ahead"])


func _desired_focus(p: Vector3, b: Vector3) -> Vector3:
	var ball_off := Vector3(b.x - p.x, 0, b.z - p.z) * ball_weight
	return _anchor(p) + ball_off.limit_length(max_ball_pull)


func _place_camera() -> void:
	var preset: Dictionary = PRESETS[mode]
	var back := Vector3(0, 0, 1).rotated(Vector3.UP, preset["yaw"])
	camera.fov = preset["fov"]
	camera.global_position = _focus + back * float(preset["distance"]) + Vector3.UP * float(preset["height"])
	camera.look_at(_focus + Vector3.UP * 0.5, Vector3.UP)
