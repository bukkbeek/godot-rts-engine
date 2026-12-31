class_name RTSAIMilitary
extends RTSAIModule
## Trains the army, defends the base and attacks in waves.
##
## Unit choice reads the damage table: with [member RTSAIDifficulty.uses_counters]
## it prefers units that deal bonus damage to, and take less from, the enemy units
## it has seen. Attacks start when the army reaches
## [member RTSAIProfile.first_attack_size] (times the difficulty multiplier) and
## retreat below [member RTSAIProfile.retreat_ratio].

enum State { GATHERING, DEFENDING, ATTACKING }

var _sheltering: bool = false
var _shelter_started: float = 0.0
var _shelter_cooldown_until: float = 0.0
## Longest a shelter lasts before workers go back out anyway (seconds).
const SHELTER_MAX_TIME := 40.0
## How close the army must be to a place to know what is there (meters).
const ARRIVED_DISTANCE := 6.0
var state: State = State.GATHERING
## Enemy unit closest to the base when it is under attack, else null.
var threat: RTSEntity
## Player being attacked.
var target_player: RTSPlayer
## Where the current attack is heading.
var target_position: Vector3
var waves: int = 0
var _attack_start_size: int = 0


func think(_delta: float) -> void:
	_train()
	_find_threat()
	_shelter_workers()
	match state:
		State.GATHERING:
			if threat != null and ai.difficulty.defends:
				_defend()
			elif _ready_to_attack():
				_start_attack()
			else:
				_gather_idle()
		State.DEFENDING:
			if threat != null:
				_defend()
			else:
				state = State.GATHERING
				ai.command_group(_idle_army(true), get_rally_point())
		State.ATTACKING:
			_continue_attack()


## Where the army waits: in front of the base, toward the map center.
func get_rally_point() -> Vector3:
	var toward := -ai.home
	toward.y = 0.0
	if toward.length() < 1.0:
		toward = Vector3.FORWARD
	return ai.home + toward.normalized() * 12.0


## Army size needed for the next attack.
func get_attack_size() -> int:
	var size := ai.profile.first_attack_size * ai.difficulty.army_multiplier * pow(ai.profile.attack_growth, waves)
	var cap := ai.player.unit_cap - ai.economy.get_worker_target()
	return clampi(ceili(size), 1, maxi(1, cap))


#region Training

func _train() -> void:
	if ai.military_data.is_empty():
		return
	var cap := ai.player.unit_cap - ai.economy.get_worker_target()
	if ai.army.size() >= maxi(cap, 1):
		return
	for building in ai.buildings:
		if not building.is_constructed:
			continue
		var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
		if production == null or production.get_queue().size() >= 2:
			continue
		var unit := choose_unit(building.get_building_data())
		if unit == null:
			continue
		if ai.get_population_room() < unit.population_cost:
			return
		if ai.can_spend(unit.cost) and production.get_queue_error(unit) == "":
			production.enqueue(unit)


## The best unit to train at a building of type [param building]. Null if none.
func choose_unit(building: RTSBuildingData) -> RTSUnitData:
	var candidates: Array[RTSUnitData] = []
	var preferred := ai.profile.army_units if not ai.profile.army_units.is_empty() else ai.military_data
	for unit in preferred:
		if unit != null and building.trains.has(unit) and ai.player.is_unlocked(unit):
			candidates.append(unit)
	if candidates.is_empty():
		return null
	var siege_owned := 0
	for member in ai.army:
		if is_siege(member.data):
			siege_owned += 1
	var siege_room := ai.army.size() >= ai.profile.siege_min_army \
			and siege_owned < maxi(1, floori(ai.army.size() * ai.profile.siege_ratio))
	var best: RTSUnitData = null
	var best_score := -INF
	for unit in candidates:
		if is_siege(unit):
			if siege_room:
				return unit
			continue
		var score := score_unit(unit)
		if score > best_score:
			best_score = score
			best = unit
	return best


## True if [param data] is siege: its weapon can only attack buildings.
static func is_siege(data: RTSEntityData) -> bool:
	return data != null and not data.weapons.is_empty() and data.weapons[0] != null \
			and data.weapons[0].targets == RTSWeaponData.Targets.BUILDINGS


