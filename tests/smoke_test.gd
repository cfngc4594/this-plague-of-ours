extends Node

## Comprehensive Headless Automated Smoke Test Suite (Phase 1 + Phase 2 + Phase 3A).
## Run with:
##   /Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/smoke_test.tscn
##
## Uses an isolated temporary save file (user://smoke_test_tmp_save.json) and cleans it up
## after verification so the user's real save file is never touched.

const TMP_SAVE_PATH: String = "user://smoke_test_tmp_save.json"
const TMP_SETTINGS_PATH: String = "user://smoke_test_tmp_settings.cfg"

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	call_deferred("_run_all_tests")


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		push_error("[FAIL] %s" % label)
		printerr("[FAIL] %s" % label)


func _step_world(seconds: float, dt: float = 0.05, advance_clock: bool = false) -> void:
	var steps: int = int(ceil(seconds / dt))
	for _i in range(steps):
		if advance_clock:
			if GameState.is_night_scavenge_active():
				GameState.advance_night_clock(dt)
			else:
				GameState.advance_daytime_clock(dt)
		for s in GameState.get_all_survivors():
			if is_instance_valid(s):
				(s as SurvivorAgent).step_simulation(dt)
		for npc in GameState.get_all_npcs():
			if is_instance_valid(npc):
				(npc as NightNpcAgent).step_simulation(dt)
		for inter in GameState.get_all_interactables():
			if is_instance_valid(inter) and inter.has_method("_process"):
				inter._process(dt)
		if is_instance_valid(GameState.active_fog_manager):
			GameState.active_fog_manager._process(dt)


