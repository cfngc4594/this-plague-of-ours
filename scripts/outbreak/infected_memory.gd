class_name InfectedMemory
extends RefCounted

## The search policy knows room centres and recent observations. It never
## receives a survivor reference or a list of occupied rooms.
enum Lead { NONE, SOUND, CALL, SIGHT }

const SIGHT_HOLD := 1.15
const LEAD_LIFETIME := 18.0

var lead := Lead.NONE
var point := Vector3.ZERO
var age := 0.0
var strength := 0.0
var _last_sight := Vector3.ZERO
var _sight_age := LEAD_LIFETIME

# In a short daylight visit, inspect a landing on each floor before
# revisiting a storey. Night residents have time to cover every room.
var check_landings := false
var room := ""
var checked: Array[String] = []
var rooms: Dictionary[String, Vector3] = {}


func map_rooms(bays: Array, graph: NavGraph) -> void:
	rooms.clear()
	for bay in bays:
		var x := (float(bay.x_min) + float(bay.x_max)) * 0.5
		rooms[String(bay.id)] = graph.resume_point(x, graph.floor_levels[int(bay.floor)])


func tick(seconds: float) -> void:
	_sight_age = minf(LEAD_LIFETIME, _sight_age + seconds)
	if lead == Lead.NONE:
		return
	age += seconds
	if age >= LEAD_LIFETIME:
		forget_lead()


func see(where: Vector3) -> void:
	_sight_age = LEAD_LIFETIME
	_observe(Lead.SIGHT, where, 1.1)


## The game uses the side view's X/Y plane. Props recessed into the back
## wall must sound exactly like the survivor standing in front of them.
func listen(here: Vector3, source: Vector3, radius: float, intensity: float,
		closed_doors: int, call := false) -> bool:
	if radius <= 0.0 or intensity <= 0.0 or (lead == Lead.SIGHT and age < SIGHT_HOLD):
		return false
	var offset := Vector2(here.x - source.x, (here.y - source.y) * 1.35)
	var distance := offset.length() + 1.35 * closed_doors
	if distance > radius:
		return false
	var weight := intensity * (1.0 - 0.65 * distance / radius)
	if call:
		weight = maxf(weight, 0.86)
	# Repeated footsteps can move an existing lead. A remote scuff cannot
	# instantly erase a sighting, a cry, or a louder crash in another room.
	var threshold := strength * maxf(0.0, 1.0 - age / 4.0)
	var planar := Vector3(source.x, source.y, ShelterConstants.PLAY_Z)
	if planar.distance_squared_to(point) < 1.0:
		threshold *= 0.68
	if lead != Lead.NONE and weight + 0.02 < threshold:
		return false
	# A diversion buys time. Repeated rings cannot refresh an old sighting.
	if lead == Lead.SIGHT and planar.distance_squared_to(point) > 1.0:
		_last_sight = point
		_sight_age = age
	_observe(Lead.CALL if call else Lead.SOUND, source, weight)
	return true


func _observe(kind: Lead, where: Vector3, weight: float) -> void:
	lead = kind
	point = Vector3(where.x, where.y, ShelterConstants.PLAY_Z)
	age = 0.0
	strength = weight
	room = ""


func revisit_sighting() -> bool:
	if lead != Lead.NONE or _sight_age >= LEAD_LIFETIME:
		return false
	_observe(Lead.SIGHT, _last_sight, 1.1)
	age = _sight_age
	_sight_age = LEAD_LIFETIME
	return true


func forget_lead(after_inspection := false) -> void:
	if not after_inspection or point.distance_squared_to(_last_sight) < 1.0:
		_sight_age = LEAD_LIFETIME
	lead = Lead.NONE
	age = 0.0
	strength = 0.0


func finish_room(at := Vector3.INF) -> void:
	# Inspecting a sound near a room centre also covers the regular stop.
	# It is the actual arrival, not hearing a distant sound, that counts.
	if room.is_empty() and lead != Lead.NONE and at.is_finite():
		var nearest := 1.15
		for id in rooms:
			var distance := rooms[id].distance_to(at)
			if distance < nearest:
				room = id
				nearest = distance
	if not room.is_empty() and not checked.has(room):
		checked.append(room)
	room = ""


func inspected_storeys(graph: NavGraph) -> Dictionary:
	var seen := {}
	for id in checked:
		seen[graph.snap_y_to_floor(rooms[id].y)] = true
	return seen


## Choose by actual walking distance, including stairs. Spread a pair
## over different rooms, and leave the last room until later on a new lap.
func choose_room(here: Vector3, graph: NavGraph, claimed: Array[String]) -> bool:
	if rooms.is_empty():
		return false
	if checked.size() >= rooms.size():
		var last := checked.back() as String
		checked.clear()
		if rooms.size() > 1:
			checked.append(last)
	room = ""
	var best := INF
	var storeys := inspected_storeys(graph) if check_landings else {}
	for id in rooms:
		if checked.has(id):
			continue
		var path := graph.find_path(here, rooms[id])
		if path.is_empty() and here.distance_to(rooms[id]) > 0.1:
			continue
		var score := graph.get_path_length(path) + (12.0 if claimed.has(id) else 0.0)
		if storeys.has(graph.snap_y_to_floor(rooms[id].y)):
			score += 15.0
		if score < best:
			room = id
			best = score
	if room.is_empty():
		return false
	point = rooms[room]
	return true


func snapshot() -> Dictionary:
	return {
		"lead": int(lead), "x": point.x, "y": point.y, "age": age,
		"strength": strength, "room": room, "checked": checked.duplicate(),
		"sight_x": _last_sight.x, "sight_y": _last_sight.y, "sight_age": _sight_age,
	}


func restore(data: Dictionary) -> void:
	lead = clampi(int(data.get("lead", 0)), Lead.NONE, Lead.SIGHT) as Lead
	point = Vector3(float(data.get("x", 0)), float(data.get("y", 0)), ShelterConstants.PLAY_Z)
	age = maxf(float(data.get("age", 0)), 0.0)
	strength = maxf(float(data.get("strength", 0)), 0.0)
	_last_sight = Vector3(float(data.get("sight_x", 0)), float(data.get("sight_y", 0)), ShelterConstants.PLAY_Z)
	_sight_age = clampf(float(data.get("sight_age", LEAD_LIFETIME)), 0.0, LEAD_LIFETIME)
	room = String(data.get("room", ""))
	if not rooms.has(room):
		room = ""
	checked.clear()
	if data.get("checked") is Array:
		for id in data.checked:
			if id is String and rooms.has(id) and not checked.has(id):
				checked.append(id)