## How useful [param unit] is now: strength (damage, health, range) for its price,
## counter value against enemies seen so far (from the damage table), and a small
## penalty for units the army already has many of.
func score_unit(unit: RTSUnitData) -> float:
	var weapon: RTSWeaponData = unit.weapons[0] if not unit.weapons.is_empty() else null
	var damage := ai.player.get_stat(unit, &"attack_bonus") + (weapon.damage if weapon != null else 0.0)
	var dps := damage / maxf(weapon.cooldown, 0.1) if weapon != null else 0.0
	var health := ai.player.get_stat(unit, &"max_health")
	var offense := 1.0
	var defense := 1.0
	var table := ai.rts.settings.damage_table if ai.rts.settings != null else null
	if ai.difficulty.uses_counters and table != null and not ai.seen_enemy_units.is_empty():
		var total := 0
		offense = 0.0
		defense = 0.0
		for enemy: RTSUnitData in ai.seen_enemy_units:
			var count: int = ai.seen_enemy_units[enemy]
			total += count
			if weapon != null:
				offense += table.get_multiplier(weapon.damage_type, enemy.armor_type) * count
			var enemy_weapon: RTSWeaponData = enemy.weapons[0] if not enemy.weapons.is_empty() else null
			if enemy_weapon != null:
				defense += table.get_multiplier(enemy_weapon.damage_type, unit.armor_type) * count
			else:
				defense += count
		offense /= maxf(total, 1)
		defense = maxf(defense / maxf(total, 1), 0.1)
	var price := 1.0
	for amount: int in unit.cost.amounts.values():
		price += amount
	var reach := 1.0 + (weapon.attack_range * 0.1 if weapon != null else 0.0)
	var value := sqrt(dps * health) * reach * offense / defense / price
	var owned := 0
	for member in ai.army:
		if member.data == unit:
			owned += 1
	return value / (1.0 + 0.08 * owned)

#endregion


#region Defense

func _find_threat() -> void:
	threat = null
	var best_distance := INF
	for building in ai.buildings:
		var enemy := ai.rts.find_nearest_enemy(building, ai.profile.defend_radius, RTSWeaponData.Targets.UNITS)
		if enemy == null or not (enemy is RTSUnit):
			continue
		var distance := RTSMath.flat_distance(enemy.global_position, ai.home)
		if distance < best_distance:
			best_distance = distance
			threat = enemy


## Garrisons workers near a raid, and lets them out once it is over.
func _shelter_workers() -> void:
	if not ai.profile.shelter_workers or not ai.difficulty.defends:
		return
	var now := ai.rts.elapsed
	var expired := _sheltering and now - _shelter_started > SHELTER_MAX_TIME
	if threat == null or not is_instance_valid(threat) or expired:
		if expired:
			_shelter_cooldown_until = now + 30.0
		if _sheltering:
			_sheltering = false
			for worker in ai.workers:
				if worker.current_order != null and worker.current_order.type == RTSOrder.Type.GARRISON:
					worker.stop()
			for building in ai.buildings:
				if not building.garrison.is_empty():
					building.ungarrison_all()
			ai.log_decision("workers back to work")
		return
	var enemies := 0
	var defenders := 0
	for entity in ai.rts.grid.query(threat.global_position, 12.0):
		if entity is RTSUnit and entity.has_component(RTSAttackComponent):
			if ai.player.is_enemy(entity.get_player()):
				enemies += 1
			elif entity.player_id == ai.player_id and not entity.has_component(RTSGathererComponent):
				defenders += 1
	if enemies < 2 or enemies <= defenders or now < _shelter_cooldown_until:
		return
	var sent := 0
	for building in ai.buildings:
		if building.get_garrison_room() <= 0 or not building.is_constructed:
			continue
		if RTSMath.flat_distance(building.global_position, threat.global_position) > 22.0:
			continue
		for worker in ai.workers:
			if building.get_garrison_room() <= 0:
				break
			if worker.current_order != null and worker.current_order.type == RTSOrder.Type.GARRISON:
				continue
			# Only workers in danger: close to the raid and close to shelter.
			if RTSMath.flat_distance(worker.global_position, threat.global_position) > 14.0:
				continue
			if RTSMath.flat_distance(worker.global_position, building.global_position) < 18.0 and building.can_garrison(worker):
				worker.issue(RTSOrder.garrison(building))
				if not _sheltering:
					_shelter_started = now
				_sheltering = true
				sent += 1
	if sent > 0:
		ai.log_decision("%d workers take shelter" % sent)


func _defend() -> void:
	if state != State.DEFENDING:
		ai.log_decision("defending")
	state = State.DEFENDING
	var defenders: Array[RTSUnit] = []
	for unit in ai.army:
		if unit == ai.scout.scout_unit:
			continue
		var attack := unit.get_component(RTSAttackComponent) as RTSAttackComponent
		if unit.is_idle() or (attack != null and attack.target == null):
			defenders.append(unit)
	ai.command_group(defenders, threat.global_position)

