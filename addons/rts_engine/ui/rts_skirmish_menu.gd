class_name RTSSkirmishMenu
extends Control
## The skirmish setup screen: pick a map, 2 to 4 players (faction, color, team,
## computer difficulty) and match options, then start. Built in code with the
## framework's flat theme; everything it offers comes from its exports.
##
## Make it your main scene, fill [member maps] and [member factions], and point
## [member base_settings] at match settings that hold the palette, cap rule,
## damage table, resource types, victory conditions and AI difficulties. The menu
## copies those and fills in the players.

## Maps to choose from.
@export var maps: Array[RTSMapInfo] = []
## Factions players can pick.
@export var factions: Array[RTSFactionData] = []
## Template for everything except the players (duplicated on start).
@export var base_settings: RTSMatchSettings
@export var title: String = "Skirmish"

const ROW_HEIGHT := 40.0
const COMPUTER_NAMES: PackedStringArray = ["Aldric", "Brenna", "Corvin", "Dagny", "Edwin", "Freya", "Gunnar"]
const SPEEDS: Array[float] = [1.0, 1.5, 2.0]

var theme_resource: Theme
## Current setup, one Dictionary per player: name, human, faction, color, team, difficulty.
var slots: Array[Dictionary] = []
var map_index: int = 0
var fog_mode: int = RTSMatchSettings.FogMode.NORMAL
var speed_index: int = 0

## Remembered between visits to the menu.
static var _saved: Dictionary = {}

var _rows: VBoxContainer
var _map_buttons: Array[Button] = []
var _map_description: Label
var _preview: Control
var _error_label: Label
var _start_button: Button
var _add_button: Button
var _map_starts: Array[Vector2] = []
var _map_half: Vector2 = Vector2(60, 60)


func _ready() -> void:
	RTSSkirmish.menu_scene_path = scene_file_path
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme_resource = RTSTheme.create()
	theme = theme_resource
	_load_state()
	_build()
	_select_map(map_index)


#region State

func _load_state() -> void:
	if not _saved.is_empty():
		slots.assign(_saved.get("slots", []))
		map_index = clampi(_saved.get("map", 0), 0, maxi(maps.size() - 1, 0))
		fog_mode = _saved.get("fog", fog_mode)
		speed_index = _saved.get("speed", 0)
	if slots.is_empty():
		slots.append(_new_slot(true))
		slots.append(_new_slot(false))


func _save_state() -> void:
	_saved = {"slots": slots.duplicate(true), "map": map_index, "fog": fog_mode, "speed": speed_index}


func _new_slot(human: bool) -> Dictionary:
	var used: Array[int] = []
	var used_names: Array[String] = []
	for slot in slots:
		used.append(slot.color)
		used_names.append(slot.name)
	var color := 0
	while used.has(color):
		color += 1
	var name := "You"
	if not human:
		for candidate in COMPUTER_NAMES:
			if not used_names.has(candidate):
				name = candidate
				break
	return {"name": name, "human": human, "faction": 0, "color": color, "team": 0, "difficulty": RTSPlayerSlot.Difficulty.NORMAL}


func _max_players() -> int:
	if map_index < maps.size() and maps[map_index] != null:
		return maps[map_index].max_players
	return RTSMatchSettings.MAX_PLAYERS


func _palette() -> RTSColorPalette:
	if base_settings != null and base_settings.palette != null:
		return base_settings.palette
	return RTSColorPalette.new()


## Builds the match settings from the current setup.
func build_settings() -> RTSMatchSettings:
	var settings: RTSMatchSettings = base_settings.duplicate() if base_settings != null else RTSMatchSettings.new()
	var players: Array[RTSPlayerSlot] = []
	for slot in slots:
		var player := RTSPlayerSlot.new()
		player.display_name = slot.name
		player.controller = RTSPlayerSlot.Controller.HUMAN if slot.human else RTSPlayerSlot.Controller.COMPUTER
		player.faction = factions[slot.faction] if slot.faction < factions.size() else null
		player.color_index = slot.color
		player.team = slot.team
		player.difficulty = slot.difficulty
		players.append(player)
	settings.players = players
	settings.fog_of_war = fog_mode as RTSMatchSettings.FogMode
	settings.match_speed = SPEEDS[speed_index]
	return settings


