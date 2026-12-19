class_name TouchButton
extends Control
## MB1: one round on-screen button of the touch controls (TouchControls). Only a picture – the
## fingers are tracked by TouchControls, which sets `pressed`. White outline like the menu's
## buttons (UX5d); a soft white fill while pressed (or while a toggle is on).

var radius: float = 50.0
var label: String = ""
var font_size: int = 22
var pressed: bool = false:
	set(v):
		if v != pressed:
			pressed = v
			queue_redraw()


func _init(text: String = "", r: float = 50.0, size_px: int = 22) -> void:
	label = text
	radius = r
	font_size = size_px
	mouse_filter = Control.MOUSE_FILTER_IGNORE # the menus' taps go past; TouchControls reads the fingers
	custom_minimum_size = Vector2(r, r) * 2.0
	size = custom_minimum_size


## Puts the button's centre at `centre` (viewport coordinates).
func place(centre: Vector2) -> void:
	size = Vector2(radius, radius) * 2.0
	position = centre - size / 2.0


func centre() -> Vector2:
	return position + size / 2.0


func hit(point: Vector2) -> bool:
	return visible and point.distance_to(centre()) <= radius * 1.15 # a little extra for fat fingers


func _draw() -> void:
	var c: Vector2 = size / 2.0
	draw_circle(c, radius, Color(1, 1, 1, 0.28) if pressed else Color(0.03, 0.04, 0.05, 0.32))
	draw_arc(c, radius - 1.0, 0.0, TAU, 64, Color(1, 1, 1, 0.85), 2.0, true)
	var font: Font = get_theme_default_font()
	var text_size: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var base: Vector2 = c + Vector2(-text_size.x / 2.0, font.get_ascent(font_size) / 2.0 - 2.0)
	draw_string_outline(font, base, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.6))
	draw_string(font, base, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
