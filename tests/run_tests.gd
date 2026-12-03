extends SceneTree
## Headless test runner for the RTS Engine framework.
##
## Run from the project root:
##   godot --headless --script res://tests/run_tests.gd
## Exits with code 0 when every test passes, 1 otherwise.

const ADDON := "res://addons/rts_engine/"
const SAMPLE := ADDON + "samples/kingdom/"

var _failures: int = 0
var _checks: int = 0
var _current: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_cap_rule()
	_test_cost_and_damage_table()
	_test_sample_data_is_valid()
	await _test_match_setup()
	await _test_production_and_population()
	await _test_research_and_modifiers()
	await _test_health_and_destroy()
	print("")
	if _failures == 0:
		print("ALL TESTS PASSED (%d checks)" % _checks)
	else:
		print("%d of %d CHECKS FAILED" % [_failures, _checks])
	quit(0 if _failures == 0 else 1)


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

#endregion


#region Match tests

func _start_sandbox() -> Node:
	var sandbox: Node = load(ADDON + "samples/sandbox/sandbox.tscn").instantiate()
	root.add_child(sandbox)
	await process_frame
	await process_frame
	return sandbox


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
	_check_eq(p0.unit_count, 3, "3 starting villagers")
	_check_eq(p0.building_count, 1, "1 town center")
	_check_eq(p0.population_used, 3, "population used")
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

	_check_eq(production.get_queue_error(spearman), "not_trainable_here", "town center cannot train spearmen")
	_check(production.enqueue(villager), "queue villager")
	_check_eq(p0.get_resource(&"food"), 150, "paid 50 food")
	production.advance(1.0)
	_check_eq(p0.population_reserved, 1, "population reserved while training")
	production.advance(30.0)
	_check_eq(p0.unit_count, 4, "villager spawned")
	_check_eq(p0.population_reserved, 0, "reservation released")

	# Fill population: 4 used of 5. One more fits, the next is blocked.
	p0.add_resource(&"food", 1000)
	production.enqueue(villager)
	production.enqueue(villager)
	production.advance(30.0)
	_check_eq(p0.unit_count, 5, "fifth villager spawned")
	production.advance(30.0)
	_check_eq(production.get_blocked_reason(), "population", "blocked by population")
	_check_eq(p0.unit_count, 5, "no unit over population")

	# A house adds capacity and unblocks the queue.
	var house: RTSBuildingData = load(SAMPLE + "buildings/house_data.tres")
	rts_match.spawn_entity(house, 0, Vector3(5, 0, 5))
	_check_eq(p0.get_population_capacity(), 10, "house adds 5")
	production.advance(30.0)
	_check_eq(p0.unit_count, 6, "queue resumed after house")

	# Cancel refunds.
	var food_before := p0.get_resource(&"food")
	production.enqueue(villager)
	production.cancel(0)
	_check_eq(p0.get_resource(&"food"), food_before, "cancel refunds")

	# Cap limits capacity even with many houses.
	for i in 40:
		rts_match.spawn_entity(house, 0, Vector3(i, 0, 20))
	_check_eq(p0.get_population_capacity(), 150, "capacity limited by unit cap")

	await _stop_sandbox(sandbox)

	_begin("construction progress activates buildings")
	sandbox = await _start_sandbox()
	rts_match = RTSMatch.current
	var p1 := rts_match.get_player(1)
	var scene: PackedScene = house.scene
	var building := scene.instantiate() as RTSBuilding
	building.data = house
	building.player_id = 1
	building.is_constructed = false
	rts_match.entities_root.add_child(building)
	_check_eq(p1.population_provided, 5, "foundation adds no population")
	var tc1 := _find_entity(rts_match, 1, &"town_center")
	_check(building.get_component(RTSProductionComponent).get_queue_error(null) == "not_constructed", "foundation cannot produce")
	building.add_construction_progress(0.5)
	_check(not building.is_constructed, "half built")
	_check(building.add_construction_progress(0.5), "completes")
	_check_eq(p1.population_provided, 10, "completed house adds population")
	_check(tc1 != null, "player 1 town center exists")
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
	_check_eq(dealt, 25.0, "melee vs building is 25%")
	health.take_damage(100000.0, &"siege")
	_check(health.is_dead(), "house dead")
	await process_frame
	_check_eq(p1.get_population_capacity(), 5, "destroyed house removes population")
	_check_eq(p1.building_count, 1, "building count updated")
	await _stop_sandbox(sandbox)

#endregion
