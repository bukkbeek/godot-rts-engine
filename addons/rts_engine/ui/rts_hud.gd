class_name RTSHud
extends CanvasLayer
## The in-game HUD for the local player, built entirely in code from the match data:
## a resource bar with every player's color and status, a selection panel, a command
## card, the production queue, and a victory or defeat screen at the end.
## Flat panels with sharp corners, laid out for 1920x1080.

## Emitted when the player picks Restart or Quit on the end screen. If nothing is
## connected the HUD restarts the match ([method RTSSkirmish.restart]) or leaves it
## ([method RTSSkirmish.leave]: back to the menu, or quit) itself.
signal end_screen_action(action: StringName)

@export var controller: RTSPlayerController

const CARD_COLUMNS := 5
const CARD_BUTTON_SIZE := Vector2(104, 64)
const MINIMAP_SIZE := 220.0
## Folder with the command icons (rendered by RTSIconRenderer from defaults/icons/props/).
const COMMAND_ICON_FOLDER := "res://addons/rts_engine/defaults/icons/"
## Game speeds the player can pick (Engine.time_scale).
const SPEEDS: Array[float] = [0.5, 1.0, 1.5, 2.0, 3.0]
## Save slot used by the pause menu's Save game and Load game.
const QUICK_SAVE := "quicksave"

## The minimap in the bottom-left corner.
var minimap: RTSMinimap

var theme: Theme
var _root: Control
var _resource_labels: Dictionary[StringName, Label] = {}
var _population_label: Label
var _time_label: Label
var _selection_box: VBoxContainer
var _card_grid: GridContainer
var _queue_box: HBoxContainer
var _notice: Label
var _notice_time: float = 0.0
var _overlay: RTSWorldOverlay
var _dynamic_labels: Array = []
var _queue_production: RTSProductionComponent
var _card_signature: String = ""
var _player_labels: Dictionary[int, Label] = {}
var _end_panel: Control
var _pause_panel: Control
var _speed_label: Label
var _speed_buttons: Array[Button] = []
var _paused_by_key: bool = false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	RTSInput.ensure_actions()
	if controller == null:
		push_error("RTSHud needs a controller.")
		return
	_build.call_deferred()


func _build() -> void:
	var player := controller.get_player()
	var accent := player.color if player != null else Color(0.29, 0.47, 0.76)
	theme = RTSTheme.create(accent)
	_root = Control.new()
	_root.name = "HudRoot"
	_root.theme = theme
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	_overlay = RTSWorldOverlay.new()
	_overlay.controller = controller
	_overlay.accent = accent
	_root.add_child(_overlay)

	_build_top_bar(player)
	_build_bottom()
	_notice = Label.new()
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_LARGE)
	_notice.add_theme_color_override(&"font_color", RTSTheme.TEXT)
	_notice.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	_notice.add_theme_constant_override(&"outline_size", 4)
	_notice.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_notice.position = Vector2(-400, -290)
	_notice.size = Vector2(800, 32)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_notice)

	controller.selection_changed.connect(func(_s: Array[RTSEntity]) -> void: _refresh_selection())
	controller.notified.connect(show_notice)
	if player != null:
		player.resources_changed.connect(func(_id: StringName, _amount: int) -> void: _refresh_resources())
		player.population_changed.connect(func(_used: int, _cap: int) -> void: _refresh_resources())
		player.tech_researched.connect(func(_tech: RTSTechData) -> void: _card_signature = "")
	if RTSMatch.current != null:
		RTSMatch.current.player_defeated.connect(_on_player_defeated)
		RTSMatch.current.match_ended.connect(show_end_screen)
	_refresh_resources()
	_refresh_selection()


func show_notice(message: String) -> void:
	if _notice == null or message == "":
		return
	_notice.text = message
	_notice.modulate.a = 1.0
	_notice_time = 2.5


