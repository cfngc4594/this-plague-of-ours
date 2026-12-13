extends Node

const CAMPAIGN := preload("res://scenes/outbreak.tscn")
var game: ShelterMain
var slot := "user://infection_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
const RIDER := &"pavle"
const NEIGHBOR := &"katia"
const Stage := BiteClock.Stage
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("[FAIL] " + label)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_clocks()
	_import_outbreak()
	seed(628)
	AudioManager.settings_path = slot + ".cfg"
	ShelterMain.skip_autoload_on_boot = true
	game = CAMPAIGN.instantiate()
	game.active_save_path = slot
	add_child(game)
	game.game_flow.set_process(false)
	game.shelter_hud.story.skip()
	_night_bite()
	_site_expiry()
	_fatal_hits()
	await get_tree().process_frame
	_conversion_record()
	_indoor_hunt()
	_interrupt_bite()
	_concurrent()
	await get_tree().process_frame
	_sleep()
	_round_trip()
	await get_tree().process_frame
	_medicine()
	_rescue_on_return()
	_checkpoints()
	await get_tree().process_frame
	_lure_outside()
	await _drill_lifecycle()
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.reset_runtime(true)
	SaveManager.delete_save(slot)
	AudioManager.delete_settings(AudioManager.settings_path)
	print("=== Infection: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _clocks() -> void:
	var run := RunState.create_new_run(12, true)
	var now := BiteClock.at(2, 1500.0)
	var clock := run.outbreak.add_bite(RIDER, now)
	check(now == BiteClock.at(3, 60.0), "Night timestamps use the same calendar")
	check(clock.stage(now) == Stage.LATENT and clock.countdown(now) == "6:00", "Six hours of play time")
	check(clock.stage(now + 239.9) == Stage.LATENT and clock.stage(now + 240) == Stage.FEVER, "Fever threshold")
	check(clock.stage(now + 330) == Stage.CRITICAL and clock.countdown(now + 359.9) == "0:01", "Last warning")
	check(clock.stage(now + 360) == Stage.TURNED, "Expiry")
	run.outbreak.add_bite(NEIGHBOR, now + 10)
	run.outbreak.add_bite(RIDER, now + 19)
	check(clock.due == now + 300 and clock.count == 2, "A new bite advances the deadline")
	clock.bitten_again(now + 260)
	check(clock.due == now + 290, "Preserve a short final window")
	clock.bitten_again(now + 287)
	check(clock.due == now + 290, "Repeated hits never give time back")
	run.prepare_for_new_day()
	check(run.outbreak.bites.size() == 2, "Dawn does not clear infection")
	var copy := RunState.new()
	check(copy.from_json(run.to_json()), "Read campaign from JSON")
	var restored := copy.outbreak.bites[RIDER]
	check(restored.snapshot() == clock.snapshot() and restored != clock, "Exact deadline after saving")
	check(copy.outbreak.bites[NEIGHBOR].remaining(now + 70) == 300, "Independent timers")
	var data := run.to_dict()
	data.outbreak.bites["unknown"] = clock.snapshot()
	data.outbreak.bites[String(RIDER)] = {"due": false}
	check(copy.from_dict(data) and copy.outbreak.bites.keys() == [NEIGHBOR], "Ignore broken and orphan entries")
	data.outbreak.erase("bites")
	check(copy.from_dict(data) and copy.outbreak.bites.is_empty(), "Pre-bite outbreak save")
	check(not RunState.create_new_run().to_dict().has("outbreak"), "No changes in the classic campaign")


func _new_day() -> void:
	game.start_new_run()
	game.shelter_hud.story.skip()


func _enter_station() -> void:
	var roles := {RIDER: &"scavenge", NEIGHBOR: &"guard"}
	check(game.enter_night_scavenge(RIDER, &"bus_station", roles, BackpackInventory.new(10)), "Bus station")


func _night_bite() -> void:
	_new_day()
	_enter_station()
	var outbreak := GameState.run_state.outbreak
	GameState.apply_damage_to_night_scavenger(2.0, "普通伤害")
	check(outbreak.bites.is_empty(), "Injury alone is not a bite")
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	actor.position = Vector3(-6, 3.2, 0)
	var hunter := GameState.get_npc(&"infected_bus_station_0") as InfectedAgent
	hunter.facing_x = -1
	for i in 17:
		hunter.step_simulation(0.05)
	check(outbreak.bites.has(RIDER), "An infected that catches the scavenger passes on the infection")
	if not outbreak.bites.has(RIDER):
		return
	var clock := outbreak.bites[RIDER]
	check(clock.count == 1 and clock.remaining(GameState.campaign_minutes()) == 360, "One bite per impact")
	GameState.push_modal_pause()
	GameState.advance_night_clock(12)
	GameState.pop_modal_pause()
	check(clock.remaining(GameState.campaign_minutes()) == 360, "Modal pauses incubation")
	GameState.advance_night_clock(245.0 / ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC)
	check(clock.stage(GameState.campaign_minutes()) == Stage.FEVER, "Fever at night after midnight")
	check(game.game_flow.save_night_progress() and game.reload_from_save(), "Save an infected scavenger")
	var copy := GameState.run_state.outbreak.bites[RIDER]
	check(copy.due == clock.due and copy.remaining(GameState.campaign_minutes()) == 115, "Resume in fever")


func _conversion_record() -> void:
	_new_day()
	var run := GameState.run_state
	var actor := GameState.get_survivor(RIDER) as SurvivorAgent
	actor.position = Vector3(2.5, 3.2, 0)
	actor.facing_x = -1
	var system := GameState.infection
	check(not system.turn(RIDER), "An unbitten resident does not turn")
	system.bite(RIDER)
	check(system.turn(RIDER) and not system.turn(RIDER, &"", true), "Exactly one turn per teammate")
	var st := run.get_survivor_state(RIDER)
	check(not st.is_alive and st.history.turned_day == 1 and st.death_note.contains("尸变"), "Loss in the roster")
	check(run.outbreak.bites.is_empty() and run.get_alive_survivor_ids() == [NEIGHBOR], "No further countdown")
	var copy := RunState.new()
	run.prepare_for_new_day()
	check(copy.from_json(run.to_json()), "Load after dawn")
	var record := copy.outbreak.turned[RIDER]
	check(record.spot.is_equal_approx(actor.position) and record.facing == -1 and record.is_home(), "Retain the spot in the room")
	var data := run.to_dict()
	data.outbreak.turned[String(NEIGHBOR)] = record.snapshot()
	data.outbreak.bites[String(RIDER)] = BiteClock.new(0).snapshot()
	data.outbreak.turned.unknown = record.snapshot()
	check(copy.from_dict(data) and copy.outbreak.turned.keys() == [RIDER] and copy.outbreak.bites.is_empty(), "Reject conflicting records")
	data.survivor_roster.append("unknown")
	data.survivors.unknown = data.survivors.pavle.duplicate(true)
	data.survivors.unknown.survivor_id = "unknown"
	for partial in [{"outside": true}, {"x": [], "y": 0}, {"x": 2, "y": 3.2, "windup": "bad"},
			{"x": 2, "y": 3.2, "memory": {"sight_x": [1]}}, {"x": 1, "y": 0, "door": 1}]:
		data.outbreak.turned.pavle.presence = partial
		check(copy.from_dict(data) and copy.outbreak.turned.keys() == [RIDER], "Keep only known former residents")
		var fallback := copy.outbreak.turned[RIDER]
		check(fallback.spot.is_equal_approx(actor.position) and fallback.presence.is_empty(), "Recover the original room from a partial checkpoint")


func _watch() -> ShelterWatch:
	return (game.world_root.area as ShelterArea).watch


func _almost(id: StringName) -> void:
	GameState.infection.bite(id)
	GameState.run_state.outbreak.bites[id].due = GameState.campaign_minutes() + 0.2


func _tick(seconds: float) -> void:
	for i in roundi(20 * seconds):
		_watch().tick(0.05)


func _indoor_hunt() -> void:
	_new_day()
	var actor := GameState.get_survivor(RIDER) as SurvivorAgent
	actor.position = Vector3(-5.2, 3.2, 0)
	actor.facing_x = 1
	var other := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
	other.position = Vector3(-1.8, 3.2, 0)
	GameState.select_survivor(RIDER)
	_almost(RIDER)
	GameState.set_time_scale(2)
	GameState.advance_daytime_clock(0.1)
	check(not GameState.get_survivor(RIDER) and GameState.get_selected_survivor() == other, "Hand off control on expiry")
	var agent := GameState.get_npc(&"turned_pavle") as InfectedAgent
	check(agent and agent.former_id == RIDER and agent.position.is_equal_approx(actor.position), "Turn at the actual spot")
	if not agent:
		return
	check(_watch().stage == ShelterWatch.Stage.QUIET and not _watch().hunter and GameState.time_scale == 1, "No street spawn or fast-forward")
	check(GameState.run_state.outbreak.active and agent.rising > 0, "An indoor alarm before it stands up")
	GameState.request_end_day()
	check(not GameState.is_overnight_active, "Can't skip a fresh turn")
	_tick(1.4)
	var rising := agent.rising
	var player := agent.get_visual_node().get_rig_adapter().get_animation_player()
	check(player.current_animation == "Turn" and is_equal_approx(player.current_animation_position, 1.4), "Skeletal turn follows simulation")
	GameState.push_modal_pause()
	_tick(3.0)
	GameState.pop_modal_pause()
	check(is_equal_approx(agent.rising, rising) and is_equal_approx(player.current_animation_position, 1.4), "Pause during transformation")
	check(game.game_flow.save_home_progress() and game.reload_from_save(), "Save a half-finished turn")
	agent = GameState.get_npc(&"turned_pavle") as InfectedAgent
	other = GameState.get_survivor(NEIGHBOR) as SurvivorAgent
	check(agent and is_equal_approx(agent.rising, rising) and GameState.get_all_survivors() == [other], "Only the former teammate gets up")
	var rig := agent.get_visual_node().get_rig_adapter()
	check(rig.get_current_state() == &"Turn" and is_equal_approx(rig.get_animation_player().current_animation_position, 1.4), "Resume the same pose")
	_tick(1.85)
	check(rig.get_current_state() != &"Turn", "Normal search animation resumes")
	check(not agent.can_detect_player(other), "Does not see through a closed door")
	GameState.emit_noise(other.position, 10, &"player", NEIGHBOR, 1)
	_tick(0.5)
	check(agent.mind.lead == InfectedMemory.Lead.SOUND and agent.position.x > -5.2, "Turns toward a real sound")
	var door := GameState.get_interactable(&"door_u_west") as InteriorDoor
	_tick(2.3)
	check(not door.is_open and agent.activity == InfectedAgent.Activity.BREAK and not GameState.run_state.outbreak.bites.has(NEIGHBOR), "Door protects the other resident")
	var hp := door.integrity.remaining
	check(game.game_flow.save_home_progress() and game.reload_from_save(), "Save an indoor chase")
	agent = GameState.get_npc(&"turned_pavle") as InfectedAgent
	door = GameState.get_interactable(&"door_u_west") as InteriorDoor
	check(door.integrity.remaining == hp and agent.mind.lead == InfectedMemory.Lead.SOUND, "Keep door damage and hearing")
	_tick(5.4)
	check(door.is_broken() and agent.mind.lead == InfectedMemory.Lead.SIGHT, "Break through and pursue")
	check(GameState.run_state.outbreak.bites.has(NEIGHBOR), "A former teammate can pass on infection")
	check(_watch().front.integrity.remaining == DoorIntegrity.ENTRY, "No damage to the street entrance")


func _interrupt_bite() -> void:
	_new_day()
	var rider := GameState.get_survivor(RIDER) as SurvivorAgent
	var other := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
	rider.position = Vector3(-5.5, 3.2, 0)
	rider.facing_x = 1
	other.position = rider.position + Vector3.RIGHT * 0.8
	GameState.infection.bite(RIDER)
	GameState.infection.turn_at_home(RIDER)
	var agent := GameState.get_npc(&"turned_pavle") as InfectedAgent
	agent.step_simulation(TurnedResident.RISE_SECONDS)
	agent.step_simulation(0.05)
	agent.step_simulation(InfectedAgent.WINDUP - 0.04)
	var rig := agent.get_visual_node().get_rig_adapter()
	var pose_time := rig.get_animation_player().current_animation_position
	check(rig.get_current_state() == &"Bite" and is_equal_approx(pose_time, 0.6), "Pose tracks the last moment to act")
	GameState.push_modal_pause()
	_tick(3.0)
	GameState.pop_modal_pause()
	check(is_equal_approx(rig.get_animation_player().current_animation_position, pose_time), "Pause keeps the remaining reaction window")
	check(game.game_flow.save_home_progress() and game.reload_from_save(), "Reload just before the bite")
	agent = GameState.get_npc(&"turned_pavle") as InfectedAgent
	rig = agent.get_visual_node().get_rig_adapter()
	check(rig.get_current_state() == &"Bite" and is_equal_approx(rig.get_animation_player().current_animation_position, pose_time), "Resume the same bite frame")
	check(game.game_flow.commands.outbreak_action(&"evade"), "Push the attacker back at the last moment")
	_tick(0.4)
	check(not GameState.infection.clock_for(NEIGHBOR) and rig.get_current_state() == &"Stagger", "Interrupted contact does not infect")
	_tick(3.75)
	check(GameState.infection.clock_for(NEIGHBOR) != null, "A later attack can land")
	check(game.reload_from_save(), "Reload the immediate bite snapshot")
	agent = GameState.get_npc(&"turned_pavle") as InfectedAgent
	_tick(1.0)
	check(GameState.infection.clock_for(NEIGHBOR).count == 1 and agent._windup == 0.0, "Post-impact recovery cannot double the bite")


func _concurrent() -> void:
	_new_day()
	var run := GameState.run_state
	run.add_survivor_to_roster(&"bruno")
	GameState.survivor_recruited.emit(&"bruno")
	var cook := GameState.get_survivor(&"bruno") as SurvivorAgent
	var alcove := GameState.get_interactable(&"shadow_t") as HidingAlcove
	cook.position = alcove.get_interaction_stand_point(cook.position)
	cook.command_interact_with(alcove)
	check(cook.is_hiding_undetected(), "An unobserved hiding spot")
	run.day_minutes = 655
	_almost(RIDER)
	_almost(NEIGHBOR)
	GameState.advance_daytime_clock(0.1)
	check(_watch().residents.agents.size() == 2 and GameState.get_selected_survivor() == cook, "Two turns in one tick")
	var floors := {}
	for i in 1400:
		_watch().tick(0.05)
		var agent := _watch().residents.agents[RIDER]
		if agent.activity == InfectedAgent.Activity.LISTEN:
			floors[roundi(agent.position.y / 3.2)] = true
		if i == 360:
			check(GameState.get_all_npcs().size() == 3, "Living alongside the outside patrol")
	check(floors.size() == 3, "A turned resident actively sweeps all storeys, even in silence")
	check(cook.is_hiding_undetected() and run.outbreak.bites.is_empty(), "No omniscience")
	check(_watch().stage == ShelterWatch.Stage.CLEAR and GameState.get_all_npcs().size() == 2, "They stay after the patrol goes home")
	check(not run.outbreak.active, "An undetected survivor can carry on")


func _site_expiry() -> void:
	# Continue the infected night expedition saved in _night_bite.
	var st := GameState.run_state.get_survivor_state(RIDER)
	var spot := (GameState.get_survivor(RIDER) as SurvivorAgent).position
	GameState.night_backpack.add_item(&"bandage", 1)
	GameState.advance_night_clock(116.0 / ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC)
	var run := GameState.run_state
	check(not GameState.is_night_scavenge_active() and run.day == 2 and not st.is_alive, "Turn in the field ends the expedition exactly once")
	check(run.outbreak.turned.has(RIDER) and run.outbreak.turned[RIDER].site == &"bus_station", "Remember where the scavenger turned")
	check(not GameState.get_npc(&"turned_pavle") and not GameState.get_survivor(RIDER), "No clone or free trip home")
	check("尸变" in "".join(run.last_morning_report) and "尸变" in st.death_note, "A distinct report and final diary entry")
	var memory := "".join(run.get_survivor_state(NEIGHBOR).journal)
	check("周远在北岭客运站尸变" in memory and "第 1 天 · 第 1 天" not in memory, "Friends remember the right place and date")
	check(st.build_epilogue_fate_text("周远", 2, false).begins_with(st.death_note), "The photo doesn't repeat the name")
	var site := run.get_location_summary(&"bus_station")
	check(site.infected.count == 2 and "周远" in site.infected.label, "The map includes the missing rider")
	check(run.get_dynamic_loot_bundles(&"bus_station").size() == 1, "Backpack stays at the site")
	check(game.reload_from_save(), "Reload the dawn checkpoint")
	check(game.enter_night_scavenge(NEIGHBOR, &"bus_station", {NEIGHBOR: &"scavenge"}, BackpackInventory.new(10)), "Go back to find the former teammate")
	var hunter := GameState.get_npc(&"turned_pavle") as InfectedAgent
	check(hunter and hunter.position.is_equal_approx(spot) and hunter.rising == 0, "Turned scavenger found in the same room")
	if not hunter:
		return
	var actor := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
	actor.position = hunter.position + Vector3.RIGHT * hunter.facing_x * 0.6
	hunter.step_simulation(0.05)
	check(hunter.activity == InfectedAgent.Activity.HUNT, "Reunited as pursuer and prey")
	check(game.game_flow.save_night_progress() and game.reload_from_save(), "Resume in the same place")
	check(GameState.get_npc(&"turned_pavle") != null and GameState.run_state.get_location_summary(&"bus_station").infected.count == 2, "No duplicate patrols")


func _fatal_hits() -> void:
	for cause in ["bite", "wound", "other"]:
		_new_day()
		_enter_station()
		if cause == "wound":
			GameState.infection.bite(RIDER)
		GameState.apply_damage_to_night_scavenger(100, "事故", cause == "bite")
		var run := GameState.run_state
		check(run.day == 2 and run.outbreak.turned.has(RIDER) == (cause != "other") and run.outbreak.bites.is_empty(), "Fatal hit · " + cause)
		check(("【悲痛】" in "".join(run.last_morning_report)) == (cause == "other"), "No second grief event · " + cause)


func _sleep() -> void:
	_new_day()
	var run := GameState.run_state
	GameState.infection.bite(RIDER)
	check(not GameState.infection.can_depart(RIDER) and not game.enter_night_scavenge(RIDER, &"bus_station", {RIDER: &"scavenge"}, BackpackInventory.new(10)), "Too ill to survive until departure")
	var rider := GameState.get_survivor(RIDER) as SurvivorAgent
	rider.position = Vector3(-1.3, 3.2, 0)
	var entrance := run.entrance().remaining
	GameState.request_end_day()
	game.game_flow.confirm_overnight({RIDER: &"guard", NEIGHBOR: &"sleep_floor"})
	var agent := GameState.get_npc(&"turned_pavle") as InfectedAgent
	check(run.day == 2 and agent and agent.position.is_equal_approx(rider.position), "An overnight turn at the saved spot")
	check(GameState.get_all_survivors().size() == 1 and not GameState.get_survivor(RIDER), "No dead guard in the rebuilt shelter")
	check("楼内尸变" in run.last_morning_report[0] and "没人守夜" in "".join(run.last_morning_report), "The guard cannot protect anyone while turning")
	check(run.entrance().remaining == entrance, "An indoor incident doesn't cost a door")
	check(game.reload_from_save() and GameState.get_npc(&"turned_pavle") != null, "Overnight loss saved before the report")
	_tick(4)
	check(GameState.get_npc(&"turned_pavle").rising <= 0, "Resident starts searching on the new day")
	_new_day()
	GameState.infection.bite(RIDER)
	GameState.infection.bite(NEIGHBOR)
	game.game_flow.confirm_overnight({})
	check(GameState.run_state.campaign_outcome == "defeat" and not GameState.run_state.has_any_alive_survivor(), "Simultaneous overnight turns end the run")
	check(SaveManager.load_run(slot).outbreak.turned.size() == 2, "Both turns in the final checkpoint")


func _round_trip() -> void:
	_new_day()
	var neighbor := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
	neighbor.position = Vector3(4.8, 6.4, 0)
	GameState.infection.bite(NEIGHBOR)
	_enter_station()
	GameState.advance_night_clock(405 / ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC)
	GameState.infection.bite(RIDER)
	game.complete_night_evacuation(false, false, slot, false)
	var run := GameState.run_state
	var turned := GameState.get_npc(&"turned_katia") as InfectedAgent
	check(turned and turned.position.is_equal_approx(neighbor.position), "A teammate turned in the apartment during an outing")
	check(run.get_alive_survivor_ids() == [RIDER] and run.outbreak.bites[RIDER].remaining(GameState.campaign_minutes()) == 225, "A late bite still has time left at dawn")
	GameState.advance_daytime_clock(226 / GameState.daytime_rate())
	check(run.campaign_outcome == "defeat" and run.outbreak.turned.size() == 2, "The survivor turns later in the morning")
	_new_day()
	_enter_station()
	GameState.infection.bite(RIDER)
	game.complete_night_evacuation(false, false, slot, false)
	check(GameState.run_state.outbreak.turned[RIDER].is_home() and GameState.get_npc(&"turned_pavle"), "A scavenger who got back before expiry turns at home")


func _medicine() -> void:
	_new_day()
	var run := GameState.run_state
	var system := GameState.infection
	var classic := RunState.create_new_run()
	var site := &"occupied_clinic"
	var box := &"oc_cab_f0_pharmacy"
	var upstairs := &"oc_cab_f2_medstore_locked"
	check(classic.get_item_count(&"blocker") == 0 and system.doses() == 1, "One emergency dose in the outbreak only")
	check(run.get_location_summary(site).remaining_items == classic.get_location_summary(site).remaining_items + 2, "Two more in the clinic")
	check(not run.has_visited_location(site) and not classic.get_world_container_loot(box, site).has("blocker"), "Map is read-only and the original clinic is unaffected")
	check(run.remove_from_world_container(box, &"blocker", 1, site) == 1 and run.remove_from_world_container(box, &"blocker", 1, site) == 0, "Clinic cabinet does not refill")
	check(run.get_world_container_loot(upstairs, site).blocker == 1, "Second one upstairs")
	check(not system.treat(RIDER).ok and system.doses() == 1, "No wasted dose")
	system.bite(RIDER)
	system.bite(NEIGHBOR)
	run.add_item(&"bandage", 1)
	check(GameState.use_item_on_survivor(&"bandage", RIDER).ok and system.clock_for(RIDER) != null, "A bandage heals only the injury")
	var injury := run.get_survivor_state(NEIGHBOR).injury
	check(GameState.use_item_on_survivor(&"blocker", NEIGHBOR).ok and not system.clock_for(NEIGHBOR), "Treat one teammate")
	check(system.clock_for(RIDER) and run.get_survivor_state(NEIGHBOR).injury == injury and not system.treat(RIDER).ok, "No collateral cure or free dose")
	var copy := RunState.new()
	check(copy.from_json(run.to_json()) and copy.get_item_count(&"blocker") == 0, "Spent doses stay spent")
	var data := classic.to_dict()
	data.outbreak = {}
	check(copy.from_dict(data) and copy.get_item_count(&"blocker") == 1 and copy.get_world_container_loot(box, site).blocker == 1, "Upgrade pre-bite save")
	_new_day()
	run = GameState.run_state
	run.day_minutes = 1150
	system.bite(NEIGHBOR)
	_enter_station()
	system.bite(RIDER)
	check(system.doses() == 0 and not system.treat(RIDER).ok and run.get_item_count(&"blocker") == 1, "An absent warehouse at night")
	GameState.night_backpack.add_item(&"blocker", 1)
	check(not system.treat(NEIGHBOR).ok and system.doses() == 1, "No remote medication")
	check(system.treat(RIDER).ok and system.doses() == 0 and not system.clock_for(RIDER), "Scavenger uses the pack")
	system.bite(RIDER)
	check(system.clock_for(RIDER).remaining(GameState.campaign_minutes()) == 360, "A survivor can be bitten again")


func _rescue_on_return() -> void:
	_new_day()
	var run := GameState.run_state
	var system := GameState.infection
	run.day_minutes = 1180
	system.bite(NEIGHBOR)
	run.remove_item(&"blocker", 1)
	_enter_station()
	system.bite(RIDER)
	var risks := system.return_risks()
	check(risks == [NEIGHBOR, RIDER], "Rank the two people at risk by time")
	GameState.night_backpack.add_item(&"blocker", 1)
	var report := game.game_flow.finish_exploration(false, &"", true, slot, false, [NEIGHBOR, NEIGHBOR, RIDER])
	check(run.get_alive_survivor_ids() == [NEIGHBOR] and run.outbreak.turned.has(RIDER), "Only one rescue with a single dose")
	check(run.get_item_count(&"blocker") == 0 and not system.clock_for(NEIGHBOR), "New supplies can reach the person at home")
	check("林岚用了一支" in "".join(report) and "周远没撑到天亮" in "".join(report), "The report explains both outcomes")
	check(game.reload_from_save() and GameState.run_state.get_survivor_state(NEIGHBOR).get_stat("infections_stopped") == 1, "Rescue saved exactly once")
	_new_day()
	run = GameState.run_state
	run.day_minutes = 1180
	system.bite(NEIGHBOR)
	_enter_station()
	GameState.advance_night_clock(280.0 / ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC)
	system.bite(RIDER)
	check(system.return_risks() == [NEIGHBOR], "Late bite survives beyond dawn without spending a dose")
	game.game_flow.finish_exploration(false, &"", false, slot, false, [NEIGHBOR, RIDER])
	check(run.outbreak.turned.has(NEIGHBOR) and system.clock_for(RIDER) != null, "No treatment at or after the exact deadline")
	check(run.get_item_count(&"blocker") == 1, "Invalid or premature allocations never spend a dose")


func _checkpoints() -> void:
	_new_day()
	var actor := GameState.get_survivor(RIDER) as SurvivorAgent
	var workshop := GameState.get_interactable(ShelterLayoutConfig.WORKSHOP_ID) as SimpleWorkshop
	actor.position = workshop.get_interaction_stand_point(actor.position)
	GameState.select_survivor(RIDER)
	var run := GameState.run_state
	run.add_item(&"parts", 6)
	var stock := run.inventory.duplicate()
	game._on_craft_confirmed(ShelterLayoutConfig.WORKSHOP_ID, &"lockpick", 2)
	check(workshop.is_working() and run.inventory != stock, "Prepay a batch before the bite")
	GameState.infection.bite(RIDER)
	var saved := SaveManager.load_run(slot)
	check(saved.outbreak.bites.has(RIDER) and saved.inventory == stock, "Immediate bite checkpoint refunds only in the copy")
	check(workshop.is_working() and run.inventory != stock, "Live work is untouched by checkpointing")
	run.outbreak.bites[RIDER].due = GameState.campaign_minutes() + 0.01
	game.game_flow._process(0.05)
	check(not workshop.is_working() and workshop.reserved_items().is_empty(), "Transformation releases the active station")
	check(run.inventory == stock and SaveManager.load_run(slot).inventory == stock, "Exactly one refund after turning")
	_new_day()
	GameState.infection.bite(RIDER)
	GameState.infection.treat(RIDER)
	check(game.reload_from_save() and GameState.infection.doses() == 0 and not GameState.infection.clock_for(RIDER), "Immediate cure checkpoint")
	_enter_station()
	GameState.night_backpack.add_item(&"blocker", 1)
	GameState.apply_damage_to_night_scavenger(1, "感染者", true)
	check(game.reload_from_save() and GameState.infection.clock_for(RIDER) != null and GameState.infection.doses() == 1, "Night bite and pack saved together")
	GameState.infection.treat(RIDER)
	check(game.reload_from_save() and GameState.infection.doses() == 0 and not GameState.infection.clock_for(RIDER), "No restored dose or infection")


func _ring(seconds: float) -> void:
	for i in roundi(20 * seconds):
		game.world_root.area.response.tick(0.05)
		_watch().tick(0.05)


func _lure_outside() -> void:
	for recall in [false, true]:
		_new_day()
		var rider := GameState.get_survivor(RIDER) as SurvivorAgent
		rider.position = Vector3(-5.4, 0, 0)
		var other := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
		other.position = Vector3(-7.8, 0, 0)
		_almost(RIDER)
		GameState.advance_daytime_clock(0.1)
		var response := game.world_root.area.response
		check(response.at_exit(other) and response.set_clock(other) and response.clock_position == OutbreakResponse.YARD, "Clock placed in the yard")
		var alcove := GameState.get_interactable(&"shadow_u") as HidingAlcove
		other.position = alcove.get_interaction_stand_point(other.position)
		other.command_interact_with(alcove)
		_ring(2)
		check(game.game_flow.save_home_progress() and game.reload_from_save(), "Save before a ring outside")
		var agent := _watch().residents.agents[RIDER]
		check(game.world_root.area.response.clock_position == OutbreakResponse.YARD, "Yard isn't clamped to the landing")
		_ring(5.5)
		var hp := _watch().front.integrity.remaining
		check(hp in [3, 4] and GameState.run_state.outbreak.entry_busy, "Hits the gate from inside %s" % hp)
		check(game.game_flow.save_home_progress() and game.reload_from_save(), "Save the inside breach")
		agent = _watch().residents.agents[RIDER]
		for i in 300:
			_ring(0.05)
			if agent.outside and agent.position.x < -9.6:
				break
		check(agent.outside and _watch().front.integrity.remaining == 0, "Leaves on foot through damaged gate")
		var x := agent.position.x
		check(game.game_flow.save_home_progress() and game.reload_from_save(), "Save outside the graph")
		agent = _watch().residents.agents[RIDER]
		check(agent.outside and is_equal_approx(agent.position.x, x), "Continues from the pavement")
		check(_watch().front._leaf.rotation.z > 1.4, "A gate broken from inside stays outward on load")
		if recall:
			GameState.emit_noise(Vector3(-6, 0, 0), 9.0, &"player", NEIGHBOR, 1.0)
			_ring(1.25)
			check(not agent.outside and not agent.leaving and _watch().residents.agents.size() == 1, "Noise can draw them back in")
		else:
			_ring(6)
			check(GameState.run_state.outbreak.turned[RIDER].departed and not GameState.get_npc(&"turned_pavle"), "Silence after lure clears the building")
			check(not GameState.run_state.outbreak.active and not GameState.run_state.outbreak.entry_busy, "Can repair and sleep")
			game.game_flow.confirm_overnight({NEIGHBOR: &"guard"})
			check(game.reload_from_save() and _watch().residents.agents.is_empty(), "Departed teammate doesn't respawn")


func _drill_lifecycle() -> void:
	_new_day()
	var flow := game.game_flow
	var campaign := GameState.run_state
	var actor := GameState.get_survivor(NEIGHBOR) as SurvivorAgent
	actor.position = Vector3(-2.24, 3.2, 0)
	var spot := actor.position
	GameState.select_survivor(NEIGHBOR)
	game.shelter_camera.focus_on_node(actor)
	GameState.set_time_scale(0)
	GameState.infection.bite(NEIGHBOR)
	var disk := FileAccess.get_file_as_string(slot)
	campaign.add_item(&"parts", 19)
	var stock := campaign.inventory.duplicate()
	var now := campaign.day_minutes
	flow.start_drill()
	check(GameState.is_turning_drill() and GameState.run_state != campaign, "Practice owns a separate temporary run")
	check(GameState.time_scale == 1 and GameState.selected_survivor_id == RIDER, "Practice starts live on the rider")
	check(GameState.infection.clock_for(RIDER).remaining(GameState.campaign_minutes()) == 90, "Ninety campaign minutes to decide")
	check(_watch().stage == ShelterWatch.Stage.CLEAR and GameState.infection.treat(RIDER).ok, "One dose and no street patrol")
	check(not flow.save_home_progress() and not SaveManager.save_run(GameState.run_state, slot), "Autosave and direct writes blocked")
	check(not game.reload_from_save(), "Cannot load a campaign into practice")
	flow.start_drill()
	check(GameState.infection.doses() == 1, "Retry restores practice supplies")
	GameState.advance_daytime_clock(90.5 / GameState.daytime_rate())
	check(_watch().residents.agents.has(RIDER) and GameState.selected_survivor_id == NEIGHBOR, "Real home conversion in practice")
	var door := GameState.get_interactable(&"door_u_west") as InteriorDoor
	check(not door.is_open and not GameState.infection.clock_for(NEIGHBOR), "Safe while the room door is intact")
	for i in 500:
		_watch().tick(0.05)
		if GameState.infection.clock_for(NEIGHBOR):
			break
	check(door.is_open and GameState.infection.clock_for(NEIGHBOR) != null, "An idle room is searched and breached even without a noise")
	flow.leave_drill()
	check(GameState.run_state == campaign and GameState.time_scale == 0 and campaign.day_minutes == now, "Restore original paused campaign")
	check(GameState.selected_survivor_id == NEIGHBOR and GameState.get_survivor(NEIGHBOR).position.is_equal_approx(spot), "Selection and position restored")
	check(game.shelter_camera.is_focusing_node(GameState.get_survivor(NEIGHBOR)), "Follow restored on the replacement actor")
	check(campaign.inventory == stock and GameState.infection.clock_for(NEIGHBOR) != null, "Unsaved inventory and real countdown intact")
	flow.start_drill()
	GameState.infection.turn_at_home(RIDER)
	GameState.infection.turn_at_home(NEIGHBOR, true)
	await get_tree().process_frame
	check(GameState.run_state == campaign and not GameState.is_overnight_active, "Total loss in practice returns without ending the campaign")
	check(FileAccess.get_file_as_string(slot) == disk and not disk.is_empty(), "Disk unchanged through cure, restart, conversion and loss")
	check(flow.save_home_progress() and SaveManager.load_run(slot).inventory == stock, "Normal saving re-enabled")


func _import_outbreak() -> void:
	var old := slot + ".previous"
	var current := slot + ".current"
	check(SaveManager.OUTBREAK_SAVE_PATH != SaveManager.PRE_TURNING_SAVE_PATH, "Builds have separate slots")
	check(not SaveManager.boot_outbreak(current, old) and not SaveManager.has_save(current), "Fresh install starts clean")
	check(SaveManager.save_run(RunState.create_new_run(), old), "Prepare a classic slot")
	check(not SaveManager.boot_outbreak(current, old) and not SaveManager.has_save(current), "A classic save is never migrated")
	var run := RunState.create_new_run(6, true)
	run.day = 4
	run.day_minutes = 812
	run.outbreak.home = {"day": 4, "stage": ShelterWatch.Stage.WARNING, "timer": 4.5}
	run.remove_item(&"blocker", 1)
	var data := run.to_dict()
	data.outbreak.erase("bites")
	data.outbreak.erase("turned")
	var original := JSON.stringify(data)
	var file := FileAccess.open(old, FileAccess.WRITE)
	file.store_string(original)
	file.close()
	var imported := SaveManager.boot_outbreak(current, old)
	check(imported.day == 4 and imported.day_minutes == 812 and imported.outbreak.home.timer == 4.5, "Migrate the exact patrol and campaign clock")
	check(imported.get_item_count(&"blocker") == 1 and SaveManager.has_save(current), "Upgrade once on first boot")
	imported.remove_item(&"blocker", 1)
	imported.outbreak.add_bite(RIDER, BiteClock.at(4, 812))
	check(SaveManager.save_run(imported, current), "Save the new bite to a separate slot")
	check(FileAccess.get_file_as_string(old) == original, "Source unmodified byte for byte")
	check(SaveManager.save_run(run, old), "The old campaign can progress independently")
	var later := SaveManager.boot_outbreak(current, old)
	check(later.get_item_count(&"blocker") == 0 and later.outbreak.bites.has(RIDER), "The new slot wins on later launches")
	SaveManager.delete_save(old)
	SaveManager.delete_save(current)
