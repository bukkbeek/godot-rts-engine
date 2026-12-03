@tool
class_name RTSStatModifier
extends Resource
## Changes one numeric stat of matching entities, e.g. "+20 max_health for infantry".
##
## Modifiers come from researched techs ([member RTSTechData.modifiers]) and faction
## bonuses ([member RTSFactionData.bonuses]). They are applied by
## [method RTSPlayer.get_stat]: all ADD modifiers first, then MULTIPLY, then SET.

enum Operation {
	ADD, ## base + value
	MULTIPLY, ## base * value
	SET, ## value (last one wins)
}

## Name of the numeric property on the entity data, e.g. [code]&"max_health"[/code],
## [code]&"move_speed"[/code], [code]&"gather_rate"[/code], [code]&"build_time"[/code].
@export var stat: StringName
@export var operation: Operation = Operation.ADD
@export var value: float = 0.0
## Applies to entities whose [member RTSEntityData.id] is listed. Empty = ignore this filter.
@export var target_ids: Array[StringName] = []
## Applies to entities that have at least one of these tags. Empty = ignore this filter.
@export var target_tags: Array[StringName] = []


## True when this modifier targets [param data]. With both filters empty it targets everything.
func applies_to(data: RTSEntityData) -> bool:
	if data == null:
		return false
	if target_ids.is_empty() and target_tags.is_empty():
		return true
	if not target_ids.is_empty() and target_ids.has(data.id):
		return true
	for tag: StringName in target_tags:
		if data.tags.has(tag):
			return true
	return false