func _process(delta: float) -> void:
	if _root == null:
		return
	if _notice_time > 0.0:
		_notice_time -= delta / maxf(Engine.time_scale, 0.001)
		_notice.modulate.a = clampf(_notice_time / 0.5, 0.0, 1.0)
	var elapsed := RTSMatch.current.elapsed if RTSMatch.current != null else 0.0
	_time_label.text = _format_time(elapsed)
	if get_tree().paused:
		_speed_label.text = "Paused"
	elif is_equal_approx(Engine.time_scale, 1.0):
		_speed_label.text = ""
	else:
		_speed_label.text = "%sx" % String.num(Engine.time_scale, 1).trim_suffix(".0")
	# Updaters are bound methods, not lambdas: a lambda that captured a freed
	# entity or label errors before its body can check. They return false once
	# something they show is gone, and are dropped.
	for i in range(_dynamic_labels.size() - 1, -1, -1):
		if not (_dynamic_labels[i] as Callable).call():
			_dynamic_labels.remove_at(i)
	var signature := _compute_card_signature()
	if signature != _card_signature:
		_card_signature = signature
		_rebuild_card()


#region Top bar

func _build_top_bar(player: RTSPlayer) -> void:
	var bar := PanelContainer.new()
	bar.name = "TopBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, 40)
	bar.add_theme_stylebox_override(&"panel", RTSTheme.flat_box(RTSTheme.BACKGROUND, RTSTheme.PANEL_BORDER, 0, 8))
	_root.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 28)
	bar.add_child(row)
	if RTSMatch.current != null:
		for res in RTSMatch.current.settings.resource_types:
			row.add_child(_resource_item(res))
	_population_label = Label.new()
	row.add_child(_population_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_speed_label = Label.new()
	_speed_label.add_theme_color_override(&"font_color", RTSTheme.TEXT)
	row.add_child(_speed_label)
	_time_label = Label.new()
	_time_label.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	row.add_child(_time_label)
	if RTSMatch.current == null:
		return
	# Every player: color, name, and whether they are you, an ally or an enemy.
	for other in RTSMatch.current.players:
		var item := HBoxContainer.new()
		item.add_theme_constant_override(&"separation", 6)
		var swatch := ColorRect.new()
		swatch.color = other.color
		swatch.custom_minimum_size = Vector2(12, 12)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item.add_child(swatch)
		var name_label := Label.new()
		name_label.text = other.get_display_name()
		if player != null and other != player:
			name_label.add_theme_color_override(&"font_color", RTSTheme.TEXT if player.is_ally(other) else RTSTheme.TEXT_DIM)
			name_label.tooltip_text = "Ally" if player.is_ally(other) else "Enemy"
			name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		item.add_child(name_label)
		row.add_child(item)
		_player_labels[other.player_id] = name_label
	var menu_button := Button.new()
	menu_button.text = "Menu (F10)"
	menu_button.custom_minimum_size = Vector2(96, 0)
	menu_button.focus_mode = Control.FOCUS_NONE
	menu_button.pressed.connect(toggle_pause_menu)
	row.add_child(menu_button)


func _resource_item(res: RTSResourceType) -> Control:
	var item := HBoxContainer.new()
	item.add_theme_constant_override(&"separation", 8)
	var swatch := ColorRect.new()
	swatch.color = res.color
	swatch.custom_minimum_size = Vector2(12, 12)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	item.add_child(swatch)
	var label := Label.new()
	label.custom_minimum_size = Vector2(110, 0)
	item.add_child(label)
	_resource_labels[res.id] = label
	return item


func _refresh_resources() -> void:
	var player := controller.get_player()
	if player == null or _population_label == null:
		return
	for res_id: StringName in _resource_labels:
		_resource_labels[res_id].text = "%s  %d" % [String(res_id).capitalize(), player.get_resource(res_id)]
	var used := player.population_used + player.population_reserved
	_population_label.text = "Population  %d / %d" % [used, player.get_population_capacity()]
	_population_label.add_theme_color_override(&"font_color", RTSTheme.BAD if used >= player.get_population_capacity() else RTSTheme.TEXT)

#endregion


#region Match end

func _format_time(seconds: float) -> String:
	return "%02d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func _on_player_defeated(defeated: RTSPlayer) -> void:
	if _player_labels.has(defeated.player_id):
		var label := _player_labels[defeated.player_id]
		label.text = defeated.get_display_name() + "  (defeated)"
		label.add_theme_color_override(&"font_color", RTSTheme.TEXT_DISABLED)
	if defeated == controller.get_player():
		show_notice("You have been defeated")
	else:
		show_notice("%s has been defeated" % defeated.get_display_name())


## Shows the victory or defeat panel. Called when the match ends.
func show_end_screen(winners: Array[RTSPlayer]) -> void:
	if _root == null or _end_panel != null:
		return
	var player := controller.get_player()
	var won := player != null and winners.has(player)
	_end_panel = PanelContainer.new()
	_end_panel.name = "EndScreen"
	_end_panel.add_theme_stylebox_override(&"panel", RTSTheme.flat_box(RTSTheme.BACKGROUND, RTSTheme.PANEL_BORDER, 1, 28))
	_end_panel.set_anchors_preset(Control.PRESET_CENTER)
	_end_panel.custom_minimum_size = Vector2(520, 0)
	_end_panel.position = Vector2(-260, -150)
	_root.add_child(_end_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 14)
	_end_panel.add_child(column)
	var title := Label.new()
	title.text = "Victory" if won else "Defeat"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 44)
	title.add_theme_color_override(&"font_color", RTSTheme.GOOD if won else RTSTheme.BAD)
	column.add_child(title)
	var names := PackedStringArray()
	for winner in winners:
		names.append(winner.get_display_name())
	var detail := Label.new()
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	var elapsed := RTSMatch.current.elapsed if RTSMatch.current != null else 0.0
	detail.text = "%s  ·  %s" % ["Winners: " + ", ".join(names) if not names.is_empty() else "Draw", _format_time(elapsed)]
	column.add_child(detail)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", 10)
	column.add_child(buttons)
	for entry: Array in [["Keep watching", &"close"], ["Restart", &"restart"], [_leave_text(), &"quit"]]:
		var button := Button.new()
		button.text = entry[0]
		button.custom_minimum_size = Vector2(140, 44)
		var action: StringName = entry[1]
		button.pressed.connect(func() -> void: _on_end_action(action))
		buttons.add_child(button)