## Problems that stop the match from starting (empty = ready).
func get_setup_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if maps.is_empty():
		errors.append("No maps to play.")
		return errors
	if factions.is_empty():
		errors.append("No factions to pick.")
	var humans := 0
	for slot in slots:
		if slot.human:
			humans += 1
	if humans != 1:
		errors.append("Exactly one player must be human.")
	if slots.size() > _max_players():
		errors.append("This map holds %d players." % _max_players())
	errors.append_array(maps[map_index].get_validation_errors())
	errors.append_array(build_settings().get_validation_errors())
	return errors


## Starts the match with the current setup. Returns false if the setup is invalid.
func start_match() -> bool:
	if not get_setup_errors().is_empty():
		return false
	_save_state()
	return RTSSkirmish.launch(get_tree(), maps[map_index].scene_path, build_settings()) != null

#endregion


#region Layout

func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.075, 0.08, 0.088)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var stripe := ColorRect.new()
	stripe.color = _palette().get_color(0)
	stripe.position = Vector2.ZERO
	stripe.size = Vector2(1920, 4)
	stripe.set_anchors_preset(Control.PRESET_TOP_WIDE)
	stripe.offset_bottom = 4
	add_child(stripe)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 18)
	column.custom_minimum_size = Vector2(1360, 0)
	center.add_child(column)

	var heading := Label.new()
	heading.text = title.to_upper()
	heading.add_theme_font_size_override(&"font_size", 40)
	column.add_child(heading)
	var sub := Label.new()
	sub.text = "Choose a map, set up the players and start."
	sub.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	column.add_child(sub)

	var body := HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 18)
	column.add_child(body)
	body.add_child(_build_map_panel())
	body.add_child(_build_players_panel())

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 12)
	column.add_child(footer)
	var quit := Button.new()
	quit.text = "Quit"
	quit.custom_minimum_size = Vector2(140, 48)
	quit.pressed.connect(func() -> void: get_tree().quit())
	footer.add_child(quit)
	var load_button := Button.new()
	load_button.name = "LoadGame"
	load_button.text = "Load saved game"
	load_button.custom_minimum_size = Vector2(200, 48)
	load_button.disabled = not RTSSaveGame.has_save(RTSHud.QUICK_SAVE)
	load_button.tooltip_text = "Continue the match saved from the pause menu."
	load_button.pressed.connect(func() -> void:
		if RTSSaveGame.load_match(get_tree(), RTSHud.QUICK_SAVE) == null:
			_error_label.text = "The saved game could not be loaded.")
	footer.add_child(load_button)
	_error_label = Label.new()
	_error_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_error_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_error_label.add_theme_color_override(&"font_color", RTSTheme.BAD)
	footer.add_child(_error_label)
	_start_button = Button.new()
	_start_button.text = "Start match"
	_start_button.custom_minimum_size = Vector2(220, 48)
	_start_button.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_LARGE)
	_start_button.pressed.connect(start_match)
	footer.add_child(_start_button)


func _panel(min_size: Vector2) -> Array:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	panel.add_theme_stylebox_override(&"panel", RTSTheme.flat_box(RTSTheme.BACKGROUND, RTSTheme.PANEL_BORDER, 1, 16))
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 10)
	panel.add_child(box)
	return [panel, box]


func _caption(text: String) -> Label:
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_SMALL)
	label.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	return label


