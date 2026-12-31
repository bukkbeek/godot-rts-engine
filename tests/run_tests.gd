extends SceneTree
## Headless test runner for the RTS Engine framework.
##
## Run from the project root:
##   godot --headless --path . --script res://tests/run_tests.gd
## Options, after a "--":
##   --shard=1/4      run every 4th test, starting with the 1st. Start all four shards
##                    at the same time to finish sooner.
##   --only=garrison  run only tests whose function name contains this text
## Exits with code 0 when every test passes, 1 when a check fails, 2 on bad options.

const ADDON := "res://addons/rts_engine/"
const SAMPLE := ADDON + "samples/kingdom/"

var _failures: int = 0
var _checks: int = 0
var _current: String = ""


func _initialize() -> void:
	_run.call_deferred()


## Every test, in order. Each one is independent, so shards can run at the same time.
var _tests: Array[Callable] = [
	_test_cap_rule,
	_test_cost_and_damage_table,
	_test_sample_data_is_valid,
	_test_match_setup,
	_test_production_and_population,
	_test_research_and_modifiers,
	_test_health_and_destroy,
	_test_formation,
	_test_movement_and_order_queue,
	_test_gathering,
	_test_placement_and_construction,
	_test_combat,
	_test_rally_point,
	_test_ai_data_is_valid,
	_test_victory_and_defeat,
	_test_teams,
	_test_ai_economy,
	_test_ai_unit_choice,
	_test_ai_attacks_and_wins,
	_test_bot_match,
	_test_team_color_fallback,
	_test_fog_of_war,
	_test_content_check,
	_test_skirmish_menu,
	_test_siege,
	_test_ai_stone,
	_test_garrison,
	_test_icons,
	_test_card_hotkeys,
	_test_save_load,
	_test_click_select,
	_test_template_workflow,
	_test_hud_live_labels,
	_test_orders_beat_auto_targets,
	_test_defensive_leash,
	_test_unreachable_move,
	_test_garrison_safety,
	_test_transfer,
	_test_large_entities,
	_test_control_groups_and_idle_workers,
	_test_speed_and_camera,
	_test_save_overwrite,
	_test_ai_memory,
]


