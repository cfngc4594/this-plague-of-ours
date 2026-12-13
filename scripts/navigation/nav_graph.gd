class_name NavGraph
extends RefCounted

## Waypoint graph & A* pathfinder operating strictly on the Z = 0 cross-section plane.
## Supports:
## - 2-story shelter AND arbitrary 2/3-story night scavenging layouts with exterior yards
## - Horizontal WALK segments, sloped STAIR segments, and vertical LADDER segments
## - Dynamic LOCKED DOOR edge blocking so survivors never walk through locked doors
## - Mid-stair / mid-ladder interruption and turnaround without Y snapping

enum EdgeType {
	WALK = 0,
	STAIR = 1,
	LADDER = 2,
	MANTLE,
	JUMP,
	DROP,
}

class NavNode:
	var id: int
	var pos: Vector3
	var floor_index: int
	var tag: StringName

	func _init(p_id: int, p_pos: Vector3, p_floor: int, p_tag: StringName = &"floor") -> void:
		id = p_id
		pos = Vector3(p_pos.x, p_pos.y, ShelterConstants.PLAY_Z)
		floor_index = p_floor
		tag = p_tag

class NavEdge:
	var from_id: int
	var to_id: int
	var edge_type: EdgeType
	var cost: float
	var door_id: StringName = &""

	func _init(p_from: int, p_to: int, p_type: EdgeType, p_cost: float, p_door_id: StringName = &"") -> void:
		from_id = p_from
		to_id = p_to
		edge_type = p_type
		cost = p_cost
		door_id = p_door_id

class PathSegment:
	var from_pos: Vector3
	var to_pos: Vector3
	var edge_type: EdgeType
	var length: float

	func _init(p_from: Vector3, p_to: Vector3, p_type: EdgeType) -> void:
		from_pos = p_from
		to_pos = p_to
		edge_type = p_type
		length = p_from.distance_to(p_to)


var nodes: Dictionary = {} # int -> NavNode
var adjacency: Dictionary = {} # int -> Array[NavEdge]
var unique_edges: Array[NavEdge] = []
var _next_id: int = 0

## Per-world floor heights & per-floor horizontal walkable limits
var floor_levels: Array[float] = ShelterLayoutConfig.FLOOR_LEVELS.duplicate()
var floor_x_bounds: Array[Vector2] = ShelterLayoutConfig.get_floor_x_bounds()

## Currently locked doors blocking horizontal passage:
## StringName(door_id) -> {"floor": int, "x": float}
var locked_doors: Dictionary = {}
## Raised walkways are still part of the same room for fog, doors and saves.
## Each span is ordered left to right and has stable landing points at its ends.
var _spans: Array = []

## Vertical connector metadata (kept for daytime shelter compatibility)
var stair_bottom_id: int = -1
var stair_top_id: int = -1
var ladder_bottom_id: int = -1
var ladder_top_id: int = -1


func build_default_shelter_graph() -> void:
	clear()
	floor_levels = ShelterLayoutConfig.FLOOR_LEVELS.duplicate()
	floor_x_bounds = ShelterLayoutConfig.get_floor_x_bounds()
	var points := ShelterLayoutConfig.get_navigation_points()
	var connectors := {}
	for floor_index in points.size():
		_add_floor_chain(floor_index, points[floor_index], [], connectors)
	stair_bottom_id = connectors["stair_bottom"]
	stair_top_id = connectors["stair_top"]
	ladder_bottom_id = connectors["ladder_bottom"]
	ladder_top_id = connectors["ladder_top"]
	add_edge(stair_bottom_id, stair_top_id, EdgeType.STAIR, 1.15)
	# Both flights meet at a single landing. A duplicate waypoint here
	# would cause a zero-length step when switching direction.
	add_edge(stair_top_id, connectors["stair_return"], EdgeType.STAIR, 1.15)
	add_edge(ladder_bottom_id, ladder_top_id, EdgeType.LADDER, 1.35)


