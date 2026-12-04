class_name RTSMinimap
extends Control
## A square overview of the map: ground, fog of war, entities in player colors and
## the camera's view. Left click or drag moves the camera; right click orders the
## selected units there (Shift queues).

## Ground color.
@export var ground_color: Color = Color(0.29, 0.31, 0.28)
## Seconds between redraws.
@export var redraw_interval: float = 0.1

var controller: RTSPlayerController
var camera_rig: RTSCameraRig

var _fog_layer: TextureRect
var _entity_layer: Control
var _timer: float = 0.0
var _dragging: bool = false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	var background := ColorRect.new()
	background.color = ground_color
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	_entity_layer = Control.new()
	_entity_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_entity_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_entity_layer.draw.connect(_draw_entities)
	_fog_layer = TextureRect.new()
	_fog_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fog_layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fog_layer.stretch_mode = TextureRect.STRETCH_SCALE
	_fog_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_layer.visible = false
	add_child(_fog_layer)
	add_child(_entity_layer)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = redraw_interval
	_attach_fog()
	_entity_layer.queue_redraw()


func _attach_fog() -> void:
	var fog := RTSMatch.current.fog if RTSMatch.current != null else null
	if fog == null or not fog.enabled or fog.visible_texture == null or _fog_layer.visible:
		return
	var material := ShaderMaterial.new()
	material.shader = load("res://addons/rts_engine/shaders/minimap_fog.gdshader")
	material.set_shader_parameter(&"visible_texture", fog.visible_texture)
	material.set_shader_parameter(&"explored_texture", fog.explored_texture)
	material.set_shader_parameter(&"unexplored_color", Color(fog.unexplored_color, 1.0))
	material.set_shader_parameter(&"explored_color", fog.explored_color)
	_fog_layer.texture = fog.visible_texture
	_fog_layer.material = material
	_fog_layer.visible = true


## Converts a world position to a point on the minimap.
func world_to_minimap(position: Vector3) -> Vector2:
	var half := RTSMatch.current.map_half_size
	return Vector2((position.x + half.x) / (half.x * 2.0), (position.z + half.y) / (half.y * 2.0)) * size


## Converts a point on the minimap to a world position on the ground.
func minimap_to_world(point: Vector2) -> Vector3:
	var half := RTSMatch.current.map_half_size
	var ratio := point / size
	return Vector3(ratio.x * half.x * 2.0 - half.x, 0.0, ratio.y * half.y * 2.0 - half.y)


func _draw_entities() -> void:
	if RTSMatch.current == null:
		return
	var scale := size.x / (RTSMatch.current.map_half_size.x * 2.0)
	for entity in RTSMatch.current.get_entities():
		if entity.is_removed() or not entity.is_visible_in_tree():
			continue
		var point := world_to_minimap(entity.global_position)
		var player := entity.get_player()
		var color: Color
		var extent: float
		if player != null:
			color = player.color.lightened(0.15)
			extent = maxf(entity.data.radius * 2.0 * scale, 5.0) if entity is RTSBuilding else 3.0
		else:
			var source := entity.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
			color = source.resource.color.darkened(0.2) if source != null and source.resource != null else Color(0.5, 0.5, 0.5)
			extent = 2.0
		_entity_layer.draw_rect(Rect2(point - Vector2(extent, extent) * 0.5, Vector2(extent, extent)), color)
	_draw_view()


func _draw_view() -> void:
	if controller == null or controller.camera == null:
		return
	var camera := controller.camera
	var viewport_size := camera.get_viewport().get_visible_rect().size
	var corners: Array[Vector2] = [Vector2.ZERO, Vector2(viewport_size.x, 0), viewport_size, Vector2(0, viewport_size.y)]
	var points := PackedVector2Array()
	for corner in corners:
		var hit: Variant = RTSMath.ray_to_ground(camera, corner)
		if hit == null:
			return
		points.append(world_to_minimap(hit))
	points.append(points[0])
	_entity_layer.draw_polyline(points, Color(0.92, 0.92, 0.9, 0.9), 1.0)


func _gui_input(event: InputEvent) -> void:
	if RTSMatch.current == null:
		return
	var mouse := event as InputEventMouseButton
	if mouse != null:
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mouse.pressed
			if mouse.pressed:
				_focus(mouse.position)
			accept_event()
		elif mouse.button_index == MOUSE_BUTTON_RIGHT and mouse.pressed and controller != null:
			var units := controller.get_selected_units()
			controller.command_move(units, minimap_to_world(mouse.position), mouse.shift_pressed)
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_focus((event as InputEventMouseMotion).position)
		accept_event()


func _focus(point: Vector2) -> void:
	if camera_rig != null:
		camera_rig.focus(minimap_to_world(point.clamp(Vector2.ZERO, size)))
