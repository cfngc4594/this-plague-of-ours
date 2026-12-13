class_name SurvivorAgent
extends Node3D

## Independent survivor gameplay controller (strictly decoupled from SurvivorVisual).
## - Operates strictly on Z = 0 across 2-floor daytime shelter AND 2/3-floor night locations
## - Supports single-click WALK, double-click RUN, multi-floor A* pathing via stairs & ladders
## - Supports multi-action interactions (e.g. door open/peek/lockpick/crowbar)
## - Movement speed and work efficiency dynamically reflect 4-axis SurvivorSurvivalState

enum State {
	IDLE = 0,
	MOVING = 1,
	INTERACTING = 2,
	COMBAT = 3,
}

var survivor_id: StringName = &""
var display_name: String = ""
var subtitle: String = ""
var portrait_style: int = 0
var coat_color := Color(0.28, 0.28, 0.30)
var accent_color := Color(0.75, 0.65, 0.55)
var backpack_slots: int = ShelterConstants.DEFAULT_BACKPACK_SLOTS

var state: State = State.IDLE
var is_running: bool = false
var facing_x: float = 1.0
var current_edge_type: NavGraph.EdgeType = NavGraph.EdgeType.WALK
var status_label: String = "空闲"

var _nav_graph: NavGraph
var _path: Array[NavGraph.PathSegment] = []
var _pending_interactable: InteractableBase = null
var _pending_action_id: StringName = &"default"
var _active_interactable: InteractableBase = null
var _visual: SurvivorVisual
var _rim: ShaderMaterial
var _selected := false
var _hovered := false

## Phase 3B: Stealth hiding, footstep noise, and melee combat target state
var _is_hiding: bool = false
var _entered_hiding_undetected: bool = false
var _hiding_alcove: Node = null
var _step_noise_timer: float = 0.0
var _step_audio_timer: float = 0.0
var _use_stride_contacts := false
var _launch_time := 0.0
var _combat_target: Node = null
var _attack_cooldown: float = 0.0
var _ambush_from_hiding: bool = false
var _combat_repath_timer: float = 0.0


func setup(config: Dictionary, nav_graph: NavGraph, spawn_override: Dictionary = {}) -> void:
	survivor_id = StringName(config["id"])
	display_name = config["display_name"]
	subtitle = config["subtitle"]
	portrait_style = config["portrait_style"]
	coat_color = config["coat_color"]
	accent_color = config["accent_color"]
	backpack_slots = int(config.get("backpack_slots", ShelterConstants.DEFAULT_BACKPACK_SLOTS))
	facing_x = config.get("facing", 1.0)
	_nav_graph = nav_graph

	name = "Survivor_%s" % String(survivor_id)

	var spawn_floor: int = int(config["floor"])
	var spawn_x: float = float(config["x"])

	if not spawn_override.is_empty():
		spawn_floor = int(spawn_override.get("floor", 0))
		spawn_x = float(spawn_override.get("x", 0.0))
		facing_x = float(spawn_override.get("facing", 1.0))
	elif GameState.run_state != null:
		var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(survivor_id)
		if st != null:
			spawn_floor = clampi(st.saved_floor, 0, maxf(_nav_graph.floor_levels.size() - 1, 0))
			spawn_x = _nav_graph.clamp_x_for_floor(st.saved_x, spawn_floor)
			facing_x = st.saved_facing

	var fy: float = GameState.get_floor_y(spawn_floor)
	position = Vector3(_nav_graph.clamp_x_for_floor(spawn_x, spawn_floor), fy, ShelterConstants.PLAY_Z)

	_visual = $Visual
	_visual.build(coat_color, accent_color, survivor_id)
	_visual.snap_facing(facing_x)
	var rig := _visual.get_rig_adapter()
	_use_stride_contacts = rig != null and rig.has_stride_contacts()
	if _use_stride_contacts:
		rig.foot_planted.connect(_on_foot_planted)
	_visual.set_selected(false)
	_rim = CharacterRigAdapter.outline(_visual.get_node("RigRoot"))

	GameState.night_action_mode_changed.connect(_on_night_action_mode_changed)
	GameState.equipped_weapon_changed.connect(_on_equipped_weapon_changed)
	_sync_weapon_visual()

	GameState.register_survivor(self)
	_set_status("空闲")


