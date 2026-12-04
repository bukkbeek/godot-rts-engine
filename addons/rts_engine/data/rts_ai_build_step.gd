@tool
class_name RTSAIBuildStep
extends Resource
## One step of a computer player's opening build order.
##
## The step is done when the player owns [member count] of [member item]
## (units and buildings, including ones in training or under construction) or has
## researched it (techs). Steps run in order; the economy keeps running meanwhile.

## An [RTSUnitData], [RTSBuildingData] or [RTSTechData].
@export var item: Resource
## How many the player should own. Ignored for techs.
@export_range(1, 200, 1) var count: int = 1
## Wait until the player has at least this many workers before starting the step.
@export_range(0, 200, 1) var min_workers: int = 0


func get_item_id() -> StringName:
	if item == null:
		return &""
	return item.get(&"id")


func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if item == null:
		errors.append("AI build step has no item.")
	elif not (item is RTSEntityData or item is RTSTechData):
		errors.append("AI build step item must be a unit, building or tech.")
	return errors
