extends "res://tests/county_campaign_test.gd"

## Play the same winter with every infected enabled. Run the production
## clocks, saves and navigation in fixed steps, including the watch at home.
const STAGE := ShelterWatch.Stage
var visits := 0
var downstairs_looted := false


func _ready() -> void:
	campaign = preload("res://scenes/outbreak.tscn")
	test_title = "Outbreak campaign"
	super._ready()


func _tick() -> void:
	game.game_flow._process(STEP)
	if not GameState.is_clock_running():
		return
	for person in GameState.get_all_survivors():
		person.step_simulation(STEP)
	var loot := game.shelter_hud.loot_panel
	if loot.is_panel_open() and loot._container_id == &"rubble_g_left":
		check(GameState.take_all_from_container(&"rubble_g_left") > 0, "Boards downstairs")
		loot.close_panel()
		downstairs_looted = true
	if GameState.is_night_scavenge_active():
		game.room_fog_manager.recompute_visibility()
		for npc in GameState.get_all_npcs():
			if npc is InfectedAgent and GameState.active_location_id == &"occupied_clinic":
				_defend_pharmacy_search(npc)
			npc.step_simulation(STEP)
			if not GameState.is_night_scavenge_active():
				return
	else:
		var watch := (game.world_root.area as ShelterArea).watch
		if watch.stage == STAGE.WARNING and visits < (2 if watch.returned else 1):
			visits += 1
			_wait_out_search(watch)


func _wait_out_search(watch: ShelterWatch) -> void:
	# Cover interrupts the resident on the way to work. Remember the order
	# and issue it again only when the street is clear.
	var interrupted := {}
	for person in GameState.get_all_survivors():
		var task: InteractableBase = person.get_active_interactable()
		if not task:
			task = person.get_pending_interactable()
		if task:
			interrupted[person] = task
	check(game.game_flow.commands.outbreak_action(&"cover"), "Cover after footsteps")
	for i in 750:
		if watch.stage == STAGE.CLEAR or not GameState.is_clock_running():
			break
		_tick()
	check(watch.stage == STAGE.CLEAR, "Lost the trail")
	for person in GameState.get_all_survivors():
		check(person.is_hiding_undetected(), "Rested out of sight")
		person.interrupt_current_task()
	if run.day == 2:
		var left := GameState.get_interactable(&"rubble_g_left")
		var second := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
		check(second.command_interact_with(left, true), "Neighbor starts on the rubble")
	for person: SurvivorAgent in interrupted:
		var task: InteractableBase = interrupted[person]
		if is_instance_valid(task) and task.can_interact():
			check(person.command_interact_with(task, false), "Walk back to unfinished work")


func _build(recipe: StringName, slot: StringName) -> void:
	if recipe == &"bed":
		var second := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
		check(game.place_facility_on_slot(slot, recipe, second) != null, "Neighbor starts the bed")
		return
	super._build(recipe, slot)
	if recipe == &"crude_stove":
		for i in 200:
			if run.count_facilities(&"bed") > 0 or not GameState.is_clock_running():
				break
			_tick()
		check(run.count_facilities(&"bed") == 1, "Both finished before dark")


func _day(day: int) -> void:
	visits = 0
	if day == 2:
		_loot(&"cabinet_t_left")
		_loot(&"rubble_t_landing")
		check(downstairs_looted, "Picked up boards in time")
		var second := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
		check(game.place_facility_on_slot(&"slot_g_east", &"simple_heater", second) != null, "Start heater")
		_build(&"planter", &"slot_u_left")
		_use(&"planter_slot_u_left", &"start")
		_eat(&"bread")
		if run.is_cold_wave_day(day + 1):
			_select(NEIGHBOR)
			_use(&"heater_slot_g_east", &"add_fuel_2")
			_select(RIDER)
	else:
		super._day(day)


func _to_dusk() -> void:
	var watch := (game.world_root.area as ShelterArea).watch
	for i in 1200:
		if watch.stage == STAGE.CLEAR or not GameState.is_clock_running():
			break
		_tick()
	check(visits > 0 and watch.stage == STAGE.CLEAR, "Quiet house was searched then left")
	super._to_dusk()


func _trip(site: StringName, cabinets: Array, choice: String) -> void:
	var before := run.outbreak.intrusions
	check(visits <= 2, "A noisy afternoon cannot lock the family in cover forever")
	check(before >= run.day, "Broken gate was still broken at dawn")
	if site == &"occupied_clinic":
		cabinets = [&"oc_cab_f0_lobby", &"oc_cab_f0_pharmacy"]
	super._trip(site, cabinets, choice)
	if site == &"occupied_clinic":
		check(run.get_item_count(&"blocker") >= 1, "Restock at the hospital pharmacy")
	check(run.outbreak and run.outbreak.intrusions == before, "Threat record survived the night and reload")
	check("【守楼】" in "".join(run.last_morning_report), "The person left home stood watch")
	check(not run.outbreak.active and run.outbreak.street.level == 0, "Fresh street at dawn")


func _pack(site: StringName) -> BackpackInventory:
	var pack := super._pack(site)
	if site == &"workers_hall" or (site == &"boiler_house" and run.has_visited_location(site)):
		check(run.remove_item(&"blocker", 1) and pack.add_item(&"blocker", 1) == 1, "Reserve one dose for the trip")
	return pack


func _return_to_exit(start: Vector3) -> void:
	super._return_to_exit(start)
	if GameState.infection.clock_for(RIDER):
		check(game.game_flow.commands.outbreak_action(&"treat"), "Use the carried dose before going home")


func _loot(id: StringName) -> void:
	if id == &"oc_cab_f0_pharmacy":
		_use(&"oc_door_f0_east", &"unlock_lockpick")
	super._loot(id)


func _defend_pharmacy_search(hunter: InfectedAgent) -> void:
	if not hunter.in_reach(worker) or game.world_root.area.response.escape_cooldown > 0.0:
		return
	var action: InteractableBase = worker.get_active_interactable()
	if not action:
		action = worker.get_pending_interactable()
	if action and action.interactable_id == &"oc_cab_f0_pharmacy":
		check(game.game_flow.commands.outbreak_action(&"evade"), "Push away the intruder in the pharmacy")
		check(worker.command_interact_with(action, true), "Resume the interrupted search")
