class_name RTSProjectile
extends Node3D
## A simple homing projectile (arrow, bolt, stone) drawn as a small primitive mesh.

var source: RTSEntity
var target: RTSEntity
var damage: float = 0.0
var weapon: RTSWeaponData
var speed: float = 20.0
var _last_target_position: Vector3


## Spawns a projectile from [param from] toward [param to].
static func launch(from: RTSEntity, to: RTSEntity, hit_damage: float, with_weapon: RTSWeaponData) -> RTSProjectile:
	var projectile := RTSProjectile.new()
	projectile.source = from
	projectile.target = to
	projectile.damage = hit_damage
	projectile.weapon = with_weapon
	projectile.speed = with_weapon.projectile_speed
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, 0.5)
	mesh.mesh = box
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	projectile.add_child(mesh)
	var parent := from.get_parent()
	parent.add_child(projectile)
	projectile.global_position = from.global_position + Vector3.UP * (2.0 if from is RTSBuilding else 1.2)
	projectile._last_target_position = to.global_position
	return projectile


## Applies one hit: splash if the weapon has a radius, otherwise single target.
static func apply_hit(from: RTSEntity, to: RTSEntity, hit_damage: float, with_weapon: RTSWeaponData, at: Vector3) -> void:
	var attacker: RTSEntity = from if is_instance_valid(from) else null
	if with_weapon.splash_radius > 0.0 and RTSMatch.current != null and attacker != null:
		for other in RTSMatch.current.grid.query(at, with_weapon.splash_radius + RTSMatch.current.grid.max_entity_radius):
			if attacker.is_enemy_of(other) and RTSMath.flat_distance(other.global_position, at) <= with_weapon.splash_radius + other.data.radius:
				_damage(other, hit_damage, with_weapon, attacker)
	elif is_instance_valid(to) and to.is_targetable():
		_damage(to, hit_damage, with_weapon, attacker)


static func _damage(to: RTSEntity, hit_damage: float, with_weapon: RTSWeaponData, attacker: RTSEntity) -> void:
	var health := to.get_component(RTSHealthComponent) as RTSHealthComponent
	if health != null:
		health.take_damage(hit_damage, with_weapon.damage_type, attacker)


func _physics_process(delta: float) -> void:
	if is_instance_valid(target) and target.is_targetable():
		_last_target_position = target.global_position + Vector3.UP * 0.9
	var offset := _last_target_position - global_position
	var step := speed * delta
	if offset.length() <= step:
		# Either side may have died while the projectile was in flight.
		var hit_source: RTSEntity = null
		if is_instance_valid(source):
			hit_source = source
		var hit_target: RTSEntity = null
		if is_instance_valid(target):
			hit_target = target
		apply_hit(hit_source, hit_target, damage, weapon, _last_target_position)
		queue_free()
		return
	var direction := offset.normalized()
	global_position += direction * step
	# look_at fails when flying straight up or down.
	if absf(direction.dot(Vector3.UP)) < 0.99:
		look_at(_last_target_position, Vector3.UP)
