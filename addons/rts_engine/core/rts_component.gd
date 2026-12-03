class_name RTSComponent
extends Node
## Base class for behaviour nodes attached as direct children of an [RTSEntity].
##
## Override [method _entity_ready] for setup that needs the owning player; it runs
## after the entity has registered with the match.

## The entity this component belongs to.
var entity: RTSEntity


func _enter_tree() -> void:
	entity = get_parent() as RTSEntity
	if entity == null and not Engine.is_editor_hint():
		push_error("%s must be a direct child of an RTSEntity." % name)


## Called once the entity is registered and its player is known.
func _entity_ready() -> void:
	pass


## Called when the entity changes owner.
func _entity_owner_changed() -> void:
	pass
