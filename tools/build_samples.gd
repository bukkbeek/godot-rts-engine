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
	for name in ["team_full", "team_cloth", "team_trim", "neutral_skin", "neutral_stone", "neutral_wood", "neutral_metal", "neutral_ground", "neutral_foliage", "neutral_gold", "neutral_berry", "neutral_field"]:
		_mats[name] = load(MAT + name + ".tres")
	_build_templates()
	_build_nature()
	_build_ai_defaults()
	_build_kingdom()
	_build_map("sandbox", "Sandbox", ADDON + "samples/sample_match_settings.tres",
			[Vector3(-30, 0, 18), Vector3(30, 0, -18)], 62.0)
	_build_map("skirmish_4p", "Skirmish4P", ADDON + "samples/sample_match_settings_4p.tres",
			[Vector3(-42, 0, -42), Vector3(42, 0, -42), Vector3(-42, 0, 42), Vector3(42, 0, 42)], 78.0)
	_build_menu()
	_build_command_props()
	# Point data at icons rendered earlier by tools/render_icons.gd (if imported).
	print("build_samples: assigned %d icons" % RTSIconRenderer.assign_icons(ADDON))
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
	# Detail LOD: small parts cast no shadow and disappear when the camera is far away.
	var extent := mesh.get_aabb().size
	if maxf(extent.x, maxf(extent.y, extent.z)) < 0.5:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 60.0
		node.visibility_range_end_margin = 5.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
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


## Adds the standard components. [param extras] can contain "worker" (gatherer +
## builder), "attack" (for buildings with weapons) and "no_production".
func _add_components(root: Node, is_building: bool, extras: Array[String] = []) -> void:
	_component(root, "Health", ADDON + "components/rts_health_component.gd")
	_component(root, "Selectable", ADDON + "components/rts_selectable_component.gd")
	_component(root, "TeamColor", ADDON + "components/rts_team_color_component.gd")
	if is_building:
		if not extras.has("no_production"):
			_component(root, "Production", ADDON + "components/rts_production_component.gd")
		if extras.has("attack"):
			_component(root, "Attack", ADDON + "components/rts_attack_component.gd")
	else:
		_component(root, "Mover", ADDON + "components/rts_mover_component.gd")
		_component(root, "Attack", ADDON + "components/rts_attack_component.gd")
		if extras.has("worker"):
			_component(root, "Gatherer", ADDON + "components/rts_gatherer_component.gd")
			_component(root, "Builder", ADDON + "components/rts_builder_component.gd")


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
		# Children of instanced scenes belong to that scene, not to this one.
		if child.scene_file_path == "":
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


#region Nature (neutral resource nodes)

const NATURE := ADDON + "samples/nature/"
var nature: Dictionary = {}


func _nature_entry(id: StringName, display_name: String, description: String, radius: float, root: Node3D, resource_path: String, amount: int, multiplier := 1.0) -> void:
	var data := RTSEntityData.new()
	data.id = id
	data.display_name = display_name
	data.description = description
	data.tags = [&"nature"]
	data.cost = RTSCost.new()
	data.build_time = 0.0
	data.max_health = 1.0
	data.radius = radius
	data.vision_range = 0.0
	data.blocks_navigation = true
	_component(root, "Selectable", ADDON + "components/rts_selectable_component.gd")
	var source := _component(root, "ResourceSource", ADDON + "components/rts_resource_source_component.gd")
	source.resource = load(resource_path)
	source.amount = amount
	source.gather_rate_multiplier = multiplier
	data.scene = _pack(root, NATURE + String(id) + ".tscn")
	data.take_over_path(NATURE + String(id) + "_data.tres")
	_save(data, NATURE + String(id) + "_data.tres")
	nature[id] = data


