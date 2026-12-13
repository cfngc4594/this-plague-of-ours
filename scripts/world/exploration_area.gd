class_name ExplorationArea
extends GameplayArea

## Locations supply geometry and spawn data. Persistent lock and NPC state
## must be applied before first pathfinding and visibility queries.
@onready var fog: RoomFogManager = $RoomFogManager
@onready var _npcs_root: Node3D = $NightNpcs


func capture_progress(scavenger: SurvivorAgent) -> Dictionary:
	var people := {}
	for npc in GameState.get_all_npcs():
		if npc is NightNpcAgent and not npc.is_downed():
			people[String(npc.npc_id)] = npc.capture_presence()
	var snapshot := {
		"x": scavenger.position.x, "y": scavenger.position.y, "facing": scavenger.facing_x,
		"alcove": String(scavenger.get_active_interactable().interactable_id) if scavenger.is_hiding() else "",
		"hidden": scavenger.is_hiding_undetected(),
		"explored": fog.explored_rooms(), "people": people,
	}
	if response:
		snapshot.response = response.snapshot()
	return snapshot


func populate(loc: Dictionary, resume: Dictionary = {}) -> SurvivorAgent:
	_location = loc
	var location_id := GameState.get_active_location_id()
	var scavenger_id := GameState.night_scavenger_id
	GameState.set_active_world_floors(loc["floor_levels"], loc["floor_x_bounds"])
	shelter_builder.build_night_location(loc)
	var rs: RunState = GameState.run_state
	var mats: ProceduralMaterials = shelter_builder.materials

	# Compute currently locked doors from RunState.visited_locations
	var initial_locked_doors: Dictionary = {}
	for p in loc.get("partition_walls", []):
		if not p.get("has_door", false):
			continue
		var did := StringName(p["door_id"])
		if rs.is_world_door_locked(did, bool(p.get("starts_locked", false)), location_id):
			initial_locked_doors[did] = {"floor": int(p["floor"]), "x": float(p["x"])}

	nav_graph.build_from_location_config(loc, initial_locked_doors)
	nav_debug.setup(nav_graph)
	GameState.door_unlocked.connect(_on_door_unlocked)
	GameState.npc_downed.connect(_on_npc_downed)
	_spawn_doors(loc.get("partition_walls", []))
	_spawn_props(loc.get("props", []))
	var floor_levels: Array = loc["floor_levels"]
	var letter := CountyStories.get_letter(location_id)
	if not letter.is_empty() and CountyErrands.result(rs, location_id).is_empty():
		var notice := _props.letter_scene.instantiate() as CountyLetter
		notice.room_id = _bay_id(letter.x, letter.floor)
		notice.position = PropLayout.letter_position(letter, floor_levels)
		_props.add_child(notice)
		notice.configure(location_id, letter)
	# Restore dynamic loot bundles (downed NPC loot packs & fallen scavenger packs)
	var dyn_bundles: Dictionary = rs.get_dynamic_loot_bundles(location_id)
	for cid_key in dyn_bundles.keys():
		var cid := StringName(cid_key)
		if not rs.has_world_container_loot(cid, location_id):
			continue
		var dinfo: Dictionary = dyn_bundles[cid_key]
		var bfidx: int = clampi(int(dinfo.get("floor", 0)), 0, floor_levels.size() - 1)
		var bpos := Vector3(float(dinfo.get("x", 0.0)), float(floor_levels[bfidx]), float(dinfo.get("z", -0.38)))
		var brid: String = _bay_id(bpos.x, bfidx)
		_spawn_loot_bundle(cid, String(dinfo.get("label", "掉落物资")), bfidx, bpos, brid)

	# Both street exits use the same configurable scene.
	for ext in loc.get("exterior_zones", []):
		var ez := _props.exit_scene.instantiate() as ExitZone
		ez.room_id = String(ext["id"])
		_props.add_child(ez)
		ez.build_exit(StringName(ext["exit_id"]), String(ext["name"]), float(ext["exit_x"]), mats)

	# Spawn the chosen survivor at the entry point supplied by this location.
	var scav_cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(scavenger_id)
	if scav_cfg.is_empty():
		scav_cfg = ShelterLayoutConfig.get_survivor_configs()[0]

	var scavenger := _spawn_survivor(scav_cfg, {
		"floor": int(loc.get("spawn_floor", 0)),
		"x": float(loc.get("spawn_x", -9.8)),
		"facing": float(resume.get("facing", loc.get("spawn_facing", 1.0))),
	})
	if resume.has("x") and resume.has("y"):
		scavenger.position = nav_graph.resume_point(float(resume.x), float(resume.y))
	scavenger.set_night_visibility_boost(true)

	fog.setup(loc, scavenger, resume.get("explored", []))
	GameState.active_fog_manager = fog
	_spawn_npcs(loc.get("npcs", []), resume.get("people", {}))
	if rs.outbreak:
		response = OutbreakResponse.new()
		if resume.get("response") is Dictionary:
			response.restore(resume.response, nav_graph)
		_spawn_infected(loc, resume.get("people", {}))
	var alcove := GameState.get_interactable(StringName(resume.get("alcove", ""))) as HidingAlcove
	if alcove:
		scavenger.resume_hiding(alcove, bool(resume.get("hidden", false)))
	return scavenger


