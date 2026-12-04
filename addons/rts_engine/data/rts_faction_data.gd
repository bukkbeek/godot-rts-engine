@tool
class_name RTSFactionData
extends Resource
## A playable faction: its roster, techs, bonuses and starting army.

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
## Units this faction can ever train.
@export var units: Array[RTSUnitData] = []
## Buildings this faction can ever build.
@export var buildings: Array[RTSBuildingData] = []
## Techs this faction can ever research.
@export var techs: Array[RTSTechData] = []
## Permanent stat changes for this faction (e.g. "+10% villager gather rate").
@export var bonuses: Array[RTSStatModifier] = []
## Entities spawned at the player's start position. Repeat an entry to spawn several.
## Buildings are placed first, at the start point; units are placed in front of them.
@export var starting_entities: Array[RTSEntityData] = []
## Personalities computer players of this faction can use (one is picked at random).
@export var ai_profiles: Array[RTSAIProfile] = []


## True when [param data] is part of this faction's roster.
func has_entity(data: RTSEntityData) -> bool:
	if data is RTSUnitData:
		return units.has(data)
	if data is RTSBuildingData:
		return buildings.has(data)
	return false


## Returns human-readable problems with this faction and its roster (empty = valid).
func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("Faction '%s' has no id." % display_name)
	var seen: Dictionary[StringName, bool] = {}
	for list: Array in [units, buildings]:
		for entry: RTSEntityData in list:
			if entry == null:
				errors.append("Faction '%s' has an empty roster slot." % id)
				continue
			if seen.has(entry.id):
				errors.append("Faction '%s' has duplicate id '%s'." % [id, entry.id])
			seen[entry.id] = true
			errors.append_array(entry.get_validation_errors())
	for tech in techs:
		if tech == null:
			errors.append("Faction '%s' has an empty tech slot." % id)
		else:
			errors.append_array(tech.get_validation_errors())
	for building in buildings:
		if building == null:
			continue
		for unit in building.trains:
			if unit != null and not units.has(unit):
				errors.append("Building '%s' trains '%s', which is not in faction '%s'." % [building.id, unit.id, id])
		for tech in building.researches:
			if tech != null and not techs.has(tech):
				errors.append("Building '%s' researches '%s', which is not in faction '%s'." % [building.id, tech.id, id])
	for profile in ai_profiles:
		if profile == null:
			errors.append("Faction '%s' has an empty AI profile slot." % id)
		else:
			errors.append_array(profile.get_validation_errors())
	return errors