## Builds a multi-floor graph dynamically from a ScavengeLocationDatabase config,
## inserting explicit doorway edges tagged with `door_id` so locked doors cleanly block pathing.
func build_from_location_config(loc: Dictionary, initial_locked_doors: Dictionary = {}) -> void:
	clear()
	_spans = loc.get("walkway", [])
	floor_levels.clear()
	for lv in loc.get("floor_levels", ShelterLayoutConfig.FLOOR_LEVELS):
		floor_levels.append(float(lv))
	floor_x_bounds.clear()
	for xb in loc.get("floor_x_bounds", []):
		floor_x_bounds.append(xb as Vector2)

	var num_floors: int = floor_levels.size()
	var floor_points: Array[Array] = []
	var floor_doors: Array[Array] = []
	for _f in range(num_floors):
		floor_points.append([])
		floor_doors.append([])

	# Collect endpoints & bay centers per floor
	for f in range(num_floors):
		var xb: Vector2 = floor_x_bounds[f]
		floor_points[f].append({"x": xb.x, "tag": &"floor_end"})
		floor_points[f].append({"x": xb.y, "tag": &"floor_end"})

	for ext in loc.get("exterior_zones", []):
		floor_points[0].append({"x": float(ext["exit_x"]), "tag": &"exit"})

	for bay in loc.get("room_bays", []):
		var f: int = int(bay["floor"])
		var mid_x: float = (float(bay["x_min"]) + float(bay["x_max"])) * 0.5
		floor_points[f].append({"x": mid_x, "tag": &"room_mid"})

	for prop in loc.get("props", []):
		var f: int = int(prop["floor"])
		var xb: Vector2 = floor_x_bounds[f]
		floor_points[f].append({"x": clampf(float(prop["x"]), xb.x, xb.y), "tag": &"poi"})

	# Collect doors: place two straddling nodes at (door_x - 0.32) and (door_x + 0.32)
	for p in loc.get("partition_walls", []):
		if not p.get("has_door", false):
			continue
		var f: int = int(p["floor"])
		var dx: float = float(p["x"])
		var did := StringName(p["door_id"])
		floor_doors[f].append({"x": dx, "door_id": did})
		floor_points[f].append({"x": dx - 0.32, "tag": &"door_l"})
		floor_points[f].append({"x": dx + 0.32, "tag": &"door_r"})

	# Collect vertical connector endpoints
	var stair_defs: Array = loc.get("stairs", [])
	for i in range(stair_defs.size()):
		var st: Dictionary = stair_defs[i]
		floor_points[int(st["from_floor"])].append({"x": float(st["x_bottom"]), "tag": StringName("stair_b_%d" % i)})
		floor_points[int(st["to_floor"])].append({"x": float(st["x_top"]), "tag": StringName("stair_t_%d" % i)})

	var ladder_defs: Array = loc.get("ladders", [])
	for i in range(ladder_defs.size()):
		var ld: Dictionary = ladder_defs[i]
		floor_points[int(ld["from_floor"])].append({"x": float(ld["x"]), "tag": StringName("ladder_b_%d" % i)})
		floor_points[int(ld["to_floor"])].append({"x": float(ld["x"]), "tag": StringName("ladder_t_%d" % i)})

	# Build sorted, deduplicated floor chains
	var tag_to_node_id: Dictionary = {}
	for f in range(num_floors):
		var pts: Array = floor_points[f]
		pts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["x"]) < float(b["x"]))

		var merged_pts: Array[Dictionary] = []
		for pt in pts:
			var px: float = float(pt["x"])
			var tag: StringName = pt["tag"]
			var is_special: bool = String(tag).begins_with("stair_") or String(tag).begins_with("ladder_") or tag == &"door_l" or tag == &"door_r"
			if not merged_pts.is_empty() and absf(px - float(merged_pts[merged_pts.size() - 1]["x"])) < 0.08:
				# Keep special connector/door tags if overlapping
				if is_special:
					var prev_tag: StringName = merged_pts[merged_pts.size() - 1]["tag"]
					if not (String(prev_tag).begins_with("stair_") or String(prev_tag).begins_with("ladder_")):
						merged_pts[merged_pts.size() - 1]["tag"] = tag
				continue
			merged_pts.append(pt)

		_add_floor_chain(f, merged_pts, floor_doors[f], tag_to_node_id)

	# Connect stairs & ladders
	for i in range(stair_defs.size()):
		var b_key: String = "stair_b_%d" % i
		var t_key: String = "stair_t_%d" % i
		if tag_to_node_id.has(b_key) and tag_to_node_id.has(t_key):
			add_edge(int(tag_to_node_id[b_key]), int(tag_to_node_id[t_key]), EdgeType.STAIR, 1.15)
			if i == 0:
				stair_bottom_id = int(tag_to_node_id[b_key])
				stair_top_id = int(tag_to_node_id[t_key])

	for i in range(ladder_defs.size()):
		var b_key: String = "ladder_b_%d" % i
		var t_key: String = "ladder_t_%d" % i
		if tag_to_node_id.has(b_key) and tag_to_node_id.has(t_key):
			add_edge(int(tag_to_node_id[b_key]), int(tag_to_node_id[t_key]), EdgeType.LADDER, 1.35)
			if i == 0:
				ladder_bottom_id = int(tag_to_node_id[b_key])
				ladder_top_id = int(tag_to_node_id[t_key])

	# Apply initial locked doors
	locked_doors = initial_locked_doors.duplicate(true)


