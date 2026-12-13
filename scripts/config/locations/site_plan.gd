@tool
extends RefCounted

## A night location has one source of truth for wall spans, doors, floor
## openings and nav links. Dimensions here are in metres. Each author chooses
## all coordinates, contents and connections, including alternative routes.
const LIGHTS := {
	&"amber": Color("ffd6a5"), &"cold": Color("b2cef3"), &"tube": Color("bbebdb"),
	&"red": Color("ff9564"), &"off": Color("809999"),
}
var data: Dictionary
var _prefix: String
var _edge: float
var _left: Array[float] = []
var _bay_count: Array[int] = []


func _init(info: Dictionary, prefix: String, half_width: float, floors: int, from_east := false) -> void:
	_prefix = prefix
	_edge = half_width
	var outer := _edge + 3.4
	var start := -1.0 if from_east else 1.0
	data = info.duplicate(true)
	data.merge({
		"house_x_min": -_edge, "house_x_max": _edge,
		"exterior_x_min": -outer, "exterior_x_max": outer,
		"spawn_floor": 0, "spawn_facing": start, "spawn_x": -start * (_edge + 1.45),
		"camera_bounds": {
			"min_x": -outer - 0.6, "max_x": outer + 0.6,
			"min_y": 1.05, "max_y": 3.2 * floors,
			"overview_z": maxf(23.0, maxf(2.0 * outer, 9.3 * floors)),
		},
		"exterior_zones": [
			{"id": "ext_left", "name": "西侧街口", "x_min": -outer, "x_max": -_edge,
				"exit_id": prefix + "_exit_w", "exit_x": -outer + 0.6, "lamp_x": -outer + 1.05},
			{"id": "ext_right", "name": "东侧街口", "x_min": _edge, "x_max": outer,
				"exit_id": prefix + "_exit_e", "exit_x": outer - 0.6, "lamp_x": outer - 1.05},
		],
		"floor_levels": [], "floor_x_bounds": [], "room_bays": [], "stairs": [], "ladders": [],
		"partition_walls": [], "open_archways": [], "props": [], "npcs": [], "fixtures": [], "signs": [],
	})
	for i in floors:
		_left.append(-_edge)
		_bay_count.append(0)
		data.floor_levels.append(3.2 * i)
		var limit := outer - 0.42 if i == 0 else _edge - 0.46
		data.floor_x_bounds.append(Vector2(-limit, limit))


## Append one room from west to east. "link" describes its western edge.
func room(level: int, end: float, title: String, link := &"arch", light := &"tube", window := INF) -> void:
	var start := _left[level]
	var idx := _bay_count[level]
	var uid := "%s_%d_%d" % [_prefix, level, idx]
	var cool := light in [&"cold", &"tube", &"off"]
	if idx > 0:
		if link == &"arch":
			data.open_archways.append({"id": uid + "_arch", "floor": level, "x": start})
		else:
			data.partition_walls.append({
				"id": uid + "_wall", "floor": level, "x": start, "has_door": true,
				"door_id": uid + "_door", "door_label": title + "门",
				"starts_open": link == &"open", "starts_locked": link == &"locked",
			})
	data.room_bays.append({
		"id": uid, "name": title, "floor": level, "x_min": start, "x_max": end,
		"wall_color": Color("535858") if cool else Color("5d5449"),
		"floor_color": Color("383938") if cool else Color("433c33"),
		"has_light": light != &"off", "light_color": LIGHTS[light],
		"light_pos": Vector3((start + end) * 0.5, level * 3.2 + 2.75, -0.39),
		"light_energy": 1.54 if cool else 1.61, "light_range": clampf(end - start + 1.8, 5.4, 8.4),
		"has_window": is_finite(window), "window_x": window if is_finite(window) else 0.0,
	})
	_bay_count[level] += 1
	_left[level] = end


