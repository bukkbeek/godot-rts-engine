class_name RTSAIController
extends Node
## Plays one computer player. Created by [RTSMatch] for every computer slot.
##
## The controller owns shared state and helper actions. Decisions are made by
## modules ([RTSAIEconomy], [RTSAIBuilder], [RTSAIMilitary], [RTSAIScout] and any
## [member RTSAIProfile.custom_modules]) once every
## [member RTSAIDifficulty.think_interval] seconds. Bots are staggered so they never
## think on the same frame. Behaviour comes from [RTSAIProfile] (personality) and
## [RTSAIDifficulty] (skill); nothing about a specific faction is hardcoded.

## Emitted for every notable decision (for debugging and tests).
signal decided(message: String)

@export var player_id: int = 0
## Personality. Null = the slot's profile, a random faction profile, or defaults.
@export var profile: RTSAIProfile
## Skill. Null = the match settings' difficulty for the slot.
@export var difficulty: RTSAIDifficulty
## Print decisions to the output.
@export var debug: bool = false

var rts: RTSMatch
var player: RTSPlayer
## The base position (start point).
var home: Vector3
var active: bool = true
var rng := RandomNumberGenerator.new()

var modules: Array[RTSAIModule] = []
var economy: RTSAIEconomy
var builder: RTSAIBuilder
var military: RTSAIMilitary
var scout: RTSAIScout

## Unit that gathers and builds (the faction's first trainable gatherer).
var worker_data: RTSUnitData
## Units this faction can use as an army.
var military_data: Array[RTSUnitData] = []

## Refreshed every tick.
var workers: Array[RTSUnit] = []
var army: Array[RTSUnit] = []
var buildings: Array[RTSBuilding] = []

## Resources the builder is saving for. Military spending leaves these alone.
var reserved: Dictionary[StringName, int] = {}
## Enemy entities this bot has seen (RTSEntity -> last known Vector3 position).
## Untyped so entries can be checked safely after an entity is freed.
var known_enemies: Dictionary = {}
## How many of each enemy unit type are in [member known_enemies] (for picking counters).
var seen_enemy_units: Dictionary[RTSUnitData, int] = {}

var _timer: float = 0.0


func _ready() -> void:
	rts = get_parent() as RTSMatch
	if rts == null:
		rts = RTSMatch.current
	player = rts.get_player(player_id) if rts != null else null
	if player == null:
		push_error("RTSAIController: no player %d." % player_id)
		set_active(false)
		return
	name = "AI%d" % player_id
	rts.ai_controllers[player_id] = self
	rng.seed = hash(player_id) ^ Time.get_ticks_usec()
	_pick_settings()
	_find_roster()
	home = rts.get_start_position(player_id)
	rts.entity_removed.connect(func(entity: RTSEntity) -> void: known_enemies.erase(entity))
	if not is_equal_approx(difficulty.gather_multiplier, 1.0):
		var handicap := RTSStatModifier.new()
		handicap.stat = &"gather_rate"
		handicap.operation = RTSStatModifier.Operation.MULTIPLY
		handicap.value = difficulty.gather_multiplier
		player.add_modifier(handicap)
	economy = RTSAIEconomy.new()
	builder = RTSAIBuilder.new()
	military = RTSAIMilitary.new()
	scout = RTSAIScout.new()
	modules = [scout, economy, builder, military]
	for script in profile.custom_modules:
		var module := script.new() as RTSAIModule if script != null else null
		if module != null:
			modules.append(module)
	for module in modules:
		module.setup(self)
	# Stagger bots so they do not all think on the same frame.
	_timer = difficulty.think_interval * float(player_id + 1) / float(rts.players.size() + 1)
	log_decision("plays '%s' on %s" % [profile.display_name, difficulty.display_name])


func _pick_settings() -> void:
	if profile == null and player.slot != null:
		profile = player.slot.ai_profile
	if profile == null and player.faction != null and not player.faction.ai_profiles.is_empty():
		profile = player.faction.ai_profiles[rng.randi_range(0, player.faction.ai_profiles.size() - 1)]
	if profile == null:
		profile = RTSAIProfile.new()
	if difficulty == null:
		var level := player.slot.difficulty if player.slot != null else RTSPlayerSlot.Difficulty.NORMAL
		difficulty = rts.settings.get_ai_difficulty(level) if rts.settings != null else RTSAIDifficulty.new()


