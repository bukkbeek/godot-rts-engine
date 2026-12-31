class_name RTSSpatialGrid
extends RefCounted
## A uniform grid on the XZ plane for fast "what is near here" queries.
##
## Owned by [RTSMatch]. Units update their cell as they move, so finding the nearest
## enemy costs a few cells instead of scanning every entity.

var cell_size: float = 8.0
## Radius of the largest entity added so far. Add it to a [method query] radius to
## find entities by their edge instead of their center.
var max_entity_radius: float = 0.0
var _cells: Dictionary[Vector2i, Array] = {}
var _entity_cells: Dictionary[RTSEntity, Vector2i] = {}


func _init(size: float = 8.0) -> void:
	cell_size = size


func cell_of(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / cell_size), floori(position.z / cell_size))


## Inserts or moves [param entity] to the cell for its current position.
func update(entity: RTSEntity) -> void:
	var cell := cell_of(entity.global_position)
	if _entity_cells.has(entity):
		var old: Vector2i = _entity_cells[entity]
		if old == cell:
			return
		_cells[old].erase(entity)
	elif entity.data != null:
		max_entity_radius = maxf(max_entity_radius, entity.data.radius)
	if not _cells.has(cell):
		_cells[cell] = []
	_cells[cell].append(entity)
	_entity_cells[entity] = cell


func remove(entity: RTSEntity) -> void:
	if not _entity_cells.has(entity):
		return
	var cell: Vector2i = _entity_cells[entity]
	_cells[cell].erase(entity)
	_entity_cells.erase(entity)


## Entities whose centers are within [param radius] of [param position].
func query(position: Vector3, radius: float) -> Array[RTSEntity]:
	var result: Array[RTSEntity] = []
	var min_cell := cell_of(position - Vector3(radius, 0, radius))
	var max_cell := cell_of(position + Vector3(radius, 0, radius))
	var radius_sq := radius * radius
	for x in range(min_cell.x, max_cell.x + 1):
		for y in range(min_cell.y, max_cell.y + 1):
			var bucket: Array = _cells.get(Vector2i(x, y), [])
			for entity: RTSEntity in bucket:
				var offset := entity.global_position - position
				offset.y = 0.0
				if offset.length_squared() <= radius_sq:
					result.append(entity)
	return result


## Nearest entity within [param radius] for which [param filter] returns true.
func find_nearest(position: Vector3, radius: float, filter: Callable) -> RTSEntity:
	var best: RTSEntity = null
	var best_distance := INF
	for entity in query(position, radius):
		if not filter.call(entity):
			continue
		var distance := RTSMath.flat_distance(entity.global_position, position) - entity.data.radius
		if distance < best_distance:
			best_distance = distance
			best = entity
	return best


## Nearest enemy of [param entity] whose edge is within [param radius] meters.
## The hot path for auto-targeting, so it avoids callables and temporary arrays.
func find_nearest_enemy(entity: RTSEntity, radius: float, targets: int = 0) -> RTSEntity:
	var position := entity.global_position
	var own_radius := entity.data.radius
	var reach := radius + own_radius + max_entity_radius
	var min_cell := cell_of(position - Vector3(reach, 0, reach))
	var max_cell := cell_of(position + Vector3(reach, 0, reach))
	var player := entity.get_player()
	if player == null:
		return null
	var best: RTSEntity = null
	var best_distance := INF
	for x in range(min_cell.x, max_cell.x + 1):
		for y in range(min_cell.y, max_cell.y + 1):
			var bucket: Array = _cells.get(Vector2i(x, y), [])
			for other: RTSEntity in bucket:
				if other.player_id < 0 or other.player_id == entity.player_id or other.is_removed():
					continue
				var other_player := other.get_player()
				if other_player == null or not player.is_enemy(other_player):
					continue
				if targets != 0 and (other is RTSBuilding) != (targets == RTSWeaponData.Targets.BUILDINGS):
					continue
				var dx := other.global_position.x - position.x
				var dz := other.global_position.z - position.z
				var distance := sqrt(dx * dx + dz * dz) - own_radius - other.data.radius
				if distance <= radius and distance < best_distance:
					best_distance = distance
					best = other
	return best
