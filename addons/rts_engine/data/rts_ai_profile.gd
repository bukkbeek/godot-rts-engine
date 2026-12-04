@tool
class_name RTSAIProfile
extends Resource
## A computer player's personality: economy goals, build order and army behaviour.
##
## Every field has a sensible default, so an empty profile already plays a full
## game with any faction. Assign profiles to [member RTSFactionData.ai_profiles]
## (one is picked at random) or to [member RTSPlayerSlot.ai_profile].
## How well the bot plays is set separately by [RTSAIDifficulty].

@export var display_name: String = "Balanced"
@export_multiline var description: String = ""

@export_group("Economy")
## Workers to keep (before the difficulty multiplier).
@export_range(1, 200, 1) var worker_target: int = 30
## Share of workers on each resource, by resource id. Missing = 0.
@export var gather_weights: Dictionary[StringName, float] = {&"food": 0.45, &"wood": 0.35, &"gold": 0.15, &"stone": 0.05}
## Workers sent to each new building.
@export_range(1, 10, 1) var builders_per_building: int = 2
## Build a drop-off when the nearest one is farther than this from a resource being gathered (meters).
@export var drop_off_distance: float = 14.0
## Building to build when no natural source of [member farm_resource] is left near the base. Null = never.
@export var farm_building: RTSBuildingData
@export var farm_resource: StringName = &"food"
## How far from home the bot looks for resources (meters).
@export var gather_radius: float = 45.0

@export_group("Build order")
## Opening build order, done in sequence. Empty = no fixed opening.
@export var build_order: Array[RTSAIBuildStep] = []
## Build another house when free population drops to this.
@export_range(0, 50, 1) var housing_margin: int = 4
## Most buildings of each type that trains military units.
@export_range(1, 20, 1) var max_production_buildings: int = 3
## Build another production building when this many resources are banked in total.
@export var expand_bank: int = 600

@export_group("Research")
## Techs to research first, in order.
@export var tech_priority: Array[RTSTechData] = []
## Also research every other available tech when resources allow.
@export var research_all: bool = true

@export_group("Army")
## Preferred military units. Empty = any military unit the faction can train.
@export var army_units: Array[RTSUnitData] = []
## Army size for the first attack (before the difficulty multiplier).
@export_range(1, 200, 1) var first_attack_size: int = 10
## Each following attack waits for this many times more units.
@export_range(1.0, 3.0, 0.05) var attack_growth: float = 1.2
## Retreat when the attacking army falls below this share of its starting size.
@export_range(0.0, 1.0, 0.05) var retreat_ratio: float = 0.3
## Defend when enemies come this close to any own building (meters).
@export var defend_radius: float = 18.0
## Attack the weakest enemy instead of the nearest.
@export var target_weakest: bool = false
## Workers hide in garrisonable buildings when enemies raid the base and the army
## near them is outnumbered; they come out when the threat is gone.
@export var shelter_workers: bool = true
## Share of the army that may be siege (units whose weapon only targets buildings).
## Siege is only trained once the army has [member siege_min_army] units.
@export_range(0.0, 1.0, 0.05) var siege_ratio: float = 0.15
@export_range(0, 200, 1) var siege_min_army: int = 6

@export_group("Stone")
## Defensive towers to build once the build order is done: one toward the nearest
## enemy, then at outlying drop-offs.
@export_range(0, 20, 1) var towers: int = 2
## The tower to build. Null = the cheapest faction building with a weapon that
## trains nothing and provides no population or drop-off.
@export var tower_building: RTSBuildingData
## Town centers to own in total. Extra ones go next to unclaimed resources.
@export_range(1, 10, 1) var max_town_centers: int = 2
## The expansion building. Null = the building that trains the worker and accepts
## resources (the town center).
@export var expansion_building: RTSBuildingData
## Workers needed before expanding.
@export_range(0, 200, 1) var expand_workers: int = 20

@export_group("Scouting")
## Send a unit to look at enemy start positions.
@export var scout: bool = true
## Seconds into the match before scouting.
@export var scout_delay: float = 30.0
## Scout with a worker when no military unit exists yet.
@export var scout_with_worker: bool = false

@export_group("Extensions")
## Extra [RTSAIModule] scripts to run alongside the built-in ones.
@export var custom_modules: Array[Script] = []


func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	for step in build_order:
		if step == null:
			errors.append("AI profile '%s' has an empty build order step." % display_name)
		else:
			errors.append_array(step.get_validation_errors())
	var total := 0.0
	for weight: float in gather_weights.values():
		total += weight
	if total <= 0.0:
		errors.append("AI profile '%s' has no gather weights." % display_name)
	return errors
