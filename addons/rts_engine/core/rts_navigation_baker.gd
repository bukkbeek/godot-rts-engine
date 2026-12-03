class_name RTSNavigationBaker
extends NavigationRegion3D
## A navigation region that rebakes itself when buildings or resource nodes appear
## or disappear, so units path around them. Bakes run on a background thread.
##
## Put the ground (with a StaticBody3D) and the match's entities root under the
## source group [member source_group]; obstacles come from each blocking entity's
## NavigationObstacle3D.

## Seconds to wait after a change before rebaking (changes are batched).
@export var rebake_delay: float = 0.4
@export var source_group: StringName = &"rts_navigation_source"

var _pending: bool = false
var _timer: float = 0.0


func _ready() -> void:
	if navigation_mesh == null:
		navigation_mesh = create_default_navigation_mesh(source_group)
	bake_finished.connect(_on_bake_finished)
	_connect_match.call_deferred()


## A navigation mesh set up for RTS maps: flat ground, small agents, static colliders.
static func create_default_navigation_mesh(group: StringName) -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	mesh.geometry_source_group_name = group
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.5
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.5
	return mesh


func _connect_match() -> void:
	if RTSMatch.current == null:
		return
	RTSMatch.current.entity_added.connect(_on_entity_changed)
	RTSMatch.current.entity_removed.connect(_on_entity_changed)
	request_rebake()


## Schedules a rebake (batched).
func request_rebake() -> void:
	_pending = true
	_timer = rebake_delay


func _process(delta: float) -> void:
	if not _pending:
		return
	_timer -= delta
	if _timer <= 0.0 and not is_baking():
		_pending = false
		bake_navigation_mesh(true)


func _on_entity_changed(entity: RTSEntity) -> void:
	if entity.data != null and entity.data.blocks_navigation:
		request_rebake()


func _on_bake_finished() -> void:
	pass
