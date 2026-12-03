@tool
class_name RTSCost
extends Resource
## A bundle of resource amounts, e.g. 50 food + 20 wood.
##
## Keys are [member RTSResourceType.id] values. Used by units, buildings and techs.

## Resource id -> amount.
@export var amounts: Dictionary[StringName, int] = {}


## Returns the amount of [param resource_id] in this cost (0 if absent).
func get_amount(resource_id: StringName) -> int:
	return amounts.get(resource_id, 0)


## True when the cost has no positive amounts.
func is_free() -> bool:
	for value: int in amounts.values():
		if value > 0:
			return false
	return true


## Returns a new cost with every amount multiplied by [param factor] (rounded).
func scaled(factor: float) -> RTSCost:
	var result := RTSCost.new()
	for key: StringName in amounts:
		result.amounts[key] = roundi(amounts[key] * factor)
	return result


## Convenience constructor: [code]RTSCost.make({&"food": 50})[/code].
static func make(values: Dictionary) -> RTSCost:
	var result := RTSCost.new()
	for key in values:
		result.amounts[StringName(key)] = int(values[key])
	return result
