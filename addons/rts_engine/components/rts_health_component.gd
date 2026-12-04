class_name RTSHealthComponent
extends RTSComponent
## Hit points. Destroys the entity at 0 HP.
##
## Max health comes from [member RTSEntityData.max_health] after upgrades.

signal health_changed(current: float, maximum: float)
signal damaged(amount: float, source: RTSEntity)
signal died

var max_health: float = 1.0
var current_health: float = 1.0
## When false, reaching 0 HP emits [signal died] but does not destroy the entity.
@export var destroy_on_death: bool = true


func _entity_ready() -> void:
	max_health = maxf(entity.get_stat(&"max_health"), 1.0)
	current_health = max_health
	var building := entity as RTSBuilding
	if building != null and not building.is_constructed:
		current_health = max_health * (0.1 + 0.9 * building.construction_progress)
	var player := entity.get_player()
	if player != null and not player.tech_researched.is_connected(_on_tech_researched):
		player.tech_researched.connect(_on_tech_researched)


func _entity_owner_changed() -> void:
	var player := entity.get_player()
	if player != null and not player.tech_researched.is_connected(_on_tech_researched):
		player.tech_researched.connect(_on_tech_researched)
	_on_tech_researched(null)


func save_state(_saver: RTSSaveGame) -> Dictionary:
	return {"health": current_health}


func load_state(state: Dictionary, _saver: RTSSaveGame) -> void:
	max_health = maxf(entity.get_stat(&"max_health"), 1.0)
	current_health = clampf(state.get("health", current_health), 0.0, max_health)
	health_changed.emit(current_health, max_health)


## Applies damage after the damage table and armor. Returns the damage dealt.
func take_damage(amount: float, damage_type: StringName = &"", source: RTSEntity = null) -> float:
	if is_dead():
		return 0.0
	var final_amount := amount
	var rts_match := RTSMatch.current
	if damage_type != &"" and rts_match != null and rts_match.settings.damage_table != null:
		final_amount *= rts_match.settings.damage_table.get_multiplier(damage_type, entity.data.armor_type)
	final_amount = maxf(final_amount - entity.get_stat(&"armor"), 1.0 if amount > 0.0 else 0.0)
	current_health = maxf(current_health - final_amount, 0.0)
	damaged.emit(final_amount, source)
	health_changed.emit(current_health, max_health)
	if current_health <= 0.0:
		died.emit()
		if destroy_on_death:
			entity.destroy()
	return final_amount


func heal(amount: float) -> void:
	if is_dead():
		return
	current_health = minf(current_health + amount, max_health)
	health_changed.emit(current_health, max_health)


func is_damaged() -> bool:
	return current_health < max_health


func is_dead() -> bool:
	return current_health <= 0.0


## Health as 0..1.
func get_ratio() -> float:
	return current_health / max_health


func _on_tech_researched(_tech: RTSTechData) -> void:
	# Keep the same health ratio when max health is upgraded.
	var ratio := get_ratio()
	max_health = maxf(entity.get_stat(&"max_health"), 1.0)
	current_health = max_health * ratio
	health_changed.emit(current_health, max_health)
