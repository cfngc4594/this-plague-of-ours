@tool
extends Control

signal location_picked(location_id: StringName)

const HOME := Vector2(0.373, 0.539)
const PAPER_SIZE := Vector2(440, 440)
const RISK_COLORS := [ChalkIcons.GOOD, ChalkIcons.ACCENT, ChalkIcons.DANGER]

var _selected_id: StringName = &""
var _hover_id: StringName = &""
var _pins: Array[Dictionary] = []


func select(location_id: StringName) -> void:
	_selected_id = location_id
	queue_redraw()


func _ready() -> void:
	for loc in ScavengeLocationDatabase.get_all_locations():
		_pins.append({
			"id": loc["id"],
			"name": loc["name"],
			"short": loc.get("map_label", loc.name),
			"icon": loc.get("map_icon", &"scavenge"),
			"norm_pos": loc["map_pos"],
			"danger_tier": int(loc.get("danger_tier", 0)),
		})
	mouse_exited.connect(_highlight.bind(&""))


func set_risk(id: StringName, tier: int) -> void:
	for pin in _pins:
		if pin.id == id:
			pin.danger_tier = tier
			queue_redraw()
			return


func _highlight(location_id: StringName) -> void:
	if _hover_id == location_id:
		return
	_hover_id = location_id
	mouse_default_cursor_shape = CURSOR_ARROW if location_id == &"" else CURSOR_POINTING_HAND
	queue_redraw()


func _location_at(point: Vector2) -> StringName:
	# A label and its marker are one target. Resolve labels first so even
	# the smallest map never hands a touch to the row above it.
	for pin in _pins:
		if _tag_rect(pin).has_point(point):
			return pin.id
	for pin in _pins:
		var center: Vector2 = pin.norm_pos * size
		if point.distance_to(center) <= 25.0:
			return pin.id
	return &""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_highlight(_location_at(event.position))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var id := _location_at(event.position)
		if id != &"":
			accept_event()
			location_picked.emit(id)


func _draw() -> void:
	if size.x < 100 or size.y < 100:
		return
	_draw_district()
	var home := HOME * size
	for pin in _pins:
		var point: Vector2 = pin.norm_pos * size
		if pin.id == _selected_id:
			_draw_route(home, point)
	for pin in _pins:
		_draw_pin(pin)
	_draw_home(home)


