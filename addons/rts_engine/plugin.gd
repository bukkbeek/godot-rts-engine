@tool
extends EditorPlugin
## Editor entry point for the RTS Engine addon.
##
## The runtime needs no autoloads: every class is registered with class_name.
## Adds the "RTS" dock: create a unit or building from the templates, and check all
## content for mistakes (see editor/rts_dock.gd and [RTSContentFactory]).
##
## Project setting [code]rts_engine/editor/startup_scene[/code]: a scene the editor
## opens (in the 3D view) when the project is opened. Empty means off.

const STARTUP_SETTING := "rts_engine/editor/startup_scene"

var _dock: Control


func _enter_tree() -> void:
	_dock = preload("res://addons/rts_engine/editor/rts_dock.gd").new()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)
	if not ProjectSettings.has_setting(STARTUP_SETTING):
		ProjectSettings.set_setting(STARTUP_SETTING, "")
	ProjectSettings.set_initial_value(STARTUP_SETTING, "")
	ProjectSettings.add_property_info({"name": STARTUP_SETTING, "type": TYPE_STRING,
			"hint": PROPERTY_HINT_FILE, "hint_string": "*.tscn,*.scn"})
	# Once per editor run, so turning the plugin off and on does not jump around.
	if not Engine.has_meta(&"rts_engine_startup_done"):
		Engine.set_meta(&"rts_engine_startup_done", true)
		_open_startup_scene.call_deferred()


## Opens the startup scene and the 3D view after the editor has finished loading
## (the editor restores the last open scenes first, so this runs after that).
func _open_startup_scene() -> void:
	var path: String = ProjectSettings.get_setting(STARTUP_SETTING, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var tree := get_tree()
	var filesystem := EditorInterface.get_resource_filesystem()
	while filesystem.is_scanning():
		await tree.process_frame
	for i in 10:
		await tree.process_frame
	if not is_inside_tree():
		return
	EditorInterface.open_scene_from_path(path)
	EditorInterface.set_main_screen_editor("3D")


func _exit_tree() -> void:
	if _dock != null:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null
