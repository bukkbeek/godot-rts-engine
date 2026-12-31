class_name RTSFogOfWar
extends Node3D
## Fog of war for the local player and their allies.
##
## Add one to the map. Every [member update_interval] seconds it stamps the vision of
## each of the viewer's team's entities ([member RTSEntityData.vision_range]) into a
## small texture, remembers explored ground, hides enemy units that are out of sight
## and enemy buildings that were never seen, and draws the fog with a full-screen
## shader. The mode comes from [member RTSMatchSettings.fog_of_war].
## Query it from anywhere with [code]RTSMatch.current.fog[/code].

signal updated

## Whose view is shown. -1 = the match's first human player. With no human
## player (a bots-only match) everything is shown.
@export var viewer_player_id: int = -1
## Size of one fog cell in meters.
@export var cell_size: float = 1.0
## Seconds between vision updates.
@export var update_interval: float = 0.1
@export var unexplored_color: Color = Color(0.05, 0.055, 0.065, 0.94)
@export var explored_color: Color = Color(0.05, 0.055, 0.065, 0.55)

var enabled: bool = true
var grid_size: Vector2i
var origin: Vector2
var visible_image: Image
var explored_image: Image
var visible_texture: ImageTexture
var explored_texture: ImageTexture

var _rts: RTSMatch
var _timer: float = 0.0
var _brushes: Dictionary[int, Image] = {}
var _overlay: MeshInstance3D
var _material: ShaderMaterial
var _seen_buildings: Dictionary = {}


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_setup.call_deferred()


func _setup() -> void:
	_rts = RTSMatch.current
	if _rts == null:
		push_warning("RTSFogOfWar: no running match.")
		return
	_rts.fog = self
	if viewer_player_id < 0:
		viewer_player_id = _rts.get_local_player_id()
	var mode := _rts.settings.fog_of_war if _rts.settings != null else RTSMatchSettings.FogMode.NORMAL
	enabled = mode != RTSMatchSettings.FogMode.OFF and viewer_player_id >= 0
	origin = -_rts.map_half_size
	grid_size = Vector2i(ceili(_rts.map_half_size.x * 2.0 / cell_size), ceili(_rts.map_half_size.y * 2.0 / cell_size))
	visible_image = Image.create_empty(grid_size.x, grid_size.y, false, Image.FORMAT_RGBA8)
	explored_image = Image.create_empty(grid_size.x, grid_size.y, false, Image.FORMAT_RGBA8)
	if mode == RTSMatchSettings.FogMode.EXPLORED:
		explored_image.fill(Color.WHITE)
	visible_texture = ImageTexture.create_from_image(visible_image)
	explored_texture = ImageTexture.create_from_image(explored_image)
	if enabled:
		_build_overlay()
	_rts.entity_removed.connect(func(entity: RTSEntity) -> void: _seen_buildings.erase(entity))
	refresh()


func _build_overlay() -> void:
	_material = ShaderMaterial.new()
	_material.shader = load("res://addons/rts_engine/shaders/fog_of_war.gdshader")
	_material.set_shader_parameter(&"visible_texture", visible_texture)
	_material.set_shader_parameter(&"explored_texture", explored_texture)
	_material.set_shader_parameter(&"map_origin", origin)
	_material.set_shader_parameter(&"map_size", Vector2(grid_size) * cell_size)
	_material.set_shader_parameter(&"unexplored_color", unexplored_color)
	_material.set_shader_parameter(&"explored_color", explored_color)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_overlay = MeshInstance3D.new()
	_overlay.name = "FogOverlay"
	_overlay.mesh = quad
	_overlay.material_override = _material
	_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overlay.extra_cull_margin = 16384.0
	_overlay.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_overlay)


func _process(delta: float) -> void:
	if _rts == null or visible_image == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = update_interval
		refresh()


## Recomputes vision now. Called automatically every [member update_interval].
func refresh() -> void:
	if not enabled:
		_show_all()
		return
	var viewer := _rts.get_player(viewer_player_id)
	visible_image.fill(Color(0, 0, 0, 0))
	for entity in _rts.get_entities():
		if entity.player_id < 0 or entity.is_removed():
			continue
		var owner_player := entity.get_player()
		if viewer == null or owner_player == null or not viewer.is_ally(owner_player):
			continue
		_stamp(entity.global_position, viewer.get_stat(entity.data, &"vision_range"))
	explored_image.blend_rect(visible_image, Rect2i(Vector2i.ZERO, grid_size), Vector2i.ZERO)
	visible_texture.update(visible_image)
	explored_texture.update(explored_image)
	_update_entity_visibility(viewer)
	updated.emit()


func _stamp(position: Vector3, vision: float) -> void:
	var radius := maxi(1, ceili(vision / cell_size))
	var brush := _brush(radius)
	var cell := world_to_cell(position)
	visible_image.blend_rect(brush, Rect2i(Vector2i.ZERO, brush.get_size()), cell - Vector2i(radius, radius))


func _brush(radius: int) -> Image:
	if _brushes.has(radius):
		return _brushes[radius]
	var size := radius * 2 + 1
	var brush := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var offset := Vector2(x - radius, y - radius)
			if offset.length() <= radius + 0.25:
				brush.set_pixel(x, y, Color.WHITE)
	_brushes[radius] = brush
	return brush


func _update_entity_visibility(viewer: RTSPlayer) -> void:
	for entity in _rts.get_entities():
		if entity.is_removed() or (entity is RTSUnit and (entity as RTSUnit).garrisoned_in != null):
			continue
		var owner_player := entity.get_player()
		if owner_player != null and viewer != null and viewer.is_ally(owner_player):
			entity.visible = true
			continue
		var seen := is_visible_at(entity.global_position)
		if entity is RTSUnit:
			entity.visible = seen
		else:
			# Buildings and resources stay on the map once discovered.
			if seen:
				_seen_buildings[entity] = true
			entity.visible = seen or _seen_buildings.has(entity) or (entity.player_id < 0 and is_explored_at(entity.global_position))


func _show_all() -> void:
	for entity in _rts.get_entities():
		if not (entity is RTSUnit and (entity as RTSUnit).garrisoned_in != null):
			entity.visible = true


func world_to_cell(position: Vector3) -> Vector2i:
	return Vector2i(floori((position.x - origin.x) / cell_size), floori((position.z - origin.y) / cell_size))


func _in_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y


## True when the viewer's team sees [param position] right now.
func is_visible_at(position: Vector3) -> bool:
	if not enabled:
		return true
	var cell := world_to_cell(position)
	return _in_grid(cell) and visible_image.get_pixelv(cell).a > 0.5


## True when the viewer's team has ever seen [param position].
func is_explored_at(position: Vector3) -> bool:
	if not enabled:
		return true
	var cell := world_to_cell(position)
	return _in_grid(cell) and explored_image.get_pixelv(cell).a > 0.5


## True when [param entity] is currently shown to the viewer.
func is_entity_shown(entity: RTSEntity) -> bool:
	return not enabled or entity.visible
