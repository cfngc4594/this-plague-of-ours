class_name InfectedAgent
extends NightNpcAgent

## Search on an unlocked copy of the layout. Live doors still obstruct
## every step, including doors closed after the route was planned.
enum Activity { SWEEP, LISTEN, FOLLOW, HUNT, BREAK, STAGGER }

signal caught(victim: SurvivorAgent, amount: float)
signal impact(door: InteriorDoor)
signal called

const REACH := 0.84
const WINDUP := 0.64
const BITE_RECOVERY := 0.26
const BITE_COOLDOWN := 2.15
const DOOR_LEAD := 0.40
const LEAD := InfectedMemory.Lead

var mind := InfectedMemory.new()
var activity := Activity.SWEEP
var kind_id: StringName = &"listener"
var former_id: StringName
var rising := 0.0
var hearing := 1.0
var walking_speed := 1.38
var hunting_speed := 2.96
var hit_interval := 1.32
var stagger := 0.0
var outside := false
var leaving := false
var _doors: Array[InteriorDoor] = []
var _pause := 0.0
var _turned := false
var _inspect_shadow := false
var _strike_time := 0.0
var exit_gate: FrontDoorVisitor
var _last_door: InteractableBase
var _windup := 0.0
var _victim := &""
var _destination := Vector3.INF
var _reroute := 0.0
var _call_timer := 0.0
var _moving := false
var _last_seen := &""


func configure(config: Dictionary, graph: NavGraph, rooms: Array, saved: Dictionary = {}) -> void:
	var spec := config.duplicate()
	spec.merge({
		"name": "感染者", "faction": &"infected", "weapon_id": &"", "max_hp": 76.0,
		"damage": 16.0, "coat_color": Color("69423c"), "accent_color": Color("eb8346"),
	})
	former_id = StringName(config.get("former_id", ""))
	if former_id != &"":
		var spawn := graph.resume_point(spec.x, spec.spawn_y)
		spec.x = spawn.x
		spec.floor = maxi(graph.get_floor_index(graph.snap_y_to_floor(spawn.y)), 0)
	kind_id = StringName(config.get("kind", kind_id))
	hearing = float(config.get("hearing", hearing))
	walking_speed = float(config.get("walk", walking_speed))
	hunting_speed = float(config.get("chase", hunting_speed))
	hit_interval = float(config.get("interval", hit_interval))
	mind.map_rooms(rooms, graph)
	for item in GameState.get_all_interactables():
		if item is InteriorDoor:
			_doors.append(item)
	var rig := $Visual/RigRoot/RigAdapter as CharacterRigAdapter
	if former_id != &"":
		rig.model_path = "res://assets/models/characters/turned_%s.glb" % former_id
	else:
		rig.model_path = "res://assets/models/characters/infected_%s.glb" % kind_id
	super.setup(spec, graph, saved)
	if former_id != &"" and not GameState.is_night_scavenge_active():
		var pack := rig.find_child("TravelPack", true, false) as MeshInstance3D
		if pack:
			pack.hide()
	name = "Infected_%s" % npc_id


func begin_rising() -> void:
	rising = TurnedResident.RISE_SECONDS
	_play_turn()


func _play_turn() -> void:
	var rig := _visual.get_rig_adapter()
	if rig:
		rig.sample_pose(&"Turn", 1.0 - rising / TurnedResident.RISE_SECONDS)


func _bite_progress() -> float:
	if activity != Activity.HUNT or _moving or is_downed():
		return -1.0
	var length := WINDUP + BITE_RECOVERY
	if _windup > 0.0:
		return (WINDUP - _windup) / length
	var since := BITE_COOLDOWN - _attack_cooldown
	return (WINDUP + since) / length if since >= 0 and since < BITE_RECOVERY else -1.0


func status_title() -> String:
	if former_id == &"":
		return display_name + " · " + get_state_label()
	if rising > 0:
		return display_name
	return ShelterLayoutConfig.get_survivor_display_name(former_id) + " · " + get_state_label()


