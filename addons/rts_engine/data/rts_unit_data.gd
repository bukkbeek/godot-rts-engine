@tool
class_name RTSUnitData
extends RTSEntityData
## Data for a trainable unit (villager, soldier, ...).
##
## Create a .tres of this type, point [member RTSEntityData.scene] at a scene based on
## [code]templates/unit_template.tscn[/code] and add it to a faction and to a building's
## [member RTSBuildingData.trains] list.

@export_group("Population")
## Population slots used while alive. Counted against the player's cap.
@export_range(0, 50, 1) var population_cost: int = 1

@export_group("Movement")
## Meters per second.
@export_range(0, 50, 0.1) var move_speed: float = 4.0
## Degrees per second.
@export_range(0, 3600, 1) var turn_speed: float = 540.0

@export_group("Economy")
## Resources this unit can gather. Empty = not a gatherer.
@export var gatherable: Array[RTSResourceType] = []
## Resource units gathered per second.
@export_range(0, 100, 0.01) var gather_rate: float = 0.5
## Resource units carried before returning to a drop-off.
@export_range(0, 1000, 1) var carry_capacity: int = 10
## Construction speed contributed by this unit (1.0 = normal, 0 = cannot build).
## Which buildings it can construct is set on the building: [member RTSBuildingData.builder_tags].
@export_range(0, 10, 0.01) var build_rate: float = 1.0


func is_unit() -> bool:
	return true


## True when this unit can construct [param building] (see [member RTSBuildingData.builder_tags]).
func can_build(building: RTSBuildingData) -> bool:
	if building == null or build_rate <= 0.0:
		return false
	for tag: StringName in building.builder_tags:
		if tags.has(tag):
			return true
	return false


func get_validation_errors() -> PackedStringArray:
	var errors := super.get_validation_errors()
	for res in gatherable:
		if res == null:
			errors.append("Unit '%s' has an empty gatherable slot." % id)
	return errors