#endregion


#region Attacking

func _ready_to_attack() -> bool:
	if ai.rts.elapsed < ai.difficulty.first_attack_time:
		return false
	return _army_without_scout().size() >= get_attack_size()


func _army_without_scout() -> Array[RTSUnit]:
	var result: Array[RTSUnit] = []
	for unit in ai.army:
		if unit != ai.scout.scout_unit:
			result.append(unit)
	return result


func _start_attack() -> void:
	target_player = choose_target_player()
	if target_player == null:
		return
	var units := _army_without_scout()
	target_position = find_target_position(target_player, _center_of(units))
	_attack_start_size = units.size()
	state = State.ATTACKING
	ai.log_decision("attacking player %d with %d units" % [target_player.player_id, units.size()])
	ai.command_group(units, target_position)


func _continue_attack() -> void:
	var units := _army_without_scout()
	if units.size() < maxi(1, ceili(_attack_start_size * ai.profile.retreat_ratio)):
		ai.log_decision("retreating")
		state = State.GATHERING
		waves += 1
		ai.command_group(units, get_rally_point(), false)
		return
	if threat != null and ai.difficulty.defends and units.size() < _attack_start_size * 0.6:
		_defend()
		return
	if target_player == null or target_player.is_defeated:
		target_player = choose_target_player()
		if target_player == null:
			state = State.GATHERING
			return
	var idle := _idle_army(false)
	if idle.is_empty():
		return
	target_position = find_target_position(target_player, _center_of(idle))
	ai.command_group(idle, target_position)


## The enemy to attack: the nearest one, or the weakest with
## [member RTSAIProfile.target_weakest].
func choose_target_player() -> RTSPlayer:
	var best: RTSPlayer = null
	var best_score := INF
	for enemy in ai.get_enemies():
		var score := RTSMath.flat_distance(ai.rts.get_start_position(enemy.player_id), ai.home)
		if ai.profile.target_weakest:
			score = enemy.unit_count + enemy.building_count * 2.0
		if score < best_score:
			best_score = score
			best = enemy
	return best


## The nearest known enemy building of [param enemy] to [param from]; its units if
## no buildings are known; otherwise its start position.
func find_target_position(enemy: RTSPlayer, from: Vector3) -> Vector3:
	var best_building: Variant = null
	var best_unit: Variant = null
	var building_distance := INF
	var unit_distance := INF
	for key: Variant in ai.known_enemies.keys():
		if not is_instance_valid(key):
			continue
		var entity := key as RTSEntity
		if entity.is_removed() or entity.player_id != enemy.player_id:
			continue
		var position: Vector3 = ai.known_enemies[key]
		var distance := RTSMath.flat_distance(position, from)
		if distance < ARRIVED_DISTANCE and RTSMath.flat_distance(entity.global_position, position) > ARRIVED_DISTANCE:
			# The army is there and can see the enemy has left.
			ai.known_enemies.erase(key)
			continue
		if entity is RTSBuilding:
			if distance < building_distance:
				building_distance = distance
				best_building = position
		elif distance < unit_distance:
			unit_distance = distance
			best_unit = position
	if best_building != null:
		return best_building
	if best_unit != null:
		return best_unit
	var start := ai.rts.get_start_position(enemy.player_id)
	if RTSMath.flat_distance(start, from) < ARRIVED_DISTANCE:
		# Nothing left where we looked: search a random spot.
		var half := ai.rts.map_half_size * 0.8
		return Vector3(ai.rng.randf_range(-half.x, half.x), 0.0, ai.rng.randf_range(-half.y, half.y))
	return start

#endregion


func _gather_idle() -> void:
	var rally := get_rally_point()
	var idle: Array[RTSUnit] = []
	for unit in _idle_army(false):
		if RTSMath.flat_distance(unit.global_position, rally) > 8.0:
			idle.append(unit)
	ai.command_group(idle, rally)


func _idle_army(include_busy: bool) -> Array[RTSUnit]:
	var result: Array[RTSUnit] = []
	for unit in ai.army:
		if unit == ai.scout.scout_unit:
			continue
		if include_busy or unit.is_idle():
			result.append(unit)
	return result


func _center_of(units: Array[RTSUnit]) -> Vector3:
	if units.is_empty():
		return ai.home
	var center := Vector3.ZERO
	for unit in units:
		center += unit.global_position
	return center / units.size()
