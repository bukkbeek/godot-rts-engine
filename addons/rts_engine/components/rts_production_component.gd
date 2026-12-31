class_name RTSProductionComponent
extends RTSComponent
## A building's queue for training units and researching techs.
##
## What can be queued comes from the building's data: [member RTSBuildingData.trains]
## and [member RTSBuildingData.researches]. Costs are paid when an item is queued
## and refunded when it is cancelled. Units reserve population when training starts;
## if there is no room the queue waits (see [signal blocked]).

signal queue_changed
signal item_started(item: Resource)
signal item_completed(item: Resource, result: Object)
## Emitted when the front item cannot start, with a reason such as "population".
signal blocked(reason: String)

## Where trained units are sent. Null = no rally point.
var rally_point: Variant = null
## Entity clicked as rally point (e.g. a tree: villagers start gathering it).
var rally_target: RTSEntity

var _queue: Array[Resource] = []
var _progress: float = 0.0
var _started: bool = false
var _blocked_reason: String = ""


func _process(delta: float) -> void:
	if not _queue.is_empty():
		advance(delta)


## Returns "" if [param item] can be queued, otherwise the reason.
func get_queue_error(item: Resource) -> String:
	var building := entity as RTSBuilding
	var data := entity.data as RTSBuildingData
	var player := entity.get_player()
	if data == null or player == null:
		return "not_owned"
	if building != null and not building.is_constructed:
		return "not_constructed"
	if _queue.size() >= data.queue_size:
		return "queue_full"
	if item is RTSUnitData:
		if not data.trains.has(item):
			return "not_trainable_here"
		if not player.is_unlocked(item):
			return "locked"
	elif item is RTSTechData:
		if not data.researches.has(item):
			return "not_researchable_here"
		if not player.can_research(item):
			return "unavailable"
	else:
		return "invalid_item"
	if not player.can_afford(item.cost):
		return "cannot_afford"
	return ""


func can_queue(item: Resource) -> bool:
	return get_queue_error(item) == ""


## Pays for and queues [param item] (an [RTSUnitData] or [RTSTechData]).
func enqueue(item: Resource) -> bool:
	if not can_queue(item):
		return false
	var player := entity.get_player()
	player.spend(item.cost)
	if item is RTSTechData:
		player.set_tech_in_progress(item, true)
	_queue.append(item)
	queue_changed.emit()
	return true


## Cancels the item at [param index] and refunds its cost.
func cancel(index: int) -> void:
	if index < 0 or index >= _queue.size():
		return
	var item := _queue[index]
	var player := entity.get_player()
	if index == 0:
		_blocked_reason = ""
	if index == 0 and _started:
		_release(item)
		_progress = 0.0
		_started = false
	_queue.remove_at(index)
	if player != null:
		player.refund(item.cost)
		if item is RTSTechData:
			player.set_tech_in_progress(item, false)
	queue_changed.emit()


## Cancels everything (e.g. when the building is destroyed).
func cancel_all() -> void:
	for i in range(_queue.size() - 1, -1, -1):
		cancel(i)


## Advances the queue by [param delta] seconds. Called every frame; public for tests.
func advance(delta: float) -> void:
	if _queue.is_empty():
		return
	var item := _queue[0]
	if not _started and not _try_start(item):
		return
	var duration := get_item_duration(item)
	var speed := RTSMatch.current.settings.game_speed if RTSMatch.current != null else 1.0
	_progress += delta * speed
	if _progress >= duration:
		_complete(item)


func save_state(saver: RTSSaveGame) -> Dictionary:
	var items: Array[String] = []
	for item in _queue:
		items.append(item.resource_path)
	return {"queue": items, "progress": _progress, "started": _started,
			"rally": rally_point, "rally_target": saver.entity_index(rally_target)}


func load_state(state: Dictionary, saver: RTSSaveGame) -> void:
	_queue.clear()
	var player := entity.get_player()
	for path: String in state.get("queue", []):
		var item := load(path) if ResourceLoader.exists(path) else null
		if item == null:
			continue
		_queue.append(item)
		if item is RTSTechData and player != null:
			player.set_tech_in_progress(item, true)
	_started = state.get("started", false) and not _queue.is_empty()
	_progress = state.get("progress", 0.0)
	if _started and _queue[0] is RTSUnitData and player != null:
		player.reserve_population((_queue[0] as RTSUnitData).population_cost)
	rally_point = state.get("rally", null)
	rally_target = saver.entity_at(state.get("rally_target", -1))
	queue_changed.emit()


func get_queue() -> Array[Resource]:
	return _queue.duplicate()


## Progress of the front item from 0 to 1.
func get_progress_ratio() -> float:
	if _queue.is_empty():
		return 0.0
	var duration := get_item_duration(_queue[0])
	return 1.0 if duration <= 0.0 else clampf(_progress / duration, 0.0, 1.0)


func get_blocked_reason() -> String:
	return _blocked_reason


## Seconds needed for [param item] after upgrades.
func get_item_duration(item: Resource) -> float:
	if item is RTSTechData:
		return (item as RTSTechData).research_time
	var player := entity.get_player()
	if item is RTSEntityData and player != null:
		return player.get_stat(item, &"build_time")
	return 0.0


func _try_start(item: Resource) -> bool:
	var player := entity.get_player()
	if item is RTSUnitData:
		if not player.has_population_for(item):
			if _blocked_reason != "population":
				_blocked_reason = "population"
				blocked.emit(_blocked_reason)
			return false
		player.reserve_population((item as RTSUnitData).population_cost)
	_blocked_reason = ""
	_started = true
	_progress = 0.0
	item_started.emit(item)
	return true


func _release(item: Resource) -> void:
	if item is RTSUnitData:
		var player := entity.get_player()
		if player != null:
			player.release_population((item as RTSUnitData).population_cost)


func _complete(item: Resource) -> void:
	_queue.remove_at(0)
	_started = false
	_progress = 0.0
	var result: Object = null
	if item is RTSUnitData:
		_release(item)
		result = _spawn_unit(item)
	elif item is RTSTechData:
		entity.get_player().add_tech(item)
		result = item
	queue_changed.emit()
	item_completed.emit(item, result)


func _spawn_unit(unit: RTSUnitData) -> RTSEntity:
	if RTSMatch.current == null:
		return null
	var forward := entity.global_transform.basis.z.normalized()
	var distance := entity.data.radius + unit.radius + 0.5
	var spawn_position := entity.global_position + forward * distance
	var spawned := RTSMatch.current.spawn_entity(unit, entity.player_id, spawn_position, entity.rotation.y)
	_send_to_rally(spawned as RTSUnit)
	return spawned


func _send_to_rally(unit: RTSUnit) -> void:
	if unit == null or rally_point == null:
		return
	if is_instance_valid(rally_target) and not rally_target.is_removed():
		var gatherer := unit.get_component(RTSGathererComponent) as RTSGathererComponent
		var source := rally_target.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
		if gatherer != null and source != null and gatherer.can_gather(source.resource_id()):
			unit.issue(RTSOrder.gather(rally_target))
			return
	unit.issue(RTSOrder.move(rally_point))


func _exit_tree() -> void:
	if not _queue.is_empty() and not Engine.is_editor_hint():
		cancel_all()