func _run() -> void:
	var shard := 0
	var shard_count := 1
	var filter := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shard="):
			var parts := arg.trim_prefix("--shard=").split("/")
			shard = int(parts[0]) - 1
			shard_count = int(parts[1]) if parts.size() == 2 else 0
		elif arg.begins_with("--only="):
			filter = arg.trim_prefix("--only=")
		else:
			shard_count = 0
	if shard_count < 1 or shard < 0 or shard >= shard_count:
		printerr("Usage: -- [--shard=1/4] [--only=<part of a test name>]")
		quit(2)
		return
	var ran := 0
	for i in _tests.size():
		if i % shard_count != shard or not (filter.is_empty() or _tests[i].get_method().contains(filter)):
			continue
		var started := Time.get_ticks_msec()
		await _tests[i].call()
		print("    %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
		ran += 1
	print("")
	if ran == 0:
		printerr("No test matches.")
		quit(2)
	elif _failures == 0:
		print("ALL TESTS PASSED (%d checks)" % _checks)
		quit(0)
	else:
		print("%d of %d CHECKS FAILED" % [_failures, _checks])
		quit(1)


func _begin(test_name: String) -> void:
	_current = test_name
	print("- " + test_name)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("  FAIL [%s]: %s" % [_current, message])


func _check_eq(actual: Variant, expected: Variant, message: String) -> void:
	_check(actual == expected, "%s (expected %s, got %s)" % [message, expected, actual])


#region Pure data tests

func _test_cap_rule() -> void:
	_begin("cap rule splits 300 by player count")
	var rule: RTSCapRule = load(ADDON + "defaults/default_cap_rule.tres")
	_check_eq(rule.get_unit_cap(2), 150, "2 players")
	_check_eq(rule.get_unit_cap(3), 100, "3 players")
	_check_eq(rule.get_unit_cap(4), 75, "4 players")
	_check_eq(rule.get_building_cap(4), 75, "building cap 4 players")
	var custom := RTSCapRule.new()
	custom.unit_cap_overrides = {2: 200}
	_check_eq(custom.get_unit_cap(2), 200, "override wins")


func _test_cost_and_damage_table() -> void:
	_begin("costs and damage table")
	var cost := RTSCost.make({"food": 50, "wood": 20})
	_check_eq(cost.get_amount(&"food"), 50, "food amount")
	_check_eq(cost.get_amount(&"gold"), 0, "missing amount is 0")
	_check_eq(cost.scaled(0.5).get_amount(&"wood"), 10, "scaled cost")
	_check(RTSCost.new().is_free(), "empty cost is free")
	var table: RTSDamageTable = load(ADDON + "defaults/default_damage_table.tres")
	_check_eq(table.get_multiplier(&"siege", &"building"), 3.0, "siege vs building")
	_check_eq(table.get_multiplier(&"melee", &"light"), 1.0, "default multiplier")


func _test_sample_data_is_valid() -> void:
	_begin("sample faction and settings validate")
	var faction: RTSFactionData = load(SAMPLE + "kingdom_faction.tres")
	_check(faction != null, "faction loads")
	var errors := faction.get_validation_errors()
	_check(errors.is_empty(), "faction errors: %s" % [errors])
	var settings: RTSMatchSettings = load(ADDON + "samples/sample_match_settings.tres")
	errors = settings.get_validation_errors()
	_check(errors.is_empty(), "settings errors: %s" % [errors])
	_check_eq(settings.palette.size(), 8, "palette has 8 colors")
	for entry in faction.units + faction.buildings:
		var node := (entry as RTSEntityData).scene.instantiate()
		_check(node is RTSEntity, "%s scene root is an RTSEntity" % entry.id)
		node.free()

func _test_formation() -> void:
	_begin("formation offsets")
	var offsets := RTSMath.formation_offsets(9, 1.5, Vector3.FORWARD)
	_check_eq(offsets.size(), 9, "one slot per unit")
	var center := Vector3.ZERO
	for offset in offsets:
		center += offset
	_check((center / 9.0).length() < 0.01, "formation is centered")
	var unique := {}
	for offset in offsets:
		unique[Vector2i(roundi(offset.x * 10), roundi(offset.z * 10))] = true
	_check_eq(unique.size(), 9, "no two slots overlap")

#endregion


#region Match tests

## Starts the sample map. Computer players get no AI unless [param with_ai] is true,
## so tests stay deterministic. [param all_computer] makes every slot a bot.
func _start_sandbox(with_ai := false, all_computer := false, map := "sandbox") -> Node:
	var sandbox: Node = load(ADDON + "samples/%s/%s.tscn" % [map, map]).instantiate()
	var rts_match := sandbox.get_node("Match") as RTSMatch
	rts_match.create_ai = with_ai
	if all_computer:
		rts_match.settings = rts_match.settings.duplicate(true)
		for slot in rts_match.settings.players:
			slot.controller = RTSPlayerSlot.Controller.COMPUTER
	root.add_child(sandbox)
	await process_frame
	await process_frame
	return sandbox


## Runs the simulation for [param seconds] of game time (sped up).
func _simulate(seconds: float, speed := 10.0) -> void:
	Engine.time_scale = speed
	var elapsed := 0.0
	while elapsed < seconds:
		await physics_frame
		elapsed += 1.0 / Engine.physics_ticks_per_second * Engine.time_scale
	Engine.time_scale = 1.0


func _controller(sandbox: Node) -> RTSPlayerController:
	return sandbox.get_node("PlayerController") as RTSPlayerController


func _stop_sandbox(sandbox: Node) -> void:
	sandbox.queue_free()
	await process_frame


func _find_entity(rts_match: RTSMatch, player_id: int, id: StringName) -> RTSEntity:
	for entity in rts_match.get_entities(player_id):
		if entity.data.id == id:
			return entity
	return null


func _test_match_setup() -> void:
	_begin("match creates players and starting entities")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	_check(rts_match != null, "match is current")
	_check(rts_match.started, "match started")
	_check_eq(rts_match.players.size(), 2, "two players")
	var p0 := rts_match.get_player(0)
	_check_eq(p0.unit_cap, 150, "unit cap")
	_check_eq(p0.building_cap, 150, "building cap")
	_check_eq(p0.get_resource(&"food"), 200, "starting food")
	var starting_units := 0
	for data in p0.faction.starting_entities:
		if data is RTSUnitData:
			starting_units += 1
	_check_eq(p0.unit_count, starting_units, "starting units spawned")
	_check_eq(p0.building_count, 1, "1 town center")
	_check_eq(p0.population_used, starting_units, "population used")
	_check_eq(p0.population_provided, 5, "town center provides 5")
	_check(p0.color != rts_match.get_player(1).color, "players have different colors")
	var tc := _find_entity(rts_match, 0, &"town_center")
	_check(tc != null and tc.get_component(RTSProductionComponent) != null, "town center has production")
	var health := tc.get_component(RTSHealthComponent) as RTSHealthComponent
	_check(is_equal_approx(health.max_health, 2400.0 * 1.1), "faction bonus on landmark health")
	await _stop_sandbox(sandbox)
	_check(RTSMatch.current == null, "match cleared on exit")


func _test_production_and_population() -> void:
	_begin("training costs resources, respects population and spawns units")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	var tc := _find_entity(rts_match, 0, &"town_center")
	var production := tc.get_component(RTSProductionComponent) as RTSProductionComponent
	var villager: RTSUnitData = load(SAMPLE + "units/villager_data.tres")
	var spearman: RTSUnitData = load(SAMPLE + "units/spearman_data.tres")
	var house: RTSBuildingData = load(SAMPLE + "buildings/house_data.tres")
	var start_units := p0.unit_count

	_check_eq(production.get_queue_error(spearman), "not_trainable_here", "town center cannot train spearmen")
	var food := p0.get_resource(&"food")
	_check(production.enqueue(villager), "queue villager")
	_check_eq(p0.get_resource(&"food"), food - 50, "paid 50 food")

	# Fill population to capacity, then training must wait.
	while p0.population_used < p0.get_population_capacity():
		rts_match.spawn_entity(villager, 0, Vector3(-20, 0, 30))
	production.advance(30.0)
	_check_eq(production.get_blocked_reason(), "population", "blocked by population")
	var units_before := p0.unit_count

	# A house adds capacity and unblocks the queue.
	var capacity := p0.get_population_capacity()
	rts_match.spawn_entity(house, 0, Vector3(-40, 0, 40))
	_check_eq(p0.get_population_capacity(), capacity + 5, "house adds 5")
	production.advance(1.0)
	_check_eq(p0.population_reserved, 1, "population reserved while training")
	production.advance(30.0)
	_check_eq(p0.unit_count, units_before + 1, "queue resumed after house")
	_check_eq(p0.population_reserved, 0, "reservation released")
	_check(start_units > 0, "faction has starting units")

	# Cancel refunds.
	p0.add_resource(&"food", 500)
	var food_before := p0.get_resource(&"food")
	production.enqueue(villager)
	production.cancel(0)
	_check_eq(p0.get_resource(&"food"), food_before, "cancel refunds")

	# Cap limits capacity even with many houses.
	for i in 40:
		rts_match.spawn_entity(house, 0, Vector3(-50 + i * 2.5, 0, 50))
	_check_eq(p0.get_population_capacity(), 150, "capacity limited by unit cap")
	await _stop_sandbox(sandbox)

	_begin("construction progress activates buildings")
	sandbox = await _start_sandbox()
	rts_match = RTSMatch.current
	var p1 := rts_match.get_player(1)
	var provided := p1.population_provided
	var foundation := rts_match.spawn_entity(house, 1, Vector3(40, 0, -40), 0.0, null, false) as RTSBuilding
	_check_eq(p1.population_provided, provided, "foundation adds no population")
	var health := foundation.get_component(RTSHealthComponent) as RTSHealthComponent
	_check(health.current_health < health.max_health * 0.2, "foundation starts with low health")
	var barracks: RTSBuildingData = load(SAMPLE + "buildings/barracks_data.tres")
	var barracks_site := rts_match.spawn_entity(barracks, 1, Vector3(45, 0, -45), 0.0, null, false)
	_check_eq((barracks_site.get_component(RTSProductionComponent) as RTSProductionComponent).get_queue_error(spearman), "not_constructed", "foundation cannot produce")
	foundation.add_construction_progress(0.5)
	_check(not foundation.is_constructed, "half built")
	_check(foundation.add_construction_progress(0.5), "completes")
	_check_eq(p1.population_provided, provided + 5, "completed house adds population")
	_check(is_equal_approx(health.current_health, health.max_health), "completed building at full health")
	await _stop_sandbox(sandbox)


func _test_research_and_modifiers() -> void:
	_begin("research at research buildings applies modifiers and unlocks")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	p0.add_resource(&"food", 2000)
	p0.add_resource(&"gold", 2000)
	p0.add_resource(&"wood", 2000)
	var blacksmith_data: RTSBuildingData = load(SAMPLE + "buildings/blacksmith_data.tres")
	var barracks_data: RTSBuildingData = load(SAMPLE + "buildings/barracks_data.tres")
	var padded: RTSTechData = load(SAMPLE + "techs/padded_armor.tres")
	var iron: RTSTechData = load(SAMPLE + "techs/iron_spears.tres")
	var wheelbarrow: RTSTechData = load(SAMPLE + "techs/wheelbarrow.tres")
	var spearman: RTSUnitData = load(SAMPLE + "units/spearman_data.tres")
	var pikeman: RTSUnitData = load(SAMPLE + "units/pikeman_data.tres")
	var villager: RTSUnitData = load(SAMPLE + "units/villager_data.tres")

	var tc := _find_entity(rts_match, 0, &"town_center")
	var tc_production := tc.get_component(RTSProductionComponent) as RTSProductionComponent
	_check_eq(tc_production.get_queue_error(padded), "not_researchable_here", "padded armor only at blacksmith")

	var blacksmith := rts_match.spawn_entity(blacksmith_data, 0, Vector3(8, 0, 0))
	var smith := blacksmith.get_component(RTSProductionComponent) as RTSProductionComponent
	var barracks := rts_match.spawn_entity(barracks_data, 0, Vector3(-8, 0, 0))
	var barracks_production := barracks.get_component(RTSProductionComponent) as RTSProductionComponent

	_check_eq(smith.get_queue_error(iron), "unavailable", "iron spears needs padded armor")
	_check_eq(barracks_production.get_queue_error(pikeman), "locked", "pikeman locked")
	var soldier := rts_match.spawn_entity(spearman, 0, Vector3(0, 0, 8))
	var soldier_health := soldier.get_component(RTSHealthComponent) as RTSHealthComponent
	_check_eq(soldier_health.max_health, 45.0, "spearman base health")

	_check(smith.enqueue(padded), "queue padded armor")
	_check(not smith.can_queue(padded), "cannot queue the same tech twice")
	smith.advance(100.0)
	_check(p0.has_tech(padded), "padded armor researched")
	_check_eq(p0.get_stat(spearman, &"armor"), 1.0, "infantry armor +1")
	_check_eq(soldier_health.max_health, 60.0, "existing spearman upgraded")
	_check_eq(p0.get_stat(villager, &"max_health"), 25.0, "villager unaffected")

	_check(smith.enqueue(iron), "queue iron spears")
	smith.advance(100.0)
	_check(p0.is_unlocked(pikeman), "pikeman unlocked")
	_check(barracks_production.can_queue(pikeman), "pikeman trainable")

	_check(tc_production.enqueue(wheelbarrow), "wheelbarrow at town center")
	tc_production.advance(100.0)
	_check(is_equal_approx(p0.get_stat(villager, &"gather_rate"), 0.6), "villager gather +20%")
	_check(not rts_match.get_player(1).has_tech(padded), "other player unaffected")
	await _stop_sandbox(sandbox)


func _test_health_and_destroy() -> void:
	_begin("damage, armor table and destruction")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var p1 := rts_match.get_player(1)
	var house: RTSBuildingData = load(SAMPLE + "buildings/house_data.tres")
	var building := rts_match.spawn_entity(house, 1, Vector3(0, 0, -10))
	var health := building.get_component(RTSHealthComponent) as RTSHealthComponent
	_check_eq(p1.get_population_capacity(), 10, "house counted")
	var dealt := health.take_damage(100.0, &"melee")
	_check_eq(dealt, 60.0, "melee vs building is 60%")
	health.take_damage(100000.0, &"siege")
	_check(health.is_dead(), "house dead")
	await process_frame
	_check_eq(p1.get_population_capacity(), 5, "destroyed house removes population")
	_check_eq(p1.building_count, 1, "building count updated")
	await _stop_sandbox(sandbox)



func _test_movement_and_order_queue() -> void:
	_begin("movement, order queue and stop")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var spearman: RTSUnitData = load(SAMPLE + "units/spearman_data.tres")
	var unit := rts_match.spawn_entity(spearman, 0, Vector3(-30, 0, 40)) as RTSUnit
	var a := Vector3(-24, 0, 40)
	var b := Vector3(-24, 0, 34)
	unit.issue(RTSOrder.move(a))
	unit.issue(RTSOrder.move(b), true)
	_check_eq(unit.get_queued_orders().size(), 1, "second move is queued")
	await _simulate(8.0)
	_check(RTSMath.flat_distance(unit.global_position, b) < 1.0, "reached the queued waypoint (at %s)" % unit.global_position)
	_check(unit.is_idle(), "idle after the queue")
	unit.issue(RTSOrder.move(Vector3(-40, 0, 40)))
	await _simulate(0.5)
	unit.stop()
	var stopped_at := unit.global_position
	await _simulate(1.0)
	_check(RTSMath.flat_distance(unit.global_position, stopped_at) < 0.2, "stop halts movement")
	await _stop_sandbox(sandbox)


func _test_gathering() -> void:
	_begin("villagers gather, carry and drop off")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	var villager := _find_entity(rts_match, 0, &"villager") as RTSUnit
	var bush := rts_match.find_nearest_source(&"food", villager.global_position, 40.0, 0)
	_check(bush != null, "a berry bush near the base")
	var source := bush.get_component(RTSResourceSourceComponent) as RTSResourceSourceComponent
	var start_amount := source.amount
	var food := p0.get_resource(&"food")
	var gatherer := villager.get_component(RTSGathererComponent) as RTSGathererComponent
	villager.issue(RTSOrder.gather(bush))
	_check(villager.current_order != null and villager.current_order.type == RTSOrder.Type.GATHER, "gather order accepted")
	await _simulate(60.0)
	_check(p0.get_resource(&"food") > food, "food was delivered (%d -> %d)" % [food, p0.get_resource(&"food")])
	_check(source.amount < start_amount, "bush was depleted a bit")
	_check(gatherer.state != RTSGathererComponent.State.IDLE, "still working")
	# A spearman cannot gather.
	var spearman: RTSUnitData = load(SAMPLE + "units/spearman_data.tres")
	var soldier := rts_match.spawn_entity(spearman, 0, villager.global_position) as RTSUnit
	soldier.issue(RTSOrder.gather(bush))
	_check(soldier.current_order == null, "soldiers ignore gather orders")
	await _stop_sandbox(sandbox)


func _test_placement_and_construction() -> void:
	_begin("placing a building and constructing it")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	var controller := _controller(sandbox)
	var house: RTSBuildingData = load(SAMPLE + "buildings/house_data.tres")
	var tc := _find_entity(rts_match, 0, &"town_center")
	_check_eq(controller.get_placement_error(house, tc.global_position), "blocked", "cannot place on the town center")
	var builders: Array[RTSEntity] = []
	for entity in rts_match.get_entities(0):
		if entity.data.id == &"villager" and builders.size() < 2:
			builders.append(entity)
	controller.set_selection(builders)
	var spot := controller.snap_position(tc.global_position + Vector3(0, 0, 9), house)
	var wood := p0.get_resource(&"wood")
	var capacity := p0.get_population_capacity()
	var foundation := controller.place_building(house, spot)
	_check(foundation != null, "foundation placed")
	_check_eq(p0.get_resource(&"wood"), wood - 25, "house cost paid")
	_check(not foundation.is_constructed, "starts as a foundation")
	_check((builders[0] as RTSUnit).current_order != null, "builders got a build order")
	await _simulate(30.0)
	_check(foundation.is_constructed, "two villagers finished the house (progress %.2f)" % foundation.construction_progress)
	_check_eq(p0.get_population_capacity(), capacity + 5, "house adds population")
	p0.add_resource(&"wood", -p0.get_resource(&"wood"))
	_check_eq(controller.get_placement_error(house, spot + Vector3(6, 0, 0)), "cannot_afford", "needs wood")
	await _stop_sandbox(sandbox)


func _test_combat() -> void:
	_begin("combat: melee units fight, towers shoot")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var spearman: RTSUnitData = load(SAMPLE + "units/spearman_data.tres")
	var pikeman: RTSUnitData = load(SAMPLE + "units/pikeman_data.tres")
	var mine := rts_match.spawn_entity(pikeman, 0, Vector3(0, 0, 30)) as RTSUnit
	var theirs := rts_match.spawn_entity(spearman, 1, Vector3(3, 0, 30)) as RTSUnit
	mine.issue(RTSOrder.attack(theirs))
	await _simulate(20.0)
	_check(not is_instance_valid(theirs) or theirs.is_removed(), "the pikeman killed the spearman")
	_check(mine.is_idle(), "attacker is idle after the kill")
	# Idle aggressive units acquire targets on their own.
	var intruder := rts_match.spawn_entity(spearman, 1, mine.global_position + Vector3(4, 0, 0)) as RTSUnit
	await _simulate(3.0)
	var attack := mine.get_component(RTSAttackComponent) as RTSAttackComponent
	_check(attack.target == intruder or not is_instance_valid(intruder), "idle unit auto-targets an enemy in vision")
	# The town center shoots arrows at enemies in range.
	var tc := _find_entity(rts_match, 0, &"town_center")
	var raider := rts_match.spawn_entity(spearman, 1, tc.global_position + Vector3(0, 0, 5)) as RTSUnit
	var raider_health := raider.get_component(RTSHealthComponent) as RTSHealthComponent
	raider.issue(RTSOrder.move(raider.global_position))
	await _simulate(6.0)
	_check(not is_instance_valid(raider) or raider_health.current_health < raider_health.max_health, "town center arrows hit the raider")
	await _stop_sandbox(sandbox)


func _test_rally_point() -> void:
	_begin("rally point sends new units")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	var house: RTSBuildingData = load(SAMPLE + "buildings/house_data.tres")
	rts_match.spawn_entity(house, 0, Vector3(-50, 0, 50))
	var tc := _find_entity(rts_match, 0, &"town_center")
	var production := tc.get_component(RTSProductionComponent) as RTSProductionComponent
	var villager: RTSUnitData = load(SAMPLE + "units/villager_data.tres")
	production.rally_point = tc.global_position + Vector3(6, 0, 6)
	production.enqueue(villager)
	var spawned: Array = []
	production.item_completed.connect(func(_item: Resource, result: Object) -> void: spawned.append(result))
	production.advance(60.0)
	_check_eq(spawned.size(), 1, "villager trained")
	var unit := spawned[0] as RTSUnit
	_check(unit.current_order != null and unit.current_order.type == RTSOrder.Type.MOVE, "new unit walks to the rally point")
	_check(p0.unit_count > 0, "player has units")
	await _stop_sandbox(sandbox)

#endregion


#region Step 3: victory, teams and computer players

func _test_ai_data_is_valid() -> void:
	_begin("AI profiles, difficulties and 4-player settings validate")
	var faction: RTSFactionData = load(SAMPLE + "kingdom_faction.tres")
	_check_eq(faction.ai_profiles.size(), 3, "three sample personalities")
	for profile in faction.ai_profiles:
		_check(profile.get_validation_errors().is_empty(), "profile '%s' is valid" % profile.display_name)
	var settings: RTSMatchSettings = load(ADDON + "samples/sample_match_settings_4p.tres")
	_check(settings.get_validation_errors().is_empty(), "4-player settings errors: %s" % [settings.get_validation_errors()])
	_check_eq(settings.ai_difficulties.size(), 4, "four difficulty levels")
	_check(settings.get_ai_difficulty(RTSPlayerSlot.Difficulty.EASY).think_interval
			> settings.get_ai_difficulty(RTSPlayerSlot.Difficulty.EXPERT).think_interval, "easy thinks slower than expert")
	var same_team := RTSMatchSettings.new()
	same_team.players = [settings.players[0], settings.players[1]]
	_check(not same_team.get_validation_errors().is_empty(), "a match with only allies is rejected")
	var step := RTSAIBuildStep.new()
	_check(not step.get_validation_errors().is_empty(), "empty build step is rejected")


func _test_victory_and_defeat() -> void:
	_begin("conquest: losing everything defeats a player and ends the match")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	var p1 := rts_match.get_player(1)
	var defeated: Array = []
	var ended: Array = []
	rts_match.player_defeated.connect(func(player: RTSPlayer) -> void: defeated.append(player))
	rts_match.match_ended.connect(func(winners: Array[RTSPlayer]) -> void: ended.append(winners))
	rts_match.check_victory()
	_check(not p0.is_defeated and not p1.is_defeated, "nobody is defeated at the start")
	# Only units left still counts under conquest.
	_find_entity(rts_match, 1, &"town_center").destroy()
	await process_frame
	rts_match.check_victory()
	_check(not p1.is_defeated, "units alone keep a player in the game")
	# A landmark rule: lose the town center, lose the game.
	var landmark := RTSEliminationCondition.new()
	landmark.count_units = false
	landmark.required_tags = [&"landmark"]
	_check(landmark.is_defeated(p1, rts_match), "landmark rule defeats a player without town centers")
	_check(not landmark.is_defeated(p0, rts_match), "landmark rule keeps a player with a town center")
	for entity in p1.get_entities():
		entity.destroy()
	await process_frame
	rts_match.check_victory()
	_check(p1.is_defeated, "player 2 is defeated")
	_check_eq(defeated.size(), 1, "player_defeated emitted once")
	_check(rts_match.ended, "match ended")
	_check(ended.size() == 1 and ended[0].size() == 1 and ended[0][0] == p0, "player 1 wins")
	await _stop_sandbox(sandbox)


func _test_teams() -> void:
	_begin("teams: allies share victory, the match ends when one team remains")
	var sandbox := await _start_sandbox(false, false, "skirmish_4p")
	var rts_match := RTSMatch.current
	_check_eq(rts_match.players.size(), 4, "four players")
	var you := rts_match.get_player(0)
	var ally := rts_match.get_player(1)
	var enemy_a := rts_match.get_player(2)
	var enemy_b := rts_match.get_player(3)
	_check_eq(you.unit_cap, 75, "4-player unit cap")
	_check(you.is_ally(ally) and not you.is_enemy(ally), "same team are allies")
	_check(you.is_enemy(enemy_a) and enemy_a.is_ally(enemy_b), "other team are enemies")
	var ally_villager := _find_entity(rts_match, 1, &"villager")
	var my_villager := _find_entity(rts_match, 0, &"villager")
	_check(not my_villager.is_enemy_of(ally_villager), "allied units do not fight")
	rts_match.defeat_player(enemy_a)
	await process_frame
	_check(not rts_match.ended, "one enemy left: the match goes on")
	_check(_find_entity(rts_match, 2, &"town_center") == null, "defeated player's entities are removed")
	rts_match.defeat_player(ally)
	await process_frame
	_check(not rts_match.ended, "a defeated ally does not end the match")
	rts_match.defeat_player(enemy_b)
	await process_frame
	_check(rts_match.ended, "match ended")
	_check(rts_match.winners.has(you) and rts_match.winners.size() == 1, "the surviving team member wins")
	await _stop_sandbox(sandbox)


func _test_ai_economy() -> void:
	_begin("AI: trains workers, gathers, builds houses and follows its build order")
	var sandbox := await _start_sandbox(true)
	var rts_match := RTSMatch.current
	_check(rts_match.ai_controllers.has(1) and not rts_match.ai_controllers.has(0), "only the computer player gets an AI")
	var ai := rts_match.ai_controllers[1]
	_check(ai.profile != null and ai.difficulty != null, "AI picked a profile and difficulty")
	_check(ai.worker_data != null and ai.worker_data.id == &"villager", "AI found its worker unit")
	_check(ai.military_data.size() >= 2, "AI found its military units")
	var p1 := rts_match.get_player(1)
	var spot: Variant = ai.find_build_spot(load(SAMPLE + "buildings/barracks_data.tres"), ai.home, 6.0, 30.0)
	_check(spot != null and rts_match.get_space_error(load(SAMPLE + "buildings/barracks_data.tres"), spot) == "", "AI finds free building spots")
	await _simulate(150.0, 12.0)
	ai.refresh()
	_check(ai.workers.size() >= 8, "AI trained workers (has %d)" % ai.workers.size())
	var gathering := 0
	for unit in ai.workers:
		var gatherer := unit.get_component(RTSGathererComponent) as RTSGathererComponent
		var builder := unit.get_component(RTSBuilderComponent) as RTSBuilderComponent
		if gatherer.get_work_resource() != &"" or builder.get_target() != null:
			gathering += 1
	_check(gathering >= ai.workers.size() - 1, "workers are busy (%d of %d)" % [gathering, ai.workers.size()])
	_check(ai.count_owned(load(SAMPLE + "buildings/house_data.tres")) >= 1, "AI built a house")
	_check(p1.building_count >= 3, "AI has grown its base (%d buildings)" % p1.building_count)
	_check(ai.builder.step_index > 0, "AI is working through its build order")
	await _stop_sandbox(sandbox)


func _test_ai_unit_choice() -> void:
	_begin("AI: picks counters from the damage table")
	var sandbox := await _start_sandbox(true)
	var ai := RTSMatch.current.ai_controllers[1]
	ai.difficulty = ai.difficulty.duplicate()
	ai.difficulty.uses_counters = true
	var spearman: RTSUnitData = load(SAMPLE + "units/spearman_data.tres")
	var pikeman: RTSUnitData = load(SAMPLE + "units/pikeman_data.tres")
	var archer: RTSUnitData = load(SAMPLE + "units/archer_data.tres")
	ai.seen_enemy_units = {pikeman: 10}
	_check(ai.military.score_unit(spearman) > ai.military.score_unit(archer), "melee over archers against heavy pikemen")
	ai.seen_enemy_units = {archer: 10}
	_check(ai.military.score_unit(pikeman) > ai.military.score_unit(spearman), "heavy pikemen against archers")
	ai.seen_enemy_units.clear()
	_check(ai.military.choose_unit(load(SAMPLE + "buildings/barracks_data.tres")) == spearman, "locked pikemen are never chosen")
	await _stop_sandbox(sandbox)


func _test_ai_attacks_and_wins() -> void:
	_begin("AI: attacks with its army and wins against an undefended player")
	var sandbox := await _start_sandbox(true)
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	var ai := rts_match.ai_controllers[1]
	ai.difficulty = ai.difficulty.duplicate()
	ai.difficulty.first_attack_time = 0.0
	ai.difficulty.omniscient = true
	ai.profile = ai.profile.duplicate()
	ai.profile.first_attack_size = 6
	# Player 1 keeps only a house and one villager far from the town center.
	for entity in p0.get_entities():
		entity.destroy()
	var house: RTSBuildingData = load(SAMPLE + "buildings/house_data.tres")
	rts_match.spawn_entity(house, 0, Vector3(-30, 0, 30))
	rts_match.spawn_entity(load(SAMPLE + "units/villager_data.tres"), 0, Vector3(-27, 0, 30))
	var spearman: RTSUnitData = load(SAMPLE + "units/spearman_data.tres")
	for i in 8:
		rts_match.spawn_entity(spearman, 1, Vector3(25 + i, 0, -10))
	await process_frame
	ai.think(1.0)
	_check_eq(ai.military.state, RTSAIMilitary.State.ATTACKING, "AI attacks once its army is big enough")
	var won := false
	for i in 18:
		await _simulate(10.0, 12.0)
		if rts_match.ended:
			won = true
			break
	_check(won and p0.is_defeated, "AI destroyed the last house and villager")
	_check(rts_match.winners.has(rts_match.get_player(1)), "computer player wins")
	await _stop_sandbox(sandbox)


func _test_bot_match() -> void:
	_begin("bot vs bot: 10 minutes of two computer players")
	var sandbox := await _start_sandbox(true, true)
	var rts_match := RTSMatch.current
	_check_eq(rts_match.ai_controllers.size(), 2, "two bots")
	# Judge the economy by its best minute: a raid just before the end may cost workers.
	var best_economy: Dictionary[int, int] = {}
	for minute in 10:
		await _simulate(60.0, 15.0)
		for ai: RTSAIController in rts_match.ai_controllers.values():
			ai.refresh()
			# Workers sheltering from a raid still count.
			var economy := ai.workers.size()
			for building in ai.buildings:
				economy += building.garrison.size()
			best_economy[ai.player_id] = maxi(best_economy.get(ai.player_id, 0), economy)
	for ai: RTSAIController in rts_match.ai_controllers.values():
		_check(not ai.player.is_defeated, "bot %d still alive" % ai.player_id)
		_check(best_economy[ai.player_id] >= 10, "bot %d built an economy (%d workers)" % [ai.player_id, best_economy[ai.player_id]])
		_check(ai.buildings.size() >= 5, "bot %d built a base (%d buildings)" % [ai.player_id, ai.buildings.size()])
		_check(ai.army.size() + ai.count_queued(ai.military_data[0]) > 0 or ai.known_enemies.size() > 0, "bot %d has an army or has scouted" % ai.player_id)
	await _stop_sandbox(sandbox)

#endregion


func _test_team_color_fallback() -> void:
	_begin("team color: per-color material copies for the Compatibility renderer")
	var original: ShaderMaterial = load(ADDON + "materials/team_full.tres")
	var blue := RTSTeamColorComponent._material_for(original, Color(0.29, 0.47, 0.76))
	var blue_again := RTSTeamColorComponent._material_for(original, Color(0.29, 0.47, 0.76))
	var red := RTSTeamColorComponent._material_for(original, Color(0.75, 0.31, 0.3))
	_check(blue == blue_again, "one shared copy per color")
	_check(blue != red and blue != original, "different colors get different copies")
	_check(blue.get_shader_parameter(&"use_material_color") == true, "copy uses the material color")


#region Step 4: fog of war and editor tools

func _test_fog_of_war() -> void:
	_begin("fog of war: team vision, exploration and hidden enemies")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	await process_frame
	var fog := rts_match.fog
	_check(fog != null and fog.enabled, "the map has fog of war")
	var tc := _find_entity(rts_match, 0, &"town_center")
	var enemy_tc := _find_entity(rts_match, 1, &"town_center")
	fog.refresh()
	_check(fog.is_visible_at(tc.global_position), "own base is visible")
	_check(not fog.is_explored_at(enemy_tc.global_position), "enemy base starts unexplored")
	_check(not enemy_tc.visible, "unseen enemy building is hidden")
	var spearman: RTSUnitData = load(SAMPLE + "units/spearman_data.tres")
	var enemy_unit := rts_match.spawn_entity(spearman, 1, Vector3(0, 0, 0))
	fog.refresh()
	_check(not enemy_unit.visible, "enemy unit out of sight is hidden")
	var scout := rts_match.spawn_entity(spearman, 0, Vector3(2, 0, 0))
	fog.refresh()
	_check(enemy_unit.visible, "enemy unit in sight is shown")
	scout.global_position = enemy_tc.global_position + Vector3(0, 0, 5)
	fog.refresh()
	_check(enemy_tc.visible, "enemy building is shown once seen")
	scout.destroy()
	await process_frame
	fog.refresh()
	_check(enemy_tc.visible, "a discovered building stays on the map")
	_check(fog.is_explored_at(enemy_tc.global_position) and not fog.is_visible_at(enemy_tc.global_position), "seen ground stays explored")
	_check(not enemy_unit.visible, "the enemy unit is hidden again")
	await _stop_sandbox(sandbox)


func _test_content_check() -> void:
	_begin("content check: find and validate content")
	var content := RTSContentCheck.find_content("res://addons/rts_engine/samples")
	_check(content.has(SAMPLE + "kingdom_faction.tres"), "content scan finds the faction")
	_check(RTSContentCheck.validate_project("res://addons/rts_engine").is_empty(), "all sample content is valid")
	var broken := (load(SAMPLE + "units/villager_data.tres") as RTSUnitData).duplicate()
	broken.id = &""
	broken.scene = null
	_check(not broken.get_validation_errors().is_empty(), "a unit without id or scene is reported")


func _test_skirmish_menu() -> void:
	_begin("skirmish menu, launch, pause and speed")
	var menu := load(ADDON + "samples/menu/skirmish_menu.tscn").instantiate() as RTSSkirmishMenu
	root.add_child(menu)
	current_scene = menu
	await process_frame
	_check_eq(menu.slots.size(), 2, "menu starts with two players")
	_check(menu.get_setup_errors().is_empty(), "default setup is valid: %s" % [menu.get_setup_errors()])
	menu.slots.append(menu._new_slot(false))
	_check(not menu.get_setup_errors().is_empty(), "three players do not fit the 2-player map")
	menu._select_map(1)
	_check_eq(menu.slots.size(), 3, "four-player map keeps three players")
	_check_eq(menu._map_starts.size(), 4, "preview reads four start points")
	menu.slots[0].human = false
	_check(not menu.get_setup_errors().is_empty(), "a setup without a human is refused")
	menu.slots[2].human = true
	menu.slots[0].team = 1
	menu.slots[1].team = 1
	_check(menu.get_setup_errors().is_empty(), "setup with human in seat 3 is valid: %s" % [menu.get_setup_errors()])
	_check_eq(menu.slots[0].color != menu.slots[2].color, true, "new players get free colors")
	_check(menu.start_match(), "match starts")
	for i in 4:
		await process_frame
	var map := current_scene
	_check(map != menu and is_instance_valid(map), "map became the current scene")
	var rts := RTSMatch.current
	_check(rts != null and rts.players.size() == 3, "match has three players")
	if rts == null:
		return
	_check_eq(rts.get_local_player_id(), 2, "local player is seat 3")
	_check_eq(rts.players[0].team, rts.players[1].team, "teams carried over")
	var controller := map.get_node("PlayerController") as RTSPlayerController
	_check_eq(controller.player_id, 2, "controller commands the human seat")
	_check_eq(rts.fog.viewer_player_id, 2, "fog shows the human seat")
	var rig := map.get_node("CameraRig") as Node3D
	_check(rig.global_position.distance_to(rts.get_start_position(2)) < 14.0, "camera starts at home (%s vs %s)" % [rig.global_position, rts.get_start_position(2)])
	_check_eq(rts.ai_controllers.size(), 2, "two bots")

	var hud := map.get_node("Hud") as RTSHud
	hud.toggle_pause_menu()
	_check(paused, "pause menu pauses the match")
	hud.set_speed(2.0)
	_check_eq(Engine.time_scale, 2.0, "speed buttons set the time scale")
	hud.change_speed(1)
	_check_eq(Engine.time_scale, 3.0, "speed up steps to 3x")
	hud.toggle_pause_menu()
	_check(not paused, "closing the menu resumes")
	RTSSkirmish.restart(self)
	for i in 4:
		await process_frame
	_check(current_scene != map and RTSMatch.current != null and RTSMatch.current.players.size() == 3, "restart relaunches with the same players")
	_check_eq(Engine.time_scale, 1.0, "restart resets speed")
	RTSSkirmish.leave(self)
	for i in 4:
		await process_frame
	_check(current_scene is RTSSkirmishMenu, "leaving returns to the menu")
	if current_scene is RTSSkirmishMenu:
		_check_eq((current_scene as RTSSkirmishMenu).slots.size(), 3, "menu remembers the setup")
		_check_eq((current_scene as RTSSkirmishMenu).map_index, 1, "menu remembers the map")
	RTSSkirmish.menu_scene_path = ""
	RTSSkirmish.last_scene_path = ""
	if current_scene != null:
		current_scene.queue_free()
	await process_frame


func _test_siege() -> void:
	_begin("siege: rams hit only buildings, bots add them later")
	var sandbox := await _start_sandbox(true)
	var rts_match := RTSMatch.current
	var ram_data: RTSUnitData = load(SAMPLE + "units/battering_ram_data.tres")
	var spearman: RTSUnitData = load(SAMPLE + "units/spearman_data.tres")
	var house_data: RTSBuildingData = load(SAMPLE + "buildings/house_data.tres")
	var ram := rts_match.spawn_entity(ram_data, 0, Vector3(0, 0, 30)) as RTSUnit
	var enemy := rts_match.spawn_entity(spearman, 1, Vector3(2.5, 0, 30)) as RTSUnit
	enemy.issue(RTSOrder.move(enemy.global_position))
	var attack := ram.get_component(RTSAttackComponent) as RTSAttackComponent
	_check(not attack.can_handle_order(RTSOrder.attack(enemy)), "a ram refuses to attack a unit")
	_check(_controller(sandbox).get_default_order(ram, enemy) == null, "right-clicking a unit with a ram is just a move")
	var house := rts_match.spawn_entity(house_data, 1, Vector3(0, 0, 25)) as RTSBuilding
	await _simulate(2.0)
	_check(attack.target == house, "an idle ram picks the building, not the nearer unit")
	var house_health := house.get_component(RTSHealthComponent) as RTSHealthComponent
	await _simulate(8.0)
	_check(not is_instance_valid(house) or house_health.current_health < house_health.max_health * 0.6, "the ram smashes the house")
	var table := rts_match.settings.damage_table
	_check(table.get_multiplier(&"pierce", &"siege") < 0.5, "arrows barely hurt siege")

	var ai := rts_match.ai_controllers[1]
	ai.profile = load(SAMPLE + "ai/balanced.tres")
	var workshop: RTSBuildingData = load(SAMPLE + "buildings/siege_workshop_data.tres")
	ai.refresh()
	_check(ai.military.choose_unit(workshop) == null, "no rams while the army is small")
	for i in ai.profile.siege_min_army:
		rts_match.spawn_entity(spearman, 1, Vector3(-20 + i, 0, -30))
	ai.refresh()
	_check(ai.military.choose_unit(workshop) == ram_data, "a ram once the army is big enough")
	_check(RTSAIMilitary.is_siege(ram_data) and not RTSAIMilitary.is_siege(spearman), "siege is detected from the weapon")
	await _stop_sandbox(sandbox)


func _test_ai_stone() -> void:
	_begin("AI: towers and extra town centers spend stone")
	var sandbox := await _start_sandbox(true)
	var rts_match := RTSMatch.current
	var ai := rts_match.ai_controllers[1]
	ai.profile = load(SAMPLE + "ai/balanced.tres")
	var tower: RTSBuildingData = load(SAMPLE + "buildings/watch_tower_data.tres")
	var center: RTSBuildingData = load(SAMPLE + "buildings/town_center_data.tres")
	ai.refresh()
	_check_eq(ai.builder.get_tower_type(), tower, "the tower is found from the data")
	_check_eq(ai.builder.get_expansion_type(), center, "the town center is the expansion building")
	var spot: Variant = ai.builder.find_tower_spot(tower)
	_check(spot != null, "a tower spot is found")
	if spot != null:
		var enemy_start := rts_match.get_start_position(0)
		_check(RTSMath.flat_distance(spot, enemy_start) < RTSMath.flat_distance(ai.home, enemy_start), "the first tower faces the enemy")
		var placed := rts_match.spawn_entity(tower, 1, spot)
		ai.refresh()
		var next: Variant = ai.builder.find_tower_spot(tower)
		_check(placed != null and (next == null or RTSMath.flat_distance(next, spot) > 8.0), "the next tower goes somewhere else")
	var site: Variant = ai.builder.find_expansion_site(center)
	_check(site != null and RTSMath.flat_distance(site, ai.home) >= 26.0, "an expansion site away from the base")
	await _stop_sandbox(sandbox)


func _test_garrison() -> void:
	_begin("garrison: shelter, extra arrows, leave on order or destruction")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var tc := _find_entity(rts_match, 0, &"town_center") as RTSBuilding
	var villagers: Array[RTSUnit] = []
	for entity in rts_match.get_entities(0):
		if entity.data.id == &"villager":
			villagers.append(entity as RTSUnit)
	var ram := rts_match.spawn_entity(load(SAMPLE + "units/battering_ram_data.tres"), 0, tc.global_position + Vector3(6, 0, 6)) as RTSUnit
	_check(not tc.can_garrison(ram), "a ram does not fit through the door (tag rule)")
	var controller := _controller(sandbox)
	_check(controller.get_default_order(villagers[0], tc) != null and controller.get_default_order(villagers[0], tc).type == RTSOrder.Type.GARRISON, "right-clicking the town center garrisons")
	for v in villagers:
		v.issue(RTSOrder.garrison(tc))
	await _simulate(6.0)
	_check_eq(tc.garrison.size(), villagers.size(), "all villagers went inside")
	_check(not villagers[0].visible and villagers[0].is_garrisoned(), "garrisoned units are hidden")
	_check(rts_match.grid.query(tc.global_position, 4.0).all(func(e: RTSEntity) -> bool: return not (e is RTSUnit)), "garrisoned units cannot be targeted")
	var attack := tc.get_component(RTSAttackComponent) as RTSAttackComponent
	_check_eq(attack.get_extra_shots(), villagers.size(), "one extra arrow per garrisoned villager")
	villagers[0].issue(RTSOrder.move(tc.global_position + Vector3(8, 0, 8)))
	_check(not villagers[0].is_garrisoned() and villagers[0].visible, "a new order brings a unit out")
	_check_eq(tc.garrison.size(), villagers.size() - 1, "it left the garrison")
	var enemy := rts_match.spawn_entity(load(SAMPLE + "units/spearman_data.tres"), 1, tc.global_position + Vector3(0, 0, 7)) as RTSUnit
	enemy.issue(RTSOrder.move(enemy.global_position))
	var enemy_health := enemy.get_component(RTSHealthComponent) as RTSHealthComponent
	await _simulate(4.0)
	_check(not is_instance_valid(enemy) or enemy_health.current_health < enemy_health.max_health * 0.6, "a full town center shreds a raider")
	var inside := tc.garrison.duplicate()
	tc.destroy()
	await process_frame
	_check(inside.all(func(u: RTSUnit) -> bool: return is_instance_valid(u) and not u.is_garrisoned() and u.visible), "destroying the building lets everyone out")
	await _stop_sandbox(sandbox)

	_begin("garrison: bots shelter workers from a raid")
	sandbox = await _start_sandbox(true)
	rts_match = RTSMatch.current
	var ai := rts_match.ai_controllers[1]
	var their_tc := _find_entity(rts_match, 1, &"town_center") as RTSBuilding
	for i in 4:
		var raider := rts_match.spawn_entity(load(SAMPLE + "units/spearman_data.tres"), 0, their_tc.global_position + Vector3(-3 + i * 1.5, 0, 8))
		(raider as RTSUnit).issue(RTSOrder.move(raider.global_position))
	await _simulate(6.0)
	_check(their_tc.garrison.size() > 0, "workers took shelter (%d inside)" % their_tc.garrison.size())
	for entity in rts_match.get_entities(0):
		if entity.data.id == &"spearman":
			entity.destroy()
	await _simulate(6.0)
	_check_eq(their_tc.garrison.size(), 0, "workers came back out after the raid")
	ai.refresh()
	_check(ai.workers.size() >= 3, "they are workers again (%d)" % ai.workers.size())
	await _stop_sandbox(sandbox)


func _test_icons() -> void:
	_begin("icons: rendered pictures for content and commands")
	_check(RTSContentCheck.find_content("res://").size() > 20, "content search works from res://")
	var villager: RTSUnitData = load(SAMPLE + "units/villager_data.tres")
	_check_eq(RTSIconRenderer.icon_path_for(villager, SAMPLE + "units/villager_data.tres"), SAMPLE + "units/icons/villager.png", "icon path sits next to the data")
	_check(RTSIconRenderer.scene_for(villager) == villager.scene, "units are pictured from their scene")
	var wheelbarrow: RTSTechData = load(SAMPLE + "techs/wheelbarrow.tres")
	_check(RTSIconRenderer.scene_for(wheelbarrow) != null, "techs are pictured from their icon scene")
	var faction: RTSFactionData = load(SAMPLE + "kingdom_faction.tres")
	var missing: PackedStringArray = []
	for item: Resource in faction.units + faction.buildings + faction.techs:
		if item.get("icon") == null:
			missing.append(String(item.get("id")))
	_check(missing.is_empty(), "every sample unit, building and tech has an icon (missing: %s)" % ", ".join(missing))
	_check(villager.icon != null and villager.icon.get_width() == 128, "icons are 128 px")
	for command in [&"stop", &"attack_move", &"ungarrison"]:
		_check(RTSHud.command_icon(command) != null, "command icon '%s' exists" % command)
	_check_eq(RTSIconRenderer.assign_icons(SAMPLE), 0, "assigning again changes nothing")
	if DisplayServer.get_name() != "headless":
		var image: Image = await RTSIconRenderer.new().render(self, villager.scene)
		_check(image != null and image.get_width() == 128 and image.detect_alpha() != Image.ALPHA_NONE, "renders a transparent 128 px image")


func _test_card_hotkeys() -> void:
	_begin("command card hotkeys")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var controller := _controller(sandbox)
	var hud := sandbox.get_node("Hud") as RTSHud
	var tc := _find_entity(rts_match, 0, &"town_center") as RTSBuilding
	controller.set_selection([tc] as Array[RTSEntity])
	for i in 3:
		await process_frame
	var key := InputEventKey.new()
	key.physical_keycode = KEY_T
	key.pressed = true
	_check_eq(RTSInput.card_key_label(1), "T", "slot 2 is bound to T")
	var production := tc.get_component(RTSProductionComponent) as RTSProductionComponent
	var before := production.get_queue().size()
	hud._unhandled_input(key)
	_check_eq(production.get_queue().size(), before + 1, "T trains the second card item (villager)")
	_check(not hud.press_card_slot(14), "an empty slot does nothing")
	var villager := _find_entity(rts_match, 0, &"villager")
	controller.set_selection([villager] as Array[RTSEntity])
	for i in 3:
		await process_frame
	var house: RTSBuildingData = load(SAMPLE + "buildings/house_data.tres")
	var slot := -1
	for i in hud._card_grid.get_child_count():
		var button := hud._card_grid.get_child(i) as Button
		if button != null and button.tooltip_text.begins_with(house.display_name):
			slot = i
	_check(slot >= 0, "the house is on the villager's card")
	if slot >= 0:
		hud.press_card_slot(slot)
		_check(controller.mode == RTSPlayerController.Mode.PLACE_BUILDING and controller.placing == house, "the hotkey starts placing a house")
		controller.cancel_mode()
	await _stop_sandbox(sandbox)


func _test_save_load() -> void:
	_begin("save and load a match")
	var sandbox := await _start_sandbox(true)
	current_scene = sandbox
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	p0.add_resource(&"wood", 321)
	p0.add_tech(load(SAMPLE + "techs/wheelbarrow.tres"))
	var tc := _find_entity(rts_match, 0, &"town_center") as RTSBuilding
	rts_match.spawn_entity(load(SAMPLE + "buildings/house_data.tres"), 0, tc.global_position + Vector3(-10, 0, -8))
	var production := tc.get_component(RTSProductionComponent) as RTSProductionComponent
	production.enqueue(load(SAMPLE + "units/villager_data.tres"))
	production.enqueue(load(SAMPLE + "units/villager_data.tres"))
	production.rally_point = tc.global_position + Vector3(10, 0, 4)
	var villagers: Array[RTSUnit] = []
	for entity in rts_match.get_entities(0):
		if entity.data.id == &"villager":
			villagers.append(entity as RTSUnit)
	tc.garrison_unit(villagers[0])
	var walker := villagers[1]
	walker.global_position = tc.global_position + Vector3(-9, 0, 9)
	(walker.get_component(RTSHealthComponent) as RTSHealthComponent).take_damage(7.0)
	walker.issue(RTSOrder.move(tc.global_position + Vector3(-20, 0, 20)))
	await _simulate(3.0)
	var before := {
		"elapsed": rts_match.elapsed,
		"wood": p0.get_resource(&"wood"),
		"food": p0.get_resource(&"food"),
		"entities": rts_match.get_entities().size(),
		"p1_entities": rts_match.get_entities(1).size(),
		"population": p0.population_used,
		"queue": production.get_queue().size(),
		"progress": production.get_progress_ratio(),
		"walker_pos": walker.global_position,
		"walker_hp": (walker.get_component(RTSHealthComponent) as RTSHealthComponent).current_health,
		"garrison": tc.garrison.size(),
		"ai_step": rts_match.ai_controllers[1].builder.step_index,
	}
	_check_eq(RTSSaveGame.save_match(rts_match, "selftest"), OK, "saved")
	_check(RTSSaveGame.has_save("selftest"), "save files exist")
	var loaded := RTSSaveGame.load_match(self, "selftest")
	_check(loaded != null, "load starts")
	for i in 4:
		await process_frame
	var restored := RTSMatch.current
	_check(restored != null and restored != rts_match and current_scene == loaded, "the saved match replaces the running one")
	if restored == null or restored == rts_match:
		return
	var r0 := restored.get_player(0)
	var rtc := _find_entity(restored, 0, &"town_center") as RTSBuilding
	var rproduction := rtc.get_component(RTSProductionComponent) as RTSProductionComponent
	_check(absf(restored.elapsed - before["elapsed"]) < 0.5, "time restored")
	_check_eq(r0.get_resource(&"wood"), before["wood"], "wood restored")
	_check_eq(r0.get_resource(&"food"), before["food"], "food restored")
	_check(r0.has_tech_id(&"wheelbarrow"), "tech restored")
	_check_eq(restored.get_entities().size(), before["entities"], "same number of entities")
	_check_eq(restored.get_entities(1).size(), before["p1_entities"], "same enemy entities")
	_check_eq(r0.population_used, before["population"], "population restored")
	_check_eq(rproduction.get_queue().size(), before["queue"], "production queue restored")
	_check(absf(rproduction.get_progress_ratio() - before["progress"]) < 0.05, "production progress restored")
	_check(rproduction.rally_point is Vector3, "rally point restored")
	_check_eq(rtc.garrison.size(), before["garrison"], "garrison restored")
	# The walker is the damaged unit. It keeps walking while the frames above pass.
	var rwalker: RTSUnit = null
	for entity in restored.get_entities(0):
		var health := entity.get_component(RTSHealthComponent) as RTSHealthComponent
		if entity is RTSUnit and health.is_damaged() and entity.global_position.distance_to(before["walker_pos"]) < 4.0:
			rwalker = entity
	_check(rwalker != null, "units keep their place")
	if rwalker != null:
		_check_eq((rwalker.get_component(RTSHealthComponent) as RTSHealthComponent).current_health, before["walker_hp"], "health restored")
		_check(rwalker.current_order != null and rwalker.current_order.type == RTSOrder.Type.MOVE, "orders restored")
	_check_eq(restored.ai_controllers[1].builder.step_index, before["ai_step"], "bot progress restored")
	_check(before["progress"] > 0.05, "training had started before the save")
	await _simulate(20.0)
	_check_eq(rproduction.get_queue().size(), before["queue"] - 1, "the restored queue keeps training")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RTSSaveGame.save_path("selftest")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RTSSaveGame.settings_path("selftest")))
	current_scene.queue_free()
	current_scene = null
	await process_frame