func get_state_label() -> String:
	if rising > 0:
		return "正在尸变"
	if is_downed():
		return "倒下"
	if leaving:
		return "离开"
	if outside and activity != Activity.BREAK:
		return "靠近" if facing_x > 0 else "离开"
	match activity:
		Activity.LISTEN: return "侧耳听"
		Activity.FOLLOW:
			if mind.lead == LEAD.CALL:
				return "应声"
			return "循声" if mind.lead == LEAD.SOUND else "回查"
		Activity.HUNT: return "扑来" if _windup > 0.0 else "追赶"
		Activity.BREAK: return "撞门"
		Activity.STAGGER: return "失衡"
		_: return "搜楼"


func _set_activity(next: Activity) -> void:
	activity = next
	match next:
		Activity.HUNT: ai_state = AiState.HOSTILE
		Activity.BREAK: ai_state = AiState.ALERT
		Activity.FOLLOW, Activity.STAGGER: ai_state = AiState.SUSPICIOUS
		_: ai_state = AiState.PATROL


func _door_between(a: Vector3, b: Vector3) -> InteriorDoor:
	if absf(a.y - b.y) > 0.45:
		return null
	var closest: InteriorDoor
	for door in _doors:
		if door.is_open or absf(a.y - door.position.y) > 0.45:
			continue
		var dx := door.position.x - a.x
		if dx * (door.position.x - b.x) <= 0.0 and dx * (b.x - a.x) > 0.0:
			if not closest or absf(dx) < absf(closest.position.x - a.x):
				closest = door
	return closest


func can_see_target_unhidden(target: Node3D) -> bool:
	return not outside and rising <= 0.0 and stagger <= 0.0 and super.can_see_target_unhidden(target) \
			and not _door_between(position, target.global_position)


func _spot() -> Node3D:
	var best: Node3D
	var distance := INF
	for node in GameState.get_all_survivors():
		var actor := node as SurvivorAgent
		if not actor or not actor.visible or not can_detect_player(actor):
			continue
		var state := GameState.run_state.get_survivor_state(actor.survivor_id)
		if not state or not state.is_alive:
			continue
		var d := position.distance_to(actor.position)
		if d < distance:
			best = actor
			distance = d
	if GameState.is_night_scavenge_active():
		for node in GameState.get_all_npcs():
			var local := node as OutbreakLocal
			if not local or not local.visible or local.is_downed() or not can_see_target_unhidden(local):
				continue
			var d := position.distance_to(local.position)
			if d < distance:
				best = local
				distance = d
	return best


func _on_noise_emitted(where: Vector3, radius: float, kind: StringName, id: StringName, level: float) -> void:
	if is_downed() or id == npc_id:
		return
	if exit_gate and outside and where.x < ShelterLayoutConfig.WALKABLE_X_MIN:
		return
	var local := kind == &"npc" and GameState.get_npc(id) is OutbreakLocal
	if not local and kind not in [&"player", &"combat", &"call", &"lure"]:
		return
	var walls := 0
	for door in _doors:
		if door.is_open or absf(door.position.y - where.y) > 0.45:
			continue
		if (door.position.x - position.x) * (door.position.x - where.x) < 0.0:
			walls += 1
	if mind.listen(position, where, radius * hearing, level, walls, kind == &"call"):
		_pause = 0.0
		leaving = false


func head_out() -> void:
	leaving = true
	_pause = 0.0
	mind.forget_lead()
	mind.room = ""
	mind.point = Vector3(ShelterLayoutConfig.WALKABLE_X_MIN, 0, 0)
	_reroute = 0.0


func street_step(delta: float, destination_x: float, battering: bool) -> void:
	outside = true
	mind.tick(delta)
	_set_activity(Activity.BREAK if battering else Activity.SWEEP)
	if not is_equal_approx(position.x, destination_x):
		facing_x = signf(destination_x - position.x)
	position.x = move_toward(position.x, destination_x, delta * walking_speed)
	_visual.update_animation(delta, &"Brace" if battering else &"walk", facing_x, false)
	if not battering:
		_emit_npc_footstep(delta, false)


func _process(delta: float) -> void:
	if GameState.is_clock_running():
		step_simulation(delta * GameState.time_scale)