func _find_roster() -> void:
	if player.faction == null:
		return
	for unit in player.faction.units:
		if unit == null:
			continue
		if not unit.gatherable.is_empty():
			if worker_data == null and not get_producer_types(unit).is_empty():
				worker_data = unit
		elif not unit.weapons.is_empty():
			military_data.append(unit)


func set_active(value: bool) -> void:
	active = value
	set_process(value)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer += difficulty.think_interval
	if _timer < 0.0:
		_timer = difficulty.think_interval
	think(difficulty.think_interval)


## Runs one decision tick. Called automatically; tests call it directly.
func think(delta: float) -> void:
	if not active or player.is_defeated or rts.ended:
		return
	refresh()
	for module in modules:
		module.think(delta)


## Rebuilds the cached lists of workers, army and buildings.
func refresh() -> void:
	workers.clear()
	army.clear()
	buildings.clear()
	for entity in player.get_entities():
		if not is_instance_valid(entity) or entity.is_removed():
			continue
		if entity is RTSBuilding:
			buildings.append(entity)
		elif entity is RTSUnit:
			if (entity as RTSUnit).is_garrisoned():
				continue
			if entity.has_component(RTSGathererComponent):
				workers.append(entity)
			elif entity.has_component(RTSAttackComponent):
				army.append(entity)


func log_decision(message: String) -> void:
	if debug:
		print("[AI %d] %s" % [player_id, message])
	decided.emit(message)


#region Queries

## Entities of [param data] this player owns, including foundations and queued items.
func count_owned(data: RTSEntityData) -> int:
	var count := 0
	for entity in player.get_entities():
		if is_instance_valid(entity) and entity.data == data and not entity.is_removed():
			count += 1
	return count + count_queued(data)


## How many of [param item] are waiting in this player's production queues.
func count_queued(item: Resource) -> int:
	var count := 0
	for building in buildings:
		var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
		if production != null:
			count += production.get_queue().count(item)
	return count


## Population still free after living units and everything queued.
func get_population_room() -> int:
	var queued := 0
	for building in buildings:
		var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
		if production == null:
			continue
		for item in production.get_queue():
			if item is RTSUnitData:
				queued += (item as RTSUnitData).population_cost
	return mini(player.get_population_capacity(), player.unit_cap) - player.population_used - queued


## True when [param cost] is affordable without touching [member reserved].
func can_spend(cost: RTSCost) -> bool:
	if cost == null:
		return true
	for resource_id: StringName in cost.amounts:
		if player.get_resource(resource_id) - reserved.get(resource_id, 0) < cost.amounts[resource_id]:
			return false
	return true


## Saves resources for [param cost] so other spending waits.
func reserve(cost: RTSCost) -> void:
	reserved.clear()
	if cost != null:
		for resource_id: StringName in cost.amounts:
			reserved[resource_id] = cost.amounts[resource_id]


## Faction building types that can train or research [param item].
func get_producer_types(item: Resource) -> Array[RTSBuildingData]:
	var result: Array[RTSBuildingData] = []
	if player.faction == null:
		return result
	for building in player.faction.buildings:
		if building != null and makes(building, item):
			result.append(building)
	return result


## True when a building of type [param building] trains or researches [param item].
static func makes(building: RTSBuildingData, item: Resource) -> bool:
	if item is RTSUnitData:
		return building.trains.has(item)
	if item is RTSTechData:
		return building.researches.has(item)
	return false


## Unfinished buildings of [param data] (or any type when null).
func count_foundations(data: RTSBuildingData = null) -> int:
	var count := 0
	for building in buildings:
		if not building.is_constructed and (data == null or building.data == data):
			count += 1
	return count


## The cheapest faction building that matches [param filter] and is unlocked.
func cheapest_building(filter: Callable) -> RTSBuildingData:
	var best: RTSBuildingData = null
	var best_total := INF
	if player.faction == null:
		return null
	for building in player.faction.buildings:
		if building == null or not player.is_unlocked(building) or not filter.call(building):
			continue
		if worker_data != null and not worker_data.can_build(building):
			continue
		var total := 0.0
		for amount: int in building.cost.amounts.values():
			total += amount
		if total < best_total:
			best_total = total
			best = building
	return best


