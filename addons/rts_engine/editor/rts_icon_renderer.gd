@tool
class_name RTSIconRenderer
extends RefCounted
## Renders square icons from scenes, so the HUD shows pictures instead of text.
##
## It loads a unit or building scene in an off-screen [SubViewport] with its own
## world, a neutral studio light and a transparent background, frames the meshes
## from a three-quarter view, tints team-colored parts with [member team_color],
## and saves a PNG. Scripts in the scene are not run.
##
## Needs a real renderer: use it from the editor (RTS dock, Icons tab) or run
## [code]tools/render_icons.gd[/code] without [code]--headless[/code].
## The icon files are named after the data id, next to the data in an
## [code]icons/[/code] folder: [code]units/villager_data.tres[/code] gets
## [code]units/icons/villager.png[/code].

## Icon size in pixels.
var size: int = 128
## Color for team-tinted parts.
var team_color: Color = Color("4a78c2")
## Camera direction: degrees around the vertical axis and degrees down.
var yaw: float = 35.0
var pitch: float = 28.0
## Field of view in degrees. Narrow keeps the perspective calm.
var fov: float = 30.0
## Empty border around the model, as a share of the icon.
var margin: float = 0.02
## Darker outline drawn behind the model so icons read on any panel.
var outline: bool = true


## Renders [param scene] and returns the image (RGBA, transparent background).
## Awaits a few frames: call it with [code]await[/code].
func render(tree: SceneTree, scene: PackedScene) -> Image:
	if scene == null:
		return null
	var viewport := SubViewport.new()
	viewport.size = Vector2i(size * 2, size * 2)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var world := Node3D.new()
	viewport.add_child(world)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.82, 0.85, 0.9)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.95
	var env_node := WorldEnvironment.new()
	env_node.environment = environment
	world.add_child(env_node)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-50, yaw + 40.0, 0)
	key.light_energy = 1.25
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, yaw - 120.0, 0)
	fill.light_energy = 0.35
	world.add_child(fill)

	var model := scene.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
	_strip_scripts(model)
	world.add_child(model)
	_tint(model)
	var camera := Camera3D.new()
	camera.fov = fov
	world.add_child(camera)
	tree.root.add_child(viewport)
	_frame(camera, model)
	camera.current = true

	for i in 3:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	if image == null:
		return null
	image.convert(Image.FORMAT_RGBA8)
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	if outline:
		image = _add_outline(image)
	return image


## Renders [param scene] to [param path] (a .png). Returns OK or an error code.
func render_to_file(tree: SceneTree, scene: PackedScene, path: String) -> Error:
	var image: Image = await render(tree, scene)
	if image == null:
		return ERR_CANT_CREATE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return image.save_png(path)


## Where the icon of [param data] (saved at [param data_path]) lives.
static func icon_path_for(data: Resource, data_path: String) -> String:
	var id := String(data.get("id")) if data.get("id") != null else data_path.get_file().get_basename()
	return data_path.get_base_dir().path_join("icons").path_join(id + ".png")


## The scene to picture for [param data]: its own scene, or a tech's icon scene.
static func scene_for(data: Resource) -> PackedScene:
	if data is RTSEntityData:
		return (data as RTSEntityData).scene
	if data is RTSTechData:
		return (data as RTSTechData).icon_scene
	return null


## Renders icons for every entity and tech resource under [param root]. Returns
## the paths written. Assign them afterwards with [method assign_icons] (after
## the editor or [code]--import[/code] has imported the PNG files).
func render_project(tree: SceneTree, root: String = "res://") -> PackedStringArray:
	var written := PackedStringArray()
	for path in RTSContentFactory.find_content(root):
		var data := load(path)
		var scene := scene_for(data)
		if scene == null:
			continue
		var icon_path := icon_path_for(data, path)
		if await render_to_file(tree, scene, icon_path) == OK:
			written.append(icon_path)
	return written


