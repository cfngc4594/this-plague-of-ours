class_name NightNpcAgent
extends Node3D

## Night Scavenging NPC with cross-floor NavGraph movement, 4-state stealth/conflict AI,
## strict RoomFogManager visibility gating, behind-wall noise emission, and persistent downed loot.
##
## AI States:
## - PATROL:     Walks configured cross-floor patrol waypoints, pauses briefly to look around.
## - SUSPICIOUS: Heard player/combat noise within propagation radius; walks to investigate & pushes
##               open closed unlocked doors along the path.
## - ALERT:      (Cautious squatters) Spotted intruder in open sightline; shouts warning & keeps watch
##               before escalating to HOSTILE if player lingers, steals in front of them, or attacks.
## - HOSTILE:    Actively chases player across floors via NavGraph and strikes in melee range.
## - DOWNED:     HP reached 0; lies collapsed on the floor and leaves persistent lootable pack.

enum AiState {
	PATROL = 0,
	SUSPICIOUS = 1,
	ALERT = 2,
	HOSTILE = 3,
	DOWNED = 4,
}

var npc_id: StringName = &""
var display_name: String = "陌生人"
var faction: StringName = &"hostile" # &"cautious" or &"hostile"
var max_hp: float = 80.0
var hp: float = 80.0
var damage: float = 20.0
var weapon_id: StringName = &"crowbar"
var loot: Dictionary = {}

var ai_state: AiState = AiState.PATROL
var facing_x: float = -1.0
var current_edge_type: NavGraph.EdgeType = NavGraph.EdgeType.WALK
var current_room_id: String = ""
var is_visible_in_fog: bool = false

var _nav_graph: NavGraph
var _visual: NightNpcVisual
var _patrol_points: Array[Dictionary] = []
var _patrol_index: int = 0
var _patrol_wait_timer: float = 0.0
var _path: Array[NavGraph.PathSegment] = []

var _investigate_target := Vector3.ZERO
var _suspicious_scan_timer: float = 0.0
var _suspicious_turn_timer: float = 0.0
var _warn_timer: float = 0.0
var _sight_lost_timer: float = 0.0
var _chase_repath_timer: float = 0.0
var _attack_cooldown: float = 0.0
var _footstep_noise_timer: float = 0.0
var _voice_noise_cooldown: float = 0.0
var _harmed_by_player_recorded: bool = false


func setup(config: Dictionary, nav_graph: NavGraph, persisted_state: Dictionary = {}) -> void:
	npc_id = StringName(config["id"])
	display_name = String(config.get("name", String(npc_id)))
	faction = StringName(config.get("faction", &"hostile"))
	max_hp = float(config.get("max_hp", 80.0))
	hp = max_hp
	damage = float(config.get("damage", 20.0))
	weapon_id = StringName(config.get("weapon_id", &"crowbar"))
	loot = (config.get("loot", {}) as Dictionary).duplicate(true)
	facing_x = float(config.get("facing", -1.0))
	_nav_graph = nav_graph

	name = "NightNpc_%s" % String(npc_id)

	_patrol_points.clear()
	for pt in config.get("patrol_points", []):
		_patrol_points.append({
			"floor": int(pt.get("floor", 0)),
			"x": float(pt.get("x", 0.0)),
			"wait": float(pt.get("wait", 1.8)),
		})

	var spawn_floor: int = int(config.get("floor", 0))
	var spawn_x: float = float(config.get("x", 0.0))
	var starts_alive: bool = true

	if not persisted_state.is_empty():
		starts_alive = bool(persisted_state.get("alive", true))
		hp = float(persisted_state.get("hp", max_hp))
		if not starts_alive or hp <= 0.0:
			starts_alive = false
			hp = 0.0
			spawn_floor = int(persisted_state.get("downed_floor", spawn_floor))
			spawn_x = float(persisted_state.get("downed_x", spawn_x))

	var fy: float = GameState.get_floor_y(spawn_floor)
	position = Vector3(_nav_graph.clamp_x_for_floor(spawn_x, spawn_floor), fy, ShelterConstants.PLAY_Z)

	_visual = $Visual
	_visual.build(
		config.get("coat_color", Color(0.24, 0.20, 0.20)),
		config.get("accent_color", Color(0.80, 0.28, 0.20)),
		faction,
		weapon_id
	)
	var rim := CharacterRigAdapter.outline(_visual.get_node("RigRoot"))
	if faction == &"infected":
		rim.set_shader_parameter("infected", true)
		rim.set_shader_parameter("focus", 0.70)
	_visual.snap_facing(facing_x)

	if not starts_alive:
		ai_state = AiState.DOWNED
		_visual.snap_downed_pose()
	else:
		ai_state = AiState.PATROL
		_patrol_wait_timer = 0.65

	GameState.noise_emitted.connect(_on_noise_emitted)
	GameState.room_visibility_changed.connect(refresh_fog_visibility)
	GameState.player_loot_activity_spotted_check.connect(_on_player_loot_activity)

	GameState.register_npc(self)
	refresh_fog_visibility()


