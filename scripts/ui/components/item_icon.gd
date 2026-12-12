@tool
extends Control

@export var radius := 26.0
@export var brackets := false
@export var ink := ChalkIcons.PAPER
@export var preview_icon: StringName = &"wood":
	set(value):
		preview_icon = value
		queue_redraw()
var _icon_id: StringName = &""


func set_icon(icon_id: StringName) -> void:
	_icon_id = icon_id
	queue_redraw()


func _draw() -> void:
	if brackets:
		# Fine graph paper and pencil shadow distinguish the drawing on a
		# work order from the small pictograms in the catalogue.
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.23))
		var grid := Color(0.77, 0.76, 0.69, 0.085)
		for x in range(10, int(size.x), 10):
			draw_line(Vector2(x, 0), Vector2(x, size.y), grid)
		for y in range(10, int(size.y), 10):
			draw_line(Vector2(0, y), Vector2(size.x, y), grid)
		ChalkIcons.draw_corner_brackets(self, Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(0.65, 0.65, 0.63, 0.55), 10.0, 1.5)
	var icon := preview_icon if Engine.is_editor_hint() else _icon_id
	if icon != &"":
		if brackets:
			ChalkIcons.draw_icon(self, icon, size * 0.5 + Vector2(1.8, 2.4), radius, Color(0.02, 0.015, 0.013, 0.6))
		ChalkIcons.draw_icon(self, icon, size * 0.5, radius, ink)
