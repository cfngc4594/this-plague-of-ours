class_name ShelterMain
extends Node3D

## Root orchestrator for the 3D cutaway survival game (Phase 1 + Phase 2 + Phase 3A).
## Cleanly switches between the Daytime Shelter and 2/3-story Night Scavenging Locations
## strictly from GameState.run_state with zero leaked nodes or dangling signals.

static var skip_autoload_on_boot: bool = false

var nav_graph: NavGraph
var shelter_builder: ShelterBuilder
var build_slot_manager: BuildSlotManager
var room_fog_manager: RoomFogManager
var shelter_camera: ShelterCamera
var nav_debug: NavDebugVisualizer
var charcoal_overlay: CharcoalOverlay
var shelter_hud: ShelterHud
var weather_atmosphere: WeatherAtmosphere

var _world_env: WorldEnvironment
var _dir_light: DirectionalLight3D
var _interactables_root: Node3D
var _survivors_root: Node3D
var _npcs_root: Node3D
var _is_evacuating: bool = false
var active_save_path: String = SaveManager.DEFAULT_SAVE_PATH


func _ready() -> void:
	var loaded_from_save: bool = false
	if not skip_autoload_on_boot and SaveManager.has_save():
		var loaded: RunState = SaveManager.load_run()
		if loaded != null:
			GameState.load_run_state(loaded)
			loaded_from_save = true
	if not loaded_from_save:
		GameState.reset_runtime(true)

	_setup_environment_and_exterior_light()
	_build_world_and_navigation()

	_interactables_root = Node3D.new()
	_interactables_root.name = "Interactables"
	add_child(_interactables_root)

	_survivors_root = Node3D.new()
	_survivors_root.name = "Survivors"
	add_child(_survivors_root)

	_npcs_root = Node3D.new()
	_npcs_root.name = "NightNpcs"
	add_child(_npcs_root)

	_spawn_daytime_entities_from_run_state()
	_setup_camera_and_overlays()

	GameState.facility_built.connect(_on_facility_built)
	GameState.door_unlocked.connect(_on_door_unlocked)
	GameState.night_evacuation_triggered.connect(_on_night_evacuation_triggered)
	GameState.npc_downed.connect(_on_npc_downed)
	GameState.night_scavenger_died.connect(_on_night_scavenger_died)
	GameState.survivor_recruited.connect(_on_survivor_recruited)
	GameState.away_helper_changed.connect(_on_away_helper_changed)
	_sync_daytime_weather_visuals()
	GameState.emit_time_update()
	GameState.emit_temperature_update()
	GameState.inventory_changed.emit()
	AudioManager.sync_environment_from_game_state()

	if GameState.run_state != null and not GameState.run_state.has_any_alive_survivor():
		GameState.is_overnight_active = true
		if shelter_hud != null and shelter_hud.overnight_panel != null:
			shelter_hud.overnight_panel.show_game_over_memorial(GameState.run_state.day, GameState.run_state.last_morning_report)
		return
	if GameState.run_state != null and GameState.run_state.is_victory_reached():
		GameState.is_overnight_active = true
		if shelter_hud != null and shelter_hud.overnight_panel != null:
			shelter_hud.overnight_panel.show_victory_epilogue(GameState.run_state.day, GameState.run_state.last_morning_report)
		return

	var selected: Node = GameState.get_selected_survivor()
	if selected is Node3D:
		var welcome: String = (
			"已读取存档：第 %d 天。" % GameState.run_state.day
			if loaded_from_save
			else "第 1 天。搜集物资、在工作台建造床、炉灶与撬锁工具，入夜后外出拾荒。"
		)
		GameState.emit_toast((selected as Node3D).global_position + Vector3(0.0, 2.0, 0.0), welcome, loaded_from_save)


func _process(delta: float) -> void:
	if GameState.is_night_scavenge_active():
		GameState.advance_night_clock(delta)
	else:
		GameState.advance_daytime_clock(delta)


func _setup_environment_and_exterior_light() -> void:
	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	add_child(_world_env)

	_dir_light = DirectionalLight3D.new()
	_dir_light.name = "ExteriorDirectionalLight"
	_dir_light.shadow_enabled = false
	add_child(_dir_light)

	weather_atmosphere = WeatherAtmosphere.new()
	add_child(weather_atmosphere)
	weather_atmosphere.setup()

	_apply_lighting_preset(false)


func _sync_daytime_weather_visuals() -> void:
	if GameState.is_night_scavenge_active():
		if weather_atmosphere != null:
			weather_atmosphere.set_cold_wave_active(false)
		return
	var is_cold: bool = GameState.run_state != null and GameState.run_state.is_cold_wave_day()
	_apply_lighting_preset(false, is_cold)
	if weather_atmosphere != null:
		weather_atmosphere.set_cold_wave_active(is_cold)


