@tool
class_name RTSBuildingData
extends RTSEntityData
## Data for a constructible building (town center, house, barracks, research building, ...).
##
## What a building does is defined by its lists: [member trains] makes it a production
## building, [member researches] a research building, [member drop_off_for] a drop-off
## point and [member population_provided] a house.

@export_group("Placement")
## Size on the placement grid in cells (x, z).
@export var footprint: Vector2i = Vector2i(2, 2)

@export_group("Construction")
## Units with any of these tags can construct this building, e.g. [code][&"villager"][/code].
## (Kept on the building, not the unit, so unit and building files never reference each other:
## Godot resources cannot load circular references.)
@export var builder_tags: Array[StringName] = [&"villager"]

@export_group("Function")
## Units this building can train.
@export var trains: Array[RTSUnitData] = []
## Techs this building can research. A tech can only be researched at a building that lists it.
@export var researches: Array[RTSTechData] = []
## Resources villagers can drop off here.
@export var drop_off_for: Array[RTSResourceType] = []
## Population capacity added while this building stands (houses, town centers).
@export_range(0, 200, 1) var population_provided: int = 0
## Units that can garrison inside. 0 = none.
@export_range(0, 100, 1) var garrison_capacity: int = 0
## Only units with one of these tags may garrison. Empty = any unit.
@export var garrison_tags: Array[StringName] = []
## Extra arrows per shot for each garrisoned unit (buildings with a weapon).
@export_range(0, 5, 0.05) var garrison_arrows: float = 1.0
## Maximum queued items (training + research).
@export_range(1, 50, 1) var queue_size: int = 5


func _init() -> void:
	blocks_navigation = true


func is_building() -> bool:
	return true


func get_validation_errors() -> PackedStringArray:
	var errors := super.get_validation_errors()
	if footprint.x < 1 or footprint.y < 1:
		errors.append("Building '%s' footprint must be at least 1x1." % id)
	for unit in trains:
		if unit == null:
			errors.append("Building '%s' has an empty trains slot." % id)
	for tech in researches:
		if tech == null:
			errors.append("Building '%s' has an empty researches slot." % id)
	return errors
