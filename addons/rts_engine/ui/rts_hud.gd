class_name RTSHud
extends CanvasLayer
## The in-game HUD for the local player, built entirely in code from the match data:
## a resource bar, a selection panel, a command card and the production queue.
## Flat panels with sharp corners, laid out for 1920x1080.

@export var controller: RTSPlayerController

const CARD_COLUMNS := 5
const CARD_BUTTON_SIZE := Vector2(104, 58)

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
var _elapsed: float = 0.0


func _ready() -> void:
	layer = 10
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
	_elapsed += delta
	if _notice_time > 0.0:
		_notice_time -= delta
		_notice.modulate.a = clampf(_notice_time / 0.5, 0.0, 1.0)
	var minutes := int(_elapsed) / 60
	_time_label.text = "%02d:%02d" % [minutes, int(_elapsed) % 60]
	for updater: Callable in _dynamic_labels:
		updater.call()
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
	_time_label = Label.new()
	_time_label.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	row.add_child(_time_label)
	if player != null:
		var swatch := ColorRect.new()
		swatch.color = player.color
		swatch.custom_minimum_size = Vector2(14, 14)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(swatch)
		var name_label := Label.new()
		name_label.text = player.slot.display_name
		row.add_child(name_label)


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


#region Bottom panels

func _build_bottom() -> void:
	var selection_panel := PanelContainer.new()
	selection_panel.name = "SelectionPanel"
	selection_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	selection_panel.custom_minimum_size = Vector2(560, 220)
	selection_panel.position = Vector2(0, -220)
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
		_dynamic_labels.append(func() -> void:
			if not is_instance_valid(health) or not is_instance_valid(bar):
				return
			bar.max_value = health.max_health
			bar.value = health.current_health
			hp_label.text = "Health  %d / %d" % [ceili(health.current_health), roundi(health.max_health)])

	var stats := Label.new()
	stats.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	stats.text = _stats_text(entity)
	_selection_box.add_child(stats)

	var status := Label.new()
	_selection_box.add_child(status)
	_dynamic_labels.append(func() -> void:
		if is_instance_valid(entity) and is_instance_valid(status):
			status.text = _status_text(entity))

	var description := Label.new()
	description.text = entity.data.description
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(520, 0)
	description.add_theme_color_override(&"font_color", RTSTheme.TEXT_DIM)
	description.add_theme_font_size_override(&"font_size", RTSTheme.FONT_SIZE_SMALL)
	_selection_box.add_child(description)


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


func _card_button(text: String, tooltip: String, enabled: bool, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.custom_minimum_size = CARD_BUTTON_SIZE
	button.disabled = not enabled
	button.clip_text = true
	button.pressed.connect(action)
	_card_grid.add_child(button)
	return button


func _add_unit_commands(units: Array[RTSUnit]) -> void:
	_card_button("Stop", "Stop all orders", true, controller.stop_selected)
	var can_fight := units.any(func(u: RTSUnit) -> bool:
		var attack := u.get_component(RTSAttackComponent) as RTSAttackComponent
		return attack != null and attack.can_attack())
	_card_button("Attack\nMove", "Move and fight enemies on the way.\nClick the ground after pressing.", can_fight, controller.begin_attack_move)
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
		_card_button(label, _tooltip(data), unlocked, func() -> void: controller.begin_placement(data))


func _add_building_commands(building: RTSBuilding) -> void:
	var player := controller.get_player()
	var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
	if production == null or player == null or not building.is_constructed:
		return
	var data := building.get_building_data()
	for unit in data.trains:
		var item := unit
		var label := "%s\n%s" % [unit.display_name, RTSTheme.cost_text(unit.cost)]
		_card_button(label, _tooltip(unit), player.is_unlocked(unit), func() -> void: controller.queue_production(item))
	for tech in data.researches:
		if player.has_tech(tech):
			continue
		var item := tech
		var label := "%s\n%s" % [tech.display_name, RTSTheme.cost_text(tech.cost)]
		var available := player.can_research(tech) or player.is_tech_in_progress(tech)
		_card_button(label, _tooltip(tech), available and not player.is_tech_in_progress(tech), func() -> void: controller.queue_production(item))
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
		button.custom_minimum_size = Vector2(CARD_BUTTON_SIZE.x, 34)
		button.clip_text = true
		button.tooltip_text = "Click to cancel (full refund)"
		var index := i
		var production := _queue_production
		button.pressed.connect(func() -> void: production.cancel(index))
		slot.add_child(button)
		if i == 0:
			var bar := ProgressBar.new()
			bar.custom_minimum_size = Vector2(CARD_BUTTON_SIZE.x, 6)
			bar.show_percentage = false
			bar.max_value = 1.0
			slot.add_child(bar)
			_dynamic_labels.append(func() -> void:
				if is_instance_valid(bar) and is_instance_valid(production):
					bar.value = production.get_progress_ratio())
		_queue_box.add_child(slot)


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
