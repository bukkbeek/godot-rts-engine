class_name RTSPlayer
extends Node
## Runtime state of one player in a match: resources, population, caps and techs.
##
## Created by [RTSMatch] from an [RTSPlayerSlot]; you normally get it with
## [method RTSMatch.get_player] or [method RTSEntity.get_player].

signal resources_changed(resource_id: StringName, amount: int)
signal population_changed(used: int, capacity: int)
signal entity_counts_changed(unit_count: int, building_count: int)
signal tech_researched(tech: RTSTechData)
## Emitted once when this player loses (see [RTSVictoryCondition]).
signal defeated

## Index of this player in the match (0-3).
var player_id: int = 0
var slot: RTSPlayerSlot
var faction: RTSFactionData
var color: Color = Color.WHITE
var team: int = 0

## Maximum population (from [RTSCapRule]).
var unit_cap: int = 0
## Maximum number of buildings (from [RTSCapRule]).
var building_cap: int = 0

var unit_count: int = 0
var building_count: int = 0
## Population used by living units.
var population_used: int = 0
## Population reserved by units currently being trained.
var population_reserved: int = 0
## Population capacity granted by completed buildings (before the cap).
var population_provided: int = 0
## True once this player has lost.
var is_defeated: bool = false
## True once this player has owned at least one entity. Players who never owned
## anything are not checked for defeat (handy for tests and scripted scenes).
var has_owned_entities: bool = false

var _resources: Dictionary[StringName, int] = {}
var _researched: Dictionary[StringName, RTSTechData] = {}
var _techs_in_progress: Dictionary[StringName, bool] = {}
var _modifiers: Array[RTSStatModifier] = []
var _stat_cache: Dictionary = {}
var _entities: Array[RTSEntity] = []


## Sets the player up from a slot. Called by [RTSMatch].
func setup(id: int, player_slot: RTSPlayerSlot, settings: RTSMatchSettings) -> void:
	player_id = id
	slot = player_slot
	faction = player_slot.faction
	team = player_slot.team
	name = "Player%d" % id
	if settings.palette != null:
		color = settings.palette.get_color(player_slot.color_index)
	var player_count := settings.players.size()
	if settings.cap_rule != null:
		unit_cap = settings.cap_rule.get_unit_cap(player_count)
		building_cap = settings.cap_rule.get_building_cap(player_count)
	for res in settings.resource_types:
		if res != null:
			_resources[res.id] = res.starting_amount
	_modifiers.clear()
	if faction != null:
		_modifiers.append_array(faction.bonuses)
	_stat_cache.clear()


#region Resources

func get_resource(resource_id: StringName) -> int:
	return _resources.get(resource_id, 0)


## All resource amounts (a copy).
func get_resources() -> Dictionary[StringName, int]:
	return _resources.duplicate()


func add_resource(resource_id: StringName, amount: int) -> void:
	if amount == 0:
		return
	_resources[resource_id] = maxi(get_resource(resource_id) + amount, 0)
	resources_changed.emit(resource_id, _resources[resource_id])


func can_afford(cost: RTSCost) -> bool:
	if cost == null:
		return true
	for resource_id: StringName in cost.amounts:
		if get_resource(resource_id) < cost.amounts[resource_id]:
			return false
	return true


## Pays [param cost]. Returns false and changes nothing if the player cannot afford it.
func spend(cost: RTSCost) -> bool:
	if not can_afford(cost):
		return false
	if cost == null:
		return true
	for resource_id: StringName in cost.amounts:
		add_resource(resource_id, -cost.amounts[resource_id])
	return true


## Gives back [param fraction] of [param cost] (1.0 = full refund).
func refund(cost: RTSCost, fraction: float = 1.0) -> void:
	if cost == null:
		return
	for resource_id: StringName in cost.amounts:
		add_resource(resource_id, roundi(cost.amounts[resource_id] * fraction))

#endregion


#region Population and caps

## Population capacity: provided by buildings, limited by the cap.
func get_population_capacity() -> int:
	return mini(population_provided, unit_cap)


## True when there is room to train [param unit].
func has_population_for(unit: RTSUnitData) -> bool:
	var needed := unit.population_cost if unit != null else 0
	return population_used + population_reserved + needed <= get_population_capacity()


## True while the building cap is not reached.
func can_add_building() -> bool:
	return building_count < building_cap


## Reserves population for a unit that started training.
func reserve_population(amount: int) -> void:
	population_reserved += amount
	_emit_population()


func release_population(amount: int) -> void:
	population_reserved = maxi(population_reserved - amount, 0)
	_emit_population()


## Adds (or removes, if negative) population capacity. Called by buildings.
func add_population_capacity(amount: int) -> void:
	population_provided = maxi(population_provided + amount, 0)
	_emit_population()


func _emit_population() -> void:
	population_changed.emit(population_used + population_reserved, get_population_capacity())

#endregion


#region Entities

## Entities owned by this player (a copy).
func get_entities() -> Array[RTSEntity]:
	return _entities.duplicate()


