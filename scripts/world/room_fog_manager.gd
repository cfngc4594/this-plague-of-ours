class_name RoomFogManager
extends Node3D

## Room-level Fog of War & Door-Peeking visibility controller for Night Scavenging.
## - Divides each night location into discrete room bays + exterior yards.
## - Current room + rooms connected via open archways or currently OPEN doors are VISIBLE (clear).
## - Peeking through a closed door temporarily reveals the adjacent room (and records it as explored).
## - Previously explored rooms that are now out of sight stay dimmed (EXPLORED_DIM) for silhouette memory.
## - Unexplored rooms stay masked behind an opaque charcoal curtain (UNEXPLORED), hiding internal bubbles.

enum RoomVis {
	UNEXPLORED = 0,
	EXPLORED_DIM = 1,
	VISIBLE = 2,
}

const ALPHA_UNEXPLORED: float = 1.0
const ALPHA_EXPLORED_DIM: float = 0.56
const ALPHA_VISIBLE: float = 0.0

## room_id -> {id, floor, x_min, x_max, is_exterior}
var _rooms: Dictionary = {}
## room_id -> Array[{"neighbor": String, "door_id": StringName}]
var _adjacency: Dictionary = {}
## room_id -> RoomVis
var _vis_state: Dictionary = {}
## room_id -> bool
var _explored: Dictionary = {}
## room_id -> StandardMaterial3D (per-room fog curtain material under Visual)
var _curtain_mats: Dictionary = {}
var _curtain_meshes: Dictionary = {}
## Vertical connectors used so mid-stair / mid-ladder transitions never blink black
var _vertical_links: Array[Dictionary] = []

var _current_room_id: String = ""
var _peek_room_id: String = ""
var _scavenger: Node3D = null


func explored_rooms() -> Array[String]:
	var rooms: Array[String] = []
	for id in _explored:
		if _explored[id]:
			rooms.append(id)
	return rooms


