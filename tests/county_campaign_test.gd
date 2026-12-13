extends Node

## One possible winter. Play 6 or 12 days on actual supplies and elapsed game
## time, using the same move, work, loot, decision and return paths as the HUD.
const MAIN := preload("res://scenes/main.tscn")
const RIDER := &"pavle"
const NEIGHBOR := &"katia"
const STEP := 0.1
var campaign := MAIN
var test_title := "County campaign"
var game: ShelterMain
var worker: SurvivorAgent
var run: RunState
var passed := 0
var failed := 0
var nights := ShelterConstants.QUICK_CEASEFIRE_DAYS


func _ready() -> void:
	if "--standard" in OS.get_cmdline_user_args():
		nights = ShelterConstants.DEFAULT_CEASEFIRE_DAYS
	_play.call_deferred()


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("[FAIL] Day %d %s | %s" % [run.day, what, run.inventory])


func _play() -> void:
	seed(1959)
	ShelterMain.skip_autoload_on_boot = true
	game = campaign.instantiate()
	var save := "user://county_campaign_%d.json" % OS.get_process_id()
	game.active_save_path = save
	add_child(game)
	game.game_flow.set_process(false)
	game.start_new_run(nights)
	game.shelter_hud.story.skip()
	run = GameState.run_state
	for day in range(1, nights + 1):
		if failed:
			break
		check(run.day == day and GameState.is_clock_running(), "Begin morning")
		_select(RIDER)
		_day(day)
		if failed:
			break
		_to_dusk()
		if failed:
			break
		match day:
			1: _trip(&"canteen", [&"ct_tin", &"ct_cold"], "deliver")
			2: _trip(&"boiler_house", [&"bh_coats"], "heating")
			3: _trip(&"bus_station", [&"bs_window", &"bs_driver"], "dispatch")
			4: _trip(&"workers_hall", [&"wh_tickets", &"wh_books"], "film")
			5: _trip(&"riverside_market", [&"rm_stall"], "")
			6: _trip(&"abandoned_house", [&"ah_dock_locker"], "roster")
			7: _trip(&"ruined_grocery", [&"rg_cab_f0_shop"], "credit")
			8: _trip(&"occupied_clinic", [&"oc_cab_f0_lobby"], "nurse")
			9: _trip(&"textile_depot", [&"td_clerk"], "sample")
			10: _trip(&"abandoned_house", [&"ah_cab_hall"], "")
			11: _trip(&"bus_station", [&"bs_cases"], "")
			12: _trip(&"boiler_house", [&"bh_crew"], "")
		await get_tree().process_frame
	check(run.day == nights + 1 and run.is_victory_reached(), "Bridge reopens")
	check(run.get_alive_survivor_ids().size() == 2, "Both residents made it")
	check(run.visited_locations.size() == mini(nights, 9), "Distinct destinations")
	check(run.get_survivor_state(RIDER).get_stat("night_scavenges") == nights, "Every return counted once")
	check(CountyErrands.result(run, &"canteen") == "deliver", "Order still delivered")
	check(game.shelter_hud.epilogue_panel.is_victory_shown(), "Epilogue open")
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	if FileAccess.file_exists(save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
	print("=== %s: %d passed, %d failed ===" % [test_title, passed, failed])
	get_tree().quit(1 if failed else 0)


func _select(id: StringName) -> void:
	for person in GameState.get_all_survivors():
		person.set_process(false)
	for npc in GameState.get_all_npcs():
		npc.set_process(false)
	GameState.select_survivor(id)
	worker = GameState.get_selected_survivor()


func _tick() -> void:
	if GameState.is_night_scavenge_active():
		GameState.advance_night_clock(STEP)
		worker.step_simulation(STEP)
		game.room_fog_manager.recompute_visibility()
		for npc in GameState.get_all_npcs():
			npc.step_simulation(STEP)
	else:
		GameState.advance_daytime_clock(STEP)
		for person in GameState.get_all_survivors():
			person.step_simulation(STEP)


func _wait_for_work() -> void:
	for i in 500:
		if not is_instance_valid(worker) or not worker.is_busy() or not GameState.is_clock_running():
			break
		_tick()


func _use(id: StringName, action := &"default") -> void:
	var prop := GameState.get_interactable(id) as InteractableBase
	check(prop != null and worker.command_interact_with(prop, true, action), "Start " + id)
	_wait_for_work()


func _loot(id: StringName) -> void:
	_use(id)
	var night := GameState.is_night_scavenge_active()
	var panel: ModalPanel = game.shelter_hud.night_loot_panel if night else game.shelter_hud.loot_panel
	check(panel.is_panel_open(), "Reached " + id)
	if panel.is_panel_open():
		var n := GameState.transfer_all_container_to_backpack(id) if night else GameState.take_all_from_container(id)
		check(n > 0, "Took supplies from " + id)
		panel.close_panel()


func _build(recipe: StringName, slot: StringName) -> void:
	check(game.place_facility_on_slot(slot, recipe, worker) != null, "Afford " + recipe)
	_wait_for_work()
	check(run.count_facilities(RecipeDatabase.get_recipe(recipe).facility_type) == 1, "Built " + recipe)


func _cook(recipe: StringName) -> void:
	var dish: StringName = RecipeDatabase.get_recipe(recipe).output.keys()[0]
	var n := run.get_item_count(dish)
	game._on_craft_confirmed(&"stove_slot_g_right", recipe)
	_wait_for_work()
	check(run.get_item_count(dish) > n, "Cooked " + dish)


func _eat(id: StringName, second := &"") -> void:
	check(GameState.use_item_on_survivor(id, RIDER).ok, "Rider eats " + id)
	check(GameState.use_item_on_survivor(id if second == &"" else second, NEIGHBOR).ok, "Neighbor eats " + id)


func _day(day: int) -> void:
	match day:
		1:
			_loot(&"cabinet_g_left")
			_loot(&"cabinet_g_right")
			_loot(&"cabinet_u_left")
			check(GameState.use_item_on_survivor(&"meds", NEIGHBOR).ok, "Help the fever")
			check(GameState.use_item_on_survivor(&"bandage", RIDER).ok, "Treat the fall")
			_build(&"bed", &"slot_g_left")
			_build(&"crude_stove", &"slot_g_right")
			_eat(&"dumplings", &"cooked_food")
		2:
			_loot(&"cabinet_t_left")
			_loot(&"rubble_t_landing")
			_loot(&"rubble_g_left")
			_build(&"simple_heater", &"slot_g_east")
			_build(&"planter", &"slot_u_left")
			_use(&"planter_slot_u_left", &"start")
			_eat(&"bread")
			if run.is_cold_wave_day(day + 1):
				_use(&"heater_slot_g_east", &"add_fuel_2")
		3:
			if run.is_cold_wave_day():
				_use(&"heater_slot_g_east", &"add_fuel_2")
			var planter := GameState.get_interactable(&"planter_slot_u_left") as CommunityFacility
			check(planter != null and CommunityProjects.progress(run, planter.slot_id) >= 0, "Seed survived the night")
			if not planter:
				return
			for i in 1200:
				if not GameState.is_clock_running() or planter.has_urgent_alert():
					break
				_tick()
			var before := run.get_item_count(&"vegetables")
			_use(&"planter_slot_u_left")
			check(run.get_item_count(&"vegetables") == before + 3, "First crop")
			_build(&"crock", &"slot_u_center")
			_use(&"crock_slot_u_center", &"start")
			_cook(&"boil_millet")
			_eat(&"porridge")
		4:
			_use(&"heater_slot_g_east", &"add_fuel_2")
			var before := run.get_item_count(&"kraut")
			_use(&"crock_slot_u_center")
			check(run.get_item_count(&"kraut") == before + 3, "Pickles ready")
			_cook(&"cook_stew")
			_eat(&"stew")
		5:
			for i in 2:
				_use(&"heater_slot_g_east", &"add_wood_fuel")
			_eat(&"tin")
		6:
			if run.is_cold_wave_day():
				_use(&"heater_slot_g_east", &"add_fuel_2")
			game._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"chop_fuel")
			_wait_for_work()
			_cook(&"fold_dumplings")
			_eat(&"bread")
			_eat(&"dumplings")
		_:
			_second_week(day)


