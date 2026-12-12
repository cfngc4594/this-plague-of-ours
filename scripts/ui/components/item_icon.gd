@tool
extends Control

@export var radius := 26.0
@export var brackets := false
@export var ink := Color(0.96, 0.95, 0.92)
var _icon_id: StringName = &""


func set_icon(icon_id: StringName) -> void:
	_icon_id = icon_id
	queue_redraw()


func _draw() -> void:
	if brackets:
		ChalkIcons.draw_corner_brackets(self, Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(0.65, 0.65, 0.63, 0.55), 10.0, 1.5)
	var icon := &"wood" if Engine.is_editor_hint() else _icon_id
	if icon != &"":
		ChalkIcons.draw_icon(self, icon, size * 0.5, radius, ink)
