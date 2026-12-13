extends Node

## Run with a new output directory after -- to capture the native renderer.
## Use the production campaign and its real clock, inputs and transitions.
const CAMPAIGN := preload("res://scenes/outbreak.tscn")
const STAGE := ShelterWatch.Stage
var game: ShelterMain
var folder := ""
var passed := 0
var failed := 0
var watch: ShelterWatch
var slot := "user://outbreak_view_%d.json" % OS.get_process_id()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" and args.size() == 2:
		get_window().size = Vector2i(args[0].to_int(), args[1].to_int())
	elif DisplayServer.get_name() != "headless" and not args.is_empty():
		folder = args[0]
		if not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder) != OK \
				or not DirAccess.get_files_at(folder).is_empty():
			push_error("Choose an empty output directory")
			get_tree().quit(2)
			return
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("[FAIL] " + label)


func picture(label: String, center := Vector3.ZERO, frames := 12) -> void:
	if center != Vector3.ZERO:
		game.shelter_camera.position = center
	for frame in (frames if not folder.is_empty() else 2):
		await get_tree().process_frame
	if not folder.is_empty():
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		check(img.save_png(folder.path_join(label + ".png")) == OK, "Screenshot " + label)


func until(stage: int) -> void:
	for i in 540:
		if watch.stage == stage:
			break
		game.game_flow._process(1.0 / 30)
	check(watch.stage == stage, "Reached stage %d" % stage)


func _tap(button: Control) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = button.get_global_rect().get_center()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click, true)


func _layout(night: bool) -> void:
	var hud := game.shelter_hud
	var strip := hud.outbreak_strip
	var clock := (hud._night_top_bar if night else hud._day_top_bar).get_node("TimeStrip") as Control
	var menu := hud.controls._menu
	check(strip.is_visible_in_tree(), "Watch is visible")
	check(not strip.get_global_rect().intersects(clock.get_global_rect()), "Watch clear of clock")
	check(not strip.get_global_rect().intersects(menu.get_global_rect()), "Watch clear of menu")
	check(strip.buttons[&"cover"].visible != night, "Only give a group order at home")
	for button: BaseButton in strip.buttons.values():
		if button.visible:
			check(button.size.x >= 48 and button.size.y >= 48, "Tap target " + button.name)
			check(strip.get_global_rect().encloses(button.get_global_rect()), "No overflow " + button.name)