func _build_nature() -> void:
	var root: Node3D
	root = _entity_root(ADDON + "core/rts_entity.gd", "Tree")
	_mesh(root, "Trunk", _cylinder(0.16, 1.2), "neutral_wood", Vector3(0, 0.6, 0))
	_mesh(root, "Crown", _cylinder(0.75, 2.2, 0.0), "neutral_foliage", Vector3(0, 2.1, 0))
	_mesh(root, "CrownTop", _cylinder(0.5, 1.4, 0.0), "neutral_foliage", Vector3(0, 2.9, 0))
	_nature_entry(&"tree", "Tree", "Wood. Villagers chop it and carry logs to a town center or storehouse.", 0.6, root, ADDON + "defaults/resource_types/wood.tres", 100)

	root = _entity_root(ADDON + "core/rts_entity.gd", "BerryBush")
	_mesh(root, "Bush", _sphere(0.7), "neutral_foliage", Vector3(0, 0.55, 0))
	for i in 5:
		var angle := TAU * i / 5.0
		_mesh(root, "Berry%d" % i, _sphere(0.12), "neutral_berry", Vector3(cos(angle) * 0.55, 0.75, sin(angle) * 0.55))
	_nature_entry(&"berry_bush", "Berry Bush", "Food. Quick to gather, runs out fast.", 0.75, root, ADDON + "defaults/resource_types/food.tres", 125)

	root = _entity_root(ADDON + "core/rts_entity.gd", "GoldMine")
	_mesh(root, "Rock", _box(Vector3(1.6, 0.9, 1.4)), "neutral_stone", Vector3(0, 0.45, 0), Vector3(0, 20, 0))
	_mesh(root, "Ore1", _box(Vector3(0.7, 0.6, 0.7)), "neutral_gold", Vector3(0.5, 0.8, 0.2), Vector3(10, 35, 5))
	_mesh(root, "Ore2", _box(Vector3(0.5, 0.45, 0.5)), "neutral_gold", Vector3(-0.5, 0.7, -0.3), Vector3(-5, -20, 10))
	_nature_entry(&"gold_mine", "Gold Mine", "Gold.", 1.0, root, ADDON + "defaults/resource_types/gold.tres", 800, 0.9)

	root = _entity_root(ADDON + "core/rts_entity.gd", "StoneMine")
	_mesh(root, "Rock1", _box(Vector3(1.4, 1.0, 1.2)), "neutral_stone", Vector3(0, 0.5, 0), Vector3(0, 15, 0))
	_mesh(root, "Rock2", _box(Vector3(0.8, 0.7, 0.8)), "neutral_stone", Vector3(0.7, 0.35, 0.5), Vector3(0, -25, 8))
	_mesh(root, "Rock3", _box(Vector3(0.6, 0.5, 0.6)), "neutral_metal", Vector3(-0.6, 0.3, -0.4), Vector3(5, 40, 0))
	_nature_entry(&"stone_mine", "Stone Mine", "Stone. Slow to mine.", 1.0, root, ADDON + "defaults/resource_types/stone.tres", 350, 0.8)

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

	var bow := RTSWeaponData.new()
	bow.display_name = "Bow"
	bow.damage = 4.0
	bow.damage_type = &"pierce"
	bow.attack_range = 7.0
	bow.cooldown = 2.0
	bow.projectile_speed = 22.0
	_save(bow, SAMPLE + "weapons/bow.tres")

	var ram_head := RTSWeaponData.new()
	ram_head.display_name = "Ram"
	ram_head.damage = 40.0
	ram_head.damage_type = &"siege"
	ram_head.attack_range = 0.8
	ram_head.cooldown = 3.0
	ram_head.targets = RTSWeaponData.Targets.BUILDINGS
	_save(ram_head, SAMPLE + "weapons/ram_head.tres")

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
	wheelbarrow.icon_scene = _tech_prop("wheelbarrow")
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
	padded.icon_scene = _tech_prop("padded_armor")
	_save(padded, SAMPLE + "techs/padded_armor.tres")

	var forging := RTSTechData.new()
	forging.id = &"iron_spears"
	forging.display_name = "Iron Spears"
	forging.description = "Unlocks the Pikeman. Requires Padded Armor."
	forging.cost = _cost({&"food": 150, &"gold": 100})
	forging.research_time = 50.0
	forging.required_techs = [padded]
	forging.icon_scene = _tech_prop("iron_spears")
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

	var archer := RTSUnitData.new()
	archer.id = &"archer"
	archer.display_name = "Archer"
	archer.description = "Ranged infantry. Strong against light units, weak against heavy armor."
	archer.tags = [&"infantry", &"ranged", &"military", &"human"]
	archer.cost = _cost({&"wood": 30, &"gold": 30})
	archer.build_time = 25.0
	archer.max_health = 35.0
	archer.armor_type = &"light"
	archer.vision_range = 9.0
	archer.radius = 0.4
	archer.weapons = [bow]
	archer.move_speed = 4.0

	var ram := RTSUnitData.new()
	ram.id = &"battering_ram"
	ram.display_name = "Battering Ram"
	ram.description = "Siege. Smashes buildings, cannot attack units. Arrows barely scratch it; escort it with infantry."
	ram.tags = [&"siege", &"military", &"mechanical"]
	ram.cost = _cost({&"wood": 160, &"gold": 75})
	ram.build_time = 35.0
	ram.max_health = 220.0
	ram.armor_type = &"siege"
	ram.armor = 1.0
	ram.vision_range = 6.0
	ram.radius = 0.9
	ram.weapons = [ram_head]
	ram.move_speed = 2.6
	ram.population_cost = 2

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
	town_center.armor = 1.0
	town_center.vision_range = 12.0
	town_center.radius = 2.4
	town_center.weapons = [arrows]
	town_center.footprint = Vector2i(4, 4)
	town_center.trains = [villager]
	town_center.researches = [wheelbarrow]
	town_center.drop_off_for = [food, wood, gold, stone]
	town_center.population_provided = 5
	town_center.garrison_capacity = 15
	town_center.garrison_tags = [&"human"]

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

	var range_building := RTSBuildingData.new()
	range_building.id = &"archery_range"
	range_building.display_name = "Archery Range"
	range_building.description = "Trains archers."
	range_building.tags = [&"military"]
	range_building.cost = _cost({&"wood": 150})
	range_building.build_time = 50.0
	range_building.max_health = 1200.0
	range_building.armor_type = &"building"
	range_building.vision_range = 6.0
	range_building.radius = 1.8
	range_building.footprint = Vector2i(3, 3)
	range_building.trains = [archer]

	var workshop := RTSBuildingData.new()
	workshop.id = &"siege_workshop"
	workshop.display_name = "Siege Workshop"
	workshop.description = "Builds battering rams."
	workshop.tags = [&"military"]
	workshop.cost = _cost({&"wood": 175})
	workshop.build_time = 55.0
	workshop.max_health = 1200.0
	workshop.armor_type = &"building"
	workshop.vision_range = 6.0
	workshop.radius = 1.9
	workshop.footprint = Vector2i(4, 3)
	workshop.trains = [ram]

	var tower := RTSBuildingData.new()
	tower.id = &"watch_tower"
	tower.display_name = "Watch Tower"
	tower.description = "Shoots arrows at nearby enemies and sees far. Costs stone."
	tower.tags = [&"defense"]
	tower.cost = _cost({&"wood": 50, &"stone": 125})
	tower.build_time = 60.0
	tower.max_health = 1000.0
	tower.armor_type = &"building"
	tower.armor = 1.0
	tower.vision_range = 11.0
	tower.radius = 1.0
	tower.weapons = [arrows]
	tower.footprint = Vector2i(2, 2)
	tower.garrison_capacity = 5
	tower.garrison_tags = [&"human"]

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


	var farm := RTSBuildingData.new()
	farm.id = &"farm"
	farm.display_name = "Farm"
	farm.description = "Endless-ish food for one villager. Re-build when exhausted."
	farm.tags = [&"economic", &"farm"]
	farm.cost = _cost({&"wood": 60})
	farm.build_time = 15.0
	farm.max_health = 480.0
	farm.armor_type = &"building"
	farm.vision_range = 2.0
	farm.radius = 1.6
	farm.blocks_navigation = false
	farm.footprint = Vector2i(3, 3)

	# --- Scenes (primitive meshes)
	var s: Node3D

	s = _entity_root(ADDON + "core/rts_unit.gd", "Villager")
	_human(s)
	_mesh(s, "Basket", _cylinder(0.14, 0.22, 0.18), "neutral_wood", Vector3(0, 0.85, -0.3))
	_add_components(s, false, ["worker"])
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

	s = _entity_root(ADDON + "core/rts_unit.gd", "Archer")
	_human(s)
	_mesh(s, "Hood", _sphere(0.2), "team_full", Vector3(0, 1.6, -0.03))
	_mesh(s, "Bow", _cylinder(0.025, 1.3), "neutral_wood", Vector3(-0.34, 0.95, 0.1), Vector3(0, 0, 12))
	_mesh(s, "Quiver", _cylinder(0.08, 0.55), "neutral_wood", Vector3(0.1, 1.05, -0.28), Vector3(-15, 0, 0))
	_add_components(s, false)
	archer.scene = _pack(s, SAMPLE + "units/archer.tscn")

	s = _entity_root(ADDON + "core/rts_unit.gd", "BatteringRam")
	_mesh(s, "Frame", _box(Vector3(1.0, 0.25, 2.0)), "neutral_wood", Vector3(0, 0.45, 0))
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var row := -0.65 if i < 2 else 0.65
		_mesh(s, "Wheel%d" % i, _cylinder(0.3, 0.12), "neutral_wood", Vector3(side * 0.56, 0.3, row), Vector3(0, 0, 90))
	_mesh(s, "Roof", _prism(Vector3(1.1, 0.7, 2.1)), "team_full", Vector3(0, 0.95, 0))
	_mesh(s, "Log", _cylinder(0.16, 2.4), "neutral_wood", Vector3(0, 0.7, -0.2), Vector3(90, 0, 0))
	_mesh(s, "Head", _cylinder(0.22, 0.3), "neutral_metal", Vector3(0, 0.7, -1.45), Vector3(90, 0, 0))
	_add_components(s, false)
	ram.scene = _pack(s, SAMPLE + "units/battering_ram.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "SiegeWorkshop")
	_mesh(s, "Floor", _box(Vector3(4.0, 0.2, 3.2)), "neutral_wood", Vector3(0, 0.1, 0))
	_mesh(s, "Walls", _box(Vector3(3.8, 1.6, 1.6)), "neutral_wood", Vector3(0, 0.9, -0.7))
	_mesh(s, "Roof", _prism(Vector3(4.0, 0.9, 1.9)), "team_full", Vector3(0, 2.15, -0.7))
	for i in 2:
		_mesh(s, "Post%d" % i, _cylinder(0.09, 1.7), "neutral_wood", Vector3(-1.8 + i * 3.6, 0.85, 1.3))
	_mesh(s, "Beam", _box(Vector3(3.8, 0.18, 0.18)), "neutral_wood", Vector3(0, 1.72, 1.3))
	_mesh(s, "Crane", _cylinder(0.06, 2.2), "neutral_wood", Vector3(1.4, 2.0, 0.6), Vector3(30, 0, 0))
	_mesh(s, "Logs", _cylinder(0.14, 1.6), "neutral_wood", Vector3(-1.0, 0.34, 0.9), Vector3(0, 0, 90))
	_add_components(s, true)
	workshop.scene = _pack(s, SAMPLE + "buildings/siege_workshop.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "WatchTower")
	_mesh(s, "Base", _box(Vector3(1.8, 0.5, 1.8)), "neutral_stone", Vector3(0, 0.25, 0))
	_mesh(s, "Shaft", _cylinder(0.7, 4.0, 0.6), "neutral_stone", Vector3(0, 2.5, 0))
	_mesh(s, "Platform", _box(Vector3(1.7, 0.25, 1.7)), "neutral_wood", Vector3(0, 4.6, 0))
	for i in 4:
		var corner := Vector3(-0.7 if i % 2 == 0 else 0.7, 5.05, -0.7 if i < 2 else 0.7)
		_mesh(s, "Merlon%d" % i, _box(Vector3(0.3, 0.6, 0.3)), "neutral_stone", corner)
	_mesh(s, "Roof", _cylinder(1.05, 1.0, 0.0), "team_full", Vector3(0, 5.85, 0))
	_add_components(s, true, ["attack", "no_production"])
	tower.scene = _pack(s, SAMPLE + "buildings/watch_tower.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "TownCenter")
	_mesh(s, "Base", _box(Vector3(4.4, 0.4, 4.4)), "neutral_stone", Vector3(0, 0.2, 0))
	_mesh(s, "Walls", _box(Vector3(4, 2.4, 4)), "neutral_stone", Vector3(0, 1.6, 0))
	_mesh(s, "Roof", _prism(Vector3(4.4, 1.6, 4.4)), "team_full", Vector3(0, 3.6, 0))
	_mesh(s, "Tower", _cylinder(0.6, 4.6), "neutral_stone", Vector3(1.8, 2.3, 1.8))
	_mesh(s, "TowerCap", _cylinder(0.75, 1.0, 0.0), "team_full", Vector3(1.8, 5.1, 1.8))
	_add_components(s, true, ["attack"])
	town_center.scene = _pack(s, SAMPLE + "buildings/town_center.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "House")
	_mesh(s, "Walls", _box(Vector3(2, 1.4, 2)), "neutral_wood", Vector3(0, 0.7, 0))
	_mesh(s, "Roof", _prism(Vector3(2.2, 0.9, 2.2)), "team_full", Vector3(0, 1.85, 0))
	_add_components(s, true, ["no_production"])
	house.scene = _pack(s, SAMPLE + "buildings/house.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "Barracks")
	_mesh(s, "Walls", _box(Vector3(3.2, 1.8, 3.2)), "team_trim", Vector3(0, 0.9, 0))
	_mesh(s, "Roof", _box(Vector3(3.4, 0.3, 3.4)), "neutral_wood", Vector3(0, 1.95, 0))
	_mesh(s, "FlagPole", _cylinder(0.05, 2.0), "neutral_wood", Vector3(1.3, 3.0, 1.3))
	_mesh(s, "Flag", _box(Vector3(0.05, 0.5, 0.8)), "team_full", Vector3(1.3, 3.7, 1.75))
	_add_components(s, true)
	barracks.scene = _pack(s, SAMPLE + "buildings/barracks.tscn")

	s = _entity_root(ADDON + "core/rts_building.gd", "ArcheryRange")
	_mesh(s, "Floor", _box(Vector3(3.4, 0.2, 3.4)), "neutral_wood", Vector3(0, 0.1, 0))
	_mesh(s, "BackWall", _box(Vector3(3.4, 1.6, 0.4)), "team_trim", Vector3(0, 0.9, -1.5))
	_mesh(s, "Awning", _box(Vector3(3.4, 0.15, 1.6)), "team_full", Vector3(0, 1.75, -0.9))
	for i in 2:
		_mesh(s, "Post%d" % i, _cylinder(0.08, 1.7), "neutral_wood", Vector3(-1.5 + i * 3.0, 0.85, -0.2))
	_mesh(s, "Target", _cylinder(0.45, 0.12), "neutral_field", Vector3(0.9, 0.7, 1.2), Vector3(90, 0, 0))
	_mesh(s, "Bullseye", _cylinder(0.18, 0.14), "team_full", Vector3(0.9, 0.7, 1.2), Vector3(90, 0, 0))
	_add_components(s, true)
	range_building.scene = _pack(s, SAMPLE + "buildings/archery_range.tscn")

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

	s = _entity_root(ADDON + "core/rts_building.gd", "Farm")
	_mesh(s, "Field", _box(Vector3(3, 0.12, 3)), "neutral_field", Vector3(0, 0.06, 0))
	for i in 4:
		_mesh(s, "Row%d" % i, _box(Vector3(2.6, 0.18, 0.25)), "neutral_foliage", Vector3(0, 0.15, -1.05 + i * 0.7))
	_mesh(s, "Post", _cylinder(0.08, 0.8), "team_full", Vector3(1.4, 0.4, 1.4))
	_add_components(s, true, ["no_production"])
	var farm_source := _component(s, "ResourceSource", ADDON + "components/rts_resource_source_component.gd")
	farm_source.resource = food
	farm_source.amount = 300
	farm_source.owner_only = true
	farm.scene = _pack(s, SAMPLE + "buildings/farm.tscn")

	# Save data after scenes are assigned. Give every resource its path first so
	# files reference each other externally instead of embedding copies.
	var data_files := [[villager, "units/villager"], [spearman, "units/spearman"], [pikeman, "units/pikeman"], [archer, "units/archer"], [range_building, "buildings/archery_range"],
			[ram, "units/battering_ram"], [workshop, "buildings/siege_workshop"], [tower, "buildings/watch_tower"],
			[town_center, "buildings/town_center"], [house, "buildings/house"], [barracks, "buildings/barracks"],
			[blacksmith, "buildings/blacksmith"], [lumber, "buildings/storehouse"], [farm, "buildings/farm"]]
	for pair in data_files:
		(pair[0] as Resource).take_over_path(SAMPLE + pair[1] + "_data.tres")
	for pair in data_files:
		_save(pair[0], SAMPLE + pair[1] + "_data.tres")

	# --- Faction
	var faction := RTSFactionData.new()
	faction.id = &"kingdom"
	faction.display_name = "Kingdom"
	faction.description = "Sample faction built from primitive meshes."
	faction.units = [villager, spearman, archer, pikeman, ram]
	faction.buildings = [town_center, house, farm, lumber, barracks, range_building, workshop, blacksmith, tower]
	faction.techs = [wheelbarrow, padded, forging]
	faction.bonuses = [_modifier(&"max_health", RTSStatModifier.Operation.MULTIPLY, 1.1, [&"landmark"])]
	faction.starting_entities = [town_center, villager, villager, villager, villager, villager]
	faction.ai_profiles = _build_kingdom_ai(villager, spearman, archer, house, lumber, barracks, range_building, blacksmith, farm, wheelbarrow, padded)
	_save(faction, SAMPLE + "kingdom_faction.tres")

	# --- Sample match settings
	var common := func(settings: RTSMatchSettings) -> void:
		settings.resource_types = [food, wood, gold, stone]
		settings.palette = load(ADDON + "defaults/default_palette.tres")
		settings.cap_rule = load(ADDON + "defaults/default_cap_rule.tres")
		settings.damage_table = load(ADDON + "defaults/default_damage_table.tres")
		settings.victory_conditions = [load(ADDON + "defaults/victory_conquest.tres")]
		for level in ["easy", "normal", "hard", "expert"]:
			settings.ai_difficulties.append(load(ADDON + "defaults/ai/difficulty_%s.tres" % level))

	var settings := RTSMatchSettings.new()
	common.call(settings)
	settings.players = [
		_slot("You", faction, 0, 0, RTSPlayerSlot.Controller.HUMAN),
		_slot("Computer", faction, 1, 0, RTSPlayerSlot.Controller.COMPUTER),
	]
	_save(settings, ADDON + "samples/sample_match_settings.tres")

	var four := RTSMatchSettings.new()
	common.call(four)
	four.players = [
		_slot("You", faction, 0, 1, RTSPlayerSlot.Controller.HUMAN),
		_slot("Ally", faction, 2, 1, RTSPlayerSlot.Controller.COMPUTER),
		_slot("Enemy West", faction, 1, 2, RTSPlayerSlot.Controller.COMPUTER),
		_slot("Enemy East", faction, 5, 2, RTSPlayerSlot.Controller.COMPUTER),
	]
	_save(four, ADDON + "samples/sample_match_settings_4p.tres")


func _slot(display_name: String, faction: RTSFactionData, color: int, team: int, controller: RTSPlayerSlot.Controller) -> RTSPlayerSlot:
	var slot := RTSPlayerSlot.new()
	slot.display_name = display_name
	slot.faction = faction
	slot.color_index = color
	slot.team = team
	slot.controller = controller
	return slot


func _step(item: Resource, count := 1, min_workers := 0) -> RTSAIBuildStep:
	var step := RTSAIBuildStep.new()
	step.item = item
	step.count = count
	step.min_workers = min_workers
	return step


func _build_kingdom_ai(villager: RTSUnitData, spearman: RTSUnitData, archer: RTSUnitData, house: RTSBuildingData,
		storehouse: RTSBuildingData, barracks: RTSBuildingData, range_building: RTSBuildingData,
		blacksmith: RTSBuildingData, farm: RTSBuildingData, wheelbarrow: RTSTechData, padded: RTSTechData) -> Array[RTSAIProfile]:
	var balanced := RTSAIProfile.new()
	balanced.display_name = "Balanced"
	balanced.description = "Steady economy, a mixed army and attacks once it has a solid force."
	balanced.farm_building = farm
	balanced.worker_target = 26
	balanced.first_attack_size = 10
	balanced.build_order = [_step(villager, 7), _step(house), _step(storehouse, 1, 7), _step(villager, 10),
			_step(barracks), _step(house, 2), _step(villager, 14), _step(range_building), _step(wheelbarrow), _step(blacksmith)]
	balanced.tech_priority = [wheelbarrow, padded]
	_save(balanced, SAMPLE + "ai/balanced.tres")

	var rush := RTSAIProfile.new()
	rush.display_name = "Rusher"
	rush.description = "Few workers, early barracks and constant pressure."
	rush.farm_building = farm
	rush.worker_target = 16
	rush.gather_weights = {&"food": 0.5, &"wood": 0.35, &"gold": 0.15}
	rush.first_attack_size = 5
	rush.attack_growth = 1.1
	rush.retreat_ratio = 0.2
	rush.army_units = [spearman, archer]
	rush.siege_ratio = 0.0
	rush.towers = 1
	rush.max_town_centers = 1
	rush.build_order = [_step(house), _step(barracks, 1, 6), _step(spearman, 3), _step(house, 2), _step(range_building)]
	rush.scout_delay = 15.0
	rush.research_all = false
	rush.tech_priority = [padded]
	_save(rush, SAMPLE + "ai/rusher.tres")

	var boom := RTSAIProfile.new()
	boom.display_name = "Boomer"
	boom.description = "Builds a big economy first, then out-produces the enemy."
	boom.farm_building = farm
	boom.worker_target = 40
	boom.first_attack_size = 18
	boom.expand_bank = 450
	boom.max_production_buildings = 4
	boom.housing_margin = 6
	boom.max_town_centers = 3
	boom.expand_workers = 20
	boom.siege_ratio = 0.2
	boom.build_order = [_step(villager, 8), _step(house), _step(storehouse, 1, 8), _step(house, 2), _step(villager, 14),
			_step(wheelbarrow), _step(villager, 20), _step(barracks), _step(range_building), _step(blacksmith)]
	boom.tech_priority = [wheelbarrow, padded]
	_save(boom, SAMPLE + "ai/boomer.tres")
	return [balanced, rush, boom]


func _build_ai_defaults() -> void:
	var levels := {
		"easy": {"name": "Easy", "think": 2.5, "gather": 0.7, "workers": 0.6, "army": 0.7, "attack": 600.0, "defends": false, "counters": false, "research": false, "omniscient": false},
		"normal": {"name": "Normal", "think": 1.5, "gather": 1.0, "workers": 0.9, "army": 1.0, "attack": 330.0, "defends": true, "counters": false, "research": true, "omniscient": false},
		"hard": {"name": "Hard", "think": 1.0, "gather": 1.0, "workers": 1.0, "army": 1.1, "attack": 200.0, "defends": true, "counters": true, "research": true, "omniscient": false},
		"expert": {"name": "Expert", "think": 0.6, "gather": 1.2, "workers": 1.1, "army": 1.2, "attack": 150.0, "defends": true, "counters": true, "research": true, "omniscient": true},
	}
	for key: String in levels:
		var values: Dictionary = levels[key]
		var difficulty := RTSAIDifficulty.new()
		difficulty.display_name = values["name"]
		difficulty.think_interval = values["think"]
		difficulty.gather_multiplier = values["gather"]
		difficulty.worker_multiplier = values["workers"]
		difficulty.army_multiplier = values["army"]
		difficulty.first_attack_time = values["attack"]
		difficulty.defends = values["defends"]
		difficulty.uses_counters = values["counters"]
		difficulty.researches = values["research"]
		difficulty.omniscient = values["omniscient"]
		_save(difficulty, ADDON + "defaults/ai/difficulty_%s.tres" % key)
	var conquest := RTSEliminationCondition.new()
	conquest.display_name = "Conquest"
	_save(conquest, ADDON + "defaults/victory_conquest.tres")

#endregion


#region Sandbox scene

func _place_nature(parent: Node3D, id: StringName, position: Vector3, yaw := 0.0) -> void:
	var data: RTSEntityData = nature[id]
	var node: RTSEntity = data.scene.instantiate()
	node.data = data
	node.player_id = -1
	node.position = position
	node.rotation.y = yaw
	node.name = "%s_%d" % [String(id).to_pascal_case(), parent.get_child_count()]
	parent.add_child(node)


## Builds a playable map scene at samples/<file_name>/<file_name>.tscn with one base per entry in
## [param bases]. Each base gets the same resources, rotated to face the map center.
func _build_map(file_name: String, node_name: String, settings_path: String, bases: Array[Vector3], half: float) -> void:
	var root := Node3D.new()
	root.name = node_name

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.6, 0.64, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.82, 0.88)
	env.ambient_light_energy = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.8
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.6, 0.64, 0.68)
	env.fog_density = 0.0015
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = env
	root.add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 0.8
	sun.shadow_blur = 1.5
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	root.add_child(sun)

	var navigation := NavigationRegion3D.new()
	navigation.name = "Navigation"
	navigation.set_script(load(ADDON + "core/rts_navigation_baker.gd"))
	root.add_child(navigation)

	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.add_to_group(&"rts_navigation_source", true)
	root.add_child(ground)
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(half * 2.0 + 6.0, half * 2.0 + 6.0)
	_mesh(ground, "Mesh", ground_mesh, "neutral_ground", Vector3.ZERO)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(half * 2.0 + 6.0, 1, half * 2.0 + 6.0)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)

	var entities := Node3D.new()
	entities.name = "Entities"
	entities.add_to_group(&"rts_navigation_source", true)
	root.add_child(entities)

	var starts := Node3D.new()
	starts.name = "StartPoints"
	root.add_child(starts)
	var points: Array[Node3D] = []
	for i in bases.size():
		var marker := Marker3D.new()
		marker.name = "Player%d" % (i + 1)
		marker.position = bases[i]
		starts.add_child(marker)
		points.append(marker)

	# Nature: the same layout at every base, rotated so each base faces the center.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var reference := atan2(bases[0].x, bases[0].z)
	for i in bases.size():
		var base: Vector3 = bases[i]
		var turn := Basis(Vector3.UP, atan2(base.x, base.z) - reference)
		var place := func(id: StringName, offset: Vector3, yaw := 0.0) -> void:
			_place_nature(entities, id, base + turn * offset, yaw)
		for b in 5:
			place.call(&"berry_bush", Vector3(-9 + b * 1.6, 0, -7 + (b % 2) * 1.4))
		for g in 3:
			place.call(&"gold_mine", Vector3(10 + g * 2.1, 0, 8 + (g % 2)), rng.randf() * TAU)
		for t in 2:
			place.call(&"stone_mine", Vector3(-12 + t * 2.1, 0, 9), rng.randf() * TAU)
		for row in 3:
			for t in 12:
				var offset := Vector3(-16 + t * 1.5 + rng.randf_range(-0.3, 0.3), 0, -15 - row * 1.5 + rng.randf_range(-0.3, 0.3))
				place.call(&"tree", offset, rng.randf() * TAU)
	# Center forest.
	for t in 40:
		var position := Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-6, 6))
		if position.length() > 3.0:
			_place_nature(entities, &"tree", position, rng.randf() * TAU)

	var rts_match := Node.new()
	rts_match.name = "Match"
	rts_match.set_script(load(ADDON + "core/rts_match.gd"))
	root.add_child(rts_match)
	rts_match.settings = load(settings_path)
	rts_match.entities_root = entities
	rts_match.start_points = points
	rts_match.map_half_size = Vector2(half, half)

	var fog := Node3D.new()
	fog.name = "FogOfWar"
	fog.set_script(load(ADDON + "core/rts_fog_of_war.gd"))
	root.add_child(fog)

	var rig := Node3D.new()
	rig.name = "CameraRig"
	rig.set_script(load(ADDON + "controller/rts_camera_rig.gd"))
	rig.position = bases[0] + Vector3(0, 0, 4)
	root.add_child(rig)
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 45.0
	camera.current = true
	rig.add_child(camera)
	rig.camera = camera
	rig.bounds = Vector2(half, half)

	var controller := Node.new()
	controller.name = "PlayerController"
	controller.set_script(load(ADDON + "controller/rts_player_controller.gd"))
	root.add_child(controller)
	controller.camera = camera

	var hud := CanvasLayer.new()
	hud.name = "Hud"
	hud.set_script(load(ADDON + "ui/rts_hud.gd"))
	root.add_child(hud)
	hud.controller = controller

	_pack(root, ADDON + "samples/%s/%s.tscn" % [file_name, file_name])

