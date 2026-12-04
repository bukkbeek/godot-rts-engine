class_name RTSAIBuilder
extends RTSAIModule
## Follows the opening build order, then keeps the base growing.
##
## Every tick it: staffs unfinished buildings, keeps population room with houses,
## works on the next build-order step (saving resources for it), adds drop-offs
## near busy resources, farms when natural food runs out, extra production
## buildings when resources pile up, and research.

## Index of the next unfinished step in [member RTSAIProfile.build_order].
var step_index: int = 0
var _skipped: Dictionary[int, bool] = {}


func think(_delta: float) -> void:
	ai.reserved.clear()
	_staff_foundations()
	if _housing():
		return
	if not is_build_order_done():
		_build_order()
	_drop_offs()
	_farms()
	if is_build_order_done():
		_expand()
		_stone_projects()
	_research()


func is_build_order_done() -> bool:
	return step_index >= ai.profile.build_order.size()


func _staff_foundations() -> void:
	var under_attack := ai.military.threat != null
	for building in ai.buildings:
		var health := building.get_component(RTSHealthComponent) as RTSHealthComponent
		var needs_work := not building.is_constructed
		if not needs_work and not under_attack and health != null and health.get_ratio() < 0.6:
			needs_work = true
		if not needs_work or _builders_on(building) > 0:
			continue
		var wanted := ai.profile.builders_per_building if not building.is_constructed else 1
		ai.send_builders(building, wanted)


func _builders_on(building: RTSBuilding) -> int:
	var count := 0
	for unit in ai.workers:
		var unit_builder := unit.get_component(RTSBuilderComponent) as RTSBuilderComponent
		if unit_builder != null and unit_builder.get_target() == building:
			count += 1
	return count


## Builds a house when population room is low. Returns true when saving for one.
func _housing() -> bool:
	var player := ai.player
	var provided := player.population_provided
	var pending := 0
	for building in ai.buildings:
		if not building.is_constructed:
			pending += building.get_building_data().population_provided
	if provided + pending >= player.unit_cap:
		return false
	var room := mini(provided + pending, player.unit_cap) - player.population_used - _queued_population()
	if room > ai.profile.housing_margin or pending > 0:
		return false
	var house := ai.cheapest_building(func(b: RTSBuildingData) -> bool:
		return b.population_provided > 0)
	if house == null:
		return false
	if player.can_afford(house.cost):
		ai.build(house, ai.home, 8.0, 26.0)
		return false
	ai.reserve(house.cost)
	return true


func _queued_population() -> int:
	return mini(ai.player.get_population_capacity(), ai.player.unit_cap) - ai.player.population_used - ai.get_population_room()


func _build_order() -> void:
	var steps := ai.profile.build_order
	while step_index < steps.size():
		var step := steps[step_index]
		if step == null or _skipped.has(step_index) or _is_step_done(step):
			step_index += 1
			continue
		if not _is_step_possible(step):
			ai.log_decision("skipped build step %s" % step.get_item_id())
			_skipped[step_index] = true
			step_index += 1
			continue
		break
	if is_build_order_done():
		ai.log_decision("build order done")
		return
	var current := steps[step_index]
	if ai.workers.size() < current.min_workers:
		return
	_work_on(current.item)


func _is_step_done(step: RTSAIBuildStep) -> bool:
	if step.item is RTSTechData:
		return ai.player.has_tech(step.item) or ai.player.is_tech_in_progress(step.item)
	return ai.count_owned(step.item) >= step.count


func _is_step_possible(step: RTSAIBuildStep) -> bool:
	var faction := ai.player.faction
	if faction == null:
		return false
	if step.item is RTSTechData:
		return faction.techs.has(step.item) and not ai.get_producer_types(step.item).is_empty()
	if step.item is RTSBuildingData:
		return faction.buildings.has(step.item)
	if step.item is RTSUnitData:
		return faction.units.has(step.item) and not ai.get_producer_types(step.item).is_empty()
	return false


