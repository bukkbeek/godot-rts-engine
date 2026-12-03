@tool
class_name RTSEntityData
extends Resource
## Shared data for everything a player can own: units and buildings.
##
## Do not use directly; create an [RTSUnitData] or [RTSBuildingData] .tres instead.
## The [member scene] is what gets spawned; its root must extend [RTSEntity].

@export_group("Identity")
## Unique key, e.g. [code]&"villager"[/code]. Used by modifiers, saves and the AI.
@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
## Free-form tags used by modifiers and the AI, e.g. [code]&"infantry"[/code], [code]&"economic"[/code].
@export var tags: Array[StringName] = []
## Scene instanced when this entity is created. Root must extend [RTSEntity].
@export var scene: PackedScene

@export_group("Cost")
@export var cost: RTSCost
## Seconds to train (units) or construct (buildings) at normal speed.
@export_range(0, 3600, 0.1) var build_time: float = 20.0
## Techs required before this can be trained or built.
@export var required_techs: Array[RTSTechData] = []

@export_group("Stats")
@export_range(1, 100000, 1) var max_health: float = 100.0
## Looked up against weapon damage types in [RTSDamageTable].
@export var armor_type: StringName = &"light"
## Flat damage reduction per hit (after the damage table multiplier).
@export_range(0, 1000, 0.1) var armor: float = 0.0
## Sight radius in meters (fog of war).
@export_range(0, 200, 0.1) var vision_range: float = 8.0
## Footprint radius in meters for selection, spacing and range checks.
@export_range(0.1, 50, 0.05) var radius: float = 0.5
## Weapons this entity can use. Empty = cannot attack.
@export var weapons: Array[RTSWeaponData] = []
## Added to every weapon's damage. Upgrades target this stat (e.g. "+1 attack").
@export_range(-100, 1000, 0.1) var attack_bonus: float = 0.0
## Blocks unit pathing (buildings, trees, mines). Units never block navigation.
@export var blocks_navigation: bool = false


## True for [RTSUnitData]. Overridden by subclasses.
func is_unit() -> bool:
	return false


## True for [RTSBuildingData]. Overridden by subclasses.
func is_building() -> bool:
	return false


## Returns human-readable problems with this resource (empty = valid).
## Used by tests and the editor tools.
func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	var label := String(id) if id != &"" else display_name
	if id == &"":
		errors.append("Entity '%s' has no id." % display_name)
	if scene == null:
		errors.append("Entity '%s' has no scene." % label)
	elif not scene.can_instantiate():
		errors.append("Entity '%s' scene cannot be instanced." % label)
	if cost == null:
		errors.append("Entity '%s' has no cost (use an empty RTSCost for free)." % label)
	for tech in required_techs:
		if tech == null:
			errors.append("Entity '%s' has an empty required tech slot." % label)
	for weapon in weapons:
		if weapon == null:
			errors.append("Entity '%s' has an empty weapon slot." % label)
	return errors
