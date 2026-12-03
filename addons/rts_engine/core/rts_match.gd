class_name RTSMatch
extends Node
## The root of a running match. Add one to your map scene and assign [member settings].
##
## It creates an [RTSPlayer] per [RTSPlayerSlot], keeps a registry of all
## [RTSEntity] nodes, and spawns each faction's starting entities at [member start_points].
## Only one match runs at a time; reach it from anywhere with [member current].

signal match_started
signal entity_added(entity: RTSEntity)
signal entity_removed(entity: RTSEntity)

## The running match, or null.
static var current: RTSMatch

@export var settings: RTSMatchSettings
## One start position per player, in slot order.
@export var start_points: Array[Node3D] = []
## Where spawned entities are added. Defaults to this node's parent.
@export var entities_root: Node3D
## Spawn each faction's [member RTSFactionData.starting_entities] when the match starts.
@export var spawn_starting_entities: bool = true
## Half the playable size in meters (x, z), centered on the origin. Used for
## placement checks, the camera and the minimap.
@export var map_half_size: Vector2 = Vector2(60, 60)

var players: Array[RTSPlayer] = []
var started: bool = false
## Spatial index of all registered entities.
var grid := RTSSpatialGrid.new(8.0)

var _entities: Array[RTSEntity] = []


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		return
	current = self
	if players.is_empty():
		_create_players()


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_start.call_deferred()


func _create_players() -> void:
	if settings == null:
		push_error("RTSMatch has no settings.")
		return
	for error in settings.get_validation_errors():
		push_warning("RTSMatchSettings: " + error)
	for i in settings.players.size():
		var slot := settings.players[i]
		if slot == null:
			continue
		var player := RTSPlayer.new()
		player.setup(i, slot, settings)
		add_child(player)
		players.append(player)


func _start() -> void:
	if started:
		return
	started = true
	if spawn_starting_entities:
		_spawn_all_starting_entities()
	match_started.emit()


## Returns the player with [param player_id], or null (e.g. -1 = neutral).
func get_player(player_id: int) -> RTSPlayer:
	if player_id < 0 or player_id >= players.size():
		return null
	return players[player_id]


## All registered entities, optionally only those of [param player_id].
func get_entities(player_id: int = -2) -> Array[RTSEntity]:
	if player_id == -2:
		return _entities.duplicate()
	var result: Array[RTSEntity] = []
	for entity in _entities:
		if entity.player_id == player_id:
			result.append(entity)
	return result


## Called by [RTSEntity] when it enters the game.
func register_entity(entity: RTSEntity) -> void:
	if _entities.has(entity):
		return
	_entities.append(entity)
	grid.update(entity)
	var player := get_player(entity.player_id)
	if player != null:
		player.track_entity(entity)
	entity_added.emit(entity)


## Called by [RTSEntity] when it leaves the game.
func unregister_entity(entity: RTSEntity) -> void:
	if not _entities.has(entity):
		return
	_entities.erase(entity)
	grid.remove(entity)
	var player := get_player(entity.player_id)
	if player != null:
		player.untrack_entity(entity)
	entity_removed.emit(entity)


## Moves [param entity] to another player (conversion, capture).
func transfer_entity(entity: RTSEntity, new_player_id: int) -> void:
	var old_player := get_player(entity.player_id)
	if old_player != null:
		old_player.untrack_entity(entity)
	entity.player_id = new_player_id
	var new_player := get_player(new_player_id)
	if new_player != null:
		new_player.track_entity(entity)
	entity.owner_changed.emit()


## Instances [param data]'s scene for [param player_id] at [param position].
## Does not check costs or caps; production and placement do that.
## Set [param constructed] to false to place a building as a foundation.
func spawn_entity(data: RTSEntityData, player_id: int, position: Vector3, yaw: float = 0.0, parent: Node = null, constructed: bool = true) -> RTSEntity:
	if data == null or data.scene == null:
		push_error("RTSMatch.spawn_entity: data or scene is missing.")
		return null
	var node := data.scene.instantiate()
	var entity := node as RTSEntity
	if entity == null:
		push_error("RTSMatch.spawn_entity: scene of '%s' is not an RTSEntity." % data.id)
		node.free()
		return null
	entity.data = data
	entity.player_id = player_id
	if entity is RTSBuilding:
		(entity as RTSBuilding).is_constructed = constructed
	entity.position = position
	entity.rotation.y = yaw
	var target := parent if parent != null else _get_entities_root()
	target.add_child(entity)
	return entity


#region Queries

## Nearest enemy of [param entity] within [param radius] meters (edge distance).
func find_nearest_enemy(entity: RTSEntity, radius: float) -> RTSEntity:
	return grid.find_nearest(entity.global_position, radius + 6.0, func(other: RTSEntity) -> bool:
		return entity.is_enemy_of(other) and not other.is_removed() \
			and RTSMath.edge_distance(entity, other) <= radius)


## Nearest completed building of [param player_id] that accepts [param resource_id].
func find_nearest_drop_off(player_id: int, resource_id: StringName, position: Vector3) -> RTSBuilding:
	var best: RTSBuilding = null
	var best_distance := INF
	var player := get_player(player_id)
	for entity in _entities:
		var building := entity as RTSBuilding
		if building == null or not building.is_constructed or building.is_removed():
			continue
		if building.player_id != player_id and (player == null or not player.is_ally(building.get_player())):
			continue
		var accepts := false
		for res in building.get_building_data().drop_off_for:
			if res != null and res.id == resource_id:
				accepts = true
				break
		if not accepts:
			continue
		var distance := RTSMath.flat_distance(building.global_position, position)
		if distance < best_distance:
			best_distance = distance
			best = building
	return best


## Nearest resource source of [param resource_id] within [param radius] that
## [param player_id] may gather from.
func find_nearest_source(resource_id: StringName, position: Vector3, radius: float, player_id: int) -> RTSEntity:
	var player := get_player(player_id)
	return grid.find_nearest(position, radius, func(other: RTSEntity) -> bool:
		var source := other.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
		return source != null and source.resource_id() == resource_id and source.can_be_gathered_by(player))

#endregion


func _get_entities_root() -> Node:
	if entities_root != null:
		return entities_root
	return get_parent() if get_parent() != null else self


func _spawn_all_starting_entities() -> void:
	var center := Vector3.ZERO
	for point in start_points:
		if point != null:
			center += point.global_position
	if not start_points.is_empty():
		center /= start_points.size()
	for player in players:
		if player.player_id >= start_points.size() or start_points[player.player_id] == null:
			push_warning("RTSMatch: no start point for player %d." % player.player_id)
			continue
		_spawn_starting_entities(player, start_points[player.player_id].global_position, center)


func _spawn_starting_entities(player: RTSPlayer, origin: Vector3, center: Vector3) -> void:
	if player.faction == null:
		return
	var forward := center - origin
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	var right := forward.cross(Vector3.UP).normalized()
	var yaw := atan2(forward.x, forward.z)
	var building_offset := 0.0
	var front_distance := 2.0
	var units: Array[RTSEntityData] = []
	for data in player.faction.starting_entities:
		if data is RTSBuildingData:
			spawn_entity(data, player.player_id, origin + right * building_offset, yaw)
			building_offset += data.radius * 2.0 + 2.0
			front_distance = maxf(front_distance, data.radius + 2.0)
		elif data != null:
			units.append(data)
	var spacing := 1.5
	for i in units.size():
		var side := (i - (units.size() - 1) * 0.5) * spacing
		spawn_entity(units[i], player.player_id, origin + forward * front_distance + right * side, yaw)