## Switches sky, ambient, fog, and directional light cleanly between Day Overcast, Freezing Cold Wave, & Cold Dark Night.
func _apply_lighting_preset(is_night: bool, is_cold_wave: bool = false) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY

	var sky_mat := ProceduralSkyMaterial.new()
	if is_night:
		# Cold moonlit slate-teal night sky (ref_04 / ref_05): gloomy yet clearly legible outdoors!
		sky_mat.sky_top_color = Color(0.08, 0.12, 0.16)
		sky_mat.sky_horizon_color = Color(0.20, 0.27, 0.33)
		sky_mat.sky_curve = 0.22
		sky_mat.ground_bottom_color = Color(0.05, 0.07, 0.09)
		sky_mat.ground_horizon_color = Color(0.14, 0.19, 0.24)
		sky_mat.sun_angle_max = 8.0

		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.30, 0.38, 0.45)
		env.ambient_light_energy = 0.50

		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = Color(0.17, 0.23, 0.29)
		env.fog_light_energy = 0.80
		env.fog_depth_begin = 15.0
		env.fog_depth_end = 54.0
		env.fog_depth_curve = 1.2

		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 1.12

		_dir_light.light_color = Color(0.66, 0.80, 0.90)
		_dir_light.light_energy = 0.44
		_dir_light.rotation_degrees = Vector3(-28.0, 16.0, 0.0)
	else:
		if is_cold_wave:
			# Crisp bright wintry misty blizzard sky (ref_01 snowstorm!) with stark interior chiaroscuro
			sky_mat.sky_top_color = Color(0.36, 0.43, 0.52)
			sky_mat.sky_horizon_color = Color(0.80, 0.85, 0.90)
			sky_mat.sky_curve = 0.22
			sky_mat.ground_bottom_color = Color(0.42, 0.48, 0.54)
			sky_mat.ground_horizon_color = Color(0.74, 0.80, 0.86)
			sky_mat.sun_angle_max = 10.0

			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.32, 0.38, 0.46)
			env.ambient_light_energy = 0.34

			env.fog_enabled = true
			env.fog_mode = Environment.FOG_MODE_DEPTH
			env.fog_light_color = Color(0.72, 0.78, 0.84)
			env.fog_light_energy = 0.95
			# Keep fog strictly BEHIND the cutaway house (camera Z=26.2 -> back wall at ~28.6m)
			# so interior blacks stay deep & razor crisp while distant pines/ruins melt into winter mist!
			env.fog_depth_begin = 30.0
			env.fog_depth_end = 60.0
			env.fog_depth_curve = 1.05

			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			env.tonemap_exposure = 1.12

			_dir_light.light_color = Color(0.76, 0.86, 0.98)
			_dir_light.light_energy = 0.34
			_dir_light.rotation_degrees = Vector3(-26.0, -18.0, 0.0)
		else:
			# Bright cold overcast wartime sky (ref_01!) so dark cutaway house, pine trees & utility pole pop crisply
			sky_mat.sky_top_color = Color(0.34, 0.40, 0.47)
			sky_mat.sky_horizon_color = Color(0.76, 0.80, 0.85)
			sky_mat.sky_curve = 0.22
			sky_mat.ground_bottom_color = Color(0.30, 0.35, 0.40)
			sky_mat.ground_horizon_color = Color(0.66, 0.71, 0.76)
			sky_mat.sun_angle_max = 10.0

			# Balanced moody ambient light inside rooms -> dramatic ref_01 / ref_02 lamp pools with crisp readable furniture!
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.30, 0.35, 0.42)
			env.ambient_light_energy = 0.34

			env.fog_enabled = true
			env.fog_mode = Environment.FOG_MODE_DEPTH
			env.fog_light_color = Color(0.66, 0.72, 0.78)
			env.fog_light_energy = 0.92
			# Keep fog strictly BEHIND the cutaway house (camera Z=26.2 -> back wall at ~28.6m)
			# so interior shadows & black cutaway frame stay razor deep while exterior skyline fades into mist!
			env.fog_depth_begin = 30.0
			env.fog_depth_end = 62.0
			env.fog_depth_curve = 1.05

			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			env.tonemap_exposure = 1.12

			_dir_light.light_color = Color(0.76, 0.83, 0.92)
			_dir_light.light_energy = 0.34
			_dir_light.rotation_degrees = Vector3(-26.0, -18.0, 0.0)

	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	_world_env.environment = env


func _build_world_and_navigation() -> void:
	shelter_builder = ShelterBuilder.new()
	shelter_builder.name = "ShelterWorld"
	add_child(shelter_builder)
	shelter_builder.build_shelter()

	nav_graph = NavGraph.new()
	nav_graph.build_default_shelter_graph()

	nav_debug = NavDebugVisualizer.new()
	nav_debug.name = "NavDebugVisualizer"
	add_child(nav_debug)
	nav_debug.setup(nav_graph)

	build_slot_manager = BuildSlotManager.new()
	add_child(build_slot_manager)
	build_slot_manager.setup()


func _clear_dynamic_world_nodes() -> void:
	if is_instance_valid(room_fog_manager):
		if room_fog_manager.get_parent() != null:
			room_fog_manager.get_parent().remove_child(room_fog_manager)
		room_fog_manager.queue_free()
		room_fog_manager = null
	GameState.active_fog_manager = null

	for c in _interactables_root.get_children():
		_interactables_root.remove_child(c)
		c.queue_free()
	for c in _survivors_root.get_children():
		_survivors_root.remove_child(c)
		c.queue_free()
	if _npcs_root != null:
		for c in _npcs_root.get_children():
			_npcs_root.remove_child(c)
			c.queue_free()


## Populates all daytime shelter doors, workshop, rubble/loot bundles, cabinets, built facilities, and survivors.
func _spawn_daytime_entities_from_run_state() -> void:
	var rs: RunState = GameState.run_state
	var mats: ProceduralMaterials = shelter_builder.materials

	for p in ShelterLayoutConfig.get_partition_walls():
		if not p.get("has_door", false):
			continue
		var did := StringName(p["door_id"])
		var starts_open: bool = bool(rs.door_states.get(String(did), p.get("starts_open", false)))
		var door := InteriorDoor.new()
		_interactables_root.add_child(door)
		door.build_door(did, p["door_label"], p["floor"], p["x"], starts_open, mats, false)

	var ws := SimpleWorkshop.new()
	_interactables_root.add_child(ws)
	var ws_y: float = ShelterLayoutConfig.FLOOR_LEVELS[ShelterLayoutConfig.WORKSHOP_FLOOR]
	ws.build_workshop(
		ShelterLayoutConfig.WORKSHOP_ID,
		ShelterLayoutConfig.WORKSHOP_FLOOR,
		Vector3(ShelterLayoutConfig.WORKSHOP_X, ws_y, ShelterLayoutConfig.WORKSHOP_Z),
		mats
	)

	# Front-door visitor knocking point + exterior greybox visitor silhouette
	var front_door := FrontDoorVisitor.new()
	_interactables_root.add_child(front_door)
	front_door.build_front_door(mats)

	# Exterior wall breaches (boardable for home defense & insulation)
	for b_cfg in ShelterLayoutConfig.get_wall_breaches():
		var bid := StringName(b_cfg["id"])
		var breach := WallBreach.new()
		_interactables_root.add_child(breach)
		breach.build_breach(b_cfg, mats, rs.is_breach_patched(bid))

	for item in ShelterLayoutConfig.get_prop_interactables():
		var iid := StringName(item["id"])
		var floor_idx: int = int(item["floor"])
		var fy: float = ShelterLayoutConfig.FLOOR_LEVELS[floor_idx]
		var pos := Vector3(item["x"], fy, item["z"])

		if item["type"] == "rubble":
			if not rs.is_rubble_cleared(iid):
				var rubble := RubblePile.new()
				_interactables_root.add_child(rubble)
				rubble.build_rubble(iid, item["label"], floor_idx, pos, mats)
				rubble.cleared_with_loot.connect(_on_rubble_cleared_with_loot)
			elif rs.has_container_loot(iid):
				_spawn_loot_bundle(iid, String(item["label"]) + "碎料", floor_idx, pos)
		elif item["type"] == "cabinet":
			var cabinet := ScavengeCabinet.new()
			_interactables_root.add_child(cabinet)
			cabinet.build_cabinet(iid, item["label"], floor_idx, pos, mats, rs.is_container_searched(iid), false)

	for slot_key in rs.built_facilities.keys():
		var slot_id := StringName(slot_key)
		var ftype := StringName(rs.built_facilities[slot_key])
		_spawn_facility_on_slot(slot_id, ftype)

	# Spawn ALL alive survivors in RunState.survivor_roster (supports dynamically recruited 3rd survivor!)
	for sid in rs.get_roster_ids():
		var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(sid)
		if cfg.is_empty():
			continue
		var st: SurvivorSurvivalState = rs.get_survivor_state(sid)
		if st != null and not st.is_alive:
			continue
		var agent := SurvivorAgent.new()
		_survivors_root.add_child(agent)
		agent.setup(cfg, nav_graph)
		if rs.is_survivor_away_helping(sid):
			agent.visible = false
	_sync_away_helper_selection()