func _build_map_panel() -> Control:
	var parts := _panel(Vector2(400, 620))
	var box: VBoxContainer = parts[1]
	box.add_child(_caption("Map"))
	for i in maps.size():
		var button := Button.new()
		button.text = maps[i].display_name if maps[i] != null else "?"
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 40)
		button.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE)
		var index := i
		button.pressed.connect(func() -> void: _select_map(index))
		box.add_child(button)
		_map_buttons.append(button)
	_preview = Control.new()
	_preview.custom_minimum_size = Vector2(366, 230)
	_preview.draw.connect(_draw_preview)
	box.add_child(_preview)
	_map_description = Label.new()
	_map_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_map_description.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	_map_description.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_SMALL)
	box.add_child(_map_description)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	box.add_child(_caption("Options"))
	box.add_child(_option_row("Fog of war", ["Off", "Normal", "Explored"], fog_mode,
			func(index: int) -> void: fog_mode = index))
	var speed_names: Array = []
	for speed in SPEEDS:
		speed_names.append("%sx" % String.num(speed, 1).trim_suffix(".0"))
	box.add_child(_option_row("Game speed", speed_names, speed_index,
			func(index: int) -> void: speed_index = index))
	return parts[0]


func _option_row(label_text: String, options: Array, selected: int, on_change: Callable) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var option := OptionButton.new()
	for entry: String in options:
		option.add_item(entry)
	option.select(selected)
	option.custom_minimum_size = Vector2(150, 36)
	option.item_selected.connect(on_change)
	row.add_child(option)
	return row


func _build_players_panel() -> Control:
	var parts := _panel(Vector2(942, 620))
	var box: VBoxContainer = parts[1]
	box.add_child(_caption("Players"))
	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 8)
	for entry: Array in [["", 10], ["Name", 180], ["Player", 130], ["Faction", 160], ["Color", 140], ["Team", 90], ["Difficulty", 120]]:
		var label := _caption(entry[0])
		label.custom_minimum_size = Vector2(entry[1], 0)
		header.add_child(label)
	box.add_child(header)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override(&"separation", 6)
	box.add_child(_rows)
	_add_button = Button.new()
	_add_button.text = "+  Add computer player"
	_add_button.custom_minimum_size = Vector2(240, 40)
	_add_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_add_button.pressed.connect(func() -> void:
		slots.append(_new_slot(false))
		_refresh())
	box.add_child(_add_button)
	var hint := Label.new()
	hint.text = "Players on the same team are allies and win together. \"–\" plays for themselves."
	hint.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	hint.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_SMALL)
	box.add_child(hint)
	return parts[0]


func _swatch(color: Color) -> ImageTexture:
	var image := Image.create_empty(14, 14, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _build_row(index: int) -> Control:
	var slot: Dictionary = slots[index]
	var palette := _palette()
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)

	var bar := ColorRect.new()
	bar.color = palette.get_color(slot.color)
	bar.custom_minimum_size = Vector2(10, ROW_HEIGHT)
	row.add_child(bar)

	var name_edit := LineEdit.new()
	name_edit.text = slot.name
	name_edit.max_length = 20
	name_edit.custom_minimum_size = Vector2(180, ROW_HEIGHT)
	name_edit.text_changed.connect(func(text: String) -> void: slot.name = text)
	row.add_child(name_edit)

	var who := OptionButton.new()
	who.add_item("Human")
	who.add_item("Computer")
	who.select(0 if slot.human else 1)
	who.custom_minimum_size = Vector2(130, ROW_HEIGHT)
	who.item_selected.connect(func(item: int) -> void:
		slot.human = item == 0
		if slot.human:
			for other in slots:
				if other != slot:
					other.human = false
		_refresh())
	row.add_child(who)

	var faction := OptionButton.new()
	for data in factions:
		faction.add_item(data.display_name if data != null and not data.display_name.is_empty() else String(data.id) if data != null else "?")
	if slot.faction < factions.size():
		faction.select(slot.faction)
	faction.custom_minimum_size = Vector2(160, ROW_HEIGHT)
	faction.item_selected.connect(func(item: int) -> void: slot.faction = item)
	row.add_child(faction)

	var color := OptionButton.new()
	for c in palette.size():
		color.add_icon_item(_swatch(palette.get_color(c)), palette.get_color_name(c))
	color.select(clampi(slot.color, 0, palette.size() - 1))
	color.custom_minimum_size = Vector2(140, ROW_HEIGHT)
	color.item_selected.connect(func(item: int) -> void:
		for other in slots:
			if other != slot and other.color == item:
				other.color = slot.color
		slot.color = item
		_refresh())
	row.add_child(color)

	var team := OptionButton.new()
	team.add_item("–")
	for t in range(1, RTSMatchSettings.MAX_PLAYERS + 1):
		team.add_item(str(t))
	team.select(slot.team)
	team.custom_minimum_size = Vector2(90, ROW_HEIGHT)
	team.item_selected.connect(func(item: int) -> void:
		slot.team = item
		_validate())
	row.add_child(team)

	var difficulty := OptionButton.new()
	for level in ["Easy", "Normal", "Hard", "Expert"]:
		difficulty.add_item(level)
	difficulty.select(slot.difficulty)
	difficulty.custom_minimum_size = Vector2(120, ROW_HEIGHT)
	difficulty.disabled = slot.human
	difficulty.item_selected.connect(func(item: int) -> void: slot.difficulty = item)
	row.add_child(difficulty)

	var remove := Button.new()
	remove.text = "✕"
	remove.tooltip_text = "Remove this player"
	remove.custom_minimum_size = Vector2(ROW_HEIGHT, ROW_HEIGHT)
	remove.disabled = slots.size() <= RTSMatchSettings.MIN_PLAYERS
	remove.pressed.connect(func() -> void:
		slots.remove_at(index)
		_refresh())
	row.add_child(remove)
	return row


