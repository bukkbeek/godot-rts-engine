extends SceneTree
## Developer tool: renders an icon for every unit, building and tech (from its
## scene or icon scene) plus the command icons in defaults/icons/props/.
##
## Needs a renderer, so run it WITHOUT --headless from the project root:
##   godot --path . --script res://tools/render_icons.gd
## Then import and assign the new files (headless is fine):
##   godot --headless --path . --import
##   godot --headless --path . --script res://tools/render_icons.gd -- --assign
## In the editor, the RTS dock's Icons tab does all of this with one button.

const COMMAND_PROPS := "res://addons/rts_engine/defaults/icons/props/"
const COMMAND_ICONS := "res://addons/rts_engine/defaults/icons/"


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_cmdline_user_args().has("--assign"):
		print("render_icons: assigned %d icons" % RTSIconRenderer.assign_icons())
		quit()
		return
	if DisplayServer.get_name() == "headless":
		printerr("render_icons: needs a renderer; run without --headless.")
		quit(1)
		return
	var renderer := RTSIconRenderer.new()
	var written := await renderer.render_project(self)
	written.append_array(await renderer.render_folder(self, COMMAND_PROPS, COMMAND_ICONS))
	for path in written:
		print("  ", path)
	print("render_icons: rendered %d icons" % written.size())
	quit()