func _spawn_npcs(configs: Array, people: Dictionary) -> void:
	var rs := GameState.run_state
	var location_id := GameState.get_active_location_id()
	for npc_cfg in configs:
		var nid := StringName(npc_cfg["id"])
		var persisted_npc: Dictionary = rs.get_location_npc_state(location_id, nid)
		var scene := preload("res://scenes/characters/outbreak_local.tscn") if rs.outbreak else preload("res://scenes/characters/night_npc.tscn")
		var npc := scene.instantiate() as NightNpcAgent
		_npcs_root.add_child(npc)
		npc.setup(npc_cfg, nav_graph, persisted_npc)
		if npc is OutbreakLocal:
			npc.remember_layout(_location.room_bays)
		if people.get(String(nid)) is Dictionary and not npc.is_downed():
			npc.restore_presence(people[String(nid)])
		npc.refresh_fog_visibility()


func _spawn_infected(loc: Dictionary, people: Dictionary) -> void:
	var rs := GameState.run_state
	var search_graph := NavGraph.new()
	search_graph.build_from_location_config(loc)
	var residents := OutbreakSites.occupants(loc.id, rs.outbreak.turned)
	rs.locations.ensure_population(loc.id, residents)
	for spec in residents:
		var record := rs.get_location_npc_state(loc.id, spec.id)
		var hunter := preload("res://scenes/characters/infected.tscn").instantiate() as InfectedAgent
		_npcs_root.add_child(hunter)
		hunter.configure(spec, search_graph, loc.room_bays, record)
		if InfectedAgent.can_resume(people.get(String(spec.id))) and not hunter.is_downed():
			hunter.restore_presence(people[String(spec.id)])


func _exit_tree() -> void:
	if GameState.door_unlocked.is_connected(_on_door_unlocked):
		GameState.door_unlocked.disconnect(_on_door_unlocked)
	if GameState.npc_downed.is_connected(_on_npc_downed):
		GameState.npc_downed.disconnect(_on_npc_downed)


func _on_door_unlocked(door_id: StringName) -> void:
	if nav_graph != null:
		nav_graph.set_door_locked(door_id, false)
	if nav_debug != null:
		nav_debug.rebuild_for_graph(nav_graph)


func _on_npc_downed(_npc_id: StringName, loot_container_id: StringName, label: String, floor_idx: int, world_pos: Vector3) -> void:
	var rid: String = ""
	if GameState.is_night_scavenge_active() and is_instance_valid(fog):
		rid = fog.find_room_at(world_pos.x, floor_idx)
	_spawn_loot_bundle(loot_container_id, label, floor_idx, world_pos, rid)
