@tool
extends VBoxContainer
## The "RTS" editor dock: create a unit or building in one step, and check all
## content for mistakes. Added by plugin.gd. The work is done by [RTSContentFactory].

var _tabs: TabContainer
var _kind: OptionButton
var _id_edit: LineEdit
var _name_edit: LineEdit
var _folder_edit: LineEdit
var _faction_picker: EditorResourcePicker
var _trained_at_picker: EditorResourcePicker
var _trained_at_row: Control
var _create_status: Label
var _results: Tree
var _validate_status: Label


func _ready() -> void:
	name = "RTS"
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_tabs)
	_build_create_tab()
	_build_validate_tab()


func _row(parent: Control, label_text: String, field: Control) -> Control:
	var row := VBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	row.add_child(label)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	parent.add_child(row)
	return row


func _build_create_tab() -> void:
	var page := VBoxContainer.new()
	page.name = "Create"
	page.add_theme_constant_override(&"separation", 8)
	_tabs.add_child(page)
	_kind = OptionButton.new()
	_kind.add_item("Unit")
	_kind.add_item("Building")
	_kind.item_selected.connect(func(_index: int) -> void: _trained_at_row.visible = _kind.selected == 0)
	_row(page, "Type", _kind)
	_id_edit = LineEdit.new()
	_id_edit.placeholder_text = "heavy_archer"
	_row(page, "Id (lowercase, unique in the faction)", _id_edit)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Heavy Archer"
	_row(page, "Display name", _name_edit)
	_folder_edit = LineEdit.new()
	_folder_edit.text = "res://content/"
	_row(page, "Folder (a subfolder named after the id is created)", _folder_edit)
	_faction_picker = EditorResourcePicker.new()
	_faction_picker.base_type = "RTSFactionData"
	_row(page, "Add to faction (optional)", _faction_picker)
	_trained_at_picker = EditorResourcePicker.new()
	_trained_at_picker.base_type = "RTSBuildingData"
	_trained_at_row = _row(page, "Trained at building (optional)", _trained_at_picker)
	var button := Button.new()
	button.text = "Create"
	button.pressed.connect(_on_create)
	page.add_child(button)
	_create_status = Label.new()
	_create_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_create_status)
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.modulate = Color(1, 1, 1, 0.6)
	help.text = "Then open the new scene to replace the placeholder meshes, and fill in the data's cost, health and weapons in the Inspector."
	page.add_child(help)


func _on_create() -> void:
	var id := _id_edit.text.strip_edges()
	var problem := RTSContentFactory.check_id(id)
	if problem != "":
		_create_status.text = problem
		return
	var faction := _faction_picker.edited_resource as RTSFactionData
	var created: RTSEntityData
	if _kind.selected == 0:
		created = RTSContentFactory.create_unit(id, _name_edit.text.strip_edges(), _folder_edit.text.strip_edges(),
				faction, _trained_at_picker.edited_resource as RTSBuildingData)
	else:
		created = RTSContentFactory.create_building(id, _name_edit.text.strip_edges(), _folder_edit.text.strip_edges(), faction)
	if created == null:
		_create_status.text = "Could not create '%s'. See the Output panel." % id
		return
	_create_status.text = "Created %s." % created.resource_path
	EditorInterface.get_resource_filesystem().scan()
	EditorInterface.edit_resource(created)


func _build_validate_tab() -> void:
	var page := VBoxContainer.new()
	page.name = "Validate"
	page.add_theme_constant_override(&"separation", 8)
	_tabs.add_child(page)
	var button := Button.new()
	button.text = "Check all content"
	button.pressed.connect(_on_validate)
	page.add_child(button)
	_validate_status = Label.new()
	_validate_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_validate_status)
	_results = Tree.new()
	_results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_results.hide_root = true
	_results.item_activated.connect(_on_result_activated)
	page.add_child(_results)


func _on_validate() -> void:
	_results.clear()
	var root := _results.create_item()
	var checked := RTSContentFactory.find_content().size()
	var problems := RTSContentFactory.validate_project()
	for entry in problems:
		var file_item := _results.create_item(root)
		file_item.set_text(0, entry["path"])
		file_item.set_metadata(0, entry["path"])
		for error: String in entry["errors"]:
			var error_item := _results.create_item(file_item)
			error_item.set_text(0, error)
			error_item.set_metadata(0, entry["path"])
	if problems.is_empty():
		_validate_status.text = "All %d content files are valid." % checked
	else:
		_validate_status.text = "%d of %d files have problems. Double-click to open one." % [problems.size(), checked]


func _on_result_activated() -> void:
	var item := _results.get_selected()
	if item != null and item.get_metadata(0) is String:
		EditorInterface.edit_resource(load(item.get_metadata(0)))
