class_name GameFlow
extends Node

## Coordinates transitions. WorldRoot owns the nodes, GameState owns the
## session, and the camera/HUD/environment survive every area replacement.
@onready var commands: PlayerCommands = $Commands
var active_save_path := SaveManager.DEFAULT_SAVE_PATH
var _world: WorldRoot
var _environment: AreaEnvironment
var _camera: ShelterCamera
var _hud: ShelterHud
var _transitioning := false


func start(
	world: WorldRoot, environment: AreaEnvironment, camera: ShelterCamera,
	hud: ShelterHud, skip_autoload: bool
) -> void:
	_world = world
	_environment = environment
	_camera = camera
	_hud = hud
	var loaded: RunState
	if not skip_autoload:
		loaded = SaveManager.load_run(active_save_path)
	if loaded != null:
		GameState.load_run_state(loaded)
	else:
		GameState.reset_runtime(true)

	_hud.save_path = active_save_path
	_hud.setup(_camera, null)
	commands.setup(_world, _camera, _hud)
	_hud.overnight_confirmed.connect(confirm_overnight)
	_hud.night_scavenge_started.connect(enter_night_scavenge)
	_hud.morning_continued.connect(_on_morning_continued)
	_hud.restart_game_requested.connect(start_new_run)
	_hud.new_run_mode_requested.connect(start_new_run)
	_hud.endless_mode_requested.connect(_on_endless_mode_requested)
	_hud.load_save_pressed.connect(func() -> void: reload_from_save(active_save_path))
	_hud.new_game_pressed.connect(start_new_run)
	GameState.night_evacuation_triggered.connect(_on_night_evacuation_triggered)
	GameState.night_scavenger_died.connect(_on_night_scavenger_died)
	_enter_shelter()
	if GameState.is_overnight_active:
		return

	var selected: Node = GameState.get_selected_survivor()
	if selected is Node3D:
		var welcome: String = (
			"已读取存档：第 %d 天。" % GameState.run_state.day
			if loaded != null
			else "第 1 天。搜集物资、在工作台建造床、炉灶与撬锁工具，入夜后外出拾荒。"
		)
		GameState.emit_toast((selected as Node3D).global_position + Vector3(0.0, 2.0, 0.0), welcome, loaded != null)


func _process(delta: float) -> void:
	if GameState.is_night_scavenge_active():
		GameState.advance_night_clock(delta)
	else:
		GameState.advance_daytime_clock(delta)


func _exit_tree() -> void:
	if _world != null:
		GameState.reset_scene_registries()


func _interrupt_survivors() -> void:
	for survivor in GameState.get_all_survivors():
		if survivor is SurvivorAgent:
			survivor.interrupt_current_task(false)


func _leave_area() -> void:
	_interrupt_survivors()
	_hud.close_non_overnight_modals()
	_hud.overnight_panel.close_panel()
	GameState.cancel_placement_mode()
	_hud.clear_dynamic_world_ui()
	_camera.reset_area_input()
	_world.leave_area()


func _enter_shelter(show_report: bool = false) -> void:
	GameState.is_overnight_active = show_report
	_environment.sync_from_state()
	_world.enter_shelter()
	_camera.frame_shelter()
	GameState.game_mode_changed.emit(GameState.GameMode.DAY_SHELTER, &"")
	_hud.sync_after_world_rebuild(_world.build_slots)
	var rs := GameState.run_state
	if show_report or not rs.has_any_alive_survivor() or rs.is_victory_reached():
		GameState.is_overnight_active = true
		_hud.overnight_panel.show_morning_report(rs.day, rs.last_morning_report)
	GameState.emit_time_update()
	GameState.emit_temperature_update()
	GameState.inventory_changed.emit()
	AudioManager.sync_environment_from_game_state()


func enter_night_scavenge(
	scavenger_id: StringName,
	location_id: StringName,
	assignments: Dictionary,
	packed_backpack: BackpackInventory
) -> bool:
	var loc: Dictionary = ScavengeLocationDatabase.get_location(location_id)
	if loc.is_empty() or GameState.run_state == null or packed_backpack == null:
		return false

	if _transitioning or GameState.is_night_scavenge_active():
		return false
	_transitioning = true
	GameState.sync_survivor_positions_to_run_state()
	_leave_area()
	GameState.begin_night_scavenge_session(scavenger_id, location_id, assignments, packed_backpack)
	_environment.sync_from_state()
	var scavenger := _world.enter_exploration(loc)
	_camera.frame_exploration(loc.get("camera_bounds", {}), scavenger)
	_hud.sync_after_world_rebuild(null)
	GameState.emit_time_update()
	GameState.backpack_changed.emit()
	GameState.emit_toast(
		scavenger.global_position + Vector3(0.0, 2.05, 0.0),
		"第 %d 晚 · 抵达「%s」。天亮前（05:00 am）请带物资撤离。" % [GameState.run_state.day, loc["name"]],
		true
	)
	_transitioning = false
	return true