## Only for continuing the same outing. Subsequent visits use the usual
## location records for health and population, not yesterday's patrols.
func capture_presence() -> Dictionary:
	return {
		"x": position.x, "y": position.y, "facing": facing_x, "state": ai_state,
		"patrol": _patrol_index, "wait": _patrol_wait_timer,
		"target_x": _investigate_target.x, "target_y": _investigate_target.y,
		"investigating": not _path.is_empty(), "scan": _suspicious_scan_timer,
		"warning": _warn_timer, "out_of_sight": _sight_lost_timer,
		"cooldown": _attack_cooldown, "harm_recorded": _harmed_by_player_recorded,
	}


func restore_presence(data: Dictionary) -> void:
	position = _nav_graph.resume_point(float(data.get("x", position.x)), float(data.get("y", position.y)))
	facing_x = float(data.get("facing", facing_x))
	_visual.snap_facing(facing_x)
	ai_state = clampi(int(data.get("state", 0)), AiState.PATROL, AiState.HOSTILE) as AiState
	_patrol_index = clampi(int(data.get("patrol", 0)), 0, maxi(0, _patrol_points.size() - 1))
	_patrol_wait_timer = float(data.get("wait", 0.0))
	_suspicious_scan_timer = float(data.get("scan", 0.0))
	_warn_timer = float(data.get("warning", 0.0))
	_sight_lost_timer = float(data.get("out_of_sight", 0.0))
	_attack_cooldown = float(data.get("cooldown", 0.0))
	_harmed_by_player_recorded = bool(data.get("harm_recorded", false))
	_investigate_target = Vector3(data.get("target_x", position.x), data.get("target_y", position.y), ShelterConstants.PLAY_Z)
	if ai_state == AiState.SUSPICIOUS and data.get("investigating", false):
		_plot_path_to(_investigate_target)


func _exit_tree() -> void:
	if GameState.noise_emitted.is_connected(_on_noise_emitted):
		GameState.noise_emitted.disconnect(_on_noise_emitted)
	if GameState.room_visibility_changed.is_connected(refresh_fog_visibility):
		GameState.room_visibility_changed.disconnect(refresh_fog_visibility)
	if GameState.player_loot_activity_spotted_check.is_connected(_on_player_loot_activity):
		GameState.player_loot_activity_spotted_check.disconnect(_on_player_loot_activity)


func is_downed() -> bool:
	return ai_state == AiState.DOWNED


func is_hostile() -> bool:
	return ai_state == AiState.HOSTILE


func is_alert_or_hostile() -> bool:
	return ai_state == AiState.ALERT or ai_state == AiState.HOSTILE


func is_cautious_faction() -> bool:
	return faction == &"cautious"


func get_state_label() -> String:
	match ai_state:
		AiState.PATROL:
			return "巡逻"
		AiState.SUSPICIOUS:
			return "警惕调查"
		AiState.ALERT:
			return "警告驱离"
		AiState.HOSTILE:
			return "敌对追击"
		AiState.DOWNED:
			return "已击倒"
		_:
			return ""


func head_position() -> Vector3:
	var adapter := _visual.get_rig_adapter()
	if is_instance_valid(adapter):
		return adapter.get_visual_head()
	return global_position + Vector3.UP * 1.8


func get_bubble_world_pos() -> Vector3:
	return $BubbleAnchor.global_position


func get_visual_node() -> NightNpcVisual:
	return _visual