func _run_all_tests() -> void:
	print("=== Phase 1 + Phase 2 + Phase 3A + Phase 3B + Phase 4 + Phase 5 Headless Automated Smoke Test Suite ===")
	SaveManager.delete_save(TMP_SAVE_PATH)
	AudioManager.delete_settings(TMP_SETTINGS_PATH)
	AudioManager.settings_path = TMP_SETTINGS_PATH

	# Ensure deterministic fresh Day 1 boot regardless of user's personal save file
	ShelterMain.skip_autoload_on_boot = true

	var packed: PackedScene = load("res://scenes/main.tscn")
	_assert(packed != null, "Main scene res://scenes/main.tscn loads cleanly")
	if packed == null:
		get_tree().quit(1)
		return

	var main: ShelterMain = packed.instantiate() as ShelterMain
	main.active_save_path = TMP_SAVE_PATH
	add_child(main)
	_assert(main.shelter_hud.story.is_panel_open(), "First boot opens the diary")
	main.shelter_hud.story.skip()
	await get_tree().process_frame
	await get_tree().process_frame

	# =========================================================================
	# SECTION A: Phase 1 Core Regression + Decoupled Camera Follow & Zoom Refactor
	# =========================================================================
	_assert(main.shelter_builder != null and main.nav_graph != null, "ShelterBuilder and NavGraph initialized")
	_assert(main.shelter_camera != null and is_equal_approx(main.shelter_camera.fov, ShelterConstants.CAMERA_FOV), "ShelterCamera active with low FOV (32 deg)")
	_assert(GameState.get_all_survivors().size() == 2, "Exactly 2 survivors spawned and registered")
	var rain := main.weather_atmosphere.find_child("NightRain", true, false) as CPUParticles3D
	_assert(rain != null and not rain.emitting and not rain.visible, "Rain is off in the daytime shelter")
	var day_pack := GameState.get_selected_survivor().find_child("TravelPack", true, false) as MeshInstance3D
	_assert(day_pack != null and not day_pack.visible, "The survivor leaves their pack at home during the day")
	_assert(main.shelter_builder.find_child("WinterDistrict", true, false) != null, "City backdrop loaded behind the shelter")
	_assert(GameState.get_all_interactables().size() == 17, "All 17 initial interactables registered (5 doors + 4 rubble + 4 cabinets + 1 workshop + 1 front door + 2 wall breaches)")
	_assert(GameState.get_interactable(ShelterLayoutConfig.FRONT_DOOR_ID) is FrontDoorVisitor, "FrontDoorVisitor interactable spawned at shelter entrance")
	_assert(GameState.get_interactable(&"breach_g_east") is WallBreach and GameState.get_interactable(&"breach_u_west") is WallBreach, "Both exterior WallBreach interactables spawned on Floor 0 and Floor 1")
	_assert(is_equal_approx(ShelterConstants.CHARACTER_HEIGHT, 1.75), "1:1 scale: character height = 1.75m")
	_assert(is_equal_approx(ShelterConstants.FLOOR_HEIGHT, 3.2), "1:1 scale: floor height = 3.2m")
	_assert(is_equal_approx(ShelterConstants.ROOM_DEPTH, 4.0), "1:1 scale: room depth = 4.0m")

	# Charcoal shader & visual toggles
	var shader_mat: ShaderMaterial = main.charcoal_overlay.get_shader_material()
	_assert(shader_mat != null and shader_mat.shader != null, "Charcoal ShaderMaterial loaded")
	var uniform_names: Array[String] = []
	for u in shader_mat.shader.get_shader_uniform_list():
		uniform_names.append(String(u["name"]))
	_assert(uniform_names.has("u_camera_xy") and uniform_names.has("u_visible_world_h") and uniform_names.has("u_hatch_strength") and uniform_names.has("u_night_mode"), "Charcoal shader parsed cleanly with world-locked & night-mode uniforms")

	# Unified Simplified Chinese font coverage check (no tofu boxes for 杂/远/稳/撬/棍!)
	var ui_font: Font = ChalkIcons.get_ui_font()
	_assert(
		ui_font != null
		and ui_font.has_char(0x6742) # 杂
		and ui_font.has_char(0x8FDC) # 远
		and ui_font.has_char(0x7A33) # 稳
		and ui_font.has_char(0x64AC) # 撬
		and ui_font.has_char(0x68CD) # 棍
		and ui_font.has_char(0x5315) # 匕
		and ui_font.has_char(0x6F5C) # 潜
		and ui_font.has_char(0x88AD) # 袭
		and ui_font.has_char(0x8BCA), # 诊
		"Unified Simplified Chinese font fallback chain covers 杂/远/稳/撬/棍/匕/潜/袭/诊 with zero missing glyphs"
	)

	GameState.toggle_charcoal()
	_assert(not GameState.charcoal_enabled and not main.charcoal_overlay.visible, "Charcoal toggle turns overlay OFF")
	GameState.toggle_charcoal()
	_assert(GameState.charcoal_enabled and main.charcoal_overlay.visible, "Charcoal toggle turns overlay ON")
	GameState.toggle_nav_debug()
	_assert(GameState.nav_debug_enabled and main.nav_debug.visible, "NavDebug toggle turns 3D waypoint graph ON")
	GameState.toggle_nav_debug()
	_assert(not GameState.nav_debug_enabled and not main.nav_debug.visible, "NavDebug toggle turns 3D waypoint graph OFF")

	var pavle: SurvivorAgent = GameState.get_survivor(&"pavle") as SurvivorAgent
	var katia: SurvivorAgent = GameState.get_survivor(&"katia") as SurvivorAgent
	_assert(pavle != null and katia != null, "Survivors 'pavle' and 'katia' retrievable")
	_assert(pavle.get_node_or_null("Visual") != null and katia.get_node_or_null("Visual") != null, "Survivors decouple visuals under 'Visual'")
	_assert(main.shelter_builder.get_node_or_null("Rooms/Room_g_left/Visual") != null, "Room chunks decouple visuals under Room_*/Visual")

	# Phase 3A Camera Refactor Verification: Zoom & Follow completely decoupled!
	GameState.select_survivor(&"pavle")
	main.shelter_camera.set_zoom_z(23.0, true)
	var zoom_before_follow: float = main.shelter_camera.get_target_zoom_z()
	GameState.request_focus_survivor(&"pavle")
	_assert(main.shelter_camera.is_focusing_node(pavle), "Camera enters smooth follow on Pavle")
	_assert(is_equal_approx(main.shelter_camera.get_target_zoom_z(), zoom_before_follow), "Enabling follow NEVER forces or changes zoom distance (z=%.1f)" % main.shelter_camera.get_target_zoom_z())

	# 1) Left-clicking floor while following KEEPS follow ON!
	var click_p := InputEventMouseButton.new()
	click_p.button_index = MOUSE_BUTTON_LEFT
	click_p.pressed = true
	click_p.position = Vector2(640.0, 420.0)
	main.shelter_camera._unhandled_input(click_p)
	var click_r := InputEventMouseButton.new()
	click_r.button_index = MOUSE_BUTTON_LEFT
	click_r.pressed = false
	click_r.position = Vector2(641.0, 420.0)
	main.shelter_camera._input(click_r)
	_assert(main.shelter_camera.is_focusing_node(pavle), "Left-clicking floor during follow keeps smooth follow active")

	# 1b) Clicking an interaction bubble while following ALSO keeps follow ON!
	var bubble_door: InteriorDoor = GameState.get_interactable(&"door_g_west") as InteriorDoor
	main._on_interactable_bubble_activated(bubble_door, false)
	_assert(main.shelter_camera.is_focusing_node(pavle), "Clicking interaction bubble during follow keeps smooth follow active")
	pavle.interrupt_current_task(false)

	# 2) Z key independently toggles Overview <-> Closeup zoom WITHOUT canceling follow!
	var z_key := InputEventKey.new()
	z_key.keycode = KEY_Z
	z_key.pressed = true
	main._unhandled_key_input(z_key)
	var zoomed_in_z: float = main.shelter_camera.get_target_zoom_z()
	_assert(zoomed_in_z < zoom_before_follow - 4.0 and main.shelter_camera.is_focusing_node(pavle), "Z key toggles to closeup zoom independently while preserving follow")
	main._unhandled_key_input(z_key)
	var zoomed_out_z: float = main.shelter_camera.get_target_zoom_z()
	_assert(zoomed_out_z > zoomed_in_z + 4.0 and main.shelter_camera.is_focusing_node(pavle), "Z key toggles back to overview zoom independently while preserving follow")

	# 3) Manual mouse drag pan cleanly exits follow!
	var drag_p := InputEventMouseButton.new()
	drag_p.button_index = MOUSE_BUTTON_LEFT
	drag_p.pressed = true
	drag_p.position = Vector2(500.0, 360.0)
	main.shelter_camera._unhandled_input(drag_p)
	var drag_m := InputEventMouseMotion.new()
	drag_m.position = Vector2(540.0, 360.0)
	main.shelter_camera._input(drag_m)
	var drag_r := InputEventMouseButton.new()
	drag_r.button_index = MOUSE_BUTTON_LEFT
	drag_r.pressed = false
	drag_r.position = Vector2(540.0, 360.0)
	main.shelter_camera._input(drag_r)
	_assert(not main.shelter_camera.is_focusing(), "Manual drag pan cleanly cancels camera follow")

	# 4) Re-triggering F/Space toggles follow OFF cleanly; ESC also exits follow!
	GameState.request_focus_survivor(&"pavle")
	_assert(main.shelter_camera.is_focusing_node(pavle), "Re-enabling follow works cleanly")
	GameState.request_focus_survivor(&"pavle")
	_assert(not main.shelter_camera.is_focusing(), "Pressing F/Space again toggles follow OFF")
	GameState.request_focus_survivor(&"pavle")
	var esc_ev := InputEventKey.new()
	esc_ev.keycode = KEY_ESCAPE
	esc_ev.pressed = true
	main._unhandled_key_input(esc_ev)
	_assert(not main.shelter_camera.is_focusing(), "Pressing ESC exits camera follow")

	# 5) Switching to another survivor releases follow on old survivor
	GameState.request_focus_survivor(&"pavle")
	GameState.select_survivor(&"katia")
	_assert(not main.shelter_camera.is_focusing(), "Switching selected survivor releases prior camera follow")
	GameState.select_survivor(&"pavle")

	# Single-click WALK vs Double-click RUN speeds
	pavle.interrupt_current_task(false)
	pavle.position = Vector3(-2.0, 0.0, 0.0)
	_assert(pavle.command_move_to(Vector3(2.0, 0.0, 0.0), false), "WALK command accepted")
	_step_world(1.0)
	var walk_dist: float = pavle.position.x - (-2.0)
	_assert(absf(walk_dist - ShelterConstants.WALK_SPEED) < 0.12, "WALK travels at expected speed (~1.65 m/s, got %.2f m)" % walk_dist)
	_assert(absf(pavle.position.z) < 0.001, "Strict Z = 0 invariant maintained")

	pavle.position = Vector3(-2.0, 0.0, 0.0)
	_assert(pavle.command_move_to(Vector3(2.0, 0.0, 0.0), true), "RUN command accepted")
	_step_world(1.0)
	var run_dist: float = pavle.position.x - (-2.0)
	_assert(absf(run_dist - ShelterConstants.RUN_SPEED) < 0.12 and run_dist > walk_dist * 1.8, "RUN travels significantly faster (~3.55 m/s, got %.2f m)" % run_dist)

	# Cross-floor STAIR & LADDER pathfinding + mid-stair turnaround
	pavle.position = Vector3(-2.0, 0.0, 0.0)
	pavle.command_move_to(Vector3(-4.0, 3.2, 0.0), true)
	_step_world(6.5)
	_assert(pavle.state == SurvivorAgent.State.IDLE and absf(pavle.position.y - 3.2) < 0.05 and absf(pavle.position.x - (-4.0)) < 0.05, "Cross-floor STAIR navigation succeeded")

	pavle.position = Vector3(6.8, 0.0, 0.0)
	pavle.command_move_to(Vector3(6.8, 3.2, 0.0), true)
	_step_world(4.5)
	_assert(pavle.state == SurvivorAgent.State.IDLE and absf(pavle.position.y - 3.2) < 0.05 and absf(pavle.position.x - 6.8) < 0.05, "Cross-floor LADDER navigation succeeded")

	pavle.position = Vector3(-1.6, 0.0, 0.0)
	pavle.command_move_to(Vector3(2.2, 3.2, 0.0), false)
	_step_world(1.8)
	var mid_y: float = pavle.position.y
	_assert(mid_y > 0.6 and mid_y < 2.6, "Pavle midway up stairs (y=%.2f)" % mid_y)
	pavle.command_move_to(Vector3(-2.4, 0.0, 0.0), true)
	_assert(absf(pavle.position.y - mid_y) < 0.01, "Mid-stair interrupt does not snap Y")
	_step_world(3.5)
	_assert(pavle.state == SurvivorAgent.State.IDLE and absf(pavle.position.y) < 0.05, "Mid-stair turnaround returned cleanly to Floor 0")

	# Door manual toggle & auto-open passthrough
	var door_g_west: InteriorDoor = GameState.get_interactable(&"door_g_west") as InteriorDoor
	door_g_west.is_open = false
	pavle.position = Vector3(-2.2, 0.0, 0.0)
	pavle.command_interact_with(door_g_west, true)
	_step_world(1.5)
	_assert(door_g_west.is_open == true and GameState.run_state.door_states["door_g_west"] == true, "Door toggled CLOSED -> OPEN and synced to RunState")
	pavle.command_interact_with(door_g_west, true)
	_step_world(1.2)
	_assert(door_g_west.is_open == false, "Door toggled OPEN -> CLOSED")

	# =========================================================================
	# SECTION B: Phase 2 Loot, Public Inventory (OUR THINGS), & Consumables
	# =========================================================================
	var rubble_g: RubblePile = GameState.get_interactable(&"rubble_g_left") as RubblePile
	var cabinet_u: ScavengeCabinet = GameState.get_interactable(&"cabinet_u_left") as ScavengeCabinet
	var wood_before: int = GameState.run_state.get_item_count(&"wood")

	pavle.position = Vector3(-4.3, 0.0, 0.0)
	katia.position = Vector3(-7.65, 3.2, 0.0)
	GameState.select_survivor(&"pavle")
	pavle.command_interact_with(rubble_g, true)
	GameState.select_survivor(&"katia")
	katia.command_interact_with(cabinet_u, true)

	_step_world(1.0)
	_assert(pavle.state == SurvivorAgent.State.INTERACTING and katia.state == SurvivorAgent.State.INTERACTING, "Dual survivors work concurrently without interference")

	_step_world(4.0)
	await get_tree().process_frame

	_assert(not is_instance_valid(rubble_g) and GameState.get_interactable(&"rubble_g_left") == null, "Cleared rubble_g_left freed & unregistered")
	_assert(GameState.run_state.is_rubble_cleared(&"rubble_g_left"), "RunState recorded rubble_g_left as cleared")
	var loot_bundle: LootBundle = GameState.get_interactable(&"loot_rubble_g_left") as LootBundle
	_assert(loot_bundle != null, "Cleared rubble with uncollected salvage spawned inspectable LootBundle")
	_assert(cabinet_u.is_searched and cabinet_u.has_remaining_loot() and cabinet_u.opens_modal_directly(), "Searched cabinet holds remaining loot and reopens Loot Panel directly")

	_assert(main.shelter_hud.loot_panel.is_panel_open() and not GameState.is_clock_running(), "Opening LootPanel auto-pauses daytime clock")
	main.shelter_hud.loot_panel.close_panel()
	_assert(GameState.is_clock_running(), "Closing LootPanel resumes daytime clock")

	var taken_one: int = GameState.take_item_from_container(&"rubble_g_left", &"wood", 1)
	_assert(taken_one == 1 and GameState.run_state.get_item_count(&"wood") == wood_before + 1, "Single item take transfers 1 wood into OUR THINGS")
	_assert(GameState.run_state.has_container_loot(&"rubble_g_left") and is_instance_valid(loot_bundle), "Remaining loot stays on floor when not fully looted")
	var taken_rest: int = GameState.take_all_from_container(&"rubble_g_left")
	await get_tree().process_frame
	_assert(taken_rest > 0 and not GameState.run_state.has_container_loot(&"rubble_g_left") and not is_instance_valid(loot_bundle), "Take-all empties LootBundle and removes it cleanly")

	GameState.take_all_from_container(&"cabinet_u_left")
	_assert(not cabinet_u.has_remaining_loot() and not cabinet_u.can_interact(), "Emptied cabinet transitions to non-interactable empty state")

	var pavle_st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(&"pavle")
	var katia_st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(&"katia")
	var pavle_hunger_0: float = pavle_st.hunger
	var pavle_mood_0: float = pavle_st.mood
	var eat_res: Dictionary = GameState.use_item_on_survivor(&"cooked_food", &"pavle")
	_assert(eat_res["ok"] and pavle_st.hunger < pavle_hunger_0 - 30.0 and pavle_st.mood > pavle_mood_0 + 5.0, "Eating cooked_food reduces hunger significantly and boosts mood")

	var pavle_inj_0: float = pavle_st.injury
	var band_res: Dictionary = GameState.use_item_on_survivor(&"bandage", &"pavle")
	_assert(band_res["ok"] and pavle_st.injury < pavle_inj_0 - 20.0, "Applying bandage heals Pavle's injury")

	var katia_ill_0: float = katia_st.illness
	var meds_res: Dictionary = GameState.use_item_on_survivor(&"meds", &"katia")
	_assert(meds_res["ok"] and katia_st.illness < katia_ill_0 - 20.0, "Taking meds treats Katia's illness")

	# =========================================================================
	# SECTION C: 4-Axis Survival Decay + Fatigue Slowing Movement & Work Speed
	# =========================================================================
	var hunger_before_day: float = pavle_st.hunger
	var fatigue_before_day: float = pavle_st.fatigue
	var mins_before: float = GameState.run_state.day_minutes
	_step_world(10.0, 0.1, true)
	_assert(GameState.run_state.day_minutes > mins_before + 60.0, "Daytime clock advances cleanly (%.1f -> %.1f min)" % [mins_before, GameState.run_state.day_minutes])
	_assert(pavle_st.hunger > hunger_before_day and pavle_st.fatigue > fatigue_before_day, "Hunger and fatigue naturally increase as daytime passes")

	pavle_st.fatigue = 10.0
	pavle_st.hunger = 10.0
	var fresh_move_mult: float = pavle.get_move_speed_multiplier()
	var fresh_work_mult: float = pavle.get_work_speed_multiplier()
	pavle_st.fatigue = 86.0
	var tired_move_mult: float = pavle.get_move_speed_multiplier()
	var tired_work_mult: float = pavle.get_work_speed_multiplier()
	_assert(tired_move_mult < fresh_move_mult * 0.70 and tired_work_mult < fresh_work_mult * 0.70, "Exhaustion reduces move mult (%.2f->%.2f) and work mult (%.2f->%.2f)" % [fresh_move_mult, tired_move_mult, fresh_work_mult, tired_work_mult])
	pavle_st.fatigue = 15.0
	pavle_st.hunger = 15.0
	pavle_st.mood = 65.0

	# =========================================================================
	# SECTION D: Workshop Crafting (Shovel + Crowbar + Lockpick)
	# =========================================================================
	GameState.take_all_from_container(&"cabinet_g_left")
	GameState.take_all_from_container(&"cabinet_g_right")
	var workshop: SimpleWorkshop = GameState.get_interactable(ShelterLayoutConfig.WORKSHOP_ID) as SimpleWorkshop
	_assert(workshop != null and workshop.opens_modal_directly(), "SimpleWorkshop exists and opens modal directly")

	var rubble_u: RubblePile = GameState.get_interactable(&"rubble_u_left") as RubblePile
	var dur_without_shovel: float = rubble_u.get_effective_duration()
	_assert(is_equal_approx(dur_without_shovel, ShelterConstants.RUBBLE_CLEAR_DURATION), "Without shovel, rubble duration is %.2fs" % dur_without_shovel)

	pavle.position = Vector3(ShelterLayoutConfig.WORKSHOP_X, 0.0, 0.0)
	GameState.select_survivor(&"pavle")
	main._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"shovel")
	_assert(pavle.state == SurvivorAgent.State.INTERACTING and workshop.is_working(), "Pavle started crafting Shovel at workshop")
	_step_world(3.0)
	_assert(GameState.run_state.has_tool(&"shovel") and pavle.state == SurvivorAgent.State.IDLE, "Shovel crafted and stored in OUR THINGS")

	var dur_with_shovel: float = rubble_u.get_effective_duration()
	_assert(dur_with_shovel < dur_without_shovel * 0.5, "Owning Shovel drastically reduces rubble clear duration (%.2fs -> %.2fs)" % [dur_without_shovel, dur_with_shovel])

	# Craft Crowbar & Batch-Craft Lockpicks (x3) at SimpleWorkshop!
	GameState.run_state.add_item(&"parts", 16)
	var cp: CraftingPanel = main.shelter_hud.crafting_panel
	_assert(main.shelter_hud._modals_root != null and main.shelter_hud._modals_root.z_index >= 100 and cp.get_parent() == main.shelter_hud._modals_root, "All modal panels sit inside high z_index ModalsRoot above bottom-right SurvivorCard (no UI occlusion)")
	cp.open_for_station(&"workshop", ShelterLayoutConfig.WORKSHOP_ID, true)
	cp._selected_recipe_id = &"bed"
	cp._refresh_detail()
	cp.set_batch_quantity(3)
	_assert(cp.get_selected_quantity() == 1 and not cp._batch_row.visible, "Facility recipes (Bed) stay locked to single build x1 with batch row hidden")

	cp._selected_recipe_id = &"lockpick"
	cp._refresh_detail()
	var max_lp: int = RecipeDatabase.get_max_craftable_batches(&"lockpick", GameState.run_state)
	cp.set_batch_quantity(999)
	_assert(cp._batch_row.visible and cp.get_selected_quantity() == max_lp and max_lp >= 3, "Non-facility recipe batch selector clamps upper bound cleanly to max craftable (%d)" % max_lp)
	cp.set_batch_quantity(0)
	_assert(cp.get_selected_quantity() == 1, "Batch selector clamps lower bound cleanly to 1")
	cp.close_panel()

	# Batch craft 3 lockpicks in one continuous work order & verify refund on mid-interrupt first!
	var parts_pre_batch: int = GameState.run_state.get_item_count(&"parts")
	var lockpick_before: int = GameState.run_state.get_item_count(&"lockpick")
	main._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"lockpick", 3)
	_assert(workshop.active_batch_count == 3 and GameState.run_state.get_item_count(&"parts") == parts_pre_batch - 6, "Batch crafting Lockpick x3 deducts scaled cost (6 parts)")
	_assert(is_equal_approx(workshop.get_effective_duration(), 4.5), "Batch crafting Lockpick x3 scales total duration (1.5s * 3 = 4.5s)")
	pavle.interrupt_current_task(false)
	_assert(GameState.run_state.get_item_count(&"parts") == parts_pre_batch and workshop.active_batch_count == 1, "Interrupting batch craft refunds full prepaid batch ingredients")

	main._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"lockpick", 3)
	_step_world(5.2)
	_assert(GameState.run_state.get_item_count(&"lockpick") == lockpick_before + 3 and pavle.state == SurvivorAgent.State.IDLE, "Batch crafting Lockpick x3 completed and yielded +3 lockpicks at once")

	main._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"crowbar", 1)
	_step_world(3.2)
	_assert(GameState.run_state.has_tool(&"crowbar"), "Crafted Crowbar at SimpleWorkshop")

	# Concurrent Shovel Ownership Cap Verification (1 shovel -> 1 worker max; 2 shovels -> 2 workers!)
	var rubble_u_east: RubblePile = GameState.get_interactable(&"rubble_u_east") as RubblePile
	_assert(GameState.run_state.get_item_count(&"shovel") == 1 and rubble_u_east != null, "Shelter holds exactly 1 Shovel before concurrency check")
	pavle.position = Vector3(7.45, 3.2, 0.0)
	katia.position = Vector3(-4.3, 3.2, 0.0)
	pavle.command_interact_with(rubble_u_east, false)
	katia.command_interact_with(rubble_u, false)
	_assert(rubble_u_east.is_using_shovel() and is_equal_approx(rubble_u_east.get_effective_duration(), ShelterConstants.RUBBLE_SHOVEL_DURATION), "First worker (Pavle) acquires the 1 warehouse Shovel and clears fast")
	_assert(not rubble_u.is_using_shovel() and is_equal_approx(rubble_u.get_effective_duration(), ShelterConstants.RUBBLE_CLEAR_DURATION), "Second concurrent worker (Katia) CANNOT share the 1 Shovel and clears bare-handed")
	_assert(GameState.get_tool_available_count(&"shovel") == 0, "Available Shovel count drops to 0 while 1/1 Shovel is in use")
	pavle.interrupt_current_task(false)
	katia.interrupt_current_task(false)
	_assert(GameState.get_tool_available_count(&"shovel") == 1, "Interrupting clears releases Shovel back to available pool")

	# Now add a 2nd Shovel -> BOTH workers can clear concurrently with Shovels!
	GameState.run_state.add_item(&"shovel", 1)
	pavle.command_interact_with(rubble_u_east, false)
	katia.command_interact_with(rubble_u, false)
	_assert(rubble_u_east.is_using_shovel() and rubble_u.is_using_shovel() and GameState.get_tool_available_count(&"shovel") == 0, "Owning 2 Shovels allows 2 survivors to simultaneously clear with Shovels")
	pavle.interrupt_current_task(false)
	katia.interrupt_current_task(false)
	GameState.run_state.remove_item(&"shovel", 1)
	_assert(GameState.run_state.get_item_count(&"shovel") == 1 and GameState.get_tool_available_count(&"shovel") == 1, "Both Shovels released cleanly after dual interrupt")

	# Mid-work interruption check
	katia.position = Vector3(-4.3, 3.2, 0.0)
	katia.command_interact_with(rubble_u, false)
	_step_world(0.5)
	_assert(katia.state == SurvivorAgent.State.INTERACTING and rubble_u.work_progress > 0.15, "Katia mid-progress clearing rubble with shovel")
	katia.command_move_to(Vector3(-6.5, 3.2, 0.0), false)
	_assert(katia.state == SurvivorAgent.State.MOVING and not rubble_u.is_working() and is_equal_approx(rubble_u.work_progress, 0.0) and is_instance_valid(rubble_u), "Mid-work interrupt immediately frees rubble and resets orange progress ring")

	# =========================================================================
	# SECTION E: Floor Slot Placement -> Build Bed & Crude Stove -> Sleep & Cook
	# =========================================================================
	GameState.start_placement_mode(&"bed")
	_assert(GameState.is_placement_mode and main.build_slot_manager.is_slot_available(&"slot_g_left"), "Placement mode highlights available floor slots")
	pavle.position = Vector3(-6.0, 0.0, 0.0)
	var bed_site: ConstructionSite = main.place_facility_on_slot(&"slot_g_left", &"bed", pavle)
	_assert(bed_site != null and not GameState.is_placement_mode, "Selecting slot_g_left spawns Bed ConstructionSite and exits placement mode")
	_step_world(4.2)
	await get_tree().process_frame
	var built_bed: BedFacility = GameState.get_interactable(&"bed_slot_g_left") as BedFacility
	_assert(built_bed != null and GameState.run_state.count_facilities(&"bed") == 1, "Bed built on slot_g_left and persisted in RunState")

	katia_st.fatigue = 78.0
	katia.position = Vector3(-6.0, 0.0, 0.0)
	katia.command_interact_with(built_bed, false)
	_assert(katia.is_sleeping(), "Katia lies down to sleep on built Bed")
	_step_world(12.0, 0.1, true)
	_assert(katia_st.fatigue < 50.0, "Sleeping in Bed substantially recovers Katia's fatigue (78 -> %.1f)" % katia_st.fatigue)
	katia.interrupt_current_task(false)

	pavle.position = Vector3(4.2, 0.0, 0.0)
	var stove_site: ConstructionSite = main.place_facility_on_slot(&"slot_g_right", &"crude_stove", pavle)
	_assert(stove_site != null, "Selecting slot_g_right spawns Crude Stove ConstructionSite")
	_step_world(4.6)
	await get_tree().process_frame
	var built_stove: CrudeStove = GameState.get_interactable(&"stove_slot_g_right") as CrudeStove
	_assert(built_stove != null and GameState.run_state.count_facilities(&"stove") == 1, "Crude Stove built on slot_g_right and persisted in RunState")

	var cooked_before: int = GameState.run_state.get_item_count(&"cooked_food")
	var raw_before: int = GameState.run_state.get_item_count(&"raw_food")
	var fuel_before: int = GameState.run_state.get_item_count(&"fuel")
	GameState.select_survivor(&"pavle")
	main._on_craft_confirmed(built_stove.interactable_id, &"cook_hearty_meal")
	_assert(pavle.state == SurvivorAgent.State.INTERACTING and built_stove.is_working(), "Pavle starts cooking on Crude Stove")
	_step_world(3.6)
	_assert(
		GameState.run_state.get_item_count(&"cooked_food") == cooked_before + 2
		and GameState.run_state.get_item_count(&"raw_food") == raw_before - 1
		and GameState.run_state.get_item_count(&"fuel") == fuel_before - 1,
		"Crude Stove consumed raw_food/vegetables/water/fuel and produced cooked_food +2"
	)

	# Batch-cook x2 on Crude Stove (cook_meat x2 -> consumes 2 raw_food, 4 water, 2 fuel -> +2 cooked_food)
	GameState.run_state.add_item(&"raw_food", 2)
	GameState.run_state.add_item(&"water", 4)
	GameState.run_state.add_item(&"fuel", 2)
	var cooked_pre_batch: int = GameState.run_state.get_item_count(&"cooked_food")
	main._on_craft_confirmed(built_stove.interactable_id, &"cook_meat", 2)
	_assert(built_stove.active_batch_count == 2 and is_equal_approx(built_stove.get_effective_duration(), 4.8), "Batch cooking cook_meat x2 scales stove duration to 4.8s")
	_step_world(5.4)
	_assert(GameState.run_state.get_item_count(&"cooked_food") == cooked_pre_batch + 2, "Batch cooking cook_meat x2 yielded +2 cooked_food in one go")

	# =========================================================================
	# SECTION F: Phase 2 Direct Overnight Path (No Scavenger) + Save/Reload
	# =========================================================================
	pavle_st.fatigue = 64.0
	katia_st.fatigue = 64.0
	GameState.request_end_day(false)
	_assert(GameState.is_overnight_active and not GameState.is_clock_running(), "END DAY enters overnight mode and pauses daytime clock")

	var report: Array[String] = GameState.settle_overnight_and_advance_day(
		{&"pavle": &"sleep_bed", &"katia": &"sleep_floor"},
		true,
		TMP_SAVE_PATH,
		false
	)
	GameState.finish_morning_transition()
	if main.shelter_hud.overnight_panel.is_panel_open():
		main.shelter_hud.overnight_panel.close_panel()

	_assert(GameState.run_state.day == 2 and is_equal_approx(GameState.run_state.day_minutes, ShelterConstants.DAY_START_MINUTES), "Overnight settlement advances to DAY 2 at 06:00 am")
	_assert(report.size() == 2, "Morning report generated diary lines for both survivors")
	_assert(pavle_st.fatigue < katia_st.fatigue - 20.0, "Sleeping in Bed restored noticeably more fatigue overnight than sleeping on floor (Pavle=%.1f vs Katia=%.1f)" % [pavle_st.fatigue, katia_st.fatigue])
	_assert(SaveManager.has_save(TMP_SAVE_PATH), "Dawn auto-save wrote JSON snapshot cleanly to isolated test path")

	var expected_cooked: int = GameState.run_state.get_item_count(&"cooked_food")
	var expected_wood: int = GameState.run_state.get_item_count(&"wood")
	var expected_pavle_hunger: float = pavle_st.hunger

	var reload_ok: bool = main.reload_from_save(TMP_SAVE_PATH)
	await get_tree().process_frame
	_assert(reload_ok, "ShelterMain reloaded world strictly from saved JSON file")
	_assert(GameState.run_state.day == 2, "Reloaded world preserves DAY 2")
	_assert(GameState.run_state.get_item_count(&"cooked_food") == expected_cooked and GameState.run_state.get_item_count(&"wood") == expected_wood and GameState.run_state.has_tool(&"shovel"), "Reloaded world preserves full OUR THINGS inventory & Shovel")
	_assert(GameState.get_interactable(&"rubble_g_left") == null and GameState.get_interactable(&"rubble_u_left") != null, "Reloaded world keeps cleared rubble gone and uncleared rubble intact")
	_assert(GameState.get_interactable(&"bed_slot_g_left") is BedFacility and GameState.get_interactable(&"stove_slot_g_right") is CrudeStove, "Reloaded world restores built Bed & Crude Stove on their exact floor slots")
	var reloaded_cab: ScavengeCabinet = GameState.get_interactable(&"cabinet_u_left") as ScavengeCabinet
	_assert(reloaded_cab != null and reloaded_cab.is_searched and not reloaded_cab.can_interact(), "Reloaded world preserves searched & emptied cabinet state")
	var reloaded_pavle_st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(&"pavle")
	_assert(absf(reloaded_pavle_st.hunger - expected_pavle_hunger) < 0.05, "Reloaded world preserves exact survivor survival stats")

	# =========================================================================
	# SECTION G: Phase 3A Finite Backpack Capacity, Stacking & Rejection
	# =========================================================================
	var bp := BackpackInventory.new(3) # Tiny 3-slot test backpack
	_assert(ItemDatabase.get_max_stack(&"wood") == 2 and ItemDatabase.get_max_stack(&"parts") == 4 and ItemDatabase.get_max_stack(&"crowbar") == 1, "Item max_stack configured (wood=2, parts=4, crowbar=1)")
	_assert(bp.add_item(&"wood", 3) == 3 and bp.get_used_slots() == 2, "Adding 3 wood occupies 2 slots (2 + 1)")
	_assert(bp.add_item(&"wood", 1) == 1 and bp.get_used_slots() == 2, "Adding 1 more wood merges into partial stack (still 2 slots)")
	_assert(bp.add_item(&"crowbar", 1) == 1 and bp.get_used_slots() == 3 and bp.get_free_slots() == 0, "Adding crowbar fills 3rd and final slot")
	_assert(bp.add_item(&"parts", 2) == 0 and not bp.can_add(&"parts", 1), "Full backpack strictly rejects new item types")
	_assert(bp.add_item(&"wood", 1) == 0, "Full backpack strictly rejects overflow beyond max_stack")
	_assert(bp.remove_item(&"crowbar", 1) == 1 and bp.get_used_slots() == 2, "Removing crowbar frees 1 slot cleanly")
	_assert(bp.add_item(&"parts", 5) == 4 and bp.get_item_count(&"parts") == 4 and bp.get_used_slots() == 3, "Adding 5 parts into 1 free slot caps cleanly at max_stack=4")

	# =========================================================================
	# SECTION H: Phase 3A Night Scavenging Loop (Abandoned House 2F)
	# =========================================================================
	# Prepare packed backpack from shelter warehouse: 1 lockpick, 1 crowbar, 1 shovel
	var pack_bp := BackpackInventory.new(12)
	_assert(GameState.run_state.remove_item(&"lockpick", 1) and pack_bp.add_item(&"lockpick", 1) == 1, "Packed 1 lockpick from warehouse into night backpack")
	_assert(GameState.run_state.remove_item(&"crowbar", 1) and pack_bp.add_item(&"crowbar", 1) == 1, "Packed 1 crowbar from warehouse into night backpack")
	_assert(GameState.run_state.remove_item(&"shovel", 1) and pack_bp.add_item(&"shovel", 1) == 1, "Packed 1 shovel from warehouse into night backpack")
	var wood_warehouse_before_night: int = GameState.run_state.get_item_count(&"wood")
	var parts_warehouse_before_night: int = GameState.run_state.get_item_count(&"parts")

	# Enter Night 2 scavenging at Abandoned House (Katia guards shelter!)
	GameState.night_raid_roll_override = 0.15 # Deterministic guarded night repel scenario
	var entered_night: bool = main.enter_night_scavenge(
		&"pavle",
		&"abandoned_house",
		{&"pavle": &"scavenge", &"katia": &"guard"},
		pack_bp
	)
	await get_tree().process_frame
	_assert(entered_night and GameState.is_night_scavenge_active(), "Switched cleanly from Daytime Shelter into 3D Night Scavenging (Abandoned House)")
	_assert(rain != null and rain.visible and rain.emitting, "Rain starts outside the night location")
	var night_pack := GameState.get_selected_survivor().find_child("TravelPack", true, false) as MeshInstance3D
	_assert(night_pack != null and night_pack.visible, "The scavenger wears a pack at night")
	_assert(GameState.get_all_survivors().size() == 1 and GameState.selected_survivor_id == &"pavle", "Night scene spawns strictly the single chosen scavenger (Pavle)")
	_assert(GameState.night_minutes >= ShelterConstants.NIGHT_START_MINUTES and GameState.night_minutes < ShelterConstants.NIGHT_START_MINUTES + 2.0, "Night clock starts at 09:00 pm (%.1f min)" % GameState.night_minutes)

	var night_pavle: SurvivorAgent = GameState.get_survivor(&"pavle") as SurvivorAgent
	_assert(main.shelter_camera.is_focusing_node(night_pavle), "Night scene enables smooth camera follow on scavenger by default")
	var hero_light: Node = night_pavle.get_node_or_null("Visual/NightHeroFillLight")
	_assert(hero_light is OmniLight3D and (hero_light as OmniLight3D).visible, "Night scavenger activates soft local hero fill light under Visual")
	_assert(is_equal_approx(float(main.charcoal_overlay.get_shader_material().get_shader_parameter("u_night_mode")), 1.0), "Charcoal shader enables u_night_mode=1.0 during night scavenging")

	# Night camera drag-scout pauses follow, issuing a new move command resumes follow!
	var nd_p := InputEventMouseButton.new()
	nd_p.button_index = MOUSE_BUTTON_RIGHT
	nd_p.pressed = true
	nd_p.position = Vector2(500.0, 360.0)
	main.shelter_camera._unhandled_input(nd_p)
	var nd_m := InputEventMouseMotion.new()
	nd_m.position = Vector2(540.0, 360.0)
	main.shelter_camera._input(nd_m)
	var nd_r := InputEventMouseButton.new()
	nd_r.button_index = MOUSE_BUTTON_RIGHT
	nd_r.pressed = false
	nd_r.position = Vector2(540.0, 360.0)
	main.shelter_camera._input(nd_r)
	_assert(not main.shelter_camera.is_focusing(), "Night camera manual drag scouting temporarily disengages follow")
	# Simulate issuing a new move order in night scene via floor click at center porch
	var porch_screen: Vector2 = main.shelter_camera.unproject_position(Vector3(-6.2, 0.5, 0.0))
	main._on_floor_clicked(porch_screen, false)
	_assert(main.shelter_camera.is_focusing_node(night_pavle), "Issuing a new night move command smoothly resumes follow")

	# Room Fog of War & Door Peeking Verification
	var fog: RoomFogManager = main.room_fog_manager
	_assert(fog != null, "RoomFogManager active in night scene")
	var door_f0_west: InteriorDoor = GameState.get_interactable(&"ah_door_f0_west") as InteriorDoor
	var cab_hall: ScavengeCabinet = GameState.get_interactable(&"ah_cab_hall") as ScavengeCabinet
	_assert(fog.is_room_visible("ah_f0_porch"), "Starting porch room is VISIBLE")
	_assert(fog.get_room_visibility("ah_f0_hall") == RoomFogManager.RoomVis.UNEXPLORED, "Closed adjacent hall room starts UNEXPLORED behind fog")
	_assert(not fog.is_interactable_visible(cab_hall), "Cabinet inside fogged hall room hides its interaction bubble")
	_assert(fog.is_interactable_visible(door_f0_west), "Closed door bordering visible porch keeps its bubble accessible")

	# Verify closed night door exposes Open & Peek actions
	var closed_door_acts: Array[Dictionary] = door_f0_west.get_context_actions()
	var has_peek_act: bool = false
	for a in closed_door_acts:
		if a["id"] == &"peek":
			has_peek_act = true
	_assert(has_peek_act and closed_door_acts.size() == 2, "Closed night door provides Open + Peek multi-action choices")

	# Walk up and PEEK through ah_door_f0_west -> reveals ah_f0_hall temporarily!
	night_pavle.position = Vector3(-3.62, 0.0, 0.0)
	_assert(night_pavle.command_interact_with(door_f0_west, false, &"peek"), "Scavenger begins keyhole peeking at ah_door_f0_west")
	_step_world(0.2)
	_assert(night_pavle.is_peeking() and fog.is_room_visible("ah_f0_hall") and fog.is_interactable_visible(cab_hall), "Peeking through closed door clears fog on ah_f0_hall and exposes cabinet inside")

	# Stop peeking -> ah_f0_hall stays remembered as EXPLORED_DIM
	night_pavle.interrupt_current_task(false)
	_step_world(0.1)
	_assert(fog.get_room_visibility("ah_f0_hall") == RoomFogManager.RoomVis.EXPLORED_DIM and not fog.is_interactable_visible(cab_hall), "Ending peek returns closed room to EXPLORED_DIM memory state")

	# Verify LOCKED DOOR blocks navigation & unlocks with Lockpick (consuming 1 lockpick)!
	var door_f1_east: InteriorDoor = GameState.get_interactable(&"ah_door_f1_east") as InteriorDoor
	_assert(door_f1_east != null and door_f1_east.is_locked, "Attic door ah_door_f1_east starts LOCKED")
	var blocked_path: Array[NavGraph.PathSegment] = main.nav_graph.find_path(Vector3(0.0, 3.2, 0.0), Vector3(6.0, 3.2, 0.0))
	_assert(blocked_path.is_empty(), "Locked door ah_door_f1_east strictly blocks A* path into attic")

	var lock_door_acts: Array[Dictionary] = door_f1_east.get_context_actions()
	var has_lp_opt: bool = false
	var has_cb_opt: bool = false
	for a in lock_door_acts:
		if a["id"] == &"unlock_lockpick":
			has_lp_opt = true
		elif a["id"] == &"unlock_crowbar":
			has_cb_opt = true
	_assert(has_lp_opt and has_cb_opt, "Locked door shows both Lockpick and Crowbar options when both tools are in backpack")

	# Unlock attic door with Lockpick (consumes 1 lockpick!)
	night_pavle.position = Vector3(2.38, 3.2, 0.0)
	_assert(night_pavle.command_interact_with(door_f1_east, false, &"unlock_lockpick"), "Scavenger begins unlocking ah_door_f1_east with Lockpick")
	_step_world(2.4)
	_assert(not door_f1_east.is_locked and door_f1_east.is_open, "Lockpick unlocked and opened ah_door_f1_east")
	_assert(GameState.night_backpack.get_item_count(&"lockpick") == 0, "Using Lockpick consumed 1 lockpick from backpack")
	var unblocked_path: Array[NavGraph.PathSegment] = main.nav_graph.find_path(Vector3(0.0, 3.2, 0.0), Vector3(6.0, 3.2, 0.0))
	_assert(not unblocked_path.is_empty() and fog.is_room_visible("ah_f1_attic"), "Unlocking door unblocks NavGraph path and reveals ah_f1_attic")

	# Unlock LOCKED CABINET with Crowbar (reusable, NOT consumed!)
	var cab_locked: ScavengeCabinet = GameState.get_interactable(&"ah_cab_back_locked") as ScavengeCabinet
	_assert(cab_locked != null and cab_locked.is_locked, "Back room cabinet ah_cab_back_locked starts LOCKED")
	night_pavle.position = Vector3(6.2, 0.0, 0.0)
	_assert(night_pavle.command_interact_with(cab_locked, false, &"unlock_crowbar"), "Scavenger begins prying ah_cab_back_locked with Crowbar")
	_step_world(3.8)
	_assert(not cab_locked.is_locked and cab_locked.is_searched, "Crowbar unlocked & opened ah_cab_back_locked")
	_assert(GameState.night_backpack.get_item_count(&"crowbar") == 1, "Crowbar is reusable and remains in backpack after prying")
	_assert(main.shelter_hud.night_loot_panel.is_panel_open() and not GameState.is_clock_running(), "Opening NightLootPanel auto-pauses night clock")

	# Test bidirectional Container <-> Backpack transfer (take parts, then put 1 back to persist!)
	var taken_parts: int = GameState.transfer_container_to_backpack(&"ah_cab_back_locked", &"parts", 4)
	_assert(taken_parts == 4 and GameState.night_backpack.get_item_count(&"parts") == 4, "Transferred 4 parts from locked cabinet into night backpack")
	var put_back: int = GameState.transfer_backpack_to_container(&"ah_cab_back_locked", &"parts", 1)
	_assert(put_back == 1 and GameState.night_backpack.get_item_count(&"parts") == 3, "Put 1 part back from backpack into container (trade-off)")
	var remaining_in_locked_cab: int = int(GameState.run_state.get_world_container_loot(&"ah_cab_back_locked", &"abandoned_house").get("parts", 0))
	_assert(remaining_in_locked_cab == 3, "Container accurately retains leftover + put-back items (6 - 4 + 1 = 3 parts)")
	main.shelter_hud.night_loot_panel.close_panel()
	_assert(GameState.is_clock_running(), "Closing NightLootPanel resumes night clock")

	# Verify missing-tool disabled hint when backpack has neither lockpick nor crowbar
	var test_locked_cab := ScavengeCabinet.new()
	test_locked_cab.is_locked = true
	var saved_cb: int = GameState.night_backpack.remove_item(&"crowbar", 1)
	var no_tool_acts: Array[Dictionary] = test_locked_cab.get_context_actions()
	_assert(no_tool_acts.size() == 1 and not bool(no_tool_acts[0]["enabled"]) and String(no_tool_acts[0]["label"]).contains("撬锁器"), "Without lockpick/crowbar, locked interactable shows greyed '需要撬锁器或撬棍' hint")
	GameState.night_backpack.add_item(&"crowbar", saved_cb)
	test_locked_cab.free()

	# Clear night rubble with carried Shovel (fast!) and take wood into backpack
	var night_rubble: RubblePile = GameState.get_interactable(&"ah_rubble_porch") as RubblePile
	_assert(is_equal_approx(night_rubble.get_effective_duration(), ShelterConstants.RUBBLE_SHOVEL_DURATION), "Carrying Shovel in night backpack speeds up clearing night rubble")
	night_pavle.position = Vector3(-5.6, 0.0, 0.0)
	night_pavle.command_interact_with(night_rubble, false)
	_step_world(2.2)
	await get_tree().process_frame
	_assert(not is_instance_valid(night_rubble) and GameState.run_state.is_world_rubble_cleared(&"ah_rubble_porch", &"abandoned_house"), "Cleared night rubble recorded in visited_locations")
	if main.shelter_hud.night_loot_panel.is_panel_open():
		main.shelter_hud.night_loot_panel.close_panel()
	var taken_wood: int = GameState.transfer_container_to_backpack(&"ah_rubble_porch", &"wood", 4)
	_assert(taken_wood == 4, "Looted 4 wood from cleared night rubble into backpack")

	# Trigger RUN TO EXIT -> Pavle runs to nearest ExitZone -> evacuates back to Daytime Shelter DAY 3!
	var run_exit_ok: bool = main.command_run_to_exit()
	_assert(run_exit_ok, "RUN TO EXIT dispatched scavenger to nearest reachable ExitZone")
	_step_world(4.5)
	await get_tree().process_frame

	_assert(not GameState.is_night_scavenge_active() and GameState.run_state.day == 3, "Evacuating via RUN TO EXIT returned safely to Daytime Shelter on DAY 3")
	_assert(GameState.get_all_survivors().size() == 2 and main.room_fog_manager == null, "Daytime Shelter rebuilt cleanly with 2 survivors and zero night fog remnants")
	_assert(GameState.run_state.get_item_count(&"wood") == wood_warehouse_before_night + 4, "Scavenged wood (+4) merged into shelter public warehouse")
	_assert(GameState.run_state.get_item_count(&"parts") == parts_warehouse_before_night + 3, "Scavenged parts (+3) merged into shelter public warehouse")
	_assert(GameState.run_state.has_tool(&"crowbar") and GameState.run_state.has_tool(&"shovel"), "Reusable tools (Crowbar & Shovel) returned safely to warehouse")
	_assert(main.shelter_hud.overnight_panel.is_panel_open(), "Morning Summary Report modal presented after evacuation")

	var has_loot_summary: bool = false
	var has_defense_summary: bool = false
	for line in GameState.run_state.last_morning_report:
		if line.contains("拾荒收获"):
			has_loot_summary = true
		if line.contains("庇护所防卫"):
			has_defense_summary = true
	_assert(has_loot_summary and has_defense_summary, "Morning report summarizes both scavenging haul and guarded shelter defense")

	main.shelter_hud.overnight_panel.close_panel()
	GameState.finish_morning_transition()

	# =========================================================================
	# SECTION I: Cross-Night Persistence + JSON Save/Reload + 05:00 am Late Curfew + 3F Map
	# =========================================================================
	# 1) Reload strictly from JSON save and verify visited_locations survived serialization!
	_assert(main.reload_from_save(TMP_SAVE_PATH), "Reloaded Day 3 JSON save containing visited_locations")
	await get_tree().process_frame
	_assert(GameState.run_state.has_visited_location(&"abandoned_house"), "Reloaded JSON save preserves visited_locations['abandoned_house']")

	# Re-enter Abandoned House on Night 3 -> verify unlocked door, unlocked cabinet, leftover loot & cleared rubble persist!
	var revisit_bp := BackpackInventory.new(12)
	main.enter_night_scavenge(&"pavle", &"abandoned_house", {&"pavle": &"scavenge", &"katia": &"sleep_floor"}, revisit_bp)
	await get_tree().process_frame

	var revisit_door: InteriorDoor = GameState.get_interactable(&"ah_door_f1_east") as InteriorDoor
	var revisit_cab: ScavengeCabinet = GameState.get_interactable(&"ah_cab_back_locked") as ScavengeCabinet
	_assert(revisit_door != null and not revisit_door.is_locked, "Revisit Night 3: previously unlocked attic door stays unlocked")
	_assert(revisit_cab != null and not revisit_cab.is_locked and revisit_cab.is_searched, "Revisit Night 3: previously unlocked cabinet stays unlocked & searched")
	_assert(int(GameState.run_state.get_world_container_loot(&"ah_cab_back_locked", &"abandoned_house").get("parts", 0)) == 3, "Revisit Night 3: leftover + put-back items (3 parts) preserved accurately")
	_assert(GameState.get_interactable(&"ah_rubble_porch") == null, "Revisit Night 3: previously cleared rubble stays cleared")

	# 2) Verify 05:00 am Forced Late Evacuation + Unguarded Night Burglary!
	GameState.night_raid_roll_override = 0.10 # Force burglary because Katia slept on floor (unguarded!)
	var pavle_fatigue_before_late: float = GameState.run_state.get_survivor_state(&"pavle").fatigue
	var pavle_mood_before_late: float = GameState.run_state.get_survivor_state(&"pavle").mood
	GameState.night_minutes = ShelterConstants.NIGHT_END_MINUTES - 2.0
	_step_world(2.0, 0.1, true)
	await get_tree().process_frame

	_assert(not GameState.is_night_scavenge_active() and GameState.run_state.day == 4, "Hitting 05:00 am automatically triggers forced late evacuation to DAY 4")
	var pavle_after_late: SurvivorSurvivalState = GameState.run_state.get_survivor_state(&"pavle")
	_assert(pavle_after_late.fatigue > pavle_fatigue_before_late + 35.0 and pavle_after_late.mood < pavle_mood_before_late - 8.0, "Late forced return applies extra fatigue and mood penalty without soft-lock")
	var has_late_note: bool = false
	var has_theft_note: bool = false
	for line in GameState.run_state.last_morning_report:
		if line.contains("未能及时撤离"):
			has_late_note = true
		if line.contains("夜间遭窃"):
			has_theft_note = true
	_assert(has_late_note, "Morning report records 05:00 am late forced evacuation")
	_assert(has_theft_note, "Unguarded shelter triggers night theft report & loss")
	main.shelter_hud.overnight_panel.close_panel()
	GameState.finish_morning_transition()

	# 3) Verify 3-Story 'ruined_grocery' location loads, builds 3 floors, and navigates Floor 0 -> Floor 2 via Stairs + Ladder!
	# First also exercise OvernightPanel 3-stage UI flow (Assign -> CityMap -> Packing -> Back refund -> Close)
	var ov: OvernightPanel = main.shelter_hud.overnight_panel
	var wood_pre_ui: int = GameState.run_state.get_item_count(&"wood")
	ov.open_assignment(false)
	ov._assignments[&"katia"] = &"scavenge"
	ov._assignments[&"pavle"] = &"guard"
	ov._on_confirm_pressed() # Stage 0 -> Stage 1 (CITY_MAP)
	_assert(ov._stage == OvernightPanel.Stage.CITY_MAP, "OvernightPanel advances to City Map stage when a scavenger is assigned")
	ov._selected_location_id = &"ruined_grocery"
	ov._on_confirm_pressed() # Stage 1 -> Stage 2 (PACKING)
	_assert(ov._stage == OvernightPanel.Stage.PACKING, "OvernightPanel advances to Pre-Departure Backpack Packing stage")
	if GameState.run_state.remove_item(&"wood", 1):
		ov._packing_backpack.add_item(&"wood", 1)
	ov._on_back_pressed() # Stage 2 -> Stage 1 refunds packed items!
	_assert(ov._stage == OvernightPanel.Stage.CITY_MAP and GameState.run_state.get_item_count(&"wood") == wood_pre_ui, "Backing out of Packing stage cleanly returns all packed items to warehouse")
	ov.close_panel()

	var g_bp := BackpackInventory.new(10)
	_assert(main.enter_night_scavenge(&"katia", &"ruined_grocery", {&"katia": &"scavenge", &"pavle": &"guard"}, g_bp), "Entered 3-story Ruined Grocery location cleanly")
	await get_tree().process_frame
	_assert(main.nav_graph.floor_levels.size() == 3 and is_equal_approx(main.nav_graph.floor_levels[2], 6.4), "Ruined Grocery initializes 3-floor NavGraph (0.0, 3.2, 6.4)")
	var rg_door_w: InteriorDoor = GameState.get_interactable(&"rg_door_f0_west") as InteriorDoor
	main._on_interactable_bubble_activated(rg_door_w, false)
	_assert(main.shelter_hud.action_choice_popup.is_popup_open(), "Clicking closed night door opens ActionChoicePopup menu")
	main.shelter_hud.close_action_popup()
	var night_katia: SurvivorAgent = GameState.get_survivor(&"katia") as SurvivorAgent
	night_katia.position = Vector3(-1.5, 0.0, 0.0)
	_assert(night_katia.command_move_to(Vector3(0.5, 6.4, 0.0), true), "Katia plots 3-story route (Stairs F0->F1 + Ladder F1->F2)")
	# Include the survivor's current hunger penalty and allow for starting
	# and turning at the landings on this two-storey route.
	var grocery_time := Vector2(3.0, 3.2).length() / ShelterConstants.STAIR_RUN_SPEED
	grocery_time += 3.2 / ShelterConstants.LADDER_RUN_SPEED + 8.8 / ShelterConstants.RUN_SPEED
	_step_world(grocery_time / night_katia.get_move_speed_multiplier() + 0.7)
	_assert(night_katia.state == SurvivorAgent.State.IDLE and night_katia.position.distance_to(Vector3(0.5, 6.4, 0.0)) < 0.06, "Katia reached the destination on Floor 2 of Ruined Grocery")

	# =========================================================================
	# SECTION J: Phase 3B — 3-Tier Maps, Noise Waves, Hiding, 4-State NPC AI,
	#            COMBAT/Backstab, Real Survival Consequences & Cross-Night Persistence
	# =========================================================================

	# J1. Three-tier danger maps & Knife workshop crafting verification
	var all_locs: Array[Dictionary] = ScavengeLocationDatabase.get_all_locations()
	_assert(all_locs.size() == 9 and all_locs.size() == ScavengeLocationDatabase.LOCATION_ORDER.size(),
		"Every destination is registered in the county map")
	var loc_ah: Dictionary = ScavengeLocationDatabase.get_location(&"abandoned_house")
	var loc_rg: Dictionary = ScavengeLocationDatabase.get_location(&"ruined_grocery")
	var loc_oc: Dictionary = ScavengeLocationDatabase.get_location(&"occupied_clinic")
	_assert(int(loc_ah["danger_tier"]) == 0 and (loc_ah["npcs"] as Array).size() == 0, "Abandoned House configured as Tier 0 Safe (0 NPCs)")
	_assert(int(loc_rg["danger_tier"]) == 1 and (loc_rg["npcs"] as Array).size() == 1, "Ruined Grocery configured as Tier 1 Cautious (1 squatter)")
	_assert(int(loc_oc["danger_tier"]) == 2 and (loc_oc["npcs"] as Array).size() == 2, "Occupied Clinic configured as Tier 2 Hostile (2 armed raiders)")

	# Evacuate from Ruined Grocery back to Shelter so we can craft a Knife at SimpleWorkshop!
	main.complete_night_evacuation(false, false, TMP_SAVE_PATH, false)
	await get_tree().process_frame
	GameState.finish_morning_transition()

	GameState.run_state.add_item(&"wood", 4)
	GameState.run_state.add_item(&"parts", 8)
	var pavle_pre_craft_st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(&"pavle")
	pavle_pre_craft_st.fatigue = 15.0
	pavle_pre_craft_st.hunger = 15.0
	pavle_pre_craft_st.injury = 0.0
	pavle_pre_craft_st.mood = 72.0
	var day_pavle: SurvivorAgent = GameState.get_survivor(&"pavle") as SurvivorAgent
	day_pavle.position = Vector3(ShelterLayoutConfig.WORKSHOP_X, 0.0, 0.0)
	GameState.select_survivor(&"pavle")
	main._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"knife", 1)
	_step_world(3.5)
	_assert(GameState.run_state.has_tool(&"knife"), "Crafted Knife at SimpleWorkshop and stored in OUR THINGS")

	# J2. Enter High-Risk 'occupied_clinic' carrying Knife + Crowbar + Bandage
	var clinic_bp := BackpackInventory.new(12)
	_assert(GameState.run_state.remove_item(&"knife", 1) and clinic_bp.add_item(&"knife", 1) == 1, "Packed crafted Knife into night backpack")
	if GameState.run_state.remove_item(&"crowbar", 1):
		clinic_bp.add_item(&"crowbar", 1)
	var pavle_state_before_clinic: SurvivorSurvivalState = GameState.run_state.get_survivor_state(&"pavle")
	pavle_state_before_clinic.injury = 0.0
	pavle_state_before_clinic.mood = 72.0

	_assert(main.enter_night_scavenge(&"pavle", &"occupied_clinic", {&"pavle": &"scavenge", &"katia": &"guard"}, clinic_bp), "Entered 3-story high-risk Occupied Clinic cleanly")
	await get_tree().process_frame
	_assert(GameState.get_all_npcs().size() == 2, "Occupied Clinic spawned both hostile patrolling raiders")

	var clinic_pavle: SurvivorAgent = GameState.get_survivor(&"pavle") as SurvivorAgent
	var clinic_fog: RoomFogManager = main.room_fog_manager
	var wave_layer: SoundWaveLayer = main.shelter_hud.sound_wave_layer
	var guard1: NightNpcAgent = GameState.get_npc(&"oc_npc_guard_1") as NightNpcAgent
	var guard2: NightNpcAgent = GameState.get_npc(&"oc_npc_guard_2") as NightNpcAgent
	var oc_door_f0_w: InteriorDoor = GameState.get_interactable(&"oc_door_f0_west") as InteriorDoor
	var oc_alcove_f0: HidingAlcove = GameState.get_interactable(&"oc_hide_f0_lobby") as HidingAlcove
	_assert(guard1 != null and guard2 != null and oc_door_f0_w != null and oc_alcove_f0 != null, "Occupied Clinic guards, door, and HidingAlcove spawned cleanly")
	_assert(guard1.get_node_or_null("Visual") != null and oc_alcove_f0.get_node_or_null("Visual") != null, "NPC and HidingAlcove decouple visuals cleanly under Visual")

	# J3. Fog-of-War NPC occlusion + Iconic Behind-Wall Red Sound Waves + Keyhole Peek Reveal!
	clinic_pavle.position = Vector3(-6.2, 0.0, 0.0)
	clinic_fog.recompute_visibility()
	guard1.refresh_fog_visibility()
	_assert(not clinic_fog.is_room_visible("oc_f0_corridor"), "Adjacent corridor behind closed door starts fogged")
	_assert(not guard1.is_visible_in_fog and not guard1.get_visual_node().visible, "NPC in fogged room strictly hides its 3D Visual")

	wave_layer.clear_waves()
	_step_world(2.4)
	_assert(wave_layer.total_red_waves_emitted > 0, "Moving NPC behind fog wall generated iconic behind-wall RED sound wave events (count=%d)" % wave_layer.total_red_waves_emitted)
	_assert(not guard1.get_visual_node().visible, "NPC stays 3D-hidden while emitting behind-wall red waves")

	# Keyhole peek through oc_door_f0_west -> immediately reveals guard1's 3D Visual!
	guard1.position = Vector3(0.4, 0.0, 0.0)
	guard1.ai_state = NightNpcAgent.AiState.PATROL
	guard1.refresh_fog_visibility()
	_assert(not guard1.get_visual_node().visible, "Guard 1 confirmed hidden in corridor before peeking")
	clinic_pavle.position = Vector3(-3.42, 0.0, 0.0)
	_assert(clinic_pavle.command_interact_with(oc_door_f0_w, false, &"peek"), "Scavenger peeks through oc_door_f0_west")
	_step_world(0.15)
	_assert(clinic_fog.is_room_visible("oc_f0_corridor") and guard1.is_visible_in_fog and guard1.get_visual_node().visible, "Door keyhole peeking immediately reveals NPC 3D entity in adjacent room")
	clinic_pavle.interrupt_current_task(false)
	_step_world(0.1)
	_assert(not guard1.get_visual_node().visible, "Ending peek re-hides NPC in EXPLORED_DIM room")

	# J4. Player loud noise ripple + Noise attracting NPC into SUSPICIOUS & pushing closed door open!
	wave_layer.clear_waves()
	clinic_pavle.position = Vector3(-5.8, 0.0, 0.0)
	clinic_pavle.command_move_to(Vector3(-3.6, 0.0, 0.0), true) # Running emits loud 8.4m noise!
	_step_world(0.8)
	_assert(wave_layer.total_player_waves_emitted > 0, "Running player emits restrained grey-white ambient noise ripples (count=%d)" % wave_layer.total_player_waves_emitted)
	_assert(guard1.ai_state == NightNpcAgent.AiState.SUSPICIOUS, "Loud player noise within radius draws guard1 into SUSPICIOUS investigation state")
	# Hide inside HidingAlcove BEFORE guard1 opens the door and enters lobby!
	clinic_pavle.position = Vector3(oc_alcove_f0.position.x, 0.0, 0.0)
	_assert(clinic_pavle.command_interact_with(oc_alcove_f0, false), "Scavenger enters HidingAlcove out of enemy sight")
	_step_world(0.1)
	_assert(clinic_pavle.is_hiding() and clinic_pavle.is_hiding_undetected(), "Scavenger is cleanly hidden undetected in shadow alcove")

	# Step until guard1 walks to closed unlocked door, pushes it open, and walks right past alcove!
	_step_world(3.2)
	_assert(oc_door_f0_w.is_open, "Investigating SUSPICIOUS NPC pushed closed unlocked door open to check noise")
	# Place guard1 right in front of the alcove facing straight at the hidden scavenger
	guard1.position = Vector3(oc_alcove_f0.position.x + 1.1, 0.0, 0.0)
	guard1.facing_x = -1.0
	guard1.ai_state = NightNpcAgent.AiState.PATROL
	_step_world(0.4)
	_assert(not guard1.can_detect_player(clinic_pavle) and guard1.ai_state == NightNpcAgent.AiState.PATROL, "Patrolling NPC passing right in front of HidingAlcove does NOT detect hidden survivor")

	# J5. Frontal exposure -> HOSTILE + melee damage synced directly to SurvivorSurvivalState!
	clinic_pavle.interrupt_current_task(false) # Step out of shadow in plain sight!
	clinic_pavle.position = Vector3(-5.2, 0.0, 0.0)
	guard1.position = Vector3(-3.8, 0.0, 0.0)
	guard1.facing_x = -1.0
	guard1._attack_cooldown = 0.0
	_step_world(1.0)
	_assert(guard1.ai_state == NightNpcAgent.AiState.HOSTILE, "Frontal open exposure in visible connected room triggers HOSTILE pursuit")
	_assert(pavle_state_before_clinic.injury >= guard1.damage - 0.5, "Hostile melee hit writes real injury directly to SurvivorSurvivalState (injury=%.1f)" % pavle_state_before_clinic.injury)
	var injured_before_evac: float = pavle_state_before_clinic.injury

	# J6. COMBAT Mode toggle (KEY_Q), Weapon Cycling (KEY_E), Backstab High-Multiplier Takedown + LootBundle!
	_assert(not GameState.is_combat_mode(), "Night run starts in SCAVENGE mode")
	var q_ev := InputEventKey.new()
	q_ev.keycode = KEY_Q
	q_ev.pressed = true
	main._unhandled_key_input(q_ev)
	_assert(GameState.is_combat_mode(), "Pressing Q switches seamlessly into COMBAT mode")
	_assert(GameState.get_equipped_weapon_id() == &"knife", "Strongest carried weapon (Knife) auto-equipped in COMBAT mode")
	var e_ev := InputEventKey.new()
	e_ev.keycode = KEY_E
	e_ev.pressed = true
	main._unhandled_key_input(e_ev)
	_assert(GameState.get_equipped_weapon_id() != &"knife", "Pressing E cycles to next available melee weapon (%s)" % String(GameState.get_equipped_weapon_id()))
	GameState.set_equipped_weapon(&"knife")

	# Reset guard1 back to unaware PATROL facing right (+1.0), hide in alcove and ambush-backstab with Knife (40 * 3.0 = 120 dmg >= 90 hp)!
	guard1.ai_state = NightNpcAgent.AiState.PATROL
	guard1.hp = guard1.max_hp
	guard1.position = Vector3(oc_alcove_f0.position.x + 0.9, 0.0, 0.0)
	guard1.facing_x = 1.0 # Back turned!
	clinic_pavle.position = Vector3(oc_alcove_f0.position.x, 0.0, 0.0)
	clinic_pavle.command_interact_with(oc_alcove_f0, false)
	_step_world(0.1)
	_assert(clinic_pavle.is_backstab_opportunity(guard1), "Hiding in shadow / behind enemy registers high-multiplier backstab opportunity")

	_assert(clinic_pavle.command_attack_npc(guard1), "COMBAT attack command dispatched against guard1")
	_step_world(1.0)
	await get_tree().process_frame
	_assert(guard1.is_downed() and is_equal_approx(guard1.hp, 0.0), "Knife backstab ambush (3.0x = 120 dmg) downed 90 HP hostile guard in one strike")
	var guard_loot_cid := &"npc_loot_oc_npc_guard_1"
	var guard_bundle: LootBundle = GameState.get_interactable(StringName("loot_%s" % String(guard_loot_cid))) as LootBundle
	_assert(guard_bundle != null and GameState.run_state.has_world_container_loot(guard_loot_cid, &"occupied_clinic"), "Downed NPC spawned persistent lootable LootBundle on the floor")
	# Partially loot 1 bandage from downed guard, leaving meds/parts/knife inside to test persistence!
	var looted_from_guard: int = GameState.transfer_container_to_backpack(guard_loot_cid, &"bandage", 1)
	_assert(looted_from_guard == 1 and int(GameState.run_state.get_world_container_loot(guard_loot_cid, &"occupied_clinic").get("meds", 0)) == 1, "Partially looted downed NPC bundle while leaving remaining items behind")

	# Evacuate cleanly from Occupied Clinic -> auto-saves JSON with injured survivor + downed NPC + leftover drop pack!
	main.complete_night_evacuation(false, true, TMP_SAVE_PATH, false)
	await get_tree().process_frame
	GameState.finish_morning_transition()
	var pavle_home_st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(&"pavle")
	_assert(pavle_home_st.injury >= injured_before_evac - 0.5, "Combat injury persisted back to Daytime Shelter SurvivorSurvivalState (injury=%.1f)" % pavle_home_st.injury)
	var heal_after_night: Dictionary = GameState.use_item_on_survivor(&"bandage", &"pavle")
	_assert(heal_after_night["ok"] and pavle_home_st.injury < injured_before_evac - 10.0, "Wounded returning survivor healed cleanly in shelter with Bandage")

	# J7. Cross-Night NPC & Loot Pack Persistence across SaveManager JSON Reload!
	_assert(main.reload_from_save(TMP_SAVE_PATH), "Reloaded JSON save containing Phase 3B NPC downed state & dynamic loot bundles")
	await get_tree().process_frame
	var clinic_revisit_bp := BackpackInventory.new(12)
	_assert(main.enter_night_scavenge(&"pavle", &"occupied_clinic", {&"pavle": &"scavenge", &"katia": &"guard"}, clinic_revisit_bp), "Re-entered Occupied Clinic after JSON save/reload")
	await get_tree().process_frame
	var rev_g1: NightNpcAgent = GameState.get_npc(&"oc_npc_guard_1") as NightNpcAgent
	var rev_g2: NightNpcAgent = GameState.get_npc(&"oc_npc_guard_2") as NightNpcAgent
	var rev_bundle: LootBundle = GameState.get_interactable(StringName("loot_%s" % String(guard_loot_cid))) as LootBundle
	_assert(rev_g1 != null and rev_g1.is_downed(), "Revisit after JSON reload: downed guard1 stays DOWNED")
	_assert(rev_g2 != null and not rev_g2.is_downed(), "Revisit after JSON reload: unharmed guard2 stays ALIVE & patrolling")
	_assert(rev_bundle != null and int(GameState.run_state.get_world_container_loot(guard_loot_cid, &"occupied_clinic").get("meds", 0)) == 1, "Revisit after JSON reload: downed NPC loot pack & remaining items fully preserved")
	main.complete_night_evacuation(false, false, TMP_SAVE_PATH, false)
	await get_tree().process_frame
	GameState.finish_morning_transition()

	# J8. Cautious Squatter (Ruined Grocery): ALERT Warning -> Harm/Kill triggers Moral Guilt mood drop & Morning Report!
	var rg_bp2 := BackpackInventory.new(12)
	rg_bp2.add_item(&"knife", 1)
	var pavle_st_moral: SurvivorSurvivalState = GameState.run_state.get_survivor_state(&"pavle")
	pavle_st_moral.mood = 80.0
	pavle_st_moral.injury = 0.0
	_assert(main.enter_night_scavenge(&"pavle", &"ruined_grocery", {&"pavle": &"scavenge", &"katia": &"guard"}, rg_bp2), "Entered Ruined Grocery to verify cautious squatter AI & moral guilt")
	await get_tree().process_frame
	var rg_pavle: SurvivorAgent = GameState.get_survivor(&"pavle") as SurvivorAgent
	var squatter: NightNpcAgent = GameState.get_npc(&"rg_npc_squatter") as NightNpcAgent
	var rg_door_f1_w: InteriorDoor = GameState.get_interactable(&"rg_door_f1_west") as InteriorDoor
	rg_door_f1_w.is_open = true
	main.room_fog_manager.recompute_visibility()
	rg_pavle.position = Vector3(-3.2, 3.2, 0.0)
	squatter.position = Vector3(-5.2, 3.2, 0.0)
	squatter.facing_x = 1.0
	_step_world(0.25)
	_assert(squatter.ai_state == NightNpcAgent.AiState.ALERT, "Cautious squatter enters ALERT warning state (not instant lethal attack) upon spotting intruder")

	# Attacking & killing non-hostile squatter drops mood severely and adds moral guilt note!
	var mood_before_guilt: float = pavle_st_moral.mood
	GameState.set_night_action_mode(GameState.NightActionMode.COMBAT)
	GameState.set_equipped_weapon(&"knife")
	squatter.receive_player_attack(120.0, true, "匕首", rg_pavle)
	_assert(squatter.is_downed() and pavle_st_moral.mood <= mood_before_guilt - 20.0, "Killing cautious squatter inflicts severe mood drop (%.1f -> %.1f)" % [mood_before_guilt, pavle_st_moral.mood])
	var moral_report: Array[String] = main.complete_night_evacuation(false, false, TMP_SAVE_PATH, false)
	await get_tree().process_frame
	var has_guilt_diary: bool = false
	for line in moral_report:
		if line.contains("良心谴责"):
			has_guilt_diary = true
	_assert(has_guilt_diary, "Morning report records moral guilt diary entry after killing cautious squatter")
	GameState.finish_morning_transition()

	# J9. Scavenger Death in Combat (safe night end, death diary, 1 survivor left) + All-Lost Game Over Memorial & Restart!
	var death_bp := BackpackInventory.new(12)
	death_bp.add_item(&"meds", 2)
	var katia_st_grief: SurvivorSurvivalState = GameState.run_state.get_survivor_state(&"katia")
	katia_st_grief.mood = 68.0
	var katia_mood_pre_grief: float = katia_st_grief.mood
	_assert(main.enter_night_scavenge(&"pavle", &"occupied_clinic", {&"pavle": &"scavenge", &"katia": &"sleep_bed"}, death_bp), "Entered night run to test fatal combat death transition")
	await get_tree().process_frame
	# Fatal damage to Pavle -> safely triggers death transition back to Day Shelter with NO soft-lock!
	GameState.apply_damage_to_night_scavenger(150.0, "武装掠夺者")
	await get_tree().process_frame
	_assert(not GameState.is_night_scavenge_active(), "Fatal night injury cleanly ended night scavenge without soft-lock")
	_assert(not GameState.run_state.get_survivor_state(&"pavle").is_alive, "Fallen scavenger marked is_alive=false in RunState")
	_assert(GameState.get_all_survivors().size() == 1 and GameState.get_survivor(&"katia") != null, "Daytime Shelter rebuilt with strictly the 1 surviving member (Katia)")
	var has_death_diary: bool = false
	for line in GameState.run_state.last_morning_report:
		if line.contains("阵亡"):
			has_death_diary = true
	_assert(has_death_diary, "Morning report clearly records fallen survivor's death diary")
	_assert(GameState.run_state.get_survivor_state(&"katia").mood < katia_mood_pre_grief, "Surviving teammate suffers grief mood drop upon companion death")
	main.shelter_hud.overnight_panel.close_panel()
	GameState.finish_morning_transition()

	# Now send the last surviving member (Katia) out and let her perish -> Game Over Memorial + Restart!
	var last_bp := BackpackInventory.new(10)
	_assert(main.enter_night_scavenge(&"katia", &"occupied_clinic", {&"katia": &"scavenge"}, last_bp), "Sent last surviving member out to verify All-Lost Game Over flow")
	await get_tree().process_frame
	GameState.apply_damage_to_night_scavenger(150.0, "武装掠夺者")
	await get_tree().process_frame
	_assert(not GameState.run_state.has_any_alive_survivor(), "All survivors now recorded deceased")
	_assert(main.shelter_hud.story.is_panel_open(), "Final loss starts a skippable memorial")
	main.shelter_hud.story.skip()
	_assert(main.shelter_hud.overnight_panel.is_panel_open() and main.shelter_hud.overnight_panel._stage == OvernightPanel.Stage.GAME_OVER, "All-Lost death cleanly presents Game Over Memorial panel")
	_assert(main.shelter_hud.epilogue_panel.is_panel_open() and not main.shelter_hud.epilogue_panel.is_victory_shown() and not main.shelter_hud.epilogue_panel._endless_btn.visible, "All-Lost death displays Polaroid EpiloguePanel in defeat mode without Endless button")
	# Click Restart button -> starts fresh Day 1 run cleanly!
	main.shelter_hud.overnight_panel._on_confirm_pressed()
	await get_tree().process_frame
	_assert(GameState.run_state.day == 1 and GameState.run_state.get_alive_survivor_ids().size() == 2 and GameState.get_all_survivors().size() == 2, "Restart from Game Over Memorial cleanly resets to fresh Day 1 with 2 alive survivors")

	# =========================================================================
	# SECTION K: Phase 4 — Front Door Barter Scale (Trader Franko) & Dusk Departure
	# =========================================================================
	main.start_new_run(ShelterConstants.DEFAULT_CEASEFIRE_DAYS)
	main.shelter_hud.story.skip()
	await get_tree().process_frame

	var front_door: FrontDoorVisitor = GameState.get_interactable(ShelterLayoutConfig.FRONT_DOOR_ID) as FrontDoorVisitor
	_assert(front_door != null and not front_door.can_interact() and not front_door.should_show_bubble(), "FrontDoorVisitor hides bubble when no visitor is knocking on Day 1")
	_assert(front_door.get_node_or_null("Visual/VisitorVisual") != null and not (front_door.get_node("Visual/VisitorVisual") as Node3D).visible, "Exterior greybox visitor silhouette is hidden before knock arrives")

	# Advance cleanly to Day 2 (regular Franko day) & trigger 09:30 am knock via daytime clock!
	GameState.settle_overnight_and_advance_day({&"pavle": &"sleep_floor", &"katia": &"sleep_floor"}, false, TMP_SAVE_PATH, false)
	GameState.finish_morning_transition()
	_assert(GameState.run_state.day == 2 and String(GameState.run_state.visitor_state.get("event_id", "")) == "trader_franko", "Day 2 schedules Wandering Trader Franko at the front door")
	GameState.run_state.day_minutes = ShelterConstants.VISITOR_ARRIVE_MINUTES - 5.0
	_step_world(2.0, 0.1, true)
	_assert(GameState.has_active_front_door_visitor() and front_door.can_interact() and front_door.should_show_bubble(), "Daytime clock reaching 09:30 am triggers Franko's front-door knock & interaction bubble")
	_assert((front_door.get_node("Visual/VisitorVisual") as Node3D).visible, "Greybox visitor figure appears outside front door when knocking")

	# Send Katia (善于交涉) to open the front door -> opens TradePanel & auto-pauses clock
	var k_p4: SurvivorAgent = GameState.get_survivor(&"katia") as SurvivorAgent
	var p_p4: SurvivorAgent = GameState.get_survivor(&"pavle") as SurvivorAgent
	k_p4.position = Vector3(-7.9, 0.0, 0.0)
	GameState.select_survivor(&"katia")
	_assert(k_p4.command_interact_with(front_door, false), "Selected survivor dispatched to answer front door")
	_step_world(1.0)
	_assert(main.shelter_hud.trade_panel.is_panel_open() and not GameState.is_clock_running(), "Answering Trader Franko opens TradePanel and auto-pauses daytime clock")
	_assert(GameState.get_active_trade_negotiation_bonus() > 1.05, "Katia answering Franko applies negotiation bonus")

	# Pure Barter Scale Verification: under-offer rejected, fair offer succeeds & swaps stocks cleanly!
	GameState.run_state.add_item(&"parts", 12)
	GameState.run_state.add_item(&"cooked_food", 3)
	var meds_before_trade: int = GameState.run_state.get_item_count(&"meds")
	var wood_before_trade: int = GameState.run_state.get_item_count(&"wood")
	var bad_trade: Dictionary = GameState.execute_barter_trade({"wood": 1}, {"meds": 1}, &"katia")
	_assert(not bool(bad_trade["ok"]) and GameState.run_state.get_item_count(&"meds") == meds_before_trade and GameState.run_state.get_item_count(&"wood") == wood_before_trade, "Barter scale strictly rejects under-valued offer (wood x1 for meds x1) without altering inventory")

	var eval_close: Dictionary = DayEventDatabase.evaluate_barter_offer({"parts": 5}, {"meds": 1}, "normal", 1.0)
	_assert(not bool(eval_close["acceptable"]) and String(eval_close["tier"]) == "close", "Close-but-insufficient barter offer evaluates to 'close' and stays blocked")

	var trader_meds_before: int = int(GameState.run_state.visitor_state["trader_stock"].get("meds", 0))
	var cooked_before_trade: int = GameState.run_state.get_item_count(&"cooked_food")
	var good_trade: Dictionary = GameState.execute_barter_trade({"cooked_food": 2}, {"meds": 1}, &"katia")
	_assert(bool(good_trade["ok"]), "Fair/generous barter offer accepted and committed cleanly")
	_assert(GameState.run_state.get_item_count(&"meds") == meds_before_trade + 1 and GameState.run_state.get_item_count(&"cooked_food") == cooked_before_trade - 2, "Barter swap accurately credited meds +1 and deducted cooked_food -2 in OUR THINGS")
	_assert(int(GameState.run_state.visitor_state["trader_stock"].get("meds", 0)) == trader_meds_before - 1, "Barter swap accurately updated Franko's remaining trader_stock")
	_assert(GameState.run_state.get_survivor_state(&"katia").get_stat("trades_done") >= 1, "Completed barter recorded in survivor biography history")
	main.shelter_hud.trade_panel.close_panel()
	_assert(GameState.is_clock_running(), "Closing TradePanel resumes daytime clock")

	# Verify unanswered/remaining visitor departs automatically at dusk (18:30 pm = 1110 min)
	GameState.run_state.day_minutes = ShelterConstants.VISITOR_LEAVE_MINUTES - 4.0
	_step_world(2.0, 0.1, true)
	_assert(not GameState.has_active_front_door_visitor() and String(GameState.run_state.visitor_state.get("status", "")) == "left", "Front-door visitor automatically departs when dusk arrives")

	# =========================================================================
	# SECTION L: Phase 4 — 3rd Survivor Recruitment (Bruno), Neighbor Moral Dilemmas,
	#            Delayed Gift Queue & Away-Help Mission
	# =========================================================================
	# L1. Day 3 -> Stray Survivor Bruno knocks -> Accept -> Dynamic 3rd Survivor + KEY_3 + 3-way concurrency!
	GameState.settle_overnight_and_advance_day({&"pavle": &"sleep_floor", &"katia": &"sleep_floor"}, false, TMP_SAVE_PATH, false)
	GameState.finish_morning_transition()
	_assert(GameState.run_state.day == 3 and String(GameState.run_state.visitor_state.get("event_id", "")) == "recruit_bruno", "Day 3 schedules stray survivor Bruno recruitment knock")
	GameState.force_trigger_daily_visitor()
	GameState.answer_front_door(&"pavle")
	_assert(main.shelter_hud.visitor_event_panel.is_panel_open(), "Answering Bruno opens VisitorEventPanel")
	main.shelter_hud.visitor_event_panel._commit_choice(true)
	await get_tree().process_frame

	_assert(GameState.run_state.has_survivor_in_roster(&"bruno") and GameState.get_all_survivors().size() == 3, "Recruiting Bruno dynamically spawns 3rd controllable SurvivorAgent in shelter")
	_assert(main.shelter_hud._switcher_panel._card_order.size() == 3, "SurvivorSwitcherPanel renders all 3 monochrome survivor cards")
	var key3 := InputEventKey.new()
	key3.keycode = KEY_3
	key3.pressed = true
	main._unhandled_key_input(key3)
	_assert(GameState.selected_survivor_id == &"bruno", "Pressing KEY_3 cleanly selects recruited 3rd survivor (Bruno)")

	# Verify 3-way concurrent movement without interference!
	var bruno: SurvivorAgent = GameState.get_survivor(&"bruno") as SurvivorAgent
	p_p4.position = Vector3(-4.0, 0.0, 0.0)
	k_p4.position = Vector3(-4.0, 3.2, 0.0)
	bruno.position = Vector3(1.0, 0.0, 0.0)
	_assert(p_p4.command_move_to(Vector3(-1.5, 0.0, 0.0), false) and k_p4.command_move_to(Vector3(-1.5, 3.2, 0.0), false) and bruno.command_move_to(Vector3(3.5, 0.0, 0.0), false), "All 3 survivors accept independent movement orders concurrently")
	_step_world(0.5)
	_assert(p_p4.state == SurvivorAgent.State.MOVING and k_p4.state == SurvivorAgent.State.MOVING and bruno.state == SurvivorAgent.State.MOVING, "All 3 survivors run concurrently in real time")
	p_p4.interrupt_current_task(false)
	k_p4.interrupt_current_task(false)
	bruno.interrupt_current_task(false)

	# L2. Neighbor Mother Borrows Meds -> Accept consumes meds, boosts mood, queues delayed gift for Day +2!
	GameState.run_state.add_item(&"meds", 2)
	var meds_pre_help: int = GameState.run_state.get_item_count(&"meds")
	var mood_pre_help: float = GameState.run_state.get_survivor_state(&"pavle").mood
	GameState.force_trigger_daily_visitor("neighbor_mother_meds")
	var help_res: Dictionary = GameState.resolve_visitor_event(true, &"pavle")
	_assert(bool(help_res["ok"]) and GameState.run_state.get_item_count(&"meds") == meds_pre_help - 1, "Helping neighbor mother deducts meds x1")
	_assert(GameState.run_state.get_survivor_state(&"pavle").mood > mood_pre_help + 5.0, "Helping neighbor significantly boosts team mood")
	_assert(GameState.run_state.pending_gifts.size() == 1 and int(GameState.run_state.pending_gifts[0]["deliver_day"]) == GameState.run_state.day + 2, "Helping neighbor queues delayed thank-you gift for Day +2")

	# Verify declining a neighbor dilemma preserves supplies but lowers mood
	var food_pre_refuse: int = GameState.run_state.get_item_count(&"cooked_food")
	var mood_pre_refuse: float = GameState.run_state.get_survivor_state(&"pavle").mood
	GameState.force_trigger_daily_visitor("neighbor_elder_food")
	var ref_res: Dictionary = GameState.resolve_visitor_event(false, &"pavle")
	_assert(bool(ref_res["ok"]) and GameState.run_state.get_item_count(&"cooked_food") == food_pre_refuse and GameState.run_state.get_survivor_state(&"pavle").mood < mood_pre_refuse - 4.0, "Declining neighbor keeps inventory intact but inflicts team mood drop")

	# L3. Away-Help Neighbor Mission -> Katia leaves until 18:30 pm and returns with reward loot!
	var wood_pre_away: int = GameState.run_state.get_item_count(&"wood")
	GameState.force_trigger_daily_visitor("neighbor_haul_help")
	var away_res: Dictionary = GameState.resolve_visitor_event(true, &"pavle", &"katia")
	_assert(bool(away_res["ok"]) and GameState.run_state.is_survivor_away_helping(&"katia") and not k_p4.visible, "Sending Katia on daytime neighbor-help hides her 3D node and marks her away")
	GameState.run_state.day_minutes = ShelterConstants.AWAY_HELPER_RETURN_MINUTES - 3.0
	_step_world(1.5, 0.1, true)
	_assert(not GameState.run_state.is_survivor_away_helping(&"katia") and k_p4.visible and GameState.run_state.get_item_count(&"wood") == wood_pre_away + 5, "Away helper automatically returns at 18:30 pm with full reward loot (+5 wood etc.)")

	# Advance 2 days (Day 3 -> Day 4 -> Day 5) -> verify Delayed Gift arrives automatically on Day 5!
	GameState.settle_overnight_and_advance_day({&"pavle": &"sleep_floor", &"katia": &"sleep_floor", &"bruno": &"sleep_floor"}, false, TMP_SAVE_PATH, false)
	GameState.finish_morning_transition()
	GameState.settle_overnight_and_advance_day({&"pavle": &"sleep_floor", &"katia": &"sleep_floor", &"bruno": &"sleep_floor"}, false, TMP_SAVE_PATH, false)
	GameState.finish_morning_transition()
	_assert(GameState.run_state.day == 5 and String(GameState.run_state.visitor_state.get("event_id", "")) == "delayed_gift", "Delayed thank-you gift from Day 3 matures automatically on Day 5")
	var cooked_pre_gift: int = GameState.run_state.get_item_count(&"cooked_food")
	GameState.force_trigger_daily_visitor()
	GameState.resolve_visitor_event(true, &"pavle")
	_assert(GameState.run_state.get_item_count(&"cooked_food") == cooked_pre_gift + 2 and GameState.run_state.pending_gifts.is_empty(), "Accepting delayed gift deposits reward items (+2 cooked_food) and clears gift queue")

	# =========================================================================
	# SECTION M: Phase 4 — Cold Wave + Heater, Rainwater Collector + Filter,
	#            Wall Breach Patching + Home Defense, & Wartime Radio
	# =========================================================================
	# Day 5 is inside standard Cold Wave (Days 5..9)!
	main._sync_daytime_weather_visuals()
	_assert(GameState.run_state.is_cold_wave_day() and main.weather_atmosphere.is_cold_wave_active(), "Cold wave Day 5 activates cold-wave schedule and WebGL2-safe CPUParticles3D snowfall")
	var cold_indoor_unheated: float = GameState.run_state.get_indoor_temperature()
	_assert(cold_indoor_unheated < ShelterConstants.COLD_DANGER_TEMP_C, "Unheated shelter indoor temperature drops below 10°C during cold wave (+%.1f°C)" % cold_indoor_unheated)

	# M1. Build SimpleHeater -> fuel it -> indoor temp rises safely above 10°C!
	for sid_rst in [&"pavle", &"katia", &"bruno"]:
		var st_rst: SurvivorSurvivalState = GameState.run_state.get_survivor_state(sid_rst)
		if st_rst != null:
			st_rst.hunger = 15.0
			st_rst.fatigue = 15.0
			st_rst.injury = 0.0
			st_rst.mood = 72.0
	GameState.run_state.add_item(&"wood", 30)
	GameState.run_state.add_item(&"parts", 30)
	GameState.run_state.add_item(&"fuel", 6)
	p_p4.position = Vector3(-6.0, 0.0, 0.0)
	var h_site: ConstructionSite = main.place_facility_on_slot(&"slot_g_left", &"simple_heater", p_p4)
	_assert(h_site != null, "Placed SimpleHeater construction site on slot_g_left")
	_step_world(4.5)
	await get_tree().process_frame
	var heater: SimpleHeater = GameState.get_interactable(&"heater_slot_g_left") as SimpleHeater
	_assert(heater != null and heater.get_node_or_null("Visual") != null, "SimpleHeater built and decoupled cleanly under Visual")
	p_p4.command_interact_with(heater, false, &"add_fuel_2")
	_step_world(1.5)
	var heated_indoor: float = GameState.run_state.get_indoor_temperature()
	_assert(heater.is_burning() and heated_indoor >= cold_indoor_unheated + 8.0 and heated_indoor >= ShelterConstants.COLD_DANGER_TEMP_C, "Fueling SimpleHeater raises indoor temp dramatically (+%.1f°C -> +%.1f°C)" % [cold_indoor_unheated, heated_indoor])

	# Verify overnight with lit heater keeps survivors warm (no cold sickness), vs unheated cold sickness!
	var pavle_ill_pre_warm: float = GameState.run_state.get_survivor_state(&"pavle").illness
	var warm_report: Array[String] = GameState.settle_overnight_and_advance_day({&"pavle": &"sleep_floor", &"katia": &"sleep_floor", &"bruno": &"sleep_floor"}, false, TMP_SAVE_PATH, false)
	GameState.finish_morning_transition()
	var has_heater_warm_line: bool = false
	for l in warm_report:
		if l.contains("暖炉供暖"):
			has_heater_warm_line = true
	_assert(has_heater_warm_line and GameState.run_state.get_survivor_state(&"pavle").illness <= pavle_ill_pre_warm + 6.0, "Overnight lit heater prevents cold sickness and logs heating confirmation")

	# Extinguish heater & check cold wave overnight sickness on Day 6!
	GameState.run_state.set_facility_state(&"slot_g_left", {"fuel": 0.0})
	var pavle_ill_pre_cold: float = GameState.run_state.get_survivor_state(&"pavle").illness
	var cold_report: Array[String] = GameState.settle_overnight_and_advance_day({&"pavle": &"sleep_floor", &"katia": &"sleep_floor", &"bruno": &"sleep_floor"}, false, TMP_SAVE_PATH, false)
	GameState.finish_morning_transition()
	var has_cold_warn_line: bool = false
	for l in cold_report:
		if l.contains("严寒侵袭"):
			has_cold_warn_line = true
	_assert(has_cold_warn_line and GameState.run_state.get_survivor_state(&"pavle").illness >= pavle_ill_pre_cold + 12.0, "Unheated freezing overnight (<10°C) triggers cold sickness spike and morning diary warning")

	# Rest survivors before testing filter craft / collector / radio / breaches at normal work speed
	for sid_rst2 in [&"pavle", &"katia", &"bruno"]:
		var st_rst2: SurvivorSurvivalState = GameState.run_state.get_survivor_state(sid_rst2)
		if st_rst2 != null:
			st_rst2.hunger = 15.0
			st_rst2.fatigue = 15.0
			st_rst2.illness = 0.0
			st_rst2.mood = 72.0

	# M2. Craft Filter + Build RainwaterCollector -> install filter -> advance daytime -> collect +4 water!
	p_p4.position = Vector3(ShelterLayoutConfig.WORKSHOP_X, 0.0, 0.0)
	GameState.select_survivor(&"pavle")
	main._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"filter", 1)
	_step_world(2.5)
	_assert(GameState.run_state.get_item_count(&"filter") >= 1, "Crafted Filter consumable at SimpleWorkshop")

	p_p4.position = Vector3(4.2, 0.0, 0.0)
	var rc_site: ConstructionSite = main.place_facility_on_slot(&"slot_g_right", &"rainwater_collector", p_p4)
	_assert(rc_site != null, "Placed RainwaterCollector construction site on slot_g_right")
	_step_world(5.0)
	await get_tree().process_frame
	var rain_col: RainwaterCollector = GameState.get_interactable(&"rain_slot_g_right") as RainwaterCollector
	_assert(rain_col != null and rain_col.get_node_or_null("Visual") != null, "RainwaterCollector built with Visual subtree")
	p_p4.command_interact_with(rain_col, false)
	_step_world(2.0)
	_assert(rain_col.is_collecting() and GameState.run_state.get_item_count(&"filter") == 0, "Installed Filter into RainwaterCollector and started passive collection")

	# Advance ~5.5 in-game hours (enough even at 70% cold-wave rate) -> fills cleanly to ready_water == 4!
	_step_world(48.0, 0.25, true)
	_assert(rain_col.get_ready_water() == ShelterConstants.RAINWATER_YIELD_PER_FILTER and not rain_col.is_collecting(), "RainwaterCollector accumulated %d clean water over daytime hours" % rain_col.get_ready_water())
	var water_pre_collect: int = GameState.run_state.get_item_count(&"water")
	p_p4.command_interact_with(rain_col, false)
	_step_world(1.8)
	_assert(GameState.run_state.get_item_count(&"water") == water_pre_collect + ShelterConstants.RAINWATER_YIELD_PER_FILTER and rain_col.get_ready_water() == 0, "Collecting RainwaterCollector deposits +4 clean water into OUR THINGS")

	# M3. Build RadioFacility -> tune -> 3-channel broadcast generated + team mood boosted!
	bruno.position = Vector3(-6.0, 3.2, 0.0)
	var rad_site: ConstructionSite = main.place_facility_on_slot(&"slot_u_left", &"radio", bruno)
	_assert(rad_site != null, "Placed RadioFacility construction site on slot_u_left")
	_step_world(4.0)
	await get_tree().process_frame
	var radio: RadioFacility = GameState.get_interactable(&"radio_slot_u_left") as RadioFacility
	_assert(radio != null and radio.get_node_or_null("Visual") != null, "RadioFacility built with Visual subtree")
	var mood_pre_radio: float = GameState.run_state.get_survivor_state(&"bruno").mood
	bruno.command_interact_with(radio, false)
	_step_world(2.2)
	var bcast: Dictionary = GameState.run_state.last_radio_broadcast
	_assert(main.shelter_hud.radio_panel.is_panel_open(), "Tuning Radio opens RadioPanel modal")
	_assert(not String(bcast.get("weather_body", "")).is_empty() and not String(bcast.get("market_body", "")).is_empty() and not String(bcast.get("war_body", "")).is_empty() and not String(bcast.get("community_body", "")).is_empty(), "All four county stations broadcast")
	_assert(GameState.run_state.get_survivor_state(&"bruno").mood > mood_pre_radio + 3.0, "First daily radio listen boosts team mood")
	_assert(radio.opens_modal_directly(), "Already-tuned radio opens broadcast modal directly for re-reading")
	main.shelter_hud.radio_panel.close_panel()

	# M4. Board up both Wall Breaches -> boosts defense score, indoor insulation & blocks unguarded raid roll!
	var def_before_patch: int = GameState.run_state.get_defense_score(false)
	var temp_before_patch: float = GameState.run_state.get_indoor_temperature()
	var breach1: WallBreach = GameState.get_interactable(&"breach_g_east") as WallBreach
	var breach2: WallBreach = GameState.get_interactable(&"breach_u_west") as WallBreach
	p_p4.position = Vector3(7.9, 0.0, 0.0)
	k_p4.position = Vector3(-7.9, 3.2, 0.0)
	_assert(p_p4.command_interact_with(breach1, false) and k_p4.command_interact_with(breach2, false), "Two survivors concurrently patch both exterior WallBreaches")
	_step_world(5.0)
	_assert(breach1.is_patched and breach2.is_patched and GameState.run_state.get_patched_breach_count() == 2, "Both wall breaches marked patched and showing nailed timber boards")
	_assert(GameState.run_state.get_defense_score(false) > def_before_patch + 30, "Sealing wall breaches substantially increases Home Defense Score (%d -> %d)" % [def_before_patch, GameState.run_state.get_defense_score(false)])
	_assert(GameState.run_state.get_indoor_temperature() > temp_before_patch, "Sealing wall breaches reduces cold draft and improves indoor temperature")

	# Verify raid roll = 0.35 (would steal if unpatched threshold=0.55, but blocked when patched threshold=0.19!)
	GameState.run_state.market_event_id = "normal"
	GameState.night_raid_roll_override = 0.35
	var sealed_def_line: String = GameState.resolve_night_home_defense({&"pavle": &"sleep_floor", &"katia": &"sleep_floor", &"bruno": &"sleep_floor"}, &"")
	_assert(not sealed_def_line.contains("夜间遭窃"), "Patched wall breaches protect unguarded shelter against mid-roll burglary (%s)" % sealed_def_line)
	GameState.night_raid_roll_override = -1.0

	# =========================================================================
	# SECTION N: Phase 4 — Full JSON Persistence Round-Trip + Legacy Save Compatibility
	# =========================================================================
	# Put rich live Phase 4 state into RunState before saving: heater fuel + mid-fill rainwater + pending gift
	GameState.add_heater_fuel(&"slot_g_left", 2.0, {})
	GameState.run_state.set_facility_state(&"slot_g_right", {"has_filter": true, "progress": 0.55, "ready_water": 0})
	GameState.run_state.pending_gifts.append({
		"deliver_day": GameState.run_state.day + 1,
		"source_title": "测试回礼",
		"message": "感谢相助",
		"items": {"bandage": 2},
	})
	var expected_trades_k: int = GameState.run_state.get_survivor_state(&"katia").get_stat("trades_done")
	var expected_breaches_p: int = GameState.run_state.get_survivor_state(&"pavle").get_stat("breaches_patched")
	_assert(SaveManager.save_run(GameState.run_state, TMP_SAVE_PATH), "Saved full Phase 4 RunState v4 JSON snapshot")

	_assert(main.reload_from_save(TMP_SAVE_PATH), "Reloaded full Phase 4 state strictly from JSON")
	await get_tree().process_frame
	_assert(GameState.get_all_survivors().size() == 3 and GameState.get_survivor(&"bruno") != null, "JSON reload restores dynamically recruited 3rd survivor (Bruno)")
	_assert(GameState.get_interactable(&"heater_slot_g_left") is SimpleHeater and absf((GameState.get_interactable(&"heater_slot_g_left") as SimpleHeater).get_fuel_level() - 2.0) < 0.05, "JSON reload restores SimpleHeater and exact fuel level (2.0)")
	var rel_rc: RainwaterCollector = GameState.get_interactable(&"rain_slot_g_right") as RainwaterCollector
	_assert(rel_rc != null and rel_rc.is_collecting() and absf(rel_rc.get_collection_progress() - 0.55) < 0.02, "JSON reload restores RainwaterCollector in-progress filter state (55%)")
	_assert(GameState.get_interactable(&"radio_slot_u_left") is RadioFacility and GameState.run_state.radio_listened_day == GameState.run_state.day, "JSON reload restores RadioFacility & daily listened state")
	_assert(GameState.run_state.get_patched_breach_count() == 2 and (GameState.get_interactable(&"breach_g_east") as WallBreach).is_patched, "JSON reload restores patched wall breaches & boarded visuals")
	_assert(GameState.run_state.pending_gifts.size() == 1 and int(GameState.run_state.pending_gifts[0]["items"]["bandage"]) == 2, "JSON reload restores delayed thank-you gift queue")
	_assert(GameState.run_state.get_survivor_state(&"katia").get_stat("trades_done") == expected_trades_k and GameState.run_state.get_survivor_state(&"pavle").get_stat("breaches_patched") == expected_breaches_p, "JSON reload restores per-survivor biography history stats")

	# Legacy v3 Save Backward Compatibility Test (all Phase 4 keys intentionally missing!)
	var legacy_json: String = JSON.stringify({
		"version": 3,
		"day": 4,
		"day_minutes": 420.0,
		"inventory": {"wood": 5, "water": 3},
		"survivors": {
			"pavle": {"survivor_id": "pavle", "hunger": 40.0, "fatigue": 30.0, "injury": 0.0, "illness": 0.0, "mood": 60.0, "is_alive": true},
			"katia": {"survivor_id": "katia", "hunger": 35.0, "fatigue": 35.0, "injury": 0.0, "illness": 0.0, "mood": 62.0, "is_alive": true},
		},
		"built_facilities": {"slot_g_left": "bed"},
	})
	var legacy_rs := RunState.new()
	_assert(legacy_rs.from_json(legacy_json) and legacy_rs.day == 4 and legacy_rs.ceasefire_target_day == ShelterConstants.DEFAULT_CEASEFIRE_DAYS and legacy_rs.get_roster_ids().size() == 2 and legacy_rs.patched_breaches.is_empty(), "Legacy v3 save missing all Phase 4 keys loads cleanly with safe defaults")

	# =========================================================================
	# SECTION O: Phase 4 — Configurable 6-Day Quick Campaign -> Ceasefire Victory
	#            Polaroid Epilogue Memoir -> Endless Mode Continuation!
	# =========================================================================
	main.start_new_run(ShelterConstants.QUICK_CEASEFIRE_DAYS)
	main.shelter_hud.story.skip()
	await get_tree().process_frame
	_assert(GameState.run_state.ceasefire_target_day == 6 and GameState.run_state.cold_wave_start_day == 3 and GameState.run_state.cold_wave_end_day == 5, "6-day Quick Campaign configures ceasefire_target_day=6 and cold wave Days 3..5")

	# Recruit Bruno & log deeds so Polaroid Epilogue showcases 3 dynamic cards!
	GameState.force_trigger_daily_visitor("recruit_bruno")
	GameState.resolve_visitor_event(true, &"pavle")
	await get_tree().process_frame
	GameState.record_survivor_stat(&"pavle", "neighbors_helped", 2)
	GameState.record_survivor_stat(&"katia", "trades_done", 3)

	# Jump to Day 6 dusk and settle final night -> Day 7 Dawn triggers Ceasefire Victory Epilogue!
	GameState.run_state.day = 6
	main._on_overnight_confirmed({&"pavle": &"sleep_floor", &"katia": &"sleep_floor", &"bruno": &"sleep_floor"})
	await get_tree().process_frame

	_assert(GameState.run_state.day == 7 and GameState.run_state.is_victory_reached() and GameState.run_state.campaign_outcome == "victory", "Surviving past Day 6 triggers Ceasefire Victory on Day 7 dawn")
	_assert(main.shelter_hud.story.is_panel_open(), "Ceasefire precedes the victory wall")
	main.shelter_hud.story.skip()
	_assert(main.shelter_hud.epilogue_panel.is_panel_open() and main.shelter_hud.epilogue_panel.is_victory_shown(), "Victory cleanly opens Polaroid EpiloguePanel memoir")
	_assert(main.shelter_hud.epilogue_panel._polaroid_row.get_child_count() == 3, "Victory Epilogue renders 3 tilted B&W Polaroid cards for the full 3-survivor roster")
	_assert(main.shelter_hud.epilogue_panel._endless_btn.visible, "Victory Epilogue presents '进入无尽生存模式' continuation button")

	# Click Endless Mode button -> continues playing past Day 7 without re-triggering victory!
	main.shelter_hud.epilogue_panel._endless_btn.pressed.emit()
	await get_tree().process_frame
	_assert(GameState.run_state.endless_mode and GameState.run_state.campaign_outcome.is_empty() and not main.shelter_hud.epilogue_panel.is_panel_open(), "Entering Endless Mode closes Epilogue and resumes shelter gameplay")
	_assert(main.shelter_hud._day_top_bar._temp_label.text.ends_with("°C"), "DayTopBar renders live indoor temperature readout (%s)" % main.shelter_hud._day_top_bar._temp_label.text)
	_assert(main.shelter_hud._day_top_bar._day_info_lbl.text.contains("无尽生存"), "DayTopBar switches campaign banner cleanly to Endless Mode")
	main._on_overnight_confirmed({&"pavle": &"sleep_floor", &"katia": &"sleep_floor", &"bruno": &"sleep_floor"})
	await get_tree().process_frame
	_assert(GameState.run_state.day == 8 and not main.shelter_hud.epilogue_panel.is_panel_open() and main.shelter_hud.overnight_panel._stage == OvernightPanel.Stage.MORNING, "Endless Mode advances to Day 8 morning report cleanly without re-triggering victory epilogue")
	main.shelter_hud.overnight_panel.close_panel()
	GameState.finish_morning_transition()

	# =========================================================================
	# SECTION P: Phase 5 — Audio Framework, Bus Layout, Settings Persistence,
	#            Bundled Open-Source Simplified Chinese Font Verification
	# =========================================================================
	# P1. Bundled Open-Source Simplified Chinese FontFile (Web-safe, zero SystemFont dependency!)
	var bundled_font: FontFile = ChalkIcons.get_bundled_font()
	_assert(bundled_font != null, "Bundled open-source Simplified Chinese FontFile loaded from res://assets/fonts/NotoSansSC-Regular-Subset.otf")
	var phase5_probe_chars: Array[int] = [
		0x5E87, # 庇
		0x6742, # 杂
		0x64AC, # 撬
		0x5BD2, # 寒
		0x505C, # 停
		0x7089, # 炉
		0x8FDC, # 远
		0x7A33, # 稳
		0x68CD, # 棍
		0x5315, # 匕
		0x6F5C, # 潜
		0x88AD, # 袭
		0x8BCA, # 诊
		0x97F3, # 音
		0x9759, # 静
	]
	var bundled_covers_all: bool = bundled_font != null
	if bundled_font != null:
		for probe_cp in phase5_probe_chars:
			if not bundled_font.has_char(probe_cp):
				bundled_covers_all = false
				break
	_assert(bundled_covers_all, "Bundled FontFile directly covers all key Simplified Chinese glyphs (庇/杂/撬/寒/停/炉/远/稳/棍/匕/潜/袭/诊/音/静) without relying on OS SystemFont")

	# P2. AudioManager 4-Bus Layout & Full Asset Catalog Verification
	_assert(AudioManager != null, "AudioManager Autoload initialized")
	var bus_ok: bool = true
	for bname in AudioManager.ALL_BUSES:
		var bidx: int = AudioServer.get_bus_index(bname)
		if bidx < 0:
			bus_ok = false
		elif bname != AudioManager.BUS_MASTER and AudioServer.get_bus_send(bidx) != String(AudioManager.BUS_MASTER):
			bus_ok = false
	_assert(bus_ok and AudioServer.bus_count >= 4, "AudioServer initialized all 4 buses (Master / SFX / Ambience / Music) routing cleanly to Master")

	var missing_audio: Array[String] = AudioManager.preload_catalog()
	var expected_total_audio: int = AudioManager.SFX_IDS.size() + AudioManager.AMBIENCE_IDS.size() + AudioManager.MUSIC_IDS.size()
	for takes in AudioManager.SFX_TAKES.values():
		expected_total_audio += int(takes) - 1
	_assert(missing_audio.is_empty() and AudioManager.get_loaded_asset_count() >= expected_total_audio, "All %d pre-generated audio assets (SFX/Ambience/Music) loaded with zero missing files" % expected_total_audio)

	# Verify looping streams are configured for seamless forward looping
	var day_amb_stream: AudioStream = AudioManager._load_looping_stream("ambience", &"amb_day_overcast")
	var day_bgm_stream: AudioStream = AudioManager._load_looping_stream("music", &"bgm_day_shelter")
	_assert(
		day_amb_stream is AudioStreamWAV and (day_amb_stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD
		and day_bgm_stream is AudioStreamWAV and (day_bgm_stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD,
		"Ambience and Music WAV streams configured with seamless LOOP_FORWARD"
	)

	# P3. Core SFX Playback + Day / Cold Wave / Night / Epilogue Environment Switching
	var core_sfx_ok: bool = true
	for sid in [&"step_walk", &"step_run", &"step_stair", &"step_ladder", &"door_open", &"door_close", &"door_peek", &"rubble_hand", &"rubble_shovel", &"cabinet_search", &"lockpick_click", &"crowbar_pry", &"build_hammer", &"cook_sizzle", &"front_door_knock", &"radio_static", &"barter_deal", &"hide_shadow", &"npc_alert", &"melee_hit", &"backstab_hit", &"player_hurt", &"ui_click", &"ui_paper"]:
		if not AudioManager.play_sfx(sid, -6.0, 0.05, 0.0):
			core_sfx_ok = false
			break
	_assert(core_sfx_ok, "All 24 core gameplay & UI SFX triggered cleanly through AudioManager SFX pool")

	_assert(AudioManager.set_ambience(&"amb_day_overcast", 0.2) and AudioManager.current_ambience_id == &"amb_day_overcast", "AudioManager switched to Day Overcast ambience")
	_assert(AudioManager.set_ambience(&"amb_cold_wave", 0.2) and AudioManager.current_ambience_id == &"amb_cold_wave", "AudioManager crossfaded to Cold Wave blizzard ambience")
	_assert(AudioManager.set_ambience(&"amb_night_rain", 0.2) and AudioManager.current_ambience_id == &"amb_night_rain", "AudioManager crossfaded to Night Rain ambience")
	AudioManager.set_fire_ambience_active(true)
	_assert(AudioManager.is_fire_ambience_active, "Indoor hearth fire crackle ambience layer activated cleanly")
	AudioManager.set_fire_ambience_active(false)
	_assert(AudioManager.set_music(&"bgm_night_tension", 0.2) and AudioManager.current_music_id == &"bgm_night_tension", "AudioManager crossfaded to Night Tension music")
	_assert(AudioManager.set_music(&"bgm_epilogue", 0.2) and AudioManager.current_music_id == &"bgm_epilogue", "AudioManager crossfaded to Epilogue Photo Wall theme")

	# P4. HUD AudioSettingsPanel, KEY_M Mute Shortcut, and Isolated settings.cfg Persistence Round-Trip
	var orig_vols: Dictionary = AudioManager.bus_volumes.duplicate(true)
	var orig_muted: bool = AudioManager.is_muted

	_assert(main.shelter_hud.audio_settings_panel != null and main.shelter_hud.controls._audio_btn != null, "HUD created top-right Audio button and AudioSettingsPanel popover")
	main.shelter_hud.audio_settings_panel.open_panel()
	_assert(main.shelter_hud.audio_settings_panel.is_panel_open(), "AudioSettingsPanel opens cleanly")

	# Toggle mute via KEY_M shortcut
	var m_ev := InputEventKey.new()
	m_ev.keycode = KEY_M
	m_ev.pressed = true
	AudioManager.set_muted(false, false)
	main._unhandled_key_input(m_ev)
	_assert(AudioManager.is_muted and AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioManager.BUS_MASTER)), "Pressing KEY_M mutes Master bus immediately")
	main._unhandled_key_input(m_ev)
	_assert(not AudioManager.is_muted and not AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioManager.BUS_MASTER)), "Pressing KEY_M again unmutes Master bus cleanly")

	_assert(FileAccess.file_exists(TMP_SETTINGS_PATH), "Mute shortcut persists to the isolated audio settings path")

	# Write custom volumes & mute state to isolated TMP_SETTINGS_PATH, mutate memory, then reload & assert exact match!
	AudioManager.set_bus_volume(AudioManager.BUS_MASTER, 0.72, false)
	AudioManager.set_bus_volume(AudioManager.BUS_SFX, 0.64, false)
	AudioManager.set_bus_volume(AudioManager.BUS_AMBIENCE, 0.48, false)
	AudioManager.set_bus_volume(AudioManager.BUS_MUSIC, 0.35, false)
	AudioManager.set_muted(true, false)
	_assert(AudioManager.save_settings(TMP_SETTINGS_PATH), "Saved audio bus volumes & mute state to isolated temp settings.cfg")

	AudioManager.set_bus_volume(AudioManager.BUS_MASTER, 0.10, false)
	AudioManager.set_bus_volume(AudioManager.BUS_SFX, 0.10, false)
	AudioManager.set_bus_volume(AudioManager.BUS_AMBIENCE, 0.10, false)
	AudioManager.set_bus_volume(AudioManager.BUS_MUSIC, 0.10, false)
	AudioManager.set_muted(false, false)
	_assert(AudioManager.load_settings(TMP_SETTINGS_PATH), "Reloaded audio settings from isolated temp settings.cfg")
	_assert(
		absf(AudioManager.get_bus_volume(AudioManager.BUS_MASTER) - 0.72) < 0.01
		and absf(AudioManager.get_bus_volume(AudioManager.BUS_SFX) - 0.64) < 0.01
		and absf(AudioManager.get_bus_volume(AudioManager.BUS_AMBIENCE) - 0.48) < 0.01
		and absf(AudioManager.get_bus_volume(AudioManager.BUS_MUSIC) - 0.35) < 0.01
		and AudioManager.is_muted == true,
		"Reloaded settings.cfg matches saved Master/SFX/Ambience/Music volumes and mute state exactly"
	)

	# Restore original in-memory audio settings & remove temporary settings file
	main.shelter_hud.audio_settings_panel.close_panel()
	for bname in AudioManager.ALL_BUSES:
		AudioManager.set_bus_volume(bname, float(orig_vols.get(bname, 0.8)), false)
	AudioManager.set_muted(orig_muted, false)
	AudioManager.delete_settings(TMP_SETTINGS_PATH)
	_assert(not FileAccess.file_exists(TMP_SETTINGS_PATH), "Temporary test settings.cfg cleaned up")

	# =========================================================================
	# SECTION Q: Phase 6 — 3D GLB Asset Replacement, Skeletal Animations,
	#            World-Space Charcoal Surface Shader & Charcoal Portraits
	# =========================================================================
	# Q1. Verify all core facilities, props, weapons & architecture .glb files load, instantiate,
	#     contain valid meshes, and strictly respect WebGL2 low-poly triangle budgets (< 800 tris).
	var prop_glb_paths: Array[String] = [
		"res://assets/models/facilities/simple_workshop.glb",
		"res://assets/models/facilities/sewing.glb",
		"res://assets/models/facilities/salvage.glb",
		"res://assets/models/facilities/reading.glb",
		"res://assets/models/facilities/crock.glb",
		"res://assets/models/facilities/planter.glb",
		"res://assets/models/facilities/leaves.glb",
		"res://assets/models/county/boiler.glb",
		"res://assets/models/county/parts_wall.glb",
		"res://assets/models/county/clock.glb",
		"res://assets/models/county/canteen_table.glb",
		"res://assets/models/county/serving_window.glb",
		"res://assets/models/county/flour_sacks.glb",
		"res://assets/models/county/rolls.glb",
		"res://assets/models/county/bales.glb",
		"res://assets/models/county/bus.glb",
		"res://assets/models/county/bench.glb",
		"res://assets/models/county/ticket.glb",
		"res://assets/models/facilities/bed_facility.glb",
		"res://assets/models/facilities/crude_stove.glb",
		"res://assets/models/facilities/simple_heater.glb",
		"res://assets/models/facilities/rainwater_collector.glb",
		"res://assets/models/facilities/radio_facility.glb",
		"res://assets/models/props/scavenge_cabinet.glb",
		"res://assets/models/props/medicine_cabinet.glb",
		"res://assets/models/props/rubble_pile.glb",
		"res://assets/models/props/interior_door.glb",
		"res://assets/models/props/padlock_bar.glb",
		"res://assets/models/props/wall_breach_hole.glb",
		"res://assets/models/props/wall_breach_boards.glb",
		"res://assets/models/props/hiding_alcove.glb",
		"res://assets/models/props/loot_bundle.glb",
		"res://assets/models/props/exit_signpost.glb",
		"res://assets/models/props/weapon_shovel.glb",
		"res://assets/models/props/weapon_crowbar.glb",
		"res://assets/models/props/weapon_knife.glb",
		"res://assets/models/props/prop_radiator.glb",
		"res://assets/models/props/prop_broken_sofa.glb",
		"res://assets/models/props/prop_wood_table_chair.glb",
		"res://assets/models/props/prop_empty_crates.glb",
		"res://assets/models/props/prop_tilted_frame.glb",
		"res://assets/models/props/prop_floor_clutter.glb",
		"res://assets/models/architecture/walkup.glb",
		"res://assets/models/architecture/balcony.glb",
		"res://assets/models/architecture/unit_entrance.glb",
		"res://assets/models/architecture/heat_main.glb",
		"res://assets/models/architecture/scooter.glb",
		"res://assets/models/architecture/staircase_wood.glb",
		"res://assets/models/architecture/ladder_wood_metal.glb",
		"res://assets/models/architecture/window_frame.glb",
		"res://assets/models/architecture/door_frame.glb",
		"res://assets/models/architecture/hanging_lamp.glb",
		"res://assets/models/architecture/shelter_attic_roof.glb",
		"res://assets/models/architecture/exterior_ruin_building.glb",
		"res://assets/models/architecture/exterior_ruin_tall.glb",
		"res://assets/models/architecture/exterior_utility_pole.glb",
		"res://assets/models/architecture/exterior_dead_tree.glb",
		"res://assets/models/architecture/exterior_pine_tree.glb",
		"res://assets/models/architecture/exterior_yard_fence.glb",
		"res://assets/models/architecture/exterior_streetlamp.glb",
		ShelterBuilder.GLB_FRAGMENT, ShelterBuilder.GLB_ATTIC_REPAIRS,
		ShelterBuilder.GLB_LINE, ShelterBuilder.GLB_NOTICES, ShelterBuilder.GLB_PANTRY,
		ShelterBuilder.GLB_WALL, ShelterBuilder.GLB_TOWN, ShelterBuilder.GLB_PORTRAIT,
	]
	var prop_glbs_ok: bool = true
	var max_prop_tris: int = 0
	for gpath in prop_glb_paths:
		var inst: Node3D = ModelLibrary.instantiate_model(gpath)
		if inst == null:
			prop_glbs_ok = false
			push_error("Failed to instantiate GLB: %s" % gpath)
			continue
		var tris: int = ModelLibrary.count_triangles_in_subtree(inst)
		if tris <= 0 or tris >= 800:
			prop_glbs_ok = false
			push_error("GLB %s triangle budget check failed: tris=%d" % [gpath, tris])
		max_prop_tris = maxi(max_prop_tris, tris)
		inst.free()
	_assert(prop_glbs_ok, "All %d facility/prop/weapon/architecture .glb assets instantiated cleanly within <800 tri budget (max=%d tris)" % [prop_glb_paths.size(), max_prop_tris])

	# Q2. Verify all 6 skeletal character .glb models (<2500 tris) contain Skeleton3D,
	#     RightHand BoneAttachment3D, and all 9 required animations (Idle/Walk/Run/Climb/Work/Hide/Sleep/Attack/Downed).
	var char_glb_paths: Array[String] = [
		"res://assets/models/characters/survivor_pavle.glb",
		"res://assets/models/characters/survivor_katia.glb",
		"res://assets/models/characters/survivor_bruno.glb",
		"res://assets/models/characters/npc_squatter.glb",
		"res://assets/models/characters/npc_raider.glb",
		"res://assets/models/characters/visitor_trader.glb",
	]
	var chars_ok: bool = true
	var max_char_tris: int = 0
	for cpath in char_glb_paths:
		var probe_rig := CharacterRigAdapter.new()
		add_child(probe_rig)
		var loaded_ok: bool = probe_rig.load_character_glb(cpath)
		var ctris: int = ModelLibrary.count_triangles_in_subtree(probe_rig)
		max_char_tris = maxi(max_char_tris, ctris)
		var has_skel: bool = probe_rig.get_skeleton() != null
		var has_ap: bool = probe_rig.get_animation_player() != null
		var has_hand: bool = probe_rig.get_right_hand_attachment() != null and probe_rig.get_weapon_socket() != null
		var all_anims_ok: bool = true
		for aname in CharacterRigAdapter.STANDARD_ANIMS:
			if not probe_rig.has_animation(aname) or not probe_rig.play_state(aname, 1.0, 0.0, true):
				all_anims_ok = false
				push_error("Character %s missing/unplayable anim %s" % [cpath, String(aname)])
		if not loaded_ok or ctris <= 0 or ctris >= 2500 or not has_skel or not has_ap or not has_hand or not all_anims_ok:
			chars_ok = false
		remove_child(probe_rig)
		probe_rig.free()
	_assert(chars_ok, "All 6 character .glb rigs (<2500 tris, max=%d) load with Skeleton3D, RightHand BoneAttachment3D, and all 9 playable animations" % max_char_tris)

	# Verify live SurvivorVisual in ShelterMain uses skeletal rig & smoothly switches states
	var live_pavle: SurvivorAgent = GameState.get_survivor(&"pavle") as SurvivorAgent
	var live_vis: SurvivorVisual = live_pavle.get_node_or_null("Visual") as SurvivorVisual if live_pavle != null else null
	_assert(live_vis != null and live_vis.is_using_skeletal_rig() and live_vis.get_rig_adapter().get_right_hand_attachment() != null, "Live SurvivorVisual active with skeletal rig & RightHand BoneAttachment3D weapon mount")

	# Q3. Verify 3D World-Space Charcoal Surface Shader + Charcoal Post Shader + C/F2 toggle synchronization
	var surf_shader: Shader = ProceduralMaterials.get_charcoal_surface_shader()
	_assert(surf_shader != null, "3D world-space charcoal_surface.gdshader compiled and loaded cleanly")
	var surf_uniforms: Array[String] = []
	if surf_shader != null:
		for u in surf_shader.get_shader_uniform_list():
			surf_uniforms.append(String(u["name"]))
	_assert(
		surf_uniforms.has("u_albedo_color")
		and surf_uniforms.has("u_hatch_light")
		and surf_uniforms.has("u_hatch_mid")
		and surf_uniforms.has("u_hatch_dark")
		and surf_uniforms.has("u_charcoal_strength")
		and surf_uniforms.has("u_use_object_space"),
		"charcoal_surface.gdshader exposes 3-tier hatching, strength toggle, and world/object-space uniforms"
	)

	var c_key := InputEventKey.new()
	c_key.keycode = KEY_C
	c_key.pressed = true
	var f2_key := InputEventKey.new()
	f2_key.keycode = KEY_F2
	f2_key.pressed = true
	var was_charcoal: bool = GameState.charcoal_enabled
	main._unhandled_key_input(c_key)
	_assert(GameState.charcoal_enabled != was_charcoal and ProceduralMaterials.is_global_charcoal_enabled() == GameState.charcoal_enabled and main.charcoal_overlay.visible == GameState.charcoal_enabled, "Pressing KEY_C synchronously toggles both 3D surface charcoal and post-process overlay")
	main._unhandled_key_input(f2_key)
	_assert(GameState.charcoal_enabled == was_charcoal and ProceduralMaterials.is_global_charcoal_enabled() == GameState.charcoal_enabled and main.charcoal_overlay.visible == GameState.charcoal_enabled, "Pressing KEY_F2 synchronously restores both 3D surface charcoal and post-process overlay")

	# Q4. Verify all 9 county portrait atlas regions & seamless hatching textures load cleanly
	var portrait_keys: Array[StringName] = [
		&"pavle", &"katia", &"bruno", &"trader_franko",
		&"neighbor_mother_meds", &"neighbor_elder_food", &"neighbor_haul_help", &"neighbor_wood_fuel", &"delayed_gift",
	]
	var portraits_ok: bool = true
	for pk in portrait_keys:
		var ptex: Texture2D = ModelLibrary.get_portrait_texture(pk)
		if ptex == null or ptex.get_width() < 128 or ptex.get_height() < 128:
			portraits_ok = false
			push_error("Missing or invalid charcoal portrait texture for key: %s" % String(pk))
	_assert(portraits_ok, "All 9 town portraits load from the atlas")
	_assert(FileAccess.file_exists("res://assets/models/ART_PIPELINE.md"), "Art asset replacement guide res://assets/models/ART_PIPELINE.md present")

	# Q5. Verify SurvivorCard layout has ZERO text overflow with 3 warning tags + status and TopRight hint starts clean
	var card_layout_ok: bool = true
	for cid in main.shelter_hud._switcher_panel._cards.keys():
		var cnode: SurvivorCard = main.shelter_hud._switcher_panel._cards[cid] as SurvivorCard
		if cnode == null or cnode._inner_clip == null or not cnode._inner_clip.clip_contents or cnode._vbox == null:
			card_layout_ok = false
			continue
		cnode.refresh_survival_tags()
		cnode.update_status("正在忙碌工作中", true)
		var min_h: float = cnode._vbox.get_combined_minimum_size().y
		var avail_h: float = cnode._vbox.size.y
		if min_h > avail_h + 0.5:
			card_layout_ok = false
			push_error("SurvivorCard %s vertical overflow: min_h=%.1f > avail_h=%.1f" % [String(cid), min_h, avail_h])
	_assert(card_layout_ok, "All SurvivorCard Polaroid layouts fit 3 warning tags + status with ZERO vertical overflow and clip_contents enabled")
	_assert(not main.shelter_hud.controls._hint_panel.visible, "Top-right controls hint starts collapsed so sky & roof stay unobstructed")

	# Verify clean teardown produces ZERO orphan nodes after repeated Day <-> Night transitions
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_assert(orphans == 0, "Zero orphan nodes after multiple Day <-> Night scene transitions (orphans=%d)" % orphans)

	# Clean up temporary test save file & reset override so user's save directory stays spotless
	GameState.night_raid_roll_override = -1.0
	SaveManager.delete_save(TMP_SAVE_PATH)
	_assert(not SaveManager.has_save(TMP_SAVE_PATH), "Temporary test save file cleaned up")

	print("=== Phase 1 + Phase 2 + Phase 3A + Phase 3B + Phase 4 + Phase 5 + Phase 6 Smoke Test Summary: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
