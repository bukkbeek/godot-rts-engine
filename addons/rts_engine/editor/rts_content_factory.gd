@tool
class_name RTSContentFactory
extends RefCounted
## Creates new units and buildings from the templates, and validates content.
##
## Used by the editor dock, but plain code so you can call it from your own tools
## and tests. Each new entity gets a folder with [code]<id>.tscn[/code] (a copy of
## the template scene) and [code]<id>_data.tres[/code], and is added to a faction.

const UNIT_TEMPLATE := "res://addons/rts_engine/templates/unit_template.tscn"
const BUILDING_TEMPLATE := "res://addons/rts_engine/templates/building_template.tscn"
## Resource types checked by [method validate_project].
const VALIDATED_CLASSES := ["RTSFactionData", "RTSMatchSettings", "RTSAIProfile", "RTSEntityData", "RTSUnitData", "RTSBuildingData", "RTSTechData"]


## Returns "" when [param id] is a usable id, else the reason.
static func check_id(id: String) -> String:
	if id.is_empty():
		return "Enter an id."
	if id != id.to_snake_case() or not id.is_valid_ascii_identifier():
		return "Use lowercase letters, digits and underscores, like 'heavy_archer'."
	return ""


## Creates a unit: scene, data, and optional faction and building entries.
## Returns the new data, or null (see the error output).
static func create_unit(id: String, display_name: String, folder: String, faction: RTSFactionData = null,
		trained_at: RTSBuildingData = null, template_path: String = UNIT_TEMPLATE) -> RTSUnitData:
	var data := RTSUnitData.new()
	data.cost = RTSCost.make({&"food": 50, &"gold": 20})
	data.tags = [&"military"]
	if not _fill(data, id, display_name, folder, template_path):
		return null
	if faction != null and not faction.units.has(data):
		faction.units.append(data)
		_save_existing(faction)
	if trained_at != null and not trained_at.trains.has(data):
		trained_at.trains.append(data)
		_save_existing(trained_at)
	return data


## Creates a building: scene, data, and an optional faction entry.
static func create_building(id: String, display_name: String, folder: String, faction: RTSFactionData = null,
		template_path: String = BUILDING_TEMPLATE) -> RTSBuildingData:
	var data := RTSBuildingData.new()
	data.cost = RTSCost.make({&"wood": 100})
	data.armor_type = &"building"
	if not _fill(data, id, display_name, folder, template_path):
		return null
	if faction != null and not faction.buildings.has(data):
		faction.buildings.append(data)
		_save_existing(faction)
	return data


static func _fill(data: RTSEntityData, id: String, display_name: String, folder: String, template_path: String) -> bool:
	var problem := check_id(id)
	if problem != "":
		push_error("RTSContentFactory: " + problem)
		return false
	folder = folder.trim_suffix("/") + "/" + id
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder) if folder.begins_with("res://") else folder)
	var scene_path := "%s/%s.tscn" % [folder, id]
	var data_path := "%s/%s_data.tres" % [folder, id]
	if FileAccess.file_exists(scene_path) or FileAccess.file_exists(data_path):
		push_error("RTSContentFactory: '%s' already exists." % folder)
		return false
	var template := load(template_path) as PackedScene
	if template == null:
		push_error("RTSContentFactory: cannot load template '%s'." % template_path)
		return false
	var root := template.instantiate()
	root.name = id.to_pascal_case()
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	if ResourceSaver.save(scene, scene_path) != OK:
		push_error("RTSContentFactory: cannot save '%s'." % scene_path)
		return false
	data.id = StringName(id)
	data.display_name = display_name if display_name != "" else id.capitalize()
	data.scene = load(scene_path)
	if ResourceSaver.save(data, data_path) != OK:
		push_error("RTSContentFactory: cannot save '%s'." % data_path)
		return false
	data.take_over_path(data_path)
	return true


static func _save_existing(resource: Resource) -> void:
	if resource.resource_path != "":
		ResourceSaver.save(resource, resource.resource_path)


## Loads every content resource under [param root] and returns the ones with
## problems as [code]{path, errors}[/code] dictionaries, sorted by path.
static func validate_project(root: String = "res://") -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for path in find_content(root):
		var resource := load(path)
		if resource == null or not resource.has_method(&"get_validation_errors"):
			continue
		var errors: PackedStringArray = resource.get_validation_errors()
		if not errors.is_empty():
			results.append({"path": path, "errors": errors})
	return results


## Paths of all .tres files under [param root] whose script is one of [constant VALIDATED_CLASSES].
static func find_content(root: String = "res://") -> PackedStringArray:
	var found := PackedStringArray()
	_scan(root if root.ends_with("://") else root.trim_suffix("/"), found)
	found.sort()
	return found


static func _scan(folder: String, found: PackedStringArray) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	for sub in dir.get_directories():
		if sub.begins_with("."):
			continue
		_scan(folder.path_join(sub), found)
	for file in dir.get_files():
		if file.ends_with(".tres") and _is_content(folder.path_join(file)):
			found.append(folder.path_join(file))


static func _is_content(path: String) -> bool:
	# Read the header only; loading every resource just to check its type is slow.
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var header := file.get_line()
	for class_name_text: String in VALIDATED_CLASSES:
		if header.contains('script_class="%s"' % class_name_text):
			return true
	return false
