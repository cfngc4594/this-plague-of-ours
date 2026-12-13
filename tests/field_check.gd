extends Node

## Test the playable route and the adapter between world input and shelter
## life. Native renders may supply a new output directory after "--".
const MAIN := preload("res://scenes/main.tscn")
const HOUSE := &"abandoned_house"
const LOCKER := &"ah_dock_locker"
const ROLES := {&"pavle": &"scavenge", &"katia": &"guard"}
const E := NavGraph.EdgeType
var _game: ShelterMain
var _passed := 0
var _failed := 0
var _folder := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" and not args.is_empty():
		_folder = args[0]
		if not _folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(_folder) != OK or not DirAccess.get_files_at(_folder).is_empty():
			push_error("Supply a new absolute directory for field check pictures")
			get_tree().quit(2)
			return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("[FAIL] " + message)


func _picture(label: String, center := Vector3.ZERO) -> void:
	if _folder.is_empty():
		return
	if center != Vector3.ZERO:
		_game.shelter_camera.set_process(false)
		_game.shelter_camera.position = center
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image.save_png(_folder.path_join(label + ".png")) == OK, label)


func _run() -> void:
	seed(21)
	ShelterMain.skip_autoload_on_boot = true
	_game = MAIN.instantiate()
	_game.active_save_path = "user://field_check_%d.json" % OS.get_process_id()
	add_child(_game)
	_game.shelter_hud.story.skip()
	_game.game_flow.set_process(false)
	for actor in GameState.get_all_survivors():
		actor.set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	await _picture("shelter")
	await _day()
	_check_balloon_turns()
	_restore()
	_third_floor()
	await _cough_overlay()
	await _facilities()
	await _night()
	_game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("=== Field check: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _day() -> void:
	var flow := _game.game_flow
	var voices := flow.voices
	var hero := GameState.get_survivor(&"pavle") as SurvivorAgent
	var friend := GameState.get_survivor(&"katia") as SurvivorAgent
	_check(voices._lines.has(hero.get_instance_id()), "first thought anchored to actor")
	_check(voices._bodies.has(friend) and voices._talk.has(friend), "body and talk targets available")
	var rim_count := 0
	for mesh: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		if mesh.material_overlay == hero._rim:
			rim_count += 1
	_check(rim_count > 0, "outline uses skinned meshes")
	_game._on_floor_clicked(voices._bodies[friend].get_center(), false)
	_check(GameState.get_selected_survivor() == friend and not hero.is_busy(), "body click selects without moving")
	hero.set_hovered(true)
	_check(hero._rim.get_shader_parameter("focus") > 0.99, "hover highlights")
	hero.set_hovered(false)
	GameState.select_survivor(hero.survivor_id)
	voices._process(0.1)
	_check(hero._rim.get_shader_parameter("focus") > 0.5, "selected outline")
	var icon: Vector2 = voices._talk[friend]
	for button: Control in voices._buttons.get_children():
		if button.visible:
			_check(not button.get_global_rect().has_point(icon), "invitation is not under " + button.name)
	friend.get_survival_state().mood = 28.0
	_click(icon)
	_check(hero.is_busy(), "invite from another storey triggers walk")
	var talked := false
	for i in 500:
		flow.life.tick(0.05, _game.world_root.area)
		hero.step_simulation(0.05)
		friend.step_simulation(0.05)
		voices._process(0.05)
		if not talked and hero.status_label == "交谈":
			talked = true
			await _picture("conversation", Vector3(friend.position.x + 0.5, 4.61, 9.6))
		if friend.get_survival_state().mood > 28:
			break
	_check(talked and friend.get_survival_state().mood > 28, "face-to-face comfort completes")
	_check(not friend.get_survival_state().journal.is_empty(), "chat recorded")
	GameState.temperature_changed.emit(3.0, -9.0, true)
	_check(voices._frost, "breath in cold")
	var details := _game.world_root.area.get_node("ShelterDetails")
	_check(details._glass[0].get_shader_parameter("chill") > 0.6, "cold window")
	await _picture("cold", Vector3(-5.6, 4.47, 8.6))
	_game.shelter_camera.set_process(true)


func _check_balloon_turns() -> void:
	var flow := _game.game_flow
	var voices := flow.voices
	var first := GameState.get_survivor(&"pavle") as SurvivorAgent
	var second := GameState.get_survivor(&"katia") as SurvivorAgent
	var speed := GameState.time_scale
	voices.clear()
	for scale_factor: float in [1.0, 2.0]:
		GameState.set_time_scale(scale_factor)
		flow.life.speak.emit(first, "我在这儿。陪你一会儿？", &"speech")
		voices._process(1.0 / scale_factor)
		var line: Dictionary = voices._lines[first.get_instance_id()]
		_check(is_equal_approx(line.age, 1.0), "balloon time follows chat speed")
		GameState.set_time_scale(0.0)
		voices._process(1.0)
		_check(is_equal_approx(line.age, 1.0), "pause keeps the current turn")
		GameState.set_time_scale(scale_factor)
		voices._process((flow.life.TURN_SECONDS - 1.01) / scale_factor)
		flow.life.speak.emit(second, "我怕耽误你的事。", &"speech")
		_check(voices._lines.size() == 1 and voices._lines.has(second.get_instance_id()),
			"the outgoing bubble cannot displace the reply")
		var reply: Dictionary = voices._lines[second.get_instance_id()]
		var center := Vector2(438, 268)
		var blockers: Array[Rect2] = [Rect2(360, 198, 190, 44)]
		var before := voices._balloon_box(center, reply, blockers)
		voices._process(0.25)
		_check(before == voices._balloon_box(center, reply, []), "no jump when an obstacle fades")
		var pan := Vector2(31, 18)
		_check(voices._balloon_box(center + pan, reply, []).position == before.position + pan,
			"the chosen placement tracks camera motion")
		voices.speak(first, "窗外在下雨。", &"thought")
		flow.life.chat_ended.emit()
		_check(voices._lines.size() == 1 and voices._lines.has(first.get_instance_id()),
			"interrupting chat preserves an unrelated thought")
		voices.clear()
	GameState.set_time_scale(speed)


func _restore() -> void:
	var original := RunState.create_new_run()
	var loc := original.get_or_init_location_state(HOUSE)
	loc.container_loot.erase(String(LOCKER))
	var restored := RunState.new()
	_check(restored.from_json(original.to_json()), "old run loads")
	_check(restored.has_world_container_loot(LOCKER, HOUSE), "new locker added on migration")
	loc.searched_containers.append(String(LOCKER))
	_check(restored.from_json(original.to_json()) and not restored.has_world_container_loot(LOCKER, HOUSE), "empty locker stays empty")


func _third_floor() -> void:
	var legacy := RunStateCodec.encode(RunState.create_new_run())
	legacy.erase("shelter_floors")
	legacy.container_loot.erase("cabinet_t_left")
	legacy.container_loot.erase("rubble_t_landing")
	var run := RunState.new()
	_check(RunStateCodec.restore(run, legacy) and run.has_container_loot(&"cabinet_t_left")
			and run.has_container_loot(&"rubble_t_landing"), "Two-storey saves gain upstairs supplies")
	run.take_all_from_container(&"cabinet_t_left")
	run.add_item(&"wood", 6)
	_game.rebuild_world_from_run_state(run)
	var actor := GameState.get_survivor(&"pavle") as SurvivorAgent
	_check(_game.build_slot_manager.get_available_slots().size() == 12, "Five new construction slots")
	_check(_game.place_facility_on_slot(&"slot_t_window", &"bed", actor) != null, "Start upstairs build from street level")
	for i in 520:
		actor.step_simulation(0.05)
	_check(GameState.get_interactable(&"bed_slot_t_window") is BedFacility and is_equal_approx(actor.position.y, 6.4),
			"Builder takes both flights and finishes work")
	GameState.sync_survivor_positions_to_run_state()
	var restored := RunState.new()
	_check(restored.from_json(run.to_json()) and not restored.has_container_loot(&"cabinet_t_left"), "No loot respawn")
	_game.rebuild_world_from_run_state(restored)
	actor = GameState.get_survivor(&"pavle") as SurvivorAgent
	_check(is_equal_approx(actor.position.y, 6.4) and GameState.get_interactable(&"bed_slot_t_window") is BedFacility,
			"Position and bed survive the reload")
	var goal := Vector3(0, 0, 0)
	_check(actor.command_move_to(goal, true), "Return route")
	for i in 320:
		actor.step_simulation(0.05)
	_check(actor.position.distance_to(goal) < 0.06, "Return downstairs after reload")


func _cough_overlay() -> void:
	var run := RunState.create_new_run()
	run.set_slot_facility(&"slot_g_right", &"bed")
	run.set_slot_facility(&"slot_g_east", &"rainwater_collector")
	run.add_item(&"filter", 2)
	run.weather_temp_override = 25.0 # A cold room takes precedence over the cough.
	_game.rebuild_world_from_run_state(run)
	for resident in GameState.get_all_survivors():
		resident.set_process(false)
	GameState.select_survivor(&"pavle")
	var sick := GameState.get_survivor(&"katia") as SurvivorAgent
	sick.get_survival_state().illness = 36.0
	sick.facing_x = 1.0
	var camera := _game.shelter_camera
	var original := camera.position
	camera.set_process(false)
	for key in [&"bed_slot_g_right", &"rain_slot_g_east"]:
		camera.position = Vector3(4.2, 2.0, 28.3)
		var item := GameState.get_interactable(key) as InteractableBase
		sick.global_position = item.get_interaction_stand_point(sick.position)
		if item is BedFacility:
			# The old three-dot target switched sides 9 cm from the bed's center.
			sick.global_position.x += 0.09
		await _cough_near(sick, item, &"thought" if item is BedFacility else &"speech")
	camera.position = original
	camera.set_process(true)


func _cough_near(sick: SurvivorAgent, item: InteractableBase, kind: StringName) -> void:
	var voices := _game.game_flow.voices
	var camera := _game.shelter_camera
	var pose := _game.game_flow.life._resident(sick).pose
	var button: WorldInteractionBubble = _game.shelter_hud._bubbles[item.interactable_id]
	var rig := (sick.get_node("Visual") as SurvivorVisual).get_rig_adapter().get_skeleton()
	var head := rig.find_bone(&"Head")
	voices.clear()
	pose.stop()
	# Start just before the first cough, let the new pose settle, then follow
	# the real animated face through the cough and back to the standing pose.
	pose.advance(2.1, &"", Vector3.ZERO, 0.0)
	sick.step_simulation(0.25)
	for i in 3:
		await get_tree().process_frame
	voices.speak(sick, "嗓子有点发紧。", kind)
	await get_tree().process_frame
	var line: Dictionary = voices._lines[sick.get_instance_id()]
	var root := sick.global_position
	var start := camera.unproject_position(root)
	var still_head := sick.head_position()
	var head_motion := 0.0
	var initial_talk: Vector2 = voices._talk.get(sick, Vector2.INF)
	var initial_text: Rect2 = line.get("box", Rect2())
	var talk_drift := 0.0
	var text_drift := 0.0
	var clearance := INF
	var talk_clearance := INF
	var accessible := true
	for i in 27:
		pose.advance(0.1, &"", Vector3.ZERO, 0.0)
		sick.step_simulation(0.1)
		if i == 23:
			camera.position.x += 0.6
		await rig.skeleton_updated
		var face := camera.unproject_position(rig.to_global(rig.get_bone_global_pose(head) * Vector3(0, 0.11, 0.07)))
		await get_tree().process_frame
		head_motion = maxf(head_motion, still_head.distance_to(sick.head_position()))
		var pan := camera.unproject_position(root) - start
		var icon: Vector2 = voices._talk.get(sick, Vector2.INF)
		var text: Rect2 = line.get("box", Rect2())
		talk_drift = maxf(talk_drift, (initial_talk + pan).distance_to(icon))
		text_drift = maxf(text_drift, (initial_text.position + pan).distance_to(text.position))
		var hit := button.get_global_rect()
		clearance = minf(clearance, hit.get_center().distance_to(face))
		talk_clearance = minf(talk_clearance, icon.distance_to(face))
		accessible = accessible and button.is_visible_in_tree() and not hit.has_point(icon)
	_check(sick.global_position == root and head_motion > 0.08, "%s actual stationary cough" % kind)
	_check(initial_talk.is_finite() and talk_drift < 2.0, "%s talk target drift %.1f px" % [kind, talk_drift])
	var shown := initial_text.has_area() and voices._lines.has(sick.get_instance_id())
	_check(shown and text_drift < 2.0, "%s text drift %.1f px" % [kind, text_drift] if shown else "%s missing box" % kind)
	_check(clearance >= 22.0, "%s marker only %.1f px from face" % [item.interactable_id, clearance])
	_check(talk_clearance >= 18.0, "%s invitation only %.1f px from face" % [kind, talk_clearance])
	_check(accessible, "%s marker visible and clear of invitation" % item.interactable_id)
	# A real viewport click catches stale hit targets after repositioning.
	_click(button.get_global_rect().get_center())
	var selected := GameState.get_selected_survivor() as SurvivorAgent
	_check(selected.get_pending_interactable() == item, "%s clickable after camera pan" % item.interactable_id)
	selected.interrupt_current_task()


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = pos
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click, true)


