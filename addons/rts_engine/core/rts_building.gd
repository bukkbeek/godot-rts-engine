class_name RTSBuilding
extends RTSEntity
## Scene root for buildings. Pair with an [RTSBuildingData].
##
## A building only works (trains, researches, houses population) once constructed.

signal constructed
## Emitted when units enter or leave the building.
signal garrison_changed

## False while the building is a foundation being built.
@export var is_constructed: bool = true
## Construction progress from 0 to 1.
var construction_progress: float = 1.0
## Units sheltering inside (see [member RTSBuildingData.garrison_capacity]).
var garrison: Array[RTSUnit] = []
## Counts units let out, so each one leaves at a different spot.
var _exits: int = 0


func _ready() -> void:
	if not is_constructed:
		construction_progress = 0.0
	super._ready()
	removed.connect(func() -> void: ungarrison_all())


#region Garrison

## Free garrison places.
func get_garrison_room() -> int:
	var data := get_building_data()
	return (data.garrison_capacity if data != null else 0) - garrison.size()


## True if [param unit] may enter now: constructed, same owner, room left and an
## allowed tag.
func can_garrison(unit: RTSUnit) -> bool:
	var data := get_building_data()
	if data == null or not is_constructed or is_removed() or unit == null or unit.player_id != player_id:
		return false
	if get_garrison_room() <= 0 or garrison.has(unit):
		return false
	if data.garrison_tags.is_empty():
		return true
	for tag in data.garrison_tags:
		if unit.data.tags.has(tag):
			return true
	return false


## Puts [param unit] inside. It disappears from the map until it leaves.
func garrison_unit(unit: RTSUnit) -> bool:
	if not can_garrison(unit):
		return false
	garrison.append(unit)
	unit._enter_building(self)
	garrison_changed.emit()
	return true


## Lets [param unit] out next to the building.
func ungarrison(unit: Variant) -> void:
	var index := garrison.find(unit)
	if index < 0:
		return
	garrison.remove_at(index)
	if is_instance_valid(unit) and not (unit as RTSUnit).is_queued_for_deletion():
		var leaving := unit as RTSUnit
		# Spread units around the building; later rounds stand a bit farther out.
		var distance: float = (data.radius if data != null else 1.0) + leaving.data.radius + 0.6
		var places := maxi(floori(TAU * distance / (leaving.data.radius * 2.0 + 0.4)), 1)
		var angle := TAU * float(_exits % places) / places + rotation.y
		distance += float((_exits / places) % 3) * (leaving.data.radius * 2.0 + 0.4)
		_exits += 1
		leaving._leave_building(global_position + Vector3(sin(angle), 0.0, cos(angle)) * distance)
	garrison_changed.emit()


## Lets every unit out. With a production component, they walk to its rally point.
func ungarrison_all() -> void:
	var production := get_component(RTSProductionComponent) as RTSProductionComponent
	var units: Array = garrison.duplicate()
	for unit: Variant in units:
		ungarrison(unit)
	if production != null and production.rally_point != null and not is_removed():
		for unit: Variant in units:
			if is_instance_valid(unit) and not (unit as RTSUnit).is_removed():
				(unit as RTSUnit).issue(RTSOrder.move(production.rally_point))

#endregion


## Typed access to [member RTSEntity.data].
func get_building_data() -> RTSBuildingData:
	return data as RTSBuildingData


## Adds construction progress. Returns true when this call completed the building.
## Health grows with progress (a foundation starts at 10%).
func add_construction_progress(amount: float) -> bool:
	if is_constructed:
		return false
	var before := construction_progress
	construction_progress = clampf(construction_progress + amount, 0.0, 1.0)
	var health := get_component(RTSHealthComponent) as RTSHealthComponent
	if health != null:
		health.heal(health.max_health * 0.9 * (construction_progress - before))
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