func _add_floor_chain(floor_idx: int, points: Array, doors: Array, connectors: Dictionary) -> void:
	var floor_ids: Array[int] = []
	for pt in points:
		var nid: int = add_node(Vector3(float(pt["x"]), floor_levels[floor_idx], 0.0), floor_idx, pt["tag"])
		floor_ids.append(nid)
		var tname: String = String(pt["tag"])
		if tname.begins_with("stair_") or tname.begins_with("ladder_"):
			connectors[tname] = nid

	for i in range(floor_ids.size() - 1):
		var na: NavNode = nodes[floor_ids[i]]
		var nb: NavNode = nodes[floor_ids[i + 1]]
		var crossing_door: StringName = &""
		for dinfo in doors:
			var dx: float = float(dinfo["x"])
			if na.pos.x < dx and nb.pos.x > dx:
				crossing_door = dinfo["door_id"]
				break
		add_edge(floor_ids[i], floor_ids[i + 1], EdgeType.WALK, 1.0, crossing_door)


func set_door_locked(door_id: StringName, locked: bool, floor_idx: int = 0, door_x: float = 0.0) -> void:
	if locked:
		locked_doors[door_id] = {"floor": floor_idx, "x": door_x}
	else:
		locked_doors.erase(door_id)


func is_door_locked(door_id: StringName) -> bool:
	return locked_doors.has(door_id)


func clear() -> void:
	_spans = []
	nodes.clear()
	adjacency.clear()
	unique_edges.clear()
	locked_doors.clear()
	_next_id = 0
	stair_bottom_id = -1
	stair_top_id = -1
	ladder_bottom_id = -1
	ladder_top_id = -1


func add_node(pos: Vector3, floor_index: int, tag: StringName = &"floor") -> int:
	var id: int = _next_id
	_next_id += 1
	nodes[id] = NavNode.new(id, pos, floor_index, tag)
	adjacency[id] = []
	return id


func add_edge(a_id: int, b_id: int, edge_type: EdgeType, weight_mult: float = 1.0, door_id: StringName = &"") -> void:
	var a: NavNode = nodes[a_id]
	var b: NavNode = nodes[b_id]
	var cost: float = a.pos.distance_to(b.pos) * weight_mult
	var e_ab := NavEdge.new(a_id, b_id, edge_type, cost, door_id)
	var e_ba := NavEdge.new(b_id, a_id, edge_type, cost, door_id)
	adjacency[a_id].append(e_ab)
	adjacency[b_id].append(e_ba)
	unique_edges.append(e_ab)


