extends "res://tests/outbreak_view_test.gd"

const RIDER := &"pavle"
const NEIGHBOR := &"katia"


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	game.game_flow.commands.handle_key(event)


func _run() -> void:
	ShelterMain.skip_autoload_on_boot = true
	slot = "user://infection_view_%d.json" % OS.get_process_id()
	AudioManager.settings_path = slot + ".cfg"
	game = CAMPAIGN.instantiate()
	game.active_save_path = slot
	add_child(game)
	game.game_flow.set_process(false)
	var hud := game.shelter_hud
	hud.story.skip()
	game.shelter_camera.set_process(false)
	var strip := hud.outbreak_strip
	var alert := strip.alert
	var run := GameState.run_state
	var system := GameState.infection
	watch = (game.world_root.area as ShelterArea).watch
	GameState.select_survivor(NEIGHBOR)
	await picture("healthy", Vector3.ZERO, 15)
	check(not alert.is_visible_in_tree(), "No extra HUD before a bite")
	system.bite(RIDER)
	await picture("bitten", Vector3(-1, 2.2, 14.3))
	check(AudioManager._sfx_last_played_msec.has(&"bite"), "Bite cue")
	check(alert.is_visible_in_tree() and alert.patient == RIDER, "Another resident can get your attention")
	check(get_viewport().get_visible_rect().encloses(alert.get_global_rect()), "Alert fits")
	check(alert.use.size.y >= 48 and alert.use.size.x > 72, "Touch target")
	_tap(alert.use)
	await picture("selected", Vector3.ZERO, 5)
	check(GameState.selected_survivor_id == RIDER and system.doses() == 1, "Select the named resident first")
	check(not alert.use.get_global_rect().intersects(hud.controls._focus_badge.get_global_rect()), "Follow badge clears the dose")
	check(not alert.get_global_rect().intersects(game.game_flow.voices._event_bounds()), "Clear of incoming messages")
	GameState.advance_daytime_clock(247.0 / GameState.daytime_rate())
	await picture("fever", Vector3.ZERO, 10)
	check(AudioManager._sfx_last_played_msec.has(&"bite_pulse"), "Fever cue")
	var card: SurvivorCard = hud._switcher_panel._cards[RIDER]
	check("发热" in card._last_tags[0].text and "1:53" in card._last_tags[0].text, "First tag shows stage and remaining time")
	hud.open_inventory_panel()
	hud.inventory_panel._select_item(&"blocker")
	await picture("supply", Vector3.ZERO, 4)
	_key(KEY_T)
	check(not alert.is_visible_in_tree() and system.doses() == 1, "Modal protects the dose")
	hud.inventory_panel.close_panel()
	await picture("before_use", Vector3.ZERO, 3)
	_tap(alert.use)
	await picture("treated", Vector3.ZERO, 3)
	check(AudioManager._sfx_last_played_msec.has(&"blocker_open"), "Blocker cue")
	check(system.doses() == 0 and not alert.is_visible_in_tree() and not system.clock_for(RIDER), "Tap to stop infection")
	system.bite(NEIGHBOR)
	GameState.select_survivor(NEIGHBOR)
	run.outbreak.bites[NEIGHBOR].due = GameState.campaign_minutes() + 15.5
	GameState.advance_daytime_clock(0.1)
	await picture("critical", Vector3(-1, 4.43, 12.9))
	check(alert.use.disabled and "临界" in hud._switcher_panel._cards[NEIGHBOR]._last_tags[0].text, "No dose is clearly indicated")
	GameState.request_end_day()
	await picture("assignment", Vector3.ZERO, 4)
	check(not alert.is_visible_in_tree(), "Overnight choices unobstructed")
	hud.overnight_panel._on_back_pressed()
	run.add_item(&"blocker", 1)
	_key(KEY_T)
	check(system.doses() == 0 and run.outbreak.bites.is_empty(), "Shortcut uses the selected resident")
	await _dusk_choice()
	var pack := BackpackInventory.new(12)
	pack.add_item(&"blocker", 1)
	game.enter_night_scavenge(RIDER, &"bus_station", {RIDER: &"scavenge", NEIGHBOR: &"guard"}, pack)
	for actor in GameState.get_all_npcs():
		actor.set_process(false)
	GameState.apply_damage_to_night_scavenger(13, "疾行者", true)
	GameState.advance_night_clock(270.0 / ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC)
	await picture("night", Vector3(-2.4, 3.5, 17.4))
	check(alert.is_visible_in_tree() and not alert.use.disabled, "Night shows packed dose")
	check(not alert.get_global_rect().intersects(hud._night_top_bar.get_node("Exit").get_global_rect()), "Night exit reachable")
	_tap(alert.use)
	check(GameState.night_backpack.get_item_count(&"blocker") == 0 and not system.clock_for(RIDER), "Night touch treatment")
	await _indoor_alert()
	await _former_neighbors()
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.reset_runtime(true)
	SaveManager.delete_save(slot)
	AudioManager.delete_settings(AudioManager.settings_path)
	print("=== Infection views: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _dusk_choice() -> void:
	var panel := game.shelter_hud.overnight_panel
	var run := GameState.run_state
	run.add_item(&"blocker", 1)
	run.day_minutes = ShelterConstants.DAY_END_MINUTES - 1.0
	GameState.infection.bite(RIDER)
	GameState.infection.bite(NEIGHBOR)
	GameState.advance_daytime_clock(2.0)
	panel._on_role_picked(RIDER, &"guard")
	await picture("dusk", Vector3.ZERO, 6)
	check(not panel._back_btn.visible and not panel._has_any_guard(), "Ill guard and forced dusk")
	var roster := panel.get_node("%Assignment").get_node("%Roster")
	var button: Button
	for row in roster.get_children():
		if "周远" in row.get_node("%Survivor").text:
			button = row.get_node("%Treat")
	check(button and button.is_visible_in_tree() and button.size.y >= 44, "Dusk treatment is reachable")
	_tap(button)
	await picture("dusk_treated", Vector3.ZERO, 5)
	check(GameState.infection.doses() == 0 and not GameState.infection.clock_for(RIDER), "Treat the named guard at dusk")
	check(GameState.infection.clock_for(NEIGHBOR) != null and panel._has_any_guard(), "Choice and assignment retained")
	for row in roster.get_children():
		check(not row.get_node("%Treat").visible, "Cannot promise the same dose to another resident")
	game.start_new_run()
	game.shelter_hud.story.skip()
	game.shelter_camera.set_process(false)


func _former_neighbors() -> void:
	game.start_new_run()
	game.shelter_hud.story.skip()
	game.shelter_camera.set_process(false)
	game.shelter_hud.hide()
	for resident in GameState.get_all_survivors():
		resident.hide()
	var cast: Array[InfectedAgent] = []
	for i in 3:
		var id: StringName = [RIDER, NEIGHBOR, &"bruno"][i]
		var origin := Vector3(4.1 + 1.5*i, 6.4, 0)
		var role := TurnedResident.new(&"", origin, -1 if i > 0 else 1)
		var npc := load("res://scenes/characters/infected.tscn").instantiate() as InfectedAgent
		game.world_root.area.add_child(npc)
		npc.set_process(false)
		npc.configure(role.profile(id), game.nav_graph, ShelterLayoutConfig.get_room_bays())
		npc.begin_rising()
		var rig := npc.get_visual_node().get_rig_adapter()
		check(rig.get_loaded_path().ends_with("turned_%s.glb" % id), "Former identity " + String(id))
		check(ModelLibrary.count_triangles_in_subtree(rig) < 2500 and rig.get_skeleton().get_bone_count() == 17, "Resident mesh " + String(id))
		for clip in [&"Turn", &"Batter", &"Listen", &"Climb", &"Walk", &"Run", &"Stagger"]:
			check(rig.has_animation(clip), "%s has %s" % [id, clip])
		cast.append(npc)
	for i in cast.size():
		cast[i].step_simulation([0.15, 1.27, 2.24][i])
	await picture("turns", Vector3(5.6, 7.25, 5.1), 8)
	for npc in cast:
		npc.step_simulation(npc.rising)
		npc.get_visual_node().update_animation(0.1, &"Listen" if npc == cast[1] else &"Brace", npc.facing_x, false)
	await picture("former", Vector3(5.6, 7.38, 5.1), 14)


func _indoor_alert() -> void:
	game.start_new_run()
	game.shelter_hud.story.skip()
	game.shelter_camera.set_process(false)
	var strip := game.shelter_hud.outbreak_strip
	var actor := GameState.get_survivor(RIDER) as SurvivorAgent
	actor.position = Vector3(5.4, 6.4, 0)
	actor.facing_x = -1
	GameState.infection.bite(RIDER)
	GameState.run_state.outbreak.bites[RIDER].due = GameState.campaign_minutes() + 0.1
	game.game_flow._process(0.1)
	watch = (game.world_root.area as ShelterArea).watch
	var agent := watch.residents.agents[RIDER]
	for i in 25:
		watch.tick(0.05)
	await picture("rising", Vector3(5.28, 7.57, 8.4), 15)
	check(AudioManager._sfx_last_played_msec.has(&"turn_breath"), "A breath in the stairwell")
	check(strip._target == agent and "周远" in strip.headline and "尸变" in strip.headline, "Status identifies the resident")
	check("3楼" in strip._threat_note and strip._danger and not strip.alert.visible, "Already inside, no treatment")
	_tap(strip.status)
	check(game.shelter_camera._target_pos.x > 0, "Tap status to look at former teammate")
	for i in 47:
		watch.tick(0.05)
	await picture("indoor", Vector3(4.2, 7.45, 9.4), 8)
	check(strip._target == agent and "周远" in strip.headline and not "街口" in strip.headline, "Street quiet but still hunting")
