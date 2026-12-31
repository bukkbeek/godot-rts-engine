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
signal player_defeated(player: RTSPlayer)
## Emitted once when only allied players remain. [param winners] may be empty (draw).
signal match_ended(winners: Array[RTSPlayer])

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
## Add an [RTSAIController] for every computer player when the match starts.
@export var create_ai: bool = true
## Grid size for building placement (meters).
@export var placement_grid: float = 1.0
## Seconds between victory checks.
@export var victory_check_interval: float = 0.5

var players: Array[RTSPlayer] = []
var started: bool = false
var ended: bool = false
var winners: Array[RTSPlayer] = []
## Seconds since the match started (scaled by Engine.time_scale).
var elapsed: float = 0.0
## The map's fog of war, or null (set by [RTSFogOfWar]).
var fog: RTSFogOfWar
## Computer players' controllers, by player id.
var ai_controllers: Dictionary[int, RTSAIController] = {}
## A saved game to rebuild when the match starts (set by [method RTSSaveGame.load_match]).
var restore_state: Dictionary = {}
## Spatial index of all registered entities.
var grid := RTSSpatialGrid.new(8.0)

var _entities: Array[RTSEntity] = []
var _victory_timer: float = 0.0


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
	var saver: RTSSaveGame = null
	if not restore_state.is_empty():
		saver = RTSSaveGame.new()
		saver.apply(self, restore_state)
	elif spawn_starting_entities:
		_spawn_all_starting_entities()
	if create_ai:
		_create_ai_controllers()
	if saver != null:
		saver.apply_ai(self, restore_state)
	match_started.emit()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not started or ended:
		return
	elapsed += delta
	_victory_timer -= delta
	if _victory_timer <= 0.0:
		_victory_timer = victory_check_interval
		check_victory()


func _create_ai_controllers() -> void:
	for player in players:
		if player.is_computer() and not ai_controllers.has(player.player_id):
			var ai := RTSAIController.new()
			ai.player_id = player.player_id
			add_child(ai)


## Start position of [param player_id], or the origin.
func get_start_position(player_id: int) -> Vector3:
	if player_id >= 0 and player_id < start_points.size() and start_points[player_id] != null:
		return start_points[player_id].global_position
	return Vector3.ZERO


#region Victory

## Checks [member RTSMatchSettings.victory_conditions] for every player and ends the
## match when only allies remain. Called automatically; call it yourself after
## scripted changes if you need an immediate result.
func check_victory() -> void:
	if ended or settings == null:
		return
	if not settings.victory_conditions.is_empty():
		for player in players:
			if player.is_defeated or not player.has_owned_entities:
				continue
			for condition in settings.victory_conditions:
				if condition != null and condition.is_defeated(player, self):
					defeat_player(player)
					break
	var alive := get_alive_players()
	if alive.is_empty():
		end_match([])
		return
	for player in alive:
		for other in alive:
			if not player.is_ally(other):
				return
	if alive.size() < players.size():
		end_match(alive)


## Players who have not been defeated.
func get_alive_players() -> Array[RTSPlayer]:
	var result: Array[RTSPlayer] = []
	for player in players:
		if not player.is_defeated:
			result.append(player)
	return result


## Marks [param player] defeated (and removes their entities if the settings say so).
func defeat_player(player: RTSPlayer) -> void:
	if player == null or player.is_defeated:
		return
	player.is_defeated = true
	if ai_controllers.has(player.player_id):
		ai_controllers[player.player_id].set_active(false)
	if settings != null and settings.remove_defeated_entities:
		for entity in player.get_entities():
			if is_instance_valid(entity):
				entity.destroy()
	player.defeated.emit()
	player_defeated.emit(player)
	if started:
		check_victory.call_deferred()


## Ends the match. Usually called by [method check_victory].
func end_match(winning_players: Array[RTSPlayer]) -> void:
	if ended:
		return
	ended = true
	winners = winning_players
	for ai: RTSAIController in ai_controllers.values():
		ai.set_active(false)
	match_ended.emit(winners)

#endregion


#region Building placement

## Snaps a world point to the placement grid for [param data]'s footprint.
func snap_position(point: Vector3, data: RTSBuildingData) -> Vector3:
	return Vector3(_snap_axis(point.x, data.footprint.x), 0.0, _snap_axis(point.z, data.footprint.y))


func _snap_axis(value: float, cells: int) -> float:
	if cells % 2 == 1:
		return (floorf(value / placement_grid) + 0.5) * placement_grid
	return roundf(value / placement_grid) * placement_grid


## Returns "" if [param player_id] can place [param data] at [param position], else an
## error code: "not_owned", "locked", "building_cap", "cannot_afford" or "blocked".
func get_placement_error(player_id: int, data: RTSBuildingData, position: Vector3) -> String:
	var player := get_player(player_id)
	if player == null or data == null:
		return "not_owned"
	if not player.is_unlocked(data):
		return "locked"
	if not player.can_add_building():
		return "building_cap"
	if not player.can_afford(data.cost):
		return "cannot_afford"
	return get_space_error(data, position)


## Returns "" if the ground at [param position] is free for [param data], else "blocked".
## [param clearance] adds extra empty space around the building (the AI uses it to leave paths).
func get_space_error(data: RTSBuildingData, position: Vector3, clearance: float = 0.0) -> String:
	if absf(position.x) > map_half_size.x - data.radius or absf(position.z) > map_half_size.y - data.radius:
		return "blocked"
	for other in grid.query(position, data.radius + clearance + grid.max_entity_radius):
		if other is RTSUnit:
			continue
		if RTSMath.flat_distance(other.global_position, position) < other.data.radius + data.radius * 0.9 + clearance:
			return "blocked"
	return ""


## Spends the cost and spawns a foundation of [param data] for [param player_id].
## Returns null (and spends nothing) if [method get_placement_error] fails.
func place_building(player_id: int, data: RTSBuildingData, position: Vector3, yaw: float = 0.0) -> RTSBuilding:
	if get_placement_error(player_id, data, position) != "":
		return null
	get_player(player_id).spend(data.cost)
	return spawn_entity(data, player_id, position, yaw, null, false) as RTSBuilding

#endregion


## The id of the first human player (the one at the keyboard), or -1 when every
## player is a computer.
func get_local_player_id() -> int:
	for player in players:
		if player.is_human():
			return player.player_id
	return -1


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


## Moves [param entity] to another player (conversion, capture). Its orders and
## production queue are cancelled (refunding the old owner) and its garrison is let out.
func transfer_entity(entity: RTSEntity, new_player_id: int) -> void:
	if entity.player_id == new_player_id:
		return
	var production := entity.get_component(RTSProductionComponent) as RTSProductionComponent
	if production != null:
		production.cancel_all()
	if entity is RTSBuilding:
		(entity as RTSBuilding).ungarrison_all()
	elif entity is RTSUnit:
		var unit := entity as RTSUnit
		if unit.is_garrisoned():
			unit.garrisoned_in.ungarrison(unit)
		unit.stop()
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
## [param targets] limits the kind ([enum RTSWeaponData.Targets]).
func find_nearest_enemy(entity: RTSEntity, radius: float, targets: int = RTSWeaponData.Targets.ANY) -> RTSEntity:
	return grid.find_nearest_enemy(entity, radius, targets)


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