func _spawn_loot_bundle(source_id: StringName, label: String, floor_idx: int, pos: Vector3, room_id: String = "") -> void:
	var bundle := LootBundle.new()
	bundle.room_id = room_id
	_interactables_root.add_child(bundle)
	bundle.build_bundle(source_id, label, floor_idx, pos, shelter_builder.materials)


func _spawn_facility_on_slot(slot_id: StringName, facility_type: StringName) -> void:
	var slot_cfg: Dictionary = {}
	for s in ShelterLayoutConfig.get_build_slots():
		if StringName(s["id"]) == slot_id:
			slot_cfg = s
			break
	if slot_cfg.is_empty():
		return

	var floor_idx: int = int(slot_cfg["floor"])
	var pos := Vector3(float(slot_cfg["x"]), ShelterLayoutConfig.FLOOR_LEVELS[floor_idx], float(slot_cfg["z"]))
	var mats: ProceduralMaterials = shelter_builder.materials

	match facility_type:
		&"bed":
			var bed := BedFacility.new()
			_interactables_root.add_child(bed)
			bed.build_bed(slot_id, floor_idx, pos, mats)
		&"stove":
			var stove := CrudeStove.new()
			_interactables_root.add_child(stove)
			stove.build_stove(slot_id, floor_idx, pos, mats)
		&"heater":
			var heater := SimpleHeater.new()
			_interactables_root.add_child(heater)
			heater.build_heater(slot_id, floor_idx, pos, mats)
			GameState.emit_temperature_update()
		&"rainwater_collector":
			var collector := RainwaterCollector.new()
			_interactables_root.add_child(collector)
			collector.build_collector(slot_id, floor_idx, pos, mats)
		&"radio":
			var radio := RadioFacility.new()
			_interactables_root.add_child(radio)
			radio.build_radio(slot_id, floor_idx, pos, mats)


func _setup_camera_and_overlays() -> void:
	shelter_camera = ShelterCamera.new()
	shelter_camera.name = "ShelterCamera"
	add_child(shelter_camera)
	shelter_camera.current = true
	shelter_camera.configure_world_bounds(
		ShelterConstants.WORLD_MIN_X,
		ShelterConstants.WORLD_MAX_X,
		ShelterConstants.WORLD_MIN_Y,
		ShelterConstants.WORLD_MAX_Y,
		ShelterConstants.CAMERA_DEFAULT_Z,
		Vector3(0.0, 3.85, ShelterConstants.CAMERA_DEFAULT_Z),
		true
	)
	shelter_camera.floor_clicked.connect(_on_floor_clicked)
	shelter_camera.right_clicked.connect(_on_right_clicked)

	charcoal_overlay = CharcoalOverlay.new()
	charcoal_overlay.name = "CharcoalOverlay"
	add_child(charcoal_overlay)
	charcoal_overlay.setup(shelter_camera)

	shelter_hud = ShelterHud.new()
	add_child(shelter_hud)
	shelter_hud.setup(shelter_camera, build_slot_manager)
	shelter_hud.interactable_bubble_activated.connect(_on_interactable_bubble_activated)
	shelter_hud.interactable_action_selected.connect(_on_interactable_action_selected)
	shelter_hud.npc_attack_activated.connect(_on_npc_attack_activated)
	shelter_hud.build_slot_chosen.connect(_on_build_slot_chosen)
	shelter_hud.craft_confirmed.connect(_on_craft_confirmed)
	shelter_hud.overnight_confirmed.connect(_on_overnight_confirmed)
	shelter_hud.night_scavenge_started.connect(_on_night_scavenge_started)
	shelter_hud.morning_continued.connect(_on_morning_continued)
	shelter_hud.restart_game_requested.connect(func() -> void: start_new_run())
	shelter_hud.new_run_mode_requested.connect(func(days: int) -> void: start_new_run(days))
	shelter_hud.endless_mode_requested.connect(_on_endless_mode_requested)
	shelter_hud.front_door_alert_pressed.connect(_on_front_door_alert_pressed)
	shelter_hud.run_to_exit_pressed.connect(command_run_to_exit)
	shelter_hud.load_save_pressed.connect(func() -> void: reload_from_save())
	shelter_hud.new_game_pressed.connect(func() -> void: start_new_run())


# ---- Day <-> Night World Switching ----