func _facilities() -> void:
	var run := RunState.create_new_run()
	run.set_slot_facility(&"slot_g_right", &"bed")
	run.set_slot_facility(&"slot_g_left", &"stove")
	for id: StringName in [&"raw_food", &"fuel", &"water"]:
		run.add_item(id, 3)
	_game.rebuild_world_from_run_state(run)
	for resident in GameState.get_all_survivors():
		resident.set_process(false)
	var actor := GameState.get_survivor(&"pavle") as SurvivorAgent
	var bed := GameState.get_interactable(&"bed_slot_g_right") as BedFacility
	var stove := GameState.get_interactable(&"stove_slot_g_left") as CrudeStove
	var rubble := GameState.get_interactable(&"rubble_g_left") as RubblePile
	_check(actor.command_interact_with(bed, true), "walk to bed")
	for i in 120:
		_game.game_flow.life.tick(0.05, _game.world_root.area)
		actor.step_simulation(0.05)
	_check(actor.is_sleeping() and bed._quilt.visible, "rest under the covers")
	_check(not actor.get_node("Visual/SelectionRing").visible, "no ring left in front of the bed")
	await _picture("bed", Vector3(4.4, 1.26, 7.6))
	actor.interrupt_current_task()
	_check(not bed._quilt.visible, "covers released on interrupt")
	_check(stove.prepare_cooking_recipe(&"cook_meat", actor.survivor_id), "meal reserved")
	_check(actor.command_interact_with(stove, true), "walk to stove")
	for i in 180:
		_game.game_flow.life.tick(0.05, _game.world_root.area)
		actor.step_simulation(0.05)
		if stove.work_progress > 0.45:
			break
	_check(stove._steam.visible, "steam while cooking")
	await _picture("stove", Vector3(-5.83, 1.32, 8.7))
	actor.interrupt_current_task()
	_check(not stove._steam.visible and not stove.is_working(), "steam stops on interrupt")
	_check(actor.command_interact_with(rubble), "start clearing")
	for i in 160:
		_game.game_flow.life.tick(0.05, _game.world_root.area)
		actor.step_simulation(0.05)
		if rubble.work_progress > 0.24:
			break
	_check(rubble._dust.emitting and rubble._debris_group.scale.y < 0.85, "dust and shrinking rubble")
	actor.interrupt_current_task()
	_check(not rubble._dust.emitting and rubble._debris_group.scale.is_equal_approx(Vector3.ONE), "debris reset")
	_game.shelter_camera.set_process(true)


