extends Node

const CAMPAIGN: PackedScene = preload("res://scenes/outbreak.tscn")
const Stage := ShelterWatch.Stage
var game: ShelterMain
var run: RunState
var watch: ShelterWatch
var gate: FrontDoorVisitor
var rider: SurvivorAgent
var neighbor: SurvivorAgent
var slot := "user://watch_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var passed := 0
var failed := 0


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("[FAIL] " + label)


func _run() -> void:
	seed(88)
	ShelterMain.skip_autoload_on_boot = true
	AudioManager.settings_path = slot + ".cfg"
	game = CAMPAIGN.instantiate()
	game.active_save_path = slot
	add_child(game)
	game.game_flow.set_process(false)
	game.shelter_hud.story.skip()
	_refresh()
	_first_morning()
	_last_minute_repairs()
	_fortified()
	_upper_floors()
	_circle_back()
	_cover()
	_counterplay()
	_checkpoint()
	_loud()
	_settle_watch()
	_losses()
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.reset_runtime(true)
	SaveManager.delete_save(slot)
	AudioManager.delete_settings(AudioManager.settings_path)
	print("=== Shelter watch: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _new_day() -> void:
	game.start_new_run()
	game.shelter_hud.story.skip()
	_refresh()


func _refresh() -> void:
	run = GameState.run_state
	watch = (game.world_root.area as ShelterArea).watch
	gate = watch.front
	rider = GameState.get_survivor(&"pavle")
	neighbor = GameState.get_survivor(&"katia")


func _advance(time: float) -> void:
	for i in roundi(time * 20.0):
		game.game_flow._process(0.05)


func _until(stage: int, limit: float = 15.0) -> bool:
	for i in roundi(limit * 20.0):
		if watch.stage == stage:
			return true
		game.game_flow._process(0.05)
	return watch.stage == stage


func _first_morning() -> void:
	_advance(15)
	check(watch.stage == Stage.QUIET and gate.integrity.remaining == 5, "Grace period")
	GameState.set_time_scale(2.0)
	check(_until(Stage.WARNING, 15), "Quiet building gets a morning visit")
	check(GameState.time_scale == 1.0 and watch.hunter == null, "Warning precedes the visitor, slows fast time")
	GameState.push_modal_pause()
	var remaining := watch.seconds
	_advance(12.0)
	check(watch.seconds == remaining and watch.stage == Stage.WARNING, "Pause freezes warning")
	GameState.pop_modal_pause()
	GameState.request_end_day()
	check(not GameState.is_overnight_active, "Cannot skip an active search")
	var morning := run.day_minutes
	run.outbreak.street.level = 10
	_advance(2)
	check(is_equal_approx(run.day_minutes, morning + 3), "Smaller calendar step during the alarm")
	check(is_equal_approx(watch.seconds, remaining - 2) and is_equal_approx(run.outbreak.street.level, 4.7),
			"Unchanged reaction and noise clocks")
	check(_until(Stage.APPROACH), "Arrive from street")
	check(watch.hunter.position.x < -12.0 and watch.hunter.outside, "Visible origin outside the block")
	rider.position = Vector3(-8.1, 0, 0)
	neighbor.position = Vector3(5, 6.4, 0)
	var before := rider.get_survival_state().injury
	check(_until(Stage.BATTER), "Reach entrance on foot")
	check(not watch.hunter.can_see_target_unhidden(rider), "No sight through front door")
	_advance(6.1)
	check(gate.integrity.remaining == 1 and watch.hunter.position.x < -8.6, "Four independent gate impacts")
	check(rider.get_survival_state().injury == before, "No hits before entry")
	check(_until(Stage.SEARCH), "Unreinforced gate yields")
	check(run.outbreak.intrusions == 1 and not watch.hunter.outside, "One entry recorded")
	_advance(1.05)
	check(rider.get_survival_state().injury > before, "Visible resident can be injured at home in daylight")
	check(neighbor.get_survival_state().injury == 0, "Another storey is not hit")
	check(run.outbreak.bites.keys() == [&"pavle"] and run.outbreak.bites[&"pavle"].count == 1,
			"One landed contact, one bite to the visible resident only")
	rider.visible = false
	neighbor.visible = false
	check(_until(Stage.CLEAR, 58.0), "An empty search physically walks back outside")
	check(GameState.daytime_rate() == ShelterConstants.GAME_MINUTES_PER_REAL_SEC, "Back to normal after the retreat")
	check(GameState.get_all_npcs().is_empty() and not run.outbreak.active and gate.can_interact(),
			"Registry and visitor entrance reopen after the patrol")
	GameState.request_end_day()
	check(GameState.is_overnight_active, "Early dusk is available again")
	GameState.night_raid_roll_override = 1.0
	game.game_flow.confirm_overnight({&"pavle": &"guard", &"katia": &"sleep"})
	check(watch.stage == Stage.QUIET and run.day == 2 and gate.integrity.remaining == 0,
			"Dawn resets the watch but does not fix a broken door")


func _last_minute_repairs() -> void:
	_new_day()
	rider.position = gate.get_interaction_stand_point(rider.position)
	check(rider.command_interact_with(gate, false, &"brace"), "Start reinforcement")
	rider.step_simulation(0.15)
	run.day_minutes = 650
	_advance(0.05)
	check(watch.stage == Stage.WARNING and gate.is_working(), "Early warning does not abort existing repairs")
	for i in 60:
		rider.step_simulation(0.05)
		_advance(0.05)
	check(gate.integrity.remaining == 8 and watch.stage == Stage.WARNING, "Can finish before contact")
	_new_day()
	run.day_minutes = 650
	check(_until(Stage.APPROACH), "Approach before late repair")
	rider.position = gate.get_interaction_stand_point(rider.position)
	rider.command_interact_with(gate, false, &"brace")
	rider.step_simulation(0.15)
	var stock := run.inventory.duplicate()
	check(gate.is_working() and _until(Stage.BATTER) and not gate.is_working() and stock == run.inventory,
			"Unfinished repairs at first contact are cancelled without charge")


func _fortified() -> void:
	_new_day()
	gate.integrity.remaining = DoorIntegrity.REINFORCED
	run.day_minutes = 655
	check(_until(Stage.BATTER, 14), "Fortified house also visited")
	check(_until(Stage.CLEAR, 16), "No evidence, gives up at a reinforced door")
	check(gate.integrity.remaining == 3 and run.outbreak.intrusions == 0, "Held entrance")
	check(not run.outbreak.active and not run.outbreak.entry_busy, "Safe to repair")


func _upper_floors() -> void:
	# Let the real daylight search run out of leads, without any debug
	# destinations or sounds. Both residents actually walk to cover.
	for day in [1, 2, 3]:
		_new_day()
		run.day = day
		run.day_minutes = 840
		_advance(0.1)
		check(watch.seek_cover() == 2, "Both residents have cover")
		var stops := {}
		for i in 1800:
			for resident in [rider, neighbor]:
				resident.step_simulation(0.05)
			game.game_flow._process(0.05)
			if watch.stage == Stage.CLEAR:
				break
			if watch.stage == Stage.SEARCH and watch.hunter.activity == InfectedAgent.Activity.LISTEN:
				stops[roundi(watch.hunter.position.y / 3.2)] = true
		check(stops.size() == 3, "Day %d checked all three storeys before leaving %s" % [day, stops])
		check(watch.stage == Stage.CLEAR and rider.is_hiding_undetected() and neighbor.is_hiding_undetected(),
				"Search eventually ends without seeing through cover")


func _circle_back() -> void:
	_new_day()
	run.day_minutes = 655
	gate.integrity.remaining = DoorIntegrity.REINFORCED
	check(_until(Stage.RETREAT, 22), "About to leave a quiet, reinforced unit")
	var same := watch.hunter
	var here := same.position
	GameState.emit_noise(Vector3(-7.9, 0, 0), 9.0, &"player", &"pavle", 1.0)
	_advance(0.05)
	check(watch.stage == Stage.APPROACH and watch.hunter == same and same.position == here,
			"Turn around at the actual sound, no respawn")
	check(_until(Stage.SEARCH, 10) and watch.hits == 8, "Resume against the same boards")

	_new_day()
	run.day = 3
	run.day_minutes = 720
	gate.integrity.remaining = DoorIntegrity.REINFORCED
	check(_until(Stage.CLEAR, 22), "A quiet day-three patrol left")
	check(game.game_flow.save_home_progress() and game.reload_from_save(), "Reload after the first visit")
	_refresh()
	for i in 10:
		GameState.emit_noise(Vector3.ZERO, 10, &"player", &"pavle", 1)
	_advance(1.0)
	check(watch.stage == Stage.CLEAR and not watch.may_return(), "There is time to recover")
	_advance(36)
	check(watch.may_return() and watch.stage == Stage.CLEAR, "Old noise has died out")
	for i in 9:
		GameState.emit_noise(Vector3.ZERO, 10, &"player", &"pavle", 1)
	_advance(0.1)
	check(watch.stage == Stage.WARNING and watch.returned and watch.alarmed,
			"Sustained fresh noise earns a second warning")
	check(game.game_flow.save_home_progress() and game.reload_from_save(), "Return survives reload")
	_refresh()
	check(watch.returned and _until(Stage.SEARCH, 19) and watch.hits == 3, "Three boards left, no free repairs")
	rider.visible = false
	neighbor.visible = false
	check(_until(Stage.CLEAR, 72) and not watch.may_return(), "No endless chain of visits")


func _loud() -> void:
	_new_day()
	gate.integrity.remaining = DoorIntegrity.REINFORCED
	run.day_minutes = 496
	for i in 8:
		GameState.emit_noise(Vector3.ZERO, 10, &"player", &"pavle", 0.94)
	check(_until(Stage.WARNING, 0.1) and watch.alarmed, "Loud early visit")
	check(_until(Stage.BATTER, 14), "Loud building gets an earlier search")
	GameState.emit_noise(Vector3(-4, 3.2, 0), 11, &"player", &"katia", 0.94)
	check(watch.hunter.mind.lead == InfectedMemory.Lead.SOUND, "Hunter outside hears a real source")
	check(_until(Stage.SEARCH, 15) and watch.hits == 8, "Keeps trying because of the noise")
	run.day_minutes = ShelterConstants.DAY_END_MINUTES - 0.1
	_advance(0.1)
	check(GameState.is_overnight_active, "Forced dusk cannot be softlocked by an attack")


func _losses() -> void:
	_new_day()
	gate.integrity.remaining = 0
	GameState.select_survivor(&"pavle")
	run.day_minutes = 655
	rider.get_survival_state().injury = 96
	neighbor.get_survival_state().injury = 96
	rider.position = Vector3(-8.1, 0, 0)
	neighbor.position = Vector3(-6.2, 0, 0)
	check(_until(Stage.SEARCH, 16.0) and watch.hits == 0, "An old breach gives direct access")
	_advance(1.3)
	check(not run.get_survivor_state(&"pavle").is_alive and GameState.get_survivor(&"pavle") == null,
			"Death persists and removes a resident from command")
	check(GameState.get_selected_survivor() == neighbor and GameState.get_all_survivors().size() == 1,
			"Control passes to a living resident")
	_advance(4.5)
	check(not run.has_any_alive_survivor() and GameState.is_overnight_active and run.campaign_outcome == "defeat",
			"Last resident can die before night")
	check(SaveManager.load_run(slot).campaign_outcome == "defeat", "Loss checkpoint")
	game.shelter_hud.story.skip()
	check(game.shelter_hud.epilogue_panel.visible and not game.shelter_hud.epilogue_panel.is_victory_shown(),
			"Defeat memorial accessible")


func _cover() -> void:
	_new_day()
	run.day_minutes = 651
	_advance(0.1)
	check(game.game_flow.commands.outbreak_action(&"cover") and not rider.is_hiding(), "Order cover, no teleporting")
	check(watch.seek_cover() == 0, "Two residents do not select the same recess")
	for i in 60:
		rider.step_simulation(0.1)
		neighbor.step_simulation(0.1)
	check(rider.is_hiding_undetected() and neighbor.is_hiding_undetected(), "Both can hide before entry")
	check(rider.get_active_interactable() != neighbor.get_active_interactable(), "Separate hiding places")
	check("一楼梯下" in rider.status_label and "二楼管井" in neighbor.status_label, "Cards identify the two hiding places")
	check(_until(Stage.SEARCH, 22.0), "Patrol begins search")
	var hunter := watch.hunter
	hunter.position = Vector3(-1, 0, 0)
	hunter.facing_x = 1.0
	check(not hunter.can_detect_player(rider), "Walking past a quiet hiding place is safe")
	GameState.emit_noise(rider.position, 10, &"lure", &"lure", 1.0)
	_advance(1.6)
	check(not rider.is_hiding(), "A loud lead at the hiding place can give it away")
	check(neighbor.is_hiding_undetected(), "Inspecting one hiding place does not reveal the others")
	var alcove := GameState.get_interactable(&"shadow_g") as HidingAlcove
	rider.position = alcove.get_interaction_stand_point(rider.position)
	hunter.position = rider.position - Vector3.RIGHT
	hunter.facing_x = 1.0
	rider.command_interact_with(alcove)
	check(rider.is_hiding() and not rider.is_hiding_undetected(), "No invisibility when watched entering a recess")
	check("暴露" in rider.status_label, "Do not tell an exposed resident they are safe")


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	game.game_flow.commands.handle_key(event)


func _counterplay() -> void:
	_new_day()
	run.day_minutes = 655
	gate.integrity.remaining = 0
	neighbor.position = Vector3(5, 6.4, 0)
	rider.position = Vector3(0, 3.2, 0)
	GameState.select_survivor(rider.survivor_id)
	var tools := game.world_root.area.response
	check(_until(Stage.SEARCH, 16), "Counterplay before contact")
	var hunter := watch.hunter
	var source := rider.position
	_key(KEY_R)
	check(tools.rings == 3 and tools.clock_position == source, "Drop clock on this floor")
	rider.position = Vector3(4.8, 6.4, 0)
	_advance(3.6)
	check(tools.rings == 3 and hunter.mind.lead == InfectedMemory.Lead.NONE, "No early ring")
	GameState.push_modal_pause()
	_advance(1.0)
	GameState.pop_modal_pause()
	check(tools.rings == 3, "Pause freezes fuse")
	_advance(0.5)
	check(tools.rings == 2 and hunter.mind.point == source, "Search the clock, not the owner's new location")
	check(not tools.set_clock(rider), "Cannot spam clock")
	var before := rider.get_survival_state().injury
	var door := GameState.get_interactable(&"door_g_west") as InteriorDoor
	rider.position = Vector3(-2.8, 0, 0)
	hunter.position = Vector3(-3.4, 0, 0)
	check(not tools.evade(rider, hunter) and not door.is_open, "No push through a door")
	rider.position = Vector3(-4.2, 0, 0)
	hunter.facing_x = -1
	_advance(0.4)
	_key(KEY_X)
	check(hunter.stagger > 2 and run.outbreak.escapes == 1, "Escape cancels the wind-up")
	_advance(1.0)
	check(rider.get_survival_state().injury == before and not tools.evade(rider), "No immediate hit or repeat shove")
	check(hunter.hp == hunter.max_hp, "Escape does not damage the infected")
	check(run.outbreak.bites.is_empty(), "No bite when the attack is interrupted")
	_new_day()
	var roles := {&"katia": &"scavenge", &"pavle": &"guard"}
	check(game.enter_night_scavenge(&"katia", &"abandoned_house", roles,
			BackpackInventory.new(10)), "Night counterplay")
	_key(KEY_R)
	_advance(1.0)
	check(game.game_flow.save_night_progress() and game.reload_from_save(), "Night clock reload")
	tools = game.world_root.area.response
	check(tools.rings == 3 and is_equal_approx(tools.next_ring, 3.0), "Clock continues on the same second")
	_advance(3.15)
	check(tools.rings == 2 and tools.clock_cooldown > 0, "Outing clock heard after reload")


func _checkpoint() -> void:
	_new_day()
	run.add_item(&"wood", 8)
	var original := run.inventory.duplicate()
	var site := game.place_facility_on_slot(&"slot_g_left", &"bed", rider)
	check(site and not site.reserved_items().is_empty(), "Unfinished build holds materials")
	var spent := run.inventory.duplicate()
	check(game.game_flow.save_home_progress() and spent != original and run.inventory == spent,
			"Writing checkpoint does not refund live work")
	check(game.reload_from_save(), "Reload interrupted work")
	_refresh()
	check(run.inventory == original and run.built_facilities.is_empty(), "No lost or duplicated materials")
	run.day_minutes = 655
	GameState.select_survivor(&"katia")
	_advance(0.1)
	watch.seek_cover()
	for i in 52:
		rider.step_simulation(0.1)
		neighbor.step_simulation(0.1)
	check(_until(Stage.APPROACH), "Allow physical approach")
	_advance(1.0)
	var street_x := watch.hunter.position.x
	game.game_flow.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	check(game.reload_from_save(), "Window close during visit")
	_refresh()
	check(watch.stage == Stage.APPROACH and watch.hunter.outside and is_equal_approx(street_x, watch.hunter.position.x),
			"Resume on the pavement outside, not inside")
	check(GameState.get_selected_survivor() == neighbor and rider.is_hiding_undetected()
			and neighbor.is_hiding_undetected(), "Selection and both hidden states survive close")
	check(_until(Stage.BATTER), "Resume reaches front door")
	_advance(4.1)
	var hits := watch.hits
	var seconds := watch.seconds
	check(game.game_flow.save_home_progress() and game.reload_from_save(), "Reload between impacts")
	_refresh()
	check(watch.stage == Stage.BATTER and watch.hits == hits and gate.integrity.remaining == 5 - hits
			and is_equal_approx(watch.seconds, seconds), "Same gate damage and next impact")
	check(_until(Stage.SEARCH), "Breach after reload")
	_advance(2.0)
	rider.interrupt_current_task()
	GameState.select_survivor(&"pavle")
	_key(KEY_R)
	check(game.game_flow.save_home_progress() and game.reload_from_save(), "Save inside the building")
	_refresh()
	check(watch.stage == Stage.SEARCH and not watch.hunter.outside and run.outbreak.intrusions == 1,
			"Inside, no duplicate entry")
	check(GameState.get_all_npcs().size() == 1, "One patrol after repeated resumes")
	check(game.world_root.area.response.rings == 3, "Day clock also persists")


func _settle_watch() -> void:
	_new_day()
	GameState.night_raid_roll_override = 1.0
	var no_guard := {&"pavle": &"sleep_floor", &"katia": &"sleep_floor"}
	var guarded := {&"pavle": &"guard", &"katia": &"sleep_floor"}
	GameState.request_end_day()
	game.game_flow.confirm_overnight(no_guard)
	check(run.day == 2 and gate.integrity.remaining == 3, "Skipping the morning costs an unattended door")
	check("守楼" in "".join(run.last_morning_report), "Morning includes the gate report")
	check(SaveManager.load_run(slot).entrance().remaining == 3, "Watch results reach the dawn save")
	_new_day()
	watch.stage = Stage.CLEAR
	GameState.request_end_day()
	game.game_flow.confirm_overnight(no_guard)
	check(gate.integrity.remaining == 5, "Resolved day can have a quiet night")
	_new_day()
	gate.integrity.remaining = 0
	var before := rider.get_survival_state().injury
	var note := HomeDefense.resolve(GameState, guarded)
	check("躲开" in note and rider.get_survival_state().injury == before, "Guard protects a broken entrance")
	note = HomeDefense.resolve(GameState, no_guard)
	check("受了伤" in note and rider.get_survival_state().injury > before, "An open, unguarded home has consequences")
	check(run.get_defense_score(true) > run.get_defense_score(false), "Watch shown on planning screen")
	_new_day()
	var roles := {&"katia": &"scavenge", &"pavle": &"guard"}
	game.enter_night_scavenge(&"katia", &"ruined_grocery", roles, BackpackInventory.new(10))
	game.complete_night_evacuation(false, false, slot, false)
	check(GameState.run_state.entrance().remaining == 4 and "守楼" in "".join(GameState.run_state.last_morning_report),
			"The same watch resolves when a scavenger returns")