func return_from_helping(arrival: Vector3) -> void:
	var y := _nav_graph.snap_y_to_floor(arrival.y)
	var x := _nav_graph.clamp_x_for_floor(arrival.x, _nav_graph.get_floor_index(y))
	global_position = Vector3(x, y, ShelterConstants.PLAY_Z)
	facing_x = 1.0
	visible = true
	_set_status("空闲")


func _exit_tree() -> void:
	if GameState.night_action_mode_changed.is_connected(_on_night_action_mode_changed):
		GameState.night_action_mode_changed.disconnect(_on_night_action_mode_changed)
	if GameState.equipped_weapon_changed.is_connected(_on_equipped_weapon_changed):
		GameState.equipped_weapon_changed.disconnect(_on_equipped_weapon_changed)


func _on_night_action_mode_changed(_mode: int) -> void:
	_sync_weapon_visual()


func _on_equipped_weapon_changed(_weapon_id: StringName) -> void:
	_sync_weapon_visual()


func _sync_weapon_visual() -> void:
	if _visual != null:
		_visual.set_weapon_visual(GameState.get_equipped_weapon_id(), GameState.is_combat_mode())


func set_selected(selected: bool) -> void:
	_selected = selected
	_set_outline()
	if _visual != null:
		_visual.set_selected(selected)


func set_hovered(hovered: bool) -> void:
	if _hovered != hovered:
		_hovered = hovered
		_set_outline()


func _set_outline() -> void:
	if _rim:
		_rim.set_shader_parameter("focus", 0.04 if _is_hiding else (1.0 if _hovered else (0.72 if _selected else 0.0)))


func head_position() -> Vector3:
	if has_meta(&"life_head"):
		return get_meta(&"life_head")
	var rig := _visual.get_rig_adapter()
	if is_instance_valid(rig):
		return rig.get_visual_head()
	return global_position + Vector3.UP * 1.8


func set_night_visibility_boost(enabled: bool) -> void:
	if _visual != null:
		_visual.set_night_visibility_boost(enabled)


func is_busy() -> bool:
	return state != State.IDLE


func is_sleeping() -> bool:
	return state == State.INTERACTING and is_instance_valid(_active_interactable) and _active_interactable.is_sleep_interaction()


func is_peeking() -> bool:
	return state == State.INTERACTING and is_instance_valid(_active_interactable) and _active_interactable.active_action_id == &"peek"


func is_hiding() -> bool:
	return _is_hiding and state == State.INTERACTING and is_instance_valid(_active_interactable) and _active_interactable is HidingAlcove


func is_hiding_undetected() -> bool:
	return is_hiding() and _entered_hiding_undetected


func is_in_combat() -> bool:
	return state == State.COMBAT and is_instance_valid(_combat_target)


func is_working_task() -> bool:
	return state == State.INTERACTING and not is_sleeping() and not is_peeking() and not is_hiding()


func _set_hiding(alcove: Node, undetected: bool) -> void:
	_is_hiding = true
	_set_outline()
	_hiding_alcove = alcove
	_entered_hiding_undetected = undetected
	if _visual != null:
		_visual.set_hidden_in_shadow(true)


func resume_hiding(alcove: HidingAlcove, undetected: bool) -> void:
	# A restored occupant has already entered. Don't replay the noise or
	# decide again whether someone saw them arrive.
	if position.distance_to(alcove.get_interaction_stand_point(position)) > 0.22 or not alcove.occupy(survivor_id):
		return
	_active_interactable = alcove
	state = State.INTERACTING
	_set_hiding(alcove, undetected)
	_set_status(alcove.get_work_status_text())