func _second_week(day: int) -> void:
	if day == 7:
		_loot(&"rubble_u_east")
		_loot(&"rubble_u_left")
		game._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"press_paper", 3)
		_wait_for_work()
	if day == 9:
		game._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"chop_fuel", 3)
		_wait_for_work()
	if run.is_cold_wave_day():
		_use(&"heater_slot_g_east", &"add_fuel_2")
	if day == 10:
		check(run.get_backpack_capacity(RIDER) == 14, "Take the mill satchel on a return trip")
	_cook(&"cook_hearty_meal")
	_eat(&"cooked_food")


func _to_dusk() -> void:
	for id in [RIDER, NEIGHBOR]:
		var sleeper := GameState.get_survivor(id) as SurvivorAgent
		if run.day_minutes < 990.0 and sleeper.get_survival_state().fatigue > 15.0:
			sleeper.command_interact_with(GameState.get_interactable(&"bed_slot_g_left"), true)
			for i in 260:
				if not GameState.is_clock_running() or not sleeper.is_busy():
					break
				_tick()
			sleeper.interrupt_current_task()
	for i in 1200:
		if not GameState.is_clock_running() or run.day_minutes >= ShelterConstants.DAY_END_MINUTES - 1.0:
			break
		_tick()
	check(run.day_minutes >= ShelterConstants.DAY_END_MINUTES - 1.0, "A whole day")
	if run.is_cold_wave_day():
		check(run.get_indoor_temperature() >= ShelterConstants.COLD_DANGER_TEMP_C, "Keep warm overnight")
	for id in [RIDER, NEIGHBOR]:
		var state := run.get_survivor_state(id)
		check(state.hunger < 85.0 and state.fatigue < 85.0, "Fit at dusk %s (%d/%d)" % [id, state.hunger, state.fatigue])


