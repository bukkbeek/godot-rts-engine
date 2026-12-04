@tool
class_name RTSPlayerSlot
extends Resource
## One seat in a match: who plays, which faction, color and team.

enum Controller {
	HUMAN, ## Controlled by the local player.
	COMPUTER, ## Controlled by the AI.
}

enum Difficulty { EASY, NORMAL, HARD, EXPERT }

@export var display_name: String = "Player"
@export var faction: RTSFactionData
## Index into [member RTSMatchSettings.palette].
@export_range(0, 7, 1, "or_greater") var color_index: int = 0
## Players with the same non-zero team are allies. 0 = no team (free-for-all).
@export_range(0, 8, 1) var team: int = 0
@export var controller: Controller = Controller.COMPUTER
@export var difficulty: Difficulty = Difficulty.NORMAL
## Personality for a computer player. Null = random pick from the faction's
## [member RTSFactionData.ai_profiles], or a default profile.
@export var ai_profile: RTSAIProfile
