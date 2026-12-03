@tool
class_name RTSColorPalette
extends Resource
## The player colors to choose from. Ships with 8 muted colors that sit well on the
## neutral art style; add or change freely.

@export var colors: Array[Color] = [
	Color("4a78c2"), # Blue
	Color("c0504d"), # Red
	Color("5f9e6e"), # Green
	Color("d1a73b"), # Yellow
	Color("3f9e9e"), # Teal
	Color("8a63b5"), # Purple
	Color("6e6e6e"), # Graphite
	Color("d9823b"), # Orange
]
@export var names: PackedStringArray = ["Blue", "Red", "Green", "Yellow", "Teal", "Purple", "Graphite", "Orange"]


func size() -> int:
	return colors.size()


## Returns the color at [param index], wrapping around if out of range.
func get_color(index: int) -> Color:
	if colors.is_empty():
		return Color.WHITE
	return colors[posmod(index, colors.size())]


func get_color_name(index: int) -> String:
	if index >= 0 and index < names.size():
		return names[index]
	return "Color %d" % (index + 1)
