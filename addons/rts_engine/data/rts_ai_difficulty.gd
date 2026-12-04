@tool
class_name RTSAIDifficulty
extends Resource
## How well a computer player plays. Personality lives in [RTSAIProfile].
##
## [member RTSMatchSettings.ai_difficulties] holds one per
## [enum RTSPlayerSlot.Difficulty] level (Easy, Normal, Hard, Expert).

@export var display_name: String = "Normal"
## Seconds between decisions. Lower reacts faster.
@export_range(0.1, 10.0, 0.1) var think_interval: float = 1.0
## Multiplies the bot's gather rate (a hidden handicap or bonus).
@export_range(0.1, 5.0, 0.05) var gather_multiplier: float = 1.0
## Multiplies [member RTSAIProfile.worker_target].
@export_range(0.1, 3.0, 0.05) var worker_multiplier: float = 1.0
## Multiplies army size thresholds for attacking.
@export_range(0.1, 5.0, 0.05) var army_multiplier: float = 1.0
## No attack before this many seconds into the match.
@export var first_attack_time: float = 360.0
## Pull the army back to defend the base.
@export var defends: bool = true
## Pick units that counter the enemy army (from the damage table).
@export var uses_counters: bool = true
## Research techs.
@export var researches: bool = true
## Knows where all enemies are without scouting.
@export var omniscient: bool = false
