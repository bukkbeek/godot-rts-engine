class_name RTSTheme
extends Object
## Builds the framework's UI theme in code: flat panels, sharp corners, crisp text.
## Tuned for a 1920x1080 base resolution. Override any value with your own Theme.

const BACKGROUND := Color(0.105, 0.112, 0.122, 0.94)
const PANEL_BORDER := Color(0.25, 0.265, 0.285)
const BUTTON := Color(0.165, 0.175, 0.19)
const BUTTON_HOVER := Color(0.215, 0.228, 0.245)
const BUTTON_PRESSED := Color(0.28, 0.295, 0.315)
const BUTTON_DISABLED := Color(0.13, 0.135, 0.145)
const TEXT := Color(0.9, 0.9, 0.88)
const TEXT_DIM := Color(0.6, 0.62, 0.62)
const TEXT_DISABLED := Color(0.4, 0.41, 0.42)
const GOOD := Color(0.45, 0.75, 0.5)
const BAD := Color(0.85, 0.38, 0.33)
const FONT_SIZE := 16
const FONT_SIZE_SMALL := 13
const FONT_SIZE_LARGE := 22


static func flat_box(color: Color, border: Color = Color.TRANSPARENT, border_width: int = 0, padding: int = 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(0)
	box.set_content_margin_all(padding)
	box.anti_aliasing = false
	return box


## Creates the theme. [param accent] is usually the local player's color.
static func create(accent: Color = Color(0.29, 0.47, 0.76)) -> Theme:
	var theme := Theme.new()
	theme.default_font_size = FONT_SIZE
	theme.set_stylebox(&"panel", &"Panel", flat_box(BACKGROUND, PANEL_BORDER, 1))
	theme.set_stylebox(&"panel", &"PanelContainer", flat_box(BACKGROUND, PANEL_BORDER, 1))
	theme.set_color(&"font_color", &"Label", TEXT)
	theme.set_constant(&"line_spacing", &"Label", 0)

	theme.set_stylebox(&"normal", &"Button", flat_box(BUTTON, PANEL_BORDER, 1, 6))
	theme.set_stylebox(&"hover", &"Button", flat_box(BUTTON_HOVER, accent.lerp(PANEL_BORDER, 0.4), 1, 6))
	theme.set_stylebox(&"pressed", &"Button", flat_box(BUTTON_PRESSED, accent, 1, 6))
	theme.set_stylebox(&"disabled", &"Button", flat_box(BUTTON_DISABLED, PANEL_BORDER, 1, 6))
	theme.set_stylebox(&"focus", &"Button", StyleBoxEmpty.new())
	theme.set_color(&"font_color", &"Button", TEXT)
	theme.set_color(&"font_hover_color", &"Button", Color.WHITE)
	theme.set_color(&"font_pressed_color", &"Button", Color.WHITE)
	theme.set_color(&"font_disabled_color", &"Button", TEXT_DISABLED)
	theme.set_font_size(&"font_size", &"Button", FONT_SIZE_SMALL)

	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		theme.set_stylebox(state, &"OptionButton", theme.get_stylebox(state, &"Button"))
	theme.set_color(&"font_color", &"OptionButton", TEXT)
	theme.set_color(&"font_hover_color", &"OptionButton", Color.WHITE)
	theme.set_color(&"font_disabled_color", &"OptionButton", TEXT_DISABLED)
	theme.set_font_size(&"font_size", &"OptionButton", FONT_SIZE_SMALL)
	theme.set_stylebox(&"panel", &"PopupMenu", flat_box(Color(0.1, 0.105, 0.115), PANEL_BORDER, 1, 4))
	theme.set_stylebox(&"hover", &"PopupMenu", flat_box(BUTTON_HOVER, Color.TRANSPARENT, 0, 4))
	theme.set_color(&"font_color", &"PopupMenu", TEXT)
	theme.set_color(&"font_hover_color", &"PopupMenu", Color.WHITE)
	theme.set_font_size(&"font_size", &"PopupMenu", FONT_SIZE_SMALL)
	theme.set_stylebox(&"normal", &"LineEdit", flat_box(Color(0.07, 0.075, 0.08), PANEL_BORDER, 1, 6))
	theme.set_stylebox(&"focus", &"LineEdit", flat_box(Color(0.07, 0.075, 0.08), accent, 1, 6))
	theme.set_stylebox(&"read_only", &"LineEdit", flat_box(BUTTON_DISABLED, PANEL_BORDER, 1, 6))
	theme.set_color(&"font_color", &"LineEdit", TEXT)
	theme.set_color(&"caret_color", &"LineEdit", TEXT)
	theme.set_color(&"selection_color", &"LineEdit", accent.darkened(0.3))

	theme.set_stylebox(&"background", &"ProgressBar", flat_box(Color(0.07, 0.075, 0.08), PANEL_BORDER, 1, 0))
	theme.set_stylebox(&"fill", &"ProgressBar", flat_box(GOOD, Color.TRANSPARENT, 0, 0))
	theme.set_color(&"font_color", &"ProgressBar", TEXT)
	theme.set_font_size(&"font_size", &"ProgressBar", FONT_SIZE_SMALL)

	theme.set_stylebox(&"panel", &"TooltipPanel", flat_box(Color(0.08, 0.085, 0.09, 0.97), accent, 1, 10))
	theme.set_color(&"font_color", &"TooltipLabel", TEXT)
	theme.set_font_size(&"font_size", &"TooltipLabel", FONT_SIZE_SMALL)
	return theme


## Short cost text, e.g. "50F 20W".
static func cost_text(cost: RTSCost) -> String:
	if cost == null or cost.is_free():
		return "Free"
	var parts: PackedStringArray = []
	for resource_id: StringName in cost.amounts:
		if cost.amounts[resource_id] > 0:
			parts.append("%d%s" % [cost.amounts[resource_id], String(resource_id).substr(0, 1).to_upper()])
	return " ".join(parts)
