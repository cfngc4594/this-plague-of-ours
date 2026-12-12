@tool
extends HSlider

## Keep HSlider's pointer and drag handling. The invisible grabber reserves
## exactly the travel of the printed tab, including the two end stops.
const TAB := Vector2(16, 20)


func _ready() -> void:
	var hit := ImageTexture.create_from_image(Image.create_empty(TAB.x, TAB.y, false, Image.FORMAT_RGBA8))
	for state in [&"grabber", &"grabber_highlight", &"grabber_disabled"]:
		add_theme_icon_override(state, hit)
	var empty := StyleBoxEmpty.new()
	for part in [&"slider", &"grabber_area", &"grabber_area_highlight"]:
		add_theme_stylebox_override(part, empty)


func _draw() -> void:
	var y := size.y * 0.5
	var start := TAB.x * 0.5
	var end := size.x - start
	if is_layout_rtl():
		start = end
		end = TAB.x * 0.5
	var x := lerpf(start, end, ratio)
	draw_line(Vector2(start, y), Vector2(end, y), Color(ChalkIcons.MUTED, 0.52), 1.5, true)
	draw_line(Vector2(start, y), Vector2(x, y), ChalkIcons.TEXT, 2.4, true)
	for i in 21:
		var u := i / 20.0
		var tick_x := lerpf(start, end, u)
		var half := 5.0 if i % 5 == 0 else 2.0
		var ink := ChalkIcons.PAPER if u <= ratio else Color(ChalkIcons.MUTED, 0.72)
		draw_line(Vector2(tick_x, y - half), Vector2(tick_x, y + half), ink, 1.0, true)

	var tab := Rect2(Vector2(x, y) - TAB * 0.5, TAB)
	var hovered := Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
	var tint := ChalkIcons.ACCENT.lightened(0.25) if hovered else ChalkIcons.ACCENT
	draw_rect(tab.grow_individual(0, -1, 0, -1), ChalkIcons.INK)
	draw_rect(tab.grow(-2), tint)
	draw_texture(ChalkIcons.paper_texture(TAB, ChalkIcons.Stock.HEADER), tab.position, tint)
	draw_line(Vector2(x, y - 6), Vector2(x, y + 6), ChalkIcons.INK, 1.8, true)
