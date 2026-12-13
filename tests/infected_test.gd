extends Node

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
	for loc in ScavengeLocationDatabase.get_all_locations():
		graph.build_from_location_config(loc)
		_test_rounds(graph, loc.room_bays, loc.id)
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
	check(mind.lead == InfectedMemory.Lead.NONE, "Old evidence expires")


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