## Transitions cleanly from Daytime Shelter into a live 3D Night Scavenging Location.
func enter_night_scavenge(
	scavenger_id: StringName,
	location_id: StringName,
	assignments: Dictionary,
	packed_backpack: BackpackInventory
) -> bool:
	var loc: Dictionary = ScavengeLocationDatabase.get_location(location_id)
	if loc.is_empty() or GameState.run_state == null:
		return false

	# Interrupt active daytime tasks before leaving
	for s in GameState.get_all_survivors():
		if s is SurvivorAgent:
			(s as SurvivorAgent).interrupt_current_task(false)

	if shelter_hud != null:
		shelter_hud.close_non_overnight_modals()
		if shelter_hud.overnight_panel != null:
			shelter_hud.overnight_panel.close_panel()
		shelter_hud.clear_dynamic_world_ui()
	if shelter_camera != null:
		shelter_camera.clear_focus()

	GameState.cancel_placement_mode()
	_clear_dynamic_world_nodes()
	_is_evacuating = false

	# Switch global state to Night Scavenging session
	GameState.begin_night_scavenge_session(scavenger_id, location_id, assignments, packed_backpack)
	GameState.set_active_world_floors(loc["floor_levels"], loc["floor_x_bounds"])

	# Switch lighting and build the 3D night location cutaway
	if weather_atmosphere != null:
		weather_atmosphere.set_cold_wave_active(false)
	_apply_lighting_preset(true, false)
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
	if nav_debug != null:
		nav_debug.rebuild_for_graph(nav_graph)

	# Helper closure to match any (x, floor) into its room_id from location config
	var find_bay_id := func(wx: float, fidx: int) -> String:
		for bay in loc.get("room_bays", []):
			if int(bay["floor"]) == fidx and wx >= float(bay["x_min"]) - 0.05 and wx <= float(bay["x_max"]) + 0.05:
				return String(bay["id"])
		for ext in loc.get("exterior_zones", []):
			if fidx == 0 and wx >= float(ext["x_min"]) - 0.05 and wx <= float(ext["x_max"]) + 0.05:
				return String(ext["id"])
		return ""

	# 1. Spawn Night Partition Doors (persisting open/locked state)
	for p in loc.get("partition_walls", []):
		if not p.get("has_door", false):
			continue
		var did := StringName(p["door_id"])
		var fidx: int = int(p["floor"])
		var wx: float = float(p["x"])
		var is_locked: bool = rs.is_world_door_locked(did, bool(p.get("starts_locked", false)), location_id)
		var is_open: bool = false if is_locked else rs.is_world_door_open(did, bool(p.get("starts_open", false)), location_id)
		var left_rid: String = find_bay_id.call(wx - 0.5, fidx)
		var right_rid: String = find_bay_id.call(wx + 0.5, fidx)
		var door := InteriorDoor.new()
		_interactables_root.add_child(door)
		door.build_door(did, p["door_label"], fidx, wx, is_open, mats, is_locked, left_rid, right_rid)

	# 2. Spawn Night Rubble Piles, Loot Bundles & Cabinets (persisting cleared/unlocked/searched/loot)
	var floor_levels: Array = loc["floor_levels"]
	for prop in loc.get("props", []):
		var pid := StringName(prop["id"])
		var fidx: int = int(prop["floor"])
		var fy: float = float(floor_levels[fidx])
		var pos := Vector3(float(prop["x"]), fy, float(prop["z"]))
		var rid: String = find_bay_id.call(float(prop["x"]), fidx)

		if prop["type"] == "rubble":
			if not rs.is_world_rubble_cleared(pid, location_id):
				var rubble := RubblePile.new()
				rubble.room_id = rid
				_interactables_root.add_child(rubble)
				rubble.build_rubble(pid, prop["label"], fidx, pos, mats)
				rubble.cleared_with_loot.connect(_on_rubble_cleared_with_loot)
			elif rs.has_world_container_loot(pid, location_id):
				_spawn_loot_bundle(pid, String(prop["label"]) + "碎料", fidx, pos, rid)
		elif prop["type"] == "cabinet":
			var cab_locked: bool = rs.is_world_container_locked(pid, bool(prop.get("starts_locked", false)), location_id)
			var cab_searched: bool = rs.is_world_container_searched(pid, location_id)
			var cabinet := ScavengeCabinet.new()
			cabinet.room_id = rid
			_interactables_root.add_child(cabinet)
			cabinet.build_cabinet(pid, prop["label"], fidx, pos, mats, cab_searched, cab_locked)
		elif prop["type"] == "hiding_alcove":
			var alcove := HidingAlcove.new()
			alcove.room_id = rid
			_interactables_root.add_child(alcove)
			alcove.build_alcove(pid, prop["label"], fidx, pos, mats)

	# 2b. Spawn persisted dynamic loot bundles (downed NPC loot packs & fallen scavenger packs)
	var dyn_bundles: Dictionary = rs.get_dynamic_loot_bundles(location_id)
	for cid_key in dyn_bundles.keys():
		var cid := StringName(cid_key)
		if not rs.has_world_container_loot(cid, location_id):
			continue
		var dinfo: Dictionary = dyn_bundles[cid_key]
		var bfidx: int = clampi(int(dinfo.get("floor", 0)), 0, floor_levels.size() - 1)
		var bpos := Vector3(float(dinfo.get("x", 0.0)), float(floor_levels[bfidx]), float(dinfo.get("z", -0.38)))
		var brid: String = find_bay_id.call(bpos.x, bfidx)
		_spawn_loot_bundle(cid, String(dinfo.get("label", "掉落物资")), bfidx, bpos, brid)

	# 3. Spawn Exterior Exit Zones (Left & Right street edges)
	for ext in loc.get("exterior_zones", []):
		var ez := ExitZone.new()
		ez.room_id = String(ext["id"])
		_interactables_root.add_child(ez)
		ez.build_exit(StringName(ext["exit_id"]), String(ext["name"]), float(ext["exit_x"]), mats)

	# 4. Spawn ONLY the chosen night scavenger at street entry (supports recruited 3rd survivor!)
	var scav_cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(scavenger_id)
	if scav_cfg.is_empty():
		scav_cfg = ShelterLayoutConfig.get_survivor_configs()[0]

	var scavenger := SurvivorAgent.new()
	_survivors_root.add_child(scavenger)
	scavenger.setup(scav_cfg, nav_graph, {
		"floor": int(loc.get("spawn_floor", 0)),
		"x": float(loc.get("spawn_x", -9.8)),
		"facing": float(loc.get("spawn_facing", 1.0)),
	})
	scavenger.set_night_visibility_boost(true)

	# 5. Initialize Room-Level Fog of War & attach to GameState
	room_fog_manager = RoomFogManager.new()
	add_child(room_fog_manager)
	room_fog_manager.setup(loc, scavenger)
	GameState.active_fog_manager = room_fog_manager

	# 5b. Spawn Night NPCs (respecting persisted alive/downed states & RoomFogManager occlusion!)
	for npc_cfg in loc.get("npcs", []):
		var nid := StringName(npc_cfg["id"])
		var persisted_npc: Dictionary = rs.get_location_npc_state(location_id, nid)
		var npc := NightNpcAgent.new()
		_npcs_root.add_child(npc)
		npc.setup(npc_cfg, nav_graph, persisted_npc)
		npc.refresh_fog_visibility()

	# 6. Configure Camera bounds & default smooth follow on scavenger (zoom remains free!)
	var cb: Dictionary = loc.get("camera_bounds", {})
	shelter_camera.configure_world_bounds(
		float(cb.get("min_x", -12.5)),
		float(cb.get("max_x", 12.5)),
		float(cb.get("min_y", 0.9)),
		float(cb.get("max_y", 6.4)),
		float(cb.get("overview_z", 24.5)),
		Vector3(scavenger.position.x, scavenger.position.y + 1.05, ShelterConstants.CAMERA_NIGHT_DEFAULT_Z),
		true
	)
	shelter_camera.focus_on_node(scavenger)

	if shelter_hud != null:
		shelter_hud.sync_after_world_rebuild()

	GameState.emit_time_update()
	GameState.backpack_changed.emit()
	GameState.emit_toast(
		scavenger.global_position + Vector3(0.0, 2.05, 0.0),
		"第 %d 晚 · 抵达「%s」。天亮前（05:00 am）请带物资撤离。" % [rs.day, loc["name"]],
		true
	)
	return true