func finish_exploration(
	forced_by_dawn: bool, dead_survivor_id: StringName,
	auto_save: bool, save_path: String, show_report_modal: bool
) -> Array[String]:
	if not GameState.is_night_scavenge_active() or _transitioning:
		return []
	_transitioning = true

	# Resolve the death position against the night graph before detaching it.
	var death_floor := 0
	var death_x := 0.0
	if dead_survivor_id != &"":
		var dead := GameState.get_survivor(dead_survivor_id) as Node3D
		if is_instance_valid(dead):
			var graph := _world.area.nav_graph
			death_x = dead.global_position.x
			death_floor = maxi(graph.get_floor_index(graph.snap_y_to_floor(dead.global_position.y)), 0)

	_leave_area()
	var report: Array[String]
	if dead_survivor_id != &"":
		report = GameState.settle_night_scavenger_death_and_advance_day(
			dead_survivor_id, death_floor, death_x, auto_save, save_path
		)
	else:
		report = GameState.settle_night_scavenge_and_advance_day(forced_by_dawn, auto_save, save_path)
	_enter_shelter(show_report_modal)
	_transitioning = false
	return report


func _on_night_evacuation_triggered(forced_by_dawn: bool) -> void:
	finish_exploration(forced_by_dawn, &"", true, active_save_path, true)


func _on_night_scavenger_died(survivor_id: StringName) -> void:
	finish_exploration(false, survivor_id, true, active_save_path, true)


func rebuild_world_from_run_state(new_state: RunState) -> void:
	if _transitioning or new_state == null:
		return
	_transitioning = true
	_leave_area()
	GameState.load_run_state(new_state)
	_enter_shelter()
	_transitioning = false


func start_new_run(target_days: int = ShelterConstants.DEFAULT_CEASEFIRE_DAYS) -> void:
	rebuild_world_from_run_state(RunState.create_new_run(target_days))
	var s: Node = GameState.get_selected_survivor()
	if s is Node3D:
		GameState.emit_toast(
			(s as Node3D).global_position + Vector3(0.0, 2.0, 0.0),
			"已开始全新第 1 天档案（停火目标：%d 天）。" % target_days,
			true
		)


func reload_from_save(save_path: String) -> bool:
	var loaded: RunState = SaveManager.load_run(save_path)
	if loaded == null:
		return false
	rebuild_world_from_run_state(loaded)
	var s: Node = GameState.get_selected_survivor()
	if s is Node3D:
		GameState.emit_toast((s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "已读档恢复至第 %d 天。" % loaded.day, true)
	return true


func confirm_overnight(assignments: Dictionary) -> void:
	_interrupt_survivors()
	var report: Array[String] = GameState.settle_overnight_and_advance_day(assignments, true, active_save_path, true)
	_environment.sync_from_state()
	if GameState.run_state != null:
		for slot_key in GameState.run_state.built_facilities.keys():
			GameState.facility_runtime_changed.emit(StringName(slot_key))
	_hud.overnight_panel.show_morning_report(GameState.run_state.day, report)


func _on_morning_continued() -> void:
	_environment.sync_from_state()
	GameState.finish_morning_transition()
	GameState.emit_temperature_update()
	var s: Node = GameState.get_selected_survivor()
	if s is Node3D:
		GameState.emit_toast((s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "第 %d 天清晨。进度已自动保存。" % GameState.run_state.day, true)


func _on_endless_mode_requested() -> void:
	if _hud != null and _hud.overnight_panel != null:
		_hud.overnight_panel.close_panel()
	if _hud != null and _hud.epilogue_panel != null:
		_hud.epilogue_panel.close_panel()
	GameState.enter_endless_mode(true, active_save_path)
	_environment.sync_from_state()
	GameState.finish_morning_transition()
	GameState.emit_temperature_update()
	var s: Node = GameState.get_selected_survivor()
	if s is Node3D:
		GameState.emit_toast((s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "已进入【无尽生存模式】！继续经营你们的战后庇护所。", true)