#endregion


#region Skirmish menu

func _build_menu() -> void:
	var sandbox := RTSMapInfo.new()
	sandbox.display_name = "Riverside"
	sandbox.description = "A compact map for a duel. Two bases face each other across open ground."
	sandbox.scene_path = ADDON + "samples/sandbox/sandbox.tscn"
	sandbox.max_players = 2
	_save(sandbox, ADDON + "samples/maps/riverside.tres")
	var big := RTSMapInfo.new()
	big.display_name = "Four Corners"
	big.description = "A large square map with a base in each corner. Good for 2 vs 2, free-for-all or a 3-player game."
	big.scene_path = ADDON + "samples/skirmish_4p/skirmish_4p.tscn"
	big.max_players = 4
	_save(big, ADDON + "samples/maps/four_corners.tres")

	var menu := Control.new()
	menu.name = "SkirmishMenu"
	menu.set_script(load(ADDON + "ui/rts_skirmish_menu.gd"))
	var maps: Array[RTSMapInfo] = [load(ADDON + "samples/maps/riverside.tres"), load(ADDON + "samples/maps/four_corners.tres")]
	menu.maps = maps
	var factions: Array[RTSFactionData] = [load(SAMPLE + "kingdom_faction.tres")]
	menu.factions = factions
	menu.base_settings = load(ADDON + "samples/sample_match_settings.tres")
	_pack(menu, ADDON + "samples/menu/skirmish_menu.tscn")