func _opening(level: int, cut: String, left: float, right: float) -> void:
	for bay in data.room_bays:
		if bay.floor == level and bay.x_min <= left and bay.x_max >= right:
			assert(not bay.has("ladder_cutout") and not bay.has("stair_cutout"), "Separate bays for separate openings")
			bay[cut] = Vector2(left, right)
			return
	push_error("%s is missing a landing on floor %d" % [data.id, level])


func stairs(level: int, bottom: float, top: float) -> void:
	_opening(level + 1, "stair_cutout", minf(bottom, top), maxf(bottom, top))
	data.stairs.append({"from_floor": level, "to_floor": level + 1, "x_bottom": bottom, "x_top": top})


func ladder(level: int, x: float) -> void:
	_opening(level + 1, "ladder_cutout", x - 0.52, x + 0.52)
	data.ladders.append({"from_floor": level, "to_floor": level + 1, "x": x})


func locker(key: String, label: String, level: int, x: float, contents: Dictionary, locked := false, model := "") -> void:
	data.props.append({"id": _prefix + "_" + key, "type": "cabinet", "label": label,
		"floor": level, "x": x, "z": -1.43, "starts_locked": locked, "loot": contents, "model": model})


func pile(key: String, label: String, level: int, x: float, contents: Dictionary) -> void:
	data.props.append({"id": _prefix + "_" + key, "type": "rubble", "label": label,
		"floor": level, "x": x, "z": -0.86, "loot": contents})


func alcove(key: String, label: String, level: int, x: float) -> void:
	data.props.append({"id": _prefix + "_" + key, "type": "hiding_alcove", "label": label,
		"floor": level, "x": x, "z": -1.65})


func resident(key: String, label: String, level: int, route: Array, color: Color, faction := &"cautious") -> void:
	var path := []
	for x in route:
		path.append({"x": float(x), "floor": level, "wait": 1.9})
	data.npcs.append({"id": _prefix + "_" + key, "name": label, "faction": faction, "floor": level,
		"x": float(route[0]), "facing": -1.0 if route[0] > 0 else 1.0, "coat_color": color,
		"accent_color": color.lightened(0.21), "patrol_points": path, "loot": {"water": 1, "bread": 1}})


func fixture(asset: String, level: int, x: float, z := -1.38, yaw := 0.0) -> void:
	data.fixtures.append({"asset": asset, "pos": Vector3(x, level * 3.2, z), "yaw": yaw})


func signboard(text: String, level: int, x: float, color := Color("235d64")) -> void:
	var width := text.length() * 0.286 + 0.27
	data.signs.append({"text": text, "width": width, "pos": Vector3(x, level * 3.2 + 2.25, -1.89), "color": color})
	# Put the drop light to one side. A bulb hung in front of a notice washes
	# out a different character each time the camera follows the scavenger.
	for bay in data.room_bays:
		if bay.floor != level or x < bay.x_min or x >= bay.x_max:
			continue
		var left := float(bay.x_min) + 0.64
		var right := float(bay.x_max) - 0.64
		var centre := (left + right) * 0.5
		var gap := width * 0.5 + 0.85
		var candidate := minf(x - gap, centre) if centre < x else maxf(x + gap, centre)
		bay.light_pos.x = clampf(candidate, left, right)
		bay.fixed_light = true
		break


func west_yard(edge: float, exit_name: String) -> void:
	data.exterior_x_min = edge
	data.floor_x_bounds[0] = Vector2(edge + 0.44, data.floor_x_bounds[0].y)
	data.camera_bounds.min_x = edge - 0.65
	data.camera_bounds.overview_z = 31.0
	var west: Dictionary = data.exterior_zones[0]
	west.x_min = edge
	west.exit_x = edge + 0.61
	west.lamp_x = edge + 1.47
	west.name = exit_name


func finish() -> Dictionary:
	for edge in _left:
		assert(is_equal_approx(edge, _edge), "Every floor must span the building")
	return data