func _has_locked_door_between(floor_idx: int, x0: float, x1: float) -> bool:
	var lo: float = minf(x0, x1)
	var hi: float = maxf(x0, x1)
	for did in locked_doors.keys():
		var info: Dictionary = locked_doors[did]
		if int(info["floor"]) == floor_idx:
			var dx: float = float(info["x"])
			if dx > lo + 0.02 and dx < hi - 0.02:
				return true
	return false


func get_floor_index(y: float) -> int:
	for i in range(floor_levels.size()):
		if absf(y - floor_levels[i]) < 0.08:
			return i
	return -1


func snap_y_to_floor(y: float) -> float:
	if floor_levels.is_empty():
		return 0.0
	var best_y: float = floor_levels[0]
	var best_diff: float = absf(y - best_y)
	for fy in floor_levels:
		var diff: float = absf(y - fy)
		if diff < best_diff:
			best_diff = diff
			best_y = fy
	return best_y


func clamp_x_for_floor(x: float, floor_idx: int) -> float:
	if floor_idx >= 0 and floor_idx < floor_x_bounds.size():
		var xb: Vector2 = floor_x_bounds[floor_idx]
		return clampf(x, xb.x, xb.y)
	return clampf(x, ShelterLayoutConfig.WALKABLE_X_MIN, ShelterLayoutConfig.WALKABLE_X_MAX)


## Computes an ordered list of PathSegments from start_pos to goal_pos.
## Respects per-floor X bounds, multi-floor connectors, mid-stair turnaround, AND locked doors.
func find_path(start_pos: Vector3, goal_pos: Vector3) -> Array[PathSegment]:
	if _spans.is_empty():
		return _find_floor_path(start_pos, goal_pos)
	# Route doors and stairs on the existing graph first. Then subdivide the
	# walk, including direct same-storey paths, at every physical landing.
	var start := start_pos
	if start.x <= _spans.back().b.x:
		start.y = 0.0
	var goal := goal_pos
	if snap_y_to_floor(goal.y) == 0.0:
		goal = walkway_point(goal.x)
	var result: Array[PathSegment] = []
	for path in _find_floor_path(start, goal):
		if path.edge_type != EdgeType.WALK or not is_zero_approx(path.from_pos.y):
			result.append(path)
			continue
		var left := minf(path.from_pos.x, path.to_pos.x)
		var right := maxf(path.from_pos.x, path.to_pos.x)
		var direction := signf(path.to_pos.x - path.from_pos.x)
		var cuts: Array[float] = [path.from_pos.x, path.to_pos.x]
		for span in _spans:
			for x: float in [span.a.x, span.b.x]:
				if x > left and x < right and not cuts.has(x):
					cuts.append(x)
		cuts.sort()
		if direction < 0.0:
			cuts.reverse()
		for i in range(1, cuts.size()):
			var a := walkway_point(cuts[i - 1], false)
			var b := walkway_point(cuts[i], false)
			var type := EdgeType.WALK
			for span in _spans:
				if minf(a.x, b.x) >= span.a.x and maxf(a.x, b.x) <= span.b.x:
					if span.kind == &"gap":
						type = EdgeType.JUMP
					elif span.kind == &"ledge":
						type = EdgeType.MANTLE if b.y > a.y else EdgeType.DROP
			result.append(PathSegment.new(a, b, type))
	return result


## Commands do not survive a restart. A character between floors needs a
## real landing to stand on, including on the raised loading dock.
func resume_point(x: float, y: float) -> Vector3:
	var pos := Vector3(x, y, ShelterConstants.PLAY_Z)
	var edge := _find_containing_vertical_edge(pos)
	if edge:
		var a: Vector3 = nodes[edge.from_id].pos
		var b: Vector3 = nodes[edge.to_id].pos
		return a if pos.distance_squared_to(a) <= pos.distance_squared_to(b) else b
	var floor_y := snap_y_to_floor(y)
	var level := get_floor_index(floor_y)
	var floor_x := clamp_x_for_floor(x, level)
	return walkway_point(floor_x) if level == 0 else Vector3(floor_x, floor_y, ShelterConstants.PLAY_Z)