func on_entered_hiding_alcove(alcove: HidingAlcove) -> void:
	# Check if any alive NPC currently has direct visual line-of-sight on us!
	var spotted_entering: bool = false
	for npc in GameState.get_all_npcs():
		if is_instance_valid(npc) and npc.has_method("can_see_target_unhidden"):
			if npc.can_see_target_unhidden(self):
				spotted_entering = true
				break
	_set_hiding(alcove, not spotted_entering)
	AudioManager.play_sfx(&"hide_shadow", -3.0, 0.06, 0.15)
	var msg := "糟糕！躲藏时已被敌人目击！" if spotted_entering else "已缩入暗影隐蔽（巡逻敌人不会发现）"
	if GameState.run_state.outbreak:
		if spotted_entering:
			msg = "%s被看见了，快离开！" % display_name
		elif GameState.is_night_scavenge_active():
			msg = "已藏好 · 别让响声引它过来"
		else:
			msg = "%s藏在%s" % [display_name, alcove.display_label]
	GameState.emit_toast(global_position + Vector3(0.0, 1.95, 0.0), msg, not spotted_entering)


func on_exited_hiding_alcove() -> void:
	_is_hiding = false
	_set_outline()
	_entered_hiding_undetected = false
	_hiding_alcove = null
	if _visual != null:
		_visual.set_hidden_in_shadow(false)


func get_survival_state() -> SurvivorSurvivalState:
	if GameState.run_state == null:
		return null
	return GameState.run_state.get_survivor_state(survivor_id)


func get_move_speed_multiplier() -> float:
	var st: SurvivorSurvivalState = get_survival_state()
	return st.get_move_speed_multiplier() if st != null else 1.0


func get_work_speed_multiplier() -> float:
	var st: SurvivorSurvivalState = get_survival_state()
	return st.get_work_speed_multiplier() if st != null else 1.0


func get_active_interactable() -> InteractableBase:
	return _active_interactable


func get_pending_interactable() -> InteractableBase:
	return _pending_interactable


func get_remaining_path_points() -> PackedVector3Array:
	var pts := PackedVector3Array()
	if _path.is_empty():
		return pts
	pts.append(global_position)
	for seg in _path:
		pts.append(seg.to_pos)
	return pts


## Immediately interrupts any ongoing movement or interaction cleanly
## (including refunding prepaid crafting/building materials or ending keyhole peeking).
func interrupt_current_task(show_toast: bool = false) -> void:
	var was_working: bool = (state == State.INTERACTING and is_instance_valid(_active_interactable) and not _active_interactable.is_continuous_action())
	if is_instance_valid(_active_interactable):
		_active_interactable.cancel_work(survivor_id)
	if is_instance_valid(_pending_interactable):
		_pending_interactable.cancel_pending_reservation(survivor_id)
	GameState.release_all_tools_for(survivor_id)
	_active_interactable = null
	_pending_interactable = null
	_pending_action_id = &"default"
	_combat_target = null
	_ambush_from_hiding = false
	if _is_hiding:
		on_exited_hiding_alcove()
	_path.clear()
	state = State.IDLE
	is_running = false
	_set_status("空闲")
	if was_working and show_toast:
		GameState.emit_toast(global_position + Vector3(0.0, 1.95, 0.0), "任务已中断。", false)


