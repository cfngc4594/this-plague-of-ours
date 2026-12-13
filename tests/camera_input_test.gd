extends Node

## Exercise the viewport and HUD, including Godot's input dispatch.
const MAIN: PackedScene = preload("res://scenes/main.tscn")
var _passed := 0
var _failed := 0
var _camera: ShelterCamera
var _center: Vector2


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("[FAIL] " + what)


func _run() -> void:
	var slot := "user://camera_test_%d.json" % OS.get_process_id()
	var audio := "user://camera_test_%d.cfg" % OS.get_process_id()
	ShelterMain.skip_autoload_on_boot = true
	AudioManager.settings_path = audio
	var main := MAIN.instantiate() as ShelterMain
	main.active_save_path = slot
	add_child(main)
	_check(ProjectSettings.get_setting("display/window/handheld/orientation") == DisplayServer.SCREEN_SENSOR_LANDSCAPE,
		"Native handhelds allow both landscape directions")
	var opening_time := main.shelter_hud.story._seconds
	main._set_rotation_pause(true)
	await get_tree().process_frame
	_check(main.shelter_hud.story._seconds == opening_time, "Rotation prompt holds the opening")
	main._set_rotation_pause(false)
	main.shelter_hud.story.skip()
	_camera = main.shelter_camera
	await get_tree().process_frame
	_center = get_viewport().get_visible_rect().get_center()
	_check(_camera == get_viewport().get_camera_3d(), "The rendered camera receives input")
	_key(KEY_Z)
	_check(is_equal_approx(_camera.get_target_zoom_z(), 14.8), "Z selects the original closeup")
	_key(KEY_Z)
	_check(is_equal_approx(_camera.get_target_zoom_z(), ShelterConstants.CAMERA_DEFAULT_Z), "Z restores the three-storey overview")
	await _check_keyboard_zoom()
	await _check_pan("Day")
	await _check_zoom("Day")
	await _check_day_popovers(main.shelter_hud)
	var roles := {&"katia": &"scavenge", &"pavle": &"guard"}
	_scroll(Vector2(0, -0.5))
	_check(main.enter_night_scavenge(&"katia", &"abandoned_house", roles, BackpackInventory.new()), "Enter night")
	await get_tree().process_frame
	await _check_pan("Night")
	var actions := main.shelter_hud.action_choice_popup
	actions.open_for_interactable(GameState.get_interactable(&"ah_door_f0_west"))
	await get_tree().process_frame
	_check_popover(actions.get_node("%Choices").get_child(1), "Door actions")
	actions.close_popup()
	await _check_zoom("Night")
	_check(_camera.is_focusing_node(GameState.get_survivor(&"katia")), "Zoom keeps the night follow target")
	main.complete_night_evacuation(false, false, slot, false)
	await get_tree().process_frame
	await _check_pan("Return")
	await _check_zoom("Return")
	await _check_scroll_boundaries()
	await _check_phone_layout(main)
	main.queue_free()
	await get_tree().process_frame
	SaveManager.delete_save(slot)
	AudioManager.delete_settings(audio)
	print("=== Camera input: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _check_phone_layout(main: ShelterMain) -> void:
	var hud := main.shelter_hud
	var window := get_window()
	var bar := hud._day_top_bar
	var menu: Button = hud.controls.get_node("%Menu")
	var fast: Button = bar.get_node("TimeStrip/SpeedRow/Fast")
	var inventory := hud.inventory_panel
	var shell: Control = inventory.get_node("Center/ModalShell")
	var split: BoxContainer = shell.get_node("Split")
	_camera.frame_shelter()
	window.size = Vector2i(844, 390)
	for frame in 3:
		await get_tree().process_frame
	var bounds := window.get_visible_rect()
	var scale_factor := window.size.x / bounds.size.x
	for target: Control in [fast, menu, bar.get_node("Inventory"), bar.get_node("EndDay")]:
		_check(target.size.y * scale_factor >= 34, "Phone touch area: " + target.name)
	_check(not menu.get_global_rect().intersects(bar.get_node("TimeStrip").get_global_rect()),
		"Landscape menu clears the clock")
	_tap(fast)
	_check(GameState.time_scale == 2.0, "Phone tap reaches the fast button")
	var minutes := GameState.run_state.day_minutes
	main._set_rotation_pause(true)
	main._set_rotation_pause(true)
	_key(KEY_P)
	await get_tree().process_frame
	_check(get_tree().paused and GameState.run_state.day_minutes == minutes, "Rotation holds the clock")
	main._set_rotation_pause(false)
	await get_tree().process_frame
	_check(GameState.time_scale == 2.0 and GameState.run_state.day_minutes > minutes,
		"Rotation restores fast play and ignores input behind the prompt")
	_tap(menu)
	await get_tree().process_frame
	var actions: Control = hud.controls.get_node("%Actions")
	_check(actions.visible and bounds.encloses(actions.get_global_rect()), "Phone menu stays on screen")
	_tap(menu)
	_tap(bar.get_node("Inventory"))
	await get_tree().process_frame
	main._set_rotation_pause(true)
	main._set_rotation_pause(false)
	_check(inventory.visible and GameState.is_modal_open() and not split.vertical and bounds.encloses(shell.get_global_rect()),
		"Inventory retains its pause and side-by-side panels across rotation")
	for extent in [Vector2i(390, 844), Vector2i(667, 375), Vector2i(1024, 768), Vector2i(1680, 720), Vector2i(1280, 720)]:
		window.size = extent
		for frame in 3:
			await get_tree().process_frame
		bounds = window.get_visible_rect()
		_check(absf(bounds.size.aspect() - maxf(Vector2(extent).aspect(), 4.0 / 3.0)) < 0.005,
			"Landscape framing at " + str(extent))
		_check(not split.vertical and bounds.encloses(shell.get_global_rect()),
			"Open inventory adapts to " + str(extent))
	_tap(inventory.get_node("%ExitButton"))
	_check(not inventory.visible and window.content_scale_size == Vector2i(1280, 720),
		"Desktop layout and input recover after phone rotation")
	GameState.set_time_scale(0.0)
	main._set_rotation_pause(true)
	main._set_rotation_pause(false)
	_check(GameState.time_scale == 0.0 and not get_tree().paused, "Player pause survives rotation")


func _tap(control: Control) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = control.get_global_transform_with_canvas() * (control.size * 0.5)
		get_viewport().push_input(event, true)


func _check_keyboard_zoom() -> void:
	var start := _camera.get_target_zoom_z()
	for code in [KEY_EQUAL, KEY_MINUS]:
		var before := _camera.get_target_zoom_z()
		_send_key(code, true)
		for frame in 4:
			await get_tree().process_frame
		_send_key(code, false)
		var after := _camera.get_target_zoom_z()
		_check(after < before if code == KEY_EQUAL else after > before, "Held zoom key " + OS.get_keycode_string(code))
	_camera.set_zoom_z(start, true)


func _check_pan(stage: String) -> void:
	var start := _camera.get_target_zoom_z()
	var origin := _camera._target_pos
	var screen_x := _camera.unproject_position(Vector3.ZERO).x
	var focus := _camera.get_focused_node()
	_scroll(Vector2(1, -0.1))
	_check(is_equal_approx(_camera.get_target_zoom_z(), start), stage + " horizontal swipe leaves zoom unchanged")
	var moved := _camera._target_pos
	_check(moved.x > origin.x and moved.y == origin.y, stage + " horizontal swipe pans right only")
	_check(not _camera.is_focusing(), stage + " manual pan releases follow")
	_scroll(Vector2(1, -0.1))
	_check(_camera._target_pos == moved, stage + " repeated delivery in the same frame pans once")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_camera.unproject_position(Vector3.ZERO).x < screen_x, stage + " rendered world moves left")
	_scroll(Vector2(-1, 1.5))
	_check(_camera._target_pos.is_equal_approx(origin), stage + " horizontal lock ignores diagonal drift on reversal")
	_scroll(Vector2.ZERO)
	if focus != null:
		_key(KEY_F)
		_check(_camera.is_focusing_node(focus), stage + " follow resumes after panning")
	var before := _camera._target_pos
	_scroll(Vector2(0.01, 0))
	_check(_camera._target_pos == before and _camera.get_focused_node() == focus, stage + " ignores trackpad jitter")
	_scroll(Vector2.ZERO)