func _test_click_select() -> void:
	_begin("selection: click, shift-click, double-click and box")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var controller := _controller(sandbox)
	var camera := controller.camera
	var villagers: Array[RTSUnit] = []
	for entity in rts_match.get_entities(0):
		if entity.data.id == &"villager":
			villagers.append(entity as RTSUnit)
	var spot := func(e: RTSEntity) -> Vector2: return camera.unproject_position(e.global_position + Vector3.UP * 1.0)
	var on_screen := villagers.filter(func(v: RTSUnit) -> bool:
		return not camera.is_position_behind(v.global_position) and controller.get_viewport().get_visible_rect().has_point(spot.call(v)))
	_check(on_screen.size() >= 2, "two villagers on screen")
	if on_screen.size() < 2:
		await _stop_sandbox(sandbox)
		return
	var first: RTSUnit = on_screen[0]
	var second: RTSUnit = on_screen[1]
	controller.click_select(spot.call(first), false)
	_check(controller.selection.size() == 1 and controller.pick_entity(spot.call(first)) == controller.selection[0], "click selects one entity")
	var picked_second := controller.pick_entity(spot.call(second))
	controller._last_click_entity = null  # not a double-click
	controller.click_select(spot.call(second), true)
	_check(controller.selection.size() == 2 and controller.selection.has(picked_second), "shift-click adds to the selection")
	controller._last_click_entity = null  # not a double-click
	controller.click_select(spot.call(second), true)
	_check(controller.selection.size() == 1 and not controller.selection.has(picked_second), "shift-click again removes it")
	controller._last_click_entity = null  # not a double-click
	controller.click_select(spot.call(first), false)
	controller.click_select(spot.call(first), false)
	_check(controller.selection.size() >= 2 and controller.selection.all(func(e: RTSEntity) -> bool: return e.data.id == &"villager"), "double-click selects all visible villagers")
	controller.click_select(Vector2(-500, -500), false)
	_check(controller.selection.is_empty(), "clicking nothing clears the selection")
	controller.box_select(controller.get_viewport().get_visible_rect(), false)
	_check(not controller.selection.is_empty() and controller.selection.all(func(e: RTSEntity) -> bool: return e is RTSUnit), "box select prefers units")
	await _stop_sandbox(sandbox)


