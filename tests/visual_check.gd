extends Node

## Pass an absolute screenshot folder after --, or --headless with -- WIDTH HEIGHT
## to run the same layout assertions without a graphics driver.
## Use --fixed-fps 30 for comparable animation frames. No external dependencies.
const MAIN := preload("res://scenes/main.tscn")
var _folder: String
var _errors := 0
var _screens := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		if args.size() != 2 or args[0].to_int() <= 0 or args[1].to_int() <= 0:
			push_error("Pass the layout size after --, e.g. -- 844 390")
			get_tree().quit(2)
			return
		get_window().size = Vector2i(args[0].to_int(), args[1].to_int())
		_run.call_deferred()
		return
	if args.is_empty() or not args[0].is_absolute_path():
		push_error("Run with a graphics driver and pass an absolute PNG output directory after --")
		get_tree().quit(2)
		return
	_folder = args[0]
	if DirAccess.make_dir_recursive_absolute(_folder) != OK or not DirAccess.get_files_at(_folder).is_empty():
		push_error("Choose a new or empty output directory for visual checks")
		get_tree().quit(2)
		return
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_errors += 1


func _snap(label: String, target: Control, frames := 5) -> void:
	for i in frames:
		await get_tree().process_frame
	if not _folder.is_empty():
		await RenderingServer.frame_post_draw
	_check(target.is_visible_in_tree() and target.size.x > 0 and target.size.y > 0, label + " not visible")
	var bounds := get_viewport().get_visible_rect().grow(1.0)
	var shell := target.find_child("ModalShell", true, false) as Control
	if shell != null:
		_check(bounds.encloses(shell.get_global_rect()), label + " extends past the viewport")
	for widget in target.find_children("*", "Control", true, false):
		if (widget is Label or widget is Button) and widget.is_visible_in_tree():
			_check(widget.get_theme_font_size("font_size") >= 14,
				"%s has small text at %s" % [label, target.get_path_to(widget)])
		if widget is ScrollContainer and widget.is_visible_in_tree() and widget.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
			for content in widget.get_children():
				if content is Control and content.visible:
					_check(content.size.x <= widget.size.x + 1 and widget.size.y >= 28,
						"%s clips %s (%s inside %s)" % [label, content.name, content.size, widget.size])
	if not _folder.is_empty():
		var image := get_viewport().get_texture().get_image()
		_check(image.save_png(_folder.path_join(label + ".png")) == OK, label + " could not be saved")
		print(label, " ", image.get_size())
	_screens += 1


func _check_bar(bar: Control, first: String, second: String) -> void:
	var top: Control = bar.get_node("TimeStrip")
	var a: Control = bar.get_node(first)
	var b: Control = bar.get_node(second)
	_check(a.position.y >= top.position.y + top.size.y and b.position.y >= top.position.y + top.size.y
			and not a.get_rect().intersects(b.get_rect()),
		String(bar.name) + " action ribbons overlap the clock or each other")
	var controls := bar.get_node("../Controls")
	for target: Control in [controls.get_node("%Menu"), controls.get_node("%FocusBadge")]:
		if target.is_visible_in_tree():
			for ribbon in [top, a, b]:
				_check(not target.get_global_rect().intersects(ribbon.get_global_rect()),
					String(target.name) + " overlaps " + String(ribbon.name))