func _on_end_action(action: StringName) -> void:
	if action == &"save":
		var error := RTSSaveGame.save_match(RTSMatch.current, QUICK_SAVE)
		show_notice("Game saved" if error == OK else "Could not save (%s)" % error_string(error))
		_close_pause_menu()
		return
	if action == &"load":
		if RTSSaveGame.load_match(get_tree(), QUICK_SAVE) == null:
			show_notice("The saved game could not be loaded")
		return
	if action == &"close":
		if _end_panel != null:
			_end_panel.queue_free()
		_close_pause_menu()
		return
	if end_screen_action.get_connections().is_empty():
		if action == &"restart":
			RTSSkirmish.restart(get_tree())
		elif action == &"quit":
			RTSSkirmish.leave(get_tree())
	else:
		end_screen_action.emit(action)

#endregion


#region Bottom panels

func _build_bottom() -> void:
	var minimap_panel := PanelContainer.new()
	minimap_panel.name = "MinimapPanel"
	minimap_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	minimap_panel.custom_minimum_size = Vector2(MINIMAP_SIZE, MINIMAP_SIZE)
	minimap_panel.position = Vector2(0, -MINIMAP_SIZE)
	minimap_panel.add_theme_stylebox_override(&"panel", RTSTheme.flat_box(RTSTheme.BACKGROUND, RTSTheme.PANEL_BORDER, 1, 6))
	_root.add_child(minimap_panel)
	minimap = RTSMinimap.new()
	minimap.name = "Minimap"
	minimap.controller = controller
	minimap.camera_rig = controller.camera.get_parent() as RTSCameraRig if controller.camera != null else null
	minimap_panel.add_child(minimap)

	var selection_panel := PanelContainer.new()
	selection_panel.name = "SelectionPanel"
	selection_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	selection_panel.custom_minimum_size = Vector2(520, MINIMAP_SIZE)
	selection_panel.position = Vector2(MINIMAP_SIZE - 1, -MINIMAP_SIZE)
	selection_panel.add_theme_stylebox_override(&"panel", RTSTheme.flat_box(RTSTheme.BACKGROUND, RTSTheme.PANEL_BORDER, 1, 14))
	_root.add_child(selection_panel)
	_selection_box = VBoxContainer.new()
	_selection_box.add_theme_constant_override(&"separation", 6)
	selection_panel.add_child(_selection_box)

	var command_panel := PanelContainer.new()
	command_panel.name = "CommandPanel"
	command_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	command_panel.custom_minimum_size = Vector2(CARD_BUTTON_SIZE.x * CARD_COLUMNS + 4 * 6 + 28, 220)
	command_panel.position = Vector2(-command_panel.custom_minimum_size.x, -220)
	command_panel.add_theme_stylebox_override(&"panel", RTSTheme.flat_box(RTSTheme.BACKGROUND, RTSTheme.PANEL_BORDER, 1, 14))
	_root.add_child(command_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	command_panel.add_child(column)
	_card_grid = GridContainer.new()
	_card_grid.columns = CARD_COLUMNS
	_card_grid.add_theme_constant_override(&"h_separation", 6)
	_card_grid.add_theme_constant_override(&"v_separation", 6)
	column.add_child(_card_grid)
	_queue_box = HBoxContainer.new()
	_queue_box.add_theme_constant_override(&"separation", 6)
	column.add_child(_queue_box)


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _refresh_selection() -> void:
	if _selection_box == null:
		return
	_clear(_selection_box)
	_dynamic_labels.clear()
	_card_signature = ""
	var selection := controller.selection
	if selection.is_empty():
		var hint := Label.new()
		hint.text = "Nothing selected"
		hint.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
		_selection_box.add_child(hint)
		return
	if selection.size() == 1:
		_show_single(selection[0])
	else:
		_show_group(selection)


func _show_single(entity: RTSEntity) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 10)
	var swatch := ColorRect.new()
	var player := entity.get_player()
	swatch.color = player.color if player != null else RTSTheme.TEXT_DIM
	swatch.custom_minimum_size = Vector2(6, 28)
	header.add_child(swatch)
	if entity.data.icon != null:
		var portrait := TextureRect.new()
		portrait.texture = entity.data.icon
		portrait.custom_minimum_size = Vector2(56, 56)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		header.add_child(portrait)
		swatch.custom_minimum_size = Vector2(6, 56)
	var title := Label.new()
	title.text = entity.data.display_name
	title.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_LARGE)
	header.add_child(title)
	var owner_label := Label.new()
	owner_label.text = player.slot.display_name if player != null else "Neutral"
	owner_label.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	owner_label.size_flags_vertical = Control.SIZE_SHRINK_END
	header.add_child(owner_label)
	_selection_box.add_child(header)

	var health := entity.get_component(RTSHealthComponent) as RTSHealthComponent
	if health != null:
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 20)
		bar.show_percentage = false
		bar.add_theme_stylebox_override(&"fill", RTSTheme.flat_box(swatch.color, Color.TRANSPARENT, 0, 0))
		_selection_box.add_child(bar)
		var hp_label := Label.new()
		_selection_box.add_child(hp_label)
		_dynamic_labels.append(_update_health_bar.bind(health, bar, hp_label))

	var stats := Label.new()
	stats.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	stats.text = _stats_text(entity)
	_selection_box.add_child(stats)

	var status := Label.new()
	_selection_box.add_child(status)
	_dynamic_labels.append(_update_status_label.bind(entity, status))

	var description := Label.new()
	description.text = entity.data.description
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(520, 0)
	description.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	description.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_SMALL)
	_selection_box.add_child(description)


