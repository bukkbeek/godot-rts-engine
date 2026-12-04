@tool
class_name RTSContentCheck
extends RefCounted
## Finds and checks the project's RTS content (factions, units, buildings, techs,
## AI profiles, match settings).
##
## Plain code, so you can call it from your own tools and tests. From the command
## line: [code]godot --headless --path . --script res://tools/validate_content.gd[/code].

## Resource types checked by [method validate_project].
const VALIDATED_CLASSES := ["RTSFactionData", "RTSMatchSettings", "RTSAIProfile", "RTSEntityData", "RTSUnitData", "RTSBuildingData", "RTSTechData"]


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