func setup(loc: Dictionary, scavenger: Node3D, explored: Array = []) -> void:
	name = "RoomFogManager"
	_scavenger = scavenger
	_rooms.clear()
	_adjacency.clear()
	_vis_state.clear()
	_explored.clear()
	_curtain_mats.clear()
	_curtain_meshes.clear()
	_vertical_links.clear()
	_current_room_id = ""
	_peek_room_id = ""

	var floor_levels: Array = loc.get("floor_levels", [0.0, 3.2])

	# 1. Register exterior zones on Floor 0
	for ext in loc.get("exterior_zones", []):
		var rid: String = String(ext["id"])
		_rooms[rid] = {
			"id": rid,
			"floor": 0,
			"x_min": float(ext["x_min"]),
			"x_max": float(ext["x_max"]),
			"is_exterior": true,
		}
		_adjacency[rid] = []
		_vis_state[rid] = RoomVis.EXPLORED_DIM
		_explored[rid] = true # Exterior streets are always partially known

	# 2. Register all interior room bays and create lightweight unshaded fog curtains
	var fog_visual: Node3D = $Visual

	for bay in loc.get("room_bays", []):
		var rid: String = String(bay["id"])
		var f: int = int(bay["floor"])
		var x0: float = float(bay["x_min"])
		var x1: float = float(bay["x_max"])
		_rooms[rid] = {
			"id": rid,
			"floor": f,
			"x_min": x0,
			"x_max": x1,
			"is_exterior": false,
		}
		_adjacency[rid] = []
		_vis_state[rid] = RoomVis.UNEXPLORED
		_explored[rid] = false

		var fy: float = float(floor_levels[f])
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# Keep unseen interiors fully masked, with a dry wash just visible
		# against the solid black cuts. The RGB texture does not affect alpha.
		mat.albedo_texture = preload("res://assets/textures/grunge_plaster.png")
		mat.albedo_color = Color(0.055, 0.078, 0.072, ALPHA_UNEXPLORED)
		mat.uv1_scale = Vector3(1.84, 1.0, 1.0)
		mat.uv1_offset = Vector3(float(rid.hash() % 27) / 27.0, 0.0, 0.0)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.render_priority = 6

		var mi := MeshInstance3D.new()
		mi.name = "FogCurtain_%s" % rid
		var quad := BoxMesh.new()
		quad.size = Vector3((x1 - x0) - 0.04, ShelterConstants.FLOOR_HEIGHT - 0.02, 0.04)
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3((x0 + x1) * 0.5, fy + ShelterConstants.FLOOR_HEIGHT * 0.5, ShelterConstants.ROOM_Z_FRONT - 0.06)
		fog_visual.add_child(mi)

		_curtain_mats[rid] = mat
		_curtain_meshes[rid] = mi

	# 3. Build same-floor room adjacency graph linked via partition doors (or open passages)
	var doors_by_floor: Dictionary = {}
	for p in loc.get("partition_walls", []):
		if not p.get("has_door", false):
			continue
		var f: int = int(p["floor"])
		if not doors_by_floor.has(f):
			doors_by_floor[f] = []
		(doors_by_floor[f] as Array).append({"x": float(p["x"]), "door_id": StringName(p["door_id"])})

	var room_ids: Array = _rooms.keys()
	for i in range(room_ids.size()):
		var ra: Dictionary = _rooms[room_ids[i]]
		for j in range(i + 1, room_ids.size()):
			var rb: Dictionary = _rooms[room_ids[j]]
			if int(ra["floor"]) != int(rb["floor"]):
				continue
			var boundary_x: float = INF
			if absf(float(ra["x_max"]) - float(rb["x_min"])) < 0.08:
				boundary_x = float(ra["x_max"])
			elif absf(float(rb["x_max"]) - float(ra["x_min"])) < 0.08:
				boundary_x = float(rb["x_max"])
			if boundary_x == INF:
				continue

			var linked_door: StringName = &""
			var f: int = int(ra["floor"])
			if doors_by_floor.has(f):
				for dinfo in doors_by_floor[f]:
					if absf(float(dinfo["x"]) - boundary_x) < 0.12:
						linked_door = dinfo["door_id"]
						break

			(_adjacency[ra["id"]] as Array).append({"neighbor": rb["id"], "door_id": linked_door})
			(_adjacency[rb["id"]] as Array).append({"neighbor": ra["id"], "door_id": linked_door})

	# 4. Record stair/ladder vertical links for seamless mid-climb room lighting
	for st in loc.get("stairs", []):
		var f0: int = int(st["from_floor"])
		var f1: int = int(st["to_floor"])
		var r0: String = find_room_at(float(st["x_bottom"]), f0)
		var r1: String = find_room_at(float(st["x_top"]), f1)
		_vertical_links.append({
			"y0": float(floor_levels[f0]), "y1": float(floor_levels[f1]),
			"x_min": minf(float(st["x_bottom"]), float(st["x_top"])) - 0.5,
			"x_max": maxf(float(st["x_bottom"]), float(st["x_top"])) + 0.5,
			"room_a": r0, "room_b": r1,
		})
	for ld in loc.get("ladders", []):
		var f0: int = int(ld["from_floor"])
		var f1: int = int(ld["to_floor"])
		var lx: float = float(ld["x"])
		var r0: String = find_room_at(lx, f0)
		var r1: String = find_room_at(lx, f1)
		_vertical_links.append({
			"y0": float(floor_levels[f0]), "y1": float(floor_levels[f1]),
			"x_min": lx - 0.6, "x_max": lx + 0.6,
			"room_a": r0, "room_b": r1,
		})

	GameState.door_state_changed.connect(_on_door_changed)
	GameState.door_unlocked.connect(_on_door_unlocked)
	GameState.peek_state_changed.connect(_on_peek_state_changed)

	for id in explored:
		if _rooms.has(id):
			_explored[id] = true
	recompute_visibility()
	snap_fog_visuals()


func _exit_tree() -> void:
	if GameState.door_state_changed.is_connected(_on_door_changed):
		GameState.door_state_changed.disconnect(_on_door_changed)
	if GameState.door_unlocked.is_connected(_on_door_unlocked):
		GameState.door_unlocked.disconnect(_on_door_unlocked)
	if GameState.peek_state_changed.is_connected(_on_peek_state_changed):
		GameState.peek_state_changed.disconnect(_on_peek_state_changed)


func find_room_at(world_x: float, floor_idx: int) -> String:
	for rid in _rooms.keys():
		var r: Dictionary = _rooms[rid]
		if int(r["floor"]) == floor_idx and world_x >= float(r["x_min"]) - 0.02 and world_x <= float(r["x_max"]) + 0.02:
			return rid
	# Fallback to nearest room on that floor
	var best_id: String = ""
	var best_dist: float = INF
	for rid in _rooms.keys():
		var r: Dictionary = _rooms[rid]
		if int(r["floor"]) != floor_idx:
			continue
		var mid: float = (float(r["x_min"]) + float(r["x_max"])) * 0.5
		var d: float = absf(world_x - mid)
		if d < best_dist:
			best_dist = d
			best_id = rid
	return best_id


