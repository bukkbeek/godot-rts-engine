@tool
class_name RTSMatchSettings
extends Resource
## Everything needed to start a match. Assign to [member RTSMatch.settings].

const MIN_PLAYERS := 2
const MAX_PLAYERS := 4

@export var players: Array[RTSPlayerSlot] = []
@export var resource_types: Array[RTSResourceType] = []
@export var palette: RTSColorPalette
@export var cap_rule: RTSCapRule
@export var damage_table: RTSDamageTable
## Multiplies all training, construction and research speed (1.0 = normal).
@export_range(0.1, 20, 0.1) var game_speed: float = 1.0


## Returns human-readable problems with these settings (empty = valid).
func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if players.size() < MIN_PLAYERS or players.size() > MAX_PLAYERS:
		errors.append("A match needs %d to %d players (has %d)." % [MIN_PLAYERS, MAX_PLAYERS, players.size()])
	if palette == null:
		errors.append("Match settings have no color palette.")
	if cap_rule == null:
		errors.append("Match settings have no cap rule.")
	if resource_types.is_empty():
		errors.append("Match settings have no resource types.")
	var used_colors: Dictionary[int, bool] = {}
	for i in players.size():
		var slot := players[i]
		if slot == null:
			errors.append("Player slot %d is empty." % i)
			continue
		if slot.faction == null:
			errors.append("Player '%s' has no faction." % slot.display_name)
		if palette != null and (slot.color_index < 0 or slot.color_index >= palette.size()):
			errors.append("Player '%s' color index %d is outside the palette." % [slot.display_name, slot.color_index])
		if used_colors.has(slot.color_index):
			errors.append("Player '%s' uses a color that is already taken." % slot.display_name)
		used_colors[slot.color_index] = true
	return errors
