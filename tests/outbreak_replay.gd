extends Node

## Run the first intrusion with ordinary inputs and an uninterrupted SceneTree.
## The only setup shortcuts are skipping the prologue and starting at 10:44.
## The camera is independent of the simulation so Movie Maker can follow it.
const CAMPAIGN := preload("res://scenes/outbreak.tscn")
const Stage := ShelterWatch.Stage
const CLOCK_SPOT := Vector3(-5.4, 3.2, 0)
var slot := "user://outbreak_replay_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var game: ShelterMain
var watch: ShelterWatch
var rider: SurvivorAgent
var neighbor: SurvivorAgent
var response: OutbreakResponse
var title := "Outbreak replay"
var elapsed := 0.0
var step := 0
var alarm := 0.0
var heard := false
var found := false
var reached_top := false
var passed := 0
var failed := 0
var over := false
var trace := "--trace" in OS.get_cmdline_user_args()
var overview: Vector3


func _ready() -> void:
	seed(303)
	ShelterMain.skip_autoload_on_boot = true
	AudioManager.settings_path = slot + ".cfg"
	game = CAMPAIGN.instantiate()
	game.active_save_path = slot
	add_child(game)
	game.shelter_hud.story.skip()
	game.shelter_camera.set_process(false)
	overview = game.shelter_camera.position
	watch = (game.world_root.area as ShelterArea).watch
	response = game.world_root.area.response
	rider = GameState.get_survivor(&"pavle")
	neighbor = GameState.get_survivor(&"katia")
	GameState.run_state.day_minutes = 644


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("[FAIL] %.2f %s" % [elapsed, label])


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		get_viewport().push_input(event, true)


func _process(delta: float) -> void:
	if over:
		return
	var previous := elapsed
	elapsed += delta
	var hunter := watch.hunter
	if trace and int(previous) != int(elapsed):
		var action := "%s %s %s" % [hunter.get_state_label(), hunter.position, hunter.mind.point] if hunter else "-"
		print("t=%d %s %s %s %s" % [elapsed, Stage.keys()[watch.stage], neighbor.position, rider.position, action])
	match step:
		0:
			if elapsed > 1.85:
				_check(watch.stage == Stage.WARNING, "Warning before the group order")
				_press(KEY_G)
				step += 1
		1:
			if watch.stage == Stage.ENTER:
				_check(watch.hits == 5 and watch.front.integrity.remaining == 0, "Entrance breached by repeated impacts")
				_check(rider.is_hiding_undetected() and neighbor.is_hiding_undetected(), "Both residents took cover")
				_check_cards()
				step += 1
		2:
			if watch.stage == Stage.SEARCH:
				_press(KEY_2)
				_check(GameState.get_selected_survivor() == neighbor, "Select the upstairs resident")
				_check(neighbor.command_move_to(CLOCK_SPOT), "Walk away from the hiding place")
				step += 1
		3:
			if not neighbor.is_busy():
				_press(KEY_R)
				alarm = elapsed
				_check(response.rings == 3 and response.clock_position.distance_to(CLOCK_SPOT) < 0.2, "Clock armed upstairs")
				step += 1
		4:
			if elapsed > alarm + 0.43:
				_press(KEY_G)
				step += 1
		5:
			if hunter:
				heard = heard or (response.rings < 3 and hunter.mind.lead == InfectedMemory.Lead.SOUND and
						hunter.mind.point.distance_to(CLOCK_SPOT) < 0.22)
				found = found or (heard and hunter.position.distance_to(CLOCK_SPOT) < 0.3 and
						hunter.activity == InfectedAgent.Activity.LISTEN)
				reached_top = reached_top or hunter.position.y > 6.37
			if watch.stage == Stage.CLEAR:
				_check(heard and response.rings == 0, "The sound, not a resident, supplied the clue")
				_check(found, "The searcher physically checked the clock upstairs")
				_check(reached_top, "The search continued to the third floor")
				_check(rider.is_hiding_undetected() and neighbor.is_hiding_undetected(), "Both survived in cover")
				_check(GameState.run_state.outbreak.intrusions == 1, "One intrusion")
				step += 1
				alarm = elapsed
		6:
			if elapsed > alarm + 1.6:
				_finish()
				return
	_frame()
	if elapsed > 105:
		_check(false, "Replay timed out at step %d" % step)
		_finish()


func _check_cards() -> void:
	for card: SurvivorCard in game.shelter_hud._switcher_panel._cards.values():
		var label := card._status_label
		var text_width := label.get_theme_font("font").get_string_size(label.text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		_check("楼" in label.text and text_width <= label.size.x, "Cover location fits " + card.display_name)


func _frame() -> void:
	var street := Vector3(-10.0, 2.34, 13.8)
	var gate := Vector3(-8.48, 1.94, 10.8)
	var hall := Vector3(-3.48, 3.15, 17.2)
	var stairs := Vector3(-0.68, 3.31, 14.7)
	var clock_room := Vector3(-4.25, 4.43, 11.4)
	var landing := Vector3(-0.64, 6.23, 15.2)
	var attic := Vector3(-3.8, 7.67, 13.5)
	var point := overview.lerp(street, smoothstep(3.8, 7.9, elapsed))
	point = point.lerp(gate, smoothstep(8.6, 12.5, elapsed))
	point = point.lerp(hall, smoothstep(18.2, 21.45, elapsed))
	point = point.lerp(stairs, smoothstep(28.9, 32.75, elapsed))
	point = point.lerp(clock_room, smoothstep(34.13, 37.8, elapsed))
	point = point.lerp(landing, smoothstep(40.0, 45.2, elapsed))
	point = point.lerp(attic, smoothstep(52.7, 57.3, elapsed))
	point = point.lerp(overview, smoothstep(59.8, 64.3, elapsed))
	point = point.lerp(hall, smoothstep(69.1, 73.0, elapsed))
	point = point.lerp(street, smoothstep(74.5, 79.7, elapsed))
	game.shelter_camera.position = point


func _finish() -> void:
	over = true
	# Allow the offline mixer to retire both looping streams before exit.
	AudioManager.stop_all_audio()
	game.queue_free()
	for i in 5:
		await get_tree().process_frame
	GameState.reset_runtime(true)
	SaveManager.delete_save(slot)
	AudioManager.delete_settings(AudioManager.settings_path)
	print("=== %s: %d passed, %d failed ===" % [title, passed, failed])
	get_tree().quit(1 if failed else 0)
