extends SceneTree
## Developer tool: plays a headless computer-vs-computer match and prints a timeline.
##
## Use it to tune AI profiles and difficulties. Every slot is switched to a bot.
## Run from the project root:
##   godot --headless --path . --script res://tools/bot_match.gd
## Options (environment variables):
##   MAP=sandbox|skirmish_4p   which sample map (default sandbox)
##   MINUTES=30                game minutes before stopping (default 30)
##   SPEED=15                  time scale (default 15)
##   DIFF=1,2                  difficulty per slot (0 easy .. 3 expert)

var rts: RTSMatch


func _init() -> void:
	var map := _env("MAP", "sandbox")
	var minutes := float(_env("MINUTES", "30"))
	var scene: PackedScene = load("res://addons/rts_engine/samples/%s/%s.tscn" % [map, map])
	var root_node := scene.instantiate()
	rts = root_node.get_node("Match")
	var settings: RTSMatchSettings = rts.settings.duplicate(true)
	var difficulties := _env("DIFF", "").split(",", false)
	for i in settings.players.size():
		settings.players[i].controller = RTSPlayerSlot.Controller.COMPUTER
		if i < difficulties.size():
			settings.players[i].difficulty = int(difficulties[i])
	rts.settings = settings
	for node_name in ["PlayerController", "Hud"]:
		var node := root_node.get_node_or_null(node_name)
		if node != null:
			node.free()
	get_root().add_child(root_node)
	Engine.time_scale = float(_env("SPEED", "15"))
	await process_frame
	await process_frame
	for ai: RTSAIController in rts.ai_controllers.values():
		ai.decided.connect(_on_decided.bind(ai))
	rts.player_defeated.connect(func(player: RTSPlayer) -> void:
		print("%s  %s defeated" % [_time(), player.get_display_name()]))
	rts.match_ended.connect(func(winners: Array[RTSPlayer]) -> void:
		print("%s  match ended, winners: %s" % [_time(), ", ".join(winners.map(func(p: RTSPlayer) -> String: return p.get_display_name()))]))
	var next_report := 60.0
	while rts.elapsed < minutes * 60.0 and not rts.ended:
		await physics_frame
		if rts.elapsed >= next_report:
			next_report += 60.0
			_report()
	if rts.ended:
		_report()
	quit()


func _on_decided(message: String, ai: RTSAIController) -> void:
	if message.begins_with("queued") or message.begins_with("placed house") or message.begins_with("placed farm"):
		return
	print("%s  P%d %s" % [_time(), ai.player_id, message])


func _report() -> void:
	for ai: RTSAIController in rts.ai_controllers.values():
		var player := ai.player
		ai.refresh()
		var inside := 0
		for building in ai.buildings:
			inside += building.garrison.size()
		print("%s  P%d %-9s %-7s workers %2d  army %2d  inside %2d  buildings %2d  pop %3d/%3d  %s  %s" % [
			_time(), ai.player_id, ai.profile.display_name, ai.difficulty.display_name,
			ai.workers.size(), ai.army.size(), inside, ai.buildings.size(),
			player.population_used, player.get_population_capacity(),
			player.get_resources(), RTSAIMilitary.State.keys()[ai.military.state]])


func _time() -> String:
	return "%02d:%02d" % [int(rts.elapsed) / 60, int(rts.elapsed) % 60]


func _env(key: String, fallback: String) -> String:
	var value := OS.get_environment(key)
	return value if value != "" else fallback