## Strict RoomFogManager visibility sync: hides 3D entity in fogged rooms, shows immediately on peek/same room!
func refresh_fog_visibility() -> void:
	var fog: Node = GameState.active_fog_manager
	if not is_instance_valid(fog) or not (fog is RoomFogManager):
		is_visible_in_fog = true
		if _visual != null:
			_visual.visible = true
		return

	var rfm := fog as RoomFogManager
	var floor_idx: int = _nav_graph.get_floor_index(position.y) if _nav_graph != null else 0
	if floor_idx >= 0:
		current_room_id = rfm.find_room_at(position.x, floor_idx)
		is_visible_in_fog = rfm.is_room_visible(current_room_id)
	else:
		# Mid-stair / mid-ladder: visible if either nearest lower or upper landing room is visible
		var f_lo: int = 0
		var f_hi: int = 0
		for i in range(GameState.active_floor_levels.size()):
			if GameState.active_floor_levels[i] <= position.y:
				f_lo = i
			if GameState.active_floor_levels[i] >= position.y:
				f_hi = i
				break
		var r_lo: String = rfm.find_room_at(position.x, f_lo)
		var r_hi: String = rfm.find_room_at(position.x, f_hi)
		current_room_id = r_lo if not r_lo.is_empty() else r_hi
		is_visible_in_fog = rfm.is_room_visible(r_lo) or rfm.is_room_visible(r_hi)

	if _visual != null:
		_visual.visible = is_visible_in_fog


## Direct visual line-of-sight check IGNORING whether the target is hidden in an alcove
## (used when checking if an NPC witnessed the player ducking into a HidingAlcove).
func can_see_target_unhidden(target: Node3D) -> bool:
	if is_downed() or not is_instance_valid(target):
		return false
	# Must be on same floor
	if absf(global_position.y - target.global_position.y) > 0.45:
		return false
	var dx: float = target.global_position.x - global_position.x
	if absf(dx) > ShelterConstants.NPC_VISION_RANGE:
		return false
	# Must be facing target (or practically colliding within 0.38m)
	if dx * facing_x < -0.38:
		return false
	# Closed partition doors block line-of-sight cleanly via RoomFogManager adjacency!
	var fog: Node = GameState.active_fog_manager
	if is_instance_valid(fog) and fog is RoomFogManager:
		var rfm := fog as RoomFogManager
		var f_idx: int = _nearest_floor_index(position.y)
		var my_room: String = rfm.find_room_at(global_position.x, f_idx)
		var tgt_room: String = rfm.find_room_at(target.global_position.x, f_idx)
		if not rfm.are_rooms_connected_open(my_room, tgt_room):
			return false
	return true


## Full stealth-aware sight detection: respects HidingAlcove invisibility!
func can_detect_player(player: SurvivorAgent) -> bool:
	if not is_instance_valid(player):
		return false
	if player.is_hiding_undetected():
		return false
	return can_see_target_unhidden(player)


func _on_noise_emitted(world_pos: Vector3, radius: float, source_kind: StringName, _source_id: StringName, _intensity: float) -> void:
	if is_downed() or source_kind == &"npc":
		return
	var dist: float = global_position.distance_to(world_pos)
	if dist > radius:
		return
	if ai_state == AiState.HOSTILE:
		_investigate_target = world_pos
		return
	if ai_state == AiState.ALERT:
		# Already confronting player directly
		return
	# Enter SUSPICIOUS and walk to investigate noise origin!
	var was_patrol: bool = (ai_state == AiState.PATROL)
	ai_state = AiState.SUSPICIOUS
	_investigate_target = Vector3(world_pos.x, _nav_graph.snap_y_to_floor(world_pos.y), ShelterConstants.PLAY_Z)
	_suspicious_scan_timer = 3.2
	_suspicious_turn_timer = 0.9
	_plot_path_to(_investigate_target)
	if was_patrol and _voice_noise_cooldown <= 0.0:
		_voice_noise_cooldown = 1.6
		AudioManager.play_sfx(&"npc_alert", -5.0, 0.04, 0.65)
		GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_NPC_VOICE, &"npc", npc_id, 0.85)
		if is_visible_in_fog:
			GameState.speech_requested.emit(self, "嗯？什么声音？", &"speech")