## Follows the user guide's "add a unit / add a building" steps in code.
func _test_template_workflow() -> void:
	_begin("templates: a new unit and building made by hand work in a match")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	var unit_data := RTSUnitData.new()
	unit_data.id = &"guard"
	unit_data.display_name = "Guard"
	unit_data.tags = [&"infantry", &"military", &"human"]
	unit_data.scene = load(ADDON + "templates/unit_template.tscn")
	unit_data.cost = RTSCost.new()
	unit_data.cost.amounts = {&"food": 40}
	unit_data.build_time = 10.0
	unit_data.weapons = [load(SAMPLE + "weapons/spear.tres")]
	var building_data := RTSBuildingData.new()
	building_data.id = &"guard_house"
	building_data.display_name = "Guard House"
	building_data.scene = load(ADDON + "templates/building_template.tscn")
	building_data.cost = RTSCost.new()
	building_data.cost.amounts = {&"wood": 100}
	building_data.footprint = Vector2i(3, 3)
	building_data.trains = [unit_data]
	var faction := p0.faction.duplicate() as RTSFactionData
	faction.units = faction.units.duplicate()
	faction.buildings = faction.buildings.duplicate()
	faction.units.append(unit_data)
	faction.buildings.append(building_data)
	_check(unit_data.get_validation_errors().is_empty(), "the new unit data is valid: %s" % [unit_data.get_validation_errors()])
	_check(faction.get_validation_errors().is_empty(), "the faction with both is valid: %s" % [faction.get_validation_errors()])
	p0.faction = faction
	var tc := _find_entity(rts_match, 0, &"town_center")
	var spot := tc.global_position + Vector3(10, 0, -6)
	_check_eq(rts_match.get_placement_error(0, building_data, spot), "", "the building can be placed")
	var building := rts_match.spawn_entity(building_data, 0, spot) as RTSBuilding
	_check(building != null and building.data == building_data, "the building template spawns as a building")
	var production := building.get_component(RTSProductionComponent) as RTSProductionComponent
	p0.add_resource(&"food", 100)
	rts_match.spawn_entity(load(SAMPLE + "buildings/house_data.tres"), 0, tc.global_position + Vector3(-10, 0, -8))
	_check(production.enqueue(unit_data), "it trains the new unit: %s" % production.get_queue_error(unit_data))
	await _simulate(12.0)
	var guard := _find_entity(rts_match, 0, &"guard") as RTSUnit
	_check(guard != null, "the new unit came out")
	if guard != null:
		_check(guard.get_component(RTSAttackComponent) != null and guard.get_component(RTSMoverComponent) != null, "the unit template can move and fight")
	await _stop_sandbox(sandbox)