## Does whatever is needed next to get [param item]: builds it, trains it,
## researches it, or first builds the building that makes it.
func _work_on(item: Resource) -> void:
	var player := ai.player
	if item is RTSBuildingData:
		var data := item as RTSBuildingData
		if not player.is_unlocked(data):
			_unlock(data.required_techs)
			return
		if player.can_afford(data.cost):
			_place(data)
		else:
			ai.reserve(data.cost)
		return
	var tech := item as RTSTechData
	if tech != null and not player.has_required_techs(tech.required_techs):
		_unlock(tech.required_techs)
		return
	var unit := item as RTSUnitData
	if unit != null and not player.is_unlocked(unit):
		_unlock(unit.required_techs)
		return
	if not _has_producer(item):
		_build_producer_for(item)
		return
	if not player.can_afford(item.get(&"cost")):
		ai.reserve(item.get(&"cost"))
		return
	ai.train(item)


func _unlock(techs: Array[RTSTechData]) -> void:
	for tech in techs:
		if not ai.player.has_tech(tech) and not ai.player.is_tech_in_progress(tech):
			_work_on(tech)
			return


func _has_producer(item: Resource) -> bool:
	for building in ai.buildings:
		if RTSAIController.makes(building.get_building_data(), item):
			return true
	return false


func _build_producer_for(item: Resource) -> void:
	var types := ai.get_producer_types(item)
	if types.is_empty():
		return
	var data := types[0]
	if ai.player.can_afford(data.cost):
		_place(data)
	else:
		ai.reserve(data.cost)


## Places [param data] in a sensible spot for its kind.
func _place(data: RTSBuildingData) -> RTSBuilding:
	if not data.drop_off_for.is_empty() and data.trains.is_empty():
		var spot := _busiest_resource_spot(data)
		if spot != null:
			return ai.build(data, spot, 2.0, 10.0)
	return ai.build(data, ai.home, 7.0, 28.0)


## Center of the sources being worked for a resource [param data] accepts, or null.
func _busiest_resource_spot(data: RTSBuildingData) -> Variant:
	var best: Variant = null
	var best_count := 0
	for res in data.drop_off_for:
		var total := Vector3.ZERO
		var count := 0
		for unit in ai.workers:
			var gatherer := unit.get_component(RTSGathererComponent) as RTSGathererComponent
			var source := gatherer.get_source()
			if source != null and gatherer.get_work_resource() == res.id:
				total += source.global_position
				count += 1
		if count > best_count:
			best_count = count
			best = total / count
	return best


## Adds a drop-off near any resource whose workers walk too far.
func _drop_offs() -> void:
	if ai.count_foundations() > 1:
		return
	var groups: Dictionary[StringName, Array] = {}
	for unit in ai.workers:
		var gatherer := unit.get_component(RTSGathererComponent) as RTSGathererComponent
		var source := gatherer.get_source()
		if source != null and not (source is RTSBuilding):
			var resource_id := gatherer.get_work_resource()
			if not groups.has(resource_id):
				groups[resource_id] = []
			groups[resource_id].append(source.global_position)
	for resource_id: StringName in groups:
		var positions: Array = groups[resource_id]
		if positions.size() < 3:
			continue
		var center := Vector3.ZERO
		for position: Vector3 in positions:
			center += position
		center /= positions.size()
		var drop_off := ai.rts.find_nearest_drop_off(ai.player_id, resource_id, center)
		if drop_off != null and RTSMath.flat_distance(drop_off.global_position, center) <= ai.profile.drop_off_distance:
			continue
		var data := ai.cheapest_building(func(b: RTSBuildingData) -> bool:
			for res in b.drop_off_for:
				if res != null and res.id == resource_id:
					return true
			return false)
		if data == null or _has_pending(data):
			continue
		if ai.can_spend(data.cost):
			ai.build(data, center, 2.0, 10.0, 1)
		return


func _has_pending(data: RTSBuildingData) -> bool:
	return ai.count_foundations(data) > 0