## Evacuates from Night Scavenging (voluntary or forced at 05:00 am), settles the night,
## rebuilds the Daytime Shelter for DAY N+1, auto-saves JSON, and shows Morning Report.
func complete_night_evacuation(
	forced_by_dawn: bool,
	auto_save: bool = true,
	save_path: String = SaveManager.DEFAULT_SAVE_PATH,
	show_report_modal: bool = true
) -> Array[String]:
	if not GameState.is_night_scavenge_active() or _is_evacuating:
		return []
	_is_evacuating = true

	for s in GameState.get_all_survivors():
		if s is SurvivorAgent:
			(s as SurvivorAgent).interrupt_current_task(false)

	if shelter_hud != null:
		shelter_hud.close_non_overnight_modals()
		shelter_hud.clear_dynamic_world_ui()
	if shelter_camera != null:
		shelter_camera.clear_focus()

	_clear_dynamic_world_nodes()

	var report: Array[String] = GameState.settle_night_scavenge_and_advance_day(forced_by_dawn, auto_save, save_path)

	# Rebuild Daytime Shelter World for DAY N+1
	GameState.reset_scene_registries(true)
	GameState.is_overnight_active = show_report_modal
	GameState.reset_world_floors_to_shelter()

	_sync_daytime_weather_visuals()
	shelter_builder.build_shelter()
	nav_graph.build_default_shelter_graph()
	if nav_debug != null:
		nav_debug.rebuild_for_graph(nav_graph)

	_spawn_daytime_entities_from_run_state()

	if shelter_camera != null:
		shelter_camera.configure_world_bounds(
			ShelterConstants.WORLD_MIN_X,
			ShelterConstants.WORLD_MAX_X,
			ShelterConstants.WORLD_MIN_Y,
			ShelterConstants.WORLD_MAX_Y,
			ShelterConstants.CAMERA_DEFAULT_Z,
			Vector3(0.0, 3.25, ShelterConstants.CAMERA_DEFAULT_Z),
			true
		)

	GameState.game_mode_changed.emit(GameState.GameMode.DAY_SHELTER, &"")
	if shelter_hud != null:
		shelter_hud.sync_after_world_rebuild()
		if show_report_modal and shelter_hud.overnight_panel != null:
			shelter_hud.overnight_panel.show_morning_report(GameState.run_state.day, report)

	GameState.emit_time_update()
	GameState.emit_temperature_update()
	GameState.inventory_changed.emit()
	AudioManager.sync_environment_from_game_state()
	_is_evacuating = false
	return report


## Safely ends the night run when the active scavenger dies in combat:
## drops backpack at death spot, settles surviving teammates + grief, rebuilds Day Shelter,
## auto-saves JSON, and shows Morning Report (or All-Lost Memorial if zero survivors remain).
func complete_night_after_scavenger_death(
	dead_survivor_id: StringName,
	auto_save: bool = true,
	save_path: String = SaveManager.DEFAULT_SAVE_PATH,
	show_report_modal: bool = true
) -> Array[String]:
	if not GameState.is_night_scavenge_active() or _is_evacuating:
		return []
	_is_evacuating = true

	var death_floor: int = 0
	var death_x: float = 0.0
	var dead_node: Node = GameState.get_survivor(dead_survivor_id)
	if is_instance_valid(dead_node) and dead_node is Node3D:
		var dpos: Vector3 = (dead_node as Node3D).global_position
		death_x = dpos.x
		death_floor = maxi(nav_graph.get_floor_index(nav_graph.snap_y_to_floor(dpos.y)), 0)

	for s in GameState.get_all_survivors():
		if s is SurvivorAgent:
			(s as SurvivorAgent).interrupt_current_task(false)

	if shelter_hud != null:
		shelter_hud.close_non_overnight_modals()
		shelter_hud.clear_dynamic_world_ui()
	if shelter_camera != null:
		shelter_camera.clear_focus()

	_clear_dynamic_world_nodes()

	var report: Array[String] = GameState.settle_night_scavenger_death_and_advance_day(
		dead_survivor_id,
		death_floor,
		death_x,
		auto_save,
		save_path
	)

	GameState.reset_scene_registries(true)
	GameState.is_overnight_active = show_report_modal
	GameState.reset_world_floors_to_shelter()

	_sync_daytime_weather_visuals()
	shelter_builder.build_shelter()
	nav_graph.build_default_shelter_graph()
	if nav_debug != null:
		nav_debug.rebuild_for_graph(nav_graph)

	_spawn_daytime_entities_from_run_state()

	if shelter_camera != null:
		shelter_camera.configure_world_bounds(
			ShelterConstants.WORLD_MIN_X,
			ShelterConstants.WORLD_MAX_X,
			ShelterConstants.WORLD_MIN_Y,
			ShelterConstants.WORLD_MAX_Y,
			ShelterConstants.CAMERA_DEFAULT_Z,
			Vector3(0.0, 3.25, ShelterConstants.CAMERA_DEFAULT_Z),
			true
		)

	GameState.game_mode_changed.emit(GameState.GameMode.DAY_SHELTER, &"")
	if shelter_hud != null:
		shelter_hud.sync_after_world_rebuild()
		if show_report_modal and shelter_hud.overnight_panel != null:
			shelter_hud.overnight_panel.show_morning_report(GameState.run_state.day, report)

	GameState.emit_time_update()
	GameState.emit_temperature_update()
	GameState.inventory_changed.emit()
	AudioManager.sync_environment_from_game_state()
	_is_evacuating = false
	return report