func walkway_point(x: float, snap_landing := true) -> Vector3:
	for span in _spans:
		var a: Vector2 = span.a
		var b: Vector2 = span.b
		if x >= a.x and x <= b.x:
			var t := inverse_lerp(a.x, b.x, x)
			if snap_landing and span.kind != &"deck":
				t = roundf(t)
			var p := a.lerp(b, t)
			return Vector3(p.x, p.y, 0.0)
	return Vector3(x, 0, 0)


func _find_floor_path(start_pos: Vector3, goal_pos: Vector3) -> Array[PathSegment]:
	var goal_y: float = snap_y_to_floor(goal_pos.y)
	var goal_floor: int = get_floor_index(goal_y)
	if goal_floor < 0:
		return []

	var start_floor: int = get_floor_index(start_pos.y)
	var s_x: float = clamp_x_for_floor(start_pos.x, start_floor if start_floor >= 0 else 0)
	var s_pos := Vector3(s_x, start_pos.y, ShelterConstants.PLAY_Z)
	var g_pos := Vector3(clamp_x_for_floor(goal_pos.x, goal_floor), goal_y, ShelterConstants.PLAY_Z)

	if s_pos.distance_to(g_pos) < 0.04:
		return []

	# Fast path: same floor AND no locked door obstructing direct walk!
	if start_floor >= 0 and start_floor == goal_floor:
		if not _has_locked_door_between(start_floor, s_pos.x, g_pos.x):
			return [PathSegment.new(s_pos, g_pos, EdgeType.WALK)]

	# Temporary virtual nodes for start (-100) and goal (-200)
	const START_ID: int = -100
	const GOAL_ID: int = -200

	var temp_positions: Dictionary = {
		START_ID: s_pos,
		GOAL_ID: g_pos,
	}
	var temp_adj: Dictionary = {
		START_ID: [],
		GOAL_ID: [],
	}
	var incoming_to_goal: Dictionary = {} # node_id -> NavEdge

	# Connect START_ID to the graph
	var start_connector_edge: NavEdge = _find_containing_vertical_edge(s_pos)
	if start_connector_edge != null:
		var a_pos: Vector3 = nodes[start_connector_edge.from_id].pos
		var b_pos: Vector3 = nodes[start_connector_edge.to_id].pos
		var mult: float = 1.15 if start_connector_edge.edge_type == EdgeType.STAIR else 1.35
		temp_adj[START_ID].append(NavEdge.new(START_ID, start_connector_edge.from_id, start_connector_edge.edge_type, s_pos.distance_to(a_pos) * mult))
		temp_adj[START_ID].append(NavEdge.new(START_ID, start_connector_edge.to_id, start_connector_edge.edge_type, s_pos.distance_to(b_pos) * mult))
	else:
		var floor_y: float = snap_y_to_floor(s_pos.y)
		var sf: int = get_floor_index(floor_y)
		s_pos.y = floor_y
		s_pos.x = clamp_x_for_floor(s_pos.x, sf)
		temp_positions[START_ID] = s_pos
		var neighbors: Array[int] = _find_bracketing_floor_nodes(s_pos.x, sf)
		for nid in neighbors:
			if not _has_locked_door_between(sf, s_pos.x, nodes[nid].pos.x):
				var dist: float = s_pos.distance_to(nodes[nid].pos)
				temp_adj[START_ID].append(NavEdge.new(START_ID, nid, EdgeType.WALK, dist))

	# Connect GOAL_ID from its bracketing floor nodes (respecting locked doors!)
	var goal_neighbors: Array[int] = _find_bracketing_floor_nodes(g_pos.x, goal_floor)
	for nid in goal_neighbors:
		if not _has_locked_door_between(goal_floor, nodes[nid].pos.x, g_pos.x):
			var dist: float = nodes[nid].pos.distance_to(g_pos)
			incoming_to_goal[nid] = NavEdge.new(nid, GOAL_ID, EdgeType.WALK, dist)

	# Standard A* search
	var open_set: Array[int] = [START_ID]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {START_ID: 0.0}
	var f_score: Dictionary = {START_ID: s_pos.distance_to(g_pos)}
	var closed: Dictionary = {}

	while not open_set.is_empty():
		var best_idx: int = 0
		var best_id: int = open_set[0]
		var best_f: float = f_score.get(best_id, INF)
		for i in range(1, open_set.size()):
			var cand_id: int = open_set[i]
			var cand_f: float = f_score.get(cand_id, INF)
			if cand_f < best_f:
				best_f = cand_f
				best_id = cand_id
				best_idx = i

		if best_id == GOAL_ID:
			return _reconstruct_segments(came_from, temp_positions, START_ID, GOAL_ID)

		open_set.remove_at(best_idx)
		closed[best_id] = true

		var edges_out: Array = []
		if best_id == START_ID:
			edges_out = temp_adj[START_ID]
		elif adjacency.has(best_id):
			edges_out = adjacency[best_id]

		for edge in edges_out:
			if edge.door_id != &"" and locked_doors.has(edge.door_id):
				continue
			var nb_id: int = edge.to_id
			if closed.has(nb_id):
				continue
			var tentative_g: float = g_score[best_id] + edge.cost
			if tentative_g < g_score.get(nb_id, INF):
				came_from[nb_id] = {"prev_id": best_id, "edge_type": edge.edge_type}
				g_score[nb_id] = tentative_g
				var nb_pos: Vector3 = _get_node_pos(nb_id, temp_positions)
				f_score[nb_id] = tentative_g + nb_pos.distance_to(g_pos)
				if not open_set.has(nb_id):
					open_set.append(nb_id)

		if incoming_to_goal.has(best_id) and not closed.has(GOAL_ID):
			var goal_edge: NavEdge = incoming_to_goal[best_id]
			var tentative_g: float = g_score[best_id] + goal_edge.cost
			if tentative_g < g_score.get(GOAL_ID, INF):
				came_from[GOAL_ID] = {"prev_id": best_id, "edge_type": goal_edge.edge_type}
				g_score[GOAL_ID] = tentative_g
				f_score[GOAL_ID] = tentative_g
				if not open_set.has(GOAL_ID):
					open_set.append(GOAL_ID)

	return []


