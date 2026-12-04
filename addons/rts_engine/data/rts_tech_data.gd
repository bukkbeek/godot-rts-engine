@tool
class_name RTSTechData
extends Resource
## A technology researched at a building (see [member RTSBuildingData.researches]).
##
## Techs can change stats through [member modifiers] and unlock units, buildings or
## other techs that list this tech in their [code]required_techs[/code].

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
## A small scene to picture this tech; [RTSIconRenderer] renders [member icon] from it.
@export var icon_scene: PackedScene
@export var cost: RTSCost
## Seconds to research at normal speed.
@export_range(0, 3600, 0.1) var research_time: float = 30.0
## Techs that must be researched first.
@export var required_techs: Array[RTSTechData] = []
## Stat changes applied to the owner's entities once researched.
@export var modifiers: Array[RTSStatModifier] = []


## Returns human-readable problems with this resource (empty = valid).
func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("Tech '%s' has no id." % display_name)
	if required_techs.has(self):
		errors.append("Tech '%s' requires itself." % id)
	for modifier in modifiers:
		if modifier == null or modifier.stat == &"":
			errors.append("Tech '%s' has an empty modifier." % id)
	return errors