## Commands the survivor to engage an alive NightNpcAgent in melee combat (supporting stealth backstab ambush!).
func command_attack_npc(npc: Node) -> bool:
	if not is_instance_valid(npc) or not npc.has_method("is_downed") or npc.is_downed():
		return false
	if not GameState.is_combat_mode():
		GameState.emit_toast(npc.global_position + Vector3(0.0, 1.95, 0.0), "请先点击左上角或按 Q 切换至【战斗模式】！", false)
		return false

	var was_stealth_hiding: bool = is_hiding_undetected()
	interrupt_current_task(false)

	_combat_target = npc
	_ambush_from_hiding = was_stealth_hiding
	_combat_repath_timer = 0.0
	state = State.COMBAT
	var target_pos: Vector3 = (npc as Node3D).global_position
	var weapon: Dictionary = GameState.get_equipped_weapon_stats()
	var atk_range: float = float(weapon.get("attack_range", 1.15))

	if _is_within_melee_reach(target_pos, atk_range):
		_path.clear()
		is_running = false
		_set_status("伏击背刺" if _ambush_from_hiding else "近战交锋")
		return true

	var segments: Array[NavGraph.PathSegment] = _nav_graph.find_path(global_position, target_pos)
	if segments.is_empty():
		_combat_target = null
		_ambush_from_hiding = false
		state = State.IDLE
		_set_status("空闲")
		GameState.emit_toast(global_position + Vector3(0.0, 1.95, 0.0), "无法靠近目标，路径被锁门挡住了。", false)
		return false

	_path = segments
	# Sneak quietly if lunging from hiding or approaching an unaware enemy from behind; run if open fight!
	var stealth_approach: bool = _ambush_from_hiding or (npc.has_method("is_hostile") and not npc.is_hostile())
	is_running = not stealth_approach
	current_edge_type = _path[0].edge_type
	_set_status("潜行接近伏击" if stealth_approach else "冲锋近战")
	return true


## Evaluates whether a strike right now against `npc` qualifies as a high-multiplier Backstab Ambush!
func is_backstab_opportunity(npc: Node) -> bool:
	if not is_instance_valid(npc) or not (npc is Node3D):
		return false
	if npc.has_method("is_downed") and npc.is_downed():
		return false
	if is_hiding_undetected() or _ambush_from_hiding:
		return true
	# Behind a non-hostile/unalerted NPC whose back is turned to us!
	var npc_hostile: bool = npc.has_method("is_hostile") and npc.is_hostile()
	if not npc_hostile and "facing_x" in npc:
		var rel_x: float = global_position.x - (npc as Node3D).global_position.x
		var npc_face: float = float(npc.facing_x)
		# Attacker is strictly behind the NPC's facing vector
		if rel_x * npc_face < -0.05:
			return true
	return false


func _is_within_melee_reach(target_pos: Vector3, atk_range: float) -> bool:
	if absf(global_position.y - target_pos.y) > 0.35:
		return false
	return absf(global_position.x - target_pos.x) <= atk_range + 0.16


## Once airborne, finish the current crossing even when an order changes.
func _committed_crossing() -> NavGraph.PathSegment:
	if _path.is_empty() or position.distance_to(_path[0].from_pos) < 0.001:
		return null
	if _path[0].edge_type in [NavGraph.EdgeType.JUMP, NavGraph.EdgeType.MANTLE, NavGraph.EdgeType.DROP]:
		return _path[0]
	return null


func _route_after(crossing: NavGraph.PathSegment, target: Vector3) -> Array[NavGraph.PathSegment]:
	if crossing == null:
		return _nav_graph.find_path(global_position, target)
	var path := _nav_graph.find_path(crossing.to_pos, target)
	if path.is_empty() and crossing.to_pos.distance_to(target) > 0.22:
		# The requested target is blocked. Still land on solid ground.
		_path = [crossing]
		current_edge_type = crossing.edge_type
		state = State.MOVING
		_update_movement_status()
	else:
		path.push_front(crossing)
	return path


func command_move_to(target_pos: Vector3, run: bool = false) -> bool:
	var crossing := _committed_crossing()
	var was_working: bool = (state == State.INTERACTING and is_instance_valid(_active_interactable) and not _active_interactable.is_continuous_action())
	interrupt_current_task(was_working)

	var snapped_y: float = _nav_graph.snap_y_to_floor(target_pos.y)
	var floor_idx: int = maxi(_nav_graph.get_floor_index(snapped_y), 0)
	var clamped := Vector3(
		_nav_graph.clamp_x_for_floor(target_pos.x, floor_idx),
		snapped_y,
		ShelterConstants.PLAY_Z
	)

	if floor_idx == 0:
		clamped = _nav_graph.walkway_point(clamped.x)
	var segments := _route_after(crossing, clamped)
	if segments.is_empty():
		if global_position.distance_to(clamped) > 0.35:
			GameState.emit_toast(global_position + Vector3(0.0, 1.95, 0.0), "无法通过，前方的门上锁了。", false)
		return false

	_path = segments
	is_running = run
	state = State.MOVING
	current_edge_type = _path[0].edge_type
	_update_movement_status()
	return true


