extends Node

## Exercise the window-close path against an isolated slot. The main scene
## is destroyed between boots, and no live inventory or map is reused.
const MAIN: PackedScene = preload("res://scenes/main.tscn")
const CLINIC := &"occupied_clinic"
const CABINET := &"oc_cab_f1_ward"
const DOOR := &"oc_door_f1_west"
const NPC := &"oc_npc_guard_1"
const ROLES := {&"katia": &"scavenge", &"pavle": &"guard"}
const IN_WARD := Vector3(-6.25, 3.2, 0)
const NPC_HALL := Vector3(2.25, 3.2, 0)
const AT_HOME := Vector3(4.75, 0, 0)
const AFTER_MIDNIGHT := 1497.5
var _slot := "user://night_resume_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var _main: ShelterMain
var _passed := 0
var _failed := 0
var _home_inventory: Dictionary
var _cabinet_contents: Dictionary
var _pack_slots: Array[Dictionary]


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("[FAIL] " + label)


func _boot() -> void:
	_main = MAIN.instantiate() as ShelterMain
	_main.active_save_path = _slot
	add_child(_main)
	_main.game_flow.set_process(false)
	_check(_main.shelter_hud.story.is_panel_open(), "Boot opens the story before loading")
	_check(_main.reload_from_save(), "Load the saved session manually")
	GameState.night_raid_roll_override = 1.0


func _shutdown() -> void:
	_main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.reset_runtime(true)