# Live updaters. Parameters are untyped on purpose: a freed object passed to a
# typed parameter is an error, an untyped one can be checked.

func _update_health_bar(health: Variant, bar: Variant, label: Variant) -> bool:
	if not (is_instance_valid(health) and is_instance_valid(bar) and is_instance_valid(label)):
		return false
	bar.max_value = health.max_health
	bar.value = health.current_health
	label.text = "Health  %d / %d" % [ceili(health.current_health), roundi(health.max_health)]
	return true


func _update_status_label(entity: Variant, label: Variant) -> bool:
	if not (is_instance_valid(entity) and is_instance_valid(label)):
		return false
	label.text = _status_text(entity)
	return true


func _update_queue_bar(production: Variant, bar: Variant) -> bool:
	if not (is_instance_valid(production) and is_instance_valid(bar)):
		return false
	bar.value = production.get_progress_ratio()
	return true


func _cancel_queue_item(production: Variant, index: int) -> void:
	if is_instance_valid(production):
		production.cancel(index)


func _stats_text(entity: RTSEntity) -> String:
	var parts: PackedStringArray = []
	if not entity.data.weapons.is_empty():
		var weapon := entity.data.weapons[0]
		parts.append("Attack %s" % _num(weapon.damage + entity.get_stat(&"attack_bonus")))
		parts.append("Range %s" % _num(weapon.attack_range))
	parts.append("Armor %s" % _num(entity.get_stat(&"armor")))
	if entity.data is RTSUnitData and entity.player_id >= 0:
		parts.append("Speed %s" % _num(entity.get_stat(&"move_speed")))
	return "   ".join(parts)