## Commands the survivor to approach and interact with an InteractableBase (with optional multi-action id).
## Immediately interrupts any prior task.
func command_interact_with(interactable: InteractableBase, run: bool = false, action_id: StringName = &"default") -> bool:
	if not is_instance_valid(interactable) or not interactable.can_interact():
		return false
	if interactable.is_busy_by_other(survivor_id):
		GameState.emit_toast(interactable.get_bubble_world_pos() + Vector3(0.0, 0.45, 0.0), "另一名幸存者正在处理。", false)
		return false

	if state == State.INTERACTING and _active_interactable == interactable and interactable.active_action_id == action_id:
		return true

	var was_interacting_other: bool = (
		state == State.INTERACTING
		and is_instance_valid(_active_interactable)
		and not _active_interactable.is_continuous_action()
		and (_active_interactable != interactable or _active_interactable.active_action_id != action_id)
	)
	var crossing := _committed_crossing()
	interrupt_current_task(was_interacting_other)

	var stand_pos: Vector3 = interactable.get_interaction_stand_point(global_position)
	_pending_interactable = interactable
	_pending_action_id = action_id

	if crossing == null and global_position.distance_to(stand_pos) <= 0.22:
		_begin_pending_interaction()
		return true

	var segments := _route_after(crossing, stand_pos)
	if segments.is_empty():
		_pending_interactable = null
		_pending_action_id = &"default"
		GameState.emit_toast(global_position + Vector3(0.0, 1.95, 0.0), "无法靠近目标，通道被锁门挡住了。", false)
		return false

	_path = segments
	is_running = run
	state = State.MOVING
	current_edge_type = _path[0].edge_type
	_update_movement_status()
	return true


func _process(delta: float) -> void:
	if not GameState.is_clock_running():
		return
	step_simulation(delta * GameState.time_scale)


## Deterministic simulation step (driven by _process and directly verifiable in headless tests).
func step_simulation(delta: float) -> void:
	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)

	match state:
		State.MOVING:
			_step_movement(delta)
		State.INTERACTING:
			_step_interaction(delta)
		State.COMBAT:
			_step_combat(delta)
		State.IDLE:
			pass

	position.z = ShelterConstants.PLAY_Z
	if _path.is_empty() or _path[0].edge_type != NavGraph.EdgeType.WALK:
		_launch_time = 0.0

	# Completing an exit can detach the entire area synchronously.
	if _visual != null and _visual.is_inside_tree():
		var weariness: float = 0.0
		var st_anim: SurvivorSurvivalState = get_survival_state()
		if st_anim != null:
			weariness = clampf(maxf((st_anim.fatigue - 45.0) / 55.0, (st_anim.injury - 25.0) / 75.0), 0.0, 1.0)
		_visual.update_animation(delta, _resolve_anim_mode(), facing_x, is_running, weariness,
			_path[0] if not _path.is_empty() else null,
			_path[1].edge_type if _path.size() > 1 else NavGraph.EdgeType.WALK)


func _on_foot_planted(running: bool) -> void:
	AudioManager.play_sfx(&"step_run" if running else &"step_walk",
		-4.5 if running else -7.5, 0.06, 0.12, global_position)


