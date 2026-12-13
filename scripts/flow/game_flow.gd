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
const NIGHT_SAVE_INTERVAL := 5.0
var _night_save_in := 0.0
var _outbreak_campaign := false
var _drill: TurningDrill
var _home_save_in := 5.0
var life := preload("res://scripts/life/shelter_life.gd").new()
const ActorOverlay := preload("res://scripts/ui/actor_overlay.gd")
const Moment := preload("res://scripts/ui/story_interlude.gd").Moment
var voices: ActorOverlay
var _at_dusk: Array[StringName] = []
var _helper: StringName


func start(
	world: WorldRoot, environment: AreaEnvironment, camera: ShelterCamera,
	hud: ShelterHud, skip_autoload: bool, outbreak_campaign := false
) -> void:
	_outbreak_campaign = outbreak_campaign
	_world = world
	_environment = environment
	_camera = camera
	_hud = hud
	var loaded: RunState
	if not skip_autoload:
		if _outbreak_campaign and active_save_path == SaveManager.OUTBREAK_SAVE_PATH:
			loaded = SaveManager.boot_outbreak()
		else:
			loaded = SaveManager.load_run(active_save_path)
	if loaded and (loaded.outbreak != null) != _outbreak_campaign:
		loaded = null
	GameState.load_run_state(loaded if loaded else RunState.create_new_run(
			ShelterConstants.DEFAULT_CEASEFIRE_DAYS, _outbreak_campaign))

	_hud.save_path = active_save_path
	_hud.setup(_camera, null)
	commands.setup(_world, _camera, _hud)
	if _outbreak_campaign:
		_hud.attach_watch(_world, _camera)
		_hud.outbreak_strip.order.connect(commands.outbreak_action)
	voices = _hud.get_node("HudRoot/WorldToastLayer/Voices")
	voices.setup(_camera, _hud.outbreak_strip.alert if _outbreak_campaign else null)
	commands.actors = voices
	life.speak.connect(_on_resident_line)
	life.chat_ended.connect(voices.end_turn)
	voices.talk_requested.connect(_invite)
	GameState.away_helper_changed.connect(_helper_changed)
	GameState.letter_resolved.connect(save_night_progress)
	_hud.overnight_confirmed.connect(confirm_overnight)
	_hud.night_scavenge_started.connect(enter_night_scavenge)
	_hud.morning_continued.connect(_on_morning_continued)
	_hud.story.finished.connect(_on_story_finished)
	_hud.restart_game_requested.connect(start_new_run)
	_hud.new_run_mode_requested.connect(start_new_run)
	_hud.endless_mode_requested.connect(_on_endless_mode_requested)
	_hud.load_save_pressed.connect(func() -> void: reload_from_save(active_save_path))
	_hud.new_game_pressed.connect(start_new_run)
	GameState.night_evacuation_triggered.connect(_on_night_evacuation_triggered)
	GameState.night_scavenger_died.connect(_on_night_scavenger_died)
	if _outbreak_campaign:
		GameState.infection.resident_turned.connect(_on_resident_turned)
		GameState.infection.exposure_changed.connect(_save_exposure)
		_hud.return_care.confirmed.connect(_return_with_care)
		_hud.drill_requested.connect(start_drill)
		_hud.drill_exit_requested.connect(leave_drill, CONNECT_DEFERRED)
	if loaded and _resume_exploration():
		return
	_enter_shelter()
	if GameState.is_overnight_active:
		return

	if loaded:
		voices.announce("第 %d 天" % loaded.day, "继续上次的记录")
	else:
		_hud.story.play_opening(_camera)


func _on_story_finished(last: int) -> void:
	if last == Moment.OPENING:
		var selected := GameState.get_selected_survivor() as SurvivorAgent
		if selected and GameState.run_state.outbreak:
			voices.speak(selected, "大白天也来搜楼。趁早把左边的单元门加固吧。", &"thought")
		elif selected:
			voices.speak(selected, "先找些木头吧。天黑前，得想办法搭张床。", &"thought")
	elif last in [Moment.PEACE, Moment.DEFEAT]:
		var rs := GameState.run_state
		_hud.overnight_panel.show_morning_report(rs.day, rs.last_morning_report)


