class_name RTSMoverComponent
extends RTSComponent
## Moves a unit on the ground using Godot navigation with local avoidance.
##
## Speed comes from [member RTSUnitData.move_speed] (after upgrades). Without a
## navigation mesh in the map, units walk in a straight line, which keeps tests
## and simple maps working. Handles [constant RTSOrder.Type.MOVE] orders; other
## components call [method move_to] directly.

signal arrived

## How far from its target a blocked unit may stop and still count as arrived (meters).
const BLOCKED_SLACK := 2.5

## Enable RVO avoidance between units.
@export var avoidance: bool = true

var agent: NavigationAgent3D
var moving: bool = false
var velocity: Vector3 = Vector3.ZERO

var _target: Vector3
var _arrive_distance: float = 0.2
var _order: RTSOrder
var _stuck_time: float = 0.0
var _last_distance: float = INF
var _facing: float = NAN


func _entity_ready() -> void:
	var unit_data := entity.data as RTSUnitData
	agent = NavigationAgent3D.new()
	agent.name = "NavigationAgent"
	agent.radius = entity.data.radius
	agent.height = 1.8
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.3
	agent.avoidance_enabled = avoidance
	agent.max_speed = unit_data.move_speed if unit_data != null else 4.0
	agent.neighbor_distance = 6.0
	agent.max_neighbors = 8
	agent.time_horizon_agents = 0.8
	agent.velocity_computed.connect(_on_velocity_computed)
	entity.add_child(agent)


func can_handle_order(order: RTSOrder) -> bool:
	if order.type == RTSOrder.Type.GARRISON:
		var building := order.target as RTSBuilding
		return building != null and building.can_garrison(entity as RTSUnit)
	return order.type == RTSOrder.Type.MOVE


func start_order(order: RTSOrder) -> void:
	_order = order
	if order.type == RTSOrder.Type.GARRISON:
		move_to(order.target.global_position, order.target.data.radius + entity.data.radius + 0.8)
	else:
		move_to(order.position)


func stop_order() -> void:
	_order = null
	stop()


## Walks to [param target]. Stops within [param arrive_distance] meters.
func move_to(target: Vector3, arrive_distance: float = 0.2) -> void:
	_target = Vector3(target.x, entity.global_position.y, target.z)
	_arrive_distance = maxf(arrive_distance, 0.05)
	moving = true
	_stuck_time = 0.0
	_last_distance = INF
	if _has_navigation():
		agent.target_position = _target


func stop() -> void:
	moving = false
	velocity = Vector3.ZERO
	if agent != null and agent.avoidance_enabled:
		agent.velocity = Vector3.ZERO


func get_target() -> Vector3:
	return _target


func _physics_process(delta: float) -> void:
	if entity == null:
		return
	if not is_nan(_facing):
		_turn(delta)
	if not moving:
		return
	var distance := RTSMath.flat_distance(entity.global_position, _target)
	if distance <= _arrive_distance:
		_arrive()
		return
	# Give up when blocked for a while but already close, or as close as the path gets.
	if distance < _last_distance - 0.05:
		_last_distance = distance
		_stuck_time = 0.0
	else:
		_stuck_time += delta
		if _stuck_time > 1.5 and (distance < _arrive_distance + BLOCKED_SLACK or _at_path_end()):
			_arrive()
			return
	var speed := entity.get_stat(&"move_speed")
	var next := _target
	if _has_navigation():
		next = agent.get_next_path_position()
	var direction := next - entity.global_position
	direction.y = 0.0
	if direction.length() < 0.001:
		direction = _target - entity.global_position
		direction.y = 0.0
	var desired := direction.normalized() * speed
	if agent != null and agent.avoidance_enabled and _has_navigation():
		agent.max_speed = speed
		agent.velocity = desired
	else:
		_apply_velocity(desired, delta)


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if moving:
		_apply_velocity(safe_velocity, get_physics_process_delta_time())


func _apply_velocity(new_velocity: Vector3, delta: float) -> void:
	velocity = Vector3(new_velocity.x, 0.0, new_velocity.z)
	var step := velocity * delta
	var remaining := RTSMath.flat_distance(entity.global_position, _target)
	if step.length() > remaining:
		step = step.normalized() * remaining
	entity.global_position += step
	if velocity.length() > 0.05:
		face(entity.global_position + velocity)
	if RTSMatch.current != null:
		RTSMatch.current.grid.update(entity)


## Turns the entity toward [param point] at its [member RTSUnitData.turn_speed].
func face(point: Vector3) -> void:
	var direction := point - entity.global_position
	direction.y = 0.0
	if direction.length() > 0.01:
		_facing = atan2(direction.x, direction.z)


func _turn(delta: float) -> void:
	var speed := deg_to_rad(entity.get_stat(&"turn_speed"))
	entity.rotation.y = rotate_toward(entity.rotation.y, _facing, speed * delta)
	if absf(angle_difference(entity.rotation.y, _facing)) < 0.001:
		_facing = NAN


## True when the unit stands at the end of its path: the target itself is unreachable.
func _at_path_end() -> bool:
	return _has_navigation() and agent.is_navigation_finished()


func _arrive() -> void:
	stop()
	arrived.emit()
	if _order != null:
		var finished := _order
		_order = null
		var unit := entity as RTSUnit
		if finished.type == RTSOrder.Type.GARRISON:
			var building := finished.target as RTSBuilding
			unit.complete_order(finished)
			if is_instance_valid(building) and not building.is_removed() \
					and RTSMath.edge_distance(unit, building) < 0.8 + BLOCKED_SLACK:
				building.garrison_unit(unit)
			return
		unit.complete_order(finished)


## Whether the navigation map is usable, checked once per physics frame for all units.
static var _nav_checked_frame: int = -1
static var _nav_ready: bool = false


func _has_navigation() -> bool:
	if agent == null or not agent.is_inside_tree():
		return false
	var frame := Engine.get_physics_frames()
	if frame != _nav_checked_frame:
		_nav_checked_frame = frame
		var map := agent.get_navigation_map()
		_nav_ready = map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0 \
			and not NavigationServer3D.map_get_regions(map).is_empty()
	return _nav_ready