func _status_text(entity: RTSEntity) -> String:
	var building := entity as RTSBuilding
	if building != null and not building.is_constructed:
		return "Under construction  %d%%" % roundi(building.construction_progress * 100.0)
	var source := entity.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
	if source != null:
		return "%s remaining  %d" % [String(source.resource_id()).capitalize(), source.amount]
	var gatherer := entity.get_component(RTSGathererComponent) as RTSGathererComponent
	if gatherer != null and gatherer.carried_amount > 0:
		return "Carrying  %d %s" % [gatherer.carried_amount, gatherer.carried_resource]
	var unit := entity as RTSUnit
	if unit != null:
		return "Idle" if unit.is_idle() else _order_name(unit.current_order)
	var production := entity.get_component(RTSProductionComponent) as RTSProductionComponent
	if production != null and production.get_blocked_reason() != "":
		return controller.describe_error(production.get_blocked_reason())
	if building != null and building.get_building_data().population_provided > 0:
		return "Houses %d" % building.get_building_data().population_provided
	return ""


func _order_name(order: RTSOrder) -> String:
	if order == null:
		return "Idle"
	match order.type:
		RTSOrder.Type.MOVE:
			return "Moving"
		RTSOrder.Type.ATTACK:
			return "Attacking"
		RTSOrder.Type.ATTACK_MOVE:
			return "Attack moving"
		RTSOrder.Type.GATHER:
			return "Gathering"
		RTSOrder.Type.BUILD:
			return "Building"
		RTSOrder.Type.GARRISON:
			return "Taking shelter"
	return ""


func _show_group(selection: Array[RTSEntity]) -> void:
	var title := Label.new()
	title.text = "%d selected" % selection.size()
	title.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_LARGE)
	_selection_box.add_child(title)
	var counts: Dictionary = {}
	var order: Array[RTSEntityData] = []
	for entity in selection:
		if not counts.has(entity.data):
			counts[entity.data] = 0
			order.append(entity.data)
		counts[entity.data] += 1
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override(&"h_separation", 6)
	grid.add_theme_constant_override(&"v_separation", 6)
	_selection_box.add_child(grid)
	for data in order:
		var button := Button.new()
		button.text = "%s\n× %d" % [data.display_name, counts[data]]
		if data.icon != null:
			decorate_icon_button(button, data.icon, "× %d" % counts[data])
		button.custom_minimum_size = Vector2(124, 52)
		button.tooltip_text = "Select only %s" % data.display_name
		button.pressed.connect(func() -> void:
			var only: Array[RTSEntity] = []
			for entity in controller.selection:
				if entity.data == data:
					only.append(entity)
			controller.set_selection(only))
		grid.add_child(button)

#endregion


#region Command card

func _compute_card_signature() -> String:
	var parts: PackedStringArray = [str(controller.mode)]
	for entity in controller.get_own_selection():
		parts.append(str(entity.get_instance_id()))
		var building := entity as RTSBuilding
		if building != null:
			parts.append(str(building.is_constructed))
			parts.append(str(building.garrison.size()))
			for tech in building.get_building_data().researches:
				parts.append(str(building.get_player().is_tech_in_progress(tech)))
	var player := controller.get_player()
	if player != null:
		parts.append(str(player.get_researched_tech_ids().size()))
	return ",".join(parts)


