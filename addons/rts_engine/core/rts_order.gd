class_name RTSOrder
extends RefCounted
## One command given to a unit: move, attack, gather, build, ...
##
## Units keep a queue of orders ([method RTSUnit.issue]). Each order is handled by
## the first component whose [method RTSComponent.can_handle_order] returns true.

enum Type {
	MOVE, ## Walk to [member position].
	ATTACK, ## Attack [member target] until it dies.
	ATTACK_MOVE, ## Walk to [member position], fighting enemies met on the way.
	GATHER, ## Gather from [member target] (a resource source) and return loads.
	BUILD, ## Construct or repair [member target] (a building).
	GARRISON, ## Walk into [member target] (an own building) and shelter there.
}

var type: Type = Type.MOVE
var position: Vector3 = Vector3.ZERO
var target: RTSEntity


static func move(to: Vector3) -> RTSOrder:
	var order := RTSOrder.new()
	order.type = Type.MOVE
	order.position = to
	return order


static func attack(target_entity: RTSEntity) -> RTSOrder:
	var order := RTSOrder.new()
	order.type = Type.ATTACK
	order.target = target_entity
	order.position = target_entity.global_position
	return order


static func attack_move(to: Vector3) -> RTSOrder:
	var order := RTSOrder.new()
	order.type = Type.ATTACK_MOVE
	order.position = to
	return order


static func gather(source: RTSEntity) -> RTSOrder:
	var order := RTSOrder.new()
	order.type = Type.GATHER
	order.target = source
	order.position = source.global_position
	return order


static func build(building: RTSEntity) -> RTSOrder:
	var order := RTSOrder.new()
	order.type = Type.BUILD
	order.target = building
	order.position = building.global_position
	return order


static func garrison(building: RTSEntity) -> RTSOrder:
	var order := RTSOrder.new()
	order.type = Type.GARRISON
	order.target = building
	order.position = building.global_position
	return order


## True when the order's target still exists (orders without a target are always valid).
func has_valid_target() -> bool:
	if type == Type.MOVE or type == Type.ATTACK_MOVE:
		return true
	if not is_instance_valid(target):
		return false
	return target.is_targetable() if type == Type.ATTACK else not target.is_removed()
