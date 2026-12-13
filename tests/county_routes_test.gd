extends Node

## Travel from the actual entry point, search, reload the night, come home
## and revisit. Optional native snapshots use the first argument after --.
const MAIN := preload("res://scenes/main.tscn")
const ROLES := {&"pavle": &"scavenge", &"katia": &"guard"}
var game: ShelterMain
var actor: SurvivorAgent
var folder := ""
var passed := 0
var failed := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" and not args.is_empty():
		folder = args[0]
		if not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder) != OK or not DirAccess.get_files_at(folder).is_empty():
			push_error("Choose an empty output folder")
			get_tree().quit(2)
			return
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
	var save := "user://county_route_test_%d.json" % OS.get_process_id()
	game.active_save_path = save
	add_child(game)
	game.shelter_hud.story.skip()
	game.game_flow.set_process(false)
	GameState.night_raid_roll_override = 1.0
	await get_tree().process_frame
	var ids := {}
	for id in ScavengeLocationDatabase.LOCATION_ORDER:
		var loc := ScavengeLocationDatabase.get_location(id)
		check(not ids.has(id) and loc.id == id, "Registered once " + id)
		ids[id] = true
		_geometry(loc)
		await _visit(loc)
		await get_tree().process_frame
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	if FileAccess.file_exists(save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
	print("=== County routes: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _geometry(loc: Dictionary) -> void:
	var graph := NavGraph.new()
	graph.build_from_location_config(loc)
	var entry := Vector3(loc.spawn_x, 0, 0)
	var ids := {}
	var all: Array = loc.props + loc.exterior_zones + loc.npcs + loc.room_bays + loc.partition_walls
	for thing in all:
		check(not ids.has(thing.id), "Unique " + thing.id)
		ids[thing.id] = true
	for prop in loc.props:
		var goal := Vector3(prop.x, loc.floor_levels[prop.floor] + prop.get("height", 0.0), 0)
		var outward := graph.find_path(entry, goal)
		var back := graph.find_path(goal, entry)
		check(not outward.is_empty() and outward.back().to_pos.is_equal_approx(goal)
				and not back.is_empty() and back.back().to_pos.is_equal_approx(entry), "Return route " + prop.id)
		for item in prop.get("loot", {}):
			check(ItemDatabase.has_item(item) and prop.loot[item] > 0, "Valid loot %s / %s" % [prop.id, item])
	for zone in loc.exterior_zones:
		check(not graph.find_path(entry, Vector3(zone.exit_x, 0, 0)).is_empty(), "Exit " + zone.exit_id)
	var n := 0
	for edge in graph.unique_edges:
		if edge.edge_type in [NavGraph.EdgeType.STAIR, NavGraph.EdgeType.LADDER]:
			n += 1
	check(n == loc.stairs.size() + loc.ladders.size(), "All connections " + loc.id)
	if loc.has("fixtures"):
		for i in loc.stairs + loc.ladders:
			var cut := "ladder_cutout" if i.has("x") else "stair_cutout"
			var landing: float = i.get("x", i.get("x_top", 0.0))
			check(loc.room_bays.any(func(b):
				return b.floor == i.to_floor and b.has(cut) and b[cut].x - 0.01 <= landing and b[cut].y + 0.01 >= landing
			), "Floor opening above each flight " + loc.id)
	for i in loc.floor_levels.size():
		var previous := float(loc.house_x_min)
		for room in loc.room_bays:
			if room.floor != i:
				continue
			check(is_equal_approx(previous, room.x_min) and room.x_max > room.x_min, "No holes " + room.id)
			previous = room.x_max
		check(is_equal_approx(previous, loc.house_x_max), "Floor spans the building " + loc.id)


func _freeze_actors() -> void:
	actor = GameState.get_survivor(&"pavle")
	actor.set_process(false)
	for npc in GameState.get_all_npcs():
		npc.set_process(false)


func _picture(label: String, center: Vector3) -> void:
	if folder.is_empty():
		return
	game.shelter_camera.set_process(false)
	game.shelter_camera.position = center
	game.room_fog_manager.recompute_visibility()
	game.room_fog_manager.snap_fog_visuals()
	for frame in (7 if label.ends_with("_entry") else 46):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	check(get_viewport().get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK, label)
	game.shelter_camera.set_process(true)


func _landmark(loc: Dictionary) -> void:
	var landmarks := {
		&"boiler_house": [Vector3(-2.1, 0, 0), Vector3(-1.05, 2.47, 14.2)],
		&"canteen": [Vector3(-3.45, 0, 0), Vector3(-2.56, 2.28, 14.5)],
		&"textile_depot": [Vector3(6.32, 6.4, 0), Vector3(4.12, 6.52, 16.5)],
		&"workers_hall": [Vector3(-6.67, 6.4, 0), Vector3(-3.55, 6.65, 16.6)],
		&"riverside_market": [Vector3(-19.52, 1.05, 0), Vector3(-15.1, 2.55, 15.94)],
		&"bus_station": [Vector3(-13.74, 0, 0), Vector3(-13.48, 2.32, 14.5)],
	}
	if not landmarks.has(loc.id):
		return
	var goal: Vector3 = landmarks[loc.id][0]
	var path := game.nav_graph.find_path(actor.position, goal)
	if loc.id == &"workers_hall":
		check(path.filter(func(s): return s.edge_type == NavGraph.EdgeType.STAIR).size() == 2,
				"Two flights through the auditorium to the reading room")
	if loc.id == &"riverside_market":
		check(path.filter(func(s): return s.edge_type == NavGraph.EdgeType.JUMP).size() == 2,
				"Cross both gaps beyond the market exit")
	if loc.id == &"boiler_house":
		check(path.any(func(s): return s.edge_type == NavGraph.EdgeType.LADDER)
				and path.any(func(s): return s.edge_type == NavGraph.EdgeType.STAIR), "Detour behind locked boiler door")
	check(actor.command_move_to(goal, true), "Start landmark route " + loc.id)
	for i in 700:
		actor.step_simulation(0.05)
		game.room_fog_manager.recompute_visibility()
		if not actor.is_busy():
			break
	check(actor.position.distance_to(goal) < 0.1 and game.room_fog_manager.is_world_point_visible(goal),
			"Arrive in visible room " + loc.id)
	await _picture(loc.id, landmarks[loc.id][1])


func _visit(loc: Dictionary) -> void:
	var id: StringName = loc.id
	var run := RunState.create_new_run()
	game.rebuild_world_from_run_state(run)
	var summary := run.get_location_summary(id)
	check(not run.has_visited_location(id) and summary.remaining_items > 0, "Read-only preview " + id)
	check(game.enter_night_scavenge(&"pavle", id, ROLES, BackpackInventory.new(12)), "Enter " + id)
	_freeze_actors()
	var spawn := actor.position
	check(is_equal_approx(spawn.x, loc.spawn_x) and actor.facing_x == loc.spawn_facing, "Start on correct side " + id)
	var cabinet: ScavengeCabinet
	var best := INF
	for prop in loc.props:
		var node := GameState.get_interactable(prop.id) as InteractableBase
		check(node != null and node.room_id != "", "Spawned prop in fog bay " + prop.id)
		if not prop.get("model", "").is_empty():
			var mount: ModelMount = node.get_node("Visual/ModelMount")
			var hinge := "DoorL" if prop.model == "locker" else "Lid"
			check(mount.get_model() != null and mount.get_model().find_child(hinge, true, false) != null,
					"Animated container " + prop.id)
		if node is ScavengeCabinet and not node.is_locked:
			var point := node.get_interaction_stand_point(spawn)
			if spawn.distance_to(point) < best and not game.nav_graph.find_path(spawn, point).is_empty():
				cabinet = node
				best = spawn.distance_to(point)
	check(cabinet != null, "Reachable unlocked cabinet " + id)
	if not cabinet:
		game.complete_night_evacuation(false, false, "", false)
		return
	if loc.has("fixtures"):
		await _picture(String(id) + "_entry", Vector3(spawn.x * 0.71, 2.85, 17.2))
	var cid := cabinet.interactable_id
	check(actor.command_interact_with(cabinet, true), "Walk to " + cid)
	for i in 620:
		actor.step_simulation(0.05)
		game.room_fog_manager.recompute_visibility()
		if cabinet.is_searched:
			break
	check(cabinet.is_searched and game.shelter_hud.night_loot_panel.is_panel_open(), "Searched " + cid)
	game.shelter_hud.close_non_overnight_modals()
	var item: StringName = cabinet_contents(cid, id).keys()[0]
	var original := int(cabinet_contents(cid, id)[item])
	check(GameState.transfer_container_to_backpack(cid, item, 1) == 1, "Take item " + cid)
	check(game.game_flow.save_night_progress() and game.reload_from_save(), "Night save " + id)
	_freeze_actors()
	check(GameState.active_location_id == id and GameState.night_backpack.get_item_count(item) == 1, "Loaded pack " + id)
	check(int(cabinet_contents(cid, id).get(item, 0)) == original - 1, "Loaded contents " + cid)
	check(GameState.get_interactable(cid).is_searched, "Loaded search state " + cid)
	var lid := GameState.get_interactable(cid).find_child("Lid", true, false) as Node3D
	if lid:
		check(lid.rotation.x < -1.2, "Raised lid restored " + cid)
	await _landmark(loc)
	var before := GameState.run_state.get_item_count(item)
	game.complete_night_evacuation(false, false, "", false)
	check(GameState.run_state.get_item_count(item) == before + 1, "Home deposit " + id)
	var report := "\n".join(GameState.run_state.last_morning_report)
	check(not report.contains("夜间冲突中负伤") and report.contains("伤情记录"), "Existing injury only " + id)
	check(game.enter_night_scavenge(&"pavle", id, ROLES, BackpackInventory.new(12)), "Revisit " + id)
	check(GameState.get_interactable(cid).is_searched and int(cabinet_contents(cid, id).get(item, 0)) == original - 1, "No duplicate stock " + cid)
	_freeze_actors()
	await _letter(id)
	game.complete_night_evacuation(false, false, "", false)
	var title := String(CountyStories.get_letter(id).title)
	check(GameState.run_state.last_morning_report.any(func(line): return line.contains(title)), "Read reply " + id)


func cabinet_contents(cid: StringName, id: StringName) -> Dictionary:
	return GameState.run_state.get_world_container_loot(cid, id)


func _read(notice: CountyLetter) -> void:
	check(actor.command_interact_with(notice, true), "Walk to notice " + notice.site)
	for i in 660:
		actor.step_simulation(0.05)
		game.room_fog_manager.recompute_visibility()
		if game.shelter_hud.letter_panel.is_panel_open():
			break
	check(game.shelter_hud.letter_panel.is_panel_open() and not GameState.is_clock_running(),
			"Pause to read " + notice.site)


func _letter(id: StringName) -> void:
	var letter_id := CountyLetter.letter_id(id)
	var notice := GameState.get_interactable(letter_id) as CountyLetter
	var letter := CountyStories.get_letter(id)
	var panel := game.shelter_hud.letter_panel
	check(notice != null and notice.room_id != "" and not notice.reader_present(), "Real letter " + id)
	if not notice:
		return
	panel.open_for_notice(letter_id)
	check(not panel.is_panel_open(), "Cannot read remotely " + id)
	await _read(notice)
	var pick := 0
	for i in letter.choices.size():
		if letter.choices.values()[i].has("cost"):
			pick = i
			check(panel.get_node("%Rows").get_child(i).get_node("%Select").disabled, "Show missing supplies " + id)
	check(game.room_fog_manager.is_interactable_visible(notice), "Visible in this room " + id)
	panel.get_node("%Later").pressed.emit()
	check(not panel.is_panel_open() and CountyErrands.result(GameState.run_state, id) == ""
			and notice.can_interact(), "Leave for later " + id)
	if id in [&"canteen", &"workers_hall"]:
		await _picture(String(id) + "_notice", Vector3(notice.position.x * 0.62, notice.position.y + 2.24, 14.5))
	var key: String = letter.choices.keys()[pick]
	var outcome: Dictionary = letter.choices[key]
	for item in outcome.get("cost", {}):
		GameState.night_backpack.add_item(item, outcome.cost[item])
	await _read(notice)
	if id in [&"ruined_grocery", &"canteen", &"boiler_house"]:
		await _picture(String(id) + "_letter", Vector3(notice.position.x, notice.position.y + 2.05, 14.5))
	var btn: Button = panel.get_node("%Rows").get_child(pick).get_node("%Select")
	check(not btn.disabled, "Choice enabled " + id)
	for frame in 4:
		await get_tree().process_frame
	var scroll: ScrollContainer = panel.get_node("%Scroll")
	check(scroll.get_global_rect().grow(1.0).encloses(panel.get_node("%Rows").get_global_rect()),
			"Both outcomes visible " + id)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = btn.get_global_rect().get_center()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		get_viewport().push_input(click, true)
	check(not panel.is_panel_open() and CountyErrands.result(GameState.run_state, id) == key,
			"Confirmed choice " + id)
	check(GameState.get_interactable(letter_id) == null and not game.shelter_hud._bubbles.has(letter_id),
			"Retire notice and bubble " + id)
	var pack := GameState.night_backpack.to_item_counts()
	check(game.reload_from_save(), "Auto-save immediately after decision " + id)
	_freeze_actors()
	check(GameState.night_backpack.to_item_counts() == pack and GameState.get_interactable(letter_id) == null
			and CountyErrands.result(GameState.run_state, id) == key, "Resolved exactly once " + id)
