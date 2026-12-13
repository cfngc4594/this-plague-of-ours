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
	await _rescue_choices()
	await _indoor_alert()
	await _practice_controls()
	await _last_morning()
	await _stair_encounter()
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
	var saved := SaveManager.load_run(slot)
	check(saved.outbreak.bites.keys() == [NEIGHBOR] and saved.get_item_count(&"blocker") == 0, "Treatment at forced dusk checkpointed")
	for row in roster.get_children():
		check(not row.get_node("%Treat").visible, "Cannot promise the same dose to another resident")
	game.start_new_run()
	game.shelter_hud.story.skip()
	game.shelter_camera.set_process(false)


func _leave_for_station() -> void:
	game.start_new_run()
	game.shelter_hud.story.skip()
	game.shelter_camera.set_process(false)
	GameState.run_state.day_minutes = 1195
	GameState.infection.bite(NEIGHBOR)
	game.enter_night_scavenge(RIDER, &"bus_station", {RIDER: &"scavenge", NEIGHBOR: &"guard"}, BackpackInventory.new(12))
	for actor in GameState.get_all_npcs() + GameState.get_all_survivors():
		actor.set_process(false)


func _reach_exit() -> void:
	var actor := GameState.get_survivor(RIDER) as SurvivorAgent
	check(game.game_flow.commands.command_run_to_exit(), "Use the normal exit order")
	for i in 120:
		actor.step_simulation(1.0 / 30)
		if GameState.is_modal_open():
			break


func _rescue_choices() -> void:
	_leave_for_station()
	var panel := game.shelter_hud.return_care
	var run := GameState.run_state
	var alert := game.shelter_hud.outbreak_strip.alert
	await picture("waiting", Vector3.ZERO, 4)
	check(alert._at_home == [NEIGHBOR] and not alert.use.visible and not alert.focus.visible, "Only a reminder for the person at home")
	_key(KEY_T)
	check(GameState.infection.clock_for(NEIGHBOR) != null and GameState.selected_survivor_id == RIDER, "No remote shortcuts")
	GameState.infection.bite(RIDER)
	await picture("two_clocks", Vector3.ZERO, 5)
	check(alert._at_home == [NEIGHBOR] and alert.patient == RIDER and alert.size.y > alert.use.size.y, "Both deadlines while out")
	check(not alert.get_global_rect().intersects(game.shelter_hud.controls._focus_badge.get_global_rect()), "No collision with follow mode")
	_reach_exit()
	await picture("rescue", Vector3.ZERO, 5)
	check(panel.is_panel_open() and not panel.forced and GameState.is_modal_open(), "Exit pauses for a decision")
	var now := GameState.campaign_minutes()
	GameState.advance_night_clock(20.0)
	check(now == GameState.campaign_minutes(), "No time lost deciding")
	_tap(panel._choices[RIDER])
	check(panel._choices[NEIGHBOR].disabled and run.get_item_count(&"blocker") == 1, "Reserve only, no overbooking")
	_key(KEY_ESCAPE)
	check(not GameState.is_modal_open() and run.outbreak.bites.size() == 2, "Return to the map without spending")
	_reach_exit()
	await picture("second_exit", Vector3.ZERO, 4)
	check(panel._patients.is_empty() and not panel._choices[NEIGHBOR].disabled, "Fresh decision on the next exit")
	_tap(panel._choices[NEIGHBOR])
	await picture("reserved", Vector3.ZERO, 4)
	check(panel._choices[RIDER].disabled and panel._patients == [NEIGHBOR], "Choose the one at home")
	_tap(panel.get_node("%Return"))
	panel._confirm()
	check(run.day == 2 and run.get_alive_survivor_ids() == [NEIGHBOR] and run.outbreak.turned.has(RIDER), "One return, named resident rescued")
	check(game.reload_from_save() and GameState.run_state.get_item_count(&"blocker") == 0, "Spent once on return")
	_leave_for_station()
	GameState.advance_night_clock(150.0 / ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC)
	GameState.infection.bite(RIDER)
	GameState.advance_night_clock(350.0 / ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC)
	await picture("last_return", Vector3.ZERO, 5)
	check(panel.forced and panel.is_panel_open() and not panel.get_node("%GoBack").visible, "Dawn requires an explicit choice")
	check(not panel._choices.has(NEIGHBOR) and panel._choices.has(RIDER), "No treatment offered after expiry")
	_key(KEY_ESCAPE)
	_key(KEY_B)
	check(panel.is_panel_open() and not game.shelter_hud.night_loot_panel.is_panel_open(), "Shortcuts never strand the clock past dawn")
	check(game.game_flow.save_night_progress() and game.reload_from_save(), "Reload mid-decision")
	GameState.advance_night_clock(0.1)
	await picture("resumed_return", Vector3.ZERO, 4)
	check(panel.is_panel_open() and panel.forced, "Re-open at dawn after loading")
	_tap(panel._choices[RIDER])
	_tap(panel.get_node("%Return"))
	check(GameState.run_state.day == 2 and GameState.run_state.get_alive_survivor_ids() == [RIDER], "Last-minute help at the cutoff")


