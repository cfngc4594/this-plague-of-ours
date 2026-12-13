extends Node

## Run separately from the smoke suite. All writes go to a per-process slot.
const MAIN: PackedScene = preload("res://scenes/main.tscn")
const ROLES := {&"katia": &"scavenge", &"pavle": &"guard"}
var _save := "user://scene_test_%d.json" % OS.get_process_id()
var _audio := "user://scene_test_%d.cfg" % OS.get_process_id()

var _passed := 0
var _failed := 0
var _previous: Array[WeakRef] = []
var _main: ShelterMain
var _hud: ShelterHud


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("[FAIL] " + description)


func _run() -> void:
	seed(21)
	ShelterMain.skip_autoload_on_boot = true
	AudioManager.settings_path = _audio
	SaveManager.delete_save(_save)
	AudioManager.delete_settings(_audio)
	var initial := _listeners()
	_check_session_without_world()
	_boot()
	_check_structure()
	_check_shared_theme()
	_check_radio_and_visitors()
	_check_controls()
	_check_item_rows()
	_check_departure()
	_check_replacements()
	_check_epilogue()
	await _check_cleanup()
	_check_fallback()
	_check_model_replacement()
	if "--stress" in OS.get_cmdline_user_args():
		await _stress_transitions()
	await _shutdown()
	_check(_listeners() == initial, "No main, UI or world listeners survive unloading main")
	if "--stress" in OS.get_cmdline_user_args():
		_boot(false, preload("res://scenes/outbreak.tscn"))
		await _stress_transitions()
		await _shutdown()
		_check(_listeners() == initial, "Noise, HUD and watch connections released on outbreak teardown")
	ShelterMain.skip_autoload_on_boot = false
	var expected := SaveManager.load_run(_save)
	_boot(true)
	_check(expected != null and expected.to_json() == GameState.run_state.to_json(), "A new main restores the selected test slot on boot")
	_check_authored_positions()
	await _shutdown()
	_check(_listeners() == initial, "Recreating the root does not accumulate subscriptions")
	SaveManager.delete_save(_save)
	AudioManager.delete_settings(_audio)
	_check(not SaveManager.has_save(_save) and not FileAccess.file_exists(_audio), "Cleaned temporary files")
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "Zero orphan nodes after teardown")
	print("=== Scene lifecycle: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _check_session_without_world() -> void:
	var session := GameSession.new()
	session.reset_runtime()
	session.request_end_day()
	session.push_modal_pause()
	session.begin_night_scavenge_session(&"katia", &"abandoned_house", ROLES, BackpackInventory.new())
	_check(session.is_night_scavenge_active() and session.is_clock_running() and not session.is_modal_open(),
		"Direct session entry without a world releases daytime pauses")
	session.advance_night_clock(1.0)
	_check(session.night_minutes > ShelterConstants.NIGHT_START_MINUTES, "Direct session entry starts the night clock")
	session.free()


func _boot(move_authored_nodes := false, campaign := MAIN) -> void:
	_main = campaign.instantiate() as ShelterMain
	_main.active_save_path = _save
	if move_authored_nodes:
		var shelter := _main.get_node("WorldRoot/Shelter")
		shelter.get_node("Interactables/Workshop").position = Vector3(2.2, 3.2, -1.3)
		shelter.get_node("Interactables/FrontDoor").position = Vector3(-8.1, 3.2, 0.0)
		shelter.get_node("ArrivalPoints/Recruit").position = Vector3(-5.1, 3.2, 0.2)
		shelter.get_node("ArrivalPoints/ReturningHelper").position = Vector3(-6.8, 3.2, 0.2)
	add_child(_main)
	_hud = _main.shelter_hud
	if not move_authored_nodes:
		_hud.story.skip()
	GameState.night_raid_roll_override = 1.0


func _check_authored_positions() -> void:
	var workshop := GameState.get_interactable(ShelterLayoutConfig.WORKSHOP_ID) as SimpleWorkshop
	var door := GameState.get_interactable(ShelterLayoutConfig.FRONT_DOOR_ID) as FrontDoorVisitor
	_check(workshop.floor_index == 1 and workshop.get_interaction_stand_point(Vector3.ZERO).is_equal_approx(
		Vector3(2.2, 3.2, 0)), "Moving the workshop to a different floor moves its interaction point")
	_check(door.floor_index == 1 and GameState.get_front_door_position().is_equal_approx(Vector3(-8.1, 3.2, 0)),
		"Moving the entrance also moves visitor feedback")
	GameState.force_trigger_daily_visitor("recruit_bruno")
	_check_visitor_camera(Vector2(-6.6, 4.85))
	GameState.resolve_visitor_event(true, &"katia")
	var recruit := GameState.get_survivor(&"bruno") as SurvivorAgent
	_check(recruit != null and recruit.position.is_equal_approx(Vector3(-5.1, 3.2, 0)),
		"Recruit uses the edited marker on the walking plane")
	GameState.force_trigger_daily_visitor("neighbor_haul_help")
	GameState.resolve_visitor_event(true, &"katia", &"pavle")
	var helper := GameState.get_survivor(&"pavle") as SurvivorAgent
	_check(not helper.visible, "Helper leaves the shelter")
	GameState.complete_away_helper_return(true)
	_check(helper.visible and helper.position.is_equal_approx(Vector3(-6.8, 3.2, 0)),
		"Returning helper uses the edited marker on the walking plane")


func _shutdown() -> void:
	_main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(GameState.get_all_survivors().is_empty() and GameState.get_all_npcs().is_empty()
		and GameState.get_all_interactables().is_empty() and GameState.active_fog_manager == null,
		"All registries released on shutdown")


func _listeners() -> Dictionary:
	var counts := {}
	for source in [GameState, AudioManager, GameState.infection]:
		var label := "infection" if source is InfectionSystem else String(source.name)
		for definition in source.get_signal_list():
			var connections: Array = source.get_signal_connection_list(definition.name)
			if not connections.is_empty():
				counts[label + "." + String(definition.name)] = connections.size()
	return counts


func _check_structure() -> void:
	var area := _main.world_root.area
	_check(_main.get_child_count() == 6 and area is ShelterArea, "Persistent shell opens the authored shelter")
	_check(area.scene_file_path == "res://scenes/world/shelter.tscn", "Shelter is a PackedScene")
	_check(_hud._modals_root.get_child_count() == 13 and _hud.return_care.get_parent() == _hud._modals_root,
			"All modal instances including the return decision are authored in the HUD")
	for panel in _hud._modals_root.get_children():
		_check(panel.owner == _hud and not panel.scene_file_path.is_empty() and panel.get_child_count() > 0,
			"Editable modal subtree for " + String(panel.name))
	for obj in GameState.get_all_interactables():
		_check(obj.scene_file_path.begins_with("res://scenes/interactables/") and obj.has_node("Visual")
			and obj.get_node("BubbleAnchor") is Marker3D and obj.get_node("InteractionPoint") is Marker3D,
			"Editable visual and anchors for " + String(obj.name))
	var actors := GameState.get_all_survivors()
	var old_card := _hud._switcher_panel.get_child(0)
	_hud._switcher_panel.rebuild_from_state()
	_check(not old_card.is_inside_tree() and _hud._switcher_panel.get_child_count() == actors.size(),
		"Explicit roster refresh replaces one card per registered survivor")
	var rig: CharacterRigAdapter = actors[0].get_node("Visual/RigRoot/RigAdapter")
	_check(rig.has_rig() and rig.get_animation_player() != null, "Packed actor resolves the imported rig")
	_check(actors[0].get_node("Visual/SelectionRing").material_override !=
		actors[1].get_node("Visual/SelectionRing").material_override, "Selection materials are instance local")
	var workshop: SimpleWorkshop = area.get_node("Interactables/Workshop")
	var point: Marker3D = workshop.get_node("InteractionPoint")
	var old := point.position
	point.position += Vector3(0.4, 0.3, 0.2)
	_check(workshop.get_interaction_stand_point(Vector3.ZERO).is_equal_approx(
		Vector3(point.global_position.x, 0, ShelterConstants.PLAY_Z)), "Authored stand points project onto the walking plane")
	point.position = old
	_check(not _main.enter_night_scavenge(&"katia", &"missing", ROLES, BackpackInventory.new()) and
		_main.world_root.area == area, "Invalid map requests do not destroy the current shelter")
	var before := _listeners()
	_main.world_root.enter_shelter()
	_check(_listeners() == before and area.get_node("Survivors").get_child_count() == 2,
		"Entering the active shelter twice never populates it twice")
	_check_registry()


func _check_registry() -> void:
	var area := _main.world_root.area
	_check(_main.world_root.get_child_count() == 1 and _main.world_root.get_child(0) == area, "Exactly one live area")
	_check(area.get_node("Survivors").get_child_count() == GameState.get_all_survivors().size()
		and _hud._switcher_panel.get_child_count() == GameState.get_all_survivors().size(), "One card per actor")
	_check(area.get_node("Interactables").get_child_count() == GameState.get_all_interactables().size()
		and _hud._bubbles_root.get_child_count() == GameState.get_all_interactables().size(), "One bubble per interactable")
	_check(_hud._npc_bubbles_root.get_child_count() == GameState.get_all_npcs().size(), "NPC bubbles match live registry")
	var belongs := true
	for entity in GameState.get_all_survivors() + GameState.get_all_npcs() + GameState.get_all_interactables():
		belongs = belongs and entity.is_inside_tree() and area.is_ancestor_of(entity)
	_check(belongs, "Registered agents and objects all belong to the current area")


func _check_shared_theme() -> void:
	var strip := _hud._day_top_bar.get_node("TimeStrip")
	var unit: Label = strip.get_node("Date/Unit")
	var number: Label = strip.get_node("Date/DayNumber")
	var full_size := number.get_theme_font_size("font_size")
	strip.apply_time(132, 425, 1.0, false)
	_check(number.text == "132" and unit.text == "天" and number.get_theme_font("font") != unit.get_theme_font("font"),
		"Only the digits on the time ticket use compressed type")
	_check(number.get_theme_font_size("font_size") < full_size and strip.get_node("Clock").text == "07:05",
		"Three-digit dates free up space without changing the clock")
	GameState.emit_time_update()
	_check(number.get_theme_font_size("font_size") == full_size, "Short dates return to full size")
	var theme := ChalkIcons.get_ui_theme()
	var title: Label = _hud.radio_panel.get_node("%Title")
	_check(title.get_theme_font("font") == theme.get_font("font", "Headline") and
		title.get_theme_font_size("font_size") > theme.get_font_size("font_size", "Body"),
		"Panel titles inherit the same typeface as other headings")
	var readable := true
	for widget in _hud.find_children("*", "Control", true, false):
		if widget is Label or widget is Button:
			readable = readable and widget.get_theme_font_size("font_size") >= 14
	_check(readable, "Authored HUD labels and controls meet the caption size minimum")


func _check_radio_and_visitors() -> void:
	var panel := _hud.radio_panel
	var data := WeatherSystem.generate_radio_broadcast(GameState.run_state)
	panel.open_with_broadcast(data)
	var weather := panel.get_node("%Weather")
	var subject: Label = weather.get_node("%Subject")
	_check(weather.get_node("%Frequency").text == "FM 88.4" and
		weather.get_node("%Channel").text + " · " + subject.text == data.weather_title and
		weather.get_node("%Body").text == data.weather_body, "Two-column radio keeps the complete bulletin")
	_check(panel.get_node("%Community").get_node("%Body").text == data.community_body,
			"The local radio channel includes a destination and address")
	var alert := data.duplicate()
	alert.weather_alert = true
	alert.day = 12
	alert.war_title = "北岭交通台 · 测试"
	panel.open_with_broadcast(alert)
	_check(panel.get_node("%DateStamp").text == "第 12 天" and subject.get_theme_color("font_color") == ChalkIcons.COLD
		and panel.get_node("%News").get_node("%Channel").text == "北岭交通台", "Date, weather alert and station update together")
	panel.open_with_broadcast(data)
	_check(not subject.has_theme_color_override("font_color"), "Cold ink clears on an ordinary broadcast")
	panel.close_panel()

	var visitor := _hud.visitor_event_panel
	visitor.open_for_event("neighbor_haul_help")
	var choices := visitor.get_node("%DynamicBox").get_child(-1)
	var other: Button = choices.get_child(1)
	other.button_pressed = true
	other.pressed.emit()
	_check(visitor._chosen_helper_id == GameState.run_state.get_alive_survivor_ids()[1]
		and not choices.get_child(0).button_pressed, "Picking a helper updates the selection without replacing the row")
	visitor.close_panel()
	var previous := GameState.run_state.visitor_state
	GameState.run_state.visitor_state = {"gift_payload": {"source_event_id": "neighbor_elder_food", "items": {"wood": 2}}}
	visitor.open_for_event("delayed_gift")
	_check(visitor.get_node("%PortraitRect").texture == ModelLibrary.get_portrait_texture(&"neighbor_elder_food"),
		"A return visit shows the original neighbor's portrait")
	visitor.close_panel()
	GameState.run_state.visitor_state = previous
	_check(GameState.is_clock_running(), "Closing repeated broadcasts and visits leaves no pause")


func _check_controls() -> void:
	var day := _hud._day_top_bar
	day.get_node("TimeStrip/SpeedRow/Fast").pressed.emit()
	_check(GameState.time_scale == 2.0, "Clock button changes speed")
	day.get_node("TimeStrip/SpeedRow/Normal").pressed.emit()
	day.get_node("Inventory").clicked.emit()
	var groups := _hud.inventory_panel.get_node("%StockGroups")
	var old_row := groups.get_child(0)
	var group_count := groups.get_child_count()
	_hud.inventory_panel.open_panel()
	_check(groups.get_child_count() == group_count and not old_row.is_inside_tree(),
		"Refreshing inventory twice in one frame detaches old targets")
	_check(_hud.inventory_panel.get_node("%SurvivorButtonRow").get_child_count() == GameState.get_all_survivors().size(),
		"Only one inventory target per survivor")
	_check(_hud.inventory_panel.visible and not GameState.is_clock_running(), "Inventory pauses exactly once")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var stock_tile := groups.get_child(1).get_child(1) as ItemTile
	stock_tile._gui_input(click)
	_check(not stock_tile.is_inside_tree() and _hud.inventory_panel.get_node("%DetailTitle").text == ItemDatabase.get_item_name(&"parts"),
		"Selecting a stock tile updates the description and replaces the old hit target")
	_hud.inventory_panel.get_node("%ExitButton").pressed.emit()
	_check(GameState.is_clock_running(), "Closing inventory releases its pause")
	_check(groups.get_child_count() == 0 and _hud.inventory_panel.get_node("%SurvivorButtonRow").get_child_count() == 0,
		"Closing inventory releases the stock tiles and old survivor callbacks")
	GameState.workshop_panel_requested.emit(ShelterLayoutConfig.WORKSHOP_ID)
	var crafting := _hud.crafting_panel
	var recipe_tile := crafting.get_node("%Categories").get_child(1).get_child(1) as ItemTile
	recipe_tile._gui_input(click)
	var recipe := RecipeDatabase.get_recipe(&"simple_heater")
	_check(not recipe_tile.is_inside_tree() and crafting.get_node("%RecipeTitleLabel").text == recipe.name,
		"An unavailable recipe is still selectable for inspection")
	var ingredients := crafting.get_node("%IngredientsRow")
	_check(ingredients.get_child_count() == recipe.ingredients.size()
		and ingredients.get_child(1).get_node("Quantity").text == "%d/%d" % [
			GameState.run_state.get_item_count(&"parts"), recipe.ingredients[&"parts"]]
		and crafting.get_node("%MakeButton").disabled, "Ingredient badges show have/need and enforce the recipe cost")
	crafting.get_node("%ExitButton").pressed.emit()
	_check(GameState.is_clock_running(), "Closing crafting after selection releases its pause")
	_hud.controls._audio_btn.pressed.emit()
	var settings := _hud.audio_settings_panel
	_check(settings.visible and GameState.is_clock_running(), "Audio settings remain non-modal")
	settings.get_node("%MuteButton").pressed.emit()
	_check(FileAccess.file_exists(_audio), "Mute button uses the isolated settings slot")
	settings.get_node("%MuteButton").pressed.emit()
	settings.get_node("%CloseButton").pressed.emit()
	_check(not settings.visible, "Settings close button")
	GameState.start_placement_mode(&"bed")
	_check(_hud._slot_badges_root.get_child_count() > 0, "Placement badges exist")
	_main.shelter_camera.focus_on_node(GameState.get_selected_survivor())
	_remember()
	_main.start_new_run()
	_hud.story.skip()
	_check(not _main.shelter_camera.is_focusing() and not GameState.is_placement_mode
		and _hud._slot_badges_root.get_child_count() == 0, "Restart clears old focus and slot hit targets synchronously")
	var slot := &"slot_g_left"
	GameState.run_state.set_slot_facility(slot, &"bed")
	GameState.facility_built.emit(slot, &"bed")
	GameState.facility_built.emit(slot, &"bed")
	_check(GameState.get_interactable(&"bed_slot_g_left") is BedFacility, "Facility materialized once on repeated notifications")
	_check_registry()


func _check_visitor_camera(expected: Vector2) -> void:
	var camera := _main.shelter_camera
	camera.focus_on_node(GameState.get_selected_survivor())
	var zoom := camera.get_target_zoom_z()
	_hud._day_top_bar.get_node("VisitorAlert").pressed.emit()
	_check(not camera.is_focusing() and camera._target_pos.is_equal_approx(Vector3(expected.x, expected.y, zoom)),
		"Visitor alert frames the authored entrance at the original offset, even at overview zoom")


func _check_item_rows() -> void:
	var run := GameState.run_state
	var count := run.get_total_item_count()
	GameState.loot_panel_requested.emit(&"cabinet_g_left", "储物柜")
	var rows := _hud.loot_panel.get_node("%RowsList")
	var row := rows.get_child(0)
	row.get_node("%Add").pressed.emit()
	_check(run.get_total_item_count() == count + 1 and not row.is_inside_tree(),
		"Daytime item row takes exactly one item and replaces itself")
	_hud.loot_panel.close_panel()

	GameState.force_trigger_daily_visitor("trader_franko")
	_check_visitor_camera(Vector2(-6.85, 1.65))
	GameState.trade_panel_requested.emit()
	var trade := _hud.trade_panel
	var stock := run.inventory.duplicate(true)
	trade.get_node("%TraderList").get_child(0).get_node("%Add").pressed.emit()
	trade.get_node("%WarehouseList").get_child(0).get_node("%Add").pressed.emit()
	_check(trade._player_offer.size() == 1 and trade._trader_offer.size() == 1 and run.inventory == stock,
		"Both trade columns are editable without committing the barter")
	trade.get_node("%ClearButton").pressed.emit()
	_check(trade._player_offer.is_empty() and trade._trader_offer.is_empty() and run.inventory == stock,
		"Clearing an offer releases both columns without losing stock")
	trade.get_node("%LeaveButton").pressed.emit()
	_check(not GameState.has_active_front_door_visitor() and GameState.is_clock_running(),
		"Dismissing the trader also releases the modal pause")


func _check_departure() -> void:
	var panel := _hud.overnight_panel
	_hud._day_top_bar.get_node("EndDay").clicked.emit()
	_check(panel.is_panel_open() and _hud.get_node("HudRoot/DayHUD").visible, "End-day ribbon opens assignment")
	var roster := panel.get_node("%Assignment").get_node("%Roster")
	roster.get_child(0).get_node("%Guard").pressed.emit()
	roster.get_child(1).get_node("%Scavenge").pressed.emit()
	_check(roster.get_child_count() == 2 and panel.get_selected_scavenger_id() == &"katia",
		"Role selection replaces live rows without duplicates")
	panel.get_node("%ConfirmButton").pressed.emit()
	var cards := panel.get_node("%CityMap").get_node("%Locations")
	cards.get_child(1).get_node("%Select").pressed.emit()
	_check(panel._selected_location_id == &"ruined_grocery" and not GameState.run_state.has_visited_location(&"ruined_grocery"),
		"Picking a map card by itself does not mark it visited")
	panel.get_node("%ConfirmButton").pressed.emit()
	var stock := GameState.run_state.inventory.duplicate(true)
	var packing := panel.get_node("%Packing")
	var items := packing.get_node("%Items")
	_check(items.get_child(0).get_node("%ItemName").text == ItemDatabase.get_item_name(&"water")
			and items.get_child(0).get_node("%Stack").text == "留言可用"
			and panel._packing_backpack.get_item_count(&"water") == 0, "Suggest water without auto-packing it")
	items.get_child(0).get_node("%Add").pressed.emit()
	_check(not panel._packing_backpack.to_item_counts().is_empty(), "Pack one item via the warehouse button")
	packing.get_node("%Slots").get_child(0).clicked.emit(0)
	_check(GameState.run_state.inventory == stock, "Clicking the occupied slot restores exact inventory")
	items.get_child(0).get_node("%Add").pressed.emit()
	panel.get_node("%BackButton").pressed.emit()
	_check(GameState.run_state.inventory == stock, "Going back refunds the contents exactly once")
	panel.get_node("%ConfirmButton").pressed.emit()
	items.get_child(0).get_node("%Add").pressed.emit()
	_remember()
	panel.get_node("%ConfirmButton").pressed.emit()
	_check(_main.world_root.area is ExplorationArea and GameState.active_location_id == &"ruined_grocery"
		and not GameState.night_backpack.to_item_counts().is_empty(), "Departure transfers the backpack to the live night session")
	_check(_hud._night_top_bar.visible and not _hud._day_top_bar.visible, "Independent night HUD is active")
	_check_registry()
	_hud._night_top_bar.get_node("Backpack").clicked.emit()
	_check(_hud.night_loot_panel.visible and not GameState.is_clock_running(), "Night backpack pauses time")
	_hud.night_loot_panel.open_backpack_only()
	_check(_hud.night_loot_panel.get_node("%RightFlow").get_child_count() == GameState.night_backpack.capacity,
		"Repeated refresh does not duplicate inventory slots")
	_hud.night_loot_panel.get_node("%ExitButton").pressed.emit()
	_check_night_items()
	_remember()
	GameState.advance_night_clock(100000.0)
	_check(GameState.run_state.day == 2 and panel._stage == OvernightPanel.Stage.MORNING
		and SaveManager.has_save(_save), "Dawn signal settles once into the active slot")
	panel.get_node("%ConfirmButton").pressed.emit()
	_check(_hud.story.is_panel_open() and not GameState.is_clock_running(), "Dawn holds the clock until the transition ends")
	_hud.story.skip()
	_check(not GameState.is_modal_open() and GameState.is_clock_running(), "Morning resume unblocks input")
	_check_registry()


func _check_night_items() -> void:
	var container := &"rg_cab_f0_shop"
	var location := GameState.active_location_id
	var run := GameState.run_state
	var initial := run.get_world_container_loot(container, location).duplicate(true)
	var packed := GameState.night_backpack.to_item_counts()
	GameState.night_loot_panel_requested.emit(container, "临街食品货架")
	var loot := _hud.night_loot_panel
	loot.get_node("%LeftContentList").get_child(0).get_node("%Add").pressed.emit()
	_check(GameState.night_backpack.to_item_counts() != packed and run.get_world_container_loot(container, location) != initial,
		"Night loot row moves one stackable item into the backpack")
	var last := GameState.night_backpack.get_used_slots() - 1
	var slot: BackpackSlot = loot.get_node("%RightFlow").get_child(last)
	slot.clicked.emit(last)
	_check(GameState.night_backpack.to_item_counts() == packed and run.get_world_container_loot(container, location) == initial,
		"Returning the item via its slot restores both original inventories")
	loot.get_node("%ExitButton").pressed.emit()
	_check(GameState.is_clock_running() and GameState.inspected_container_id == &"", "Closing a container clears its inspection state")


func _remember() -> void:
	_previous.append(weakref(_main.world_root.area))
	if _main.world_root.area.response:
		_previous.append(weakref(_main.world_root.area.response))
	for actor in GameState.get_all_survivors() + GameState.get_all_npcs():
		_previous.append(weakref(actor))
		if actor is InfectedAgent:
			_previous.append(weakref(actor.mind))
	for obj in GameState.get_all_interactables():
		_previous.append(weakref(obj))


func _check_replacements() -> void:
	_remember()
	_main.start_new_run()
	var listeners := _listeners()
	var shell := [_main.shelter_camera, _main.environment, _main.charcoal_overlay, _hud, _main.game_flow]
	for location_id in ScavengeLocationDatabase.LOCATION_ORDER:
		_remember()
		var current := ScavengeLocationDatabase.get_location(location_id)
		_check(_main.enter_night_scavenge(&"katia", location_id, ROLES, BackpackInventory.new()),
			"Entered " + String(location_id))
		_check(_main.room_fog_manager == GameState.active_fog_manager and _main.build_slot_manager == null
			and _main.world_root.area.get_node("NightNpcs").get_child_count() == current.npcs.size(),
			"Location-specific population and fog in " + String(location_id))
		_check_registry()
		if location_id == &"abandoned_house":
			_check_action_popup()
		_hud._toast_layer.set_hover_tooltip(true, "old area", Vector2.ZERO)
		GameState.emit_toast(Vector3.ZERO, "old area")
		_remember()
		var day := GameState.run_state.day
		_main.complete_night_evacuation(false)
		_check(not _hud._toast_layer._hover_active and _hud._toast_layer._toasts.is_empty()
			and not _hud.action_choice_popup.is_popup_open() and _hud.action_choice_popup.get_target() == null,
			"Old feedback, hover and popup targets are gone at dawn")
		_check(GameState.run_state.day == day + 1 and SaveManager.load_run(_save).day == day + 1,
			"Compatibility call uses selected save slot")
		_check(_main.complete_night_evacuation(false).is_empty() and GameState.run_state.day == day + 1,
			"Repeated evacuation cannot settle twice")
		_hud.overnight_panel.get_node("%ConfirmButton").pressed.emit()
		_check(_main.room_fog_manager == null and GameState.active_fog_manager == null
			and GameState.get_all_npcs().is_empty() and not _main.shelter_camera.is_focusing(),
			"Fog, focus and NPCs released on return")
		_check(_listeners() == listeners, "Same-frame subscriptions return to the day baseline after " + String(location_id))
		_check_registry()

	var saved_day := GameState.run_state.day
	_remember()
	_main.enter_night_scavenge(&"katia", &"occupied_clinic", ROLES, BackpackInventory.new())
	_hud.open_night_backpack_panel()
	_remember()
	_check(_main.reload_from_save() and GameState.run_state.day == saved_day,
		"Reload from exploration restores the active slot")
	_check(not _hud.night_loot_panel.visible and GameState.is_clock_running(), "Reload releases the old modal")
	_remember()
	_hud.controls.get_node("%NewButton").pressed.emit()
	_hud.new_run_dialog.get_node("%StartQuick").pressed.emit()
	_check(GameState.run_state.day == 1 and GameState.run_state.ceasefire_target_day == ShelterConstants.QUICK_CEASEFIRE_DAYS
		and GameState.run_state.visited_locations.is_empty(), "Quick restart has no stale progress")
	_remember()
	_hud.controls.get_node("%LoadButton").pressed.emit()
	_check(GameState.run_state.day == saved_day and GameState.run_state.visited_locations.size() == ScavengeLocationDatabase.LOCATION_ORDER.size(),
		"HUD reload restores every visited location")
	_check(_listeners() == listeners, "No extra active subscriptions on repeated reload")
	_check(shell == [_main.shelter_camera, _main.environment, _main.charcoal_overlay, _main.shelter_hud, _main.game_flow],
		"Camera, environment, shader, HUD and flow keep the same instance identities")
	_check_registry()


func _check_action_popup() -> void:
	var door := GameState.get_interactable(&"ah_door_f0_west") as InteriorDoor
	var popup := _hud.action_choice_popup
	popup.open_for_interactable(door)
	var rows := popup.get_node("%Choices")
	var panel: Control = popup.get_node("%Panel")
	var original := panel.size
	var previous := rows.get_child(1)
	_previous.append(weakref(previous))
	popup.open_for_interactable(door)
	_check(rows.get_child_count() == 1 + door.get_context_actions().size()
		and not previous.is_inside_tree() and panel.size == original,
		"Reopening a door popup in the same frame preserves only one set of actions and the original size")
	var selected: Array[StringName] = []
	popup.action_chosen.connect(func(_target: InteractableBase, id: StringName) -> void:
		selected.append(id)
	, CONNECT_ONE_SHOT)
	rows.get_child(2).pressed_action.emit()
	_check(selected == [&"peek"] and rows.get_child_count() == 1 and popup.get_target() == null,
		"Selecting Peek dispatches once and releases every generated choice")
	popup.open_for_interactable(door)


func _check_epilogue() -> void:
	var run := RunState.create_new_run()
	var roster := run.get_roster_ids()
	var lost := run.get_survivor_state(roster[1])
	lost.is_alive = false
	lost.history["died_day"] = 2
	var ending := _hud.epilogue_panel
	ending.show_epilogue(true, run)
	var photos := ending.get_node("%PolaroidRow")
	var story := ending.get_node("%StoryBox")
	var living: StyleBoxFlat = story.get_child(1).get_theme_stylebox("panel")
	var memorial: StyleBoxFlat = story.get_child(2).get_theme_stylebox("panel")
	_check(living != memorial and living.border_color != ShelterConstants.COLOR_DANGER_RED
		and memorial.border_color == ShelterConstants.COLOR_DANGER_RED,
		"An individual memorial style cannot change a surviving character's story")
	_check(photos.get_child(0).get_node("Status").text == "等到了通车"
		and photos.get_child(1).get_node("Status").text == "阵亡于第 2 天",
		"Each photo reports the corresponding character's fate")
	for decision in ["deliver", "share"]:
		var trip := RunState.create_new_run()
		trip.get_or_init_location_state(&"canteen")
		CountyErrands.choose(trip, &"canteen", &"katia", BackpackInventory.new(5), decision)
		ending.show_epilogue(true, trip)
		var line: String = story.get_child(1).get_node("%Fate").text
		_check(line.contains("语音" if decision == "deliver" else "自己买的")
				and not line.contains("退了回去") and story.get_child(-1).text.contains("厂联合食堂"),
				"The final delivery follows the group choice " + decision)
	var old_photo := photos.get_child(0)
	ending.show_epilogue(false, run, ["test report"])
	_check(not old_photo.is_inside_tree() and photos.get_child_count() == roster.size()
		and not ending.get_node("%EndlessButton").visible, "Changing the ending replaces photos and hides the endless option")
	ending.close_panel()
	_check(story.get_child_count() == 0 and photos.get_child_count() == 0, "Closing the epilogue releases its cards")
	for panel in _hud._modals_root.get_children():
		if panel is ModalPanel:
			for container in panel.transient_lists:
				_check(container != null and panel.is_ancestor_of(container) and container.get_child_count() == 0,
					"Closed modal released its generated list in " + panel.name)


## Extra long run for the project check script. Alternate maps, late returns
## and restarts, comparing node counts only at equivalent fresh-day states.
func _stress_transitions() -> void:
	# The last iteration deliberately restarts at night. Keep its automatic
	# checkpoints separate from the authored shelter used by the boot test.
	var stress_slot := _save + ".stress"
	_main.active_save_path = stress_slot
	_main.start_new_run()
	await get_tree().process_frame
	var home := _listeners()
	var nights := {}
	var node_count := 0
	var order := ScavengeLocationDatabase.LOCATION_ORDER
	for i in range(100):
		var location := order[i % order.size()]
		if _main.outbreak_campaign:
			_interrupt_search(i)
		_remember()
		_check(_main.enter_night_scavenge(&"katia", location, ROLES, BackpackInventory.new(8)), "Enter " + location)
		await get_tree().process_frame
		await get_tree().process_frame
		if not nights.has(location):
			nights[location] = _listeners()
		_check(nights[location] == _listeners() and _main.world_root.get_child_count() == 1,
			"Stable exploration subscriptions in cycle %d" % i)
		_remember()
		var restart := i % 5 == 4
		if restart and _main.outbreak_campaign:
			GameState.infection.bite(&"katia")
			GameState.night_evacuation_triggered.emit(false)
			var panel := _hud.return_care
			_check(panel.is_panel_open() and panel._choices.has(&"katia"), "Restart while allocating a dose")
			_previous.append(weakref(panel._choices.get(&"katia")))
		else:
			_hud.open_night_backpack_panel()
		if restart:
			_main.start_new_run()
		else:
			_main.complete_night_evacuation(i % 2 == 1, false, _save, false)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(_main.world_root.area is ShelterArea and _main.world_root.get_child_count() == 1
			and home == _listeners(), "Stable home subscriptions in cycle %d" % i)
		_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "No orphans in cycle %d" % i)
		if restart:
			var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			if node_count == 0:
				node_count = nodes
			_check(node_count == nodes, "A fresh day keeps a stable node count after cycle %d" % i)
	await _check_cleanup()
	_check(SaveManager.has_save(stress_slot), "Live night checkpoints use the selected stress slot")
	_main.active_save_path = _save
	SaveManager.delete_save(stress_slot)
	var label := "outbreak " if _main.outbreak_campaign else ""
	print("100 %sround trips completed, nodes at fresh-day checkpoints: " % label, node_count)


