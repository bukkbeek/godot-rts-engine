class_name RTSGathererComponent
extends RTSComponent
## Gathers resources and carries them to the nearest drop-off building.
##
## Handles [constant RTSOrder.Type.GATHER]. Which resources a unit can gather,
## how fast and how much it carries come from [RTSUnitData]. When a source runs out
## the unit moves on to the nearest source of the same type.

signal carried_changed(resource_id: StringName, amount: int)

enum State { IDLE, TO_SOURCE, GATHERING, TO_DROP_OFF }

## How far to look for a new source when the current one runs out (meters).
@export var search_radius: float = 20.0

## Extra distance accepted when the unit is blocked next to its target (meters).
const BLOCKED_SLACK := 1.5

var state: State = State.IDLE
var carried_resource: StringName = &""
var carried_amount: int = 0

var _order: RTSOrder
var _source: RTSEntity
var _drop_off: RTSBuilding
var _resource_id: StringName = &""
var _progress: float = 0.0
var _retry_timer: float = 0.0
var _mover: RTSMoverComponent


func _entity_ready() -> void:
	_mover = entity.get_component(RTSMoverComponent) as RTSMoverComponent


func save_state(_saver: RTSSaveGame) -> Dictionary:
	return {"carried": String(carried_resource), "amount": carried_amount}


func load_state(saved: Dictionary, _saver: RTSSaveGame) -> void:
	_set_carried(StringName(saved.get("carried", "")), saved.get("amount", 0))


## True when this unit can gather [param resource_id].
func can_gather(resource_id: StringName) -> bool:
	var unit_data := entity.data as RTSUnitData
	if unit_data == null:
		return false
	for res in unit_data.gatherable:
		if res != null and res.id == resource_id:
			return true
	return false


## The resource this unit is working on, or &"" when it has no gather order.
func get_work_resource() -> StringName:
	return _resource_id if _order != null else &""


## The source being gathered, or null.
func get_source() -> RTSEntity:
	return _source if _order != null and is_instance_valid(_source) else null


func can_handle_order(order: RTSOrder) -> bool:
	if order.type != RTSOrder.Type.GATHER or not order.has_valid_target():
		return false
	var source := order.target.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
	return source != null and can_gather(source.resource_id())


func start_order(order: RTSOrder) -> void:
	_order = order
	_set_source(order.target)
	if carried_amount > 0 and carried_resource != _resource_id:
		_set_carried(&"", 0)
	_go_to_source()


func stop_order() -> void:
	_order = null
	_source = null
	state = State.IDLE
	if _mover != null:
		_mover.stop()


func _set_source(source: RTSEntity) -> void:
	_source = source
	var component := source.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent if source != null else null
	if component != null:
		_resource_id = component.resource_id()


func _physics_process(delta: float) -> void:
	if _order == null:
		return
	match state:
		State.TO_SOURCE:
			if not _source_valid():
				_find_next_source()
			elif _arrived_at(_source):
				state = State.GATHERING
				_mover.stop()
				_mover.face(_source.global_position)
			elif not _mover.moving:
				_go_to_source()
		State.GATHERING:
			_gather(delta)
		State.TO_DROP_OFF:
			if _drop_off == null or _drop_off.is_removed():
				_go_to_drop_off()
			elif _arrived_at(_drop_off):
				_deposit()
			elif not _mover.moving:
				_mover.move_to(_drop_off.global_position, _reach_distance(_drop_off))
		State.IDLE:
			_retry_timer -= delta
			if _retry_timer <= 0.0:
				_retry_timer = 1.0
				if carried_amount > 0:
					_go_to_drop_off()
				else:
					_find_next_source()


func _gather(delta: float) -> void:
	if not _source_valid():
		if carried_amount > 0:
			_go_to_drop_off()
		else:
			_find_next_source()
		return
	var component := _source.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
	_progress += entity.get_stat(&"gather_rate") * component.gather_rate_multiplier * delta
	var whole := floori(_progress)
	if whole > 0:
		_progress -= whole
		var capacity := int(entity.get_stat(&"carry_capacity"))
		var taken := component.take(mini(whole, capacity - carried_amount))
		_set_carried(_resource_id, carried_amount + taken)
	if carried_amount >= int(entity.get_stat(&"carry_capacity")):
		_go_to_drop_off()


func _deposit() -> void:
	var player := entity.get_player()
	if player != null and carried_amount > 0:
		player.add_resource(carried_resource, carried_amount)
	_set_carried(&"", 0)
	_drop_off = null
	if _source_valid():
		_go_to_source()
	else:
		_find_next_source()


func _go_to_source() -> void:
	state = State.TO_SOURCE
	_progress = 0.0
	_mover.move_to(_source.global_position, _reach_distance(_source))


func _go_to_drop_off() -> void:
	if RTSMatch.current == null:
		return
	_drop_off = RTSMatch.current.find_nearest_drop_off(entity.player_id, carried_resource, entity.global_position)
	if _drop_off == null:
		state = State.IDLE
		_retry_timer = 2.0
		_mover.stop()
		return
	state = State.TO_DROP_OFF
	_mover.move_to(_drop_off.global_position, _reach_distance(_drop_off))


func _find_next_source() -> void:
	var origin := _source.global_position if is_instance_valid(_source) else entity.global_position
	var next: RTSEntity = null
	if RTSMatch.current != null and _resource_id != &"":
		next = RTSMatch.current.find_nearest_source(_resource_id, origin, search_radius, entity.player_id)
	if next == null:
		if carried_amount > 0:
			_go_to_drop_off()
			return
		var finished := _order
		stop_order()
		(entity as RTSUnit).complete_order(finished)
		return
	_set_source(next)
	_go_to_source()


func _source_valid() -> bool:
	if not is_instance_valid(_source) or _source.is_removed():
		return false
	var component := _source.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
	return component != null and component.can_be_gathered_by(entity.get_player())


func _reach_distance(target: RTSEntity) -> float:
	return target.data.radius + entity.data.radius + 0.3


func _in_reach(target: RTSEntity) -> bool:
	return RTSMath.flat_distance(entity.global_position, target.global_position) <= _reach_distance(target) + 0.15


## In reach, or stopped close by because other units block the way.
func _arrived_at(target: RTSEntity) -> bool:
	if _in_reach(target):
		return true
	return not _mover.moving and RTSMath.flat_distance(entity.global_position, target.global_position) \
			<= _reach_distance(target) + BLOCKED_SLACK


func _set_carried(resource_id: StringName, amount: int) -> void:
	carried_resource = resource_id if amount > 0 else &""
	carried_amount = amount
	carried_changed.emit(carried_resource, carried_amount)