func _select_map(index: int) -> void:
	if maps.is_empty():
		_refresh()
		return
	map_index = clampi(index, 0, maps.size() - 1)
	for i in _map_buttons.size():
		_map_buttons[i].button_pressed = i == map_index
	var info := maps[map_index]
	_map_description.text = "%s\nUp to %d players." % [info.description, info.max_players] if not info.description.is_empty() else "Up to %d players." % info.max_players
	_read_map_layout(info)
	while slots.size() > info.max_players:
		slots.pop_back()
	_refresh()


## Reads start points and size from the map scene for the preview.
func _read_map_layout(info: RTSMapInfo) -> void:
	_map_starts.clear()
	var packed := load(info.scene_path) as PackedScene if ResourceLoader.exists(info.scene_path) else null
	if packed == null:
		return
	var root := packed.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
	var rts := RTSSkirmish.find_match(root)
	if rts != null:
		_map_half = rts.map_half_size
		for point in rts.start_points:
			if point != null:
				var p := point.position
				var parent := point.get_parent() as Node3D
				while parent != null:
					p = parent.transform * p
					parent = parent.get_parent() as Node3D
				_map_starts.append(Vector2(p.x, p.z))
	root.free()


func _draw_preview() -> void:
	var area := Rect2(Vector2.ZERO, _preview.size)
	var side := minf(area.size.x, area.size.y)
	var rect := Rect2(area.position + Vector2((area.size.x - side) * 0.5, 0), Vector2(side, side))
	_preview.draw_rect(rect, Color(0.2, 0.22, 0.2))
	_preview.draw_rect(rect, RTSTheme.PANEL_BORDER, false, 1.0)
	var palette := _palette()
	for i in _map_starts.size():
		var uv := (_map_starts[i] + _map_half) / (_map_half * 2.0)
		var point := rect.position + uv * rect.size
		var occupied := i < slots.size()
		var color := palette.get_color(slots[i].color) if occupied else Color(0.4, 0.42, 0.44)
		var marker := Rect2(point - Vector2(9, 9), Vector2(18, 18))
		_preview.draw_rect(marker, color)
		_preview.draw_rect(marker, Color(0.05, 0.05, 0.05), false, 1.0)
		var font := get_theme_default_font()
		_preview.draw_string(font, point + Vector2(-4, 5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.05, 0.05, 0.05) if occupied else RTSTheme.TEXT)


func _refresh() -> void:
	if _rows == null:
		return
	for child in _rows.get_children():
		child.queue_free()
	for i in slots.size():
		_rows.add_child(_build_row(i))
	_add_button.disabled = slots.size() >= _max_players()
	_preview.queue_redraw()
	_validate()


func _validate() -> void:
	var errors := get_setup_errors()
	_error_label.text = errors[0] if not errors.is_empty() else ""
	_start_button.disabled = not errors.is_empty()

#endregion
