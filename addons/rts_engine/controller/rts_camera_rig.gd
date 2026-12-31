class_name RTSCameraRig
extends Node3D
## Classic RTS camera: WASD / arrow keys and screen-edge panning, mouse wheel zoom,
## Q/E or middle-mouse drag to rotate. The rig sits on the ground; its child
## [Camera3D] looks down at it from [member distance].

@export var camera: Camera3D
## When the match starts, move to the local player's start point (looking toward
## the map center), so any seat starts at home.
@export var start_at_local_player: bool = true
@export_group("Movement")
## Pan speed in meters per second at the default zoom (scales with zoom).
@export var pan_speed: float = 22.0
## Pan when the mouse is within this many pixels of the window edge. 0 disables.
@export var edge_pan_margin: int = 6
## Half size of the playable area; the rig stays inside it.
@export var bounds: Vector2 = Vector2(60, 60)
@export_group("Zoom")
@export var distance: float = 32.0
@export var min_distance: float = 10.0
@export var max_distance: float = 70.0
@export var zoom_step: float = 3.0
## Camera pitch in degrees (negative looks down).
@export var pitch: float = -55.0
@export_group("Rotation")
## Degrees per second for Q/E.
@export var rotate_speed: float = 90.0
## Degrees per pixel when dragging with the middle mouse button.
@export var drag_rotate_sensitivity: float = 0.3

var _target_distance: float
var _dragging: bool = false


func _ready() -> void:
	RTSInput.ensure_actions()
	if camera == null:
		for child in get_children():
			if child is Camera3D:
				camera = child
	_target_distance = distance
	_update_camera()
	if start_at_local_player and not Engine.is_editor_hint() and RTSMatch.current != null:
		_go_home.call_deferred()


func _go_home() -> void:
	var rts := RTSMatch.current
	if rts == null:
		return
	var id := rts.get_local_player_id()
	if id < 0 or id >= rts.start_points.size() or rts.start_points[id] == null:
		return
	var home := rts.get_start_position(id)
	var to_center := Vector3(-home.x, 0.0, -home.z)
	if to_center.length() > 1.0:
		home += to_center.normalized() * 4.0
		rotation.y = atan2(-to_center.x, -to_center.z)
	focus(home)


## Moves the rig so it looks at [param point].
func focus(point: Vector3) -> void:
	global_position = Vector3(point.x, 0.0, point.z)
	_clamp()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			_target_distance = clampf(_target_distance - zoom_step, min_distance, max_distance)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			_target_distance = clampf(_target_distance + zoom_step, min_distance, max_distance)
		elif button.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = button.pressed
	elif event is InputEventMouseMotion and _dragging:
		rotation_degrees.y -= (event as InputEventMouseMotion).relative.x * drag_rotate_sensitivity


func _process(delta: float) -> void:
	# The camera moves in real time, whatever the game speed.
	delta /= maxf(Engine.time_scale, 0.001)
	var input := Vector2.ZERO
	input.x = Input.get_axis(RTSInput.CAMERA_LEFT, RTSInput.CAMERA_RIGHT)
	input.y = Input.get_axis(RTSInput.CAMERA_FORWARD, RTSInput.CAMERA_BACK)
	if input == Vector2.ZERO and edge_pan_margin > 0 and get_window().has_focus():
		input = _edge_input()
	var turn := Input.get_axis(RTSInput.CAMERA_ROTATE_LEFT, RTSInput.CAMERA_ROTATE_RIGHT)
	if turn != 0.0:
		rotation_degrees.y -= turn * rotate_speed * delta
	if input != Vector2.ZERO:
		var zoom_factor := distance / 32.0
		var move := (global_transform.basis.x * input.x + global_transform.basis.z * input.y)
		move.y = 0.0
		global_position += move.normalized() * pan_speed * zoom_factor * delta * minf(input.length(), 1.0)
		_clamp()
	if not is_equal_approx(distance, _target_distance):
		distance = lerpf(distance, _target_distance, minf(delta * 10.0, 1.0))
		_update_camera()


func _edge_input() -> Vector2:
	var viewport := get_viewport()
	var mouse := viewport.get_mouse_position()
	var size := viewport.get_visible_rect().size
	if mouse.x < 0 or mouse.y < 0 or mouse.x > size.x or mouse.y > size.y:
		return Vector2.ZERO
	var result := Vector2.ZERO
	if mouse.x <= edge_pan_margin:
		result.x = -1
	elif mouse.x >= size.x - edge_pan_margin:
		result.x = 1
	if mouse.y <= edge_pan_margin:
		result.y = -1
	elif mouse.y >= size.y - edge_pan_margin:
		result.y = 1
	return result


func _clamp() -> void:
	global_position.x = clampf(global_position.x, -bounds.x, bounds.x)
	global_position.z = clampf(global_position.z, -bounds.y, bounds.y)


func _update_camera() -> void:
	if camera == null:
		return
	var angle := deg_to_rad(-pitch)
	camera.position = Vector3(0.0, sin(angle) * distance, cos(angle) * distance)
	camera.rotation_degrees = Vector3(pitch, 0.0, 0.0)