func find_rooms_on_sides_of_wall(wall_x: float, floor_idx: int) -> Array[String]:
	var left_id: String = find_room_at(wall_x - 0.5, floor_idx)
	var right_id: String = find_room_at(wall_x + 0.5, floor_idx)
	return [left_id, right_id]


func get_current_room_id() -> String:
	return _current_room_id


func get_peek_room_id() -> String:
	return _peek_room_id


func get_room_visibility(room_id: String) -> RoomVis:
	return _vis_state.get(room_id, RoomVis.UNEXPLORED)


func is_room_visible(room_id: String) -> bool:
	return get_room_visibility(room_id) == RoomVis.VISIBLE


func is_room_explored(room_id: String) -> bool:
	return bool(_explored.get(room_id, false))


## Returns true if a world point (e.g. NPC or noise origin) is inside a currently VISIBLE room.
func is_world_point_visible(world_pos: Vector3) -> bool:
	var floor_idx: int = _nearest_floor_index(world_pos.y)
	var rid: String = find_room_at(world_pos.x, floor_idx)
	if rid.is_empty():
		return false
	return is_room_visible(rid)


## Returns true if `room_a` and `room_b` on the same floor are connected through open doors / archways
## (used by NPC sightline checks so closed doors cleanly block enemy vision!).
func are_rooms_connected_open(room_a: String, room_b: String) -> bool:
	if room_a.is_empty() or room_b.is_empty():
		return false
	if room_a == room_b:
		return true
	if not _rooms.has(room_a) or not _rooms.has(room_b):
		return false
	if int(_rooms[room_a]["floor"]) != int(_rooms[room_b]["floor"]):
		return false

	var visited: Dictionary = {room_a: true}
	var queue: Array[String] = [room_a]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for edge in _adjacency.get(cur, []):
			var nb: String = String(edge["neighbor"])
			if visited.has(nb):
				continue
			var did: StringName = edge["door_id"]
			var passable: bool = true
			if did != &"":
				var dnode: Node = GameState.get_interactable(did)
				if dnode is InteriorDoor:
					passable = (dnode as InteriorDoor).is_open
				else:
					passable = false
			if passable:
				if nb == room_b:
					return true
				visited[nb] = true
				queue.append(nb)
	return false


func _nearest_floor_index(y: float) -> int:
	var best_f: int = 0
	var best_dy: float = INF
	for i in range(GameState.active_floor_levels.size()):
		var dy: float = absf(y - GameState.active_floor_levels[i])
		if dy < best_dy:
			best_dy = dy
			best_f = i
	return best_f


func set_peek_room(room_id: String) -> void:
	if _peek_room_id == room_id:
		return
	_peek_room_id = room_id
	recompute_visibility()


func clear_peek_room() -> void:
	if _peek_room_id.is_empty():
		return
	_peek_room_id = ""
	recompute_visibility()


## Determines whether an interactable's world bubble should be shown under current Fog of War.
func is_interactable_visible(inter: InteractableBase) -> bool:
	if not is_instance_valid(inter) or inter.is_destroyed:
		return false
	if inter is ExitZone:
		return true
	if inter.is_working():
		return true
	if inter is InteriorDoor:
		var door := inter as InteriorDoor
		return is_room_visible(door.left_room_id) or is_room_visible(door.right_room_id)
	if inter.room_id.is_empty():
		return true
	return is_room_visible(inter.room_id)