func _stair_encounter() -> void:
	game.start_new_run()
	game.shelter_hud.story.skip()
	game.shelter_camera.set_process(false)
	var rider := GameState.get_survivor(RIDER) as SurvivorAgent
	var other := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
	rider.position = Vector3(0.47, 3.2, 0)
	rider.facing_x = 1
	other.position = Vector3(1.3, 3.2, 0)
	other.facing_x = -1
	var point := Vector3(-0.46, 4.42, 9.15)
	await picture("stairs_normal", point, 5)
	GameState.infection.bite(RIDER)
	GameState.infection.turn_at_home(RIDER)
	var agent := GameState.get_npc(&"turned_pavle") as InfectedAgent
	for i in 70:
		agent.step_simulation(0.05)
	await picture("stairs_contact", point, 14)
	var rig := agent.get_visual_node().get_rig_adapter()
	check(rig.get_current_state() == &"Bite", "A bite has its own wind-up")
	agent.step_simulation(agent._windup - 0.01)
	await picture("stairs_impact", point, 6)
	check(GameState.infection.clock_for(NEIGHBOR) == null, "Contact still pending")
	agent.step_simulation(0.02)
	await picture("stairs_bitten", point, 6)
	check(GameState.infection.clock_for(NEIGHBOR) != null, "First frame after contact")
	check(agent.in_reach(other), "Close approach behind the landing")
	var stairs := game.world_root.area.find_children("*", "Node", true, false).filter(func(child: Node) -> bool:
		return child.get_script() == preload("res://scripts/outbreak/stair_cutaway.gd"))
	var active := 0
	for stair in stairs:
		if stair._find_encounter().w > 0 and not stair._materials.is_empty():
			active += 1
	check(stairs.size() == 2 and active == 1, "Only the obstructing stair softens")
	agent.is_visible_in_fog = false
	check(stairs.all(func(stair): return stair._find_encounter().w == 0), "An unseen figure never reveals itself through the stairs")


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
		for clip in [&"Turn", &"Bite", &"Batter", &"Listen", &"Climb", &"Walk", &"Run", &"Stagger"]:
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


func _open_drill() -> void:
	var hud := game.shelter_hud
	_tap(hud.controls._menu)
	await get_tree().process_frame
	await get_tree().process_frame
	_tap(hud.controls._new_btn)
	await picture("select_drill", Vector3.ZERO, 6)
	var enter: Button = hud.new_run_dialog.get_node("%StartDrill")
	check(enter.is_visible_in_tree() and not GameState.is_clock_running(), "Practice from the new game dialog")
	check(get_viewport().get_visible_rect().encloses(enter.get_global_rect()), "Practice button reachable")
	_tap(enter)
	await picture("drill", Vector3.ZERO, 14)
	check(GameState.is_turning_drill() and GameState.is_clock_running(), "Practice starts and releases dialog pause")
	check(hud.outbreak_strip.alert.patient == RIDER and hud.outbreak_strip.alert.is_visible_in_tree(), "Practice opens with the bite visible")