func _on_player_loot_activity(_world_pos: Vector3, _floor_idx: int) -> void:
	if is_downed() or not is_cautious_faction():
		return
	var player: SurvivorAgent = _get_active_scavenger()
	if player != null and can_detect_player(player):
		ai_state = AiState.HOSTILE
		_sight_lost_timer = 0.0
		AudioManager.play_sfx(&"npc_alert", -2.0, 0.04, 0.65)
		GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_NPC_VOICE, &"npc", npc_id, 0.95)
		if is_visible_in_fog:
			GameState.speech_requested.emit(self, "别碰我的东西！", &"speech")


func receive_player_attack(dmg: float, is_backstab: bool, weapon_name: String, attacker: SurvivorAgent) -> void:
	if is_downed():
		return

	var will_kill: bool = (hp - dmg <= 0.0)
	hp = maxf(hp - dmg, 0.0)

	# Moral consequence: harming/killing a cautious non-raider squatter hurts survivor mood!
	if is_cautious_faction():
		if will_kill:
			GameState.record_harm_on_npc(true, true)
		elif not _harmed_by_player_recorded:
			_harmed_by_player_recorded = true
			GameState.record_harm_on_npc(true, false)
	elif will_kill:
		GameState.record_harm_on_npc(false, true)

	if _visual != null:
		_visual.trigger_hit_flash()
	if is_backstab:
		AudioManager.play_sfx(&"backstab_hit", 0.5, 0.05, 0.08)
	else:
		AudioManager.play_sfx(&"melee_hit", -1.0, 0.07, 0.08)

	var hit_msg: String
	if is_backstab:
		hit_msg = "背刺伏击！%s重创 %s -%d" % [weapon_name, display_name, int(round(dmg))]
	else:
		hit_msg = "%s击中 %s -%d" % [weapon_name, display_name, int(round(dmg))]
	GameState.emit_toast(global_position + Vector3(0.0, 2.05, 0.0), hit_msg, true)

	if GameState.run_state != null and GameState.active_location_id != &"":
		GameState.run_state.set_location_npc_hp(GameState.active_location_id, npc_id, hp)

	if hp <= 0.0:
		_enter_downed_state()
		return

	# Survived hit -> turn toward attacker and escalate immediately to HOSTILE!
	if is_instance_valid(attacker):
		var dx: float = attacker.global_position.x - global_position.x
		if absf(dx) > 0.02:
			facing_x = 1.0 if dx > 0.0 else -1.0
	ai_state = AiState.HOSTILE
	_sight_lost_timer = 0.0
	_chase_repath_timer = 0.0
	GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_NPC_VOICE, &"npc", npc_id, 1.0)


func _enter_downed_state() -> void:
	ai_state = AiState.DOWNED
	hp = 0.0
	_path.clear()
	if _visual != null:
		_visual.snap_downed_pose()

	var f_idx: int = _nearest_floor_index(position.y)
	var fy: float = GameState.get_floor_y(f_idx)
	position.y = fy
	var loc_id: StringName = GameState.active_location_id
	var bundle_cid: StringName = &""
	if GameState.run_state != null and loc_id != &"":
		bundle_cid = GameState.run_state.mark_location_npc_downed(loc_id, npc_id, display_name, f_idx, position.x, loot)

	if is_visible_in_fog or not (GameState.run_state and GameState.run_state.outbreak):
		GameState.emit_toast(global_position + Vector3(0.0, 1.95, 0.0), "%s已倒下！" % display_name, true)
	if bundle_cid != &"" and GameState.run_state != null and GameState.run_state.has_world_container_loot(bundle_cid, loc_id):
		GameState.npc_downed.emit(npc_id, bundle_cid, "%s的随身物资" % display_name, f_idx, Vector3(position.x, fy, -0.38))


func _process(delta: float) -> void:
	if not GameState.is_clock_running() or not GameState.is_night_scavenge_active():
		return
	step_simulation(delta * GameState.time_scale)