func _check_scroll_boundaries() -> void:
	var start := _camera.get_target_zoom_z()
	_scroll(Vector2(1, 0))
	await get_tree().create_timer(0.22).timeout
	_scroll(Vector2(0, -1))
	_check(is_equal_approx(_camera.get_target_zoom_z(), start - 1.85), "New swipe after idle selects a fresh axis")
	_scroll(Vector2.ZERO)
	_scroll(Vector2(-100, 0))
	var left := _camera._target_pos
	_scroll(Vector2(-1, 0))
	_check(left.x < 0 and left.x >= ShelterConstants.WORLD_MIN_X and _camera._target_pos == left,
		"Long swipe stops at the left pan limit")
	_scroll(Vector2(100, 0))
	_check(_camera._target_pos.x <= ShelterConstants.WORLD_MAX_X and is_equal_approx(_camera._target_pos.x, -left.x),
		"Long swipe stops at the right pan limit")
	_scroll(Vector2.ZERO)
	_camera.set_zoom_z(start, true)
	_camera.frame_front_door(GameState.get_front_door_position())
	var door := _camera._target_pos
	_scroll(Vector2(-0.25, 0))
	_check(_camera._target_pos == door, "Panning farther out from the visitor framing does not jump back")
	_scroll(Vector2(0.25, 0))
	var shift := _camera._target_pos - door
	_check(shift.x > 0 and shift.x < 0.5 and shift.y == 0.0 and shift.z == 0.0,
		"Panning back from the visitor framing retains its height and scale")