## Builds farms when natural food near the base cannot employ the food workers.
func _farms() -> void:
	var farm := ai.profile.farm_building
	if farm == null or not ai.player.is_unlocked(farm):
		return
	var resource_id := ai.profile.farm_resource
	var wanted := ceili(ai.economy.desired.get(resource_id, 0.0))
	var working := ai.economy.assigned.get(resource_id, 0)
	if working >= wanted or ai.economy.get_source_room(resource_id) > 0:
		return
	if ai.count_foundations(farm) > 0 or not ai.can_spend(farm.cost):
		return
	var drop_off := ai.rts.find_nearest_drop_off(ai.player_id, resource_id, ai.home)
	var anchor := drop_off.global_position if drop_off != null else ai.home
	ai.build(farm, anchor, 4.0, 18.0, 1)


## Adds production buildings once the build order is done.
func _expand() -> void:
	if ai.count_foundations() > 1:
		return
	# At least one of each building that trains the army, more when rich.
	# Siege workshops come later: one, once the army is big enough.
	var producers: Array[RTSBuildingData] = []
	var siege_only: Array[RTSBuildingData] = []
	var army_types := ai.profile.army_units if not ai.profile.army_units.is_empty() else ai.military_data
	for unit in army_types:
		if unit == null:
			continue
		for data in ai.get_producer_types(unit):
			if not producers.has(data):
				producers.append(data)
				if RTSAIMilitary.is_siege(unit):
					siege_only.append(data)
			elif not RTSAIMilitary.is_siege(unit):
				siege_only.erase(data)
	for data in producers:
		if not ai.player.is_unlocked(data):
			continue
		var owned := ai.count_owned(data)
		var rich := ai.get_bank() >= ai.profile.expand_bank
		if siege_only.has(data):
			if owned == 0 and ai.army.size() >= ai.profile.siege_min_army and ai.profile.siege_ratio > 0.0 and ai.can_spend(data.cost):
				_place(data)
				return
			continue
		if owned == 0 or (rich and owned < ai.profile.max_production_buildings):
			if ai.can_spend(data.cost):
				_place(data)
			elif owned == 0:
				ai.reserve(data.cost)
			return
	# One of each research building, so its techs become available.
	if not ai.difficulty.researches or ai.player.faction == null:
		return
	for tech in ai.player.faction.techs:
		if tech == null or ai.player.has_tech(tech) or _has_producer(tech):
			continue
		var types := ai.get_producer_types(tech)
		if types.is_empty() or not ai.can_spend(types[0].cost):
			continue
		_place(types[0])
		return


#region Stone: towers and expansions

## Spends stone once the base is set up: towers, then extra town centers.
func _stone_projects() -> void:
	if ai.count_foundations() > 1 or ai.military.threat != null:
		return
	var tower := get_tower_type()
	if tower != null and ai.count_owned(tower) < ai.profile.towers and not _has_pending(tower):
		if ai.can_spend(tower.cost):
			var spot: Variant = find_tower_spot(tower)
			if spot != null:
				ai.build(tower, spot, 0.0, 8.0, 1)
				return
		elif ai.workers.size() >= 15:
			ai.reserve(tower.cost)
		return
	var center := get_expansion_type()
	if center == null or ai.count_owned(center) >= ai.profile.max_town_centers or _has_pending(center):
		return
	if ai.workers.size() < ai.profile.expand_workers:
		return
	if not ai.can_spend(center.cost):
		ai.reserve(center.cost)
		return
	var site: Variant = find_expansion_site(center)
	if site != null:
		ai.build(center, site, 3.0, 14.0)


## The tower this bot builds, or null.
func get_tower_type() -> RTSBuildingData:
	if ai.profile.tower_building != null:
		return ai.profile.tower_building if ai.player.is_unlocked(ai.profile.tower_building) else null
	return ai.cheapest_building(func(b: RTSBuildingData) -> bool:
		return not b.weapons.is_empty() and b.trains.is_empty() and b.drop_off_for.is_empty() and b.population_provided == 0)


