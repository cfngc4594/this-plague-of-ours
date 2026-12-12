@tool
extends Control

var _tilt: float = 0.0
var _tier: String = "empty"

func set_state(p_tilt: float, p_tier: String) -> void:
	_tilt = clampf(p_tilt, -1.0, 1.0)
	_tier = p_tier
	queue_redraw()

func _draw() -> void:
	var c := Vector2(size.x * 0.5, size.y * 0.56)
	var col := Color(0.84, 0.83, 0.80)
	match _tier:
		"great":
			col = ShelterConstants.COLOR_GOOD_GREEN
		"fair":
			col = Color(0.95, 0.94, 0.86)
		"close":
			col = ShelterConstants.COLOR_ACCENT_ORANGE
		"far":
			col = ShelterConstants.COLOR_DANGER_RED

	# Center pillar & base
	draw_line(c + Vector2(0.0, -24.0), c + Vector2(0.0, 22.0), col, 2.4, true)
	draw_line(c + Vector2(-24.0, 22.0), c + Vector2(24.0, 22.0), col, 3.0, true)

	# Tilted balance beam (positive tilt = player offers more -> right side dips slightly)
	var ang: float = _tilt * 0.28
	var half_w: float = 74.0
	var left_pt := c + Vector2(0.0, -18.0) + Vector2(-cos(ang), -sin(ang)) * half_w
	var right_pt := c + Vector2(0.0, -18.0) + Vector2(cos(ang), sin(ang)) * half_w
	draw_line(left_pt, right_pt, col, 2.6, true)
	draw_circle(c + Vector2(0.0, -18.0), 3.6, col)

	# Left pan (Trader offer) & Right pan (Player offer)
	for pt in [left_pt, right_pt]:
		var pan_y: float = pt.y + 22.0
		draw_line(pt, Vector2(pt.x - 12.0, pan_y), col, 1.4, true)
		draw_line(pt, Vector2(pt.x + 12.0, pan_y), col, 1.4, true)
		draw_arc(Vector2(pt.x, pan_y), 14.0, 0.0, PI, 14, col, 2.2, true)