func _check_day_popovers(hud: ShelterHud) -> void:
	hud.audio_settings_panel.open_panel()
	await get_tree().process_frame
	_check_popover(hud.audio_settings_panel.get_node("%MasterSlider"), "Audio slider")
	hud.audio_settings_panel.close_panel()
	var card := hud._switcher_panel.get_child(0) as SurvivorCard
	card.toggle_bio_popover()
	await get_tree().process_frame
	_check_popover(card.get_node("%BioPopover"), "Survivor details")
	card.close_bio_popover()


func _check_popover(control: Control, label: String) -> void:
	_check(control.is_visible_in_tree() and not GameState.is_modal_open(), label + " is an active non-pausing menu")
	_scroll(Vector2.ZERO)
	var start := _camera._target_pos
	var focus := _camera.get_focused_node()
	var scroll := InputEventPanGesture.new()
	scroll.position = control.get_global_transform_with_canvas() * (control.size * 0.5)
	scroll.delta = Vector2(1, 0)
	get_viewport().push_input(scroll, true)
	_check(_camera._target_pos == start and _camera.get_focused_node() == focus, label + " blocks trackpad pan")


func _check_zoom(stage: String) -> void:
	var start := _camera.get_target_zoom_z()
	var width := _projected_width()
	# Reproduce the editor forwarding the same gesture twice in one frame.
	_pinch(1.25)
	_pinch(1.25)
	_check(is_equal_approx(_camera.get_target_zoom_z(), start / 1.25), stage + " applies pinch once")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_projected_width() > width, stage + " pinch actually enlarges the rendered world")
	_pinch(0.8)
	_check(is_equal_approx(_camera.get_target_zoom_z(), start), stage + " inverse pinch restores scale")
	_scroll(Vector2(0, -0.5))
	_check(is_equal_approx(_camera.get_target_zoom_z(), start - 0.925), stage + " scroll respects fractional steps")
	var vertical := _camera._target_pos
	_scroll(Vector2(1, 0))
	_check(_camera._target_pos == vertical, stage + " vertical lock ignores horizontal drift")
	await get_tree().process_frame
	_scroll(Vector2(0, -0.5))
	_check(is_equal_approx(_camera.get_target_zoom_z(), start - 1.85), stage + " continuous scrolling across frames")
	_scroll(Vector2(0, 1))
	_check(is_equal_approx(_camera.get_target_zoom_z(), start), stage + " reverse scroll restores scale")
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	_check(is_equal_approx(_camera.get_target_zoom_z(), start - 1.85), stage + " mouse wheel step unchanged")
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_check(is_equal_approx(_camera.get_target_zoom_z(), start), stage + " inverse wheel restores scale")
	_key(KEY_I)
	_check(GameState.is_modal_open(), stage + " inventory opens")
	var before := _camera._target_pos
	_scroll(Vector2.ZERO)
	_scroll(Vector2(1, 0))
	_check(_camera._target_pos == before, stage + " inventory blocks horizontal pan")
	_pinch(1.5)
	_scroll(Vector2(0, -1))
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	_key(KEY_Z)
	_check(is_equal_approx(_camera.get_target_zoom_z(), start), stage + " inventory blocks camera controls")
	_key(KEY_I)
	_check(not GameState.is_modal_open(), stage + " inventory closes")
	_pinch(8.0)
	_check(is_equal_approx(_camera.get_target_zoom_z(), 10.5), stage + " close limit")
	_pinch(0.1)
	_check(is_equal_approx(_camera.get_target_zoom_z(), 31.5), stage + " far limit")
	_camera.set_zoom_z(start, true)


func _projected_width() -> float:
	return _camera.unproject_position(Vector3.ZERO).distance_to(_camera.unproject_position(Vector3.RIGHT))


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _pinch(factor: float) -> void:
	var event := InputEventMagnifyGesture.new()
	event.position = _center
	event.factor = factor
	_send(event)


func _scroll(delta: Vector2) -> void:
	var event := InputEventPanGesture.new()
	event.position = _center
	event.delta = delta
	_send(event)


func _wheel(button: MouseButton) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = _center
		event.global_position = _center
		event.pressed = pressed
		_send(event)


func _key(code: Key) -> void:
	_send_key(code, true)
	_send_key(code, false)


func _send_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	_send(event)