func _pack(site: StringName) -> BackpackInventory:
	var pack := BackpackInventory.new(run.get_backpack_capacity(RIDER))
	if site == &"workers_hall":
		check(run.remove_item(&"wire", 1) and pack.add_item(&"wire", 1) == 1, "Bring wire for the film")
	return pack


func _trip(site: StringName, cabinets: Array, choice: String) -> void:
	var roles := {RIDER: &"scavenge", NEIGHBOR: &"guard"}
	check(game.enter_night_scavenge(RIDER, site, roles, _pack(site)), "Depart for " + site)
	_select(RIDER)
	var start := worker.position
	for id in cabinets:
		_loot(id)
	if choice != "":
		_use(CountyLetter.letter_id(site))
		var panel := game.shelter_hud.letter_panel
		if panel.is_panel_open():
			var index: int = CountyStories.get_letter(site).choices.keys().find(choice)
			check(index >= 0, "Known choice " + choice)
			if index >= 0:
				panel._decide(index)
		check(CountyErrands.result(run, site) == choice, "On-site choice " + site)
	_return_to_exit(start)
	var today := run.day
	game.complete_night_evacuation(false, true, game.active_save_path, false)
	check(run.day == today + 1 and run.last_morning_report.size() > 0, "One settlement")
	if today < nights:
		check(game.reload_from_save(), "Continue from dawn save")
		run = GameState.run_state
		check(run.day == today + 1 and run.visited_locations.size() == mini(today, 9), "Progress after reload")


func _return_to_exit(start: Vector3) -> void:
	check(worker.command_move_to(start, true), "Return route " + GameState.active_location_id)
	_wait_for_work()
	check(GameState.is_night_scavenge_active() and worker.position.distance_to(start) < 0.1
			and GameState.night_minutes < ShelterConstants.NIGHT_END_MINUTES, "Back before dawn")
