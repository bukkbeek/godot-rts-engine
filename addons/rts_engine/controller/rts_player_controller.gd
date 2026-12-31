class_name RTSPlayerController
extends Node
## Mouse and keyboard control for the local human player: selection, commands,
## control groups and building placement. The HUD ([RTSHud]) reads its state.
##
## Controls:
##  - Left click: select. Drag: box select own units. Shift: add/remove. Double click: all of that type on screen.
##  - Right click: smart command (move, attack, gather, build/repair, rally point). Shift: queue.
##  - Ctrl+1..9: set control group. 1..9: select group.
##  - Period: next idle worker. Delete: destroy selection. Escape: cancel / deselect.

signal selection_changed(selection: Array[RTSEntity])
signal placement_changed(data: RTSBuildingData)
## A short message for the player ("Not enough wood").
signal notified(message: String)

enum Mode { NORMAL, ATTACK_MOVE, PLACE_BUILDING }

## The player this controller commands. -1 = the match's first human player
## ([method RTSMatch.get_local_player_id]), or player 0 when there is none.
@export var player_id: int = -1
@export var camera: Camera3D
## Pixels the mouse must move before a click becomes a box selection.
@export var drag_threshold: float = 6.0

var selection: Array[RTSEntity] = []
var mode: Mode = Mode.NORMAL
var placing: RTSBuildingData
var placement_valid: bool = false
var placement_reason: String = ""
## Current box selection rectangle in screen space (for drawing).
var drag_rect: Rect2 = Rect2()
var dragging: bool = false

var _groups: Dictionary[int, Array] = {}
var _press_position: Vector2
var _pressing: bool = false
var _ghost: Node3D
var _ghost_material_ok: StandardMaterial3D
var _ghost_material_bad: StandardMaterial3D
var _ghost_yaw: float = 0.0
var _last_click_time: float = 0.0
var _last_click_entity: RTSEntity
var _idle_index: int = 0


func _ready() -> void:
	RTSInput.ensure_actions()
	if player_id < 0:
		player_id = maxi(RTSMatch.current.get_local_player_id(), 0) if RTSMatch.current != null else 0
	_ghost_material_ok = _make_ghost_material(Color(0.55, 0.85, 0.6, 0.45))
	_ghost_material_bad = _make_ghost_material(Color(0.9, 0.35, 0.3, 0.45))
	if camera == null:
		camera = get_viewport().get_camera_3d()


func get_player() -> RTSPlayer:
	return RTSMatch.current.get_player(player_id) if RTSMatch.current != null else null


#region Input

func _unhandled_input(event: InputEvent) -> void:
	if camera == null or RTSMatch.current == null:
		return
	if event is InputEventMouseButton:
		_on_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		if _pressing and mode == Mode.NORMAL:
			var position := (event as InputEventMouseMotion).position
			if position.distance_to(_press_position) > drag_threshold:
				dragging = true
				drag_rect = Rect2(_press_position, position - _press_position).abs()
		if mode == Mode.PLACE_BUILDING:
			_update_ghost((event as InputEventMouseMotion).position)
	elif event is InputEventKey and event.pressed and not event.echo:
		_on_key(event as InputEventKey)


func _on_mouse_button(event: InputEventMouseButton) -> void:
	var queue := Input.is_action_pressed(RTSInput.QUEUE_MODIFIER)
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if mode == Mode.PLACE_BUILDING:
				_confirm_placement(event.position, queue)
				get_viewport().set_input_as_handled()
				return
			if mode == Mode.ATTACK_MOVE:
				command_at(event.position, queue, true)
				mode = Mode.NORMAL
				return
			_pressing = true
			_press_position = event.position
		elif _pressing:
			_pressing = false
			if dragging:
				box_select(drag_rect, queue)
			else:
				click_select(event.position, queue)
			dragging = false
			drag_rect = Rect2()
	elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if mode != Mode.NORMAL:
			cancel_mode()
			return
		command_at(event.position, queue)


func _on_key(event: InputEventKey) -> void:
	var digit := _digit_of(event.physical_keycode)
	if digit >= 0:
		if event.ctrl_pressed:
			_groups[digit] = selection.duplicate()
			notified.emit("Group %d set" % digit)
		elif _groups.has(digit):
			var members: Array[RTSEntity] = []
			# Untyped: members may have been freed since the group was set.
			for entity: Variant in _groups[digit]:
				if is_instance_valid(entity) and not entity.is_removed():
					members.append(entity)
			set_selection(members)
		return
	if event.is_action(RTSInput.CANCEL):
		if mode != Mode.NORMAL:
			cancel_mode()
		else:
			set_selection([])
	elif event.is_action(RTSInput.SELECT_IDLE_WORKER):
		select_next_idle_worker()
	elif event.is_action(RTSInput.DELETE):
		for entity in get_own_selection():
			entity.destroy()


