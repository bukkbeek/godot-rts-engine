@tool
class_name RTSEliminationCondition
extends RTSVictoryCondition
## Defeated when the player has nothing left that counts.
##
## Default (conquest): no units and no buildings. Set [member count_units] off and
## [member required_tags] to [code][&"landmark"][/code] for "lose your town centers, lose the game".

## Living units count.
@export var count_units: bool = true
## Buildings count.
@export var count_buildings: bool = true
## Foundations (unfinished buildings) count.
@export var count_foundations: bool = false
## Only entities with at least one of these tags count. Empty = everything counts.
@export var required_tags: Array[StringName] = []


func is_defeated(player: RTSPlayer, _rts_match: RTSMatch) -> bool:
	for entity in player.get_entities():
		if counts(entity):
			return false
	return true


## True when [param entity] keeps its owner in the game.
func counts(entity: RTSEntity) -> bool:
	if not is_instance_valid(entity) or entity.is_removed():
		return false
	if entity is RTSUnit and not count_units:
		return false
	if entity is RTSBuilding:
		if not count_buildings:
			return false
		if not (entity as RTSBuilding).is_constructed and not count_foundations:
			return false
	if required_tags.is_empty():
		return true
	for tag in required_tags:
		if entity.data.tags.has(tag):
			return true
	return false