func step_simulation(delta: float) -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not GameState.run_state:
		return
	_moving = false
	if rising > 0.0:
		if rising == TurnedResident.RISE_SECONDS and delta > 0:
			_sound(&"turn_breath", -0.5, 0.2)
		rising = maxf(0, rising - delta)
		_play_turn()
		if rising > 0:
			return
	elif not is_downed():
		_think(delta)
	if not is_inside_tree() or is_queued_for_deletion():
		return
	refresh_fog_visibility()
	var segment := _path[0] if _moving and not _path.is_empty() else null
	_visual.update_animation(delta, _animation(), facing_x, activity == Activity.HUNT, segment, _bite_progress())


func _think(delta: float) -> void:
	mind.tick(delta)
	_call_timer = maxf(0, _call_timer - delta)
	_reroute = maxf(0, _reroute - delta)
	_attack_cooldown = maxf(0, _attack_cooldown - delta)
	if stagger > 0.0:
		stagger = maxf(0, stagger - delta)
		_set_activity(Activity.STAGGER)
		return
	var target := _spot()
	if target:
		leaving = false
		_pause = 0.0
		if _last_seen == &"" and _call_timer <= 0.0:
			_call_timer = 9.0
			GameState.emit_noise(position, 12.5, &"call", npc_id, 0.95)
			_sound(&"infected_call", -3.0, 0.4)
			called.emit()
		_last_seen = target.survivor_id if target is SurvivorAgent else target.npc_id
		mind.see(target.position)
		_set_activity(Activity.HUNT)
		if absf(target.position.x - position.x) > 0.05:
			facing_x = signf(target.position.x - position.x)
		if position.distance_to(target.position) <= REACH and _on_level():
			_contact(delta, target)
			return
	else:
		_last_seen = &""
	_cancel_contact()
	if _pause > 0.0:
		_pause = maxf(0, _pause - delta)
		if _pause < 0.8 and not _turned:
			_turned = true
			facing_x *= -1
			if _inspect_shadow:
				_check_shadow()
		return
	mind.revisit_sighting()
	if mind.lead == LEAD.NONE:
		_set_activity(Activity.SWEEP)
		if not leaving and mind.room.is_empty() and not mind.choose_room(position, _nav_graph, _other_rooms()):
			return
	elif not target:
		_set_activity(Activity.FOLLOW)
	var goal := _nav_graph.resume_point(mind.point.x, mind.point.y)
	if position.distance_to(goal) <= 0.09:
		if exit_gate and mind.lead == LEAD.SOUND and mind.point.x < ShelterLayoutConfig.WALKABLE_X_MIN \
				and is_zero_approx(goal.y):
			_follow_outside(delta)
		else:
			_search_here()
		return
	var moved_goal := _destination.distance_to(goal) > 0.15
	if _path.is_empty() or (_reroute <= 0 and moved_goal and _on_level()):
		_destination = goal
		_reroute = 0.25
		if not _plot_path_to(goal):
			_search_here(false)
			return
	var speed := walking_speed
	if target or (mind.lead == LEAD.SIGHT and mind.age < 3.0):
		speed = hunting_speed
	elif mind.lead != LEAD.NONE:
		speed = lerpf(speed, hunting_speed, 0.48)
	_walk(delta, speed)


func _on_level() -> bool:
	return _path.is_empty() or _path[0].edge_type == NavGraph.EdgeType.WALK


func _other_rooms() -> Array[String]:
	var claimed: Array[String] = []
	for other in GameState.get_all_npcs():
		if other is InfectedAgent and other != self and not other.is_downed():
			claimed.append(other.mind.room)
	return claimed


func _check_shadow() -> void:
	_inspect_shadow = false
	for person in GameState.get_all_survivors():
		var actor := person as SurvivorAgent
		if not actor or not actor.visible or not actor.is_hiding_undetected():
			continue
		if position.distance_to(actor.position) > 0.83 or _door_between(position, actor.position):
			continue
		actor.interrupt_current_task()
		facing_x = 1.0 if actor.position.x >= position.x else -1.0
		GameState.emit_toast(actor.position + Vector3.UP * 2, "它循声找到了藏身处！", true)
		break