func _digit_of(keycode: int) -> int:
	if keycode >= KEY_0 and keycode <= KEY_9:
		return keycode - KEY_0
	return -1

#endregion


#region Selection

func set_selection(entities: Array[RTSEntity]) -> void:
	for entity in selection:
		if is_instance_valid(entity):
			_set_selected(entity, false)
			if entity.removed.is_connected(_on_selected_removed):
				entity.removed.disconnect(_on_selected_removed)
	selection = []
	for entity in entities:
		if is_instance_valid(entity) and not entity.is_removed() and not selection.has(entity):
			selection.append(entity)
			_set_selected(entity, true)
			entity.removed.connect(_on_selected_removed.bind(entity))
			if not entity.visibility_changed.is_connected(_on_selected_hidden):
				entity.visibility_changed.connect(_on_selected_hidden.bind(entity))
	selection_changed.emit(selection)


## Selected entities owned by this player.
func get_own_selection() -> Array[RTSEntity]:
	var result: Array[RTSEntity] = []
	for entity in selection:
		if is_instance_valid(entity) and entity.player_id == player_id:
			result.append(entity)
	return result


func get_selected_units() -> Array[RTSUnit]:
	var result: Array[RTSUnit] = []
	for entity in get_own_selection():
		if entity is RTSUnit:
			result.append(entity)
	return result


func get_selected_buildings() -> Array[RTSBuilding]:
	var result: Array[RTSBuilding] = []
	for entity in get_own_selection():
		if entity is RTSBuilding:
			result.append(entity)
	return result


func click_select(screen_position: Vector2, additive: bool) -> void:
	var entity := pick_entity(screen_position)
	var now := Time.get_ticks_msec() / 1000.0
	var double := entity != null and entity == _last_click_entity and now - _last_click_time < 0.35
	_last_click_time = now
	_last_click_entity = entity
	if entity == null:
		if not additive:
			set_selection([])
		return
	if double and entity.player_id == player_id:
		set_selection(_entities_on_screen(func(e: RTSEntity) -> bool:
			return e.player_id == player_id and e.data == entity.data))
		return
	var result: Array[RTSEntity] = []
	if additive:
		result.assign(selection)
	if additive and result.has(entity):
		result.erase(entity)
	else:
		result.append(entity)
	set_selection(result)


func box_select(rect: Rect2, additive: bool) -> void:
	var inside := _entities_on_screen(func(e: RTSEntity) -> bool:
		return e.player_id == player_id and rect.has_point(camera.unproject_position(e.global_position + Vector3.UP * 0.5)))
	# Prefer units over buildings, like most RTS games.
	var units := inside.filter(func(e: RTSEntity) -> bool: return e is RTSUnit)
	var picked: Array[RTSEntity] = []
	picked.assign(units if not units.is_empty() else inside)
	if additive:
		for entity in selection:
			if not picked.has(entity):
				picked.append(entity)
	set_selection(picked)


## The entity under [param screen_position], or null.
func pick_entity(screen_position: Vector2) -> RTSEntity:
	var best: RTSEntity = null
	var best_score := INF
	for entity in RTSMatch.current.get_entities():
		if entity.is_removed() or not entity.is_visible_in_tree():
			continue
		var height := 1.0 if entity is RTSUnit else 1.5
		var center := entity.global_position + Vector3.UP * height
		if camera.is_position_behind(center):
			continue
		var screen := camera.unproject_position(center)
		var edge := camera.unproject_position(center + camera.global_transform.basis.x * maxf(entity.data.radius, 0.5))
		var pixel_radius := maxf(screen.distance_to(edge) * 1.3, 10.0)
		var distance := screen.distance_to(screen_position)
		if distance <= pixel_radius and distance / pixel_radius < best_score:
			best_score = distance / pixel_radius
			best = entity
	return best


func select_next_idle_worker() -> void:
	var idle: Array[RTSEntity] = []
	for entity in RTSMatch.current.get_entities(player_id):
		var unit := entity as RTSUnit
		if unit != null and unit.is_idle() and not unit.is_garrisoned() and unit.has_component(RTSGathererComponent) \
				and not (unit.data as RTSUnitData).gatherable.is_empty():
			idle.append(unit)
	if idle.is_empty():
		notified.emit("No idle workers")
		return
	_idle_index = (_idle_index + 1) % idle.size()
	set_selection([idle[_idle_index]])
	var rig := camera.get_parent() as RTSCameraRig
	if rig != null:
		rig.focus(idle[_idle_index].global_position)