func _run() -> void:
	seed(21)
	ShelterMain.skip_autoload_on_boot = true
	AudioManager.settings_path = "user://visual_check_%d.cfg" % OS.get_process_id()
	var main := MAIN.instantiate() as ShelterMain
	main.active_save_path = "user://visual_check_%d.json" % OS.get_process_id()
	# Use a synthetic slot so that the load button has a known state.
	_check(SaveManager.save_run(GameState.run_state, main.active_save_path), "Could not initialize test slot")
	add_child(main)
	var hud := main.shelter_hud
	var ov := hud.overnight_panel
	GameState.night_raid_roll_override = 1.0

	hud.story._process(9.0)
	await _snap("opening", hud.story)
	hud.story.skip()
	await _snap("day", hud._day_top_bar, 18)
	_check_bar(hud._day_top_bar, "Inventory", "EndDay")
	_check_shelter_cards(hud)
	hud.controls.get_node("%Menu").pressed.emit()
	hud.controls.toggle_hint()
	await _snap("menu", hud.controls.get_node("%HintPanel"))
	hud.controls.close_menu()
	var photo := hud._switcher_panel.get_child(0)
	photo.get_node("%BioButton").pressed.emit()
	await _snap("journal", photo.get_node("%BioPopover"))
	hud._switcher_panel.close_all_bio_popovers()
	hud.open_inventory_panel()
	await _snap("inventory", hud.inventory_panel)
	hud.close_non_overnight_modals()
	GameState.workshop_panel_requested.emit(ShelterLayoutConfig.WORKSHOP_ID)
	await _snap("crafting", hud.crafting_panel)
	hud.close_non_overnight_modals()
	hud.audio_settings_panel.open_panel()
	await _snap("audio", hud.audio_settings_panel)
	hud.close_non_overnight_modals()
	GameState.force_trigger_daily_visitor("trader_franko")
	GameState.trade_panel_requested.emit()
	await _snap("trade", hud.trade_panel)
	hud.close_non_overnight_modals()
	GameState.force_trigger_daily_visitor("neighbor_mother_meds")
	GameState.visitor_event_panel_requested.emit("neighbor_mother_meds")
	await _snap("visitor", hud.visitor_event_panel)
	hud.close_non_overnight_modals()
	GameState.force_trigger_daily_visitor("visit_seed")
	GameState.answer_front_door(&"pavle")
	await _snap("seed_visit", hud.visitor_event_panel)
	hud.close_non_overnight_modals()
	_check(GameState.has_active_front_door_visitor(), "A closed conversation can be resumed")
	GameState.answer_front_door(&"pavle")
	_check(hud.visitor_event_panel.is_panel_open(), "Return to the same conversation")
	hud.visitor_event_panel.get_node("%DeclineButton").pressed.emit()
	hud.new_run_dialog.open_panel()
	await _snap("new_run", hud.new_run_dialog)
	hud.close_non_overnight_modals()

	GameState.request_end_day(false)
	await _snap("assign", ov)
	var roster := ov.get_node("%Assignment").get_node("%Roster")
	roster.get_child(0).get_node("%Guard").pressed.emit()
	roster.get_child(1).get_node("%Scavenge").pressed.emit()
	var confirm: Button = ov.get_node("%ConfirmButton")
	confirm.pressed.emit()
	await _snap("map", ov)
	var map := ov.get_node("%CityMap/MapCanvas") as Control
	for pin in map._pins:
		var tag: Rect2 = map._tag_rect(pin)
		_check(Rect2(Vector2.ZERO, map.size).encloses(tag), "Map label clipped " + pin.name)
		_check(map._location_at(pin.norm_pos * map.size) == pin.id and map._location_at(tag.get_center()) == pin.id, "Map tap targets " + pin.name)
		for other in map._pins:
			if other.id != pin.id:
				_check(not tag.intersects(map._tag_rect(other)) and not tag.grow(18).has_point(other.norm_pos * map.size), "Pin overlap " + pin.name + other.name)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = map.size * ScavengeLocationDatabase.get_location(&"ruined_grocery").map_pos
	map._gui_input(click)
	_check(ov._selected_location_id == &"ruined_grocery", "Map pin selects the correct location")
	var cards := ov.get_node("%CityMap").get_node("%Locations")
	_check(cards.get_child_count() == ScavengeLocationDatabase.LOCATION_ORDER.size() and cards.get_child(0).get_node("%Select").disabled, "Current card visible first")
	confirm.pressed.emit()
	await _snap("packing", ov)
	confirm.pressed.emit()
	await _snap("night", hud._night_top_bar, 18)
	_check(GameState.get_active_location_id() == &"ruined_grocery", "Expected the same map on every run")
	_check_bar(hud._night_top_bar, "Backpack", "Exit")
	hud.open_night_backpack_panel()
	await _snap("backpack", hud.night_loot_panel)
	hud.close_non_overnight_modals()
	main.complete_night_evacuation(false, false)
	await _snap("morning", ov)
	confirm.pressed.emit()
	await _snap("dawn", hud.story, 23)
	hud.story.skip()
	hud.epilogue_panel.show_epilogue(true, GameState.run_state)
	await _snap("epilogue", hud.epilogue_panel, 65)

	main.start_new_run()
	hud.story.skip()
	GameState.loot_panel_requested.emit(&"cabinet_g_left", "储物柜")
	await _snap("loot", hud.loot_panel)
	hud.close_non_overnight_modals()
	GameState.listen_to_radio(&"katia")
	await _snap("radio", hud.radio_panel)
	hud.close_non_overnight_modals()
	GameState.run_state.day = GameState.run_state.cold_wave_start_day
	main.environment.sync_from_state()
	GameState.emit_time_update()
	GameState.emit_temperature_update()
	await _snap("cold_wave", hud._day_top_bar, 18)
	GameState.listen_to_radio(&"katia")
	await _snap("radio_cold", hud.radio_panel)
	hud.close_non_overnight_modals()

	GameState.request_end_day(false)
	roster.get_child(0).get_node("%Guard").pressed.emit()
	roster.get_child(1).get_node("%Scavenge").pressed.emit()
	confirm.pressed.emit()
	for card in cards.get_children():
		if card.get_node("%Title").text == ScavengeLocationDatabase.get_location(&"abandoned_house").name:
			card.get_node("%Select").pressed.emit()
			break
	confirm.pressed.emit()
	var stock := ov.get_node("%Packing").get_node("%Items")
	stock.get_child(0).get_node("%Add").pressed.emit()
	stock.get_child(0).get_node("%Add").pressed.emit()
	await _snap("packing_occupied", ov)
	confirm.pressed.emit()
	_check(GameState.active_location_id == &"abandoned_house" and GameState.night_backpack.get_used_slots() > 0,
		"Expected packed items in the abandoned house")
	await _snap("first_night", hud._night_top_bar, 12)
	var voices := main.game_flow.voices
	var scavenger := GameState.get_survivor(GameState.night_scavenger_id)
	var thought: Rect2 = voices._lines[scavenger.get_instance_id()].box
	var equipment: Control = hud._night_top_bar.get_node("Equipment")
	_check(thought.has_area() and not thought.intersects(equipment.get_global_rect()),
		"Night action buttons clear the first exploration hint")
	GameState.night_loot_panel_requested.emit(&"ah_cab_hall", "客厅旧木柜")
	await _snap("night_loot", hud.night_loot_panel)
	hud.close_non_overnight_modals()
	hud.open_night_backpack_panel()
	await _snap("backpack_occupied", hud.night_loot_panel)
	hud.close_non_overnight_modals()

	var notice := GameState.get_interactable(CountyLetter.letter_id(&"abandoned_house")) as CountyLetter
	scavenger.position = notice.get_interaction_stand_point(scavenger.position)
	main.room_fog_manager.recompute_visibility()
	notice.complete_work(GameState.night_scavenger_id)
	await _snap("letter", hud.letter_panel)
	var page: Control = hud.letter_panel.get_node("%Scroll")
	var rows: Control = hud.letter_panel.get_node("%Rows")
	_check(page.get_global_rect().grow(1.0).encloses(rows.get_global_rect()), "Read both outcomes without scrolling")
	hud.letter_panel.get_node("%Later").pressed.emit()
	_check(not hud.letter_panel.is_panel_open(), "Defer leaves the notice intact")
	await _check_populated_shelter(main)
	await _check_clinic(main)

	SaveManager.delete_save(main.active_save_path)
	AudioManager.delete_settings(AudioManager.settings_path)
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var unit := "layouts" if _folder.is_empty() else "PNG files"
	print("=== Visual check: %d %s, %d failures ===" % [_screens, unit, _errors])
	get_tree().quit(1 if _errors else 0)


