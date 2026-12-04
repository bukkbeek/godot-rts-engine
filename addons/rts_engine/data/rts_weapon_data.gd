@tool
class_name RTSWeaponData
extends Resource
## How a unit or building attacks. Used by the combat system.

## What the weapon may attack.
enum Targets {
	ANY, ## Units and buildings.
	UNITS, ## Units only.
	BUILDINGS, ## Buildings only (rams and other siege).
}

@export var display_name: String = "Weapon"
## Damage per hit before armor.
@export_range(0, 10000, 0.1) var damage: float = 5.0
## Looked up against the target's [member RTSEntityData.armor_type] in [RTSDamageTable].
@export var damage_type: StringName = &"melee"
## Maximum attack distance in meters (edge to edge).
@export_range(0, 200, 0.1) var attack_range: float = 1.0
## Minimum attack distance (for siege-like weapons).
@export_range(0, 200, 0.1) var min_range: float = 0.0
## Seconds between hits.
@export_range(0.05, 60, 0.05) var cooldown: float = 1.5
## 0 = instant hit; otherwise projectile speed in m/s.
@export_range(0, 200, 0.1) var projectile_speed: float = 0.0
## 0 = single target; otherwise splash radius in meters.
@export_range(0, 50, 0.1) var splash_radius: float = 0.0
## What this weapon may attack. Auto-targeting and attack orders respect it.
@export var targets: Targets = Targets.ANY


## True if this weapon may attack [param entity] (ignores range and ownership).
func can_target(entity: RTSEntity) -> bool:
	match targets:
		Targets.UNITS:
			return not entity is RTSBuilding
		Targets.BUILDINGS:
			return entity is RTSBuilding
	return true