#endregion


#region Icon props (pictures for techs and commands, rendered by RTSIconRenderer)

func _colored(color: Color, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.7
	material.metallic = metallic
	return material


func _prop_mesh(parent: Node, node_name: String, mesh: Mesh, material: Material, position: Vector3, rotation_deg := Vector3.ZERO) -> void:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.position = position
	node.rotation_degrees = rotation_deg
	parent.add_child(node)


## A small scene that pictures a sample tech.
func _tech_prop(id: String) -> PackedScene:
	var root := Node3D.new()
	root.name = id.to_pascal_case()
	match id:
		"wheelbarrow":
			_prop_mesh(root, "Tray", _box(Vector3(0.8, 0.3, 1.1)), _mats["neutral_wood"], Vector3(0, 0.45, 0), Vector3(-8, 0, 0))
			_prop_mesh(root, "Load", _sphere(0.32), _mats["neutral_gold"], Vector3(0, 0.62, 0.05))
			_prop_mesh(root, "Wheel", _cylinder(0.25, 0.1), _mats["neutral_metal"], Vector3(0, 0.25, -0.65), Vector3(0, 0, 90))
			for side in [-1.0, 1.0]:
				_prop_mesh(root, "Handle%d" % int(side), _cylinder(0.035, 0.9), _mats["neutral_wood"], Vector3(side * 0.3, 0.55, 0.85), Vector3(80, 0, 0))
		"padded_armor":
			_prop_mesh(root, "Torso", _capsule(0.34, 1.0), _mats["team_cloth"], Vector3(0, 0.5, 0))
			for i in 3:
				_prop_mesh(root, "Pad%d" % i, _box(Vector3(0.72, 0.08, 0.5)), _mats["neutral_wood"], Vector3(0, 0.3 + i * 0.22, 0.02))
			_prop_mesh(root, "Collar", _cylinder(0.22, 0.12), _mats["neutral_metal"], Vector3(0, 1.0, 0))
		"iron_spears":
			for i in 3:
				var x := -0.35 + i * 0.35
				_prop_mesh(root, "Shaft%d" % i, _cylinder(0.035, 1.8), _mats["neutral_wood"], Vector3(x, 0.9, 0), Vector3(0, 0, (i - 1) * -14.0))
				var tilt := deg_to_rad((i - 1) * -14.0)
				_prop_mesh(root, "Tip%d" % i, _cylinder(0.09, 0.32, 0.0), _mats["neutral_metal"], Vector3(x - sin(tilt) * 1.06, 0.9 + cos(tilt) * 1.06, 0), Vector3(0, 0, (i - 1) * -14.0))
	return _pack(root, SAMPLE + "techs/props/%s.tscn" % id)


## Small scenes for the command card icons (defaults/icons/props/).
func _build_command_props() -> void:
	var folder := ADDON + "defaults/icons/props/"
	var red := _colored(Color(0.72, 0.24, 0.2))
	var light := _colored(Color(0.92, 0.9, 0.86))
	var metal := _colored(Color(0.7, 0.72, 0.75), 0.6)
	var wood: Material = _mats["neutral_wood"]

	var stop := Node3D.new()
	stop.name = "Stop"
	var plate := CylinderMesh.new()
	plate.radial_segments = 8
	plate.top_radius = 0.9
	plate.bottom_radius = 0.9
	plate.height = 0.12
	_prop_mesh(stop, "Plate", plate, red, Vector3(0, 0.9, 0), Vector3(90, 22.5, 0))
	_prop_mesh(stop, "Bar", _box(Vector3(1.0, 0.26, 0.05)), light, Vector3(0, 0.9, 0.08))
	_pack(stop, folder + "stop.tscn")

	var sword := Node3D.new()
	sword.name = "AttackMove"
	_prop_mesh(sword, "Blade", _box(Vector3(0.14, 1.5, 0.04)), metal, Vector3(0, 1.15, 0), Vector3(0, 0, -35))
	_prop_mesh(sword, "Guard", _box(Vector3(0.6, 0.1, 0.1)), wood, Vector3(-0.3, 0.55, 0), Vector3(0, 0, -35))
	_prop_mesh(sword, "Grip", _cylinder(0.05, 0.4), wood, Vector3(-0.45, 0.35, 0), Vector3(0, 0, -35))
	_prop_mesh(sword, "Arrow", _cylinder(0.18, 0.4, 0.0), red, Vector3(0.75, 0.25, 0.0), Vector3(0, 0, -90))
	_prop_mesh(sword, "ArrowTail", _box(Vector3(0.5, 0.12, 0.12)), red, Vector3(0.4, 0.25, 0.0))
	_pack(sword, folder + "attack_move.tscn")

	var exit := Node3D.new()
	exit.name = "Ungarrison"
	_prop_mesh(exit, "Walls", _box(Vector3(1.0, 0.8, 1.0)), _mats["neutral_stone"], Vector3(-0.3, 0.4, 0))
	_prop_mesh(exit, "Roof", _prism(Vector3(1.1, 0.6, 1.1)), _mats["team_full"], Vector3(-0.3, 1.1, 0))
	_prop_mesh(exit, "ArrowTail", _box(Vector3(0.7, 0.16, 0.16)), light, Vector3(0.45, 0.35, 0.55))
	_prop_mesh(exit, "ArrowHead", _cylinder(0.22, 0.4, 0.0), light, Vector3(0.95, 0.35, 0.55), Vector3(0, 0, -90))
	_pack(exit, folder + "ungarrison.tscn")

#endregion