func get_path_length(segments: Array[PathSegment]) -> float:
	var total: float = 0.0
	for seg in segments:
		total += seg.length
	return total


func _reconstruct_segments(
	came_from: Dictionary,
	temp_positions: Dictionary,
	start_id: int,
	goal_id: int
) -> Array[PathSegment]:
	var raw_segments: Array[PathSegment] = []
	var curr: int = goal_id
	while curr != start_id and came_from.has(curr):
		var step: Dictionary = came_from[curr]
		var prev: int = step["prev_id"]
		var etype: EdgeType = step["edge_type"]
		var p_from: Vector3 = _get_node_pos(prev, temp_positions)
		var p_to: Vector3 = _get_node_pos(curr, temp_positions)
		if p_from.distance_to(p_to) > 0.005:
			raw_segments.append(PathSegment.new(p_from, p_to, etype))
		curr = prev

	raw_segments.reverse()

	var merged: Array[PathSegment] = []
	for seg in raw_segments:
		if not merged.is_empty():
			var prev_seg: PathSegment = merged[merged.size() - 1]
			if prev_seg.edge_type == EdgeType.WALK and seg.edge_type == EdgeType.WALK:
				if absf(prev_seg.from_pos.y - seg.to_pos.y) < 0.02:
					merged[merged.size() - 1] = PathSegment.new(prev_seg.from_pos, seg.to_pos, EdgeType.WALK)
					continue
		merged.append(seg)
	return merged


func _get_node_pos(node_id: int, temp_positions: Dictionary) -> Vector3:
	if temp_positions.has(node_id):
		return temp_positions[node_id]
	return nodes[node_id].pos