func _invite(actor: SurvivorAgent, other: SurvivorAgent) -> void:
	if not life.invite_talk(actor, other):
		voices.speak(actor, "现在不方便，过会儿再聊吧。", &"thought")


func _on_resident_line(actor: Node3D, text: String, kind: StringName) -> void:
	voices.speak(actor, text, kind, life.TURN_SECONDS if kind == &"speech" else 0.0)


func _helper_changed(info: Dictionary) -> void:
	if not info.is_empty():
		_helper = StringName(info.get("survivor_id", ""))
	elif _helper != &"":
		var actor := GameState.get_survivor(_helper) as SurvivorAgent
		if actor and not GameState.is_overnight_active:
			voices.speak(actor, "我回来了！邻居们托我带了点东西。")
		_helper = &""


func _process(delta: float) -> void:
	if _world and _world.area and _world.area.response:
		_world.area.response.tick(delta * GameState.time_scale)
	if GameState.is_night_scavenge_active():
		GameState.advance_night_clock(delta)
		_night_save_in -= delta
		if _night_save_in <= 0.0 and GameState.is_night_scavenge_active():
			save_night_progress()
	else:
		GameState.advance_daytime_clock(delta)
		if _world and _world.area is ShelterArea:
			var watch := (_world.area as ShelterArea).watch
			if watch:
				watch.tick(delta * GameState.time_scale)
				if not _drill and GameState.is_clock_running():
					_home_save_in -= delta
					if _home_save_in <= 0:
						save_home_progress()
				if GameState.run_state.outbreak.active:
					return
			life.tick(delta, _world.area)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED \
			or (what == NOTIFICATION_APPLICATION_FOCUS_OUT and OS.has_feature("web")):
		if GameState.is_night_scavenge_active():
			save_night_progress()
		else:
			save_home_progress()


func _save_exposure() -> void:
	if _drill:
		if GameState.run_state.outbreak.bites.is_empty():
			voices.clear()
			voices.announce("感染已阻断", "点「返回本局」或在菜单里重试演练")
		return
	if GameState.is_night_scavenge_active():
		save_night_progress()
	else:
		save_home_progress()


func save_home_progress() -> bool:
	if _drill or _transitioning or not is_instance_valid(_world):
		return false
	# In assignment the warehouse still holds every item. In later stages
	# some stock can be held provisionally by the packing screen.
	if GameState.is_overnight_active and not _hud.overnight_panel.is_assigning():
		return false
	var home := _world.area as ShelterArea
	if not home or not home.watch or GameState.is_night_scavenge_active():
		return false
	_home_save_in = 5.0
	GameState.sync_survivor_positions_to_run_state()
	home.capture_outbreak()
	var snapshot := GameState.run_state
	for obj in GameState.get_all_interactables():
		if not obj is InteractableBase or obj.reserved_items().is_empty():
			continue
		if snapshot == GameState.run_state:
			snapshot = RunState.new()
			if not snapshot.from_dict(GameState.run_state.to_dict()):
				return false
		snapshot.refund_items(obj.reserved_items())
	if not SaveManager.save_run(snapshot, active_save_path):
		return false
	GameState.save_state_changed.emit(true)
	return true


func save_night_progress() -> bool:
	if _transitioning or not GameState.is_night_scavenge_active() or not is_instance_valid(_world):
		return false
	var area := _world.area as ExplorationArea
	var actor := GameState.get_survivor(GameState.night_scavenger_id) as SurvivorAgent
	if not is_instance_valid(area) or not is_instance_valid(actor):
		return false
	_night_save_in = NIGHT_SAVE_INTERVAL
	var snapshot := GameState.capture_night_session()
	snapshot.merge(area.capture_progress(actor))
	GameState.run_state.night_resume = snapshot
	if not SaveManager.save_run(GameState.run_state, active_save_path):
		return false
	GameState.save_state_changed.emit(true)
	return true


