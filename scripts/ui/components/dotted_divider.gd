@tool
extends Control

func _draw() -> void:
	var y: float = size.y * 0.5
	var x: float = 0.0
	while x < size.x - 4.0:
		draw_circle(Vector2(x + 2.0, y), 1.3, Color(0.65, 0.65, 0.63, 0.55))
		x += 9.0
