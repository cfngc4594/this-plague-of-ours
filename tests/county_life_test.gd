extends Node

## Drive actual commands and interaction timers, including reservations and
## refunds. No changes to the player's saved game or audio preferences.
const MAIN := preload("res://scenes/main.tscn")
var game: ShelterMain
var actor: SurvivorAgent
var passed := 0
var failed := 0


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("[FAIL] " + message)


func _run() -> void:
	ShelterMain.skip_autoload_on_boot = true
	game = MAIN.instantiate()
	game.active_save_path = game_path()
	add_child(game)
	game.shelter_hud.story.skip()
	game.game_flow.set_process(false)
	await get_tree().process_frame
	_catalog()
	_cooking()
	_workstations()
	_home_equipment()
	_community()
	_harvest_times()
	_lamp()
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	if FileAccess.file_exists(game_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game_path()))
	print("=== County life: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func game_path() -> String:
	return "user://county_test_%d.json" % OS.get_process_id()


func _load(run: RunState) -> void:
	game.rebuild_world_from_run_state(run)
	for person in GameState.get_all_survivors():
		person.set_process(false)
	GameState.select_survivor(&"pavle")
	actor = GameState.get_selected_survivor()


func _tick(seconds := 12.0) -> void:
	for step in ceili(seconds / 0.05):
		actor.step_simulation(0.05)


func _catalog() -> void:
	var ids := {}
	for id in ItemDatabase.ITEM_ORDER:
		var item := ItemDatabase.get_item(id)
		check(not ids.has(id) and item.get("id") == id and item.get("max_stack", 0) > 0, "Item %s" % id)
		check(item.get("category") in ItemDatabase.CATEGORY_ORDER and not item.description.is_empty(), "Category %s" % id)
		ids[id] = true
	check(ids.size() == ItemDatabase.ITEMS.size(), "All items visible")
	for id in RecipeDatabase.RECIPES:
		var recipe := RecipeDatabase.get_recipe(id)
		var groups := RecipeDatabase.get_categories_for_station(recipe.station)
		check(recipe.id == id and groups.any(func(group): return group.id == recipe.category), "Visible recipe %s" % id)
		for material in recipe.ingredients:
			check(ids.has(material) and recipe.ingredients[material] > 0, "Material %s" % material)
		if recipe.result_type == &"item":
			for product in recipe.output:
				check(ids.has(product) and recipe.output[product] > 0, "Product %s" % product)


func _cooking() -> void:
	var run := RunState.create_new_run()
	run.set_slot_facility(&"slot_g_right", &"stove")
	_load(run)
	actor.position = Vector3(4.2, 0, 0)
	var stove := GameState.get_interactable(&"stove_slot_g_right") as CrudeStove
	for id: StringName in [&"bake_bread", &"boil_millet", &"tear_noodles", &"fold_dumplings", &"cook_stew", &"brew_tea"]:
		var recipe := RecipeDatabase.get_recipe(id)
		var output: StringName = recipe.output.keys()[0]
		run.inventory.clear()
		run.refund_items(RecipeDatabase.scale_item_dict(recipe.ingredients, 2))
		var before := run.inventory.duplicate()
		check(RecipeDatabase.get_max_craftable_batches(id, run) == 2, "Batch count " + id)
		game._on_craft_confirmed(stove.interactable_id, id, 2)
		_tick(0.4)
		check(stove.is_working() and run.inventory.is_empty(), "Reserved " + id)
		actor.interrupt_current_task()
		check(run.inventory == before, "Exact refund " + id)
		game._on_craft_confirmed(stove.interactable_id, id, 2)
		_tick()
		check(run.get_item_count(output) == recipe.output[output] * 2 and run.inventory.size() == 1, "Cook " + id)
		var st := run.get_survivor_state(actor.survivor_id)
		st.fatigue = 65
		st.hunger = 65
		st.mood = 30
		var res := GameState.use_item_on_survivor(output, actor.survivor_id)
		check(res.ok and st.mood > 30 and (st.fatigue < 65 if output == &"hot_tea" else st.hunger < 65), "Consume " + output)
		var restored := RunState.new()
		check(restored.from_json(run.to_json()) and restored.inventory == run.inventory, "Rations survive reload")


func _workstations() -> void:
	var run := RunState.create_new_run()
	_load(run)
	for pair in [[&"sewing", &"slot_g_left"], [&"salvage", &"slot_g_right"]]:
		var kind: StringName = pair[0]
		var slot: StringName = pair[1]
		var id := StringName("%s_%s" % [kind, slot])
		run.refund_items(RecipeDatabase.get_recipe(kind).ingredients)
		GameState.start_placement_mode(kind)
		check(game.build_slot_manager._ghost_nodes.size() > 0, "Blueprint " + kind)
		check(game.place_facility_on_slot(slot, kind, actor) != null, "Site " + kind)
		_tick(20.0)
		var bench := GameState.get_interactable(id) as SimpleWorkshop
		check(bench and bench.station_type == kind, "Built " + kind)
		if not bench:
			continue
		bench.open_modal()
		var panel := game.shelter_hud.crafting_panel
		check(panel.is_panel_open() and panel._station_type == kind and panel._header_lbl.text == bench.display_label, "Menu " + kind)
		panel.close_panel()
		check(not bench.prepare_item_recipe(&"chop_fuel", &"pavle"), "Reject recipe for a different bench")
		for recipe in RecipeDatabase.get_recipes_for_station(kind):
			run.inventory.clear()
			run.refund_items(recipe.ingredients)
			var before := run.inventory.duplicate()
			game._on_craft_confirmed(id, recipe.id)
			_tick(0.5)
			check(run.inventory.is_empty() and bench.is_working(), "Debited " + recipe.name)
			actor.interrupt_current_task()
			check(run.inventory == before, "Refund " + recipe.name)
			game._on_craft_confirmed(id, recipe.id)
			_tick()
			check(run.inventory == ItemDatabase.clean_counts(recipe.output), "Produced " + recipe.name)
	var restored := RunState.new()
	check(restored.from_json(run.to_json()), "Load both stations")
	_load(restored)
	check(GameState.get_interactable(&"sewing_slot_g_left") is SimpleWorkshop
			and GameState.get_interactable(&"salvage_slot_g_right") is SimpleWorkshop, "Stations restored")


func _home_equipment() -> void:
	var run := RunState.create_new_run()
	_load(run)
	var before := run.get_indoor_temperature()
	run.add_item(&"curtain", 3)
	check(run.get_indoor_temperature() == before + 4.0 and run.get_heater_warmth_bonus() == 0.0, "Two curtains maximum")
	run.remove_item(&"curtain", 2)
	check(run.get_indoor_temperature() == before + 2.0, "Giving a curtain away")
	run.add_item(&"satchel", 2)
	var overnight := game.shelter_hud.overnight_panel
	check(overnight._get_survivor_backpack_capacity(&"pavle") == 14 and overnight._get_survivor_backpack_capacity(&"katia") == 12, "Only one satchel bonus")
	for id in run.get_roster_ids():
		var st := run.get_survivor_state(id)
		st.fatigue = 80
		st.illness = 10
		st.mood = 50
	run.add_item(&"quilt", 1)
	var report: Array[String] = []
	GameState.survival.settle_residents({}, report)
	var covered := run.get_survivor_state(&"pavle")
	var bare := run.get_survivor_state(&"katia")
	check(covered.fatigue == 40 and covered.mood == 50 and covered.illness == 10, "Covered sleeper")
	check(bare.fatigue == 56 and bare.mood == 45 and bare.illness == 15, "One quilt per sleeper")
	check(run.get_item_count(&"quilt") == 1 and "厚棉被" in report[0], "Reusable quilt, reported")


func _community() -> void:
	var run := RunState.create_new_run()
	run.add_item(&"water", 3)
	run.add_item(&"vegetables", 2)
	_load(run)
	var slots := {&"slot_g_left": &"reading", &"slot_g_right": &"planter", &"slot_g_east": &"crock"}
	for slot in slots:
		var kind: StringName = slots[slot]
		run.refund_items(RecipeDatabase.get_recipe(kind).ingredients)
		check(game.place_facility_on_slot(slot, kind, actor) != null, "Build " + kind)
		_tick(21.0)
		check(run.count_facilities(kind) == 1, "Persist " + kind)
	var planter := GameState.get_interactable(&"planter_slot_g_right") as CommunityFacility
	var jar := GameState.get_interactable(&"crock_slot_g_east") as CommunityFacility
	var shelf := GameState.get_interactable(&"reading_slot_g_left") as CommunityFacility
	check(not planter.get_context_actions()[0].enabled, "Missing seed")
	run.add_item(&"seed", 1)
	check(planter.get_context_actions()[0].enabled, "Can plant")
	var stock := run.inventory.duplicate()
	actor.command_interact_with(planter, false, &"start")
	_tick(1.8)
	actor.interrupt_current_task()
	check(run.inventory == stock, "Interrupt planting")
	for unit in [planter, jar]:
		actor.command_interact_with(unit, false, &"start")
		_tick()
		check(unit.get_passive_progress() > 0 and not unit.has_urgent_alert(), "Started " + unit.display_label)
		check(not CommunityProjects.operate(run, unit.slot_id, &"collect"), "No early harvest")
	check(run.get_item_count(&"water") == 2 and not run.has_tool(&"seed") and not run.has_tool(&"vegetables"), "Exact inputs")
	check(planter.get_action_tooltip().contains("第 2 天 06:00"), "Midnight harvest waits for sunrise")
	check(jar.get_context_actions()[0].label.contains("第 1 天 16:00"), "Same-day pickup time on tap")
	var reader := run.get_survivor_state(&"pavle")
	reader.mood = 30
	actor.command_interact_with(shelf, true)
	_tick(15.0)
	check(reader.mood == 38 and reader.get_stat("read_day") == run.day, "Read once")
	check(not CommunityProjects.read(run, &"pavle") and CommunityProjects.read(run, &"katia"), "Daily limit per person")
	run.day_minutes += 180
	GameState.emit_time_update()
	check(is_equal_approx(planter.get_passive_progress(), 1.0 / 6.0), "Calendar progress")
	var restored := RunState.new()
	check(restored.from_json(run.to_json()) and not CommunityProjects.read(restored, &"pavle"), "Reload reading history")
	_load(restored)
	planter = GameState.get_interactable(&"planter_slot_g_right")
	check(is_equal_approx(planter.get_passive_progress(), 1.0 / 6.0), "Reload plants mid-cycle")
	var report := GameState.settle_overnight_and_advance_day({}, false)
	check("窗台菜架" in "".join(report) and "酸菜缸" in "".join(report), "Morning collections in report")
	_load(restored)
	check(CommunityProjects.read(restored, &"pavle"), "New day, new reading")
	for slot in [&"slot_g_right", &"slot_g_east"]:
		var unit := GameState.get_interactable(StringName("%s_%s" % [slots[slot], slot])) as CommunityFacility
		check(unit.has_urgent_alert(), "Ready " + unit.display_label)
		actor.command_interact_with(unit, true)
		_tick()
		check(not unit.has_urgent_alert() and not CommunityProjects.operate(restored, slot, &"collect"), "No duplicate yield")
	check(restored.get_item_count(&"vegetables") == 3 and restored.get_item_count(&"kraut") == 3, "Both harvests")


func _harvest_times() -> void:
	var run := RunState.create_new_run()
	var slot := &"slot_u_left"
	run.set_slot_facility(slot, &"planter")
	check(CommunityProjects.collection_time(run, slot) == "", "No crop, no harvest time")
	run.day_minutes = 14 * 60 + 16.25
	run.add_item(&"seed", 1)
	check(CommunityProjects.operate(run, slot, &"start"), "Afternoon sowing")
	var time := "第 2 天 08:17"
	var report: Array[String] = []
	CommunityProjects.dawn_report(run, report)
	check(report.size() == 1 and report[0].contains(time), "Dawn report rounds up to a usable minute")
	var next := RunState.new()
	check(next.from_json(run.to_json()) and CommunityProjects.collection_time(next, slot) == time, "Harvest time after reload")
	next.day += 1
	next.day_minutes = 8 * 60 + 16
	check(not CommunityProjects.operate(next, slot, &"collect"), "Do not collect before the displayed minute")
	next.day_minutes += 1
	check(CommunityProjects.operate(next, slot, &"collect") and CommunityProjects.collection_time(next, slot).is_empty(),
			"Available by the displayed minute")
	next.set_slot_facility(&"slot_g_left", &"crock")
	next.add_item(&"water", 1)
	next.day_minutes = 10 * 60
	check(CommunityProjects.operate(next, &"slot_g_left", &"start")
			and CommunityProjects.collection_time(next, &"slot_g_left") == "第 3 天 06:00", "Dusk cutoff moves to dawn")


func _lamp() -> void:
	var run := RunState.create_new_run()
	_load(run)
	var pack := BackpackInventory.new(12)
	pack.add_item(&"lamp", 1)
	var roles := {&"pavle": &"scavenge", &"katia": &"guard"}
	check(game.enter_night_scavenge(&"pavle", &"abandoned_house", roles, pack), "Carry lamp")
	var cab := GameState.get_interactable(&"ah_cab_hall") as ScavengeCabinet
	var light := GameState.get_survivor(&"pavle").get_node("Visual/NightHeroFillLight") as OmniLight3D
	var duration := cab.get_effective_duration()
	var intensity := light.light_energy
	pack.remove_item(&"lamp", 1)
	GameState.backpack_changed.emit()
	check(is_equal_approx(duration, cab.get_effective_duration() * 0.6), "Lamp shortens container search only while carried")
	check(light.light_energy < intensity, "Light reacts immediately to leaving lamp behind")
	pack.add_item(&"lamp", 1)
	GameState.backpack_changed.emit()
	check(light.light_energy == intensity, "Picking lamp back up")
	game.complete_night_evacuation(false, false, "", false)
