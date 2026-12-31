@tool
class_name RTSMatchSettings
extends Resource
## Everything needed to start a match. Assign to [member RTSMatch.settings].

const MIN_PLAYERS := 2
const MAX_PLAYERS := 4

enum FogMode {
	OFF, ## Everything is visible.
	NORMAL, ## Unexplored ground is black, explored ground out of sight is dimmed.
	EXPLORED, ## The map starts explored; only enemies out of sight are hidden.
}

@export var players: Array[RTSPlayerSlot] = []
@export var resource_types: Array[RTSResourceType] = []
@export var palette: RTSColorPalette
@export var cap_rule: RTSCapRule
@export var damage_table: RTSDamageTable
## Multiplies training, construction and research speed only (1.0 = normal). To run
## everything faster, use [member match_speed].
@export_range(0.1, 20, 0.1) var game_speed: float = 1.0
## Speed the whole match starts at ([member Engine.time_scale]) when it is launched with
## [RTSSkirmish]. The player can change it in the game.
@export_range(0.5, 3, 0.1) var match_speed: float = 1.0
## Fog of war for the human player (needs an [RTSFogOfWar] node in the map).
@export var fog_of_war: FogMode = FogMode.NORMAL
## A player is defeated when any of these says so. Empty = the match never ends.
@export var victory_conditions: Array[RTSVictoryCondition] = []
## Remove a defeated player's remaining units and buildings.
@export var remove_defeated_entities: bool = true
## One per [enum RTSPlayerSlot.Difficulty] level: Easy, Normal, Hard, Expert.
## Missing entries use [RTSAIDifficulty] defaults.
@export var ai_difficulties: Array[RTSAIDifficulty] = []


## The difficulty for [param level] (an [enum RTSPlayerSlot.Difficulty] value).
func get_ai_difficulty(level: int) -> RTSAIDifficulty:
	if level >= 0 and level < ai_difficulties.size() and ai_difficulties[level] != null:
		return ai_difficulties[level]
	return RTSAIDifficulty.new()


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
		if slot.ai_profile != null:
			errors.append_array(slot.ai_profile.get_validation_errors())
	var teams: Dictionary[int, bool] = {}
	var free_for_all := 0
	for slot in players:
		if slot == null:
			continue
		if slot.team == 0:
			free_for_all += 1
		else:
			teams[slot.team] = true
	if players.size() >= MIN_PLAYERS and teams.size() + free_for_all < 2:
		errors.append("All players are on the same team.")
	return errors
