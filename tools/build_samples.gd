extends SceneTree
## Developer tool: (re)generates the entity templates and the sample "Kingdom" faction.
##
## Run from the project root:
##   godot --headless --script res://tools/build_samples.gd
## Everything is built from primitive meshes (in-house placeholder art).
## Generated files can be edited in the editor afterwards; re-running overwrites them.

const ADDON := "res://addons/rts_engine/"
const SAMPLE := ADDON + "samples/kingdom/"
const MAT := ADDON + "materials/"

var _mats: Dictionary = {}


func _init() -> void:
	for name in ["team_full", "team_cloth", "team_trim", "neutral_skin", "neutral_stone", "neutral_wood", "neutral_metal", "neutral_ground"]:
		_mats[name] = load(MAT + name + ".tres")
	_build_templates()
	_build_kingdom()
	_build_sandbox()
	print("build_samples: done")
	quit()


#region Helpers

func _save(resource: Resource, path: String) -> Resource:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var err := ResourceSaver.save(resource, path)
	if err != OK:
		push_error("Failed to save %s (%d)" % [path, err])
	resource.take_over_path(path)
	return resource


func _mesh(parent: Node, node_name: String, mesh: Mesh, material: String, position: Vector3, rotation_deg := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = _mats[material]
	node.position = position
	node.rotation_degrees = rotation_deg
	parent.add_child(node)
	return node


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	return m


func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	return m


func _cylinder(radius: float, height: float, top_radius := -1.0) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top_radius < 0.0 else top_radius
	m.height = height
	return m


func _prism(size: Vector3) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = size
	return m


func _component(parent: Node, node_name: String, script_path: String) -> Node:
	var node := Node.new()
	node.name = node_name
	node.set_script(load(script_path))
	parent.add_child(node)
	return node


func _entity_root(script_path: String, node_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.set_script(load(script_path))
	return root


func _add_components(root: Node, is_building: bool) -> void:
	_component(root, "Health", ADDON + "components/rts_health_component.gd")
	_component(root, "Selectable", ADDON + "components/rts_selectable_component.gd")
	_component(root, "TeamColor", ADDON + "components/rts_team_color_component.gd")
	if is_building:
		_component(root, "Production", ADDON + "components/rts_production_component.gd")


func _pack(root: Node, path: String) -> PackedScene:
	_set_owner(root, root)
	var scene := PackedScene.new()
	var err := scene.pack(root)
	if err != OK:
		push_error("Failed to pack %s" % path)
	root.free()
	return _save(scene, path)


func _set_owner(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		_set_owner(child, owner_node)


func _human(root: Node3D, body_material := "team_cloth") -> void:
	_mesh(root, "Body", _capsule(0.28, 1.4), body_material, Vector3(0, 0.7, 0))
	_mesh(root, "Head", _sphere(0.18), "neutral_skin", Vector3(0, 1.55, 0))

#endregion


#region Templates

func _build_templates() -> void:
	var unit := _entity_root(ADDON + "core/rts_unit.gd", "UnitTemplate")
	_human(unit)
	_add_components(unit, false)
	_pack(unit, ADDON + "templates/unit_template.tscn")

	var building := _entity_root(ADDON + "core/rts_building.gd", "BuildingTemplate")
	_mesh(building, "Walls", _box(Vector3(3, 2, 3)), "team_trim", Vector3(0, 1, 0))
	_mesh(building, "Roof", _prism(Vector3(3.2, 1.2, 3.2)), "team_full", Vector3(0, 2.6, 0))
	_add_components(building, true)
	_pack(building, ADDON + "templates/building_template.tscn")

#endregion


#region Kingdom sample faction

func _res(script_name: String) -> Resource:
	var r: Resource = load(ADDON + "data/" + script_name + ".gd").new()
	return r


func _cost(values: Dictionary) -> RTSCost:
	return RTSCost.make(values)


func _modifier(stat: StringName, op: int, value: float, tags: Array[StringName] = [], ids: Array[StringName] = []) -> RTSStatModifier:
	var m := RTSStatModifier.new()
	m.stat = stat
	m.operation = op
	m.value = value
	m.target_tags = tags
	m.target_ids = ids
	return m


func _build_kingdom() -> void:
	var food: RTSResourceType = load(ADDON + "defaults/resource_types/food.tres")
	var wood: RTSResourceType = load(ADDON + "defaults/resource_types/wood.tres")
	var gold: RTSResourceType = load(ADDON + "defaults/resource_types/gold.tres")
	var stone: RTSResourceType = load(ADDON + "defaults/resource_types/stone.tres")

	# --- Weapons
	var fists := RTSWeaponData.new()
	fists.display_name = "Tools"
	fists.damage = 3.0
	fists.damage_type = &"melee"
	fists.attack_range = 0.6
	fists.cooldown = 2.0
	_save(fists, SAMPLE + "weapons/villager_tools.tres")

	var spear := RTSWeaponData.new()
	spear.display_name = "Spear"
	spear.damage = 7.0
	spear.damage_type = &"melee"
	spear.attack_range = 0.9
	spear.cooldown = 1.8
	_save(spear, SAMPLE + "weapons/spear.tres")

	var arrows := RTSWeaponData.new()
	arrows.display_name = "Tower arrows"
	arrows.damage = 5.0
	arrows.damage_type = &"pierce"
	arrows.attack_range = 7.0
	arrows.cooldown = 2.0
	arrows.projectile_speed = 25.0
	_save(arrows, SAMPLE + "weapons/tower_arrows.tres")

	# --- Techs (researched at buildings)
	var wheelbarrow := RTSTechData.new()
	wheelbarrow.id = &"wheelbarrow"
	wheelbarrow.display_name = "Wheelbarrow"
	wheelbarrow.description = "Villagers gather 20% faster and move 10% faster."
	wheelbarrow.cost = _cost({&"food": 150, &"wood": 50})
	wheelbarrow.research_time = 45.0
	wheelbarrow.modifiers = [
		_modifier(&"gather_rate", RTSStatModifier.Operation.MULTIPLY, 1.2, [&"villager"]),
		_modifier(&"move_speed", RTSStatModifier.Operation.MULTIPLY, 1.1, [&"villager"]),
	]
	_save(wheelbarrow, SAMPLE + "techs/wheelbarrow.tres")

	var padded := RTSTechData.new()
	padded.id = &"padded_armor"
	padded.display_name = "Padded Armor"
	padded.description = "Infantry +1 armor and +15 max health."
	padded.cost = _cost({&"food": 100, &"gold": 50})
	padded.research_time = 40.0
	padded.modifiers = [
		_modifier(&"armor", RTSStatModifier.Operation.ADD, 1.0, [&"infantry"]),
		_modifier(&"max_health", RTSStatModifier.Operation.ADD, 15.0, [&"infantry"]),
	]
	_save(padded, SAMPLE + "techs/padded_armor.tres")

	var forging := RTSTechData.new()
	forging.id = &"iron_spears"
	forging.display_name = "Iron Spears"
	forging.description = "Unlocks the Pikeman. Requires Padded Armor."
	forging.cost = _cost({&"food": 150, &"gold": 100})
	forging.research_time = 50.0
	forging.required_techs = [padded]
	_save(forging, SAMPLE + "techs/iron_spears.tres")

	# --- Units (data first, scenes reference nothing but scripts)
	var villager := RTSUnitData.new()
	villager.id = &"villager"
	villager.display_name = "Villager"
	villager.description = "Gathers resources and constructs buildings."
	villager.tags = [&"villager", &"economic", &"human"]
	villager.cost = _cost({&"food": 50})
	villager.build_time = 20.0
	villager.max_health = 25.0
	villager.armor_type = &"light"
	villager.vision_range = 6.0
	villager.radius = 0.35
	villager.weapons = [fists]
	villager.move_speed = 3.5
	villager.gatherable = [food, wood, gold, stone]
	villager.gather_rate = 0.5
	villager.carry_capacity = 10

	var spearman := RTSUnitData.new()
	spearman.id = &"spearman"
	spearman.display_name = "Spearman"
	spearman.description = "Cheap infantry."
	spearman.tags = [&"infantry", &"military", &"human"]
	spearman.cost = _cost({&"food": 35, &"wood": 25})
	spearman.build_time = 22.0
	spearman.max_health = 45.0
	spearman.armor_type = &"light"
	spearman.armor = 0.0
	spearman.vision_range = 7.0
	spearman.radius = 0.4
	spearman.weapons = [spear]
	spearman.move_speed = 4.0

	var pikeman := RTSUnitData.new()
	pikeman.id = &"pikeman"
	pikeman.display_name = "Pikeman"
	pikeman.description = "Heavier infantry. Requires Iron Spears."
	pikeman.tags = [&"infantry", &"military", &"human"]
	pikeman.cost = _cost({&"food": 50, &"gold": 25})
	pikeman.build_time = 24.0
	pikeman.max_health = 60.0
	pikeman.armor_type = &"heavy"
	pikeman.armor = 1.0
	pikeman.vision_range = 7.0
	pikeman.radius = 0.4
	pikeman.weapons = [spear]
	pikeman.move_speed = 3.8
	pikeman.required_techs = [forging]

	# --- Buildings
	var town_center := RTSBuildingData.new()
	town_center.id = &"town_center"
	town_center.display_name = "Town Center"
	town_center.description = "Trains villagers, accepts all resources, houses 5."
	town_center.tags = [&"economic", &"landmark"]
	town_center.cost = _cost({&"wood": 275, &"stone": 100})
	town_center.build_time = 150.0
	town_center.max_health = 2400.0
	town_center.armor_type = &"building"
	town_center.armor = 3.0
	town_center.vision_range = 12.0
	town_center.radius = 2.4
	town_center.weapons = [arrows]
	town_center.footprint = Vector2i(4, 4)
	town_center.trains = [villager]
	town_center.researches = [wheelbarrow]
	town_center.drop_off_for = [food, wood, gold, stone]
	town_center.population_provided = 5
	town_center.garrison_capacity = 15

	var house := RTSBuildingData.new()
	house.id = &"house"
	house.display_name = "House"
	house.description = "Adds 5 population."
	house.tags = [&"economic"]
	house.cost = _cost({&"wood": 25})
	house.build_time = 25.0
	house.max_health = 550.0
	house.armor_type = &"building"
	house.vision_range = 4.0
	house.radius = 1.2
	house.footprint = Vector2i(2, 2)
	house.population_provided = 5

	var barracks := RTSBuildingData.new()
	barracks.id = &"barracks"
	barracks.display_name = "Barracks"
	barracks.description = "Trains infantry."
	barracks.tags = [&"military"]
	barracks.cost = _cost({&"wood": 150})
	barracks.build_time = 50.0
	barracks.max_health = 1200.0
	barracks.armor_type = &"building"
	barracks.vision_range = 6.0
	barracks.radius = 1.8
	barracks.footprint = Vector2i(3, 3)
	barracks.trains = [spearman, pikeman]

	var blacksmith := RTSBuildingData.new()
	blacksmith.id = &"blacksmith"
	blacksmith.display_name = "Blacksmith"
	blacksmith.description = "Research building for military upgrades."
	blacksmith.tags = [&"research"]
	blacksmith.cost = _cost({&"wood": 150})
	blacksmith.build_time = 40.0
	blacksmith.max_health = 1200.0
	blacksmith.armor_type = &"building"
	blacksmith.vision_range = 6.0
	blacksmith.radius = 1.8
	blacksmith.footprint = Vector2i(3, 3)
	blacksmith.researches = [padded, forging]

	var lumber := RTSBuildingData.new()
	lumber.id = &"storehouse"
	lumber.display_name = "Storehouse"
	lumber.description = "Drop-off for wood, gold and stone."
	lumber.tags = [&"economic"]
	lumber.cost = _cost({&"wood": 100})
	lumber.build_time = 35.0
	lumber.max_health = 1000.0
	lumber.armor_type = &"building"
	lumber.vision_range = 5.0
	lumber.radius = 1.5
	lumber.footprint = Vector2i(2, 2)
	lumber.drop_off_for = [wood, gold, stone]


	# --- Scenes (primitive meshes)
	var s: Node3D

	s = _entity_root(ADDON + "core/rts_unit.gd", "Villager")
	_human(s)
	_mesh(s, "Basket", _cylinder(0.14, 0.22, 0.18), "neutral_wood", Vector3(0, 0.85, -0.3))
	_add_components(s, false)
	villager.scene = _pack(s, SAMPLE + "units/villager.tscn")

	s = _entity_root(ADDON + "core/rts_unit.gd", "Spearman")
	_human(s)
	_mesh(s, "Helmet", _sphere(0.2), "neutral_metal", Vector3(0, 1.62, 0))
	_mesh(s, "Spear", _cylinder(0.03, 2.2), "neutral_wood", Vector3(0.35, 1.1, 0))
	_mesh(s, "Shield", _box(Vector3(0.08, 0.6, 0.45)), "team_full", Vector3(-0.32, 0.85, 0.05))
	_add_components(s, false)
	spearman.scene = _pack(s, SAMPLE + "units/spearman.tscn")

	s = _entity_root(ADDON + "core/rts_unit.gd", "Pikeman")
	_human(s, "team_full")
	_mesh(s, "Helmet", _cylinder(0.2, 0.25, 0.12), "neutral_metal", Vector3(0, 1.68, 0))
	_mesh(s, "Pike", _cylinder(0.03, 3.0), "neutral_wood", Vector3(0.35, 1.4, 0))
	_mesh(s, "PikeTip", _cylinder(0.06, 0.25, 0.0), "neutral_metal", Vector3(0.35, 3.0, 0))
	_add_components(s, false)
	pikeman.scene = _pack(s, SAMPLE + "units/pikeman.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "TownCenter")
	_mesh(s, "Base", _box(Vector3(4.4, 0.4, 4.4)), "neutral_stone", Vector3(0, 0.2, 0))
	_mesh(s, "Walls", _box(Vector3(4, 2.4, 4)), "neutral_stone", Vector3(0, 1.6, 0))
	_mesh(s, "Roof", _prism(Vector3(4.4, 1.6, 4.4)), "team_full", Vector3(0, 3.6, 0))
	_mesh(s, "Tower", _cylinder(0.6, 4.6), "neutral_stone", Vector3(1.8, 2.3, 1.8))
	_mesh(s, "TowerCap", _cylinder(0.75, 1.0, 0.0), "team_full", Vector3(1.8, 5.1, 1.8))
	_add_components(s, true)
	town_center.scene = _pack(s, SAMPLE + "buildings/town_center.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "House")
	_mesh(s, "Walls", _box(Vector3(2, 1.4, 2)), "neutral_wood", Vector3(0, 0.7, 0))
	_mesh(s, "Roof", _prism(Vector3(2.2, 0.9, 2.2)), "team_full", Vector3(0, 1.85, 0))
	_add_components(s, true)
	house.scene = _pack(s, SAMPLE + "buildings/house.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "Barracks")
	_mesh(s, "Walls", _box(Vector3(3.2, 1.8, 3.2)), "team_trim", Vector3(0, 0.9, 0))
	_mesh(s, "Roof", _box(Vector3(3.4, 0.3, 3.4)), "neutral_wood", Vector3(0, 1.95, 0))
	_mesh(s, "FlagPole", _cylinder(0.05, 2.0), "neutral_wood", Vector3(1.3, 3.0, 1.3))
	_mesh(s, "Flag", _box(Vector3(0.05, 0.5, 0.8)), "team_full", Vector3(1.3, 3.7, 1.75))
	_add_components(s, true)
	barracks.scene = _pack(s, SAMPLE + "buildings/barracks.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "Blacksmith")
	_mesh(s, "Walls", _box(Vector3(3, 1.6, 3)), "neutral_stone", Vector3(0, 0.8, 0))
	_mesh(s, "Roof", _prism(Vector3(3.2, 1.0, 3.2)), "team_full", Vector3(0, 2.1, 0))
	_mesh(s, "Chimney", _cylinder(0.25, 1.6), "neutral_stone", Vector3(-1.0, 2.6, -1.0))
	_mesh(s, "Anvil", _box(Vector3(0.5, 0.35, 0.25)), "neutral_metal", Vector3(0, 0.18, 1.8))
	_add_components(s, true)
	blacksmith.scene = _pack(s, SAMPLE + "buildings/blacksmith.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "Storehouse")
	_mesh(s, "Walls", _box(Vector3(2.4, 1.2, 2.4)), "neutral_wood", Vector3(0, 0.6, 0))
	_mesh(s, "Roof", _box(Vector3(2.6, 0.2, 2.6)), "team_full", Vector3(0, 1.3, 0))
	_mesh(s, "Crate", _box(Vector3(0.6, 0.6, 0.6)), "neutral_wood", Vector3(1.0, 0.3, 1.5))
	_add_components(s, true)
	lumber.scene = _pack(s, SAMPLE + "buildings/storehouse.tscn")

	# Save data after scenes are assigned. Give every resource its path first so
	# files reference each other externally instead of embedding copies.
	var data_files := [[villager, "units/villager"], [spearman, "units/spearman"], [pikeman, "units/pikeman"],
			[town_center, "buildings/town_center"], [house, "buildings/house"], [barracks, "buildings/barracks"],
			[blacksmith, "buildings/blacksmith"], [lumber, "buildings/storehouse"]]
	for pair in data_files:
		(pair[0] as Resource).take_over_path(SAMPLE + pair[1] + "_data.tres")
	for pair in data_files:
		_save(pair[0], SAMPLE + pair[1] + "_data.tres")

	# --- Faction
	var faction := RTSFactionData.new()
	faction.id = &"kingdom"
	faction.display_name = "Kingdom"
	faction.description = "Sample faction built from primitive meshes."
	faction.units = [villager, spearman, pikeman]
	faction.buildings = [town_center, house, barracks, blacksmith, lumber]
	faction.techs = [wheelbarrow, padded, forging]
	faction.bonuses = [_modifier(&"max_health", RTSStatModifier.Operation.MULTIPLY, 1.1, [&"landmark"])]
	faction.starting_entities = [town_center, villager, villager, villager]
	_save(faction, SAMPLE + "kingdom_faction.tres")

	# --- Sample match settings (2 players)
	var settings := RTSMatchSettings.new()
	settings.resource_types = [food, wood, gold, stone]
	settings.palette = load(ADDON + "defaults/default_palette.tres")
	settings.cap_rule = load(ADDON + "defaults/default_cap_rule.tres")
	settings.damage_table = load(ADDON + "defaults/default_damage_table.tres")
	var p1 := RTSPlayerSlot.new()
	p1.display_name = "You"
	p1.faction = faction
	p1.color_index = 0
	p1.controller = RTSPlayerSlot.Controller.HUMAN
	var p2 := RTSPlayerSlot.new()
	p2.display_name = "Computer"
	p2.faction = faction
	p2.color_index = 1
	p2.controller = RTSPlayerSlot.Controller.COMPUTER
	settings.players = [p1, p2]
	_save(settings, ADDON + "samples/sample_match_settings.tres")

#endregion


#region Sandbox scene

func _build_sandbox() -> void:
	var root := Node3D.new()
	root.name = "Sandbox"

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.6, 0.64, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.82, 0.88)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.6, 0.64, 0.68)
	env.fog_density = 0.004
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = env
	root.add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 0.9
	sun.shadow_blur = 1.5
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	root.add_child(sun)

	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(120, 120)
	_mesh(root, "Ground", ground_mesh, "neutral_ground", Vector3.ZERO)

	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.position = Vector3(0, 38, 30)
	camera.rotation_degrees = Vector3(-52, 0, 0)
	camera.fov = 45.0
	root.add_child(camera)

	var entities := Node3D.new()
	entities.name = "Entities"
	root.add_child(entities)

	var starts := Node3D.new()
	starts.name = "StartPoints"
	root.add_child(starts)
	var points: Array[Node3D] = []
	for i in 2:
		var marker := Marker3D.new()
		marker.name = "Player%d" % (i + 1)
		marker.position = Vector3(-14 if i == 0 else 14, 0, 4 if i == 0 else -4)
		starts.add_child(marker)
		points.append(marker)

	var rts_match := Node.new()
	rts_match.name = "Match"
	rts_match.set_script(load(ADDON + "core/rts_match.gd"))
	root.add_child(rts_match)
	rts_match.settings = load(ADDON + "samples/sample_match_settings.tres")
	rts_match.entities_root = entities
	rts_match.start_points = points

	_pack(root, ADDON + "samples/sandbox/sandbox.tscn")

#endregion