func _test_hud_live_labels() -> void:
	_begin("HUD: live labels survive training, rebuilt queues and destroyed selections")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var controller := _controller(sandbox)
	var hud := sandbox.get_node("Hud") as RTSHud
	var p0 := rts_match.get_player(0)
	p0.add_resource(&"food", 500)
	var tc := _find_entity(rts_match, 0, &"town_center") as RTSBuilding
	rts_match.spawn_entity(load(SAMPLE + "buildings/house_data.tres"), 0, tc.global_position + Vector3(-10, 0, -8))
	var production := tc.get_component(RTSProductionComponent) as RTSProductionComponent
	var villager: RTSUnitData = load(SAMPLE + "units/villager_data.tres")
	controller.set_selection([tc] as Array[RTSEntity])
	for i in 3:
		production.enqueue(villager)
	await process_frame
	var most := 0
	for step in 16:
		await _simulate(5.0)
		most = maxi(most, hud._dynamic_labels.size())
	_check_eq(production.get_queue().size(), 0, "three villagers trained with the town center selected")
	_check(most <= 4, "old queue bars are dropped when the queue is rebuilt (at most %d live labels)" % most)
	var unit := _find_entity(rts_match, 0, &"villager")
	controller.set_selection([unit] as Array[RTSEntity])
	await process_frame
	var labels := hud._dynamic_labels.size()
	_check(labels >= 2, "a selected unit has live health and status labels")
	# Freed behind the HUD's back (no removed signal): updaters must notice, not error.
	for child in hud._selection_box.get_children():
		child.free()
	await process_frame
	_check_eq(hud._dynamic_labels.size(), 0, "updaters for freed labels are dropped")
	controller.set_selection([tc] as Array[RTSEntity])
	production.enqueue(villager)
	await process_frame
	tc.destroy()
	await process_frame
	await process_frame
	_check(controller.selection.is_empty() and hud._dynamic_labels.is_empty(), "destroying the selected building clears its live labels")
	await _stop_sandbox(sandbox)