## Deterministic AI simulation tick (called by _process and directly verifiable in headless tests).
func step_simulation(delta: float) -> void:
	if not GameState.is_night_scavenge_active():
		return
	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	if _voice_noise_cooldown > 0.0:
		_voice_noise_cooldown = maxf(_voice_noise_cooldown - delta, 0.0)

	if ai_state == AiState.DOWNED:
		refresh_fog_visibility()
		if _visual != null:
			_visual.update_animation(delta, &"downed", facing_x, false)
		return

	var player: SurvivorAgent = _get_active_scavenger()
	var sees_player: bool = (player != null and can_detect_player(player))

	if sees_player:
		_sight_lost_timer = 0.0
		var dx: float = player.global_position.x - global_position.x
		if absf(dx) > 0.05:
			facing_x = 1.0 if dx > 0.0 else -1.0
		if ai_state == AiState.PATROL or ai_state == AiState.SUSPICIOUS:
			if faction == &"hostile":
				ai_state = AiState.HOSTILE
				_chase_repath_timer = 0.0
				_emit_alert_bark("%s：发现入侵者！别想跑！" % display_name, true)
			else:
				ai_state = AiState.ALERT
				_warn_timer = ShelterConstants.NPC_CAUTIOUS_WARN_DURATION
				_emit_alert_bark("%s：站住！这是我的地方，立刻离开！" % display_name, true)

	match ai_state:
		AiState.PATROL:
			_step_patrol(delta)
		AiState.SUSPICIOUS:
			_step_suspicious(delta)
		AiState.ALERT:
			_step_alert(delta, player, sees_player)
		AiState.HOSTILE:
			_step_hostile(delta, player, sees_player)

	if not GameState.is_night_scavenge_active() or is_queued_for_deletion():
		return

	position.z = ShelterConstants.PLAY_Z
	refresh_fog_visibility()

	if _visual != null:
		var is_fast: bool = (ai_state == AiState.HOSTILE and not _path.is_empty())
		_visual.update_animation(delta, _resolve_anim_mode(), facing_x, is_fast,
			_path[0] if not _path.is_empty() else null)


func _step_patrol(delta: float) -> void:
	if _patrol_points.is_empty():
		return
	if not _path.is_empty():
		_advance_path(delta, ShelterConstants.NPC_PATROL_SPEED)
		_emit_npc_footstep(delta, false)
		return

	if _patrol_wait_timer > 0.0:
		_patrol_wait_timer -= delta
		return

	var pt: Dictionary = _patrol_points[_patrol_index]
	var fy: float = GameState.get_floor_y(int(pt["floor"]))
	var target := Vector3(float(pt["x"]), fy, ShelterConstants.PLAY_Z)
	if global_position.distance_to(target) <= 0.25:
		_patrol_wait_timer = float(pt.get("wait", 1.8))
		_patrol_index = (_patrol_index + 1) % _patrol_points.size()
		# Look toward the next waypoint briefly while scanning
		var next_pt: Dictionary = _patrol_points[_patrol_index]
		var ndx: float = float(next_pt["x"]) - position.x
		if absf(ndx) > 0.1:
			facing_x = 1.0 if ndx > 0.0 else -1.0
		return

	if not _plot_path_to(target):
		# Waypoint blocked by locked door -> skip smoothly to next waypoint
		_patrol_index = (_patrol_index + 1) % _patrol_points.size()
		_patrol_wait_timer = 1.2


func _step_suspicious(delta: float) -> void:
	if not _path.is_empty():
		_advance_path(delta, ShelterConstants.NPC_INVESTIGATE_SPEED)
		_emit_npc_footstep(delta, false)
		return

	_suspicious_scan_timer -= delta
	_suspicious_turn_timer -= delta
	if _suspicious_turn_timer <= 0.0:
		_suspicious_turn_timer = 1.05
		facing_x = -facing_x
		if _voice_noise_cooldown <= 0.0:
			_voice_noise_cooldown = 2.0
			GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_NPC_VOICE * 0.8, &"npc", npc_id, 0.72)

	if _suspicious_scan_timer <= 0.0:
		ai_state = AiState.PATROL
		_patrol_wait_timer = 0.6


