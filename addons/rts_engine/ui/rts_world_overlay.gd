class_name RTSWorldOverlay
extends Control
## Draws screen-space overlays for the 3D world: the box selection rectangle and
## health / progress bars above selected or damaged entities.

var controller: RTSPlayerController
var accent: Color = Color.WHITE

const BAR_WIDTH := 44.0
const BAR_HEIGHT := 5.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if controller == null or controller.camera == null or RTSMatch.current == null:
		return
	var camera := controller.camera
	for entity in RTSMatch.current.get_entities():
		if entity.is_removed() or entity.player_id < 0 or not entity.is_visible_in_tree():
			continue
		var health := entity.get_component(RTSHealthComponent) as RTSHealthComponent
		if health == null:
			continue
		var selected := controller.selection.has(entity)
		var building := entity as RTSBuilding
		var building_site := building != null and not building.is_constructed
		if not selected and not health.is_damaged() and not building_site:
			continue
		var top := entity.global_position + Vector3.UP * (2.2 if entity is RTSUnit else 4.0)
		if camera.is_position_behind(top):
			continue
		var point := camera.unproject_position(top)
		var width := BAR_WIDTH * (1.6 if building != null else 1.0)
		var rect := Rect2(point - Vector2(width * 0.5, 0), Vector2(width, BAR_HEIGHT))
		draw_rect(rect.grow(1), Color(0.05, 0.05, 0.05, 0.85))
		var player := entity.get_player()
		var color := player.color if player != null else RTSTheme.GOOD
		draw_rect(Rect2(rect.position, Vector2(width * health.get_ratio(), BAR_HEIGHT)), color)
		if building_site:
			var progress_rect := Rect2(rect.position + Vector2(0, BAR_HEIGHT + 2), Vector2(width, 3))
			draw_rect(progress_rect.grow(1), Color(0.05, 0.05, 0.05, 0.85))
			draw_rect(Rect2(progress_rect.position, Vector2(width * building.construction_progress, 3)), RTSTheme.TEXT)
	if controller.dragging:
		draw_rect(controller.drag_rect, Color(accent, 0.12))
		draw_rect(controller.drag_rect, accent, false, 1.0)