func _practice_controls() -> void:
	var hud := game.shelter_hud
	game.start_new_run()
	hud.story.skip()
	await get_tree().process_frame
	var campaign := GameState.run_state
	GameState.select_survivor(NEIGHBOR)
	check(game.game_flow.save_home_progress(), "Write a normal campaign before the trial")
	var disk := FileAccess.get_file_as_string(slot)
	await _open_drill()
	var alert := hud.outbreak_strip.alert
	var anchor := alert.position
	_tap(hud.controls._menu)
	await picture("drill_alert_menu", Vector3.ZERO, 4)
	check(not hud.controls._actions.get_global_rect().intersects(alert.get_global_rect()), "Expanded menu clears the countdown")
	hud.controls.toggle_hint()
	await get_tree().process_frame
	await get_tree().process_frame
	_tap(alert.use)
	check(GameState.infection.doses() == 1, "A tap on help cannot spend a hidden dose")
	hud.controls.toggle_hint()
	_tap(alert.use)
	await picture("drill_rescue", Vector3.ZERO, 10)
	var notices := game.game_flow.voices._events
	check(notices.size() == 1 and notices.front().title == "感染已阻断", "Replace the old question immediately")
	hud.controls.close_menu()
	check(GameState.infection.doses() == 0 and GameState.run_state.outbreak.bites.is_empty(), "Practice cure by tapping")
	_tap(hud.controls._menu)
	await picture("drill_menu", Vector3.ZERO, 4)
	check(not hud.controls._load_btn.visible and hud.controls._new_btn.text == "重试演练", "Only retry in the menu")
	_tap(hud.controls._new_btn)
	await get_tree().process_frame
	check(GameState.infection.doses() == 1 and GameState.infection.clock_for(RIDER) != null, "Practice retry")
	await get_tree().process_frame
	check(alert.position.is_equal_approx(anchor), "Restore the normal alert position after closing the menu")
	GameState.advance_daytime_clock(91.0 / GameState.daytime_rate())
	await picture("drill_turned", Vector3.ZERO, 4)
	var leave := hud._day_top_bar.get_node("EndDay") as Control
	check(leave.get_node("Caption").text == "返回本局" and GameState.run_state.outbreak.active, "Return offered during the chase")
	_tap(leave)
	await picture("drill_return", Vector3.ZERO, 5)
	check(GameState.run_state == campaign and GameState.selected_survivor_id == NEIGHBOR, "Return mid-chase")
	check(leave.get_node("Caption").text == "结束白天" and hud.controls._new_btn.text == "新游戏", "Campaign controls restored")
	game.game_flow.start_drill()
	_key(KEY_T)
	GameState.run_state.day_minutes = ShelterConstants.DAY_END_MINUTES - 1
	GameState.advance_daytime_clock(2)
	await get_tree().process_frame
	await get_tree().process_frame
	check(GameState.run_state == campaign and not hud.overnight_panel.is_panel_open(), "Practice ends at dusk")
	check(FileAccess.get_file_as_string(slot) == disk, "No practice writes to disk")


func _last_morning() -> void:
	game.start_new_run(6)
	game.shelter_hud.story.skip()
	var run := GameState.run_state
	run.day = run.ceasefire_target_day
	var system := GameState.infection
	system.bite(NEIGHBOR)
	check("账本" in run.get_survivor_state(NEIGHBOR).journal.back(), "Lin Lan writes in her ledger")
	system.treat(NEIGHBOR)
	game.enter_night_scavenge(RIDER, &"bus_station", {RIDER: &"scavenge", NEIGHBOR: &"guard"}, BackpackInventory.new(12))
	GameState.advance_night_clock(285.0 / ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC)
	system.bite(RIDER)
	check("手背" in run.get_survivor_state(RIDER).journal.back(), "Zhou Yuan records the time")
	game.complete_night_evacuation(false, false, slot, false)
	check(run.is_victory_reached() and system.clock_for(RIDER).remaining(GameState.campaign_minutes()) == 105, "An unresolved bite on the last night")
	var panel := game.shelter_hud.epilogue_panel
	check(GameState.is_overnight_active and panel.visible, "The final return opens the epilogue")
	panel.skip_reveal()
	await picture("late_bite", Vector3.ZERO, 6)
	var story: VBoxContainer = panel.get_node("%StoryBox")
	check("距尸变 1:45" in story.get_child(1).get_node("%Fate").text, "No promise of a healthy future")
	check("被咬 1 次" in story.get_child(1).get_node("%Deeds").text and "阻断感染 1 次" in story.get_child(2).get_node("%Deeds").text, "Epilogue bite and treatment counts")
	check("咬伤" in panel.get_node("%PolaroidRow").get_child(0).get_node("Status").text, "Photo notes unresolved infection")
	_tap(panel.get_node("%EndlessButton"))
	await get_tree().process_frame
	check(run.endless_mode and system.clock_for(RIDER) != null and not panel.visible, "The bite carries into endless play")
	GameState.advance_daytime_clock(106.0 / GameState.daytime_rate())
	check(GameState.get_npc(&"turned_pavle") != null, "The deadline still matters after the bridge reopens")