## Renders every scene in [param scene_folder] to [param icon_folder]/<name>.png
## (used for the command icons in defaults/icons/props/).
func render_folder(tree: SceneTree, scene_folder: String, icon_folder: String) -> PackedStringArray:
	var written := PackedStringArray()
	var dir := DirAccess.open(scene_folder)
	if dir == null:
		return written
	for file in dir.get_files():
		var scene_file := file.trim_suffix(".remap")
		if scene_file.ends_with(".tscn"):
			var path := icon_folder.path_join(scene_file.get_basename() + ".png")
			if await render_to_file(tree, load(scene_folder.path_join(scene_file)), path) == OK:
				written.append(path)
	return written


## Points every entity and tech resource under [param root] at its rendered icon
## (when the file exists and is imported) and saves it. Returns how many changed.
static func assign_icons(root: String = "res://") -> int:
	var changed := 0
	for path in RTSContentFactory.find_content(root):
		var data := load(path)
		if not (data is RTSEntityData or data is RTSTechData):
			continue
		var icon_path := icon_path_for(data, path)
		if not ResourceLoader.exists(icon_path):
			continue
		var texture := load(icon_path) as Texture2D
		if texture == null or data.icon == texture:
			continue
		data.icon = texture
		if ResourceSaver.save(data, path) == OK:
			changed += 1
	return changed


func _strip_scripts(node: Node) -> void:
	for child in node.get_children():
		_strip_scripts(child)
	if node.get_script() != null:
		node.set_script(null)


func _tint(node: Node) -> void:
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		geometry.set_instance_shader_parameter(RTSTeamColorComponent.PARAM, team_color)
		if geometry.material_override is ShaderMaterial:
			geometry.material_override = RTSTeamColorComponent._material_for(geometry.material_override, team_color)
		elif geometry is MeshInstance3D:
			var mesh_node := geometry as MeshInstance3D
			if mesh_node.mesh != null:
				for surface in mesh_node.mesh.get_surface_count():
					var material := mesh_node.get_active_material(surface) as ShaderMaterial
					if material != null:
						mesh_node.set_surface_override_material(surface, RTSTeamColorComponent._material_for(material, team_color))
	for child in node.get_children():
		_tint(child)


func _frame(camera: Camera3D, model: Node3D) -> void:
	var bounds := _bounds(model, Transform3D.IDENTITY)
	if bounds.size == Vector3.ZERO:
		bounds = AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)
	var center := bounds.get_center()
	var radius := bounds.size.length() * 0.5
	var direction := Vector3.BACK.rotated(Vector3.RIGHT, deg_to_rad(-pitch)).rotated(Vector3.UP, deg_to_rad(yaw))
	var distance := radius / sin(deg_to_rad(fov) * 0.5) * (1.0 + margin)
	camera.position = center + direction * distance
	camera.look_at_from_position(camera.position, center, Vector3.UP)
	camera.near = maxf(distance - radius * 2.0, 0.05)
	camera.far = distance + radius * 2.0


func _bounds(node: Node, parent_transform: Transform3D) -> AABB:
	var result := AABB()
	var transform := parent_transform
	if node is Node3D:
		transform = parent_transform * (node as Node3D).transform
	if node is VisualInstance3D and (node as Node3D).visible:
		var box := transform * (node as VisualInstance3D).get_aabb()
		result = box
	for child in node.get_children():
		var child_box := _bounds(child, transform)
		if child_box.size == Vector3.ZERO:
			continue
		result = child_box if result.size == Vector3.ZERO else result.merge(child_box)
	return result


## A soft dark outline around the opaque pixels.
func _add_outline(image: Image) -> Image:
	var w := image.get_width()
	var h := image.get_height()
	var result := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var shadow := Color(0.04, 0.045, 0.05)
	for y in h:
		for x in w:
			var alpha := 0.0
			for offset: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1)]:
				var px := x + offset.x
				var py := y + offset.y
				if px >= 0 and py >= 0 and px < w and py < h:
					alpha = maxf(alpha, image.get_pixel(px, py).a)
			result.set_pixel(x, y, Color(shadow, alpha * 0.85))
	result.blend_rect(image, Rect2i(0, 0, w, h), Vector2i.ZERO)
	return result
