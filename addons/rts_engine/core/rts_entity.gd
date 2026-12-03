class_name RTSEntity
extends Node3D
## Base class for anything a player can own. Use [RTSUnit] or [RTSBuilding] as scene roots.
##
## An entity is data ([member data]) plus behaviour from child [RTSComponent] nodes.
## It registers itself with [member RTSMatch.current] when it enters the tree.

## Emitted after the entity registered and all components are set up.
signal entity_ready
signal owner_changed
## Emitted just before the entity is removed from the game.
signal removed

@export var data: RTSEntityData
## Owning player index. -1 = neutral.
@export_range(-1, 7, 1) var player_id: int = 0

var _components: Array[RTSComponent] = []
var _registered_match: RTSMatch
var _removed: bool = false


func _ready() -> void:
	add_to_group(&"rts_entities")
	for child in get_children():
		if child is RTSComponent:
			_components.append(child)
	owner_changed.connect(_on_owner_changed)
	if RTSMatch.current != null:
		_register(RTSMatch.current)
	else:
		_register_deferred.call_deferred()


func _register_deferred() -> void:
	if RTSMatch.current == null:
		push_warning("%s: no RTSMatch running; entity is not registered." % name)
		_finish_setup()
		return
	_register(RTSMatch.current)


func _register(rts_match: RTSMatch) -> void:
	_registered_match = rts_match
	rts_match.register_entity(self)
	_finish_setup()


func _finish_setup() -> void:
	for component in _components:
		component._entity_ready()
	entity_ready.emit()


func _exit_tree() -> void:
	if _registered_match != null:
		_registered_match.unregister_entity(self)
		_registered_match = null


func _on_owner_changed() -> void:
	for component in _components:
		component._entity_owner_changed()


## The owning [RTSPlayer], or null for neutral entities.
func get_player() -> RTSPlayer:
	if RTSMatch.current == null:
		return null
	return RTSMatch.current.get_player(player_id)


## Returns the first component that is an instance of [param type], e.g.
## [code]get_component(RTSHealthComponent)[/code].
func get_component(type: Script) -> RTSComponent:
	for component in _components:
		if is_instance_of(component, type):
			return component
	return null


func has_component(type: Script) -> bool:
	return get_component(type) != null


## Returns [param stat] from [member data] after the owner's bonuses and techs.
func get_stat(stat: StringName) -> float:
	var player := get_player()
	if player != null:
		return player.get_stat(data, stat)
	var value: Variant = data.get(stat) if data != null else null
	return float(value) if value != null else 0.0


## Removes the entity from the game.
func destroy() -> void:
	if _removed:
		return
	_removed = true
	removed.emit()
	queue_free()


func is_removed() -> bool:
	return _removed or is_queued_for_deletion()
