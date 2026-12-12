@tool
extends Control

@onready var _label: Label = $SurvivorName


func set_survivor(display_name: String, _portrait_style: int) -> void:
	_label.text = display_name
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ShelterConstants.COLOR_PAPER_WHITE, true)
	var inner := Rect2(Vector2.ZERO, size).grow(-3.5)
	draw_rect(inner, Color(0.14, 0.145, 0.16, 1.0), true)
	var cx: float = inner.position.x + 16.0
	var cy: float = inner.position.y + inner.size.y * 0.44
	draw_circle(Vector2(cx, cy), 8.5, Color(0.72, 0.72, 0.70))
	draw_rect(Rect2(Vector2(cx - 11.0, cy + 8.0), Vector2(22.0, 12.0)), Color(0.12, 0.12, 0.13))