func _step_alert(delta: float, player: SurvivorAgent, sees_player: bool) -> void:
	if player == null:
		ai_state = AiState.PATROL
		return

	if not sees_player:
		_sight_lost_timer += delta
		if _sight_lost_timer >= 1.6:
			ai_state = AiState.SUSPICIOUS
			_suspicious_scan_timer = 2.2
			_path.clear()
		return

	# Cautious squatter keeps a tense standoff distance while shouting warnings
	var dist_x: float = absf(player.global_position.x - global_position.x)
	if dist_x > 2.6:
		_chase_repath_timer -= delta
		if _path.is_empty() or _chase_repath_timer <= 0.0:
			_chase_repath_timer = 0.55
			var standoff_x: float = player.global_position.x - (1.8 if player.global_position.x > global_position.x else -1.8)
			_plot_path_to(Vector3(standoff_x, global_position.y, ShelterConstants.PLAY_Z))
		if not _path.is_empty():
			_advance_path(delta, ShelterConstants.NPC_INVESTIGATE_SPEED)
			_emit_npc_footstep(delta, false)
	else:
		_path.clear()

	_warn_timer -= delta
	if _warn_timer <= 0.0:
		ai_state = AiState.HOSTILE
		_chase_repath_timer = 0.0
		_emit_alert_bark("%s：我警告过你了！滚出去！" % display_name, true)


func _step_hostile(delta: float, player: SurvivorAgent, sees_player: bool) -> void:
	if player == null:
		ai_state = AiState.PATROL
		return

	if sees_player:
		_investigate_target = player.global_position
	else:
		_sight_lost_timer += delta
		if _sight_lost_timer >= 7.5:
			ai_state = AiState.SUSPICIOUS
			_suspicious_scan_timer = 2.6
			_path.clear()
			return

	var same_floor: bool = absf(global_position.y - player.global_position.y) <= 0.40
	var dist_x: float = absf(global_position.x - player.global_position.x)
	if same_floor and dist_x <= ShelterConstants.NPC_MELEE_RANGE and sees_player:
		_path.clear()
		if _attack_cooldown <= 0.0:
			_attack_cooldown = ShelterConstants.NPC_ATTACK_COOLDOWN
			if _visual != null:
				_visual.trigger_attack_swing()
			GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_COMBAT, &"combat", npc_id, 1.0)
			GameState.apply_damage_to_night_scavenger(damage, display_name)
		return

	# Chase across floors via NavGraph
	_chase_repath_timer -= delta
	if _path.is_empty() or _chase_repath_timer <= 0.0:
		_chase_repath_timer = 0.35
		var target_pos: Vector3 = player.global_position if sees_player else _investigate_target
		if not _plot_path_to(target_pos) and not sees_player:
			ai_state = AiState.SUSPICIOUS
			_suspicious_scan_timer = 2.4
			return

	if not _path.is_empty():
		_advance_path(delta, ShelterConstants.NPC_CHASE_SPEED)
		_emit_npc_footstep(delta, true)


func _emit_alert_bark(text: String, _accent: bool) -> void:
	AudioManager.play_sfx(&"npc_alert", -2.0, 0.04, 0.65)
	GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_NPC_VOICE, &"npc", npc_id, 0.95)
	if is_visible_in_fog:
		GameState.speech_requested.emit(self, text.trim_prefix(display_name + "："), &"speech")


func _emit_npc_footstep(delta: float, chasing: bool) -> void:
	var interval: float = 0.36 if chasing else 0.58
	_footstep_noise_timer += delta
	if _footstep_noise_timer >= interval:
		_footstep_noise_timer = 0.0
		var rad: float = ShelterConstants.NOISE_RADIUS_NPC_MOVE * (1.35 if chasing else 1.0)
		GameState.emit_noise(global_position, rad, &"npc", npc_id, 0.82 if chasing else 0.65)
		_play_npc_step(chasing)


func _play_npc_step(chasing: bool) -> void:
	var player: SurvivorAgent = _get_active_scavenger()
	if player != null:
		var dist: float = global_position.distance_to(player.global_position)
		if dist <= 11.5:
			var sfx_id: StringName = &"step_run" if chasing else &"step_walk"
			if current_edge_type == NavGraph.EdgeType.STAIR:
				sfx_id = &"step_stair"
			elif current_edge_type == NavGraph.EdgeType.LADDER:
				sfx_id = &"step_ladder"
			var atten_db: float = lerpf(-8.5, -20.0, clampf(dist / 11.5, 0.0, 1.0))
			AudioManager.play_sfx(sfx_id, atten_db, 0.06, 0.16, global_position)


