@tool
class_name RTSCapRule
extends Resource
## Per-player unit and building caps that depend on the number of players.
##
## By default a shared pool of 300 is split evenly: 150 each with 2 players,
## 100 with 3 and 75 with 4. Use the override dictionaries for custom values.

## Total population shared by all players.
@export_range(1, 10000, 1) var unit_pool: int = 300
## Total buildings shared by all players.
@export_range(1, 10000, 1) var building_pool: int = 300
## player_count -> cap. Takes priority over the pool split.
@export var unit_cap_overrides: Dictionary[int, int] = {}
## player_count -> cap. Takes priority over the pool split.
@export var building_cap_overrides: Dictionary[int, int] = {}


## Population cap per player for a match with [param player_count] players.
func get_unit_cap(player_count: int) -> int:
	if unit_cap_overrides.has(player_count):
		return unit_cap_overrides[player_count]
	return unit_pool / maxi(player_count, 1)


## Building cap per player for a match with [param player_count] players.
func get_building_cap(player_count: int) -> int:
	if building_cap_overrides.has(player_count):
		return building_cap_overrides[player_count]
	return building_pool / maxi(player_count, 1)