func recompute_visibility() -> void:
	if not is_instance_valid(_scavenger):
		return
	var pos: Vector3 = _scavenger.global_position
	var seed_rooms: Array[String] = []

	# Check if mid-stair / mid-ladder between two floors
	var on_floor_idx: int = -1
	for i in range(GameState.active_floor_levels.size()):
		if absf(pos.y - GameState.active_floor_levels[i]) < 0.12:
			on_floor_idx = i
			break

	if on_floor_idx >= 0:
		var cur: String = find_room_at(pos.x, on_floor_idx)
		_current_room_id = cur
		if not cur.is_empty():
			seed_rooms.append(cur)
	else:
		# Mid-climb: illuminate both connected landing rooms smoothly
		for vl in _vertical_links:
			if pos.y >= float(vl["y0"]) - 0.1 and pos.y <= float(vl["y1"]) + 0.1 and pos.x >= float(vl["x_min"]) and pos.x <= float(vl["x_max"]):
				if not String(vl["room_a"]).is_empty():
					seed_rooms.append(String(vl["room_a"]))
				if not String(vl["room_b"]).is_empty():
					seed_rooms.append(String(vl["room_b"]))
		if seed_rooms.is_empty():
			var nearest_f: int = 0
			var best_dy: float = INF
			for i in range(GameState.active_floor_levels.size()):
				var dy: float = absf(pos.y - GameState.active_floor_levels[i])
				if dy < best_dy:
					best_dy = dy
					nearest_f = i
			var fallback: String = find_room_at(pos.x, nearest_f)
			if not fallback.is_empty():
				seed_rooms.append(fallback)
		if not seed_rooms.is_empty():
			_current_room_id = seed_rooms[0]

	# BFS through open doorways & open archways on the same floor
	var visible_set: Dictionary = {}
	var queue: Array[String] = []
	for sr in seed_rooms:
		if not visible_set.has(sr):
			visible_set[sr] = true
			queue.append(sr)

	while not queue.is_empty():
		var rid: String = queue.pop_front()
		var edges: Array = _adjacency.get(rid, [])
		for edge in edges:
			var nb: String = String(edge["neighbor"])
			if visible_set.has(nb):
				continue
			var did: StringName = edge["door_id"]
			var passable: bool = true
			if did != &"":
				var dnode: Node = GameState.get_interactable(did)
				if dnode is InteriorDoor:
					passable = (dnode as InteriorDoor).is_open
				else:
					passable = false
			if passable:
				visible_set[nb] = true
				queue.append(nb)

	# Temporary peek reveal: exposes the room directly behind the peeked door!
	if not _peek_room_id.is_empty() and _rooms.has(_peek_room_id):
		visible_set[_peek_room_id] = true

	var changed: bool = false
	for rid in _rooms.keys():
		var next_vis: RoomVis
		if visible_set.has(rid):
			next_vis = RoomVis.VISIBLE
			_explored[rid] = true
		elif bool(_explored.get(rid, false)):
			next_vis = RoomVis.EXPLORED_DIM
		else:
			next_vis = RoomVis.UNEXPLORED
		if _vis_state.get(rid, RoomVis.UNEXPLORED) != next_vis:
			_vis_state[rid] = next_vis
			changed = true

	if changed:
		GameState.room_visibility_changed.emit()


func snap_fog_visuals() -> void:
	for rid in _curtain_mats.keys():
		var mat: StandardMaterial3D = _curtain_mats[rid]
		var target_a: float = _get_target_alpha(rid)
		var col: Color = mat.albedo_color
		col.a = target_a
		mat.albedo_color = col
		var mi: MeshInstance3D = _curtain_meshes[rid]
		if is_instance_valid(mi):
			mi.visible = target_a > 0.01


func _get_target_alpha(rid: String) -> float:
	match get_room_visibility(rid):
		RoomVis.VISIBLE:
			return ALPHA_VISIBLE
		RoomVis.EXPLORED_DIM:
			return ALPHA_EXPLORED_DIM
		_:
			return ALPHA_UNEXPLORED


func _on_door_changed(_door_id: StringName, _is_open: bool) -> void:
	recompute_visibility()


func _on_door_unlocked(_door_id: StringName) -> void:
	recompute_visibility()


func _on_peek_state_changed(_door_id: StringName, room_id: String, active: bool) -> void:
	if active:
		set_peek_room(room_id)
	else:
		clear_peek_room()


func _process(delta: float) -> void:
	recompute_visibility()
	var t: float = clampf(delta * 10.0, 0.0, 1.0)
	for rid in _curtain_mats.keys():
		var mat: StandardMaterial3D = _curtain_mats[rid]
		var target_a: float = _get_target_alpha(rid)
		var cur_a: float = mat.albedo_color.a
		if absf(cur_a - target_a) > 0.004:
			var next_a: float = lerpf(cur_a, target_a, t)
			var col: Color = mat.albedo_color
			col.a = next_a
			mat.albedo_color = col
		var mi: MeshInstance3D = _curtain_meshes[rid]
		if is_instance_valid(mi):
			mi.visible = mat.albedo_color.a > 0.01