func _interrupt_search(cycle: int) -> void:
	# Replace the home while it still has live timers, projected NPC
	# badges and possibly flying debris. Do not wait for normal cleanup.
	_hud.story.skip()
	GameState.run_state.day_minutes = 865
	var area := _main.world_root.area as ShelterArea
	var watch := area.watch
	watch.tick(0.05)
	watch.tick(ShelterWatch.ENTRY_WARNING + 0.1)
	_check(watch.hunter != null and GameState.get_all_npcs().size() == 1, "Day searcher in cycle %d" % cycle)
	if not watch.hunter:
		return
	_previous.append(weakref(watch))
	var stage := ShelterWatch.Stage.BATTER if cycle % 2 else ShelterWatch.Stage.SEARCH
	for i in 200:
		if watch.stage == stage or watch.stage == ShelterWatch.Stage.SEARCH:
			break
		watch.tick(0.1)
	if watch.stage == ShelterWatch.Stage.BATTER:
		watch.tick(watch.seconds + 0.01)
	area.response.set_clock(GameState.get_selected_survivor() as SurvivorAgent)
	_check(watch.hunter and area.response.rings > 0, "Retire active sound sources in cycle %d" % cycle)
	if cycle % 5 == 4:
		GameState.infection.bite(&"pavle")
		GameState.infection.turn_at_home(&"pavle")
		var former := GameState.get_npc(&"turned_pavle") as InfectedAgent
		_check(former and former.rising > 0 and watch.hunter, "Leave during an indoor turn and street search")
		_previous.append(weakref(former))