func _search_here(arrived := true) -> void:
	# Check a hiding place only at a strong, exact sound source. During
	# an ordinary sweep an unseen occupant can safely let it pass.
	_inspect_shadow = arrived and mind.lead == LEAD.SOUND and mind.strength >= 0.40
	mind.finish_room(position if arrived else Vector3.INF)
	mind.forget_lead(true)
	_path.clear()
	_pause = 1.65
	_turned = false
	_last_door = null
	_set_activity(Activity.LISTEN)


func _cancel_contact() -> void:
	_victim = &""
	_windup = 0.0


func _contact(delta: float, target: Node3D) -> void:
	_path.clear()
	_last_door = null
	if _attack_cooldown > 0.0:
		return
	if _victim != _last_seen:
		_victim = _last_seen
		_windup = WINDUP
		return
	_windup -= delta
	if _windup <= 0.0:
		_cancel_contact()
		_attack_cooldown = BITE_COOLDOWN
		if target is OutbreakLocal:
			if target.escape_contact(position, damage):
				stumble()
		elif GameState.is_night_scavenge_active():
			GameState.apply_damage_to_night_scavenger(damage, display_name, true)
		else:
			caught.emit(target, damage)


func _walk(delta: float, speed: float) -> void:
	var time := delta
	while not _path.is_empty() and time > 0.00001:
		var segment := _path[0]
		var end := segment.to_pos
		current_edge_type = segment.edge_type
		if absf(end.x - position.x) > 0.001:
			facing_x = signf(end.x - position.x)
		var pace := speed
		match current_edge_type:
			NavGraph.EdgeType.STAIR: pace = clampf(speed * 0.56, 0.8, 1.24)
			NavGraph.EdgeType.LADDER: pace = clampf(speed * 0.45, 0.7, 1.0)
			NavGraph.EdgeType.WALK:
				var door := _door_between(position, end)
				if door and absf(door.position.x - position.x) < time * pace + 0.4:
					var distance := maxf(0, absf(door.position.x - position.x) - 0.4)
					position.x += facing_x * distance
					_batter(door, time - distance / pace)
					return
		var distance := position.distance_to(end)
		position = position.move_toward(end, time * pace)
		time -= distance / pace
		if position.is_equal_approx(end):
			_path.pop_front()
	_last_door = null
	_moving = true
	_emit_npc_footstep(delta, speed > 2.4)


func blocks_entrance() -> bool:
	return outside or (exit_gate and activity == Activity.BREAK and _last_door == exit_gate)


func _follow_outside(delta: float) -> void:
	_path.clear()
	facing_x = -1
	if exit_gate.integrity.remaining > 0:
		_batter(exit_gate, delta)
		return
	_last_door = null
	mind.forget_lead()
	leaving = true
	outside = true


func _batter(door: InteractableBase, delta: float) -> void:
	_set_activity(Activity.BREAK)
	if _last_door != door:
		_last_door = door
		_strike_time = hit_interval
	if _strike_time > DOOR_LEAD and _strike_time - delta <= DOOR_LEAD:
		_visual.trigger_attack_swing(true)
	_strike_time -= delta
	if _strike_time > 0.0:
		return
	_strike_time = hit_interval
	if door is FrontDoorVisitor:
		if door.take_impact(false):
			sound_impact(door.position, door.integrity.remaining == 0)
	elif door is InteriorDoor and door.take_impact(facing_x > 0.0):
		sound_impact(door.position, door.is_broken())
		impact.emit(door)


func sound_impact(at: Vector3, broken: bool) -> void:
	GameState.emit_noise(at, 8.0, &"impact", npc_id, 1.0)
	_sound(&"door_breach" if broken else &"door_batter", -1.0, 0.08)


func _sound(id: StringName, db: float, interval: float) -> void:
	if GameState.is_night_scavenge_active():
		var actor := _get_active_scavenger()
		if not actor:
			return
		db -= minf(18, actor.global_position.distance_to(global_position) * 1.35)
	AudioManager.play_sfx(id, db, 0.065, interval, global_position)


func _play_npc_step(chasing: bool) -> void:
	if current_edge_type == NavGraph.EdgeType.STAIR and not outside:
		_sound(&"step_stair", -6.0, 0.13)
	else:
		_sound(&"step_run" if chasing else &"step_drag", -5.0 if chasing else -7.0, 0.13)


