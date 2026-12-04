@tool
class_name RTSVictoryCondition
extends Resource
## Decides when a player is defeated. Extend it for custom rules.
##
## [RTSMatch] checks every condition in [member RTSMatchSettings.victory_conditions]
## about twice a second. A player is defeated as soon as any condition says so.
## The match ends when all remaining players are allies.

@export var display_name: String = ""


## Return true when [param player] has lost.
func is_defeated(_player: RTSPlayer, _rts_match: RTSMatch) -> bool:
	return false