func _unit(rts_match: RTSMatch, id: String, player_id: int, position: Vector3) -> RTSUnit:
	return rts_match.spawn_entity(load(SAMPLE + "units/%s_data.tres" % id), player_id, position) as RTSUnit


func _toughen(entity: RTSEntity) -> RTSHealthComponent:
	var health := entity.get_component(RTSHealthComponent) as RTSHealthComponent
	health.max_health = 100000.0
	health.current_health = 100000.0
	return health


func _test_orders_beat_auto_targets() -> void:
	_begin("orders: a new order replaces a target the unit picked by itself")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var mine := _unit(rts_match, "spearman", 0, Vector3(0, 0, 30))
	var theirs := _unit(rts_match, "villager", 1, Vector3(3, 0, 30))
	_toughen(theirs)
	_toughen(mine)
	var attack := mine.get_component(RTSAttackComponent) as RTSAttackComponent
	await _simulate(3.0)
	_check(attack.target == theirs, "the idle spearman attacks on its own")
	var away := Vector3(-18, 0, 30)
	mine.issue(RTSOrder.move(away))
	_check(attack.target == null, "a move order drops the target")
	await _simulate(10.0)
	_check(RTSMath.flat_distance(mine.global_position, away) < 1.0, "it walks away from the fight (at %s)" % mine.global_position)
	mine.global_position = Vector3(1, 0, 30)
	await _simulate(2.0)
	_check(attack.target == theirs, "idle again, it finds a new target")
	mine.stop()
	_check(attack.target == null and not (mine.get_component(RTSMoverComponent) as RTSMoverComponent).moving, "stop also ends the chase")
	# Units turn at their turn speed instead of snapping round.
	var turner := _unit(rts_match, "villager", 0, Vector3(-10, 0, 36))
	turner.rotation.y = 0.0
	(turner.get_component(RTSMoverComponent) as RTSMoverComponent).face(turner.global_position + Vector3(0.1, 0, -5))
	_check_eq(turner.rotation.y, 0.0, "turning takes time")
	await _simulate(1.0)
	_check(turner.global_basis.z.dot(Vector3.FORWARD) > 0.99, "it ends up facing the point")
	await _stop_sandbox(sandbox)