func _run() -> void:
	ShelterMain.skip_autoload_on_boot = true
	AudioManager.settings_path = slot + ".cfg"
	game = CAMPAIGN.instantiate()
	game.active_save_path = slot
	add_child(game)
	game.game_flow.set_process(false)
	var hud := game.shelter_hud
	hud.story._process(10.2)
	await picture("opening", Vector3.ZERO, 5)
	check(hud.story.is_panel_open() and not hud.outbreak_strip.is_visible_in_tree(), "Opening hides orders")
	hud.story.skip()
	check("躲藏" in hud.controls._hint_lbl.text and "闹钟" in hud.controls._hint_lbl.text, "Watch controls in help")
	hud.new_run_dialog.open_panel()
	await picture("duration", Vector3.ZERO, 4)
	check(not hud.outbreak_strip.is_visible_in_tree(), "No orders over the new run dialog")
	hud.new_run_dialog.close_panel()
	game.shelter_camera.set_process(false)
	watch = (game.world_root.area as ShelterArea).watch
	var home := game.shelter_camera.position
	await picture("morning", home, 52)
	_layout(false)
	hud.toggle_controls_hint()
	await picture("help", Vector3.ZERO, 4)
	check(hud.controls._hint_panel.get_global_rect().end.y <= hud.controls.size.y, "Help fits")
	hud.controls.close_menu()
	var strip := game.shelter_hud.outbreak_strip
	GameState.start_placement_mode(&"bed")
	hud.toggle_controls_hint()
	check(GameState.is_placement_mode and hud.controls._hint_panel.visible, "Preparing to build with help open")
	GameState.run_state.day_minutes = 650
	until(STAGE.WARNING)
	await picture("warning", home, 20)
	check(AudioManager._sfx_last_played_msec.has(&"street_warning"), "Footsteps before entry")
	check("7秒" in strip.headline, "Visible warning countdown")
	check(not GameState.is_placement_mode and not hud.controls._hint_panel.visible and strip.is_visible_in_tree(),
			"Incoming search restores touch commands before entry")
	_tap(strip.status)
	check(game.shelter_camera._target_pos.x < 0, "Can pan to the entry")
	until(STAGE.APPROACH)
	for i in 42:
		game.game_flow._process(1.0 / 30)
	await picture("street", Vector3(-8.4, 2.46, 13.5), 8)
	until(STAGE.BATTER)
	for i in 77:
		game.game_flow._process(1.0 / 30)
	await picture("door", Vector3(-8.32, 1.93, 10.5), 11)
	var bubble: NpcTargetBubble = game.shelter_hud._npc_bubbles[watch.hunter.npc_id]
	check(bubble.visible and bubble.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"Show the battering status without blocking the door")
	var waves := game.shelter_hud.sound_wave_layer
	check(AudioManager._sfx_last_take.has(&"door_batter"), "Positional impact")
	check(waves.total_red_waves_emitted == 1, "Only the first blow made a red pulse")
	GameState.emit_noise(Vector3.ZERO, 9, &"player", &"pavle", 0.83)
	check(waves.total_player_waves_emitted == 1, "Player noise shows in the shelter")
	await picture("arrival", home, 3)
	until(STAGE.ENTER)
	var gate := watch.front
	check(gate.integrity.remaining == 0 and gate._leaf.rotation.z > -0.1, "Door starts falling on final impact")
	gate._process(DoorIntegrity.IMPACT_TIME)
	check(gate._leaf.rotation.z < -1.5, "Door rests on the floor inside")
	for i in 18:
		game.game_flow._process(1.0 / 30)
	await picture("threshold", Vector3(-8.32, 1.93, 10.5), 6)
	until(STAGE.SEARCH)
	for i in 133:
		game.game_flow._process(1.0 / 30)
	await picture("search", Vector3(-3.1, 2.65, 14.1), 9)
	await picture("overview", home, 20)
	check(AudioManager._sfx_last_played_msec.has(&"door_breach"), "Break sounds different from a blow")
	_tap(strip.buttons[&"clock"])
	check(game.world_root.area.response.rings == 3, "Tap to leave the alarm clock")
	await picture("clock", home, 3)
	check(strip.buttons[&"clock"].disabled, "Clock cannot be spammed")
	check(AudioManager._sfx_last_played_msec.has(&"clock_set"), "Winding the alarm")
	game.world_root.area.response.tick(4.1)
	check(AudioManager._sfx_last_played_msec.has(&"clock_ring"), "First ring at the original position")
	_tap(strip.buttons[&"cover"])
	for node in GameState.get_all_survivors():
		check(node.get_pending_interactable() is HidingAlcove or node.is_hiding(), "Group cover assigned")
	var roles := {&"katia": &"guard", &"pavle": &"scavenge"}
	check(game.enter_night_scavenge(&"pavle", &"bus_station", roles, BackpackInventory.new(10)), "Night entry")
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	var hunter := GameState.get_npc(&"infected_bus_station_0") as InfectedAgent
	check(hunter != null, "Found the runner")
	actor.position = Vector3(-7.33, 3.2, 0)
	hunter.set_process(false)
	hunter.facing_x = -1
	hunter.get_visual_node().snap_facing(-1)
	hunter.step_simulation(0.1)
	game.room_fog_manager.recompute_visibility()
	game.room_fog_manager.snap_fog_visuals()
	await picture("night", Vector3(-5.5, 4.88, 11), 20)
	_layout(true)
	bubble = game.shelter_hud._npc_bubbles[hunter.npc_id]
	check(bubble.visible and "推开" in bubble.get_action_tooltip(), "Scavenge prompt for an infected")
	hunter.position.x = actor.position.x + 0.75
	await picture("reach", Vector3.ZERO, 4)
	check(not strip.buttons[&"evade"].disabled, "Push offered in reach")
	check(bubble.mouse_filter == Control.MOUSE_FILTER_STOP and bubble._mark.can_push, "Badge ready at arm's length")
	_tap(strip.buttons[&"evade"])
	check(hunter.stagger > 0, "Touch order makes it stumble")
	check(AudioManager._sfx_last_played_msec.has(&"evade") and AudioManager._sfx_last_take.has(&"infected_call"),
			"Call and push cues")
	hunter.stagger = 0.0
	bubble._process(0)
	check(hunter.in_reach(actor) and not bubble._mark.can_push and bubble.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"Cooldown also disables the floating push prompt")
	hunter.is_visible_in_fog = false
	bubble._process(0)
	strip._process(0)
	check(not bubble.visible and hunter.display_name not in strip.headline and strip.status.disabled,
			"Never reveal a hidden infected through the watch or its tag")
	if not folder.is_empty():
		await _profiles()
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.reset_runtime(true)
	SaveManager.delete_save(slot)
	AudioManager.delete_settings(AudioManager.settings_path)
	print("=== Outbreak views: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _profiles() -> void:
	game.start_new_run()
	game.shelter_hud.story.skip()
	game.shelter_hud.hide()
	for resident in GameState.get_all_survivors():
		resident.hide()
	for i in 3:
		var kind: StringName = [&"listener", &"runner", &"heavy"][i]
		var npc := load("res://scenes/characters/infected.tscn").instantiate() as InfectedAgent
		game.world_root.area.add_child(npc)
		var spec := OutbreakSites.profile(kind, kind, 2, -1.8 + 1.8*i)
		spec.facing = 1 if i < 2 else -1
		npc.configure(spec, game.nav_graph, ShelterLayoutConfig.get_room_bays())
		npc.set_process(false)
		npc.get_visual_node().update_animation(0.1, &"Listen" if i == 0 else &"Brace", npc.facing_x, false)
	await picture("profiles", Vector3(0, 7.42, 5.85), 19)
