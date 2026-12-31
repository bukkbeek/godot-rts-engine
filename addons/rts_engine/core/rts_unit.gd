class_name RTSUnit
extends RTSEntity
## Scene root for units. Pair with an [RTSUnitData].
##
## Units execute a queue of [RTSOrder]s. [method issue] adds an order; each order is
## handed to the first component that can handle it (mover, attack, gatherer, builder).

signal order_changed(order: RTSOrder)
signal became_idle

## The order being executed, or null when idle.
var current_order: RTSOrder
## The building this unit is sheltering in, or null.
var garrisoned_in: RTSBuilding
var _orders: Array[RTSOrder] = []
var _handler: RTSComponent


## Typed access to [member RTSEntity.data].
func get_unit_data() -> RTSUnitData:
	return data as RTSUnitData


## Gives [param order]. With [param queue] it runs after the current orders (shift-click).
func issue(order: RTSOrder, queue: bool = false) -> void:
	if order == null:
		return
	# Any new order brings a garrisoned unit back out first.
	if garrisoned_in != null and not (order.type == RTSOrder.Type.GARRISON and order.target == garrisoned_in):
		if is_instance_valid(garrisoned_in):
			garrisoned_in.ungarrison(self)
		else:
			garrisoned_in = null
	if not queue:
		_orders.clear()
		_stop_handler()
		current_order = null
	_orders.append(order)
	if current_order == null:
		_next_order()


## Clears all orders and stops.
func stop() -> void:
	_orders.clear()
	_stop_handler()
	current_order = null
	order_changed.emit(null)
	became_idle.emit()


## Called by the component handling [param order] when it is finished.
func complete_order(order: RTSOrder) -> void:
	if order != current_order:
		return
	_handler = null
	current_order = null
	_next_order()


func is_garrisoned() -> bool:
	return garrisoned_in != null


func is_targetable() -> bool:
	return garrisoned_in == null and super.is_targetable()


## Called by [method RTSBuilding.garrison_unit].
func _enter_building(building: RTSBuilding) -> void:
	_orders.clear()
	_stop_handler()
	current_order = null
	garrisoned_in = building
	if not removed.is_connected(_on_removed_inside):
		removed.connect(_on_removed_inside)
	global_position = Vector3(building.global_position.x, global_position.y, building.global_position.z)
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	if RTSMatch.current != null:
		RTSMatch.current.grid.remove(self)
	order_changed.emit(null)


func _on_removed_inside() -> void:
	if garrisoned_in != null and is_instance_valid(garrisoned_in):
		garrisoned_in.garrison.erase(self)
		garrisoned_in.garrison_changed.emit()


## Called by [method RTSBuilding.ungarrison].
func _leave_building(at: Vector3) -> void:
	garrisoned_in = null
	global_position = Vector3(at.x, global_position.y, at.z)
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	if RTSMatch.current != null:
		RTSMatch.current.grid.update(self)
	became_idle.emit()


func is_idle() -> bool:
	return current_order == null


## Orders still waiting after the current one.
func get_queued_orders() -> Array[RTSOrder]:
	return _orders.duplicate()


func _next_order() -> void:
	while not _orders.is_empty():
		var order: RTSOrder = _orders.pop_front()
		if not order.has_valid_target():
			continue
		for component in _components:
			if component.can_handle_order(order):
				current_order = order
				_handler = component
				order_changed.emit(order)
				component.start_order(order)
				return
	current_order = null
	order_changed.emit(null)
	became_idle.emit()


func _stop_handler() -> void:
	if _handler != null:
		var handler := _handler
		_handler = null
		handler.stop_order()