func _check_shelter_cards(hud: ShelterHud) -> void:
	var bounds := get_viewport().get_visible_rect()
	for card: SurvivorCard in hud._switcher_panel.get_children():
		var rect := card.get_global_transform() * Rect2(Vector2.ZERO, card.size)
		_check(bounds.encloses(rect), "Survivor card clipped: " + card.display_name)
		for bubble: Control in hud._bubbles.values():
			if bubble.is_visible_in_tree():
				var center := bubble.get_global_transform() * bubble.pivot_offset
				_check(not rect.grow(12).has_point(center), "Survivor card obscures " + bubble.name)


func _check_populated_shelter(main: ShelterMain) -> void:
	var hud := main.shelter_hud
	var run := RunState.create_new_run()
	run.add_survivor_to_roster(&"bruno")
	run.set_slot_facility(&"slot_g_left", &"bed")
	run.set_slot_facility(&"slot_g_right", &"stove")
	run.set_slot_facility(&"slot_u_left", &"heater")
	run.set_slot_facility(&"slot_u_center", &"rainwater_collector")
	run.set_slot_facility(&"slot_u_east", &"radio")
	run.set_slot_facility(&"slot_t_window", &"sewing")
	run.set_slot_facility(&"slot_t_basin", &"salvage")
	run.set_slot_facility(&"slot_t_west", &"crock")
	run.set_slot_facility(&"slot_t_east", &"planter")
	run.set_slot_facility(&"slot_t_corner", &"reading")
	run.set_facility_state(&"slot_t_east", {"ready_at": CommunityProjects.now(run) - 1})
	run.set_facility_state(&"slot_u_left", {"fuel": 3.0})
	main.rebuild_world_from_run_state(run)
	GameState.select_survivor(&"bruno")
	await _snap("built", hud._day_top_bar, 14)
	_check(hud._switcher_panel.get_child_count() == 3, "Expected three survivor cards")
	_check_shelter_cards(hud)
	var bounds := get_viewport().get_visible_rect()
	var first: SurvivorCard = hud._switcher_panel.get_child(0)
	first.toggle_bio_popover()
	await _snap("journal_three", first.get_node("%BioPopover"))
	_check(bounds.encloses(first.get_node("%BioPopover").get_global_rect()), "Journal clipped in a three-person roster")
	first.close_bio_popover()
	GameState.start_placement_mode(&"bed")
	await _snap("placement", hud._slot_badges_root)
	GameState.cancel_placement_mode()
	for id in ItemDatabase.ITEM_ORDER:
		run.add_item(id, 3)
	GameState.stove_panel_requested.emit(&"stove_slot_g_right")
	await _snap("stove", hud.crafting_panel)
	hud.crafting_panel._select_recipe(&"fold_dumplings")
	await _snap("dumplings", hud.crafting_panel)
	hud.close_non_overnight_modals()
	GameState.workshop_panel_requested.emit(&"sewing_slot_t_window")
	await _snap("sewing", hud.crafting_panel)
	hud.close_non_overnight_modals()
	GameState.workshop_panel_requested.emit(&"salvage_slot_t_basin")
	await _snap("salvage", hud.crafting_panel)
	hud.close_non_overnight_modals()
	hud.open_inventory_panel()
	await _snap("inventory_three", hud.inventory_panel)
	hud.close_non_overnight_modals()
	var memorial := RunState.create_new_run()
	memorial.add_survivor_to_roster(&"bruno")
	for id in memorial.get_roster_ids():
		var st := memorial.get_survivor_state(id)
		st.is_alive = false
		st.history["died_day"] = 1
	hud.epilogue_panel.show_epilogue(false, memorial)
	await _snap("defeat", hud.epilogue_panel, 65)
	hud.epilogue_panel.close_panel()