## The expansion building (usually the town center), or null.
func get_expansion_type() -> RTSBuildingData:
	if ai.profile.expansion_building != null:
		return ai.profile.expansion_building if ai.player.is_unlocked(ai.profile.expansion_building) else null
	if ai.player.faction == null or ai.worker_data == null:
		return null
	for building in ai.player.faction.buildings:
		if building != null and building.trains.has(ai.worker_data) and not building.drop_off_for.is_empty() \
				and ai.player.is_unlocked(building) and ai.worker_data.can_build(building):
			return building
	return null


## Where the next tower goes: first between home and the nearest enemy start,
## then next to drop-offs away from home. Skips places a tower already covers.
func find_tower_spot(tower: RTSBuildingData) -> Variant:
	var candidates: Array[Vector3] = []
	var nearest := INF
	var toward := Vector3.ZERO
	for enemy in ai.get_enemies():
		var start := ai.rts.get_start_position(enemy.player_id)
		var distance := RTSMath.flat_distance(start, ai.home)
		if distance < nearest and distance > 1.0:
			nearest = distance
			toward = (start - ai.home).normalized()
	if toward != Vector3.ZERO:
		candidates.append(ai.home + toward * 13.0)
	for building in ai.buildings:
		if building.is_constructed and not building.data.drop_off_for.is_empty() \
				and RTSMath.flat_distance(building.global_position, ai.home) > 10.0:
			candidates.append(building.global_position)
	candidates.append(ai.home + Vector3(-toward.z, 0.0, toward.x) * 12.0)
	candidates.append(ai.home - Vector3(-toward.z, 0.0, toward.x) * 12.0)
	var cover := tower.weapons[0].attack_range + 4.0 if not tower.weapons.is_empty() else 10.0
	for candidate in candidates:
		var covered := false
		for building in ai.buildings:
			if building.data == tower and RTSMath.flat_distance(building.global_position, candidate) < cover:
				covered = true
				break
		if not covered:
			return candidate
	return null


## A spot near unclaimed resources for a new town center, or null. Prefers big
## clusters of non-food sources close to home and far from enemies.
func find_expansion_site(center: RTSBuildingData) -> Variant:
	var claimed: Array[Vector3] = []
	for building in ai.buildings:
		if building.data == center:
			claimed.append(building.global_position)
	var enemy_buildings: Array[Vector3] = []
	for entity in ai.known_enemies:
		if is_instance_valid(entity) and entity is RTSBuilding:
			enemy_buildings.append(ai.known_enemies[entity])
	var sources: Array[Vector3] = []
	for entity in ai.rts.get_entities(-1):
		var source := entity.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
		if source != null and source.resource_id() != ai.profile.farm_resource and source.amount > 0:
			sources.append(entity.global_position)
	var best: Variant = null
	var best_score := -INF
	for position in sources:
		var free := true
		for spot in claimed:
			if RTSMath.flat_distance(spot, position) < 26.0:
				free = false
				break
		if free:
			for spot in enemy_buildings:
				if RTSMath.flat_distance(spot, position) < 24.0:
					free = false
					break
		var from_home := RTSMath.flat_distance(position, ai.home)
		if not free or from_home > ai.profile.gather_radius * 2.0:
			continue
		var cluster := 0
		for other in sources:
			if RTSMath.flat_distance(other, position) < 10.0:
				cluster += 1
		var score := cluster - from_home * 0.08
		if score > best_score:
			best_score = score
			best = position
	return best

#endregion


func _research() -> void:
	if not ai.difficulty.researches or ai.player.faction == null:
		return
	if not is_build_order_done() and ai.workers.size() < 12:
		return
	var candidates: Array[RTSTechData] = ai.profile.tech_priority.duplicate()
	if ai.profile.research_all:
		for tech in ai.player.faction.techs:
			if tech != null and not candidates.has(tech):
				candidates.append(tech)
	for tech in candidates:
		if tech == null or not ai.player.can_research(tech) or ai.count_queued(tech) > 0:
			continue
		if ai.can_spend(tech.cost) and ai.train(tech):
			return
