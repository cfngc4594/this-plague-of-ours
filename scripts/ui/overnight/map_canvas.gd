@tool
extends Control

signal location_picked(location_id: StringName)

var _selected_id: StringName = &""
var _pins: Array[Dictionary] = []


func select(location_id: StringName) -> void:
	_selected_id = location_id
	queue_redraw()


func _ready() -> void:
	_pins.clear()
	for loc in ScavengeLocationDatabase.get_all_locations():
		_pins.append({
			"id": loc["id"],
			"name": loc["name"],
			"norm_pos": loc["map_pos"],
			"danger_tier": int(loc.get("danger_tier", 0)),
		})


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			for p in _pins:
				var pos: Vector2 = Vector2(p["norm_pos"].x * size.x, p["norm_pos"].y * size.y)
				if mb.position.distance_to(pos) <= 36.0:
					accept_event()
					location_picked.emit(p["id"])
					return


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.05, 0.058, 0.068, 0.92), true)
	draw_rect(r, Color(0.62, 0.61, 0.58, 0.35), false, 1.5)

	var road_col := Color(0.32, 0.34, 0.36, 0.45)
	for i in range(1, 5):
		var y: float = size.y * float(i) / 5.0
		draw_line(Vector2(14.0, y), Vector2(size.x - 14.0, y + sin(float(i)) * 12.0), road_col, 1.4, true)
	for j in range(1, 6):
		var x: float = size.x * float(j) / 6.0
		draw_line(Vector2(x, 14.0), Vector2(x + cos(float(j)) * 14.0, size.y - 14.0), road_col, 1.3, true)

	var river := PackedVector2Array([
		Vector2(0.0, size.y * 0.78),
		Vector2(size.x * 0.35, size.y * 0.70),
		Vector2(size.x * 0.68, size.y * 0.84),
		Vector2(size.x, size.y * 0.74),
	])
	draw_polyline(river, Color(0.16, 0.22, 0.28, 0.85), 14.0, true)

	var home_pt := Vector2(size.x * 0.48, size.y * 0.62)
	draw_circle(home_pt, 7.0, Color(0.86, 0.85, 0.82, 0.85))
	draw_circle(home_pt, 12.0, Color(0.86, 0.85, 0.82, 0.25))

	# Always use unified Simplified-Chinese-first Font for CanvasItem.draw_string()!
	var font := ChalkIcons.get_bundled_font() if Engine.is_editor_hint() else ChalkIcons.get_ui_font()
	var home_sz: Vector2 = font.get_string_size("庇护所", HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	draw_string(font, home_pt + Vector2(-home_sz.x * 0.5, 24.0), "庇护所", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.82, 0.82, 0.80))

	for p in _pins:
		var pt := Vector2(p["norm_pos"].x * size.x, p["norm_pos"].y * size.y)
		var is_sel: bool = (p["id"] == _selected_id)
		var tier: int = int(p.get("danger_tier", 0))
		var tier_col: Color = Color(0.58, 0.82, 0.64) if tier == 0 else (ShelterConstants.COLOR_ACCENT_ORANGE if tier == 1 else ShelterConstants.COLOR_DANGER_RED)
		var line_col := tier_col if is_sel else Color(0.55, 0.55, 0.53, 0.45)
		draw_line(home_pt, pt, line_col, 2.0 if is_sel else 1.2, true)
		draw_circle(pt, 17.0 if is_sel else 13.0, Color(0.06, 0.065, 0.075, 0.94))
		draw_arc(pt, 17.0 if is_sel else 13.0, 0.0, TAU, 28, tier_col, 2.6 if is_sel else 1.8, true)
		ChalkIcons.draw_icon(self, &"combat" if tier == 2 else &"scavenge", pt, 8.5 if is_sel else 7.0, Color(0.96, 0.95, 0.92))
		var tier_tag: String = "[安全]" if tier == 0 else ("[警惕]" if tier == 1 else "[高危]")
		var pname: String = "%s %s" % [String(p["name"]), tier_tag]
		var fsz: int = 12 if is_sel else 10
		var tsz: Vector2 = font.get_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
		var tx: float = clampf(pt.x - tsz.x * 0.5, 10.0, maxf(size.x - tsz.x - 10.0, 10.0))
		draw_string(font, Vector2(tx, pt.y - 23.0), pname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tier_col if is_sel else Color(0.90, 0.89, 0.86))
