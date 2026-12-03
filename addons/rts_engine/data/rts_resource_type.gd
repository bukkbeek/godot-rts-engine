@tool
class_name RTSResourceType
extends Resource
## A gatherable/spendable resource such as food, wood, gold or stone.
##
## Create one .tres per resource and list them in [member RTSMatchSettings.resource_types].
## Costs ([RTSCost]) and players refer to resources by [member id].

## Unique key used in costs and player stockpiles, e.g. [code]&"food"[/code].
@export var id: StringName
## Name shown in the UI.
@export var display_name: String = ""
## Optional icon for the HUD.
@export var icon: Texture2D
## Color used by the HUD and debug drawing.
@export var color: Color = Color.WHITE
## Amount every player starts a match with.
@export_range(0, 100000, 1) var starting_amount: int = 200
