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
	if data != null and data.blocks_navigation:
		_add_navigation_obstacle()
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


func _add_navigation_obstacle() -> void:
	var obstacle := NavigationObstacle3D.new()
	obstacle.name = "NavigationObstacle"
	var radius := data.radius
	var points := PackedVector3Array()
	for i in 8:
		var angle := TAU * i / 8.0
		points.append(Vector3(cos(angle), 0, sin(angle)) * radius)
	obstacle.vertices = points
	obstacle.height = 3.0
	obstacle.avoidance_enabled = false
	obstacle.affect_navigation_mesh = true
	obstacle.carve_navigation_mesh = true
	add_child(obstacle)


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


## True for entities owned by an enemy of this entity's owner.
func is_enemy_of(other: RTSEntity) -> bool:
	if other == null or other == self or other.player_id < 0 or player_id < 0:
		return false
	var mine := get_player()
	return mine != null and mine.is_enemy(other.get_player())


## Returns all components (a copy).
func get_components() -> Array[RTSComponent]:
	return _components.duplicate()


## Removes the entity from the game.
func destroy() -> void:
	if _removed:
		return
	_removed = true
	removed.emit()
	queue_free()


func is_removed() -> bool:
	return _removed or is_queued_for_deletion()


## True when weapons can hit this entity: it is still in the game and out in the
## open. [RTSUnit] is not targetable while garrisoned.
func is_targetable() -> bool:
	return not is_removed()
