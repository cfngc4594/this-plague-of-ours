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
	_camera = main.shelter_camera
	await get_tree().process_frame
	_center = get_viewport().get_visible_rect().get_center()
	_check(_camera == get_viewport().get_camera_3d(), "The rendered camera receives input")
	_key(KEY_Z)
	_check(is_equal_approx(_camera.get_target_zoom_z(), 14.8), "Z selects the original closeup")
	_key(KEY_Z)
	_check(is_equal_approx(_camera.get_target_zoom_z(), 28.3), "Z restores the original overview")
	await _check_keyboard_zoom()
	await _check_zoom("Day")
	var roles := {&"katia": &"scavenge", &"pavle": &"guard"}
	_check(main.enter_night_scavenge(&"katia", &"abandoned_house", roles, BackpackInventory.new()), "Enter night")
	await get_tree().process_frame
	await _check_zoom("Night")
	_check(_camera.is_focusing_node(GameState.get_survivor(&"katia")), "Zoom keeps the night follow target")
	main.complete_night_evacuation(false, false, slot, false)
	await get_tree().process_frame
	await _check_zoom("Return")
	main.queue_free()
	await get_tree().process_frame
	SaveManager.delete_save(slot)
	AudioManager.delete_settings(audio)
	print("=== Camera input: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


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
	_scroll(Vector2(1, -0.1))
	_check(is_equal_approx(_camera.get_target_zoom_z(), start), stage + " ignores horizontal swipe")
	_scroll(Vector2(0, -0.5))
	_check(is_equal_approx(_camera.get_target_zoom_z(), start - 0.925), stage + " scroll respects fractional steps")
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
