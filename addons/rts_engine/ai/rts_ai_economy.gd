class_name RTSAIEconomy
extends RTSAIModule
## Trains workers and spreads them over resources.
##
## The target split comes from [member RTSAIProfile.gather_weights], shifted
## toward whatever the current build goal is short of. Idle workers are sent to
## the resource with the biggest gap, and one worker per tick is moved from an
## over-staffed resource to an under-staffed one.

## Most workers on one source at a time.
const WORKERS_PER_SOURCE := 2
## Banked amounts that shift the gather split.
const LOW_BANK := 80
const HIGH_BANK := 300

## Desired worker count per resource (refreshed every tick).
var desired: Dictionary[StringName, float] = {}
## Workers currently gathering each resource.
var assigned: Dictionary[StringName, int] = {}
## Resources with no reachable source this tick.
var unavailable: Dictionary[StringName, bool] = {}

var _source_load: Dictionary[RTSEntity, int] = {}


func think(_delta: float) -> void:
	_train_workers()
	_count()
	_compute_desired()
	_assign_idle()
	_rebalance()


## Workers to keep, after the difficulty multiplier and the population cap.
func get_worker_target() -> int:
	var target := roundi(ai.profile.worker_target * ai.difficulty.worker_multiplier)
	return clampi(target, 1, maxi(1, int(ai.player.unit_cap * 0.6)))


func _train_workers() -> void:
	var data := ai.worker_data
	if data == null:
		return
	var count := ai.workers.size() + ai.count_queued(data)
	if count >= get_worker_target():
		return
	for building in ai.buildings:
		var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
		if production == null or production.get_queue().count(data) >= 2:
			continue
		if ai.get_population_room() < data.population_cost or not ai.player.can_afford(data.cost):
			return
		if production.get_queue_error(data) == "" and production.enqueue(data):
			count += 1
			if count >= get_worker_target():
				return


func _count() -> void:
	assigned.clear()
	_source_load.clear()
	unavailable.clear()
	for unit in ai.workers:
		var gatherer := unit.get_component(RTSGathererComponent) as RTSGathererComponent
		var resource_id := gatherer.get_work_resource()
		if resource_id == &"":
			continue
		assigned[resource_id] = assigned.get(resource_id, 0) + 1
		var source := gatherer.get_source()
		if source != null:
			_source_load[source] = _source_load.get(source, 0) + 1


func _compute_desired() -> void:
	var weights := ai.profile.gather_weights.duplicate()
	# Adapt to the bank: gather less of what piles up, more of what runs dry.
	for resource_id: StringName in weights:
		var banked := ai.player.get_resource(resource_id)
		if banked >= HIGH_BANK * 2 and not ai.reserved.has(resource_id):
			weights[resource_id] = 0.0
		elif banked >= HIGH_BANK:
			weights[resource_id] *= 0.25
		elif banked < LOW_BANK:
			weights[resource_id] *= 1.8
	# Lean toward what the current goal is missing.
	var shortage_total := 0.0
	var shortage: Dictionary[StringName, float] = {}
	for resource_id: StringName in ai.reserved:
		var missing := maxf(0.0, ai.reserved[resource_id] - ai.player.get_resource(resource_id))
		if missing > 0.0:
			shortage[resource_id] = missing
			shortage_total += missing
	for resource_id: StringName in shortage:
		weights[resource_id] = weights.get(resource_id, 0.0) + 0.5 * shortage[resource_id] / shortage_total
	var total := 0.0
	for weight: float in weights.values():
		total += weight
	desired.clear()
	if total <= 0.0:
		return
	var gatherers := ai.workers.size()
	for resource_id: StringName in weights:
		desired[resource_id] = gatherers * weights[resource_id] / total


func _gap(resource_id: StringName) -> float:
	return desired.get(resource_id, 0.0) - assigned.get(resource_id, 0)


func _assign_idle() -> void:
	for unit in ai.workers:
		if not unit.is_idle() or unit == ai.scout.scout_unit:
			continue
		var gatherer := unit.get_component(RTSGathererComponent) as RTSGathererComponent
		while true:
			var resource_id := _most_needed(gatherer)
			if resource_id == &"":
				break
			if send_to_gather(unit, resource_id):
				break
			unavailable[resource_id] = true


## The resource with the biggest staffing gap that [param gatherer] can work.
func _most_needed(gatherer: RTSGathererComponent) -> StringName:
	var best: StringName = &""
	var best_gap := -INF
	for resource_id: StringName in desired:
		if unavailable.has(resource_id) or not gatherer.can_gather(resource_id):
			continue
		var gap := _gap(resource_id)
		if gap > best_gap:
			best_gap = gap
			best = resource_id
	return best


## Sends [param unit] to the best source of [param resource_id]. False if none.
func send_to_gather(unit: RTSUnit, resource_id: StringName) -> bool:
	var source := find_source(resource_id, unit.global_position)
	if source == null:
		return false
	unit.issue(RTSOrder.gather(source))
	assigned[resource_id] = assigned.get(resource_id, 0) + 1
	_source_load[source] = _source_load.get(source, 0) + 1
	return true


## A source of [param resource_id] near a drop-off, with room for another worker.
func find_source(resource_id: StringName, from: Vector3) -> RTSEntity:
	var drop_off := ai.rts.find_nearest_drop_off(ai.player_id, resource_id, from)
	var anchor := drop_off.global_position if drop_off != null else ai.home
	var best := _find_source_within(resource_id, anchor, ai.profile.gather_radius)
	if best == null:
		# Nothing left near home: look farther out (a drop-off will follow).
		best = _find_source_within(resource_id, anchor, ai.profile.gather_radius * 2.0)
	return best


func _find_source_within(resource_id: StringName, anchor: Vector3, radius: float) -> RTSEntity:
	var best: RTSEntity = null
	var best_distance := INF
	for other in ai.rts.grid.query(ai.home, radius):
		var source := other.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
		if source == null or source.resource_id() != resource_id or source.is_depleted():
			continue
		if not source.can_be_gathered_by(ai.player):
			continue
		var limit := 1 if source.owner_only else WORKERS_PER_SOURCE
		if _source_load.get(other, 0) >= limit:
			continue
		var distance := RTSMath.flat_distance(other.global_position, anchor)
		if distance < best_distance:
			best_distance = distance
			best = other
	return best


## Free room on sources of [param resource_id] near home (farms count as one).
func get_source_room(resource_id: StringName) -> int:
	var room := 0
	for other in ai.rts.grid.query(ai.home, ai.profile.gather_radius):
		var source := other.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
		if source == null or source.resource_id() != resource_id or source.is_depleted():
			continue
		if not source.can_be_gathered_by(ai.player):
			continue
		var limit := 1 if source.owner_only else WORKERS_PER_SOURCE
		room += maxi(0, limit - _source_load.get(other, 0))
	return room


func _rebalance() -> void:
	var over: StringName = &""
	var under: StringName = &""
	var most := 1.5
	var least := -1.5
	for resource_id: StringName in desired:
		var gap := _gap(resource_id)
		if gap < -most:
			most = -gap
			over = resource_id
		if gap > -least and not unavailable.has(resource_id):
			least = -gap
			under = resource_id
	if over == &"" or under == &"" or over == under:
		return
	for unit in ai.workers:
		var gatherer := unit.get_component(RTSGathererComponent) as RTSGathererComponent
		if gatherer.get_work_resource() == over and gatherer.carried_amount == 0:
			if send_to_gather(unit, under):
				assigned[over] -= 1
			return
