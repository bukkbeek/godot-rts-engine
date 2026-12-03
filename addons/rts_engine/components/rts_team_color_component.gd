class_name RTSTeamColorComponent
extends RTSComponent
## Tints the entity's meshes with the owner's player color.
##
## Sets the [code]team_color[/code] instance uniform on every [GeometryInstance3D]
## under the entity that uses a [ShaderMaterial] (see shaders/team_color.gdshader).
## Instance uniforms keep one shared material for all players, which batches well.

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


func _apply_recursive(node: Node, color: Color) -> void:
	if node is GeometryInstance3D and _uses_shader(node):
		(node as GeometryInstance3D).set_instance_shader_parameter(PARAM, color)
	for child in node.get_children():
		_apply_recursive(child, color)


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
