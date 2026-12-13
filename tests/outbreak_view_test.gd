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
	if DisplayServer.get_name() != "headless" and not args.is_empty():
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


func _run() -> void:
	ShelterMain.skip_autoload_on_boot = true
	AudioManager.settings_path = slot + ".cfg"
	game = CAMPAIGN.instantiate()
	game.active_save_path = slot
	add_child(game)
	game.game_flow.set_process(false)
	game.shelter_hud.story.skip()
	game.shelter_camera.set_process(false)
	watch = (game.world_root.area as ShelterArea).watch
	var home := game.shelter_camera.position
	await picture("morning", home, 52)
	GameState.run_state.day_minutes = 650
	until(STAGE.WARNING)
	await picture("warning", home, 20)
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
	check(waves.total_red_waves_emitted == 1, "Only the first blow made a red pulse")
	GameState.emit_noise(Vector3.ZERO, 9, &"player", &"pavle", 0.83)
	check(waves.total_player_waves_emitted == 1, "Player noise shows in the shelter")
	await picture("arrival", home, 3)
	until(STAGE.SEARCH)
	for i in 133:
		game.game_flow._process(1.0 / 30)
	await picture("search", Vector3(-3.1, 2.65, 14.1), 9)
	await picture("overview", home, 20)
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
	bubble = game.shelter_hud._npc_bubbles[hunter.npc_id]
	check(bubble.visible and "推开" in bubble.get_action_tooltip(), "Scavenge prompt for an infected")
	hunter.is_visible_in_fog = false
	bubble._process(0)
	check(not bubble.visible, "Never reveal a hidden infected through its tag")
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
