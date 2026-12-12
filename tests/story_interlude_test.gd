extends Node

## Exercise both automatic and player-driven exits through the live game flow.
const MAIN := preload("res://scenes/main.tscn")
const Moment := preload("res://scripts/ui/story_interlude.gd").Moment
var _path := "user://story_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _main: ShelterMain
var _hud: ShelterHud
var _passed := 0
var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("[FAIL] " + detail)


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _boot() -> void:
	_main = MAIN.instantiate()
	_main.active_save_path = _path
	add_child(_main)
	_hud = _main.shelter_hud
	GameState.night_raid_roll_override = 1.0


func _expect(moment: int) -> void:
	_check(_hud.story.is_panel_open() and _hud.story.moment == moment, "Expected " + Moment.keys()[moment])
	_check(not _hud.get_node("HudRoot").is_visible_in_tree() and not GameState.is_clock_running(),
		"Only the story is visible and time is suspended")


func _playing() -> void:
	_check(not _hud.story.is_panel_open() and _hud.get_node("HudRoot").is_visible_in_tree(), "Return to HUD")
	_check(GameState.is_clock_running() and not GameState.is_modal_open(), "Resume without a leaked pause")
	_check(_main.shelter_camera.is_processing(), "Camera restored")


func _run() -> void:
	AudioManager.settings_path = _path + ".cfg"
	_boot()
	var intro := _hud.story
	var camera := _main.shelter_camera
	var start := GameState.run_state.day_minutes
	_expect(Moment.OPENING)
	await get_tree().process_frame
	_key(KEY_I)
	_key(KEY_Z)
	_check(not _hud.inventory_panel.visible and is_equal_approx(camera.get_target_zoom_z(), 28.3),
		"Opening blocks inventory and zoom")
	intro._process(11.0)
	GameState.advance_daytime_clock(30.0)
	_check(GameState.run_state.day_minutes == start and _main.game_flow.voices._lines.is_empty(),
		"The first day and the thought wait for the opening")
	_key(KEY_SPACE)
	_playing()
	_check(not camera.is_focusing() and camera.position.is_equal_approx(camera._day_center),
		"Skip never starts follow and restores the authored shot")
	_check(_main.game_flow.voices._lines.size() == 1, "One thought after skip")
	_check(SaveManager.save_run(GameState.run_state, _path), "Save at home on day one")
	_main.start_new_run(6)
	_expect(Moment.OPENING)
	_check(_main.reload_from_save(), "Load while the camera is moving")
	_playing()
	_check(_main.game_flow.voices._lines.is_empty(), "Loading cancels the old thought")
	_main.start_new_run(6)
	intro._process(16.0)
	_check(camera.position.x < 0.0 and camera.position.z < camera.get_target_zoom_z(), "Street-to-house track")
	intro._process(3.1)
	_playing()
	_check(camera.position.is_equal_approx(camera._day_center), "Automatic finish restores camera")
	camera.focus_on_node(GameState.get_selected_survivor())
	GameState.request_end_day()
	_hud.overnight_panel._on_confirm_pressed()
	_check(_hud.overnight_panel.visible and not intro.visible, "Read the report before the transition")
	_hud.overnight_panel._on_confirm_pressed()
	_expect(Moment.MORNING)
	intro._process(2.2)
	_playing()
	_check(camera.is_focusing(), "Morning in the same house preserves the selected camera follow")
	_check(GameState.run_state.day == 2, "Only one night settled")

	# Day 3 in a short campaign is both a loss and the first morning of winter.
	var roles := {&"pavle": &"scavenge", &"katia": &"sleep_floor"}
	_check(_main.enter_night_scavenge(&"pavle", &"abandoned_house", roles, BackpackInventory.new()), "Go out")
	_main.complete_night_after_scavenger_death(&"pavle")
	_hud.overnight_panel._on_confirm_pressed()
	_expect(Moment.LOSS)
	_check(intro._remembered == &"pavle", "Only the newly lost survivor is remembered")
	intro._process(5.8)
	_expect(Moment.COLD)
	_check(_main.weather_atmosphere.is_cold_wave_active(), "The visible snow agrees with the date")
	_key(KEY_ESCAPE)
	_playing()
	_check(GameState.run_state.day == 3, "Skipping two linked events does not advance the date")
	GameState.request_end_day()
	_hud.overnight_panel._on_confirm_pressed()
	_hud.overnight_panel._on_confirm_pressed()
	_expect(Moment.MORNING)
	intro.get_node("Skip").pressed.emit()
	_playing()
	_main.start_new_run()
	_key(KEY_ENTER)
	GameState.run_state.day = 12
	GameState.request_end_day()
	_hud.overnight_panel._on_confirm_pressed()
	_expect(Moment.PEACE)
	_check(SaveManager.load_run(_path).is_victory_reached(), "Victory is durable before the last shot")
	intro._process(5.3)
	_check(_hud.epilogue_panel.is_victory_shown() and not GameState.is_clock_running(), "Photo wall owns the pause")
	_key(KEY_SPACE)
	_check(not _hud.epilogue_panel.get_node("%SkipReveal").visible, "Skip photo development")
	_check(_main.reload_from_save() and _hud.epilogue_panel.is_victory_shown() and not intro.visible,
		"Loading an ending goes straight to the wall")
	_hud.epilogue_panel._endless_btn.pressed.emit()
	_expect(Moment.COLD)
	intro.skip()
	_playing()
	_check(GameState.run_state.endless_mode and GameState.run_state.day == 13, "Endless starts on the same dawn")
	_main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_boot()
	_expect(Moment.OPENING)
	_check(_main.reload_from_save() and GameState.run_state.endless_mode, "Existing record remains available after the opening starts")
	_playing()
	_main.start_new_run()
	_expect(Moment.OPENING)
	_main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not GameState.is_modal_open(), "Unloading mid-shot releases the pause")
	SaveManager.delete_save(_path)
	AudioManager.delete_settings(AudioManager.settings_path)
	print("=== Story interludes: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)
