class_name RTSBuilderComponent
extends RTSComponent
## Constructs foundations and repairs damaged buildings.
##
## Handles [constant RTSOrder.Type.BUILD]. Several builders on one foundation add
## their [member RTSUnitData.build_rate] together. After finishing a drop-off or a
## farm the builder starts gathering nearby automatically.

signal construction_finished(building: RTSBuilding)

## Repair speed as a fraction of construction speed.
@export var repair_speed: float = 0.5
## Auto-gather after building a drop-off or farm.
@export var auto_gather: bool = true

var _order: RTSOrder
var _target: RTSBuilding
var _working: bool = false
var _mover: RTSMoverComponent


func _entity_ready() -> void:
	_mover = entity.get_component(RTSMoverComponent) as RTSMoverComponent


func can_build(building: RTSBuilding) -> bool:
	var unit_data := entity.data as RTSUnitData
	return unit_data != null and building != null and unit_data.can_build(building.get_building_data())


func can_handle_order(order: RTSOrder) -> bool:
	if order.type != RTSOrder.Type.BUILD or not order.has_valid_target():
		return false
	var building := order.target as RTSBuilding
	return can_build(building) and not entity.is_enemy_of(building)


func start_order(order: RTSOrder) -> void:
	_order = order
	_target = order.target as RTSBuilding
	_working = false
	_mover.move_to(_target.global_position, _reach_distance())


func stop_order() -> void:
	_order = null
	_target = null
	_working = false
	if _mover != null:
		_mover.stop()


## The building this unit is constructing or repairing, or null.
func get_target() -> RTSBuilding:
	return _target if _order != null and is_instance_valid(_target) else null


func is_working() -> bool:
	return _working


func _physics_process(delta: float) -> void:
	if _order == null:
		return
	if not is_instance_valid(_target) or _target.is_removed():
		_finish()
		return
	var health := _target.get_component(RTSHealthComponent) as RTSHealthComponent
	if _target.is_constructed and (health == null or not health.is_damaged()):
		_finish()
		return
	if not _working:
		var distance := RTSMath.flat_distance(entity.global_position, _target.global_position)
		# Also start when blocked close by (other builders in the way).
		if distance <= _reach_distance() + 0.2 or (not _mover.moving and distance <= _reach_distance() + 1.5):
			_working = true
			_mover.stop()
			_mover.face(_target.global_position)
		elif not _mover.moving:
			_mover.move_to(_target.global_position, _reach_distance())
		return
	var player := entity.get_player()
	var build_time := player.get_stat(_target.data, &"build_time") if player != null else _target.data.build_time
	var speed := RTSMatch.current.settings.game_speed if RTSMatch.current != null else 1.0
	var amount := entity.get_stat(&"build_rate") * speed * delta / maxf(build_time, 0.01)
	if not _target.is_constructed:
		if _target.add_construction_progress(amount):
			construction_finished.emit(_target)
	elif health != null:
		health.heal(health.max_health * amount * repair_speed)


func _finish() -> void:
	var finished := _order
	var building := _target
	stop_order()
	var unit := entity as RTSUnit
	unit.complete_order(finished)
	if auto_gather and unit.is_idle() and is_instance_valid(building) and building.is_constructed:
		_auto_gather(unit, building)


func _auto_gather(unit: RTSUnit, building: RTSBuilding) -> void:
	var gatherer := entity.get_component(RTSGathererComponent) as RTSGathererComponent
	if gatherer == null or RTSMatch.current == null:
		return
	var own_source := building.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
	if own_source != null and gatherer.can_gather(own_source.resource_id()):
		unit.issue(RTSOrder.gather(building))
		return
	for res in building.get_building_data().drop_off_for:
		if res == null or not gatherer.can_gather(res.id):
			continue
		var source := RTSMatch.current.find_nearest_source(res.id, building.global_position, 14.0, entity.player_id)
		if source != null:
			unit.issue(RTSOrder.gather(source))
			return


func _reach_distance() -> float:
	return _target.data.radius + entity.data.radius + 0.3
