class_name RTSResourceSourceComponent
extends RTSComponent
## Makes an entity gatherable: trees, mines, berry bushes, farms.
##
## Put it on a neutral entity (player id -1) for map resources, or on a building
## (e.g. a farm) with [member owner_only] so only its owner can use it.

signal amount_changed(amount: int)
signal depleted

@export var resource: RTSResourceType
@export_range(0, 100000, 1) var amount: int = 100
## Multiplies the gatherer's rate (e.g. 0.8 for slow-to-mine stone).
@export_range(0.05, 10, 0.05) var gather_rate_multiplier: float = 1.0
## Only the owner (and allies) can gather. Use for farms.
@export var owner_only: bool = false
## Remove the entity when the amount reaches zero.
@export var destroy_when_depleted: bool = true


func _entity_ready() -> void:
	add_to_group(&"rts_resource_sources")


func save_state(_saver: RTSSaveGame) -> Dictionary:
	return {"amount": amount}


func load_state(state: Dictionary, _saver: RTSSaveGame) -> void:
	amount = state.get("amount", amount)
	amount_changed.emit(amount)


func resource_id() -> StringName:
	return resource.id if resource != null else &""


func is_depleted() -> bool:
	return amount <= 0


## True when [param player] may gather here now.
func can_be_gathered_by(player: RTSPlayer) -> bool:
	if is_depleted() or entity.is_removed():
		return false
	var building := entity as RTSBuilding
	if building != null and not building.is_constructed:
		return false
	if owner_only:
		return player != null and player.is_ally(entity.get_player())
	return true


## Removes up to [param requested] units and returns how many were taken.
func take(requested: int) -> int:
	var taken := mini(requested, amount)
	if taken <= 0:
		return 0
	amount -= taken
	amount_changed.emit(amount)
	if amount <= 0:
		depleted.emit()
		if destroy_when_depleted:
			entity.destroy()
	return taken
