class_name RTSSaveGame
extends RefCounted
## Saves and loads a running match.
##
## A save is two files: [code]<name>.rtssave[/code] (the match state as Godot text,
## readable and diffable) and [code]<name>.settings.tres[/code] (the match settings).
## It keeps the map, time, every player's resources, techs and defeat, every
## entity (data, owner, place, health, construction, production queue, carried
## load, orders, garrison), resource amounts, explored fog, and the bots' progress.
## Components add their own state with [method RTSComponent.save_state].
##
## [codeblock]
## RTSSaveGame.save_match(RTSMatch.current, "quicksave")
## RTSSaveGame.load_match(get_tree(), "quicksave")
## [/codeblock]

const FOLDER := "user://saves/"
const VERSION := 1

## Entities in save order (index = id used inside the save).
var entities: Array = []
var _index: Dictionary = {}


#region Saving

## Saves [param rts] under [param save_name] in [constant FOLDER]. Returns OK or an error.
static func save_match(rts: RTSMatch, save_name: String) -> Error:
	if rts == null:
		return ERR_UNCONFIGURED
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	var saver := RTSSaveGame.new()
	var state := saver.capture(rts)
	var settings := rts.settings.duplicate() as RTSMatchSettings
	var error := ResourceSaver.save(settings, settings_path(save_name))
	if error != OK:
		return error
	state["settings"] = settings_path(save_name)
	var file := FileAccess.open(save_path(save_name), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(var_to_str(state))
	return OK


static func save_path(save_name: String) -> String:
	return FOLDER + save_name + ".rtssave"


static func settings_path(save_name: String) -> String:
	return FOLDER + save_name + ".settings.tres"


static func has_save(save_name: String) -> bool:
	return FileAccess.file_exists(save_path(save_name)) and FileAccess.file_exists(settings_path(save_name))


## The index of [param entity] in this save, or -1.
func entity_index(entity: Variant) -> int:
	if entity == null or not is_instance_valid(entity):
		return -1
	return _index.get(entity, -1)


## The entity with [param index] while loading, or null.
func entity_at(index: int) -> RTSEntity:
	if index < 0 or index >= entities.size():
		return null
	var entity: Variant = entities[index]
	return entity if is_instance_valid(entity) else null


## The whole match as a Dictionary of plain values.
func capture(rts: RTSMatch) -> Dictionary:
	entities.clear()
	_index.clear()
	for entity in rts.get_entities():
		if entity.is_removed() or entity.data == null or entity.data.resource_path.is_empty():
			continue
		_index[entity] = entities.size()
		entities.append(entity)
	var players: Array = []
	for player in rts.players:
		var techs: Array[String] = []
		for id in player.get_researched_tech_ids():
			var tech := _find_tech(player, id)
			if tech != null:
				techs.append(tech.resource_path)
		var ai_state := {}
		var ai: RTSAIController = rts.ai_controllers.get(player.player_id)
		if ai != null:
			ai_state = {"step": ai.builder.step_index, "waves": ai.military.waves,
					"profile": ai.profile.resource_path if ai.profile != null else ""}
		players.append({"resources": player.get_resources(), "techs": techs,
				"defeated": player.is_defeated, "ai": ai_state})
	var saved_entities: Array = []
	for entity: RTSEntity in entities:
		saved_entities.append(_capture_entity(entity))
	var state := {
		"version": VERSION,
		"map": _map_path(rts),
		"elapsed": rts.elapsed,
		"players": players,
		"entities": saved_entities,
	}
	if rts.fog != null and rts.fog.explored_image != null:
		state["explored"] = rts.fog.explored_image.save_png_to_buffer()
	return state


func _capture_entity(entity: RTSEntity) -> Dictionary:
	var saved := {
		"data": entity.data.resource_path,
		"player": entity.player_id,
		"position": entity.global_position,
		"yaw": entity.rotation.y,
	}
	var building := entity as RTSBuilding
	if building != null:
		saved["constructed"] = building.is_constructed
		saved["progress"] = building.construction_progress
		var inside: Array[int] = []
		for unit in building.garrison:
			inside.append(entity_index(unit))
		saved["garrison"] = inside
	var unit := entity as RTSUnit
	if unit != null:
		var orders: Array = []
		if unit.current_order != null:
			orders.append(_capture_order(unit.current_order))
		for order in unit.get_queued_orders():
			orders.append(_capture_order(order))
		saved["orders"] = orders
	var components := {}
	for component in entity.get_components():
		var component_state := component.save_state(self)
		if not component_state.is_empty():
			components[String(component.name)] = component_state
	saved["components"] = components
	return saved


func _capture_order(order: RTSOrder) -> Dictionary:
	return {"type": order.type, "position": order.position, "target": entity_index(order.target)}


static func _find_tech(player: RTSPlayer, id: StringName) -> RTSTechData:
	if player.faction == null:
		return null
	for tech in player.faction.techs:
		if tech != null and tech.id == id:
			return tech
	return null


static func _map_path(rts: RTSMatch) -> String:
	var node: Node = rts
	while node != null:
		if not node.scene_file_path.is_empty() and node.get_parent() == rts.get_tree().root:
			return node.scene_file_path
		node = node.get_parent()
	return RTSSkirmish.last_scene_path

#endregion


#region Loading

## Loads [param save_name] and makes it the current scene (on the next idle frame).
## Returns the new scene root, or null when the save cannot be read.
static func load_match(tree: SceneTree, save_name: String) -> Node:
	var state := read_state(save_name)
	if state.is_empty():
		return null
	var settings := load_settings(save_name)
	var map_path: String = state.get("map", "")
	if settings == null or not ResourceLoader.exists(map_path):
		push_error("RTSSaveGame: save '%s' has no settings or map." % save_name)
		return null
	var map := (load(map_path) as PackedScene).instantiate()
	var rts := RTSSkirmish.find_match(map)
	if rts == null:
		map.free()
		return null
	# Saved entities replace the map's own (trees, mines, placed buildings).
	_remove_entities(map)
	rts.settings = settings
	rts.spawn_starting_entities = false
	rts.restore_state = state
	RTSSkirmish.last_scene_path = map_path
	RTSSkirmish.last_settings = settings
	RTSSkirmish._swap_scene.call_deferred(tree, map)
	return map


## The match settings stored with [param save_name], or null. Always read from disk: the
## slot may have been overwritten since it was last loaded.
static func load_settings(save_name: String) -> RTSMatchSettings:
	var path := settings_path(save_name)
	if not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as RTSMatchSettings


## The saved state as a Dictionary, or empty when missing or unreadable.
static func read_state(save_name: String) -> Dictionary:
	if not FileAccess.file_exists(save_path(save_name)):
		return {}
	var text := FileAccess.get_file_as_string(save_path(save_name))
	var value: Variant = str_to_var(text)
	if not value is Dictionary or (value as Dictionary).get("version", 0) > VERSION:
		push_error("RTSSaveGame: '%s' is not a readable save." % save_name)
		return {}
	return value


static func _remove_entities(node: Node) -> void:
	for child in node.get_children():
		if child is RTSEntity:
			node.remove_child(child)
			child.free()
		else:
			_remove_entities(child)


## Rebuilds the match from [param state]. Called by [RTSMatch] when it starts.
func apply(rts: RTSMatch, state: Dictionary) -> void:
	rts.elapsed = state.get("elapsed", 0.0)
	var players: Array = state.get("players", [])
	for i in mini(players.size(), rts.players.size()):
		var player := rts.players[i]
		var saved: Dictionary = players[i]
		var resources: Dictionary = saved.get("resources", {})
		for id: StringName in resources:
			player.add_resource(id, int(resources[id]) - player.get_resource(id))
		for path: String in saved.get("techs", []):
			if ResourceLoader.exists(path):
				player.add_tech(load(path))
	# Spawn first, then restore links between entities.
	entities.clear()
	var saved_entities: Array = state.get("entities", [])
	for saved: Dictionary in saved_entities:
		var data := load(saved["data"]) as RTSEntityData if ResourceLoader.exists(saved["data"]) else null
		var entity: RTSEntity = null
		if data != null:
			entity = rts.spawn_entity(data, saved["player"], saved["position"], saved.get("yaw", 0.0), null, saved.get("constructed", true))
		entities.append(entity)
		if entity is RTSBuilding and not saved.get("constructed", true):
			(entity as RTSBuilding).construction_progress = saved.get("progress", 0.0)
	for i in saved_entities.size():
		var entity := entity_at(i)
		if entity == null:
			continue
		var saved: Dictionary = saved_entities[i]
		var components: Dictionary = saved.get("components", {})
		for component in entity.get_components():
			if components.has(String(component.name)):
				component.load_state(components[String(component.name)], self)
	for i in saved_entities.size():
		var building := entity_at(i) as RTSBuilding
		if building == null:
			continue
		for index: int in saved_entities[i].get("garrison", []):
			var unit := entity_at(index) as RTSUnit
			if unit != null:
				building.garrison_unit(unit)
	for i in saved_entities.size():
		var unit := entity_at(i) as RTSUnit
		if unit == null or unit.is_garrisoned():
			continue
		for saved_order: Dictionary in saved_entities[i].get("orders", []):
			var order := RTSOrder.new()
			order.type = saved_order.get("type", RTSOrder.Type.MOVE)
			order.position = saved_order.get("position", Vector3.ZERO)
			order.target = entity_at(saved_order.get("target", -1))
			if order.has_valid_target():
				unit.issue(order, true)
	for i in mini(players.size(), rts.players.size()):
		if players[i].get("defeated", false):
			rts.players[i].is_defeated = true
	if state.has("explored"):
		_restore_fog.call_deferred(rts, state["explored"])


## Restores the bots' progress. Called by [RTSMatch] after the AI is created.
func apply_ai(rts: RTSMatch, state: Dictionary) -> void:
	var players: Array = state.get("players", [])
	for ai: RTSAIController in rts.ai_controllers.values():
		if ai.player_id >= players.size():
			continue
		var saved: Dictionary = players[ai.player_id].get("ai", {})
		if saved.is_empty():
			continue
		var profile_path: String = saved.get("profile", "")
		if not profile_path.is_empty() and ResourceLoader.exists(profile_path):
			ai.profile = load(profile_path)
		ai.builder.step_index = saved.get("step", 0)
		ai.military.waves = saved.get("waves", 0)
		if rts.players[ai.player_id].is_defeated:
			ai.set_active(false)


static func _restore_fog(rts: RTSMatch, png: PackedByteArray) -> void:
	if not is_instance_valid(rts) or rts.fog == null or rts.fog.explored_image == null:
		return
	var image := Image.new()
	if image.load_png_from_buffer(png) != OK or image.get_size() != rts.fog.explored_image.get_size():
		return
	image.convert(rts.fog.explored_image.get_format())
	rts.fog.explored_image.copy_from(image)
	rts.fog.refresh()

#endregion
