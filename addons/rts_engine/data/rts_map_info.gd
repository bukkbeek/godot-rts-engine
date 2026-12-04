@tool
class_name RTSMapInfo
extends Resource
## Describes a playable map for the skirmish menu ([RTSSkirmishMenu]).
##
## The map scene must contain an [RTSMatch] with at least [member max_players]
## start points. Its own match settings are only a fallback for playing the scene
## directly; the menu replaces them.

@export var display_name: String = "Map"
@export_multiline var description: String = ""
## The map scene (a .tscn with an [RTSMatch]).
@export_file("*.tscn") var scene_path: String = ""
@export_range(2, 4, 1) var max_players: int = 2
## Optional picture for the menu.
@export var preview: Texture2D


## Returns human-readable problems (empty = valid).
func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if scene_path.is_empty():
		errors.append("Map '%s' has no scene." % display_name)
	elif not ResourceLoader.exists(scene_path):
		errors.append("Map '%s' scene '%s' does not exist." % [display_name, scene_path])
	if max_players < RTSMatchSettings.MIN_PLAYERS or max_players > RTSMatchSettings.MAX_PLAYERS:
		errors.append("Map '%s' max players must be 2 to 4." % display_name)
	return errors
