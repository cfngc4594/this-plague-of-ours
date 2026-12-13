class_name OutbreakLocal
extends NightNpcAgent

## Existing occupants keep their own routes and attitudes. When an infected
## crosses their sightline or cries out nearby, getting away takes priority.
var frightened := 0.0
var _breath := 0.0
var _rethink := 0.0
var _threat := Vector3.ZERO
var _defer_route := false
var _shelters: Array[Vector3] = []


func remember_layout(bays: Array) -> void:
	for bay in bays:
		var x := (float(bay.x_min) + float(bay.x_max)) * 0.5
		_shelters.append(_nav_graph.resume_point(x, _nav_graph.floor_levels[int(bay.floor)]))


func _on_noise_emitted(at: Vector3, radius: float, kind: StringName, id: StringName, level: float) -> void:
	if is_downed() or id == npc_id:
		return
	if kind in [&"call", &"impact"]:
		if position.distance_to(at) <= minf(radius, 7.5):
			_flee(at)
		return
	if frightened <= 0:
		super._on_noise_emitted(at, radius, kind, id, level)


func can_see_target_unhidden(target: Node3D) -> bool:
	if frightened > 0.0 and target is SurvivorAgent:
		return false
	return super.can_see_target_unhidden(target)


func _flee(at: Vector3, slip_past := false) -> void:
	if frightened <= 0.0:
		if is_visible_in_fog:
			_emit_alert_bark("感染者！快走！", true)
		else:
			GameState.emit_noise(position, ShelterConstants.NOISE_RADIUS_NPC_VOICE, &"npc", npc_id, 0.95)
	_threat = at
	frightened = 4.8
	_escape_route(slip_past)


func _escape_route(slip_past: bool) -> void:
	var at := _threat
	if _rethink > 0 and not slip_past:
		return
	# Finish crossings before changing direction.
	if not _path.is_empty() and _path[0].edge_type != NavGraph.EdgeType.WALK:
		_defer_route = true
		return
	_defer_route = false
	_rethink = 1.15
	var best := -INF
	var route: Array[NavGraph.PathSegment] = []
	for spot in _shelters:
		var path := _nav_graph.find_path(position, spot)
		if path.is_empty():
			continue
		var clearance := position.distance_to(at)
		for segment in path:
			var point := Geometry3D.get_closest_point_to_segment(at, segment.from_pos, segment.to_pos)
			clearance = minf(clearance, point.distance_to(at))
		var score := spot.distance_to(at) - _nav_graph.get_path_length(path) * 0.32
		if not slip_past and clearance < minf(1.1, position.distance_to(at) * 0.85):
			score -= 18.0
		elif absf(spot.y - at.y) > 1.0:
			score += 2.5
		if score > best:
			best = score
			route = path
			_investigate_target = spot
	_path = route


func step_simulation(delta: float) -> void:
	if not GameState.is_night_scavenge_active():
		return
	_breath = maxf(0, _breath - delta)
	_rethink = maxf(0, _rethink - delta)
	if not is_downed():
		var closest := INF
		var danger: NightNpcAgent
		for node in GameState.get_all_npcs():
			var npc := node as NightNpcAgent
			if not npc or npc.faction != &"infected" or npc.is_downed() or not can_see_target_unhidden(npc):
				continue
			var distance := position.distance_squared_to(npc.position)
			if distance < closest:
				danger = npc
				closest = distance
		if danger:
			_flee(danger.position)
	if frightened <= 0.0 or is_downed():
		super.step_simulation(delta)
		return
	if _defer_route:
		_escape_route(false)
	frightened = maxf(0.0, frightened - delta)
	if not _path.is_empty():
		_advance_path(delta, 2.72)
		_emit_npc_footstep(delta, true)
	refresh_fog_visibility()
	var motion := &"alert" if _path.is_empty() else _resolve_anim_mode()
	if not _path.is_empty() and current_edge_type == NavGraph.EdgeType.WALK:
		motion = &"run"
	_visual.update_animation(delta, motion, facing_x, true, _path[0] if not _path.is_empty() else null)
	if frightened == 0 and (_path.is_empty() or _path[0].edge_type == NavGraph.EdgeType.WALK):
		_path.clear()


## Like the rider, a resident can push an infected away once before needing
## a breather. Never attribute a third party's injuries to the player.
func escape_contact(at: Vector3, amount: float) -> bool:
	if _breath <= 0.0:
		_breath = OutbreakResponse.ESCAPE_REUSE
		_flee(at, true)
		GameState.emit_noise(position, 5.8, &"npc", npc_id, 0.65)
		if is_visible_in_fog:
			AudioManager.play_sfx(&"evade", -4, 0.04, 0.2, position)
		return true
	hp = maxf(hp - amount, 0)
	_visual.trigger_hit_flash()
	GameState.run_state.set_location_npc_hp(GameState.active_location_id, npc_id, hp)
	if hp <= 0:
		frightened = 0
		_enter_downed_state()
	else:
		_flee(at)
	return false


func get_state_label() -> String:
	return "逃离感染者" if frightened > 0 else super.get_state_label()


func capture_presence() -> Dictionary:
	var data := super.capture_presence()
	data["flight"] = {
		"seconds": frightened, "breath": _breath, "rethink": _rethink,
		"x": _threat.x, "y": _threat.y, "deferred": _defer_route,
	}
	return data


func restore_presence(data: Dictionary) -> void:
	super.restore_presence(data)
	if not data.get("flight") is Dictionary:
		return
	var flight: Dictionary = data.flight
	frightened = clampf(float(flight.get("seconds", 0)), 0, 4.8)
	_breath = clampf(float(flight.get("breath", 0)), 0, OutbreakResponse.ESCAPE_REUSE)
	_rethink = clampf(float(flight.get("rethink", 0)), 0, 1.15)
	_threat = Vector3(float(flight.get("x", 0)), float(flight.get("y", 0)), ShelterConstants.PLAY_Z)
	if frightened > 0:
		if flight.get("deferred", false):
			_escape_route(false)
		else:
			_plot_path_to(_investigate_target)
