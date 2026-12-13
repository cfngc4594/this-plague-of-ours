extends Node

const CAMPAIGN: PackedScene = preload("res://scenes/outbreak.tscn")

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
	_test_memory()
	var graph := NavGraph.new()
	graph.build_default_shelter_graph()
	_test_rounds(graph, ShelterLayoutConfig.get_room_bays(), "home")
	_test_stop_at_sound(graph)
	for loc in ScavengeLocationDatabase.get_all_locations():
		graph.build_from_location_config(loc)
		_test_rounds(graph, loc.room_bays, loc.id)
	await _check_live_search()
	print("=== Infected: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _test_memory() -> void:
	var mind := InfectedMemory.new()
	var here := Vector3.ZERO
	var near := Vector3(-2.1, 0.0, -1.9)
	var above := Vector3(3.0, 3.2, -1.25)
	check(not mind.listen(here, near, 2.6, 0.35, 1), "Closed door muffles a slow step")
	check(mind.listen(here, near, 2.6, 0.35, 0), "Back-wall sounds project into the walking plane")
	check(not mind.listen(here, above, 3.0, 0.28, 0), "Quiet search upstairs is out of range")
	check(mind.listen(here, above, 8.4, 0.84, 1), "A run upstairs carries through a partition")
	check(mind.point == Vector3(3, 3.2, 0), "Investigate the source, including the right floor")
	check(not mind.listen(here, near, 2.6, 0.28, 0), "A faint rustle cannot overwrite the crash")
	mind.see(here)
	check(not mind.listen(here, above, 12.0, 1.0, 0, true), "Live sight outranks calls")
	mind.tick(2.0)
	check(mind.point == here, "Lost target stays at last observation")
	check(mind.listen(here, above, 12.0, 1.0, 0, true), "Follow another searcher's cry after losing sight")
	check(mind.lead == InfectedMemory.Lead.CALL, "A call is a location, not shared sight")
	mind.tick(InfectedMemory.LEAD_LIFETIME)
	check(mind.lead == InfectedMemory.Lead.NONE and not mind.revisit_sighting(), "Old evidence expires")
	mind.see(here)
	mind.tick(2)
	check(mind.listen(here, above, 14, 1.0, 0), "A decoy diverts a stale sighting")
	mind.tick(2)
	check(mind.listen(here, above, 14, 1.0, 0), "Another ring at the same clock")
	mind.forget_lead(true)
	var resumed := InfectedMemory.new()
	resumed.restore(JSON.parse_string(JSON.stringify(mind.snapshot())))
	check(resumed.revisit_sighting() and resumed.point == here and is_equal_approx(resumed.age, 4),
			"After reload, revisit the old sighting at its original age")
	resumed.forget_lead(true)
	check(not resumed.revisit_sighting(), "No endless cycle between two rooms")
	mind.tick(InfectedMemory.LEAD_LIFETIME - 4)
	check(not mind.revisit_sighting(), "A long diversion gives the survivor time to disappear")


func _test_stop_at_sound(graph: NavGraph) -> void:
	var mind := InfectedMemory.new()
	mind.map_rooms(ShelterLayoutConfig.get_room_bays(), graph)
	var alarm := Vector3(-5.4, 3.2, 0)
	check(mind.listen(Vector3.ZERO, alarm, 14, 1, 0), "Heard the clock upstairs")
	check(mind.checked.is_empty(), "No remote visit credit")
	mind.finish_room(alarm)
	mind.forget_lead(true)
	check(mind.checked.size() == 1 and mind.inspected_storeys(graph).has(3.2), "One real stop upstairs")
	check(mind.choose_room(alarm, graph, []) and mind.point.distance_to(alarm) > 1.15, "No second stop at the same clock")


func _test_rounds(graph: NavGraph, bays: Array, label: String) -> void:
	var mind := InfectedMemory.new()
	mind.map_rooms(bays, graph)
	check(mind.rooms.size() == bays.size() and bays.size() > 1, label + " has usable rooms")
	var here: Vector3 = mind.rooms.values()[0]
	var seen := {}
	for i in bays.size():
		check(mind.choose_room(here, graph, []), label + " has a reachable next room")
		check(not seen.has(mind.room), label + " no repeat while unchecked rooms remain")
		seen[mind.room] = true
		here = mind.point
		mind.finish_room()
	var last: String = mind.checked.back()
	mind.see(here)
	var resumed := InfectedMemory.new()
	resumed.map_rooms(bays, graph)
	resumed.restore(JSON.parse_string(JSON.stringify(mind.snapshot())))
	check(resumed.checked == mind.checked and resumed.point.is_equal_approx(here), label + " round trip")
	resumed.forget_lead()
	check(resumed.choose_room(here, graph, []) and resumed.room != last, label + " leaves last room on next lap")


func _spawn(game: ShelterMain, id: StringName, x: float, level: int) -> InfectedAgent:
	var hunter := preload("res://scenes/characters/infected.tscn").instantiate() as InfectedAgent
	game.world_root.area.add_child(hunter)
	hunter.configure({"id": id, "floor": level, "x": x, "facing": 1.0},
			game.nav_graph, ShelterLayoutConfig.get_room_bays())
	hunter.set_process(false)
	return hunter


func _check_live_search() -> void:
	var game := CAMPAIGN.instantiate() as ShelterMain
	ShelterMain.skip_autoload_on_boot = true
	game.active_save_path = "user://infected_test_%d.json" % OS.get_process_id()
	add_child(game)
	game.shelter_hud.story.skip()
	game.game_flow.set_process(false)
	var actor := GameState.get_survivor(&"pavle") as SurvivorAgent
	var partner := GameState.get_survivor(&"katia") as SurvivorAgent
	partner.visible = false
	var hunter := _spawn(game, &"first", -3.45, 0)
	var door := GameState.get_interactable(&"door_g_west") as InteriorDoor
	actor.position = Vector3(-2.69, 0, 0)
	check(not hunter.can_see_target_unhidden(actor), "Closed door blocks near touch at home")
	GameState.noise_emitted.emit(actor.position, 8.4, &"player", actor.survivor_id, 0.8)
	var caught: Array[StringName] = []
	hunter.caught.connect(func(victim: SurvivorAgent, _amount: float): caught.append(victim.survivor_id))
	for i in 50:
		hunter.step_simulation(0.05)
	check(hunter.position.x < -3.0 and hunter.activity == InfectedAgent.Activity.BREAK, "Stopped on the near side")
	check(door.integrity.remaining == 2 and caught.is_empty(), "No instant breach or reach through a door")
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(hunter.capture_presence()))
	var until_hit: float = snapshot.strike
	hunter.restore_presence(snapshot)
	hunter.step_simulation(until_hit + 0.01)
	check(door.integrity.remaining == 1, "Reload resumes a partially wound-up impact")
	for i in 34:
		hunter.step_simulation(0.05)
	check(door.is_broken() and hunter.activity == InfectedAgent.Activity.HUNT, "Can see through breached door")
	check(caught.is_empty(), "Time to get away after detection")
	actor.position.x = 0.2
	hunter.step_simulation(0.2)
	check(caught.is_empty(), "Recheck reach before applying harm")
	var last_seen := actor.position
	actor.position = Vector3(5.5, 3.2, 0)
	hunter.step_simulation(0.1)
	check(hunter.mind.point == last_seen and hunter.mind.lead == InfectedMemory.Lead.SIGHT,
			"No magical tracking on another floor")
	actor.visible = false
	for i in 30:
		hunter.step_simulation(0.05)
	var upstairs := Vector3(0, 6.4, 0)
	GameState.noise_emitted.emit(upstairs, 14, &"lure", &"test", 1.0)
	check(hunter.mind.point == upstairs, "An audible lure can draw a searcher upstairs")
	var climbed := false
	for i in 320:
		hunter.step_simulation(0.05)
		if hunter.position.distance_to(upstairs) < 0.15:
			climbed = true
			break
	check(climbed, "Investigates a real point two flights up")
	var swept := false
	for i in 2600:
		hunter.step_simulation(0.05)
		if hunter.mind.checked.size() == 9:
			swept = true
			break
	check(swept, "Without any sound, visits all nine apartment rooms")
	var scout := _spawn(game, &"second", 0.0, 1)
	hunter.position = Vector3(0.5, 0, 0)
	hunter.facing_x = 1
	actor.position = Vector3(2.3, 0, 0)
	actor.visible = true
	hunter.step_simulation(0.05)
	check(scout.mind.lead == InfectedMemory.Lead.CALL and scout.mind.point == Vector3(0.5, 0, 0),
			"A second searcher hears the caller, not the target's coordinates")
	for i in 32:
		hunter.step_simulation(0.05)
	check(caught == [&"pavle"], "A caught resident takes one hit, not one per frame")
	var before := hunter.position
	GameState.push_modal_pause()
	hunter._process(1.0)
	GameState.pop_modal_pause()
	check(hunter.position == before and caught.size() == 1, "Modal pauses the same simulation clock")
	# A different searcher takes the bait, listens, and goes back to the
	# place where it actually saw the rider. He has already gone upstairs.
	var third := _spawn(game, &"third", -6.4, 0)
	actor.position = Vector3(0, 0, 0)
	third.step_simulation(0.05)
	check(third.mind.lead == InfectedMemory.Lead.SIGHT, "Initial line of sight")
	actor.position = Vector3(5.3, 3.2, 0)
	for i in 40:
		third.step_simulation(0.05)
	var lure := Vector3(-3.75, 0, 0)
	GameState.emit_noise(lure, 14, &"lure", &"wind_up_clock", 1.0)
	check(third.mind.lead == InfectedMemory.Lead.SOUND, "Turns back to a clock")
	var listened := false
	var retraced := false
	for i in 120:
		third.step_simulation(0.05)
		listened = listened or (third.activity == InfectedAgent.Activity.LISTEN and third.position.distance_to(lure) < 0.1)
		if third.activity == InfectedAgent.Activity.FOLLOW and third.mind.lead == InfectedMemory.Lead.SIGHT:
			retraced = third.mind.point == Vector3.ZERO
			break
	check(listened and retraced, "Returns to the last sighting, not the current position")
	SaveManager.delete_save(game.active_save_path)
	await get_tree().process_frame
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.reset_runtime(true)