func _find_bracketing_floor_nodes(x: float, floor_index: int) -> Array[int]:
	var floor_nodes: Array[NavNode] = []
	for nid in nodes.keys():
		var n: NavNode = nodes[nid]
		if n.floor_index == floor_index:
			floor_nodes.append(n)
	floor_nodes.sort_custom(func(a: NavNode, b: NavNode) -> bool: return a.pos.x < b.pos.x)

	if floor_nodes.is_empty():
		return []

	var left_id: int = floor_nodes[0].id
	var right_id: int = floor_nodes[floor_nodes.size() - 1].id
	for i in range(floor_nodes.size()):
		var n: NavNode = floor_nodes[i]
		if absf(n.pos.x - x) < 0.03:
			return [n.id]
		if n.pos.x < x:
			left_id = n.id
		elif n.pos.x > x:
			right_id = n.id
			break

	if left_id == right_id:
		return [left_id]
	return [left_id, right_id]


func _find_containing_vertical_edge(pos: Vector3) -> NavEdge:
	if get_floor_index(pos.y) >= 0:
		return null

	var best_edge: NavEdge = null
	var best_dist: float = 0.35
	for e in unique_edges:
		if e.edge_type == EdgeType.WALK:
			continue
		var a: Vector3 = nodes[e.from_id].pos
		var b: Vector3 = nodes[e.to_id].pos
		var closest: Vector3 = _closest_point_on_segment(pos, a, b)
		var d: float = pos.distance_to(closest)
		if d < best_dist:
			best_dist = d
			best_edge = e
	return best_edge


static func _closest_point_on_segment(p: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 0.00001:
		return a
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return a + ab * t


## Instance-aware floor pick supporting 2F/3F buildings and Floor 0 exterior exit yards.
func pick_floor_point_in_world(z0_hit: Vector3) -> Dictionary:
	for floor_idx in range(floor_levels.size()):
		var fy: float = floor_levels[floor_idx]
		var xb: Vector2 = floor_x_bounds[floor_idx]
		if z0_hit.x < xb.x - 0.55 or z0_hit.x > xb.y + 0.55:
			continue
		var y_min: float = fy - 0.18
		var y_max: float = fy + ShelterConstants.FLOOR_HEIGHT - 0.12
		if z0_hit.y >= y_min and z0_hit.y <= y_max:
			var clamped_x: float = clampf(z0_hit.x, xb.x, xb.y)
			return {
				"valid": true,
				"floor": floor_idx,
				"pos": walkway_point(clamped_x) if floor_idx == 0 else Vector3(clamped_x, fy, ShelterConstants.PLAY_Z),
			}
	return {"valid": false}


# ---- Backwards-compatible static helpers for daytime shelter (Phase 1/2) ----

static func get_exact_floor_index(y: float) -> int:
	for i in range(ShelterLayoutConfig.FLOOR_LEVELS.size()):
		if absf(y - ShelterLayoutConfig.FLOOR_LEVELS[i]) < 0.08:
			return i
	return -1


static func snap_to_nearest_floor_y(y: float) -> float:
	var best_y: float = ShelterLayoutConfig.FLOOR_LEVELS[0]
	var best_diff: float = absf(y - best_y)
	for fy in ShelterLayoutConfig.FLOOR_LEVELS:
		var diff: float = absf(y - fy)
		if diff < best_diff:
			best_diff = diff
			best_y = fy
	return best_y


static func pick_floor_point(z0_hit: Vector3) -> Dictionary:
	if z0_hit.x < ShelterLayoutConfig.HOUSE_X_MIN or z0_hit.x > ShelterLayoutConfig.HOUSE_X_MAX:
		return {"valid": false}
	for floor_idx in range(ShelterLayoutConfig.FLOOR_LEVELS.size()):
		var fy: float = ShelterLayoutConfig.FLOOR_LEVELS[floor_idx]
		var y_min: float = fy - 0.18
		var y_max: float = fy + ShelterConstants.FLOOR_HEIGHT - 0.12
		if z0_hit.y >= y_min and z0_hit.y <= y_max:
			var clamped_x: float = clampf(z0_hit.x, ShelterLayoutConfig.WALKABLE_X_MIN, ShelterLayoutConfig.WALKABLE_X_MAX)
			return {
				"valid": true,
				"floor": floor_idx,
				"pos": Vector3(clamped_x, fy, ShelterConstants.PLAY_Z),
			}
	return {"valid": false}
