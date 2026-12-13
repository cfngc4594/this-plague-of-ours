class_name SoundWaveLayer
extends Control

## Noise feedback for the cutaway. Day impacts are visible in the open.
## At night, show the direction of nearby sounds behind the fog.
## - Behind-Wall RED / ORANGE-RED expanding sound wave rings whenever an NPC moves, opens a door,
##   or shouts inside a Fog-of-War occluded room (UNEXPLORED / EXPLORED_DIM) so the player can
##   track unseen threats by ear!
## - Restrained GREY-WHITE expanding ripples at the player's feet whenever the player generates
##   loud noise (running, crowbar prying, rubble clearing, combat).

var _camera: Camera3D
var _red_waves: Array[Dictionary] = []
var _player_waves: Array[Dictionary] = []

## Deterministic counters exposed for automated verification
var total_red_waves_emitted: int = 0
var total_player_waves_emitted: int = 0


func setup(p_camera: Camera3D) -> void:
	_camera = p_camera
	GameState.noise_emitted.connect(_on_noise_emitted)


func _exit_tree() -> void:
	if GameState.noise_emitted.is_connected(_on_noise_emitted):
		GameState.noise_emitted.disconnect(_on_noise_emitted)


func clear_waves() -> void:
	_red_waves.clear()
	_player_waves.clear()
	total_red_waves_emitted = 0
	total_player_waves_emitted = 0
	queue_redraw()


func get_active_red_waves() -> Array[Dictionary]:
	return _red_waves


func get_active_player_waves() -> Array[Dictionary]:
	return _player_waves


func _on_noise_emitted(world_pos: Vector3, radius: float, source_kind: StringName, source_id: StringName, intensity: float) -> void:
	if not GameState.noise_enabled():
		return

	var is_npc_source := source_kind in [&"npc", &"call", &"impact"]
	if source_kind == &"combat" and source_id != GameState.night_scavenger_id:
		is_npc_source = true

	if is_npc_source:
		# At home every actor is already visible. Reserve red ripples for
		# impacts and calls so that quiet footsteps do not flood the screen.
		if not GameState.is_night_scavenge_active() and source_kind == &"npc":
			return
		var visible_in_fog: bool = false
		if is_instance_valid(GameState.active_fog_manager) and GameState.active_fog_manager.has_method("is_world_point_visible"):
			visible_in_fog = GameState.active_fog_manager.is_world_point_visible(world_pos)
		if not visible_in_fog:
			_red_waves.append({
				"world_pos": world_pos + Vector3(0.0, 0.96, 0.0),
				"radius": radius,
				"intensity": clampf(intensity, 0.35, 1.0),
				"source_id": source_id,
				"age": 0.0,
				"lifetime": 1.35,
			})
			total_red_waves_emitted += 1
			queue_redraw()
		return

	# Player / player-combat loud noise -> restrained grey-white foot ripple
	if radius >= ShelterConstants.PLAYER_AMBIENT_WAVE_THRESHOLD:
		_player_waves.append({
			"world_pos": world_pos + Vector3(0.0, 0.12, 0.0),
			"radius": radius,
			"intensity": clampf(intensity, 0.35, 1.0),
			"age": 0.0,
			"lifetime": 0.85,
		})
		total_player_waves_emitted += 1
		queue_redraw()


func _process(delta: float) -> void:
	step_visuals(delta)


func step_visuals(delta: float) -> void:
	var dirty: bool = false
	for i in range(_red_waves.size() - 1, -1, -1):
		_red_waves[i]["age"] += delta
		if float(_red_waves[i]["age"]) >= float(_red_waves[i]["lifetime"]):
			_red_waves.remove_at(i)
		dirty = true
	for i in range(_player_waves.size() - 1, -1, -1):
		_player_waves[i]["age"] += delta
		if float(_player_waves[i]["age"]) >= float(_player_waves[i]["lifetime"]):
			_player_waves.remove_at(i)
		dirty = true
	if dirty:
		queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_camera) or not GameState.noise_enabled():
		return

	# 1. Restrained grey-white player noise ripples at feet
	for pw in _player_waves:
		var wp: Vector3 = pw["world_pos"]
		if _camera.is_position_behind(wp):
			continue
		var sp: Vector2 = _camera.unproject_position(wp)
		var t: float = clampf(float(pw["age"]) / float(pw["lifetime"]), 0.0, 1.0)
		var ease_t: float = 1.0 - pow(1.0 - t, 2.0)
		var max_r: float = clampf(float(pw["radius"]) * 6.2, 26.0, 68.0)
		var alpha: float = (1.0 - t) * 0.42 * float(pw["intensity"])

		var col1 := Color(0.86, 0.88, 0.90, alpha)
		draw_arc(sp, lerpf(6.0, max_r, ease_t), 0.0, TAU, 34, col1, 1.8, true)
		if t > 0.16:
			var t2: float = clampf((t - 0.16) / 0.84, 0.0, 1.0)
			var col2 := Color(0.80, 0.82, 0.85, (1.0 - t2) * 0.26)
			draw_arc(sp, lerpf(4.0, max_r * 0.72, t2), 0.0, TAU, 28, col2, 1.3, true)

	# 2. Impacts and off-screen sounds.
	for rw in _red_waves:
		var wp: Vector3 = rw["world_pos"]
		if _camera.is_position_behind(wp):
			continue
		var sp: Vector2 = _camera.unproject_position(wp)
		var t: float = clampf(float(rw["age"]) / float(rw["lifetime"]), 0.0, 1.0)
		var ease_t: float = 1.0 - pow(1.0 - t, 2.2)
		var inten: float = float(rw["intensity"])
		var max_r: float = lerpf(38.0, 64.0, clampf(inten, 0.0, 1.0))

		# Soft dark-crimson pulsing epicenter glow
		var core_alpha: float = (1.0 - t) * 0.52 * inten
		draw_circle(sp, lerpf(9.0, 3.0, t), Color(0.94, 0.24, 0.14, core_alpha))
		draw_circle(sp, lerpf(4.2, 1.6, t), Color(1.0, 0.48, 0.22, core_alpha * 1.15))

		# Outer expanding deep crimson ring
		var r1: float = lerpf(8.0, max_r, ease_t)
		var c1 := Color(0.88, 0.18, 0.12, (1.0 - t) * 0.88 * inten)
		draw_arc(sp, r1, 0.0, TAU, 40, c1, 2.8, true)

		# Mid orange-red trailing wave ring
		var t2: float = clampf((t - 0.12) / 0.88, 0.0, 1.0)
		if t > 0.12:
			var r2: float = lerpf(6.0, max_r * 0.78, 1.0 - pow(1.0 - t2, 2.0))
			var c2 := Color(0.96, 0.36, 0.16, (1.0 - t2) * 0.76 * inten)
			draw_arc(sp, r2, 0.0, TAU, 36, c2, 2.1, true)

		# Inner jagged acoustic pulse arc
		var t3: float = clampf((t - 0.26) / 0.74, 0.0, 1.0)
		if t > 0.26:
			var r3: float = lerpf(4.0, max_r * 0.52, t3)
			var c3 := Color(0.98, 0.50, 0.22, (1.0 - t3) * 0.62 * inten)
			draw_arc(sp, r3, 0.0, TAU, 28, c3, 1.6, true)
