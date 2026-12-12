@tool
extends Control

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.05, 0.055, 0.062, 0.95), true)
	draw_rect(r, Color(0.65, 0.62, 0.56, 0.40), false, 1.2)
	var y_mid: float = size.y * 0.52
	draw_line(Vector2(18.0, y_mid), Vector2(size.x - 18.0, y_mid), Color(0.76, 0.72, 0.64, 0.65), 1.4, true)
	for i in range(25):
		var t: float = float(i) / 24.0
		var x: float = lerpf(24.0, size.x - 24.0, t)
		var tick_h: float = 10.0 if (i % 4 == 0) else 5.0
		draw_line(Vector2(x, y_mid - tick_h), Vector2(x, y_mid + tick_h), Color(0.80, 0.76, 0.68, 0.55), 1.2, true)
	# Glowing amber tuning needle
	var nx: float = lerpf(24.0, size.x - 24.0, 0.62)
	draw_line(Vector2(nx, 5.0), Vector2(nx, size.y - 5.0), ShelterConstants.COLOR_ACCENT_ORANGE, 2.6, true)