func _entities_on_screen(filter: Callable) -> Array[RTSEntity]:
	var result: Array[RTSEntity] = []
	var rect := get_viewport().get_visible_rect()
	for entity in RTSMatch.current.get_entities():
		if entity.is_removed() or not entity.is_visible_in_tree() or camera.is_position_behind(entity.global_position):
			continue
		if rect.has_point(camera.unproject_position(entity.global_position)) and filter.call(entity):
			result.append(entity)
	return result


func _set_selected(entity: RTSEntity, value: bool) -> void:
	var selectable := entity.get_component(RTSSelectableComponent) as RTSSelectableComponent
	if selectable != null:
		selectable.set_selected(value)


func _on_selected_hidden(entity: RTSEntity) -> void:
	if is_instance_valid(entity) and not entity.visible and selection.has(entity):
		_on_selected_removed(entity)


## Lets every unit out of the selected buildings.
func ungarrison_selected() -> void:
	for building in get_selected_buildings():
		if building.player_id == player_id:
			building.ungarrison_all()


func _on_selected_removed(entity: RTSEntity) -> void:
	var remaining := selection.duplicate()
	remaining.erase(entity)
	set_selection.call_deferred(remaining)

#endregion


#region Commands

## Issues the context command for the click at [param screen_position].
func command_at(screen_position: Vector2, queue: bool = false, attack_move: bool = false) -> void:
	var target := pick_entity(screen_position)
	var ground: Variant = RTSMath.ray_to_ground(camera, screen_position)
	if ground == null and target == null:
		return
	var point: Vector3 = ground if ground != null else target.global_position
	var units := get_selected_units()
	if units.is_empty():
		for building in get_selected_buildings():
			var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
			if production != null:
				production.rally_point = point
				production.rally_target = target
		return
	if target != null and not attack_move:
		var issued := false
		for unit in units:
			var order := get_default_order(unit, target)
			if order != null:
				unit.issue(order, queue)
				issued = true
		if issued:
			return
	command_move(units, point, queue, attack_move)


## The order a unit gets when right-clicking [param target], or null to just move.
func get_default_order(unit: RTSUnit, target: RTSEntity) -> RTSOrder:
	var attack := unit.get_component(RTSAttackComponent) as RTSAttackComponent
	if unit.is_enemy_of(target) and attack != null and attack.can_attack() and attack.weapon.can_target(target):
		return RTSOrder.attack(target)
	var source := target.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
	var gatherer := unit.get_component(RTSGathererComponent) as RTSGathererComponent
	if source != null and gatherer != null and gatherer.can_gather(source.resource_id()) \
			and source.can_be_gathered_by(unit.get_player()):
		return RTSOrder.gather(target)
	var building := target as RTSBuilding
	var builder := unit.get_component(RTSBuilderComponent) as RTSBuilderComponent
	if building != null and builder != null and builder.can_build(building) and not unit.is_enemy_of(building):
		var health := building.get_component(RTSHealthComponent) as RTSHealthComponent
		if not building.is_constructed or (health != null and health.is_damaged()):
			return RTSOrder.build(building)
	if building != null and building.can_garrison(unit):
		return RTSOrder.garrison(building)
	return null


## Moves [param units] to [param point] in formation.
func command_move(units: Array[RTSUnit], point: Vector3, queue: bool = false, attack_move: bool = false) -> void:
	if units.is_empty():
		return
	var center := Vector3.ZERO
	var spacing := 0.0
	for unit in units:
		center += unit.global_position
		spacing = maxf(spacing, unit.data.radius * 2.0 + 0.5)
	center /= units.size()
	var offsets := RTSMath.formation_offsets(units.size(), spacing, point - center)
	for i in units.size():
		var destination := point + offsets[i]
		var order := RTSOrder.attack_move(destination) if attack_move else RTSOrder.move(destination)
		units[i].issue(order, queue)


func stop_selected() -> void:
	for unit in get_selected_units():
		unit.stop()


func begin_attack_move() -> void:
	if not get_selected_units().is_empty():
		mode = Mode.ATTACK_MOVE


## Queues [param item] (unit or tech) at the selected building with the shortest queue.
func queue_production(item: Resource) -> bool:
	var best: RTSProductionComponent = null
	var reason := ""
	for building in get_selected_buildings():
		var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
		if production == null:
			continue
		var error := production.get_queue_error(item)
		if error == "":
			if best == null or production.get_queue().size() < best.get_queue().size():
				best = production
		elif reason == "":
			reason = error
	if best == null:
		notified.emit(describe_error(reason, item))
		return false
	return best.enqueue(item)


