@tool
class_name RTSDamageTable
extends Resource
## Damage multipliers by damage type vs armor type (rock-paper-scissors balancing).
##
## [codeblock]
## multipliers = {
##     &"pierce": {&"heavy": 0.5, &"building": 0.2},
##     &"siege": {&"building": 3.0},
## }
## [/codeblock]
## Missing entries use [member default_multiplier].

## damage_type -> { armor_type -> multiplier }.
@export var multipliers: Dictionary[StringName, Dictionary] = {}
@export var default_multiplier: float = 1.0


func get_multiplier(damage_type: StringName, armor_type: StringName) -> float:
	var row: Dictionary = multipliers.get(damage_type, {})
	return float(row.get(armor_type, default_multiplier))