func _rebuild_card() -> void:
	_clear(_card_grid)
	_clear(_queue_box)
	_queue_production = null
	var units := controller.get_selected_units()
	var buildings := controller.get_selected_buildings()
	if not units.is_empty():
		_add_unit_commands(units)
	elif not buildings.is_empty():
		_add_building_commands(buildings[0])


## A command card button. With [param icon] the picture fills the button and
## [param caption] (usually the cost) sits below it; [param text] is used without one.
func _card_button(text: String, tooltip: String, enabled: bool, action: Callable, icon: Texture2D = null, caption: String = "") -> Button:
	var button := Button.new()
	button.text = text
	if icon != null:
		decorate_icon_button(button, icon, caption, not enabled)
	button.tooltip_text = tooltip
	button.custom_minimum_size = CARD_BUTTON_SIZE
	button.disabled = not enabled
	button.clip_text = true
	button.pressed.connect(action)
	button.focus_mode = Control.FOCUS_NONE
	var slot := _card_grid.get_child_count()
	_card_grid.add_child(button)
	var key_text := RTSInput.card_key_label(slot)
	if key_text != "":
		var key_label := Label.new()
		key_label.name = "Hotkey"
		key_label.text = key_text
		key_label.add_theme_font_size_override(&"font_size", 11)
		key_label.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
		key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_label.position = Vector2(5, 2)
		button.add_child(key_label)
		# Hotkey on the first line of the tooltip: "Villager  [T]".
		var lines := tooltip.split("\n")
		lines[0] = "%s  [%s]" % [lines[0], key_text]
		button.tooltip_text = "\n".join(lines)
	return button


## Presses command card slot [param index] as if clicked. Returns false when the
## slot is empty or disabled.
func press_card_slot(index: int) -> bool:
	if _card_grid == null or index < 0 or index >= _card_grid.get_child_count():
		return false
	var button := _card_grid.get_child(index) as Button
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _add_unit_commands(units: Array[RTSUnit]) -> void:
	_card_button("Stop", "Stop all orders", true, controller.stop_selected, command_icon(&"stop"), "Stop")
	var can_fight := units.any(func(u: RTSUnit) -> bool:
		var attack := u.get_component(RTSAttackComponent) as RTSAttackComponent
		return attack != null and attack.can_attack())
	_card_button("Attack\nMove", "Attack move\nMove and fight enemies on the way.\nClick the ground after pressing.", can_fight, controller.begin_attack_move, command_icon(&"attack_move"), "Attack")
	var player := controller.get_player()
	if player == null or player.faction == null:
		return
	var builder: RTSUnit = null
	for unit in units:
		if unit.has_component(RTSBuilderComponent):
			builder = unit
			break
	if builder == null:
		return
	while _card_grid.get_child_count() % CARD_COLUMNS != 0:
		var spacer := Control.new()
		spacer.custom_minimum_size = CARD_BUTTON_SIZE
		_card_grid.add_child(spacer)
	for building_data in player.faction.buildings:
		if not (builder.data as RTSUnitData).can_build(building_data):
			continue
		var unlocked := player.is_unlocked(building_data)
		var label := "%s\n%s" % [building_data.display_name, RTSTheme.cost_text(building_data.cost)]
		var data := building_data
		_card_button(label, _tooltip(data), unlocked, func() -> void: controller.begin_placement(data), data.icon, RTSTheme.cost_text(data.cost))


func _add_building_commands(building: RTSBuilding) -> void:
	var player := controller.get_player()
	var data_check := building.get_building_data()
	if building.player_id == controller.player_id and building.is_constructed and data_check.garrison_capacity > 0:
		_card_button("Ungarrison\n%d / %d" % [building.garrison.size(), data_check.garrison_capacity],
				"Let every unit out.\nRight-click this building with units to garrison them.\nEach garrisoned unit adds arrows.",
				not building.garrison.is_empty(), controller.ungarrison_selected, command_icon(&"ungarrison"),
				"%d / %d" % [building.garrison.size(), data_check.garrison_capacity])
	var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
	if production == null or player == null or not building.is_constructed:
		return
	var data := building.get_building_data()
	for unit in data.trains:
		var item := unit
		var label := "%s\n%s" % [unit.display_name, RTSTheme.cost_text(unit.cost)]
		_card_button(label, _tooltip(unit), player.is_unlocked(unit), func() -> void: controller.queue_production(item), unit.icon, RTSTheme.cost_text(unit.cost))
	for tech in data.researches:
		if player.has_tech(tech):
			continue
		var item := tech
		var label := "%s\n%s" % [tech.display_name, RTSTheme.cost_text(tech.cost)]
		var available := player.can_research(tech) or player.is_tech_in_progress(tech)
		_card_button(label, _tooltip(tech), available and not player.is_tech_in_progress(tech), func() -> void: controller.queue_production(item), tech.icon, RTSTheme.cost_text(tech.cost))
	_queue_production = production
	if not production.queue_changed.is_connected(_rebuild_queue):
		production.queue_changed.connect(_rebuild_queue)
	_rebuild_queue()