func _emit_footstep_noise(delta: float) -> void:
	# Play tactile footstep SFX in BOTH Day Shelter and Night Scavenging
	var step_interval: float
	var step_sfx: StringName
	var step_db: float
	match current_edge_type:
		NavGraph.EdgeType.STAIR:
			step_interval = 0.30 if is_running else 0.46
			step_sfx = &"step_stair"
			step_db = -4.0 if is_running else -6.5
		NavGraph.EdgeType.LADDER:
			step_interval = 0.32 if is_running else 0.48
			step_sfx = &"step_ladder"
			step_db = -4.0 if is_running else -6.5
		_:
			step_interval = 0.33 if is_running else 0.56
			step_sfx = &"step_run" if is_running else &"step_walk"
			step_db = -4.5 if is_running else -7.5

	# Ground contacts drive the audible steps. The gameplay noise timer
	# below remains independent so changing the animation cannot affect AI.
	if _use_stride_contacts and current_edge_type == NavGraph.EdgeType.WALK:
		_step_audio_timer = 0.0
	else:
		_step_audio_timer += delta
	if _step_audio_timer >= step_interval:
		_step_audio_timer = 0.0
		AudioManager.play_sfx(step_sfx, step_db, 0.06, 0.12, global_position)

	if not GameState.noise_enabled():
		return
	var interval: float = 0.34 if is_running else 0.72
	_step_noise_timer += delta
	if _step_noise_timer >= interval:
		_step_noise_timer = 0.0
		var rad: float = ShelterConstants.NOISE_RADIUS_RUN if is_running else ShelterConstants.NOISE_RADIUS_WALK
		var inten: float = 0.88 if is_running else 0.25
		GameState.emit_noise(global_position, rad, &"player", survivor_id, inten)


func _step_combat(delta: float) -> void:
	if not is_instance_valid(_combat_target) or not (_combat_target is Node3D) or (_combat_target.has_method("is_downed") and _combat_target.is_downed()):
		_combat_target = null
		_ambush_from_hiding = false
		_path.clear()
		is_running = false
		state = State.IDLE
		_set_status("空闲")
		return

	var target_node := _combat_target as Node3D
	var weapon: Dictionary = GameState.get_equipped_weapon_stats()
	var atk_range: float = float(weapon.get("attack_range", 1.15))

	if _is_within_melee_reach(target_node.global_position, atk_range):
		_path.clear()
		is_running = false
		var dx: float = target_node.global_position.x - global_position.x
		if absf(dx) > 0.02:
			facing_x = 1.0 if dx > 0.0 else -1.0
		if _attack_cooldown <= 0.0:
			var is_backstab: bool = is_backstab_opportunity(_combat_target)
			var base_dmg: float = float(weapon.get("damage", 14.0))
			var mult: float = float(weapon.get("backstab_mult", 2.2)) if is_backstab else 1.0
			var final_dmg: float = base_dmg * mult
			_ambush_from_hiding = false
			_attack_cooldown = float(weapon.get("attack_cooldown", 1.05))
			if _visual != null:
				_visual.trigger_attack_swing(is_backstab)
			var combat_noise: float = 5.8 if is_backstab else ShelterConstants.NOISE_RADIUS_COMBAT
			GameState.emit_noise(global_position, combat_noise, &"combat", survivor_id, 0.95)
			if _combat_target.has_method("receive_player_attack"):
				_combat_target.receive_player_attack(final_dmg, is_backstab, String(weapon.get("name", "拳头")), self)
			if not is_instance_valid(_combat_target) or (_combat_target.has_method("is_downed") and _combat_target.is_downed()):
				_combat_target = null
				state = State.IDLE
				_set_status("空闲")
		return

	# Approach target smoothly via NavGraph, periodically refreshing route if NPC moved
	_combat_repath_timer += delta
	if _path.is_empty() or _combat_repath_timer >= 0.45:
		_combat_repath_timer = 0.0
		var segs: Array[NavGraph.PathSegment] = _nav_graph.find_path(global_position, target_node.global_position)
		if segs.is_empty():
			_combat_target = null
			_ambush_from_hiding = false
			state = State.IDLE
			_set_status("空闲")
			return
		_path = segs
		var stealth_approach: bool = _ambush_from_hiding or (_combat_target.has_method("is_hostile") and not _combat_target.is_hostile())
		is_running = not stealth_approach

	_advance_along_path(delta)
	_emit_footstep_noise(delta)


