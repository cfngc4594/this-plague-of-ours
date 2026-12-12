@tool
extends PanelContainer

## The style box supplies layout padding. Only the weathered edge is drawn.
@export_range(0.0, 32.0, 0.5) var border_width := 6.0:
	set(value):
		border_width = value
		queue_redraw()


func _draw() -> void:
	ChalkIcons.draw_chalk_card(self, Rect2(Vector2.ZERO, size), border_width)