func _rebuild_queue() -> void:
	if _queue_box == null:
		return
	_clear(_queue_box)
	if _queue_production == null or not is_instance_valid(_queue_production):
		return
	var queue := _queue_production.get_queue()
	for i in queue.size():
		var item: Resource = queue[i]
		var slot := VBoxContainer.new()
		slot.add_theme_constant_override(&"separation", 2)
		var button := Button.new()
		button.text = String(item.get("display_name"))
		var item_icon: Texture2D = item.get("icon")
		if item_icon != null:
			decorate_icon_button(button, item_icon, "")
		button.custom_minimum_size = Vector2(CARD_BUTTON_SIZE.x, 34)
		button.clip_text = true
		button.tooltip_text = "%s\nClick to cancel (full refund)" % String(item.get("display_name"))
		var index := i
		var production := _queue_production
		button.pressed.connect(_cancel_queue_item.bind(production, index))
		slot.add_child(button)
		if i == 0:
			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(CARD_BUTTON_SIZE.x, 6)
			bar.show_percentage = false
			bar.max_value = 1.0
			slot.add_child(bar)
			_dynamic_labels.append(_update_queue_bar.bind(production, bar))
		_queue_box.add_child(slot)


## Turns [param button] into a picture button: the icon fills it and
## [param caption] sits along the bottom edge. [param dim] greys the picture out.
static func decorate_icon_button(button: Button, icon: Texture2D, caption: String, dim: bool = false) -> void:
	button.text = ""
	var picture := TextureRect.new()
	picture.name = "Icon"
	picture.texture = icon
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.offset_left = 4
	picture.offset_top = 3
	picture.offset_right = -4
	picture.offset_bottom = -15 if caption != "" else -3
	if dim:
		picture.modulate = Color(1, 1, 1, 0.35)
	button.add_child(picture)
	if caption != "":
		var label := Label.new()
		label.name = "Caption"
		label.text = caption
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override(&"font_size", 11)
		label.add_theme_color_override(&"font_color", RTSTheme.TEXT_DISABLED if dim else RTSTheme.TEXT)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_top = -16
		label.offset_bottom = -1
		button.add_child(label)


static var _command_icons: Dictionary = {}


## The icon for a built-in command (stop, attack_move, ungarrison), or null.
static func command_icon(command: StringName) -> Texture2D:
	if not _command_icons.has(command):
		var path := COMMAND_ICON_FOLDER + String(command) + ".png"
		_command_icons[command] = load(path) if ResourceLoader.exists(path) else null
	return _command_icons[command]


func _tooltip(item: Resource) -> String:
	var lines: PackedStringArray = [String(item.get("display_name"))]
	if item.get("cost") != null:
		lines.append("Cost: " + RTSTheme.cost_text(item.cost))
	var description: String = item.get("description")
	if description != "":
		lines.append(description)
	var required: Array = item.get("required_techs")
	var player := controller.get_player()
	if player != null and required != null:
		for tech: RTSTechData in required:
			if not player.has_tech(tech):
				lines.append("Requires: " + tech.display_name)
	return "\n".join(lines)

#endregion


func _num(value: float) -> String:
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


#region Pause menu and game speed

