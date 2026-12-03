class_name RTSBuilding
extends RTSEntity
## Scene root for buildings. Pair with an [RTSBuildingData].
##
## A building only works (trains, researches, houses population) once constructed.

signal constructed

## False while the building is a foundation being built.
@export var is_constructed: bool = true
## Construction progress from 0 to 1.
var construction_progress: float = 1.0


func _ready() -> void:
	if not is_constructed:
		construction_progress = 0.0
	super._ready()


## Typed access to [member RTSEntity.data].
func get_building_data() -> RTSBuildingData:
	return data as RTSBuildingData


## Adds construction progress. Returns true when this call completed the building.
func add_construction_progress(amount: float) -> bool:
	if is_constructed:
		return false
	construction_progress = clampf(construction_progress + amount, 0.0, 1.0)
	if construction_progress >= 1.0:
		complete_construction()
		return true
	return false


## Finishes construction immediately and activates the building.
func complete_construction() -> void:
	if is_constructed:
		return
	is_constructed = true
	construction_progress = 1.0
	var player := get_player()
	if player != null and get_building_data() != null:
		player.add_population_capacity(get_building_data().population_provided)
	constructed.emit()