func _test_defensive_leash() -> void:
	_begin("combat: a defensive unit does not follow an enemy across the map")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var post := Vector3(-20, 0, 34)
	var guard := _unit(rts_match, "spearman", 0, post)
	_toughen(guard)
	(guard.get_component(RTSAttackComponent) as RTSAttackComponent).stance = RTSAttackComponent.Stance.DEFENSIVE
	var bait := _unit(rts_match, "villager", 1, post + Vector3(5, 0, 0))
	_toughen(bait)
	bait.issue(RTSOrder.move(post + Vector3(40, 0, 0)))
	var farthest := 0.0
	for step in 24:
		await _simulate(0.5)
		farthest = maxf(farthest, RTSMath.flat_distance(guard.global_position, post))
	_check(farthest > 1.0, "the guard chases at first (%.1f m)" % farthest)
	_check(farthest < 10.0, "it stops at its leash (%.1f m)" % farthest)
	await _simulate(4.0)
	_check(RTSMath.flat_distance(guard.global_position, post) < 1.5, "it walks back to its post")
	await _stop_sandbox(sandbox)


func _test_unreachable_move() -> void:
	_begin("movement: an order to a blocked place ends next to it")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var keep_data := (load(SAMPLE + "buildings/house_data.tres") as RTSBuildingData).duplicate() as RTSBuildingData
	keep_data.id = &"keep"
	keep_data.radius = 6.0
	var keep := rts_match.spawn_entity(keep_data, 0, Vector3(0, 0, 42))
	await _simulate(4.0)  # let the navigation mesh rebake around it
	var unit := _unit(rts_match, "spearman", 0, keep.global_position + Vector3(10, 0, 0))
	unit.issue(RTSOrder.move(keep.global_position))
	await _simulate(12.0)
	_check(unit.is_idle(), "the unit gives up and becomes idle")
	var distance := RTSMath.flat_distance(unit.global_position, keep.global_position)
	_check(distance > 4.5 and distance < 9.0, "it waits beside the building (%.1f m from its center)" % distance)
	await _stop_sandbox(sandbox)


