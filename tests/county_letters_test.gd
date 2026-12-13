extends Node

var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("[FAIL] " + label)


func _ready() -> void:
	for id in ScavengeLocationDatabase.LOCATION_ORDER:
		var letter := CountyStories.get_letter(id)
		check(not letter.is_empty() and letter.choices.size() == 2, "Two outcomes at " + id)
		for key in letter.choices:
			test_outcome(id, key, letter.choices[key])
	test_legacy()
	print("=== County letters: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func test_outcome(id: StringName, key: String, action: Dictionary) -> void:
	var label := "%s / %s" % [id, key]
	var run := RunState.create_new_run()
	var pack := BackpackInventory.new(6)
	var who := &"pavle"
	check(run.get_location_summary(id).letter_choice == "" and not run.has_visited_location(id), "Read-only map " + label)
	check(not CountyErrands.choose(run, id, who, pack, key), "Cannot resolve from the map " + label)
	run.get_or_init_location_state(id)
	var person := run.get_survivor_state(who)
	var mood := person.mood
	var warmth := run.get_indoor_temperature()
	var old_log := person.journal.duplicate()
	check(CountyStories.effects(action) != "", "Shows consequences " + label)
	for field in ["cost", "pack", "delivery"]:
		for item in action.get(field, {}):
			check(ItemDatabase.has_item(item) and action[field][item] > 0, "Real item " + label)
	if action.has("cost"):
		run.add_item(action.cost.keys()[0], 9)
		check(not CountyErrands.choose(run, id, who, pack, key), "No remote warehouse payments " + label)
		for item in action.cost:
			pack.add_item(item, action.cost[item])
	if action.has("pack"):
		var full := BackpackInventory.new(1)
		var item := StringName(action.pack.keys()[0])
		var amount := int(action.pack[item])
		var initial := maxi(1, ItemDatabase.get_max_stack(item) - amount + 1)
		full.add_item(item, initial)
		check(not CountyErrands.choose(run, id, who, full, key) and full.get_item_count(item) == initial,
				"No partial withdrawal " + label)
	check(person.journal == old_log and is_equal_approx(person.mood, mood) and CountyErrands.result(run, id) == "",
			"Preview and failure have no effects " + label)
	check(CountyErrands.choose(run, id, who, pack, key), "Commit choice " + label)
	check(person.journal.back().contains(action.note), "Diary " + label)
	check(is_equal_approx(person.mood, mood + float(action.get("mood", 0.0))), "Team mood " + label)
	check(pack.to_item_counts() == action.get("pack", {}), "Pack contents " + label)
	check(is_equal_approx(run.get_indoor_temperature(), warmth + float(action.get("heat", 0.0))), "District heat " + label)
	check(is_zero_approx(run.get_heater_warmth_bonus()), "Separate personal heater warmth " + label)
	var loaded := RunState.new()
	check(loaded.from_json(run.to_json()) and loaded.get_location_summary(id).letter_choice == key,
			"Restore choice " + label)
	check(CountyStories.supplies(id, key).is_empty() and CountyStories.hint(id, key).contains(action.label),
			"No obsolete packing hints after a decision " + label)
	check(is_equal_approx(loaded.get_indoor_temperature(), run.get_indoor_temperature()), "Restore heat " + label)
	for other in CountyStories.get_letter(id).choices:
		check(not CountyErrands.choose(loaded, id, who, pack, other), "Cannot repeat or switch " + label)
	var report: Array[String] = []
	var inventory := loaded.inventory.duplicate()
	var visitor := loaded.visitor_state.duplicate(true)
	CountyErrands.dawn_report(loaded, report)
	for item in action.get("delivery", {}):
		inventory[item] = int(inventory.get(item, 0)) + int(action.delivery[item])
	check(report.size() == 1 and report[0].contains(CountyStories.get_letter(id).title), "Report " + label)
	check(loaded.inventory == inventory and loaded.visitor_state == visitor, "One parcel, regular visitor preserved " + label)
	check(run.from_json(loaded.to_json()), "Save receipt " + label)
	CountyErrands.dawn_report(run, report)
	check(report.size() == 1 and run.inventory == inventory, "Receipt survives reload " + label)


func test_legacy() -> void:
	var run := RunState.create_new_run()
	var loc := run.get_or_init_location_state(&"boiler_house")
	loc.erase("letter")
	var old := run.to_dict()
	check(run.from_dict(old) and CountyErrands.result(run, &"boiler_house") == "", "No event in earlier snapshots")
	old.visited_locations.boiler_house.letter = {"choice": "invalid", "day": 1, "delivery": {"fuel": 444}}
	check(run.from_dict(old) and CountyErrands.result(run, &"boiler_house") == "", "Ignore unknown choice IDs")
	var before := run.inventory.duplicate()
	var report: Array[String] = []
	CountyErrands.dawn_report(run, report)
	check(report.is_empty() and run.inventory == before, "Ignore foreign rewards")