func _animation() -> StringName:
	if is_downed():
		return &"downed"
	if _moving and not _path.is_empty():
		match _path[0].edge_type:
			NavGraph.EdgeType.MANTLE: return &"mantle"
			NavGraph.EdgeType.JUMP: return &"jump"
			NavGraph.EdgeType.DROP: return &"drop"
		return _resolve_anim_mode()
	match activity:
		Activity.STAGGER: return &"Stagger"
		Activity.LISTEN: return &"Listen"
		Activity.BREAK, Activity.HUNT: return &"Brace"
		_: return &"idle"


func capture_presence() -> Dictionary:
	return {
		"x": position.x, "y": position.y, "facing": facing_x,
		"rising": rising, "inspect": _inspect_shadow, "memory": mind.snapshot(), "pause": _pause, "turned": _turned,
		"leaving": leaving, "outside": outside, "activity": activity, "stagger": stagger, "call": _call_timer,
		"door": String(_last_door.interactable_id) if _last_door else "",
		"strike": _strike_time, "cooldown": _attack_cooldown,
		"victim": String(_victim), "windup": _windup,
	}


## A damaged optional snapshot must not prevent the current room loading.
## Older checkpoints may omit later timers and the wind-up target.
static func can_resume(data: Variant) -> bool:
	if not data is Dictionary or not data.has("x") or not data.has("y"):
		return false
	for key in ["x", "y", "facing", "rising", "pause", "activity", "stagger", "call",
			"strike", "cooldown", "windup"]:
		if data.has(key) and not _number(data[key]):
			return false
	for key in ["inspect", "turned", "leaving", "outside"]:
		if data.has(key) and not data[key] is bool:
			return false
	for key in ["victim", "door"]:
		if data.has(key) and not data[key] is String:
			return false
	if data.get("memory") is Dictionary:
		for key in ["lead", "x", "y", "age", "strength", "sight_x", "sight_y", "sight_age"]:
			if data.memory.has(key) and not _number(data.memory[key]):
				return false
		if data.memory.has("room") and not data.memory.room is String:
			return false
	return true


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


func restore_presence(data: Dictionary) -> void:
	position = _nav_graph.resume_point(data.get("x", position.x), data.get("y", position.y))
	facing_x = float(data.get("facing", facing_x))
	_visual.snap_facing(facing_x)
	if data.get("memory") is Dictionary:
		mind.restore(data.memory)
	rising = clampf(float(data.get("rising", 0.0)), 0.0, TurnedResident.RISE_SECONDS)
	if rising > 0.0:
		_play_turn()
	leaving = bool(data.get("leaving", false))
	_pause = float(data.get("pause", 0))
	_turned = bool(data.get("turned", false))
	_inspect_shadow = bool(data.get("inspect", false))
	_set_activity(clampi(int(data.get("activity", 0)), Activity.SWEEP, Activity.STAGGER) as Activity)
	stagger = float(data.get("stagger", 0))
	_call_timer = float(data.get("call", 0))
	_last_door = GameState.get_interactable(StringName(data.get("door", ""))) as InteractableBase
	_strike_time = float(data.get("strike", 0))
	_attack_cooldown = float(data.get("cooldown", 0))
	_victim = StringName(data.get("victim", ""))
	_windup = clampf(float(data.get("windup", 0)), 0, WINDUP)
	if _bite_progress() >= 0 and rising <= 0.0:
		_visual.update_animation(0, _animation(), facing_x, false, null, _bite_progress())
	_path.clear()
	refresh_fog_visibility()


func in_reach(actor: SurvivorAgent) -> bool:
	if is_downed() or rising > 0 or outside or stagger > 0.0 or not is_visible_in_fog or not actor:
		return false
	if not actor.visible or actor.is_hiding_undetected() or not actor.get_survival_state().is_alive:
		return false
	return absf(actor.position.y - position.y) <= 0.35 and position.distance_to(actor.position) < 1.38 \
			and not _door_between(position, actor.position)


func stumble() -> void:
	_cancel_contact()
	stagger = 3.1
	_pause = 0
	_last_door = null
	_set_activity(Activity.STAGGER)
	_visual.trigger_hit_flash()