func _advance_along_path(delta: float) -> void:
	var remaining_time: float = delta
	while remaining_time > 0.00001 and not _path.is_empty():
		var seg: NavGraph.PathSegment = _path[0]
		current_edge_type = seg.edge_type
		var speed: float = _get_segment_speed(seg.edge_type)
		var prev_pos: Vector3 = position
		var to_target: Vector3 = seg.to_pos - position
		var dist: float = to_target.length()

		if seg.edge_type == NavGraph.EdgeType.WALK:
			if to_target.x * facing_x < -0.01:
				_launch_time = -0.10
			# Start the turn before leaving the supporting foot. Integrate a
			# short acceleration ramp even if the simulation skips a frame.
			var t0 := _launch_time
			_launch_time = minf(0.1, t0 + remaining_time)
			var ramp := (pow(maxf(_launch_time, 0.0), 2) - pow(maxf(t0, 0.0), 2)) / 0.20
			var cruising := maxf(0.0, t0 + remaining_time - 0.1)
			var scale := clampf((ramp + cruising) / remaining_time, 0.0, 1.0)
			if _path.size() == 1 or _path[1].edge_type != NavGraph.EdgeType.WALK:
				scale = minf(scale, sqrt(dist / maxf(speed * 0.085, 0.001)))
			speed *= scale
		else:
			_launch_time = 0.0

		if absf(to_target.x) > 0.01:
			facing_x = 1.0 if to_target.x > 0.0 else -1.0

		var step_dist: float = speed * remaining_time
		if step_dist >= dist - 0.001:
			position = Vector3(seg.to_pos.x, seg.to_pos.y, ShelterConstants.PLAY_Z)
			if seg.edge_type == NavGraph.EdgeType.WALK:
				_check_door_passthrough(prev_pos, position)
			var used_time: float = dist / maxf(speed, 0.01)
			remaining_time = maxf(remaining_time - used_time, 0.0)
			_path.remove_at(0)
			if not _path.is_empty():
				current_edge_type = _path[0].edge_type
				if state == State.MOVING:
					_update_movement_status()
		else:
			var next_pos: Vector3 = position + to_target.normalized() * step_dist
			next_pos.z = ShelterConstants.PLAY_Z
			if seg.edge_type == NavGraph.EdgeType.WALK:
				_check_door_passthrough(prev_pos, next_pos)
			position = next_pos
			remaining_time = 0.0


func _step_movement(delta: float) -> void:
	if _path.is_empty():
		state = State.IDLE
		is_running = false
		_set_status("空闲")
		if is_instance_valid(_pending_interactable):
			_begin_pending_interaction()
		return

	_advance_along_path(delta)
	_emit_footstep_noise(delta)

	if _path.is_empty():
		is_running = false
		if is_instance_valid(_pending_interactable):
			_begin_pending_interaction()
		else:
			state = State.IDLE
			_set_status("空闲")


func _begin_pending_interaction() -> void:
	var target: InteractableBase = _pending_interactable
	var action_id: StringName = _pending_action_id
	_pending_interactable = null
	_pending_action_id = &"default"

	if not is_instance_valid(target) or not target.can_interact():
		state = State.IDLE
		_set_status("空闲")
		return

	if target.is_busy_by_other(survivor_id):
		GameState.emit_toast(target.get_bubble_world_pos() + Vector3(0.0, 0.45, 0.0), "另一名幸存者正在处理。", false)
		state = State.IDLE
		_set_status("空闲")
		return

	var dx: float = target.global_position.x - global_position.x
	if absf(dx) > 0.05:
		facing_x = 1.0 if dx > 0.0 else -1.0

	if target.begin_work_action(survivor_id, action_id):
		_active_interactable = target
		state = State.INTERACTING
		_set_status(target.get_work_status_text())
	else:
		state = State.IDLE
		_set_status("空闲")


