class_name RTSSkirmish
extends RefCounted
## Starts matches from code: loads a map scene, gives its [RTSMatch] your
## [RTSMatchSettings], and swaps it in as the current scene. Remembers the last
## launch so the HUD can restart it or go back to the menu.
##
## [codeblock]
## RTSSkirmish.launch(get_tree(), "res://maps/valley.tscn", settings)
## [/codeblock]

## Scene to return to when the player leaves a match (set by [RTSSkirmishMenu]).
## Empty = leaving quits the game.
static var menu_scene_path: String = ""
## The last launched map and settings (used by [method restart]).
static var last_scene_path: String = ""
static var last_settings: RTSMatchSettings


## Loads [param scene_path], applies [param settings] to its match and makes it the
## current scene (on the next idle frame). Returns the new scene root, or null.
static func launch(tree: SceneTree, scene_path: String, settings: RTSMatchSettings) -> Node:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_error("RTSSkirmish: cannot load map '%s'." % scene_path)
		return null
	var map := packed.instantiate()
	var rts := find_match(map)
	if rts == null:
		push_error("RTSSkirmish: map '%s' has no RTSMatch." % scene_path)
		map.free()
		return null
	if settings != null:
		if rts.start_points.size() < settings.players.size():
			push_error("RTSSkirmish: map '%s' has %d start points for %d players." % [scene_path, rts.start_points.size(), settings.players.size()])
			map.free()
			return null
		rts.settings = settings
	last_scene_path = scene_path
	last_settings = settings
	_swap_scene.call_deferred(tree, map)
	return map


## Starts the last launched match again with the same settings. Without one,
## reloads the current scene.
static func restart(tree: SceneTree) -> void:
	if last_scene_path.is_empty():
		tree.paused = false
		Engine.time_scale = 1.0
		tree.reload_current_scene()
		return
	launch(tree, last_scene_path, last_settings)


## Goes back to [member menu_scene_path], or quits when there is no menu.
static func leave(tree: SceneTree) -> void:
	tree.paused = false
	Engine.time_scale = 1.0
	if menu_scene_path.is_empty():
		tree.quit()
	else:
		tree.change_scene_to_file(menu_scene_path)


## The first [RTSMatch] in [param root] (itself included), or null.
static func find_match(root: Node) -> RTSMatch:
	if root is RTSMatch:
		return root
	for child in root.get_children():
		var found := find_match(child)
		if found != null:
			return found
	return null


static func _swap_scene(tree: SceneTree, map: Node) -> void:
	tree.paused = false
	Engine.time_scale = 1.0
	var old := tree.current_scene
	if old != null:
		tree.root.remove_child(old)
		old.queue_free()
	if last_settings != null:
		Engine.time_scale = last_settings.match_speed
	tree.root.add_child(map)
	tree.current_scene = map
