extends Node

const CAMPAIGN: PackedScene = preload("res://scenes/outbreak.tscn")
var _slot := "user://outbreak_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _game: ShelterMain
var _passed := 0
var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("[FAIL] " + label)


func _boot() -> void:
	_game = CAMPAIGN.instantiate()
	_game.active_save_path = _slot
	add_child(_game)
	_game.shelter_hud.story.skip()
	_game.game_flow.set_process(false)


func _shutdown() -> void:
	_game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.reset_runtime(true)


func _run() -> void:
	seed(628)
	AudioManager.settings_path = _slot + ".cfg"
	ShelterMain.skip_autoload_on_boot = false
	_check(ProjectSettings.get_setting("application/run/main_scene") == CAMPAIGN.resource_path,
			"Outbreak launches by default")
	_check_broadcasts()
	await _check_save_isolation()
	await _check_noise()
	await _check_repairs()
	await _check_door_damage()
	await _check_locals()
	await _check_night_locations()
	SaveManager.delete_save(_slot)
	AudioManager.delete_settings(AudioManager.settings_path)
	print("=== Outbreak: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _check_broadcasts() -> void:
	var rs := RunState.create_new_run(6, true)
	for day in range(1, 7):
		rs.day = day
		var news := WeatherSystem.generate_radio_broadcast(rs)
		_check(OutbreakSites.street_report(day) in news.market_body, "Radio and incoming profile agree")
		_check("窃贼" not in news.market_body, "The old burglary hint is replaced")
	_check("不会鸣笛" in WeatherSystem.generate_radio_broadcast(rs).war_body, "Quiet evacuation")
	rs.endless_mode = true
	_check("感染者" in WeatherSystem.generate_radio_broadcast(rs).war_body, "Endless patrols")


func _check_save_isolation() -> void:
	var classic := RunState.create_new_run()
	classic.day = 4
	var other := _slot + ".original"
	_check(SaveManager.DEFAULT_SAVE_PATH != SaveManager.OUTBREAK_SAVE_PATH, "Distinct campaign files")
	_check(not RunStateCodec.encode(classic).has("outbreak"), "Original schema stays untouched")
	_check(SaveManager.save_run(classic, other), "Seed a classic save")
	var before := FileAccess.get_file_as_string(other)
	_boot()
	var rs := GameState.run_state
	_check(rs.outbreak != null and rs.day == 1, "New outbreak boot")
	_check(not _game.reload_from_save(other) and GameState.run_state == rs, "Reject cross-campaign load")
	rs.outbreak.intrusions = 2
	_check(SaveManager.save_run(rs, _slot), "Save independent campaign")
	await _shutdown()
	_boot()
	_check(GameState.run_state.outbreak.intrusions == 2, "Outbreak state survives a full restart")
	_game.start_new_run(6)
	_game.shelter_hud.story.skip()
	rs = GameState.run_state
	_check(rs.ceasefire_target_day == 6 and rs.outbreak.intrusions == 0, "New short run retains mode")
	_check(before == FileAccess.get_file_as_string(other), "Original save unchanged")
	_check(SaveManager.load_run(other).outbreak == null, "No implicit migration")
	SaveManager.delete_save(other)
	await _shutdown()


func _check_door_damage() -> void:
	SaveManager.delete_save(_slot)
	_boot()
	var gate := GameState.get_interactable(&"door_g_west") as InteriorDoor
	_check(gate.take_impact(true) and not gate.is_open, "A single impact cannot open a door")
	var save := GameState.run_state.to_json()
	var restored := RunState.new()
	_check(restored.from_json(save), "Deserialize a partially damaged door")
	_game.rebuild_world_from_run_state(restored)
	gate = GameState.get_interactable(&"door_g_west") as InteriorDoor
	_check(gate.integrity.remaining == 2 and not gate.is_open, "Partial damage retained")
	_check(not (GameState.get_interactable(&"door_g_east") as InteriorDoor).take_impact(true),
			"An open door cannot be damaged")
	var roles := {&"katia": &"scavenge", &"pavle": &"guard"}
	_check(_game.enter_night_scavenge(&"katia", &"occupied_clinic", roles,
			BackpackInventory.new(10)), "Visit the clinic")
	var id := &"oc_door_f0_east"
	var door := GameState.get_interactable(id) as InteriorDoor
	_check(door.is_locked and _game.nav_graph.is_door_locked(id), "Locked in geometry and routing")
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	actor.position = door.get_interaction_stand_point(Vector3.ZERO)
	actor.command_interact_with(door, false, &"peek")
	actor.step_simulation(0.25)
	_check(actor.is_peeking(), "Player has started watching through the door")
	for i in DoorIntegrity.LOCKED - 1:
		_check(door.take_impact(false) and not door.is_open, "A lock delays entry")
	_check(_game.nav_graph.is_door_locked(id) and actor.is_peeking(), "Still blocked during impacts")
	_check(door.take_impact(false) and door.is_open and not door.is_locked, "Last hit breaks door")
	_check(not actor.is_peeking() and not door.is_working(), "No stranded peek")
	_check(not door.can_interact() and not door.take_impact(false), "No second breach or ghost toggle")
	_check(not _game.nav_graph.is_door_locked(id), "Player route opens after breach")
	_check(_game.game_flow.save_night_progress(), "Save a breach")
	_check(_game.reload_from_save(), "Reload the same expedition")
	door = GameState.get_interactable(id) as InteriorDoor
	_check(door.is_open and door.is_broken() and not _game.nav_graph.is_door_locked(id),
			"Broken door remains open when resuming the expedition")
	await _shutdown()


func _check_locals() -> void:
	SaveManager.delete_save(_slot)
	_boot()
	var roles := {&"pavle": &"scavenge", &"katia": &"guard"}
	_check(_game.enter_night_scavenge(&"pavle", &"canteen", roles, BackpackInventory.new(12)), "Canteen")
	var hunter := GameState.get_npc(&"infected_canteen_0") as InfectedAgent
	var local := GameState.get_npc(&"ct_clerk") as OutbreakLocal
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	_check(local and hunter and actor, "Existing local and infected share the map")
	if not local or not hunter:
		await _shutdown()
		return
	var injury := actor.get_survival_state().injury
	hunter.position = Vector3(-1.5, 3.2, 0)
	hunter.facing_x = 1
	GameState.emit_noise(local.position, 5.0, &"npc", local.npc_id, 0.8)
	_check(hunter.mind.lead == InfectedMemory.Lead.SOUND and hunter.mind.point == local.position, "A local is audible")
	hunter.step_simulation(0.1)
	_check(hunter.mind.lead == InfectedMemory.Lead.SIGHT and hunter.mind.point == local.position,
			"Notices another survivor with the player downstairs")
	var before := local.position
	local.step_simulation(0.3)
	_check(local.frightened > 0 and before.distance_to(hunter.position) < local.position.distance_to(hunter.position),
			"Resident flees along the floor")
	hunter.position = local.position - Vector3(0.65, 0, 0)
	for i in 16:
		hunter.step_simulation(0.05)
	_check(hunter.stagger > 0 and local.hp == local.max_hp, "Resident can escape first contact")
	var remaining := local.frightened
	_check(_game.game_flow.save_night_progress() and _game.reload_from_save(), "Reload in flight")
	hunter = GameState.get_npc(&"infected_canteen_0")
	local = GameState.get_npc(&"ct_clerk")
	_check(is_equal_approx(remaining, local.frightened) and hunter.stagger > 0, "Pursuit and recovery restored")
	_check(not local.escape_contact(hunter.position, 8) and local.hp == local.max_hp - 8,
			"No repeat push until the local catches their breath")
	_check(GameState.run_state.get_survivor_state(&"pavle").injury == injury, "No proxy damage to the player")
	await _shutdown()


func _check_night_locations() -> void:
	SaveManager.delete_save(_slot)
	_boot()
	var roles := {&"katia": &"scavenge", &"pavle": &"guard"}
	GameState.night_raid_roll_override = 1.0
	for loc in ScavengeLocationDatabase.get_all_locations():
		var id: StringName = loc.id
		_game.start_new_run()
		_game.shelter_hud.story.skip()
		var rs := GameState.run_state
		var summary := rs.get_location_summary(id)
		var specs := OutbreakSites.occupants(id)
		_check(not specs.is_empty() and summary.infected.count == specs.size(), loc.name + " scouting report")
		_check(not rs.has_visited_location(id), "Scouting does not mark a visit")
		_check(_game.enter_night_scavenge(&"katia", id, roles, BackpackInventory.new(10)), loc.name + " entry")
		var actor := GameState.get_selected_survivor() as SurvivorAgent
		for spec in specs:
			var hunter := GameState.get_npc(spec.id) as InfectedAgent
			_check(hunter and hunter.hp == spec.max_hp and not hunter.is_downed(), loc.name + " live population")
			_check(hunter.position.distance_to(actor.position) > 6.0 and not hunter.can_detect_player(actor),
					loc.name + " safe arrival")
			_check(hunter.get_visual_node().visible == hunter.is_visible_in_fog, loc.name + " fog")
			var rig := hunter.get_visual_node().get_rig_adapter()
			_check(rig != null and rig.get_loaded_path().ends_with("infected_%s.glb" % spec.kind),
					loc.name + " independent character rig")
			for clip in [&"Batter", &"Listen", &"Brace", &"Stagger", &"Run", &"Walk"]:
				_check(rig.has_animation(clip), loc.name + " " + clip)
			_check(hunter.position.is_equal_approx(Vector3(spec.x, GameState.get_floor_y(spec.floor), 0)),
					loc.name + " valid floor and coordinates")
		var first := GameState.get_npc(specs[0].id) as InfectedAgent
		# Test an empty route, without a stationary local diverting the search.
		actor.visible = false
		for person in GameState.get_all_npcs():
			if person is OutbreakLocal:
				person.visible = false
		for i in 1800:
			first.step_simulation(0.08)
			if first.mind.checked.size() == loc.room_bays.size():
				break
		_check(first.mind.checked.size() == loc.room_bays.size(), loc.name + " actual doors, stairs and ladders")
		actor.visible = true
		for person in GameState.get_all_npcs():
			if person is OutbreakLocal:
				person.visible = true
		first.receive_player_attack(11.0, false, "测试", actor)
		GameState.emit_noise(actor.position, 40.0, &"player", actor.survivor_id, 1.0)
		var point := first.mind.point
		var before := first.hp
		_check(_game.game_flow.save_night_progress() and _game.reload_from_save(), loc.name + " resume")
		first = GameState.get_npc(specs[0].id) as InfectedAgent
		_check(first.mind.point.is_equal_approx(point) and first.mind.lead == InfectedMemory.Lead.SOUND,
				loc.name + " preserves sound memory")
		_check(first.hp == before, loc.name + " preserves health")
		first.receive_player_attack(first.hp, false, "测试", GameState.get_selected_survivor() as SurvivorAgent)
		_check(first.is_downed(), loc.name + " downed")
		_game.complete_night_evacuation(false, false, _slot, false)
		_check(GameState.run_state.get_location_summary(id).infected.count == specs.size() - 1,
				loc.name + " map reports remaining infected")
		_check(_game.enter_night_scavenge(&"katia", id, roles, BackpackInventory.new(10)), loc.name + " revisit")
		first = GameState.get_npc(specs[0].id) as InfectedAgent
		_check(first.is_downed(), loc.name + " no resurrection")
		_game.complete_night_evacuation(false, false, _slot, false)
		await get_tree().process_frame
	await _shutdown()


func _check_noise() -> void:
	SaveManager.delete_save(_slot)
	_boot()
	var noise := GameState.run_state.outbreak.street
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	actor.position = Vector3(-2.5, 0, 0)
	actor.command_move_to(Vector3(2.5, 0, 0))
	for i in 24:
		actor.step_simulation(0.1)
	_check(noise.level == 0, "Walking inside cannot summon an outdoor patrol")
	actor.command_move_to(Vector3(-2.6, 0, 0), true)
	for i in 12:
		actor.step_simulation(0.1)
	_check(noise.level > 14, "Real running steps travel outside")
	actor.interrupt_current_task()
	var before := noise.level
	GameState.emit_noise(Vector3.ZERO, 9, &"npc", &"test", 1.0)
	_check(noise.level == before, "AI footsteps do not summon more patrols")
	var shop := GameState.get_interactable(ShelterLayoutConfig.WORKSHOP_ID) as SimpleWorkshop
	shop.begin_work(actor.survivor_id)
	shop.update_work(0.9, actor.survivor_id)
	shop.cancel_work(actor.survivor_id)
	_check(noise.level > before + 10, "Workshop raises the alarm as work progresses")
	for i in 3:
		GameState.emit_noise(Vector3.ZERO, 10.5, &"player", actor.survivor_id, 0.96)
	_check(not noise.patrol_due(1, 467) and noise.patrol_due(1, 500), "Noise brings a patrol earlier after grace")
	GameState.push_modal_pause()
	before = noise.level
	GameState.advance_daytime_clock(10.0)
	_check(noise.level == before, "Paused street")
	GameState.pop_modal_pause()
	GameState.advance_daytime_clock(10.0)
	_check(noise.level < before and noise.peak == before, "Street quiets when actions stop")
	_check(not noise.patrol_due(1, 500) and noise.patrol_due(1, 650), "A patrol still checks a quiet house")
	await _shutdown()


func _check_repairs() -> void:
	SaveManager.delete_save(_slot)
	_boot()
	var rs := GameState.run_state
	var front := GameState.get_interactable(&"front_door") as FrontDoorVisitor
	var room := GameState.get_interactable(&"door_g_west") as InteriorDoor
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	var before := rs.inventory.duplicate()
	_check(front.integrity.remaining == 5 and front.can_interact(), "Usable entrance even before a visitor")
	actor.position = front.get_interaction_stand_point(actor.position)
	actor.command_interact_with(front, false, &"brace")
	actor.step_simulation(0.18)
	_check(front.is_working(), "Resident starts bracing")
	rs.outbreak.active = true
	rs.outbreak.entry_busy = true
	front.suspend_work()
	_check(not front.is_working() and not actor.is_busy() and rs.inventory == before, "Interrupted work costs nothing")
	_check(not front.can_interact() and not front.begin_work_action(actor.survivor_id, &"brace"),
			"No reinforcing while something is at the door")
	rs.outbreak.active = false
	rs.outbreak.entry_busy = false
	_check(GameState.force_trigger_daily_visitor("trader_franko"), "Visitor arrives")
	_check(front.get_context_actions().size() == 2, "Greeting and upkeep share the entrance")
	rs.outbreak.active = true
	_check(not GameState.has_active_front_door_visitor(), "Visitor stays away during alarm")
	rs.outbreak.active = false
	_check(GameState.has_active_front_door_visitor(), "Visitor still available afterwards")
	actor.command_interact_with(front, false, &"brace")
	for i in 45:
		actor.step_simulation(0.1)
	_check(front.integrity.remaining == 8 and rs.get_item_count(&"wood") == int(before.wood) - 2
			and rs.get_item_count(&"parts") == int(before.parts) - 1, "Upkeep charges once on completion")
	for i in 5:
		front.take_impact()
	_check(front.integrity.remaining == 3, "A reinforced door absorbs five blows")
	for i in 3:
		room.take_impact(true)
	_check(room.is_broken() and room.is_open and room.can_interact(), "Broken interior door offers a repair at home")
	actor.position = room.get_interaction_stand_point(actor.position)
	actor.command_interact_with(room, false, &"mend")
	for i in 36:
		actor.step_simulation(0.1)
	_check(not room.is_broken() and not room.is_open and room.integrity.remaining == 3,
			"Repair returns door to service, closed")
	_check(rs.get_item_count(&"wood") == int(before.wood) - 3, "One wood consumed")
	_check(not front.get_context_actions().back().enabled, "No free upkeep after spending materials")
	await _shutdown()