func _draw_district() -> void:
	# Crop the street plan just inside its frayed paper edge. A private seed
	# keeps every block in place across redraws without touching gameplay RNG.
	var sheet := ChalkIcons.paper_texture(PAPER_SIZE, ChalkIcons.Stock.HEADER)
	draw_texture_rect(sheet, Rect2(Vector2.ZERO, size), false, Color("433f36"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4201
	var block := (size - Vector2(22, 22)) / Vector2(8, 10)
	for j in 10:
		for i in 8:
			var center := Vector2(11, 11) + block * Vector2(i + 0.5, j + 0.5)
			var skew := 0.035 * sin(i + j * 0.5)
			draw_set_transform(center, skew)
			var footprint := block - Vector2(7, 7)
			var extent := Rect2(-footprint * 0.5, footprint)
			draw_rect(extent, Color(ChalkIcons.MUTED, 0.18), false, 1.0, true)
			var columns := rng.randi_range(2, 4)
			var rows := rng.randi_range(2, 3)
			var cell := footprint / Vector2(columns, rows)
			for lot in columns * rows:
				if rng.randf() < 0.22:
					continue
				var origin := extent.position + cell * Vector2(lot % columns, floori(float(lot) / columns))
				draw_rect(Rect2(origin, cell).grow(-rng.randf_range(1.4, 2.5)), Color(ChalkIcons.MUTED, rng.randf_range(0.07, 0.24)))
	draw_set_transform(Vector2.ZERO)

	var river := PackedVector2Array()
	for i in 25:
		var t := float(i) / 24.0
		river.append(size * Vector2(0.022 + 0.95 * t, 0.83 - 0.05 * sin(t * 6.8) - 0.03 * sin(t * 10.4)))
	_draw_street([Vector2(0.04, 0.59), Vector2(0.37, 0.44), Vector2(0.49, 0.37), Vector2(0.96, 0.07)])
	_draw_street([Vector2(0.03, 0.14), Vector2(0.32, 0.27), Vector2(0.66, 0.50), Vector2(0.96, 0.68)])
	for i in [5, 18]:
		var axis := (river[i + 1] - river[i - 1]).normalized().orthogonal()
		_draw_street([(river[i] - axis * 48) / size, river[i] / size, Vector2(river[i].x / size.x, 0.54), Vector2(0.60 if i == 18 else 0.13, 0.05)])
	draw_polyline(river, Color("918876"), 19, true)
	draw_polyline(river, Color("35464e"), 16, true)
	for i in [5, 18]:
		var axis := (river[i + 1] - river[i - 1]).normalized().orthogonal()
		draw_line(river[i] - axis * 16, river[i] + axis * 16, ChalkIcons.INK, 11, true)
		draw_line(river[i] - axis * 16, river[i] + axis * 16, Color("ada18b"), 6, true)

	# Faded folds across the map and a pencil compass in the margin.
	for ratio in [0.33, 0.67]:
		var x: float = size.x * ratio
		draw_line(Vector2(x, 6), Vector2(x, size.y - 6), Color(ChalkIcons.INK, 0.24), 4)
		draw_line(Vector2(x + 2, 6), Vector2(x + 2, size.y - 6), Color(ChalkIcons.PAPER, 0.22), 1)
	var north := Vector2(25, 47)
	draw_arc(north, 13.5, 0.0, TAU, 28, Color(ChalkIcons.PAPER, 0.62), 1.0, true)
	draw_line(north - Vector2(17, 0), north + Vector2(17, 0), ChalkIcons.MUTED, 1.0, true)
	draw_colored_polygon(PackedVector2Array([north + Vector2(0, -18), north + Vector2(5, 2), north + Vector2(-5, 2)]), ChalkIcons.PAPER)
	draw_line(north, north + Vector2(0, 18), ChalkIcons.MUTED, 1.2)
	_write("N", north - Vector2(10, 20), 20, ChalkIcons.PAPER)


func _draw_street(waypoints: Array[Vector2]) -> void:
	var path := PackedVector2Array()
	for point in waypoints:
		path.append(point * size)
	draw_polyline(path, Color("38352f"), 8, true)
	draw_polyline(path, Color(ChalkIcons.MUTED, 0.38), 4.0, true)
	draw_polyline(path, Color("443e34"), 2.2, true)


func _draw_route(start: Vector2, end: Vector2) -> void:
	var delta := end - start
	var elbow := start + delta * 0.5 + delta.orthogonal() * 0.11
	var path := PackedVector2Array([start, elbow, end])
	draw_polyline(path, Color(ChalkIcons.INK, 0.85), 5, true)
	draw_polyline(path, ChalkIcons.ACCENT, 2.6, true)
	draw_polyline(PackedVector2Array([start, elbow + Vector2(3, 2), end]), Color(ChalkIcons.ACCENT, 0.65), 1.0, true)


func _caption(pin: Dictionary) -> String:
	var chars := String(pin.name).length()
	var full_width := chars * get_theme_font_size("font_size", "Caption") + 12.0
	return pin.name if full_width <= size.x * 0.233 else pin.short


func _tag_rect(pin: Dictionary) -> Rect2:
	var center: Vector2 = pin.norm_pos * size
	var width := _caption(pin).length() * get_theme_font_size("font_size", "Caption") + 12.0
	return Rect2(roundf(center.x - width * 0.5), maxf(5, roundf(center.y - 48)), width, 25)


func _draw_pin(pin: Dictionary) -> void:
	var center: Vector2 = pin.norm_pos * size
	var tier := clampi(pin.danger_tier, 0, RISK_COLORS.size() - 1)
	var active: bool = pin.id == _selected_id
	var highlighted: bool = active or pin.id == _hover_id
	var risk: Color = RISK_COLORS[tier]
	draw_circle(center, 16, ChalkIcons.INK)
	draw_arc(center, 15, 0, TAU, 32, risk, 1.7, true)
	ChalkIcons.draw_icon(self, pin.icon, center, 10.5, ChalkIcons.PAPER)
	if highlighted:
		draw_arc(center + Vector2(0.5, -1), 19, -0.6, TAU, 32, ChalkIcons.ACCENT, 2.0, true)
		draw_arc(center + Vector2(-1.5, 0.5), 20, 0.5, 5.0, 32, Color(ChalkIcons.ACCENT, 0.75), 1.0, true)
	var tag := _tag_rect(pin)
	var paper := ChalkIcons.ACCENT if highlighted else ChalkIcons.INK
	draw_texture(ChalkIcons.paper_texture(tag.size, ChalkIcons.Stock.INK), tag.position, paper)
	_write(_caption(pin), tag.position + Vector2(0, 18), tag.size.x, ChalkIcons.INK if highlighted else ChalkIcons.PAPER)


func _draw_home(center: Vector2) -> void:
	draw_circle(center, 15, ChalkIcons.PAPER)
	draw_line(center + Vector2(-8, 0), center + Vector2(0, -8), ChalkIcons.INK, 2.2, true)
	draw_line(center + Vector2(0, -8), center + Vector2(8, 0), ChalkIcons.INK, 2.2, true)
	draw_rect(Rect2(center + Vector2(-5, -1), Vector2(10, 7)), ChalkIcons.INK)
	draw_rect(Rect2(center + Vector2(-1, 2), Vector2(3, 5)), ChalkIcons.PAPER)
	var tag := center + Vector2(-36, 19)
	draw_texture(ChalkIcons.paper_texture(Vector2(72, 27), ChalkIcons.Stock.HEADER), tag, ChalkIcons.PAPER)
	_write("家属院", tag + Vector2(0, 18), 70, ChalkIcons.INK)


func _write(text: String, position_on_map: Vector2, width: float, ink: Color) -> void:
	draw_string(get_theme_font("font", "Headline"), position_on_map.round(), text,
		HORIZONTAL_ALIGNMENT_CENTER, width, get_theme_font_size("font_size", "Caption"), ink)
