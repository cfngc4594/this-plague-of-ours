extends Node

const CAMPAIGN: PackedScene = preload("res://scenes/outbreak.tscn")
var _slot := "user://outbreak_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _game: ShelterMain
var _passed := 0
var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("[FAIL] " + label)


func _boot() -> void:
	_game = CAMPAIGN.instantiate()
	_game.active_save_path = _slot
	add_child(_game)
	_game.shelter_hud.story.skip()
	_game.game_flow.set_process(false)


func _shutdown() -> void:
	_game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.reset_runtime(true)


func _run() -> void:
	seed(628)
	AudioManager.settings_path = _slot + ".cfg"
	ShelterMain.skip_autoload_on_boot = false
	await _check_save_isolation()
	SaveManager.delete_save(_slot)
	AudioManager.delete_settings(AudioManager.settings_path)
	print("=== Outbreak: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _check_save_isolation() -> void:
	var classic := RunState.create_new_run()
	classic.day = 4
	var other := _slot + ".original"
	_check(SaveManager.DEFAULT_SAVE_PATH != SaveManager.OUTBREAK_SAVE_PATH, "Distinct campaign files")
	_check(not RunStateCodec.encode(classic).has("outbreak"), "Original schema stays untouched")
	_check(SaveManager.save_run(classic, other), "Seed a classic save")
	var before := FileAccess.get_file_as_string(other)
	_boot()
	var rs := GameState.run_state
	_check(rs.outbreak != null and rs.day == 1, "New outbreak boot")
	_check(not _game.reload_from_save(other) and GameState.run_state == rs, "Reject cross-campaign load")
	rs.outbreak.intrusions = 2
	_check(SaveManager.save_run(rs, _slot), "Save independent campaign")
	await _shutdown()
	_boot()
	_check(GameState.run_state.outbreak.intrusions == 2, "Outbreak state survives a full restart")
	_game.start_new_run(6)
	_game.shelter_hud.story.skip()
	rs = GameState.run_state
	_check(rs.ceasefire_target_day == 6 and rs.outbreak.intrusions == 0, "New short run retains mode")
	_check(before == FileAccess.get_file_as_string(other), "Original save unchanged")
	_check(SaveManager.load_run(other).outbreak == null, "No implicit migration")
	SaveManager.delete_save(other)
	await _shutdown()
