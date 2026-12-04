@tool
extends EditorPlugin
## Editor entry point for the RTS Engine addon.
##
## The runtime needs no autoloads: every class is registered with class_name.
## Adds the "RTS" dock: create a unit or building from the templates, and check all
## content for mistakes (see editor/rts_dock.gd and [RTSContentFactory]).

var _dock: Control


func _enter_tree() -> void:
	_dock = preload("res://addons/rts_engine/editor/rts_dock.gd").new()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)


func _exit_tree() -> void:
	if _dock != null:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null
