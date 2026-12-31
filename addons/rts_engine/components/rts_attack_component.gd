class_name RTSAttackComponent
extends RTSComponent
## Attacks enemies with the entity's first weapon ([member RTSEntityData.weapons]).
##
## Handles [constant RTSOrder.Type.ATTACK] and [constant RTSOrder.Type.ATTACK_MOVE].
## Idle units (and buildings with weapons, like towers) pick targets on their own,
## depending on [member stance]. Damage is weapon damage + [code]attack_bonus[/code]
## (upgradable), then the damage table and armor in [RTSHealthComponent].

signal attacked(target: RTSEntity)

enum Stance {
	AGGRESSIVE, ## Auto-target anything in vision range and chase it.
	DEFENSIVE, ## Auto-target nearby enemies, chase a short distance.
	STAND_GROUND, ## Only attack what is in weapon range. Never move.
	PASSIVE, ## Never auto-target.
}

@export var stance: Stance = Stance.AGGRESSIVE
## Seconds between automatic target scans (spread randomly to avoid spikes).
@export var scan_interval: float = 0.5
## How far a DEFENSIVE unit chases from where it acquired the target.
@export var defensive_leash: float = 8.0

var target: RTSEntity
var weapon: RTSWeaponData

var _order: RTSOrder
var _explicit: bool = false
var _cooldown: float = 0.0
var _scan_timer: float = 0.0
var _repath_timer: float = 0.0
var _anchor: Vector3
var _mover: RTSMoverComponent


func _entity_ready() -> void:
	_mover = entity.get_component(RTSMoverComponent) as RTSMoverComponent
	weapon = entity.data.weapons[0] if not entity.data.weapons.is_empty() else null
	_scan_timer = randf() * scan_interval
	_anchor = entity.global_position
	if entity is RTSUnit:
		(entity as RTSUnit).order_changed.connect(_on_order_changed)
	if entity is RTSUnit and (entity.data as RTSUnitData).gatherable.size() > 0:
		# Workers do not go looking for fights.
		stance = Stance.STAND_GROUND if stance == Stance.AGGRESSIVE else stance


func save_state(_saver: RTSSaveGame) -> Dictionary:
	return {"stance": stance}


func load_state(state: Dictionary, _saver: RTSSaveGame) -> void:
	stance = state.get("stance", stance)


## Any new order (or Stop) replaces a target the unit picked on its own.
func _on_order_changed(_new_order: RTSOrder) -> void:
	_anchor = entity.global_position
	if target != null and _order == null:
		target = null
		if _mover != null:
			_mover.stop()


func can_attack() -> bool:
	return weapon != null


func can_handle_order(order: RTSOrder) -> bool:
	if not can_attack() or _mover == null:
		return false
	if order.type == RTSOrder.Type.ATTACK:
		return order.has_valid_target() and entity.is_enemy_of(order.target) and weapon.can_target(order.target)
	return order.type == RTSOrder.Type.ATTACK_MOVE


func start_order(order: RTSOrder) -> void:
	_order = order
	if order.type == RTSOrder.Type.ATTACK:
		target = order.target
		_explicit = true
	else:
		target = null
		_explicit = false
		_mover.move_to(order.position, 0.5)
	_repath_timer = 0.0


func stop_order() -> void:
	_order = null
	target = null
	_explicit = false
	if _mover != null:
		_mover.stop()


## Extra projectiles per shot from units garrisoned in this building.
func get_extra_shots() -> int:
	var building := entity as RTSBuilding
	if building == null or building.garrison.is_empty():
		return 0
	return floori(building.garrison.size() * building.get_building_data().garrison_arrows)


## Total damage per hit before armor.
func get_damage() -> float:
	return weapon.damage + entity.get_stat(&"attack_bonus") if weapon != null else 0.0


func _physics_process(delta: float) -> void:
	if weapon == null or entity == null or entity.player_id < 0:
		return
	_cooldown -= delta
	# A freed target compares equal to null, so check validity explicitly.
	if not is_instance_valid(target) or not target.is_targetable():
		var had_target := _explicit
		target = null
		if had_target:
			_finish_order()
			return
	if target == null:
		_scan_timer -= delta
		if _scan_timer <= 0.0 and _may_auto_target():
			_scan_timer = scan_interval
			target = RTSMatch.current.find_nearest_enemy(entity, _scan_range(), weapon.targets) if RTSMatch.current != null else null
			if target != null and _is_beyond_leash():
				target = null
		if target == null:
			if _order != null and _order.type == RTSOrder.Type.ATTACK_MOVE and _mover != null and not _mover.moving:
				if RTSMath.flat_distance(entity.global_position, _order.position) <= 0.8:
					_finish_order()
				else:
					_mover.move_to(_order.position, 0.5)
			return
	_engage(delta)


func _engage(delta: float) -> void:
	var distance := RTSMath.edge_distance(entity, target)
	if distance > weapon.attack_range:
		if not _may_chase():
			target = null
			if _mover != null and stance == Stance.DEFENSIVE and _order == null:
				_mover.move_to(_anchor)
			return
		_repath_timer -= delta
		if _repath_timer <= 0.0 or not _mover.moving:
			_repath_timer = 0.3
			_mover.move_to(target.global_position, weapon.attack_range * 0.9 + entity.data.radius + target.data.radius)
		return
	if weapon.min_range > 0.0 and distance < weapon.min_range:
		return
	if _mover != null and _mover.moving:
		_mover.stop()
	if _mover != null:
		_mover.face(target.global_position)
	if _cooldown <= 0.0:
		_cooldown = weapon.cooldown
		_fire()


func _fire() -> void:
	attacked.emit(target)
	if weapon.projectile_speed > 0.0:
		RTSProjectile.launch(entity, target, get_damage(), weapon)
		for i in get_extra_shots():
			RTSProjectile.launch(entity, target, get_damage(), weapon)
	else:
		RTSProjectile.apply_hit(entity, target, get_damage(), weapon, target.global_position)


func _may_auto_target() -> bool:
	if stance == Stance.PASSIVE:
		return false
	if entity is RTSBuilding:
		return (entity as RTSBuilding).is_constructed
	var unit := entity as RTSUnit
	return unit.is_idle() or (_order != null and _order.type == RTSOrder.Type.ATTACK_MOVE)


func _may_chase() -> bool:
	if _mover == null or entity is RTSBuilding:
		return false
	if _explicit:
		return true
	match stance:
		Stance.STAND_GROUND, Stance.PASSIVE:
			return false
		Stance.DEFENSIVE:
			return RTSMath.flat_distance(entity.global_position, _anchor) < defensive_leash
	return true


## True when a DEFENSIVE unit at its post would have to leave its leash to reach
## [member target].
func _is_beyond_leash() -> bool:
	return stance == Stance.DEFENSIVE and _order == null and _mover != null \
			and RTSMath.flat_distance(target.global_position, _anchor) \
			> defensive_leash + weapon.attack_range + entity.data.radius + target.data.radius


func _scan_range() -> float:
	if entity is RTSBuilding or stance == Stance.STAND_GROUND or _mover == null:
		return weapon.attack_range
	return entity.get_stat(&"vision_range")


func _finish_order() -> void:
	var finished := _order
	stop_order()
	if finished != null:
		(entity as RTSUnit).complete_order(finished)