## Turns an error code into a message for the player.
func describe_error(reason: String, item: Resource = null) -> String:
	match reason:
		"cannot_afford":
			var player := get_player()
			if player != null and item != null and item.get("cost") != null:
				for resource_id: StringName in item.cost.amounts:
					if player.get_resource(resource_id) < item.cost.amounts[resource_id]:
						return "Not enough %s" % resource_id
			return "Not enough resources"
		"queue_full":
			return "Queue is full"
		"locked":
			return "Requires research"
		"population":
			return "Need more houses"
		"building_cap":
			return "Building limit reached"
		"not_constructed":
			return "Building is not finished"
		"blocked":
			return "Cannot build there"
		"":
			return ""
	return "Cannot do that"

#endregion


#region Building placement

## Starts placing [param data]. Left click places (Shift keeps placing), right click cancels.
func begin_placement(data: RTSBuildingData) -> void:
	cancel_mode()
	var player := get_player()
	if player == null:
		return
	if not player.is_unlocked(data):
		notified.emit(describe_error("locked"))
		return
	placing = data
	mode = Mode.PLACE_BUILDING
	_ghost = _build_ghost(data)
	add_child(_ghost)
	_update_ghost(get_viewport().get_mouse_position())
	placement_changed.emit(data)


func cancel_mode() -> void:
	mode = Mode.NORMAL
	placing = null
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	placement_changed.emit(null)


## Snaps a world point to the placement grid for [param data]'s footprint.
func snap_position(point: Vector3, data: RTSBuildingData) -> Vector3:
	return RTSMatch.current.snap_position(point, data)


## Returns "" if [param data] can be placed at [param position], else an error code.
func get_placement_error(data: RTSBuildingData, position: Vector3) -> String:
	return RTSMatch.current.get_placement_error(player_id, data, position)


## Places a foundation of [param data] at [param position] for this player and sends
## the selected builders to construct it. Returns the foundation or null.
func place_building(data: RTSBuildingData, position: Vector3, yaw: float = 0.0, queue: bool = false) -> RTSBuilding:
	var error := get_placement_error(data, position)
	if error != "":
		notified.emit(describe_error(error, data))
		return null
	var building := RTSMatch.current.place_building(player_id, data, position, yaw)
	for unit in get_selected_units():
		var builder := unit.get_component(RTSBuilderComponent) as RTSBuilderComponent
		if builder != null and builder.can_build(building):
			unit.issue(RTSOrder.build(building), queue)
	return building


func _confirm_placement(screen_position: Vector2, keep_placing: bool) -> void:
	var ground: Variant = RTSMath.ray_to_ground(camera, screen_position)
	if ground == null or placing == null:
		return
	var data := placing
	if place_building(data, snap_position(ground, data), _ghost_yaw, keep_placing) != null and not keep_placing:
		cancel_mode()


func _update_ghost(screen_position: Vector2) -> void:
	if _ghost == null or placing == null:
		return
	var ground: Variant = RTSMath.ray_to_ground(camera, screen_position)
	if ground == null:
		return
	var position := snap_position(ground, placing)
	_ghost.global_position = position
	placement_reason = get_placement_error(placing, position)
	placement_valid = placement_reason == ""
	var material := _ghost_material_ok if placement_valid else _ghost_material_bad
	for child in _ghost.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).material_override = material


func _build_ghost(data: RTSBuildingData) -> Node3D:
	var ghost := Node3D.new()
	ghost.name = "PlacementGhost"
	var preview := data.scene.instantiate()
	_copy_meshes(preview, ghost, Transform3D.IDENTITY)
	preview.free()
	var outline := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(data.footprint.x, data.footprint.y) * RTSMatch.current.placement_grid
	outline.mesh = plane
	outline.position.y = 0.03
	ghost.add_child(outline)
	return ghost


func _copy_meshes(node: Node, into: Node3D, parent_transform: Transform3D) -> void:
	for child in node.get_children():
		if child is Node3D:
			var child_transform := parent_transform * (child as Node3D).transform
			if child is MeshInstance3D:
				var copy := MeshInstance3D.new()
				copy.mesh = (child as MeshInstance3D).mesh
				copy.transform = child_transform
				copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				into.add_child(copy)
			_copy_meshes(child, into, child_transform)


func _make_ghost_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material

#endregion