func _check_clinic(main: ShelterMain) -> void:
	var hud := main.shelter_hud
	main.rebuild_world_from_run_state(RunState.create_new_run())
	var roles := {&"pavle": &"scavenge", &"katia": &"guard"}
	_check(main.enter_night_scavenge(&"pavle", &"occupied_clinic", roles, BackpackInventory.new(8)), "Enter clinic")
	await _snap("clinic", hud._night_top_bar, 18)
	var actor := GameState.get_survivor(&"pavle") as SurvivorAgent
	var npc := GameState.get_npc(&"oc_npc_guard_1") as NightNpcAgent
	var door := GameState.get_interactable(&"oc_door_f0_west") as InteriorDoor
	actor.position = Vector3(-3.42, 0.0, 0.0)
	main.room_fog_manager.recompute_visibility()
	hud.action_choice_popup.open_for_interactable(door)
	await _snap("door_choices", hud.action_choice_popup.get_node("%Panel"), 22)
	npc.position = Vector3(0.4, 0.0, 0.0)
	npc.ai_state = NightNpcAgent.AiState.PATROL
	npc.refresh_fog_visibility()
	_check(not npc.is_visible_in_fog, "Guard hidden behind the door")
	hud.action_choice_popup.get_node("%Choices").get_child(2).pressed_action.emit()
	await _snap("peek", hud._night_top_bar, 7)
	_check(actor.is_peeking() and npc.is_visible_in_fog and npc.get_visual_node().visible, "Peek reveals the corridor")
	actor.interrupt_current_task(false)
	await _snap("remembered", hud._night_top_bar, 10)
	_check(not npc.is_visible_in_fog and not npc.get_visual_node().visible, "Ending peek restores the fog")