func _exit_tree() -> void:
	life.reset()
	if _world != null:
		GameState.reset_scene_registries()


func _interrupt_survivors() -> void:
	for survivor in GameState.get_all_survivors():
		if survivor is SurvivorAgent:
			survivor.interrupt_current_task(false)


func _leave_area() -> void:
	_hud.story.close_panel()
	life.reset()
	voices.clear()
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
	_home_save_in = 5.0
	var watch := (_world.area as ShelterArea).watch
	if watch:
		watch.warning.connect(_on_warning)
		watch.passed.connect(_on_passed)
		watch.resident_caught.connect(_on_resident_caught)
	_camera.frame_shelter()
	GameState.game_mode_changed.emit(GameState.GameMode.DAY_SHELTER, &"")
	_hud.sync_after_world_rebuild(_world.build_slots)
	var rs := GameState.run_state
	_helper = StringName(rs.away_helper.get("survivor_id", ""))
	if show_report:
		_present_dawn()
	elif not rs.has_any_alive_survivor() or rs.is_victory_reached():
		# An already concluded save goes straight to the photo wall.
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

	if _drill or _transitioning or GameState.is_night_scavenge_active():
		return false
	if not GameState.infection.can_depart(scavenger_id):
		return false
	_transitioning = true
	_at_dusk = GameState.run_state.get_alive_survivor_ids()
	GameState.sync_survivor_positions_to_run_state()
	if _world.area is ShelterArea:
		_world.area.capture_outbreak()
	_leave_area()
	GameState.begin_night_scavenge_session(scavenger_id, location_id, assignments, packed_backpack)
	_show_exploration(loc)
	_transitioning = false
	return true


func _resume_exploration() -> bool:
	var saved := GameState.run_state.night_resume
	if saved.is_empty():
		return false
	if not GameState.resume_night_session(saved):
		push_warning("Cannot restore this expedition, opening the shelter.")
		GameState.run_state.night_resume = {}
		return false
	_at_dusk = GameState.run_state.get_alive_survivor_ids()
	_show_exploration(ScavengeLocationDatabase.get_location(GameState.active_location_id), saved)
	return true


func _show_exploration(loc: Dictionary, resume: Dictionary = {}) -> void:
	# Write on the first settled frame and periodically thereafter. An editor
	# stop or browser tab close may never deliver a window-close notification.
	_night_save_in = 0.0
	_environment.sync_from_state()
	var scavenger := _world.enter_exploration(loc, resume)
	_camera.frame_exploration(loc.get("camera_bounds", {}), scavenger)
	_hud.sync_after_world_rebuild(null)
	GameState.emit_time_update()
	GameState.backpack_changed.emit()
	var title := "第 %d 夜   ·   %s" % [GameState.run_state.day, loc["name"]]
	var line := "天亮前撤离    05:00" if resume.is_empty() else "继续上次的拾荒"
	if GameState.run_state.outbreak and resume.is_empty():
		line = "放闹钟引开感染者    ·    05:00 前撤离"
	voices.announce(title, line)
	if resume.is_empty() and loc.has("walkway"):
		voices.speak(scavenger, loc.get("arrival_hint", "左边断台上好像有个柜子。我应该能跳过去。"), &"thought")


