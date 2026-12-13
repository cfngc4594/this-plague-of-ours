extends Node

const CAMPAIGN := preload("res://scenes/outbreak.tscn")
var game: ShelterMain
var slot := "user://infection_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
const RIDER := &"pavle"
const NEIGHBOR := &"katia"
const Stage := BiteClock.Stage
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("[FAIL] " + label)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_clocks()
	seed(628)
	AudioManager.settings_path = slot + ".cfg"
	ShelterMain.skip_autoload_on_boot = true
	game = CAMPAIGN.instantiate()
	game.active_save_path = slot
	add_child(game)
	game.game_flow.set_process(false)
	game.shelter_hud.story.skip()
	_night_bite()
	_conversion_record()
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.reset_runtime(true)
	SaveManager.delete_save(slot)
	AudioManager.delete_settings(AudioManager.settings_path)
	print("=== Infection: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _clocks() -> void:
	var run := RunState.create_new_run(12, true)
	var now := BiteClock.at(2, 1500.0)
	var clock := run.outbreak.add_bite(RIDER, now)
	check(now == BiteClock.at(3, 60.0), "Night timestamps use the same calendar")
	check(clock.stage(now) == Stage.LATENT and clock.countdown(now) == "6:00", "Six hours of play time")
	check(clock.stage(now + 239.9) == Stage.LATENT and clock.stage(now + 240) == Stage.FEVER, "Fever threshold")
	check(clock.stage(now + 330) == Stage.CRITICAL and clock.countdown(now + 359.9) == "0:01", "Last warning")
	check(clock.stage(now + 360) == Stage.TURNED, "Expiry")
	run.outbreak.add_bite(NEIGHBOR, now + 10)
	run.outbreak.add_bite(RIDER, now + 19)
	check(clock.due == now + 300 and clock.count == 2, "A new bite advances the deadline")
	clock.bitten_again(now + 260)
	check(clock.due == now + 290, "Preserve a short final window")
	clock.bitten_again(now + 287)
	check(clock.due == now + 290, "Repeated hits never give time back")
	run.prepare_for_new_day()
	check(run.outbreak.bites.size() == 2, "Dawn does not clear infection")
	var copy := RunState.new()
	check(copy.from_json(run.to_json()), "Read campaign from JSON")
	var restored := copy.outbreak.bites[RIDER]
	check(restored.snapshot() == clock.snapshot() and restored != clock, "Exact deadline after saving")
	check(copy.outbreak.bites[NEIGHBOR].remaining(now + 70) == 300, "Independent timers")
	var data := run.to_dict()
	data.outbreak.bites["unknown"] = clock.snapshot()
	data.outbreak.bites[String(RIDER)] = {"due": false}
	check(copy.from_dict(data) and copy.outbreak.bites.keys() == [NEIGHBOR], "Ignore broken and orphan entries")
	data.outbreak.erase("bites")
	check(copy.from_dict(data) and copy.outbreak.bites.is_empty(), "Pre-bite outbreak save")
	check(not RunState.create_new_run().to_dict().has("outbreak"), "No changes in the classic campaign")


func _new_day() -> void:
	game.start_new_run()
	game.shelter_hud.story.skip()


func _enter_station() -> void:
	var roles := {RIDER: &"scavenge", NEIGHBOR: &"guard"}
	check(game.enter_night_scavenge(RIDER, &"bus_station", roles, BackpackInventory.new(10)), "Bus station")


func _night_bite() -> void:
	_new_day()
	_enter_station()
	var outbreak := GameState.run_state.outbreak
	GameState.apply_damage_to_night_scavenger(2.0, "普通伤害")
	check(outbreak.bites.is_empty(), "Injury alone is not a bite")
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	actor.position = Vector3(-6, 3.2, 0)
	var hunter := GameState.get_npc(&"infected_bus_station_0") as InfectedAgent
	hunter.facing_x = -1
	for i in 17:
		hunter.step_simulation(0.05)
	check(outbreak.bites.has(RIDER), "An infected that catches the scavenger passes on the infection")
	if not outbreak.bites.has(RIDER):
		return
	var clock := outbreak.bites[RIDER]
	check(clock.count == 1 and clock.remaining(GameState.campaign_minutes()) == 360, "One bite per impact")
	GameState.push_modal_pause()
	GameState.advance_night_clock(12)
	GameState.pop_modal_pause()
	check(clock.remaining(GameState.campaign_minutes()) == 360, "Modal pauses incubation")
	GameState.advance_night_clock(245.0 / ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC)
	check(clock.stage(GameState.campaign_minutes()) == Stage.FEVER, "Fever at night after midnight")
	check(game.game_flow.save_night_progress() and game.reload_from_save(), "Save an infected scavenger")
	var copy := GameState.run_state.outbreak.bites[RIDER]
	check(copy.due == clock.due and copy.remaining(GameState.campaign_minutes()) == 115, "Resume in fever")


func _conversion_record() -> void:
	_new_day()
	var run := GameState.run_state
	var actor := GameState.get_survivor(RIDER) as SurvivorAgent
	actor.position = Vector3(2.5, 3.2, 0)
	actor.facing_x = -1
	var system := GameState.infection
	check(not system.turn(RIDER), "An unbitten resident does not turn")
	system.bite(RIDER)
	check(system.turn(RIDER) and not system.turn(RIDER, &"", true), "Exactly one turn per teammate")
	var st := run.get_survivor_state(RIDER)
	check(not st.is_alive and st.history.turned_day == 1 and st.death_note.contains("尸变"), "Loss in the roster")
	check(run.outbreak.bites.is_empty() and run.get_alive_survivor_ids() == [NEIGHBOR], "No further countdown")
	var copy := RunState.new()
	run.prepare_for_new_day()
	check(copy.from_json(run.to_json()), "Load after dawn")
	var record := copy.outbreak.turned[RIDER]
	check(record.spot.is_equal_approx(actor.position) and record.facing == -1 and record.is_home(), "Retain the spot in the room")
	var data := run.to_dict()
	data.outbreak.turned[String(NEIGHBOR)] = record.snapshot()
	data.outbreak.bites[String(RIDER)] = BiteClock.new(0).snapshot()
	data.outbreak.turned.unknown = record.snapshot()
	check(copy.from_dict(data) and copy.outbreak.turned.keys() == [RIDER] and copy.outbreak.bites.is_empty(), "Reject conflicting records")