func _check_cleanup() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var released := true
	for previous in _previous:
		if previous.get_ref() != null:
			released = false
			push_error("Still alive: %s" % previous.get_ref())
	_check(released, "Previous areas and actors are freed at frame end")
	print("Checked %d retired scene objects" % _previous.size())
	_previous.clear()
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "Zero orphans after rapid rebuilds")


func _check_fallback() -> void:
	var cabinet := preload("res://scenes/interactables/cabinet.tscn").instantiate() as ScavengeCabinet
	cabinet.get_node("Visual/ModelMount").model_path = "res://tests/intentionally_absent.glb"
	add_child(cabinet)
	cabinet.build_cabinet(&"test_cabinet", "Cabinet", 0, Vector3.ZERO, _main.shelter_builder.materials)
	_check(cabinet.has_node("Visual/BackPanel") and cabinet.can_interact(),
		"A missing GLB still gives an interactive procedural cabinet")
	GameState.unregister_interactable(&"test_cabinet")
	cabinet.queue_free()


func _check_model_replacement() -> void:
	var rig := CharacterRigAdapter.new()
	var marker := Marker3D.new()
	rig.add_child(marker)
	add_child(rig)
	_check(rig.load_character_glb("res://assets/models/characters/survivor_pavle.glb"), "Rig loads first model")
	var original := rig.get_model_root()
	_check(rig.load_character_glb("res://assets/models/characters/survivor_katia.glb"), "Rig replaces the installed model")
	_check(rig.get_model() == rig.get_model_root() and not original.is_inside_tree() and marker.get_parent() == rig
		and rig.get_child_count() == 2, "Replacing a GLB preserves authored children and exposes a single model")
	rig.queue_free()