func _test_garrison_safety() -> void:
	_begin("garrison: units inside cannot be attacked and come out apart")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var tc := _find_entity(rts_match, 0, &"town_center") as RTSBuilding
	var victim := _unit(rts_match, "villager", 0, tc.global_position + Vector3(0, 0, 6))
	var archer := _unit(rts_match, "archer", 1, tc.global_position + Vector3(0, 0, 10))
	_toughen(archer)
	var health := _toughen(victim)
	archer.issue(RTSOrder.attack(victim))
	await _simulate(3.0)
	_check(health.current_health < health.max_health, "the archer hits the villager outside")
	tc.garrison_unit(victim)
	await _simulate(1.0)
	var inside_health := health.current_health
	await _simulate(4.0)
	_check_eq(health.current_health, inside_health, "no more damage once inside")
	_check((archer.get_component(RTSAttackComponent) as RTSAttackComponent).target != victim, "the archer lost its target")
	archer.destroy()
	for entity in rts_match.get_entities(0):
		if entity.data.id == &"villager" and entity != victim:
			tc.garrison_unit(entity as RTSUnit)
	var units := tc.garrison.duplicate()
	tc.ungarrison_all()
	var closest := INF
	for i in units.size():
		for j in i:
			closest = minf(closest, RTSMath.flat_distance(units[i].global_position, units[j].global_position))
	_check(units.size() >= 4 and closest > 0.5, "%d units come out at different spots (closest pair %.2f m)" % [units.size(), closest])
	await _stop_sandbox(sandbox)


func _test_transfer() -> void:
	_begin("capture: a building changes owner with its queue refunded and its garrison let out")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var p0 := rts_match.get_player(0)
	var p1 := rts_match.get_player(1)
	var tc := _find_entity(rts_match, 0, &"town_center") as RTSBuilding
	rts_match.spawn_entity(load(SAMPLE + "buildings/house_data.tres"), 0, tc.global_position + Vector3(-10, 0, -8))
	var food := [p0.get_resource(&"food"), p1.get_resource(&"food")]
	var production := tc.get_component(RTSProductionComponent) as RTSProductionComponent
	production.enqueue(load(SAMPLE + "units/villager_data.tres"))
	production.advance(0.1)
	_check(p0.population_reserved > 0, "training reserves population")
	var guest := _find_entity(rts_match, 0, &"villager") as RTSUnit
	tc.garrison_unit(guest)
	rts_match.transfer_entity(tc, 1)
	_check_eq(tc.player_id, 1, "the new owner has the building")
	_check_eq(p0.population_reserved, 0, "the old owner's reservation is released")
	_check_eq([p0.get_resource(&"food"), p1.get_resource(&"food")], food, "the old owner is refunded, the new one is not")
	_check(not guest.is_garrisoned(), "the old owner's units are let out")
	tc.garrison_unit(_unit(rts_match, "villager", 1, tc.global_position + Vector3(0, 0, 6)))
	var convert := tc.garrison[0]
	rts_match.transfer_entity(convert, 0)
	_check(not convert.is_garrisoned() and tc.garrison.is_empty(), "a converted unit leaves the other side's building")
	await _stop_sandbox(sandbox)


func _test_large_entities() -> void:
	_begin("large buildings: found, blocked and splashed by their edge")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var castle_data := (load(SAMPLE + "buildings/house_data.tres") as RTSBuildingData).duplicate() as RTSBuildingData
	castle_data.id = &"castle"
	castle_data.radius = 12.0
	var center := Vector3(0, 0, 40)
	var castle := rts_match.spawn_entity(castle_data, 1, center) as RTSBuilding
	var unit := _unit(rts_match, "spearman", 0, center + Vector3(-13.5, 0, 0))
	_check(rts_match.find_nearest_enemy(unit, 2.0) == castle, "an enemy whose edge is in range is found")
	_check_eq(rts_match.get_space_error(load(SAMPLE + "buildings/house_data.tres"), center + Vector3(-11, 0, 0)), "blocked", "cannot build inside it")
	var weapon := (load(SAMPLE + "weapons/spear.tres") as RTSWeaponData).duplicate() as RTSWeaponData
	weapon.splash_radius = 1.0
	var health := castle.get_component(RTSHealthComponent) as RTSHealthComponent
	RTSProjectile.apply_hit(unit, null, 50.0, weapon, center + Vector3(-12.5, 0, 0))
	_check(health.current_health < health.max_health, "splash next to its wall hurts it")
	await _stop_sandbox(sandbox)


func _test_control_groups_and_idle_workers() -> void:
	_begin("controls: groups survive losses, idle worker skips sheltered ones")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	var controller := _controller(sandbox)
	var a := _unit(rts_match, "spearman", 0, Vector3(0, 0, 30))
	var b := _unit(rts_match, "spearman", 0, Vector3(2, 0, 30))
	controller.set_selection([a, b] as Array[RTSEntity])
	var key := InputEventKey.new()
	key.physical_keycode = KEY_1
	key.ctrl_pressed = true
	controller._on_key(key)
	a.destroy()
	await process_frame
	await process_frame
	controller.set_selection([] as Array[RTSEntity])
	key.ctrl_pressed = false
	controller._on_key(key)
	_check_eq(controller.selection, [b] as Array[RTSEntity], "the group recalls the survivor")
	var tc := _find_entity(rts_match, 0, &"town_center") as RTSBuilding
	for entity in rts_match.get_entities(0):
		if entity.data.id == &"villager":
			tc.garrison_unit(entity as RTSUnit)
	controller.set_selection([] as Array[RTSEntity])
	controller.select_next_idle_worker()
	_check(controller.selection.is_empty(), "sheltered workers are not idle workers")
	await _stop_sandbox(sandbox)


func _test_speed_and_camera() -> void:
	_begin("game speed: the menu's choice applies, the camera ignores it")
	var menu := load(ADDON + "samples/menu/skirmish_menu.tscn").instantiate() as RTSSkirmishMenu
	RTSSkirmishMenu._saved = {}
	root.add_child(menu)
	current_scene = menu
	await process_frame
	menu.speed_index = 2
	_check(menu.start_match(), "match starts")
	for i in 4:
		await process_frame
	_check_eq(Engine.time_scale, RTSSkirmishMenu.SPEEDS[2], "the match runs at the chosen speed")
	_check_eq(RTSMatch.current.settings.game_speed, 1.0, "training speed is not multiplied a second time")
	var rig := current_scene.get_node("CameraRig") as RTSCameraRig
	rig.edge_pan_margin = 0
	Input.action_press(RTSInput.CAMERA_LEFT)
	var moved: Array[float] = []
	for speed: float in [1.0, 2.0]:
		Engine.time_scale = speed
		rig.focus(Vector3.ZERO)
		rig._process(0.1 * speed)  # what the engine passes for 0.1 s of real time
		moved.append(rig.global_position.length())
	Input.action_release(RTSInput.CAMERA_LEFT)
	_check(moved[0] > 0.1 and is_equal_approx(moved[0], moved[1]), "the camera pans equally fast at 1x and 2x (%s)" % [moved])
	Engine.time_scale = 1.0
	RTSSkirmishMenu._saved = {}
	RTSSkirmish.menu_scene_path = ""
	RTSSkirmish.last_scene_path = ""
	RTSSkirmish.last_settings = null
	current_scene.queue_free()
	await process_frame


func _test_save_overwrite() -> void:
	_begin("save: overwriting a slot loads the new settings, not cached ones")
	var sandbox := await _start_sandbox()
	var rts_match := RTSMatch.current
	rts_match.settings = rts_match.settings.duplicate() as RTSMatchSettings
	rts_match.settings.game_speed = 1.0
	RTSSaveGame.save_match(rts_match, "selftest_overwrite")
	var first := RTSSaveGame.load_settings("selftest_overwrite")
	rts_match.settings.game_speed = 3.0
	RTSSaveGame.save_match(rts_match, "selftest_overwrite")
	var second := RTSSaveGame.load_settings("selftest_overwrite")
	_check(first != null and first.game_speed == 1.0, "the first save has its settings")
	_check(second != null and second.game_speed == 3.0, "the second save has the new ones")
	_check(second.players[0].faction == rts_match.settings.players[0].faction, "shared resources such as factions are reused")
	for path in [RTSSaveGame.save_path("selftest_overwrite"), RTSSaveGame.settings_path("selftest_overwrite")]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await _stop_sandbox(sandbox)


func _test_ai_memory() -> void:
	_begin("AI: counts each enemy once and forgets units that moved away")
	var sandbox := await _start_sandbox(true)
	var rts_match := RTSMatch.current
	var ai := rts_match.ai_controllers[1]
	ai.set_active(false)
	var watcher := _unit(rts_match, "spearman", 1, Vector3(0, 0, 30))
	var scouted := _unit(rts_match, "spearman", 0, Vector3(4, 0, 30))
	for i in 10:
		ai.scout.think(1.0)
	_check_eq(ai.seen_enemy_units.get(scouted.data, 0), 1, "one spearman seen ten times counts once")
	var old_position := scouted.global_position
	scouted.global_position = Vector3(-50, 0, -50)
	rts_match.grid.update(scouted)
	var next := ai.military.find_target_position(rts_match.get_player(0), old_position)
	_check(RTSMath.flat_distance(next, old_position) > 1.0, "the army does not wait where the enemy used to be")
	scouted.destroy()
	watcher.destroy()
	await process_frame
	ai.scout.think(1.0)
	_check(not ai.seen_enemy_units.has(load(SAMPLE + "units/spearman_data.tres")), "a dead unit no longer counts")
	await _stop_sandbox(sandbox)


#endregion