## Rebuilds the Daytime Shelter strictly from a loaded or fresh RunState.
func rebuild_world_from_run_state(new_state: RunState) -> void:
	if shelter_hud != null:
		shelter_hud.close_non_overnight_modals()
		if shelter_hud.overnight_panel != null:
			shelter_hud.overnight_panel.close_panel()
		shelter_hud.clear_dynamic_world_ui()
	if shelter_camera != null:
		shelter_camera.clear_focus()

	GameState.cancel_placement_mode()
	_clear_dynamic_world_nodes()

	GameState.load_run_state(new_state)
	GameState.reset_world_floors_to_shelter()

	_sync_daytime_weather_visuals()
	shelter_builder.build_shelter()
	nav_graph.build_default_shelter_graph()
	if nav_debug != null:
		nav_debug.rebuild_for_graph(nav_graph)

	_spawn_daytime_entities_from_run_state()

	if shelter_camera != null:
		shelter_camera.configure_world_bounds(
			ShelterConstants.WORLD_MIN_X,
			ShelterConstants.WORLD_MAX_X,
			ShelterConstants.WORLD_MIN_Y,
			ShelterConstants.WORLD_MAX_Y,
			ShelterConstants.CAMERA_DEFAULT_Z,
			Vector3(0.0, 3.25, ShelterConstants.CAMERA_DEFAULT_Z),
			true
		)

	GameState.game_mode_changed.emit(GameState.GameMode.DAY_SHELTER, &"")
	if shelter_hud != null:
		shelter_hud.sync_after_world_rebuild()
	GameState.emit_time_update()
	GameState.emit_temperature_update()
	GameState.inventory_changed.emit()
	AudioManager.sync_environment_from_game_state()


func start_new_run(target_days: int = ShelterConstants.DEFAULT_CEASEFIRE_DAYS) -> void:
	rebuild_world_from_run_state(RunState.create_new_run(target_days))
	var s: Node = GameState.get_selected_survivor()
	if s is Node3D:
		GameState.emit_toast(
			(s as Node3D).global_position + Vector3(0.0, 2.0, 0.0),
			"已开始全新第 1 天档案（停火目标：%d 天）。" % target_days,
			true
		)