func finish_exploration(
	forced_by_dawn: bool, dead_survivor_id: StringName,
	auto_save: bool, save_path: String, show_report_modal: bool,
	patients: Array[StringName] = []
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
		report = GameState.settle_night_scavenge_and_advance_day(forced_by_dawn, auto_save, save_path, patients)
	_enter_shelter(show_report_modal)
	_transitioning = false
	return report


func _on_night_evacuation_triggered(forced_by_dawn: bool) -> void:
	if not GameState.is_night_scavenge_active() or _transitioning:
		return
	var risks := GameState.infection.return_risks()
	if not risks.is_empty():
		_hud.close_action_popup()
		_hud.return_care.open_panel(risks, forced_by_dawn)
		return
	_return_with_care(forced_by_dawn, [])


func _return_with_care(forced_by_dawn: bool, patients: Array[StringName]) -> void:
	finish_exploration(forced_by_dawn, &"", true, active_save_path, true, patients)


func _on_night_scavenger_died(survivor_id: StringName) -> void:
	finish_exploration(false, survivor_id, true, active_save_path, true)


func rebuild_world_from_run_state(new_state: RunState) -> void:
	if _transitioning or new_state == null:
		return
	_transitioning = true
	_leave_area()
	_at_dusk.clear()
	GameState.load_run_state(new_state)
	if not _resume_exploration():
		_enter_shelter()
	_transitioning = false


func start_drill() -> void:
	if _transitioning or not _outbreak_campaign or GameState.is_overnight_active \
			or not _world.area is ShelterArea:
		return
	if not _drill:
		_drill = TurningDrill.new(_world.area, _camera)
	rebuild_world_from_run_state(TurningDrill.scenario())
	_camera.frame_position(Vector3(-3.75, 4.46, 13.8))
	voices.announce("演练 · 最后一支", "救周远，还是把阻断剂留给林岚？")


func leave_drill() -> void:
	if _transitioning or not _drill:
		return
	var reason := "已回到原来的一天"
	if not GameState.run_state.has_any_alive_survivor():
		reason = "两人都尸变了，已返回本局"
	elif GameState.is_overnight_active:
		reason = "守到了天黑，已返回本局"
	var previous := _drill
	rebuild_world_from_run_state(previous.campaign)
	previous.resume_view(_camera)
	_drill = null
	voices.announce("演练结束", reason)


func start_new_run(target_days: int = ShelterConstants.DEFAULT_CEASEFIRE_DAYS) -> void:
	if _transitioning or _drill:
		return
	rebuild_world_from_run_state(RunState.create_new_run(target_days, _outbreak_campaign))
	_hud.story.play_opening(_camera)


func reload_from_save(save_path: String) -> bool:
	if _drill:
		return false
	var loaded: RunState = SaveManager.load_run(save_path)
	if loaded == null or (loaded.outbreak != null) != _outbreak_campaign:
		return false
	rebuild_world_from_run_state(loaded)
	if not GameState.is_night_scavenge_active() and not GameState.is_overnight_active:
		voices.announce("第 %d 天" % loaded.day, "继续上次的记录")
	return true


func confirm_overnight(assignments: Dictionary) -> void:
	if _drill:
		return
	_at_dusk = GameState.run_state.get_alive_survivor_ids()
	life.reset()
	voices.clear()
	if _world.area is ShelterArea:
		_world.area.capture_outbreak()
	_interrupt_survivors()
	GameState.settle_overnight_and_advance_day(assignments, true, active_save_path, true)
	if _world.area is ShelterArea and _world.area.watch:
		for id in _at_dusk:
			if not GameState.run_state.get_survivor_state(id).is_alive:
				_remove_resident(id)
		_world.area.watch.begin_day()
		_world.area.response = OutbreakResponse.new()
	_environment.sync_from_state()
	if GameState.run_state != null:
		for slot_key in GameState.run_state.built_facilities.keys():
			GameState.facility_runtime_changed.emit(StringName(slot_key))
	_present_dawn()


func _present_dawn() -> void:
	var rs := GameState.run_state
	GameState.is_overnight_active = true
	if rs.is_victory_reached() or not rs.has_any_alive_survivor():
		_hud.overnight_panel.close_panel()
		_hud.story.play_dawn(_camera, _lost_overnight())
	else:
		_hud.overnight_panel.show_morning_report(rs.day, rs.last_morning_report)


func _lost_overnight() -> Array[StringName]:
	var lost: Array[StringName] = []
	for id in _at_dusk:
		var st := GameState.run_state.get_survivor_state(id)
		if st and not st.is_alive:
			lost.append(id)
	_at_dusk.clear()
	return lost


func _on_morning_continued() -> void:
	_environment.sync_from_state()
	GameState.finish_morning_transition()
	GameState.emit_temperature_update()
	_hud.story.play_dawn(_camera, _lost_overnight())


func _on_endless_mode_requested() -> void:
	if _hud != null and _hud.overnight_panel != null:
		_hud.overnight_panel.close_panel()
	if _hud != null and _hud.epilogue_panel != null:
		_hud.epilogue_panel.close_panel()
	GameState.enter_endless_mode(true, active_save_path)
	_environment.sync_from_state()
	GameState.finish_morning_transition()
	GameState.emit_temperature_update()
	# Switching to endless can itself bring the first day of a winter cycle.
	var rs := GameState.run_state
	if rs.is_cold_wave_day() and not rs.is_cold_wave_day(rs.day - 1):
		_hud.story.play_dawn(_camera, [])
	voices.announce("无尽生存模式", "北桥通车后的第一个清晨")


func _on_warning() -> void:
	# Slot selection and help are non-modal. Don't leave the countdown
	# and the only touch controls behind them when a patrol arrives.
	GameState.cancel_placement_mode()
	_hud.controls.close_menu()
	life.reset()
	voices.clear()
	_hud.close_action_popup()
	var hint := "点「躲藏」，让大家走进暗处" if DisplayServer.is_touchscreen_available() else "按 G 全员躲藏，别再弄出声响"
	voices.announce("单元门外有脚步", hint)


func _on_passed() -> void:
	var watch := (_world.area as ShelterArea).watch
	if not watch.residents.agents.is_empty():
		voices.announce("街上的走了", "楼里还有 %d 个感染者，别急着出来" % watch.residents.agents.size())
		return
	var could_return := watch.may_return(true)
	voices.announce("街上安静了", "先修门。再闹出大动静，它还会回来" if could_return else "检查一下楼门和伤员")


func _on_resident_caught(actor: SurvivorAgent, amount: float) -> void:
	var st := actor.get_survival_state()
	if not st or not st.is_alive or amount <= 0:
		return
	var id := actor.survivor_id
	actor.interrupt_current_task()
	AudioManager.play_sfx(&"player_hurt", -0.5, 0.05, 0.12)
	if st.apply_combat_damage(amount):
		GameState.infection.turn_at_home(id, true)
	else:
		GameState.infection.bite(id)


func _remove_resident(id: StringName) -> void:
	var actor := GameState.get_survivor(id) as SurvivorAgent
	if actor:
		actor.interrupt_current_task()
		GameState.unregister_survivor(id)
		actor.hide()
		actor.queue_free()


func _on_resident_turned(id: StringName) -> void:
	if not _world.area is ShelterArea:
		return
	var rs := GameState.run_state
	var st := rs.get_survivor_state(id)
	var who := ShelterLayoutConfig.get_survivor_display_name(id)
	GameState.cancel_placement_mode()
	_hud.controls.close_menu()
	_hud.close_action_popup()
	life.reset()
	voices.clear()
	_remove_resident(id)
	_world.area.watch.resident_turned()
	if rs.has_any_alive_survivor():
		voices.announce(who + "尸变了", "快躲！在单元门旁放闹钟可引它出去")
		_home_save_in = 0
		return
	GameState.is_overnight_active = true
	if _drill:
		leave_drill.call_deferred()
		return
	rs.campaign_outcome = "defeat"
	rs.outbreak.home.clear()
	rs.last_morning_report = [st.death_note, "三号楼里再也没有人回应了。"]
	GameState.campaign_ended.emit("defeat")
	GameState.save_state_changed.emit(SaveManager.save_run(rs, active_save_path))
	_hud.close_non_overnight_modals()
	_hud.story.play_dawn(_camera, [id])