## Alive enemy players.
func get_enemies() -> Array[RTSPlayer]:
	var result: Array[RTSPlayer] = []
	for other in rts.players:
		if not other.is_defeated and player.is_enemy(other):
			result.append(other)
	return result


## Total resources in the bank.
func get_bank() -> int:
	var total := 0
	for amount: int in player.get_resources().values():
		total += amount
	return total

#endregion


#region Actions

## Queues [param item] (unit or tech) at the least busy building that can take it.
func train(item: Resource) -> bool:
	var best: RTSProductionComponent = null
	for building in buildings:
		var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
		if production == null or production.get_queue_error(item) != "":
			continue
		if best == null or production.get_queue().size() < best.get_queue().size():
			best = production
	if best == null:
		return false
	if best.enqueue(item):
		log_decision("queued %s" % item.get(&"id"))
		return true
	return false


## Finds a free spot for [param data] between [param min_distance] and
## [param max_distance] meters from [param anchor]. Returns null if none.
func find_build_spot(data: RTSBuildingData, anchor: Vector3, min_distance: float = 0.0, max_distance: float = 30.0) -> Variant:
	var clearance := 1.2 if data.blocks_navigation else 0.3
	var start_angle := rng.randf() * TAU
	var radius := maxf(min_distance, 0.0)
	while radius <= max_distance:
		var steps := maxi(6, int(TAU * maxf(radius, 1.0) / 2.5))
		for i in steps:
			var angle := start_angle + TAU * i / steps
			var point := rts.snap_position(anchor + Vector3(cos(angle), 0.0, sin(angle)) * radius, data)
			if rts.get_space_error(data, point, clearance) == "" and not _near_resource(point, data.radius + 2.0):
				return point
		radius += 2.0
	return null


func _near_resource(point: Vector3, distance: float) -> bool:
	for other in rts.grid.query(point, distance + 3.0):
		if other.player_id == -1 and other.has_component(RTSResourceSourceComponent) \
				and RTSMath.flat_distance(other.global_position, point) < distance + other.data.radius:
			return true
	return false


## Places [param data] near [param anchor] and sends builders. Returns the foundation or null.
func build(data: RTSBuildingData, anchor: Vector3, min_distance: float = 0.0, max_distance: float = 30.0, builder_count: int = -1) -> RTSBuilding:
	if rts.get_placement_error(player_id, data, anchor) not in ["", "blocked"]:
		return null
	var spot: Variant = find_build_spot(data, anchor, min_distance, max_distance)
	if spot == null:
		return null
	var building := rts.place_building(player_id, data, spot, rng.randi_range(0, 3) * PI * 0.5)
	if building == null:
		return null
	buildings.append(building)
	send_builders(building, profile.builders_per_building if builder_count < 0 else builder_count)
	log_decision("placed %s" % data.id)
	return building


## Sends up to [param count] workers to construct or repair [param building].
func send_builders(building: RTSBuilding, count: int) -> int:
	var sent := 0
	for i in count:
		var unit := pick_worker(building.global_position, building)
		if unit == null:
			break
		unit.issue(RTSOrder.build(building))
		sent += 1
	return sent


## The best worker to pull for a job near [param position]: idle ones first,
## then the nearest one that is not already building.
func pick_worker(position: Vector3, for_building: RTSBuilding = null) -> RTSUnit:
	var best: RTSUnit = null
	var best_score := INF
	for unit in workers:
		var unit_builder := unit.get_component(RTSBuilderComponent) as RTSBuilderComponent
		if unit_builder == null:
			continue
		if for_building != null and not unit_builder.can_build(for_building):
			continue
		if unit_builder.get_target() != null:
			continue
		if scout.scout_unit == unit:
			continue
		var score := RTSMath.flat_distance(unit.global_position, position)
		if not unit.is_idle():
			score += 25.0
		if score < best_score:
			best_score = score
			best = unit
	return best


## Orders [param units] to attack-move (or move) to [param point] in formation.
func command_group(units: Array[RTSUnit], point: Vector3, attack: bool = true) -> void:
	if units.is_empty():
		return
	var center := Vector3.ZERO
	for unit in units:
		center += unit.global_position
	center /= units.size()
	var offsets := RTSMath.formation_offsets(units.size(), 1.4, point - center)
	for i in units.size():
		var destination := point + offsets[i]
		units[i].issue(RTSOrder.attack_move(destination) if attack else RTSOrder.move(destination))

#endregion
