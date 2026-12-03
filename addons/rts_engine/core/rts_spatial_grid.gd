class_name RTSSpatialGrid
extends RefCounted
## A uniform grid on the XZ plane for fast "what is near here" queries.
##
## Owned by [RTSMatch]. Units update their cell as they move, so finding the nearest
## enemy costs a few cells instead of scanning every entity.

var cell_size: float = 8.0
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