func _run() -> void:
	seed(21)
	AudioManager.settings_path = _slot + ".cfg"
	# Plain campaign saves without a running expedition still open at home.
	var day := RunState.create_new_run()
	day.day = 3
	day.add_item(&"wood", 4)
	day.add_item(&"bandage", 3)
	_check(SaveManager.save_run(day, _slot), "Create a regular day save")
	_boot()
	_check(_main.world_root.area is ShelterArea and GameState.run_state.day == 3,
		"Loading a save without an expedition opens the shelter")
	_prepare_night()
	_main.game_flow.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_check(GameState.is_night_scavenge_active() and GameState.run_state.day == 3,
		"Window close does not settle or advance the night")
	await _shutdown()
	_boot()
	var resumed := _check_night()
	if resumed:
		# A second load must replace the current scene, not layer another
		# exploration on top or deduct the packed supplies again.
		var previous := _main.world_root.area.get_instance_id()
		GameState.night_minutes += 7.0
		_main.shelter_hud.open_night_backpack_panel()
		_check(_main.reload_from_save(), "Manual reload accepts the same slot")
		_check(_main.world_root.area.get_instance_id() != previous, "Reload rebuilt the live area")
		resumed = _check_night()
	if resumed:
		_check(not _main.complete_night_evacuation(false).is_empty(), "Resume can evacuate")
		_check(_main.complete_night_evacuation(false).is_empty(), "Duplicate evacuation ignored")
		_check_dawn()
		await _shutdown()
		_boot()
		_check_dawn()
	if _main.world_root.area is ShelterArea:
		_check_autosaves()
	await _shutdown()
	SaveManager.delete_save(_slot)
	AudioManager.delete_settings(AudioManager.settings_path)
	_check(not SaveManager.has_save(_slot), "Temporary save removed")
	print("=== Night resume: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _prepare_night() -> void:
	var run := GameState.run_state
	var actor := GameState.get_survivor(&"katia") as SurvivorAgent
	actor.position = AT_HOME
	var pack := BackpackInventory.new(10)
	for id in [&"bandage", &"wood"]:
		var count := 3 if id == &"bandage" else 4
		_check(run.remove_item(id, count) and pack.add_item(id, count) == count, "Pack " + id)
	_home_inventory = run.inventory.duplicate(true)
	run.set_location_npc_hp(CLINIC, NPC, 57.0)
	_check(_main.enter_night_scavenge(&"katia", CLINIC, ROLES, pack), "Enter the clinic")
	actor = GameState.get_selected_survivor() as SurvivorAgent
	actor.position = Vector3(0.45, 0, 0)
	_main.room_fog_manager.recompute_visibility()
	actor.position = IN_WARD
	actor.facing_x = -1.0
	var npc := GameState.get_npc(NPC) as NightNpcAgent
	npc.position = NPC_HALL
	npc.facing_x = 1.0
	GameState.night_minutes = AFTER_MIDNIGHT
	(GameState.get_interactable(DOOR) as InteriorDoor).auto_open_for_passage()
	_main.room_fog_manager.recompute_visibility()
	(GameState.get_interactable(CABINET) as ScavengeCabinet).complete_work(actor.survivor_id)
	_check(GameState.transfer_container_to_backpack(CABINET, &"bandage", 2) == 2, "Take two bandages")
	# Removing from the first wood stack leaves [one, two]. Repacking by
	# totals would silently reorder the bandages and merge the wood stacks.
	_check(GameState.transfer_backpack_slot_to_container(CABINET, 1, 1) == 1, "Return one wood")
	_pack_slots = pack.get_slots_copy()
	_cabinet_contents = run.get_world_container_loot(CABINET, CLINIC).duplicate(true)
	_check(_main.shelter_hud.night_loot_panel.visible and not GameState.is_clock_running(),
		"Close while the loot panel has paused the clock")


func _check_night() -> bool:
	var night := GameState.is_night_scavenge_active() and _main.world_root.area is ExplorationArea
	_check(night, "Resume in exploration instead of returning home")
	if not night:
		return false
	var run := GameState.run_state
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	var fog := _main.room_fog_manager
	var door := GameState.get_interactable(DOOR) as InteriorDoor
	var cabinet := GameState.get_interactable(CABINET) as ScavengeCabinet
	var npc := GameState.get_npc(NPC) as NightNpcAgent
	_check(_main.world_root.get_child_count() == 1 and _main.build_slot_manager == null
		and GameState.get_all_survivors().size() == 1 and GameState.get_all_npcs().size() == 2,
		"Exactly one area and one set of clinic actors")
	_check(run.day == 3 and GameState.active_location_id == CLINIC
		and is_equal_approx(GameState.night_minutes, AFTER_MIDNIGHT), "Clinic, date and time after midnight")
	_check(actor != null and actor.survivor_id == &"katia" and actor.position.is_equal_approx(IN_WARD)
		and actor.facing_x < 0.0, "Scavenger position and facing on the second floor")
	_check(fog != null and fog == GameState.active_fog_manager and fog.is_room_visible("oc_f1_ward"),
		"Visibility initialized at the restored location")
	_check(fog != null and fog.get_room_visibility("oc_f0_corridor") == RoomFogManager.RoomVis.EXPLORED_DIM,
		"A previously visited room on another floor remains explored but out of sight")
	_check(GameState.is_clock_running() and not _main.shelter_hud.night_loot_panel.visible
		and _main.shelter_hud._night_top_bar.visible, "Night HUD without the old modal pause")
	_check(GameState.night_assignments == ROLES and GameState.night_scavenger_id == &"katia",
		"Assignments preserved for the morning")
	_check(GameState.night_backpack.capacity == 10 and GameState.night_backpack.get_slots_copy() == _pack_slots,
		"Exact backpack capacity, slot order and counts")
	_check(GameState.night_brought_in_items == {"bandage": 3, "wood": 4} and run.inventory == _home_inventory,
		"Departure counts are separate from loot and supplies are deducted only once")
	_check(door != null and door.is_open and cabinet != null and cabinet.is_searched
		and run.get_world_container_loot(CABINET, CLINIC) == _cabinet_contents, "Open door and partially looted cabinet")
	_check(npc != null and is_equal_approx(npc.hp, 57.0), "Existing NPC state survives the restart")
	_check(npc != null and npc.position.is_equal_approx(NPC_HALL) and npc.facing_x > 0.0,
		"NPC position and direction survive the restart")
	return true


func _check_dawn() -> void:
	var run := GameState.run_state
	var actor := GameState.get_survivor(&"katia") as SurvivorAgent
	var stats := run.get_survivor_state(&"katia")
	_check(run.day == 4 and not GameState.is_night_scavenge_active() and _main.world_root.area is ShelterArea
		and _main.world_root.get_child_count() == 1 and GameState.get_all_npcs().is_empty(), "No stale night after dawn")
	_check(actor != null and actor.position.is_equal_approx(AT_HOME), "Clinic coordinates never replace shelter coordinates")
	_check(run.get_item_count(&"wood") == int(_home_inventory.get("wood", 0)) + 3
		and run.get_item_count(&"bandage") == int(_home_inventory.get("bandage", 0)) + 5,
		"Deposit only the final backpack once")
	_check(stats.get_stat("night_scavenges") == 1 and stats.get_stat("items_looted") == 2,
		"Count only newly acquired items in the morning")


func _check_autosaves() -> void:
	# No close notification here. Read back from the slot after the first
	# frame, then after a separate interval of five seconds at normal speed.
	var day := GameState.run_state.day
	_check(_main.enter_night_scavenge(&"katia", &"abandoned_house", ROLES, BackpackInventory.new(10)),
		"Enter a second map to test automatic checkpoints")
	_main.game_flow._process(1.0 / 60.0)
	var resumed := _main.reload_from_save() and GameState.active_location_id == &"abandoned_house"
	_check(resumed and GameState.run_state.day == day, "First frame checkpoints the departure")
	if not resumed:
		return
	_main.game_flow._process(1.0 / 60.0)
	var deck := Vector3(-15.15, 1.05, 0)
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	actor.position = deck
	for i in 10:
		_main.game_flow._process(0.5)
	var minutes := GameState.night_minutes
	_check(_main.reload_from_save() and GameState.run_state.day == day
		and absf(GameState.night_minutes - minutes) < 0.1, "Five-second checkpoint advances the same night")
	actor = GameState.get_selected_survivor() as SurvivorAgent
	_check(actor != null and actor.position.is_equal_approx(deck), "Checkpoint restores the raised deck height")
	var graph := _main.nav_graph
	_check(graph.resume_point(-14.5, 1.05).is_equal_approx(Vector3(-14.65, 1.05, 0)),
		"Resume from a jump on the closest side of the gap")
	_check(graph.resume_point(0.75, 2.4).is_equal_approx(Vector3(1.5, 3.2, 0)),
		"Resume from stairs at a real landing")
	var alcove := GameState.get_interactable(&"ah_hide_f0_hall") as HidingAlcove
	actor.position = alcove.get_interaction_stand_point(actor.position)
	_check(actor.command_interact_with(alcove) and actor.is_hiding_undetected(), "Enter cover")
	_check(_main.game_flow.save_night_progress() and _main.reload_from_save(), "Reload from cover")
	actor = GameState.get_selected_survivor() as SurvivorAgent
	alcove = GameState.get_interactable(&"ah_hide_f0_hall") as HidingAlcove
	_check(actor.is_hiding_undetected() and alcove.active_worker_id == actor.survivor_id,
		"Resume the existing hiding state")
	actor.interrupt_current_task()
	_check(not actor.is_hiding() and not alcove.is_working(), "Restored cover releases normally")