func _plot_path_to(target_pos: Vector3) -> bool:
	if _nav_graph == null:
		return false
	var segs: Array[NavGraph.PathSegment] = _nav_graph.find_path(global_position, target_pos)
	if segs.is_empty():
		_path.clear()
		return false
	_path = segs
	current_edge_type = _path[0].edge_type
	return true


func _advance_path(delta: float, walk_speed: float) -> void:
	var remaining_time: float = delta
	while remaining_time > 0.00001 and not _path.is_empty():
		var seg: NavGraph.PathSegment = _path[0]
		current_edge_type = seg.edge_type
		var speed: float = walk_speed
		if seg.edge_type == NavGraph.EdgeType.STAIR:
			speed = minf(ShelterConstants.STAIR_RUN_SPEED, walk_speed * ShelterConstants.STAIR_WALK_SPEED / ShelterConstants.WALK_SPEED)
		elif seg.edge_type == NavGraph.EdgeType.LADDER:
			speed = minf(ShelterConstants.LADDER_RUN_SPEED, walk_speed * ShelterConstants.LADDER_WALK_SPEED / ShelterConstants.WALK_SPEED)

		var prev_pos: Vector3 = position
		var to_target: Vector3 = seg.to_pos - position
		var dist: float = to_target.length()
		if absf(to_target.x) > 0.01:
			facing_x = 1.0 if to_target.x > 0.0 else -1.0

		var step_dist: float = speed * remaining_time
		if step_dist >= dist - 0.001:
			position = Vector3(seg.to_pos.x, seg.to_pos.y, ShelterConstants.PLAY_Z)
			if seg.edge_type == NavGraph.EdgeType.WALK:
				_check_door_passthrough(prev_pos, position)
			remaining_time = maxf(remaining_time - dist / maxf(speed, 0.01), 0.0)
			_path.remove_at(0)
			if not _path.is_empty():
				current_edge_type = _path[0].edge_type
		else:
			var next_pos: Vector3 = position + to_target.normalized() * step_dist
			next_pos.z = ShelterConstants.PLAY_Z
			if seg.edge_type == NavGraph.EdgeType.WALK:
				_check_door_passthrough(prev_pos, next_pos)
			position = next_pos
			remaining_time = 0.0


func _check_door_passthrough(prev_pos: Vector3, next_pos: Vector3) -> void:
	var floor_idx: int = _nav_graph.get_floor_index(next_pos.y)
	if floor_idx < 0:
		return
	var min_x: float = minf(prev_pos.x, next_pos.x) - 0.22
	var max_x: float = maxf(prev_pos.x, next_pos.x) + 0.22
	for item in GameState.get_all_interactables():
		if item is InteriorDoor:
			var door := item as InteriorDoor
			if door.floor_index == floor_idx and not door.is_open and not door.is_locked:
				if door.global_position.x >= min_x and door.global_position.x <= max_x:
					door.auto_open_for_passage(true, npc_id)


func _get_active_scavenger() -> SurvivorAgent:
	var s: Node = GameState.get_survivor(GameState.night_scavenger_id)
	if is_instance_valid(s) and s is SurvivorAgent:
		return s as SurvivorAgent
	return null


func _nearest_floor_index(y: float) -> int:
	var best_f: int = 0
	var best_dy: float = INF
	for i in range(GameState.active_floor_levels.size()):
		var dy: float = absf(y - GameState.active_floor_levels[i])
		if dy < best_dy:
			best_dy = dy
			best_f = i
	return best_f


func _resolve_anim_mode() -> StringName:
	if ai_state == AiState.DOWNED:
		return &"downed"
	if not _path.is_empty():
		match current_edge_type:
			NavGraph.EdgeType.STAIR:
				return &"stair"
			NavGraph.EdgeType.LADDER:
				return &"ladder"
			_:
				return &"run" if ai_state == AiState.HOSTILE else &"walk"
	if ai_state == AiState.HOSTILE:
		return &"combat"
	if ai_state == AiState.ALERT or ai_state == AiState.SUSPICIOUS:
		return &"alert"
	return &"idle"
