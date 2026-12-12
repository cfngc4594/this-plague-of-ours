@tool
extends Control

## Only tilt the paper. The date stays on the same baseline as the title.
func _draw() -> void:
	var paper := ChalkIcons.paper_texture(Vector2(126, 34), ChalkIcons.Stock.HEADER)
	draw_set_transform(Vector2(0, (size.y - 34) * 0.5 + 2), -0.029)
	draw_texture_rect(paper, Rect2(0, 0, size.x, 34), false, Color("e2d8c3"))
