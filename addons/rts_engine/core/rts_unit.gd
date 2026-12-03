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
var _orders: Array[RTSOrder] = []
var _handler: RTSComponent


## Typed access to [member RTSEntity.data].
func get_unit_data() -> RTSUnitData:
	return data as RTSUnitData


## Gives [param order]. With [param queue] it runs after the current orders (shift-click).
func issue(order: RTSOrder, queue: bool = false) -> void:
	if order == null:
		return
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
