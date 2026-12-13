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
