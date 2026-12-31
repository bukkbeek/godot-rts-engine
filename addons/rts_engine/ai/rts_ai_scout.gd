class_name RTSAIScout
extends RTSAIModule
## Keeps track of what the bot has seen, and sends a scout to the enemy bases.
##
## Each tick a slice of the bot's own entities looks around within their
## [member RTSEntityData.vision_range]; enemies they see are remembered in
## [member RTSAIController.known_enemies]. With
## [member RTSAIDifficulty.omniscient] the bot simply knows everything.

## Own entities checked per tick (spreads the cost over several ticks).
const LOOKS_PER_TICK := 40

var scout_unit: RTSUnit
var scouting_done: bool = false
var _scouting: bool = false
var _look_index: int = 0


func think(_delta: float) -> void:
	_forget()
	if ai.difficulty.omniscient:
		_see_everything()
	else:
		_look_around()
	_count_enemy_units()
	_scout()


func _forget() -> void:
	for key: Variant in ai.known_enemies.keys():
		if not is_instance_valid(key):
			ai.known_enemies.erase(key)
			continue
		var entity := key as RTSEntity
		if entity.is_removed() or not ai.player.is_enemy(entity.get_player()):
			ai.known_enemies.erase(entity)


func _remember(entity: RTSEntity) -> void:
	ai.known_enemies[entity] = entity.global_position


func _count_enemy_units() -> void:
	ai.seen_enemy_units.clear()
	for entity: RTSEntity in ai.known_enemies:
		var unit_data := entity.data as RTSUnitData
		if unit_data != null and unit_data.gatherable.is_empty():
			ai.seen_enemy_units[unit_data] = ai.seen_enemy_units.get(unit_data, 0) + 1


func _see_everything() -> void:
	for entity in ai.rts.get_entities():
		if entity.player_id >= 0 and ai.player.is_enemy(entity.get_player()) and not entity.is_removed():
			_remember(entity)


func _look_around() -> void:
	var own := ai.player.get_entities()
	if own.is_empty():
		return
	var looks := mini(LOOKS_PER_TICK, own.size())
	for i in looks:
		_look_index = (_look_index + 1) % own.size()
		var looker := own[_look_index]
		if not is_instance_valid(looker) or looker.is_removed():
			continue
		var vision := ai.player.get_stat(looker.data, &"vision_range")
		for other in ai.rts.grid.query(looker.global_position, vision):
			if other.player_id >= 0 and ai.player.is_enemy(other.get_player()) and not other.is_removed():
				_remember(other)


func _scout() -> void:
	if not ai.profile.scout or scouting_done:
		return
	if _scouting:
		# A freed scout compares equal to null, so track the state separately.
		if not is_instance_valid(scout_unit) or scout_unit.is_removed() or scout_unit.is_idle():
			ai.log_decision("scouting done")
			scout_unit = null
			_scouting = false
			scouting_done = true
		return
	if ai.rts.elapsed < ai.profile.scout_delay:
		return
	scout_unit = _pick_scout()
	if scout_unit == null:
		return
	_scouting = true
	var targets: Array[Vector3] = []
	for enemy in ai.get_enemies():
		targets.append(ai.rts.get_start_position(enemy.player_id))
	targets.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return RTSMath.flat_distance(a, ai.home) < RTSMath.flat_distance(b, ai.home))
	targets.append(ai.military.get_rally_point())
	ai.log_decision("scouting with %s" % scout_unit.data.id)
	for i in targets.size():
		scout_unit.issue(RTSOrder.move(targets[i]), i > 0)


func _pick_scout() -> RTSUnit:
	var best: RTSUnit = null
	for unit in ai.army:
		if best == null or ai.player.get_stat(unit.data, &"move_speed") > ai.player.get_stat(best.data, &"move_speed"):
			best = unit
	if best == null and ai.profile.scout_with_worker:
		best = ai.pick_worker(ai.home)
	return best