## Called by [RTSMatch] when an entity joins this player.
func track_entity(entity: RTSEntity) -> void:
	if _entities.has(entity):
		return
	_entities.append(entity)
	has_owned_entities = true
	if entity.data is RTSUnitData:
		unit_count += 1
		population_used += (entity.data as RTSUnitData).population_cost
		_emit_population()
	elif entity.data is RTSBuildingData:
		building_count += 1
		var building := entity as RTSBuilding
		if building != null and building.is_constructed:
			add_population_capacity((entity.data as RTSBuildingData).population_provided)
	entity_counts_changed.emit(unit_count, building_count)


## Called by [RTSMatch] when an entity leaves this player.
func untrack_entity(entity: RTSEntity) -> void:
	if not _entities.has(entity):
		return
	_entities.erase(entity)
	if entity.data is RTSUnitData:
		unit_count -= 1
		population_used -= (entity.data as RTSUnitData).population_cost
		_emit_population()
	elif entity.data is RTSBuildingData:
		building_count -= 1
		var building := entity as RTSBuilding
		if building != null and building.is_constructed:
			add_population_capacity(-(entity.data as RTSBuildingData).population_provided)
	entity_counts_changed.emit(unit_count, building_count)

#endregion


#region Techs and stats

func has_tech(tech: RTSTechData) -> bool:
	return tech != null and _researched.has(tech.id)


func has_tech_id(tech_id: StringName) -> bool:
	return _researched.has(tech_id)


## Ids of all researched techs.
func get_researched_tech_ids() -> Array[StringName]:
	return _researched.keys()


## True while [param tech] is queued or being researched somewhere.
func is_tech_in_progress(tech: RTSTechData) -> bool:
	return tech != null and _techs_in_progress.has(tech.id)


func set_tech_in_progress(tech: RTSTechData, in_progress: bool) -> void:
	if in_progress:
		_techs_in_progress[tech.id] = true
	else:
		_techs_in_progress.erase(tech.id)


## Adds a permanent stat modifier (bonus, handicap, scripted event).
func add_modifier(modifier: RTSStatModifier) -> void:
	if modifier == null:
		return
	_modifiers.append(modifier)
	_stat_cache.clear()


## Marks [param tech] researched and applies its modifiers.
func add_tech(tech: RTSTechData) -> void:
	if tech == null or has_tech(tech):
		return
	_researched[tech.id] = tech
	_techs_in_progress.erase(tech.id)
	_modifiers.append_array(tech.modifiers)
	_stat_cache.clear()
	tech_researched.emit(tech)


## True when all techs in [param required] are researched.
func has_required_techs(required: Array[RTSTechData]) -> bool:
	for tech in required:
		if not has_tech(tech):
			return false
	return true


## True when this player's faction has [param data] and its required techs are researched.
func is_unlocked(data: RTSEntityData) -> bool:
	if data == null:
		return false
	if faction != null and not faction.has_entity(data):
		return false
	return has_required_techs(data.required_techs)


## True when [param tech] belongs to the faction, is not researched or in progress,
## and its prerequisites are met.
func can_research(tech: RTSTechData) -> bool:
	if tech == null or has_tech(tech) or is_tech_in_progress(tech):
		return false
	if faction != null and not faction.techs.has(tech):
		return false
	return has_required_techs(tech.required_techs)


## Returns [param stat] of [param data] after faction bonuses and researched techs.
## Example: [code]player.get_stat(villager_data, &"gather_rate")[/code].
func get_stat(data: RTSEntityData, stat: StringName) -> float:
	if data == null:
		return 0.0
	# Cache by data object, then stat name: no string building on the hot path.
	var per_data: Dictionary = _stat_cache.get(data, {})
	if per_data.has(stat):
		return per_data[stat]
	var base: Variant = data.get(stat)
	var value: float = float(base) if base != null else 0.0
	var multiplier := 1.0
	var set_value: Variant = null
	for modifier in _modifiers:
		if modifier == null or modifier.stat != stat or not modifier.applies_to(data):
			continue
		match modifier.operation:
			RTSStatModifier.Operation.ADD:
				value += modifier.value
			RTSStatModifier.Operation.MULTIPLY:
				multiplier *= modifier.value
			RTSStatModifier.Operation.SET:
				set_value = modifier.value
	value = float(set_value) if set_value != null else value * multiplier
	per_data[stat] = value
	_stat_cache[data] = per_data
	return value

#endregion


func is_human() -> bool:
	return slot != null and slot.controller == RTSPlayerSlot.Controller.HUMAN


func is_computer() -> bool:
	return slot != null and slot.controller == RTSPlayerSlot.Controller.COMPUTER


func get_display_name() -> String:
	return slot.display_name if slot != null else name


## Gives up the match.
func resign() -> void:
	if RTSMatch.current != null:
		RTSMatch.current.defeat_player(self)


## True when [param other] is this player or on the same non-zero team.
func is_ally(other: RTSPlayer) -> bool:
	if other == null:
		return false
	if other == self:
		return true
	return team != 0 and team == other.team


func is_enemy(other: RTSPlayer) -> bool:
	return other != null and not is_ally(other)