func reload_from_save(save_path: String = SaveManager.DEFAULT_SAVE_PATH) -> bool:
	var loaded: RunState = SaveManager.load_run(save_path)
	if loaded == null:
		return false
	rebuild_world_from_run_state(loaded)
	var s: Node = GameState.get_selected_survivor()
	if s is Node3D:
		GameState.emit_toast((s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "已读档恢复至第 %d 天。" % loaded.day, true)
	return true


## Finds the nearest reachable ExitZone in the active night location and runs the scavenger to it.
func command_run_to_exit() -> bool:
	if not GameState.is_night_scavenge_active():
		return false
	if shelter_hud != null:
		shelter_hud.close_non_overnight_modals()

	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return false
	var agent := selected as SurvivorAgent

	var best_exit: ExitZone = null
	var best_dist: float = INF
	for item in GameState.get_all_interactables():
		if item is ExitZone:
			var ez := item as ExitZone
			var stand: Vector3 = ez.get_interaction_stand_point(agent.global_position)
			var segs: Array[NavGraph.PathSegment] = nav_graph.find_path(agent.global_position, stand)
			var dist: float = 0.0 if agent.global_position.distance_to(stand) <= 0.25 else (nav_graph.get_path_length(segs) if not segs.is_empty() else INF)
			if dist < best_dist:
				best_dist = dist
				best_exit = ez

	if best_exit == null:
		return false

	if shelter_camera != null:
		shelter_camera.focus_on_node(agent)
	GameState.emit_toast(agent.global_position + Vector3(0.0, 2.0, 0.0), "全速跑向撤离出口！", true)
	return agent.command_interact_with(best_exit, true, &"default")


# ---- Gameplay Dispatch Handlers ----

func _on_floor_clicked(screen_pos: Vector2, is_double_click: bool) -> void:
	if GameState.is_modal_open():
		return
	if shelter_hud != null:
		shelter_hud.close_action_popup()

	var plane_hit: Dictionary = shelter_camera.screen_to_play_plane(screen_pos)
	if not plane_hit.get("hit", false):
		return

	if GameState.is_placement_mode and not GameState.is_night_scavenge_active():
		var slot_id: StringName = build_slot_manager.pick_slot_at_play_point(plane_hit["pos"])
		if slot_id != &"":
			_on_build_slot_chosen(slot_id)
		return

	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	if GameState.run_state != null and GameState.run_state.is_survivor_away_helping(agent.survivor_id):
		return

	var picked: Dictionary = nav_graph.pick_floor_point_in_world(plane_hit["pos"])
	if not picked.get("valid", false):
		return

	var target_pos: Vector3 = picked["pos"]
	if agent.command_move_to(target_pos, is_double_click):
		GameState.floor_click_feedback.emit(target_pos, is_double_click)
		# In Night Scavenging, issuing a move order smoothly resumes follow if paused by drag-scouting!
		if GameState.is_night_scavenge_active() and shelter_camera != null:
			shelter_camera.focus_on_node(agent)


func _on_right_clicked(_screen_pos: Vector2) -> void:
	if shelter_hud != null:
		shelter_hud.close_action_popup()
	if GameState.is_placement_mode:
		GameState.cancel_placement_mode()


func _on_interactable_bubble_activated(interactable: InteractableBase, is_double_click: bool) -> void:
	if GameState.is_modal_open() or GameState.is_placement_mode:
		return
	if not is_instance_valid(interactable) or not interactable.can_interact():
		return

	# Multi-action interactables (Night closed/locked doors & locked cabinets) open contextual action menu!
	var actions: Array[Dictionary] = interactable.get_context_actions()
	if not actions.is_empty():
		if shelter_hud != null and shelter_hud.action_choice_popup != null:
			shelter_hud.action_choice_popup.open_for_interactable(interactable)
		return

	if shelter_hud != null:
		shelter_hud.close_action_popup()

	# Stations (Workshop, Stove) and already-open loot containers open their UI panel directly
	if interactable.opens_modal_directly():
		interactable.open_modal()
		return

	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	if agent.command_interact_with(interactable, is_double_click, &"default"):
		if GameState.is_night_scavenge_active() and shelter_camera != null:
			shelter_camera.focus_on_node(agent)


func _on_interactable_action_selected(interactable: InteractableBase, action_id: StringName) -> void:
	if GameState.is_modal_open() or not is_instance_valid(interactable):
		return
	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	if agent.command_interact_with(interactable, false, action_id):
		if GameState.is_night_scavenge_active() and shelter_camera != null:
			shelter_camera.focus_on_node(agent)


func _on_door_unlocked(door_id: StringName) -> void:
	if nav_graph != null:
		nav_graph.set_door_locked(door_id, false)
	if nav_debug != null:
		nav_debug.rebuild_for_graph(nav_graph)


func _on_night_evacuation_triggered(forced_by_dawn: bool) -> void:
	complete_night_evacuation(forced_by_dawn, true, active_save_path, true)


func _on_night_scavenger_died(survivor_id: StringName) -> void:
	complete_night_after_scavenger_death(survivor_id, true, active_save_path, true)


func _on_npc_downed(_npc_id: StringName, loot_container_id: StringName, label: String, floor_idx: int, world_pos: Vector3) -> void:
	var rid: String = ""
	if GameState.is_night_scavenge_active() and is_instance_valid(room_fog_manager):
		rid = room_fog_manager.find_room_at(world_pos.x, floor_idx)
	_spawn_loot_bundle(loot_container_id, label, floor_idx, world_pos, rid)


func _on_npc_attack_activated(npc: NightNpcAgent) -> void:
	if GameState.is_modal_open() or not is_instance_valid(npc) or npc.is_downed():
		return
	if shelter_hud != null:
		shelter_hud.close_action_popup()
	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	if agent.command_attack_npc(npc):
		if GameState.is_night_scavenge_active() and shelter_camera != null:
			shelter_camera.focus_on_node(agent)


func _on_rubble_cleared_with_loot(container_id: StringName, label: String, floor_idx: int, world_pos: Vector3) -> void:
	var rid: String = ""
	if GameState.is_night_scavenge_active() and is_instance_valid(room_fog_manager):
		rid = room_fog_manager.find_room_at(world_pos.x, floor_idx)
	_spawn_loot_bundle(container_id, label, floor_idx, world_pos, rid)
	if GameState.is_night_scavenge_active():
		GameState.night_loot_panel_requested.emit(container_id, label)
	else:
		GameState.loot_panel_requested.emit(container_id, label)


func _on_craft_confirmed(station_id: StringName, recipe_id: StringName, quantity: int = 1) -> void:
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	if recipe.is_empty():
		return

	if recipe["result_type"] == &"facility":
		GameState.start_placement_mode(recipe_id)
		return

	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	var station: Node = GameState.get_interactable(station_id)
	if not is_instance_valid(station):
		return

	var prepared: bool = false
	if station is SimpleWorkshop:
		prepared = (station as SimpleWorkshop).prepare_item_recipe(recipe_id, agent.survivor_id, quantity)
	elif station is CrudeStove:
		prepared = (station as CrudeStove).prepare_cooking_recipe(recipe_id, agent.survivor_id, quantity)

	if prepared:
		agent.command_interact_with(station as InteractableBase, false)


func place_facility_on_slot(slot_id: StringName, recipe_id: StringName, worker: SurvivorAgent = null) -> ConstructionSite:
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	if recipe.is_empty() or recipe.get("result_type", &"") != &"facility":
		return null
	if not build_slot_manager.is_slot_available(slot_id):
		return null

	var agent: SurvivorAgent = worker
	if agent == null:
		var sel: Node = GameState.get_selected_survivor()
		if sel is SurvivorAgent:
			agent = sel as SurvivorAgent
	if agent == null:
		return null

	var cost: Dictionary = recipe["ingredients"]
	if not GameState.run_state.consume_items(cost):
		return null
	GameState.inventory_changed.emit()

	var slot_cfg: Dictionary = {}
	for s in ShelterLayoutConfig.get_build_slots():
		if StringName(s["id"]) == slot_id:
			slot_cfg = s
			break
	if slot_cfg.is_empty():
		GameState.run_state.refund_items(cost)
		return null

	var floor_idx: int = int(slot_cfg["floor"])
	var pos := Vector3(float(slot_cfg["x"]), ShelterLayoutConfig.FLOOR_LEVELS[floor_idx], float(slot_cfg["z"]))

	var site := ConstructionSite.new()
	_interactables_root.add_child(site)
	site.build_site(slot_id, recipe_id, floor_idx, pos, cost, agent.survivor_id)

	GameState.cancel_placement_mode()
	agent.command_interact_with(site, false)
	return site


func _on_build_slot_chosen(slot_id: StringName) -> void:
	if not GameState.is_placement_mode:
		return
	place_facility_on_slot(slot_id, GameState.active_placement_recipe_id)


func _on_facility_built(slot_id: StringName, facility_type: StringName) -> void:
	_spawn_facility_on_slot(slot_id, facility_type)


func _on_overnight_confirmed(assignments: Dictionary) -> void:
	for s in GameState.get_all_survivors():
		if s is SurvivorAgent:
			(s as SurvivorAgent).interrupt_current_task(false)

	var report: Array[String] = GameState.settle_overnight_and_advance_day(assignments, true, active_save_path, true)
	_sync_daytime_weather_visuals()
	if GameState.run_state != null:
		for slot_key in GameState.run_state.built_facilities.keys():
			GameState.facility_runtime_changed.emit(StringName(slot_key))
	if shelter_hud != null and shelter_hud.overnight_panel != null:
		shelter_hud.overnight_panel.show_morning_report(GameState.run_state.day, report)


func _on_night_scavenge_started(
	scavenger_id: StringName,
	location_id: StringName,
	assignments: Dictionary,
	packed_backpack: BackpackInventory
) -> void:
	enter_night_scavenge(scavenger_id, location_id, assignments, packed_backpack)


func _on_morning_continued() -> void:
	_sync_daytime_weather_visuals()
	GameState.finish_morning_transition()
	GameState.emit_temperature_update()
	var s: Node = GameState.get_selected_survivor()
	if s is Node3D:
		GameState.emit_toast((s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "第 %d 天清晨。进度已自动保存。" % GameState.run_state.day, true)


func _on_endless_mode_requested() -> void:
	if shelter_hud != null and shelter_hud.overnight_panel != null:
		shelter_hud.overnight_panel.close_panel()
	if shelter_hud != null and shelter_hud.epilogue_panel != null:
		shelter_hud.epilogue_panel.close_panel()
	GameState.enter_endless_mode(true, active_save_path)
	_sync_daytime_weather_visuals()
	GameState.finish_morning_transition()
	GameState.emit_temperature_update()
	var s: Node = GameState.get_selected_survivor()
	if s is Node3D:
		GameState.emit_toast((s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "已进入【无尽生存模式】！继续经营你们的战后庇护所。", true)


func _on_front_door_alert_pressed() -> void:
	if shelter_camera != null:
		shelter_camera.clear_focus()
		shelter_camera._target_pos.x = clampf(ShelterLayoutConfig.FRONT_DOOR_X + 1.5, ShelterConstants.WORLD_MIN_X, ShelterConstants.WORLD_MAX_X)
		shelter_camera._target_pos.y = 1.65


func _on_survivor_recruited(survivor_id: StringName) -> void:
	if GameState.is_night_scavenge_active():
		return
	if GameState.get_survivor(survivor_id) != null:
		return
	var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(survivor_id)
	if cfg.is_empty():
		return
	var agent := SurvivorAgent.new()
	_survivors_root.add_child(agent)
	agent.setup(cfg, nav_graph, {"floor": 0, "x": -7.35, "facing": 1.0})


func _on_away_helper_changed(away_dict: Dictionary) -> void:
	var away_sid := StringName(String(away_dict.get("survivor_id", "")))
	for s in GameState.get_all_survivors():
		if not (s is SurvivorAgent):
			continue
		var ag := s as SurvivorAgent
		var is_away: bool = (away_sid != &"" and ag.survivor_id == away_sid)
		if is_away:
			ag.interrupt_current_task(false)
			ag.visible = false
		elif not ag.visible:
			ag.visible = true
			ag.position = Vector3(-7.65, 0.0, ShelterConstants.PLAY_Z)
			ag.facing_x = 1.0
			ag._set_status("空闲")
	_sync_away_helper_selection()


func _sync_away_helper_selection() -> void:
	if GameState.run_state == null:
		return
	if GameState.selected_survivor_id != &"" and GameState.run_state.is_survivor_away_helping(GameState.selected_survivor_id):
		for s in GameState.get_all_survivors():
			if s is SurvivorAgent and not GameState.run_state.is_survivor_away_helping((s as SurvivorAgent).survivor_id):
				GameState.select_survivor((s as SurvivorAgent).survivor_id)
				return


# ---- Keyboard Shortcuts ----

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return

	if key.keycode == KEY_ESCAPE:
		if shelter_hud != null and shelter_hud.close_non_overnight_modals():
			get_viewport().set_input_as_handled()
			return
		if GameState.is_overnight_active and shelter_hud != null and shelter_hud.overnight_panel != null:
			shelter_hud.overnight_panel._on_back_pressed()
			get_viewport().set_input_as_handled()
			return
		if GameState.is_placement_mode:
			GameState.cancel_placement_mode()
			get_viewport().set_input_as_handled()
			return
		if shelter_camera != null and shelter_camera.is_focusing():
			shelter_camera.clear_focus()
			get_viewport().set_input_as_handled()
			return
		var s: Node = GameState.get_selected_survivor()
		if s is SurvivorAgent:
			(s as SurvivorAgent).interrupt_current_task(true)
		return

	# M toggles global mute anywhere (even over modals)
	if key.keycode == KEY_M:
		if AudioManager != null:
			AudioManager.toggle_mute()
		get_viewport().set_input_as_handled()
		return

	# I / B toggles OUR THINGS (day) or BACKPACK (night)
	if key.keycode == KEY_I or (key.keycode == KEY_B and GameState.is_night_scavenge_active()):
		if shelter_hud != null:
			if GameState.is_night_scavenge_active():
				if shelter_hud.night_loot_panel.is_panel_open():
					shelter_hud.night_loot_panel.close_panel()
				elif not GameState.is_overnight_active:
					shelter_hud.open_night_backpack_panel()
			else:
				if shelter_hud.inventory_panel.is_panel_open():
					shelter_hud.inventory_panel.close_panel()
				elif not GameState.is_overnight_active:
					shelter_hud.open_inventory_panel()
		get_viewport().set_input_as_handled()
		return

	if GameState.is_modal_open():
		return

	match key.keycode:
		KEY_Q:
			if GameState.is_night_scavenge_active():
				GameState.toggle_night_action_mode()
				var sel_s: Node = GameState.get_selected_survivor()
				if is_instance_valid(sel_s) and sel_s is Node3D:
					var m_txt: String = "已切换至【战斗模式】（点击视野内敌人发起攻击/背刺）" if GameState.is_combat_mode() else "已切换回【拾荒模式】"
					GameState.emit_toast((sel_s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), m_txt, GameState.is_combat_mode())
				get_viewport().set_input_as_handled()
		KEY_E:
			if GameState.is_night_scavenge_active():
				var nw: StringName = GameState.cycle_equipped_weapon()
				var sel_s: Node = GameState.get_selected_survivor()
				if is_instance_valid(sel_s) and sel_s is Node3D:
					GameState.emit_toast((sel_s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "当前近战武器：%s" % ItemDatabase.get_weapon_stats(nw)["name"], false)
				get_viewport().set_input_as_handled()
		KEY_1:
			GameState.select_survivor_by_index(0)
		KEY_2:
			GameState.select_survivor_by_index(1)
		KEY_3:
			GameState.select_survivor_by_index(2)
		KEY_TAB:
			GameState.cycle_selected_survivor()
			get_viewport().set_input_as_handled()
		KEY_F, KEY_SPACE:
			GameState.request_focus_survivor()
			get_viewport().set_input_as_handled()
		KEY_Z:
			if shelter_camera != null:
				shelter_camera.toggle_zoom_preset()
			get_viewport().set_input_as_handled()
		KEY_P:
			GameState.set_time_scale(0.0 if GameState.time_scale > 0.0 else 1.0)
		KEY_C, KEY_F2:
			GameState.toggle_charcoal()
		KEY_V, KEY_F3:
			GameState.toggle_nav_debug()
		KEY_H, KEY_F1:
			if is_instance_valid(shelter_hud):
				shelter_hud.toggle_controls_hint()
