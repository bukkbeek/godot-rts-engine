extends SceneTree
## Developer tool: performance check with 300 units and 300 buildings.
##
## Spawns 150 buildings and 150 units for each of two players on the sandbox map,
## sends both armies into each other, and prints frame times.
## Run from the project root (headless measures game logic only, not rendering):
##   godot --headless --path . --script res://tools/stress_test.gd
## Without --headless it also measures rendering on your GPU.
## Options: SECONDS=20 (measured time), UNITS=150 and BUILDINGS=150 per player.

const SAMPLE := "res://addons/rts_engine/samples/kingdom/"


## Records the time at the start or end of every physics tick and process frame.
class Probe extends Node:
	var stamps: Array[int] = []
	var process_stamps: Array[int] = []

	func _physics_process(_delta: float) -> void:
		stamps.append(Time.get_ticks_usec())

	func _process(_delta: float) -> void:
		process_stamps.append(Time.get_ticks_usec())


func _init() -> void:
	var seconds := float(_env("SECONDS", "20"))
	var units_each := int(_env("UNITS", "150"))
	var buildings_each := int(_env("BUILDINGS", "150"))
	if _env("TICKS", "") != "":
		Engine.physics_ticks_per_second = int(_env("TICKS", "60"))
	# Measure real work, not frame pacing.
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var scene: PackedScene = load("res://addons/rts_engine/samples/sandbox/sandbox.tscn")
	var root_node := scene.instantiate()
	var rts := root_node.get_node("Match") as RTSMatch
	rts.create_ai = false
	rts.map_half_size = Vector2(90, 90)
	get_root().add_child(root_node)
	await process_frame
	await process_frame
	var house: RTSBuildingData = load(SAMPLE + "buildings/house_data.tres")
	var types: Array[RTSUnitData] = [load(SAMPLE + "units/spearman_data.tres"), load(SAMPLE + "units/archer_data.tres"),
			load(SAMPLE + "units/villager_data.tres")]
	for player_id in 2:
		var side := -1.0 if player_id == 0 else 1.0
		# Buildings: a grid behind each army.
		var columns := 15
		for i in buildings_each:
			var x := (i % columns - columns / 2.0) * 3.2
			var z := side * (62.0 + (i / columns) * 3.2)
			rts.spawn_entity(house, player_id, Vector3(x, 0, clampf(z, -88, 88)))
		# Units: a block facing the enemy.
		for i in units_each:
			var x := (i % 25 - 12) * 1.3
			var z := side * (20.0 + (i / 25) * 1.3)
			var unit := rts.spawn_entity(types[i % types.size()], player_id, Vector3(x, 0, z)) as RTSUnit
			unit.issue(RTSOrder.attack_move(Vector3(x, 0, -side * 40.0)))
	print("spawned %d entities" % rts.get_entities().size())
	if _env("AVOID", "1") == "0":
		for entity in rts.get_entities():
			var mover := entity.get_component(RTSMoverComponent) as RTSMoverComponent
			if mover != null and mover.agent != null:
				mover.agent.avoidance_enabled = false
	var disable := _env("DISABLE", "")
	if disable != "":
		for entity in rts.get_entities():
			for component in entity.get_components():
				if (disable == "attack" and component is RTSAttackComponent) or (disable == "mover" and component is RTSMoverComponent) \
						or (disable == "all") or (disable == "agent" and component is RTSMoverComponent):
					if disable == "agent":
						var agent := (component as RTSMoverComponent).agent
						if agent != null:
							agent.process_mode = Node.PROCESS_MODE_DISABLED
					else:
						component.set_physics_process(false)
						component.set_process(false)
	if _env("NAV", "1") == "0":
		root_node.get_node("Navigation").free()
	# Let navigation settle.
	for i in 30:
		await process_frame
	var first := Probe.new()
	first.process_physics_priority = -100000
	first.process_priority = -100000
	var last_probe := Probe.new()
	last_probe.process_physics_priority = 100000
	last_probe.process_priority = 100000
	get_root().add_child(first)
	get_root().add_child(last_probe)
	var frames: Array[float] = []
	var process_times: Array[float] = []
	var physics_times: Array[float] = []
	var start := Time.get_ticks_usec()
	var last := start
	while (Time.get_ticks_usec() - start) / 1000000.0 < seconds:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		process_times.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		physics_times.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		last = now
	var alive := [0, 0]
	for entity in rts.get_entities():
		if entity is RTSUnit and entity.player_id >= 0:
			alive[entity.player_id] += 1
	print("frames %d  avg %.2f ms  p95 %.2f ms  max %.2f ms  (~%.0f fps)" % [frames.size(), _avg(frames), _pct(frames, 0.95), frames.max(), 1000.0 / _avg(frames)])
	var ticks: Array[float] = []
	for i in mini(first.stamps.size(), last_probe.stamps.size()):
		ticks.append((last_probe.stamps[i] - first.stamps[i]) / 1000.0)
	var processes: Array[float] = []
	for i in mini(first.process_stamps.size(), last_probe.process_stamps.size()):
		processes.append((last_probe.process_stamps[i] - first.process_stamps[i]) / 1000.0)
	print("script physics per tick: avg %.2f ms  p95 %.2f ms  max %.2f ms  (%d ticks)" % [_avg(ticks), _pct(ticks, 0.95), ticks.max(), ticks.size()])
	print("script process per frame: avg %.2f ms  p95 %.2f ms" % [_avg(processes), _pct(processes, 0.95)])
	print("units alive: %s" % [alive])
	quit()


func _avg(values: Array[float]) -> float:
	var total := 0.0
	for value in values:
		total += value
	return total / maxf(values.size(), 1)


func _pct(values: Array[float], fraction: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[mini(int(sorted.size() * fraction), sorted.size() - 1)]


func _env(key: String, fallback: String) -> String:
	var value := OS.get_environment(key)
	return value if value != "" else fallback