func _night() -> void:
	var voices := _game.game_flow.voices
	_check(_game.enter_night_scavenge(&"pavle", HOUSE, ROLES, BackpackInventory.new(10)), "enter house")
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	actor.set_process(false)
	_check(voices._lines.size() == 1 and voices._lines.has(actor.get_instance_id()), "old speech retired on transfer")
	var locker := GameState.get_interactable(LOCKER) as ScavengeCabinet
	var dest := locker.get_interaction_stand_point(actor.position)
	var graph := _game.nav_graph
	var spawn := actor.position
	_check(is_equal_approx(dest.y, 1.05) and locker.can_interact(), "raised cabinet usable")
	_check(graph.pick_floor_point_in_world(Vector3(-14.2, 1.1, 0)).pos.is_equal_approx(Vector3(-14.65, 1.05, 0)), "click over void snaps to landing")
	var route := graph.find_path(spawn, dest)
	_check(route.size() == 5 and route[1].edge_type == E.MANTLE and route[3].edge_type == E.JUMP, "outbound sequence")
	for i in range(1, route.size()):
		_check(route[i-1].to_pos.is_equal_approx(route[i].from_pos), "no gaps between path segments")
	var back := graph.find_path(dest, spawn)
	_check(back.size() == 5 and back[1].edge_type == E.JUMP and back[3].edge_type == E.DROP, "homebound sequence")
	_check(actor._resolve_anim_mode() == &"crouch", "night stance stays low at rest")
	_check(actor.command_move_to(dest), "night movement")
	_check(actor._resolve_anim_mode() == &"crouch_walk", "low night walk")
	await _picture("arrival", Vector3(-12.9, 2.24, 12.9))
	voices._process(7.9)
	var redirected := false
	var mantle := false
	for i in 590:
		actor.step_simulation(0.025)
		if actor.current_edge_type == E.MANTLE and not mantle and actor.position.y > 0.54:
			mantle = true
			await _picture("mantle", Vector3(-12.4, 1.69, 7.9))
		if not redirected and actor.current_edge_type == E.JUMP and actor.position.x < -13.94:
			await _picture("jump", Vector3(-13.98, 1.94, 9.4))
			redirected = actor.command_move_to(spawn, true)
			_check(actor.get_remaining_path_points().has(Vector3(-14.65, 1.05, 0)), "reissue keeps far landing")
		if redirected and not actor.is_busy():
			break
	_check(mantle and redirected and actor.position.is_equal_approx(spawn), "redirect and safe landing")
	_check(actor.command_interact_with(locker, true), "walk to raised cabinet")
	for i in 390:
		actor.step_simulation(0.05)
		if locker.is_searched:
			break
	_check(locker.is_searched and actor.position.is_equal_approx(dest), "locker can actually be searched")
	_game.shelter_hud.close_non_overnight_modals()
	_check(_game.command_run_to_exit(), "unbroken evacuation route")
	_game.complete_night_evacuation(false, false, "", false)
	_check(voices._lines.is_empty() and voices._talk.is_empty(), "no stale references on return")
	_check(_game.nav_graph._spans.is_empty(), "outside spans removed")
