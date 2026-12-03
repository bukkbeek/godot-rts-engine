class_name RTSSelectableComponent
extends RTSComponent
## Makes the entity selectable and shows a ring in the owner's color when selected.

signal selection_changed(selected: bool)

## Ring radius. 0 = use [member RTSEntityData.radius].
@export_range(0, 50, 0.05) var ring_radius: float = 0.0
## Height of the ring above the entity origin.
@export var ring_height: float = 0.05

var selected: bool = false
var _ring: MeshInstance3D


func _entity_ready() -> void:
	add_to_group(&"rts_selectable")
	_build_ring()


func _entity_owner_changed() -> void:
	_build_ring()


func set_selected(value: bool) -> void:
	if value == selected:
		return
	selected = value
	if _ring != null:
		_ring.visible = selected
	selection_changed.emit(selected)


func get_radius() -> float:
	return ring_radius if ring_radius > 0.0 else entity.data.radius


func _build_ring() -> void:
	if _ring != null:
		_ring.queue_free()
	var radius := get_radius()
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 0.92
	torus.outer_radius = radius * 1.08
	torus.rings = 32
	torus.ring_segments = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var player := entity.get_player()
	material.albedo_color = player.color if player != null else Color.WHITE
	torus.material = material
	_ring = MeshInstance3D.new()
	_ring.name = "SelectionRing"
	_ring.mesh = torus
	_ring.position.y = ring_height
	_ring.scale.y = 0.1
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = selected
	entity.add_child.call_deferred(_ring)