func _step_interaction(delta: float) -> void:
	if not is_instance_valid(_active_interactable) or not _active_interactable.can_interact():
		_active_interactable = null
		state = State.IDLE
		_set_status("空闲")
		return

	var completed: bool = _active_interactable.update_work(delta, survivor_id, get_work_speed_multiplier())
	if completed:
		_active_interactable = null
		state = State.IDLE
		_set_status("空闲")


func _check_door_passthrough(prev_pos: Vector3, next_pos: Vector3) -> void:
	var floor_idx: int = _nav_graph.get_floor_index(next_pos.y)
	if floor_idx < 0:
		return
	var min_x: float = minf(prev_pos.x, next_pos.x) - 0.18
	var max_x: float = maxf(prev_pos.x, next_pos.x) + 0.18
	for item in GameState.get_all_interactables():
		if item is InteriorDoor:
			var door := item as InteriorDoor
			if door.floor_index == floor_idx and not door.is_open and not door.is_locked:
				if _pending_interactable == door:
					continue
				if door.global_position.x >= min_x and door.global_position.x <= max_x:
					door.auto_open_for_passage(false, survivor_id)


func _get_segment_speed(edge_type: NavGraph.EdgeType) -> float:
	var base_speed: float
	match edge_type:
		NavGraph.EdgeType.MANTLE:
			return 1.34
		NavGraph.EdgeType.DROP:
			return 1.79
		NavGraph.EdgeType.JUMP:
			return 2.28
		NavGraph.EdgeType.STAIR:
			base_speed = ShelterConstants.STAIR_RUN_SPEED if is_running else ShelterConstants.STAIR_WALK_SPEED
		NavGraph.EdgeType.LADDER:
			base_speed = ShelterConstants.LADDER_RUN_SPEED if is_running else ShelterConstants.LADDER_WALK_SPEED
		_:
			base_speed = ShelterConstants.RUN_SPEED if is_running else ShelterConstants.WALK_SPEED
	return base_speed * get_move_speed_multiplier()


func _update_movement_status() -> void:
	match current_edge_type:
		NavGraph.EdgeType.MANTLE:
			_set_status("攀上平台")
		NavGraph.EdgeType.DROP:
			_set_status("落地")
		NavGraph.EdgeType.JUMP:
			_set_status("跨越断口")
		NavGraph.EdgeType.STAIR:
			_set_status("上下楼梯")
		NavGraph.EdgeType.LADDER:
			_set_status("攀爬竖梯")
		_:
			_set_status("奔跑中" if is_running else ("轻步潜行" if GameState.is_night_scavenge_active() else "步行中"))


func _resolve_anim_mode() -> StringName:
	match state:
		State.MOVING:
			match current_edge_type:
				NavGraph.EdgeType.MANTLE:
					return &"mantle"
				NavGraph.EdgeType.DROP:
					return &"drop"
				NavGraph.EdgeType.JUMP:
					return &"jump"
				NavGraph.EdgeType.STAIR:
					return &"stair"
				NavGraph.EdgeType.LADDER:
					return &"ladder"
				_:
					if not is_running and GameState.is_night_scavenge_active():
						return &"crouch_walk"
					return &"run" if is_running else &"walk"
		State.INTERACTING:
			if is_instance_valid(_active_interactable):
				return _active_interactable.get_work_anim_mode()
			return &"work"
		State.COMBAT:
			if not _path.is_empty():
				match current_edge_type:
					NavGraph.EdgeType.STAIR:
						return &"stair"
					NavGraph.EdgeType.LADDER:
						return &"ladder"
					_:
						return &"run" if is_running else &"walk"
			return &"combat"
		_:
			return &"crouch" if GameState.is_night_scavenge_active() and not GameState.is_combat_mode() else &"idle"


func _set_status(new_status: String) -> void:
	status_label = new_status
	if is_inside_tree():
		GameState.survivor_state_changed.emit(survivor_id, status_label, is_busy())