func _unhandled_input(event: InputEvent) -> void:
	if _root == null or not event.is_pressed() or event.is_echo():
		return
	if event.is_action(RTSInput.MENU):
		toggle_pause_menu()
	elif event.is_action(RTSInput.PAUSE) and _pause_panel == null:
		_paused_by_key = not get_tree().paused
		get_tree().paused = _paused_by_key
		show_notice("Paused" if _paused_by_key else "")
	elif event.is_action(RTSInput.CANCEL) and _pause_panel != null:
		_close_pause_menu()
	elif event.is_action(RTSInput.SPEED_UP):
		change_speed(1)
	elif event.is_action(RTSInput.SPEED_DOWN):
		change_speed(-1)
	elif _pause_panel == null and not get_tree().paused and _press_card_hotkey(event):
		pass
	else:
		return
	get_viewport().set_input_as_handled()


func _press_card_hotkey(event: InputEvent) -> bool:
	if not event is InputEventKey or (event as InputEventKey).ctrl_pressed:
		return false
	for i in RTSInput.CARD_KEYS.size():
		if event.is_action(RTSInput.card_action(i)):
			return press_card_slot(i)
	return false


## Steps the game speed up ([param step] > 0) or down through [constant SPEEDS].
func change_speed(step: int) -> void:
	var index := 0
	for i in SPEEDS.size():
		if Engine.time_scale >= SPEEDS[i] - 0.01:
			index = i
	set_speed(SPEEDS[clampi(index + step, 0, SPEEDS.size() - 1)])


## Sets the game speed (Engine.time_scale) for the whole match.
func set_speed(speed: float) -> void:
	Engine.time_scale = speed
	for button in _speed_buttons:
		button.button_pressed = is_equal_approx(button.get_meta(&"speed"), speed)
	show_notice("Speed %sx" % String.num(speed, 1).trim_suffix(".0"))


## Opens or closes the pause menu. The match is paused while it is open.
func toggle_pause_menu() -> void:
	if _pause_panel != null:
		_close_pause_menu()
	else:
		_open_pause_menu()


func _open_pause_menu() -> void:
	if _root == null:
		return
	get_tree().paused = true
	var shade := ColorRect.new()
	shade.name = "PauseMenu"
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	_pause_panel = shade
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", RTSTheme.flat_box(RTSTheme.BACKGROUND, RTSTheme.PANEL_BORDER, 1, 28))
	panel.custom_minimum_size = Vector2(420, 0)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	panel.add_child(column)
	var title := Label.new()
	title.text = "Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 32)
	column.add_child(title)
	var speed_caption := Label.new()
	speed_caption.text = "GAME SPEED"
	speed_caption.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_SMALL)
	speed_caption.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	column.add_child(speed_caption)
	var speeds := HBoxContainer.new()
	speeds.add_theme_constant_override(&"separation", 4)
	column.add_child(speeds)
	_speed_buttons.clear()
	for speed in SPEEDS:
		var button := Button.new()
		button.text = "%sx" % String.num(speed, 1).trim_suffix(".0")
		button.toggle_mode = true
		button.button_pressed = is_equal_approx(Engine.time_scale, speed)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 38)
		button.set_meta(&"speed", speed)
		button.pressed.connect(set_speed.bind(speed))
		speeds.add_child(button)
		_speed_buttons.append(button)
	var hint := Label.new()
	hint.text = "In game: + and - change speed, P pauses."
	hint.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_SMALL)
	hint.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	column.add_child(hint)
	for entry: Array in [["Resume", &"close"], ["Save game", &"save"], ["Load game", &"load"], ["Restart", &"restart"], [_leave_text(), &"quit"]]:
		var button := Button.new()
		button.text = entry[0]
		button.name = String(entry[1]).capitalize()
		if entry[1] == &"load":
			button.disabled = not RTSSaveGame.has_save(QUICK_SAVE)
		if entry[1] == &"save":
			button.disabled = RTSMatch.current == null or RTSMatch.current.ended
		button.custom_minimum_size = Vector2(0, 44)
		button.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE)
		var action: StringName = entry[1]
		button.pressed.connect(func() -> void: _on_end_action(action))
		column.add_child(button)


func _close_pause_menu() -> void:
	if _pause_panel != null:
		_pause_panel.queue_free()
		_pause_panel = null
	_speed_buttons.clear()
	_paused_by_key = false
	get_tree().paused = false


func _leave_text() -> String:
	return "Main menu" if not RTSSkirmish.menu_scene_path.is_empty() else "Quit"

#endregion
