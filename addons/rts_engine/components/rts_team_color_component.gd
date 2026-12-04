class_name RTSTeamColorComponent
extends RTSComponent
## Tints the entity's meshes with the owner's player color.
##
## Sets the [code]team_color[/code] instance uniform on every [GeometryInstance3D]
## under the entity that uses a [ShaderMaterial] (see shaders/team_color.gdshader).
## Instance uniforms keep one shared material for all players, which batches well.
## On the Compatibility renderer it uses one cached material copy per player color instead.

const PARAM := &"team_color"

## Color used for neutral entities.
@export var neutral_color: Color = Color(0.85, 0.85, 0.85)


func _entity_ready() -> void:
	apply()


func _entity_owner_changed() -> void:
	apply()


## Re-applies the owner's color. Call after adding meshes at runtime.
func apply() -> void:
	var player := entity.get_player()
	var color := player.color if player != null else neutral_color
	_apply_recursive(entity, color)


## True when the Compatibility renderer is running, where instance uniforms are unreliable.
static func uses_material_fallback() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


## Shared per-color copies of team materials (Compatibility renderer only).
static var _material_cache: Dictionary = {}


static func _material_for(material: ShaderMaterial, color: Color) -> ShaderMaterial:
	var key := "%d:%s" % [material.get_instance_id(), color.to_html()]
	if not _material_cache.has(key):
		var copy := material.duplicate() as ShaderMaterial
		copy.set_shader_parameter(&"use_material_color", true)
		copy.set_shader_parameter(&"material_team_color", color)
		_material_cache[key] = copy
	return _material_cache[key]


func _apply_recursive(node: Node, color: Color) -> void:
	if node is GeometryInstance3D and _uses_shader(node):
		(node as GeometryInstance3D).set_instance_shader_parameter(PARAM, color)
		if uses_material_fallback():
			_apply_material_copies(node as GeometryInstance3D, color)
	for child in node.get_children():
		_apply_recursive(child, color)


func _apply_material_copies(node: GeometryInstance3D, color: Color) -> void:
	# The original shared material is kept in meta so owner changes recolor correctly.
	var original: Variant = node.get_meta(&"rts_team_material") if node.has_meta(&"rts_team_material") else null
	if original == null:
		if node.material_override is ShaderMaterial:
			original = node.material_override
		elif node is MeshInstance3D:
			var mesh_node := node as MeshInstance3D
			if mesh_node.get_surface_override_material_count() > 0 and mesh_node.get_surface_override_material(0) is ShaderMaterial:
				original = mesh_node.get_surface_override_material(0)
			elif mesh_node.mesh != null and mesh_node.mesh.get_surface_count() > 0:
				original = mesh_node.mesh.surface_get_material(0) as ShaderMaterial
		if original == null:
			return
		node.set_meta(&"rts_team_material", original)
	var copy := _material_for(original as ShaderMaterial, color)
	if node.material_override != null:
		node.material_override = copy
	elif node is MeshInstance3D:
		(node as MeshInstance3D).set_surface_override_material(0, copy)


func _uses_shader(node: GeometryInstance3D) -> bool:
	if node.material_override is ShaderMaterial:
		return true
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		for i in mesh_node.get_surface_override_material_count():
			if mesh_node.get_surface_override_material(i) is ShaderMaterial:
				return true
		if mesh_node.mesh != null:
			for i in mesh_node.mesh.get_surface_count():
				if mesh_node.mesh.surface_get_material(i) is ShaderMaterial:
					return true
	return false
