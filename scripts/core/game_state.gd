extends Node

## Runtime global state & signal hub (decouples gameplay, visuals, persistence, and UI).
## Holds the serializable RunState plus Day/Night mode, finite Night Backpack, clocks,
## modal auto-pause state, and active world floor metadata.

enum GameMode {
	DAY_SHELTER = 0,
	NIGHT_SCAVENGE = 1,
}

enum NightActionMode {
	SCAVENGE = 0,
	COMBAT = 1,
}

signal selected_survivor_changed(survivor_id: StringName)
signal survivor_registered(survivor: Node)
signal survivor_state_changed(survivor_id: StringName, state_label: String, is_busy: bool)
signal survival_stats_changed(survivor_id: StringName)

signal interactable_registered(interactable: Node)
signal interactable_removed(interactable_id: StringName)
signal interactable_state_changed(interactable_id: StringName)

signal focus_survivor_requested(survivor_id: StringName)
signal clear_focus_requested()
signal world_toast_requested(world_pos: Vector3, text: String, accent: bool)
signal charcoal_toggled(enabled: bool)
signal nav_debug_toggled(enabled: bool)
signal floor_click_feedback(world_pos: Vector3, is_run: bool)

## Phase 2 signals (Inventory, Clock, Modals, Placement, Overnight, Save/Reload)
signal inventory_changed()
signal container_loot_changed(container_id: StringName)
signal time_updated(day: int, day_minutes: float, time_scale: float, modal_paused: bool)
signal day_end_requested(forced_by_clock: bool)
signal day_started(day: int, morning_report: Array[String])

signal loot_panel_requested(container_id: StringName, title: String)
signal workshop_panel_requested(station_id: StringName)
signal stove_panel_requested(station_id: StringName)
signal inventory_panel_requested()

signal placement_mode_started(recipe_id: StringName, facility_type: StringName)
signal placement_mode_ended()
signal facility_built(slot_id: StringName, facility_type: StringName)
signal save_state_changed(has_save_file: bool)
signal world_reload_requested(from_save: bool)

## Phase 3A signals (Night Scavenging Loop, Backpack, Fog, Doors, Evacuation)
signal game_mode_changed(mode: int, location_id: StringName)
signal backpack_changed()
signal night_time_updated(night_num: int, night_minutes: float, time_scale: float, modal_paused: bool)
signal night_evacuation_triggered(forced_by_dawn: bool)
signal night_loot_panel_requested(container_id: StringName, title: String)
signal backpack_panel_requested()
signal door_unlocked(door_id: StringName)
signal door_state_changed(door_id: StringName, is_open: bool)
signal peek_state_changed(door_id: StringName, room_id: String, active: bool)
signal room_visibility_changed()

## Phase 3B signals (Stealth Noise, Combat Mode, Weapons, Night NPCs, Scavenger Death)
signal noise_emitted(world_pos: Vector3, radius: float, source_kind: StringName, source_id: StringName, intensity: float)
signal night_action_mode_changed(mode: int)
signal equipped_weapon_changed(weapon_id: StringName)
signal npc_registered(npc: Node)
signal npc_removed(npc_id: StringName)
signal npc_downed(npc_id: StringName, loot_container_id: StringName, label: String, floor_idx: int, world_pos: Vector3)
signal night_scavenger_died(survivor_id: StringName)
signal player_loot_activity_spotted_check(world_pos: Vector3, floor_idx: int)

## Phase 4 signals (Climate, Visitors, Barter, Radio, Breaches, 3rd Survivor, Campaign Closure)
signal temperature_changed(indoor_c: float, outside_c: float, is_cold_wave: bool)
signal visitor_state_changed(visitor_state: Dictionary)
signal trade_panel_requested()
signal visitor_event_panel_requested(event_id: String)
signal radio_panel_requested(broadcast: Dictionary)
signal survivor_recruited(survivor_id: StringName)
signal away_helper_changed(away_helper: Dictionary)
signal facility_runtime_changed(slot_id: StringName)
signal breach_patched(breach_id: StringName)
signal campaign_ended(outcome: String)

var run_state: RunState = null
var selected_survivor_id: StringName = &""
var charcoal_enabled: bool = true
var nav_debug_enabled: bool = false

## Active gameplay phase & Night Scavenging session state
var game_mode: GameMode = GameMode.DAY_SHELTER
var active_location_id: StringName = &""
var night_scavenger_id: StringName = &""
var night_assignments: Dictionary = {} # StringName(survivor_id) -> StringName(assignment)
var night_backpack: BackpackInventory = BackpackInventory.new()
var night_brought_in_items: Dictionary = {} # String(item_id) -> int (items taken from shelter before leaving)
var night_minutes: float = ShelterConstants.NIGHT_START_MINUTES
var inspected_container_id: StringName = &""
var active_fog_manager: Node = null

## Phase 3B: Night stealth / combat session state
var night_action_mode: NightActionMode = NightActionMode.SCAVENGE
var selected_weapon_id: StringName = &"fists"
var night_harmed_innocents: int = 0
var night_killed_innocents: int = 0
var night_killed_hostiles: int = 0
var _scavenger_death_emitted: bool = false
var _npcs: Dictionary = {} # StringName -> NightNpcAgent
var _npc_order: Array[StringName] = []

## Optional deterministic RNG roll override for automated raid tests (< 0.0 uses randf())
var night_raid_roll_override: float = -1.0

## Active world floor layout metadata (updated when switching between 2F Shelter and 2F/3F Night maps)
var active_floor_levels: Array[float] = [0.0, 3.2]
var active_floor_x_bounds: Array[Vector2] = [
	Vector2(ShelterLayoutConfig.WALKABLE_X_MIN, ShelterLayoutConfig.WALKABLE_X_MAX),
	Vector2(ShelterLayoutConfig.WALKABLE_X_MIN, ShelterLayoutConfig.WALKABLE_X_MAX),
]

## Clock & modal pause control
var time_scale: float = 1.0 # 0.0 (paused), 1.0, 2.0
var _modal_pause_count: int = 0
var is_overnight_active: bool = false
var is_placement_mode: bool = false
var active_placement_recipe_id: StringName = &""

var _survivors: Dictionary = {} # StringName -> SurvivorAgent
var _survivor_order: Array[StringName] = []
var _interactables: Dictionary = {} # StringName -> InteractableBase
var _active_tool_holders: Dictionary = {} # StringName(tool_id) -> Array[StringName(survivor_id)]
var _day_end_emitted_for_day: int = -1
var _night_dawn_emitted: bool = false


func _ready() -> void:
	if run_state == null:
		run_state = RunState.create_new_run()


## Resets scene-bound registries while preserving RunState (and optionally keeping active night session).
func reset_scene_registries(clear_night_session: bool = true) -> void:
	selected_survivor_id = &""
	_survivors.clear()
	_survivor_order.clear()
	_interactables.clear()
	_npcs.clear()
	_npc_order.clear()
	_active_tool_holders.clear()
	_modal_pause_count = 0
	is_overnight_active = false
	is_placement_mode = false
	active_placement_recipe_id = &""
	inspected_container_id = &""
	active_fog_manager = null
	_day_end_emitted_for_day = -1
	if clear_night_session:
		game_mode = GameMode.DAY_SHELTER
		active_location_id = &""
		night_scavenger_id = &""
		night_assignments.clear()
		night_backpack.reset(ShelterConstants.DEFAULT_BACKPACK_SLOTS)
		night_brought_in_items.clear()
		night_minutes = ShelterConstants.NIGHT_START_MINUTES
		night_action_mode = NightActionMode.SCAVENGE
		selected_weapon_id = &"fists"
		night_harmed_innocents = 0
		night_killed_innocents = 0
		night_killed_hostiles = 0
		_scavenger_death_emitted = false
		_night_dawn_emitted = false
		reset_world_floors_to_shelter()


func reset_world_floors_to_shelter() -> void:
	active_floor_levels = [0.0, 3.2]
	active_floor_x_bounds = [
		Vector2(ShelterLayoutConfig.WALKABLE_X_MIN, ShelterLayoutConfig.WALKABLE_X_MAX),
		Vector2(ShelterLayoutConfig.WALKABLE_X_MIN, ShelterLayoutConfig.WALKABLE_X_MAX),
	]


func set_active_world_floors(levels: Array, x_bounds: Array) -> void:
	active_floor_levels.clear()
	for lv in levels:
		active_floor_levels.append(float(lv))
	active_floor_x_bounds.clear()
	for xb in x_bounds:
		active_floor_x_bounds.append(xb as Vector2)


func get_floor_y(floor_idx: int) -> float:
	if floor_idx >= 0 and floor_idx < active_floor_levels.size():
		return active_floor_levels[floor_idx]
	return float(floor_idx) * ShelterConstants.FLOOR_HEIGHT


func get_floor_x_bounds(floor_idx: int) -> Vector2:
	if floor_idx >= 0 and floor_idx < active_floor_x_bounds.size():
		return active_floor_x_bounds[floor_idx]
	return Vector2(ShelterLayoutConfig.WALKABLE_X_MIN, ShelterLayoutConfig.WALKABLE_X_MAX)


## Full fresh Day 1 reset (preserves Phase 1/2 behavior cleanly, supports 6-day / 12-day mode).
func reset_runtime(create_fresh_run: bool = true, target_days: int = ShelterConstants.DEFAULT_CEASEFIRE_DAYS) -> void:
	reset_scene_registries(true)
	time_scale = 1.0
	if create_fresh_run or run_state == null:
		run_state = RunState.create_new_run(target_days)


func load_run_state(new_state: RunState) -> void:
	reset_scene_registries(true)
	run_state = new_state
	time_scale = 1.0


func emit_temperature_update() -> void:
	if run_state == null:
		return
	temperature_changed.emit(
		run_state.get_indoor_temperature(),
		run_state.get_outside_temperature(),
		run_state.is_cold_wave_day()
	)


func record_survivor_stat(survivor_id: StringName, stat_key: String, delta: int = 1) -> void:
	if run_state == null or survivor_id == &"":
		return
	var st: SurvivorSurvivalState = run_state.get_survivor_state(survivor_id)
	if st != null:
		st.record_stat(stat_key, delta)


func is_night_scavenge_active() -> bool:
	return game_mode == GameMode.NIGHT_SCAVENGE


func get_active_location_id() -> StringName:
	return active_location_id if is_night_scavenge_active() else &""


# ---- Active Tool Helpers & Concurrency Reservation (Day = Public Warehouse, Night = Backpack) ----

func get_active_tool_owned_count(tool_id: StringName) -> int:
	if is_night_scavenge_active():
		return night_backpack.get_item_count(tool_id) if night_backpack != null else 0
	return run_state.get_item_count(tool_id) if run_state != null else 0


func get_active_tool_in_use_count(tool_id: StringName) -> int:
	var holders: Array = _active_tool_holders.get(tool_id, [])
	return holders.size()


func get_tool_available_count(tool_id: StringName) -> int:
	return maxi(get_active_tool_owned_count(tool_id) - get_active_tool_in_use_count(tool_id), 0)


func is_tool_available_for(tool_id: StringName, survivor_id: StringName = &"") -> bool:
	if survivor_id != &"":
		var holders: Array = _active_tool_holders.get(tool_id, [])
		if holders.has(survivor_id):
			return true
	return get_tool_available_count(tool_id) > 0


## Reserves 1 unit of `tool_id` for `survivor_id` during a concurrent task (e.g. Shovel clearing).
## Strictly caps concurrent tool users to the warehouse/backpack owned count.
func acquire_tool(tool_id: StringName, survivor_id: StringName) -> bool:
	if survivor_id == &"":
		return false
	if not _active_tool_holders.has(tool_id):
		_active_tool_holders[tool_id] = []
	var holders: Array = _active_tool_holders[tool_id]
	if holders.has(survivor_id):
		return true
	if get_tool_available_count(tool_id) <= 0:
		return false
	holders.append(survivor_id)
	return true


func release_tool(tool_id: StringName, survivor_id: StringName) -> void:
	if not _active_tool_holders.has(tool_id):
		return
	var holders: Array = _active_tool_holders[tool_id]
	holders.erase(survivor_id)
	if holders.is_empty():
		_active_tool_holders.erase(tool_id)


func release_all_tools_for(survivor_id: StringName) -> void:
	for tid in _active_tool_holders.keys():
		release_tool(tid, survivor_id)


func has_active_tool(tool_id: StringName) -> bool:
	return get_active_tool_owned_count(tool_id) > 0


func consume_active_tool(tool_id: StringName, amount: int = 1) -> bool:
	if is_night_scavenge_active():
		if night_backpack == null or not night_backpack.has_item(tool_id, amount):
			return false
		var removed: int = night_backpack.remove_item(tool_id, amount)
		if removed >= amount:
			backpack_changed.emit()
			return true
		return false
	if run_state != null and run_state.remove_item(tool_id, amount):
		inventory_changed.emit()
		return true
	return false


# ---- Clock & Modal Auto-Pause ----

func is_modal_open() -> bool:
	return _modal_pause_count > 0 or is_overnight_active


func is_clock_running() -> bool:
	return _modal_pause_count == 0 and not is_overnight_active and time_scale > 0.0


func push_modal_pause() -> void:
	_modal_pause_count += 1
	emit_time_update()


func pop_modal_pause() -> void:
	_modal_pause_count = maxi(_modal_pause_count - 1, 0)
	emit_time_update()


func set_time_scale(new_scale: float) -> void:
	time_scale = clampf(new_scale, 0.0, 2.0)
	emit_time_update()


func emit_time_update() -> void:
	if run_state == null:
		return
	if is_night_scavenge_active():
		night_time_updated.emit(run_state.day, night_minutes, time_scale, _modal_pause_count > 0)
	else:
		time_updated.emit(run_state.day, run_state.day_minutes, time_scale, _modal_pause_count > 0)


## Advances the daytime clock, survivors' survival needs, heaters, rainwater collectors,
## front-door visitors, and away-helping missions deterministically.
## Callable directly by ShelterMain._process AND headless tests.
func advance_daytime_clock(real_delta: float) -> void:
	if is_night_scavenge_active():
		return
	if run_state == null or not is_clock_running():
		return
	var game_mins: float = real_delta * ShelterConstants.GAME_MINUTES_PER_REAL_SEC * time_scale
	if game_mins <= 0.0:
		return
	var prev_mins: float = run_state.day_minutes
	run_state.day_minutes = minf(run_state.day_minutes + game_mins, ShelterConstants.DAY_END_MINUTES)
	var actual_hours: float = (run_state.day_minutes - prev_mins) / 60.0

	if actual_hours > 0.0:
		var prev_temp: float = run_state.get_indoor_temperature()
		var temp_changed: bool = false

		# 1. Tick built facilities (Heater daytime fuel burn & Rainwater Collector water fill)
		for slot_key in run_state.built_facilities.keys():
			var ftype: String = String(run_state.built_facilities[slot_key])
			var slot_id := StringName(slot_key)
			if ftype == "heater":
				var fs: Dictionary = run_state.get_facility_state(slot_id)
				var fuel_cur: float = float(fs.get("fuel", 0.0))
				if fuel_cur > 0.0:
					var next_fuel: float = maxf(fuel_cur - ShelterConstants.HEATER_DAY_BURN_PER_HOUR * actual_hours, 0.0)
					fs["fuel"] = snappedf(next_fuel, 0.01)
					facility_runtime_changed.emit(slot_id)
					if next_fuel <= 0.0 and fuel_cur > 0.0:
						temp_changed = true
						var h_node: Node = get_interactable(StringName("heater_%s" % slot_key))
						if is_instance_valid(h_node) and h_node is Node3D:
							emit_toast((h_node as Node3D).global_position + Vector3(0.0, 1.5, 0.0), "简易暖炉燃料已耗尽，室内开始降温！", true)
			elif ftype == "rainwater_collector":
				var rfs: Dictionary = run_state.get_facility_state(slot_id)
				if bool(rfs.get("has_filter", false)) and int(rfs.get("ready_water", 0)) <= 0:
					var cold_factor: float = 0.70 if run_state.get_outside_temperature() < 0.0 else 1.0
					var p: float = float(rfs.get("progress", 0.0)) + (actual_hours / ShelterConstants.RAINWATER_FILL_GAME_HOURS) * cold_factor
					if p >= 1.0:
						rfs["has_filter"] = false
						rfs["progress"] = 1.0
						rfs["ready_water"] = ShelterConstants.RAINWATER_YIELD_PER_FILTER
						facility_runtime_changed.emit(slot_id)
						var rc_node: Node = get_interactable(StringName("rain_%s" % slot_key))
						if is_instance_valid(rc_node) and rc_node is Node3D:
							emit_toast((rc_node as Node3D).global_position + Vector3(0.0, 1.55, 0.0), "雨水收集器已蓄满净水（+%d），点击收取！" % ShelterConstants.RAINWATER_YIELD_PER_FILTER, true)
					else:
						rfs["progress"] = clampf(p, 0.0, 1.0)
						facility_runtime_changed.emit(slot_id)

		var indoor_temp: float = run_state.get_indoor_temperature()
		if temp_changed or absf(indoor_temp - prev_temp) > 0.1:
			emit_temperature_update()

		# 2. Advance survival needs for present shelter survivors
		for sid in _survivor_order:
			if run_state.is_survivor_away_helping(sid):
				continue
			var agent: Node = _survivors.get(sid, null)
			var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
			if st != null:
				var sleeping: bool = is_instance_valid(agent) and agent.has_method("is_sleeping") and agent.is_sleeping()
				var working: bool = is_instance_valid(agent) and agent.has_method("is_working_task") and agent.is_working_task()
				st.advance_daytime(actual_hours, sleeping, working, indoor_temp)
				survival_stats_changed.emit(sid)

		# 3. Front-door visitor arrival & dusk departure check
		_tick_daily_visitor_schedule()

		# 4. Away-helping survivor return check (18:30 pm)
		if not run_state.away_helper.is_empty():
			var ret_m: float = float(run_state.away_helper.get("return_minutes", ShelterConstants.AWAY_HELPER_RETURN_MINUTES))
			if run_state.day_minutes >= ret_m:
				complete_away_helper_return(false)

	emit_time_update()

	if run_state.day_minutes >= ShelterConstants.DAY_END_MINUTES and _day_end_emitted_for_day != run_state.day:
		_day_end_emitted_for_day = run_state.day
		request_end_day(true)


## Advances the night scavenging clock (09:00 pm .. 05:00 am).
## Automatically triggers forced late evacuation when 05:00 am is reached.
func advance_night_clock(real_delta: float) -> void:
	if not is_night_scavenge_active():
		return
	if run_state == null or not is_clock_running():
		return
	var game_mins: float = real_delta * ShelterConstants.NIGHT_MINUTES_PER_REAL_SEC * time_scale
	if game_mins <= 0.0:
		return
	night_minutes = minf(night_minutes + game_mins, ShelterConstants.NIGHT_END_MINUTES)
	emit_time_update()

	if night_minutes >= ShelterConstants.NIGHT_END_MINUTES and not _night_dawn_emitted:
		_night_dawn_emitted = true
		night_evacuation_triggered.emit(true)


func request_end_day(forced_by_clock: bool = false) -> void:
	if is_overnight_active or is_night_scavenge_active():
		return
	is_overnight_active = true
	cancel_placement_mode()
	emit_time_update()
	day_end_requested.emit(forced_by_clock)


func cancel_end_day_prompt() -> void:
	if not is_overnight_active:
		return
	if run_state != null and run_state.day_minutes >= ShelterConstants.DAY_END_MINUTES:
		return # Cannot return to daytime once 08:00 pm is reached
	is_overnight_active = false
	emit_time_update()


# ---- Night Scavenging Session Lifecycle ----

## Begins a Night Scavenging session after the player has chosen scavenger, location, and packed items.
## Packed items have already been deducted from RunState.inventory into `packed_backpack`.
func begin_night_scavenge_session(
	scavenger_id: StringName,
	location_id: StringName,
	assignments: Dictionary,
	packed_backpack: BackpackInventory
) -> void:
	if run_state == null:
		return
	sync_survivor_positions_to_run_state()

	# Snapshot packed items so morning summary accurately distinguishes newly looted items
	night_brought_in_items = packed_backpack.to_item_counts().duplicate(true)
	night_backpack = packed_backpack
	night_scavenger_id = scavenger_id
	active_location_id = location_id
	night_assignments = assignments.duplicate(true)
	night_minutes = ShelterConstants.NIGHT_START_MINUTES
	night_action_mode = NightActionMode.SCAVENGE
	night_harmed_innocents = 0
	night_killed_innocents = 0
	night_killed_hostiles = 0
	_scavenger_death_emitted = false
	_night_dawn_emitted = false
	selected_weapon_id = get_best_available_night_weapon()

	# Ensure persistent location entry is initialized in RunState
	run_state.get_or_init_location_state(location_id)

	reset_scene_registries(false)
	game_mode = GameMode.NIGHT_SCAVENGE
	time_scale = 1.0
	game_mode_changed.emit(game_mode, active_location_id)
	night_action_mode_changed.emit(night_action_mode)
	equipped_weapon_changed.emit(selected_weapon_id)
	backpack_changed.emit()
	emit_time_update()


# ---- Phase 3B: Stealth Noise, Combat Mode, Weapons & NPC Registry ----

func emit_noise(world_pos: Vector3, radius: float, source_kind: StringName, source_id: StringName = &"", intensity: float = 1.0) -> void:
	if not is_night_scavenge_active() or radius <= 0.05:
		return
	noise_emitted.emit(world_pos, radius, source_kind, source_id, intensity)


func is_combat_mode() -> bool:
	return is_night_scavenge_active() and night_action_mode == NightActionMode.COMBAT


func set_night_action_mode(mode: NightActionMode) -> void:
	if not is_night_scavenge_active():
		return
	if night_action_mode == mode:
		return
	night_action_mode = mode
	_sync_equipped_weapon_valid()
	night_action_mode_changed.emit(night_action_mode)


func toggle_night_action_mode() -> void:
	if not is_night_scavenge_active():
		return
	var next_mode: NightActionMode = NightActionMode.COMBAT if night_action_mode == NightActionMode.SCAVENGE else NightActionMode.SCAVENGE
	set_night_action_mode(next_mode)


func get_available_night_weapons() -> Array[StringName]:
	var weapons: Array[StringName] = []
	for wid in ItemDatabase.WEAPON_PRIORITY:
		if wid == &"fists":
			weapons.append(wid)
		elif night_backpack != null and night_backpack.has_item(wid):
			weapons.append(wid)
	return weapons


func get_best_available_night_weapon() -> StringName:
	var avail: Array[StringName] = get_available_night_weapons()
	return avail[0] if not avail.is_empty() else &"fists"


func get_equipped_weapon_id() -> StringName:
	_sync_equipped_weapon_valid()
	return selected_weapon_id


func get_equipped_weapon_stats() -> Dictionary:
	return ItemDatabase.get_weapon_stats(get_equipped_weapon_id())


func set_equipped_weapon(weapon_id: StringName) -> void:
	var avail: Array[StringName] = get_available_night_weapons()
	if not avail.has(weapon_id):
		weapon_id = get_best_available_night_weapon()
	if selected_weapon_id != weapon_id:
		selected_weapon_id = weapon_id
		equipped_weapon_changed.emit(selected_weapon_id)


func cycle_equipped_weapon() -> StringName:
	var avail: Array[StringName] = get_available_night_weapons()
	if avail.is_empty():
		return &"fists"
	var idx: int = avail.find(selected_weapon_id)
	var next_id: StringName = avail[(idx + 1) % avail.size()]
	set_equipped_weapon(next_id)
	return next_id


func _sync_equipped_weapon_valid() -> void:
	var avail: Array[StringName] = get_available_night_weapons()
	if not avail.has(selected_weapon_id):
		selected_weapon_id = avail[0] if not avail.is_empty() else &"fists"
		equipped_weapon_changed.emit(selected_weapon_id)


func register_npc(npc: Node) -> void:
	var nid: StringName = npc.npc_id
	_npcs[nid] = npc
	if not _npc_order.has(nid):
		_npc_order.append(nid)
	npc_registered.emit(npc)


func unregister_npc(npc_id: StringName) -> void:
	_npc_order.erase(npc_id)
	if _npcs.erase(npc_id):
		npc_removed.emit(npc_id)


func get_npc(npc_id: StringName) -> Node:
	return _npcs.get(npc_id, null)


func get_all_npcs() -> Array[Node]:
	var out: Array[Node] = []
	for nid in _npc_order:
		var n: Node = _npcs.get(nid, null)
		if is_instance_valid(n):
			out.append(n)
	return out


func apply_damage_to_night_scavenger(dmg: float, attacker_name: String = "敌人") -> bool:
	if not is_night_scavenge_active() or run_state == null or night_scavenger_id == &"":
		return false
	var st: SurvivorSurvivalState = run_state.get_survivor_state(night_scavenger_id)
	if st == null or not st.is_alive:
		return true
	var died: bool = st.apply_combat_damage(dmg)
	AudioManager.play_sfx(&"player_hurt", -0.5, 0.05, 0.12)
	survival_stats_changed.emit(night_scavenger_id)
	var scav: Node = get_survivor(night_scavenger_id)
	if is_instance_valid(scav) and scav is Node3D:
		if died:
			emit_toast((scav as Node3D).global_position + Vector3(0.0, 2.05, 0.0), "重伤倒下！%s阵亡……" % _get_survivor_display_name(night_scavenger_id), true)
		else:
			emit_toast((scav as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "遭%s重击 -%d 生命（当前 %d%%）" % [attacker_name, int(round(dmg)), int(round(st.get_combat_hp()))], true)
	if died and not _scavenger_death_emitted:
		_scavenger_death_emitted = true
		var loc_cfg: Dictionary = ScavengeLocationDatabase.get_location(active_location_id)
		st.death_note = "第 %d 晚在「%s」与%s冲突时不幸身亡。" % [run_state.day, loc_cfg.get("name", String(active_location_id)), attacker_name]
		night_scavenger_died.emit(night_scavenger_id)
	return died


func record_harm_on_npc(is_cautious_or_innocent: bool, killed: bool) -> void:
	if not is_night_scavenge_active() or run_state == null:
		return
	if is_cautious_or_innocent:
		if killed:
			night_killed_innocents += 1
			record_survivor_stat(night_scavenger_id, "innocents_killed", 1)
		else:
			night_harmed_innocents += 1
			record_survivor_stat(night_scavenger_id, "innocents_harmed", 1)
		var st: SurvivorSurvivalState = run_state.get_survivor_state(night_scavenger_id)
		if st != null:
			st.apply_moral_guilt(killed)
			survival_stats_changed.emit(night_scavenger_id)
		var scav: Node = get_survivor(night_scavenger_id)
		if is_instance_valid(scav) and scav is Node3D:
			var guilt_msg: String = "你杀死了并非掠夺者的占屋者……强烈负罪感涌上心头。" if killed else "对方只是个占屋求生者……伤及无辜令心情沉重。"
			emit_toast((scav as Node3D).global_position + Vector3(0.0, 2.25, 0.0), guilt_msg, true)
	elif killed:
		night_killed_hostiles += 1
		record_survivor_stat(night_scavenger_id, "hostiles_downed", 1)


## Transfers items between a night container and the finite-slot night backpack.
func transfer_container_to_backpack(container_id: StringName, item_id: StringName, amount: int = 1) -> int:
	if not is_night_scavenge_active() or run_state == null or night_backpack == null:
		return 0
	var loc_id: StringName = active_location_id
	var loot: Dictionary = run_state.get_world_container_loot(container_id, loc_id)
	var avail: int = int(loot.get(String(item_id), 0))
	if avail <= 0:
		return 0
	var room: int = night_backpack.get_max_addable(item_id)
	var to_move: int = mini(mini(avail, maxi(amount, 0)), room)
	if to_move <= 0:
		return 0
	var removed: int = run_state.remove_from_world_container(container_id, item_id, to_move, loc_id)
	var added: int = night_backpack.add_item(item_id, removed)
	if added < removed:
		run_state.put_into_world_container(container_id, item_id, removed - added, loc_id)
	if added > 0:
		# Auto-equip better weapon if player picked up knife/crowbar/shovel while holding weaker gear
		if ItemDatabase.is_weapon_item(item_id):
			var cur_idx: int = ItemDatabase.WEAPON_PRIORITY.find(selected_weapon_id)
			var new_idx: int = ItemDatabase.WEAPON_PRIORITY.find(item_id)
			if new_idx >= 0 and (cur_idx < 0 or new_idx < cur_idx):
				selected_weapon_id = item_id
				equipped_weapon_changed.emit(selected_weapon_id)
		backpack_changed.emit()
		container_loot_changed.emit(container_id)
	return added


func transfer_all_container_to_backpack(container_id: StringName) -> int:
	if not is_night_scavenge_active() or run_state == null or night_backpack == null:
		return 0
	var total_added: int = 0
	var loc_id: StringName = active_location_id
	for iid in ItemDatabase.ITEM_ORDER:
		var loot: Dictionary = run_state.get_world_container_loot(container_id, loc_id)
		var avail: int = int(loot.get(String(iid), 0))
		if avail > 0:
			total_added += transfer_container_to_backpack(container_id, iid, avail)
	return total_added


func transfer_backpack_to_container(container_id: StringName, item_id: StringName, amount: int = 1) -> int:
	if not is_night_scavenge_active() or run_state == null or night_backpack == null:
		return 0
	var removed: int = night_backpack.remove_item(item_id, amount)
	if removed <= 0:
		return 0
	run_state.put_into_world_container(container_id, item_id, removed, active_location_id)
	_sync_equipped_weapon_valid()
	backpack_changed.emit()
	container_loot_changed.emit(container_id)
	return removed


func transfer_backpack_slot_to_container(container_id: StringName, slot_idx: int, amount: int = 1) -> int:
	if not is_night_scavenge_active() or run_state == null or night_backpack == null:
		return 0
	var res: Dictionary = night_backpack.remove_from_slot(slot_idx, amount)
	var removed: int = int(res.get("removed", 0))
	var iid: StringName = res.get("item_id", &"")
	if removed <= 0 or iid == &"":
		return 0
	run_state.put_into_world_container(container_id, iid, removed, active_location_id)
	_sync_equipped_weapon_valid()
	backpack_changed.emit()
	container_loot_changed.emit(container_id)
	return removed


# ---- Phase 4: Climate Facilities, Radio, Front-Door Visitors, Barter & Away-Help ----

func add_heater_fuel(slot_id: StringName, fuel_units: float, item_cost: Dictionary) -> bool:
	if run_state == null or not run_state.built_facilities.has(String(slot_id)):
		return false
	var fs: Dictionary = run_state.get_facility_state(slot_id)
	var cur: float = float(fs.get("fuel", 0.0))
	if cur >= ShelterConstants.HEATER_MAX_FUEL - 0.05:
		return false
	if not item_cost.is_empty() and not run_state.consume_items(item_cost):
		return false
	fs["fuel"] = snappedf(minf(cur + fuel_units, ShelterConstants.HEATER_MAX_FUEL), 0.01)
	if not item_cost.is_empty():
		inventory_changed.emit()
	facility_runtime_changed.emit(slot_id)
	emit_temperature_update()
	return true


func install_rainwater_filter(slot_id: StringName) -> bool:
	if run_state == null or not run_state.built_facilities.has(String(slot_id)):
		return false
	var fs: Dictionary = run_state.get_facility_state(slot_id)
	if bool(fs.get("has_filter", false)) or int(fs.get("ready_water", 0)) > 0:
		return false
	if not run_state.remove_item(&"filter", 1):
		return false
	fs["has_filter"] = true
	fs["progress"] = 0.0
	fs["ready_water"] = 0
	inventory_changed.emit()
	facility_runtime_changed.emit(slot_id)
	return true


func collect_rainwater(slot_id: StringName) -> int:
	if run_state == null or not run_state.built_facilities.has(String(slot_id)):
		return 0
	var fs: Dictionary = run_state.get_facility_state(slot_id)
	var ready: int = int(fs.get("ready_water", 0))
	if ready <= 0:
		return 0
	fs["ready_water"] = 0
	fs["progress"] = 0.0
	fs["has_filter"] = false
	run_state.add_item(&"water", ready)
	inventory_changed.emit()
	facility_runtime_changed.emit(slot_id)
	return ready


func listen_to_radio(survivor_id: StringName = &"") -> Dictionary:
	if run_state == null:
		return {}
	var first_today: bool = (run_state.radio_listened_day != run_state.day)
	var broadcast: Dictionary = WeatherSystem.generate_radio_broadcast(run_state)
	run_state.last_radio_broadcast = broadcast.duplicate(true)
	run_state.radio_listened_day = run_state.day
	if first_today:
		for sid in run_state.get_alive_survivor_ids():
			var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
			if st != null:
				st.mood = clampf(st.mood + 5.0, 0.0, 100.0)
				survival_stats_changed.emit(sid)
		if survivor_id != &"":
			record_survivor_stat(survivor_id, "radio_listens", 1)
	radio_panel_requested.emit(broadcast)
	return broadcast


func _tick_daily_visitor_schedule() -> void:
	if run_state == null or run_state.visitor_state.is_empty():
		return
	var vs: Dictionary = run_state.visitor_state
	var eid: String = String(vs.get("event_id", ""))
	if eid.is_empty():
		return
	var status: String = String(vs.get("status", "none"))
	var arrive_m: float = float(vs.get("arrive_minutes", ShelterConstants.VISITOR_ARRIVE_MINUTES))
	var leave_m: float = float(vs.get("leave_minutes", ShelterConstants.VISITOR_LEAVE_MINUTES))

	if status == "scheduled" and run_state.day_minutes >= arrive_m:
		vs["status"] = "waiting"
		visitor_state_changed.emit(vs)
		var v_label: String = get_active_visitor_display_name()
		emit_toast(
			Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.5, 1.85, 0.0),
			"咚咚咚！前门外有访客敲门：%s（点击前门气泡接待）" % v_label,
			true
		)
	elif (status == "waiting" or (status == "answered" and eid == "trader_franko")) and run_state.day_minutes >= leave_m:
		vs["status"] = "left"
		visitor_state_changed.emit(vs)
		emit_toast(
			Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.5, 1.85, 0.0),
			"天色渐晚，前门外的访客转身离去了。",
			false
		)


## Forces today's scheduled visitor to knock immediately (or spawns a specific visitor for tests).
func force_trigger_daily_visitor(override_event_id: String = "") -> bool:
	if run_state == null:
		return false
	if not override_event_id.is_empty():
		var stock: Dictionary = DayEventDatabase.generate_trader_stock(run_state.day, run_state.market_event_id) if override_event_id == "trader_franko" else {}
		run_state.visitor_state = {
			"day": run_state.day,
			"event_id": override_event_id,
			"status": "waiting",
			"arrive_minutes": run_state.day_minutes,
			"leave_minutes": ShelterConstants.VISITOR_LEAVE_MINUTES,
			"answered_by": "",
			"trader_stock": stock,
			"gift_payload": {},
		}
		visitor_state_changed.emit(run_state.visitor_state)
		return true
	if run_state.visitor_state.is_empty() or String(run_state.visitor_state.get("event_id", "")).is_empty():
		return false
	var st_str: String = String(run_state.visitor_state.get("status", "none"))
	if st_str == "scheduled" or st_str == "waiting":
		run_state.visitor_state["status"] = "waiting"
		visitor_state_changed.emit(run_state.visitor_state)
		return true
	return false


func has_active_front_door_visitor() -> bool:
	if run_state == null or run_state.visitor_state.is_empty():
		return false
	var eid: String = String(run_state.visitor_state.get("event_id", ""))
	if eid.is_empty():
		return false
	var status: String = String(run_state.visitor_state.get("status", "none"))
	if status == "waiting":
		return true
	if status == "answered" and eid == "trader_franko":
		return true
	return false


func get_active_visitor_display_name() -> String:
	if run_state == null or run_state.visitor_state.is_empty():
		return ""
	var eid: String = String(run_state.visitor_state.get("event_id", ""))
	if eid == "trader_franko":
		return "流浪商人「弗兰科」"
	if eid == "delayed_gift":
		var gp: Dictionary = run_state.visitor_state.get("gift_payload", {})
		return String(gp.get("source_title", "邻居送来谢礼"))
	var ev: Dictionary = DayEventDatabase.get_event(eid)
	return String(ev.get("visitor_name", "陌生访客"))


func answer_front_door(survivor_id: StringName) -> String:
	if not has_active_front_door_visitor() or run_state == null:
		return ""
	var vs: Dictionary = run_state.visitor_state
	var eid: String = String(vs.get("event_id", ""))
	vs["status"] = "answered"
	vs["answered_by"] = String(survivor_id)
	visitor_state_changed.emit(vs)
	if eid == "trader_franko":
		trade_panel_requested.emit()
	else:
		visitor_event_panel_requested.emit(eid)
	return eid


func dismiss_trader() -> void:
	if run_state == null or run_state.visitor_state.is_empty():
		return
	if String(run_state.visitor_state.get("event_id", "")) == "trader_franko":
		run_state.visitor_state["status"] = "resolved"
		visitor_state_changed.emit(run_state.visitor_state)
		emit_toast(Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.5, 1.85, 0.0), "弗兰科背起行囊告辞，约定改日再来。", false)


func get_active_trade_negotiation_bonus(negotiator_id: StringName = &"") -> float:
	var nid: StringName = negotiator_id
	if nid == &"" and run_state != null and not run_state.visitor_state.is_empty():
		nid = StringName(String(run_state.visitor_state.get("answered_by", "")))
	if nid == &"":
		nid = selected_survivor_id
	# Katia's signature trait ("善于交涉") gives +12% bargaining value!
	if nid == &"katia":
		return 1.12
	return 1.0


## Executes a validated pure-barter trade with Wandering Trader Franko.
## Rejects if value ratio is below acceptable threshold or stock is insufficient.
func execute_barter_trade(
	player_offer: Dictionary,
	trader_offer: Dictionary,
	negotiator_id: StringName = &""
) -> Dictionary:
	if run_state == null or run_state.visitor_state.is_empty():
		return {"ok": false, "summary": "当前没有商人在门口。"}
	var vs: Dictionary = run_state.visitor_state
	if String(vs.get("event_id", "")) != "trader_franko":
		return {"ok": false, "summary": "当前访客并非商人。"}
	var trader_stock: Dictionary = vs.get("trader_stock", {})

	# Validate player inventory & trader stock
	for k in player_offer.keys():
		var q: int = int(player_offer[k])
		if q > 0 and run_state.get_item_count(StringName(k)) < q:
			return {"ok": false, "summary": "我方仓库「%s」库存不足。" % ItemDatabase.get_item_name(StringName(k))}
	for k in trader_offer.keys():
		var q: int = int(trader_offer[k])
		if q > 0 and int(trader_stock.get(String(k), 0)) < q:
			return {"ok": false, "summary": "商人处「%s」存货不足。" % ItemDatabase.get_item_name(StringName(k))}

	var neg_bonus: float = get_active_trade_negotiation_bonus(negotiator_id)
	var eval: Dictionary = DayEventDatabase.evaluate_barter_offer(
		player_offer, trader_offer, run_state.market_event_id, neg_bonus
	)
	if not bool(eval.get("acceptable", false)):
		return {"ok": false, "summary": String(eval.get("verdict", "报价不足，无法成交。")), "eval": eval}

	# Commit barter swap cleanly
	for k in player_offer.keys():
		var q: int = int(player_offer[k])
		if q > 0:
			run_state.remove_item(StringName(k), q)
			trader_stock[String(k)] = int(trader_stock.get(String(k), 0)) + q
	for k in trader_offer.keys():
		var q: int = int(trader_offer[k])
		if q > 0:
			run_state.add_item(StringName(k), q)
			var rem: int = int(trader_stock.get(String(k), 0)) - q
			if rem <= 0:
				trader_stock.erase(String(k))
			else:
				trader_stock[String(k)] = rem

	var actor: StringName = negotiator_id if negotiator_id != &"" else StringName(String(vs.get("answered_by", "")))
	if actor == &"":
		actor = selected_survivor_id
	record_survivor_stat(actor, "trades_done", 1)
	AudioManager.play_sfx(&"barter_deal", -1.5, 0.04, 0.15)
	inventory_changed.emit()
	visitor_state_changed.emit(vs)
	return {"ok": true, "summary": "以物易物成交！物资已更新至公共仓库。", "eval": eval}


## Resolves a non-trader front-door visitor event (recruit, moral donate, away-help, delayed gift).
func resolve_visitor_event(
	accept: bool,
	actor_id: StringName = &"",
	chosen_helper_id: StringName = &""
) -> Dictionary:
	if run_state == null or run_state.visitor_state.is_empty():
		return {"ok": false, "summary": "当前没有可处理的来访事件。"}
	var vs: Dictionary = run_state.visitor_state
	var eid: String = String(vs.get("event_id", ""))
	if eid.is_empty() or eid == "trader_franko":
		return {"ok": false, "summary": "当前事件不适用此操作。"}

	var actor: StringName = actor_id
	if actor == &"":
		actor = StringName(String(vs.get("answered_by", "")))
	if actor == &"":
		actor = selected_survivor_id

	# Case 1: Delayed Thank-You Gift Delivery
	if eid == "delayed_gift":
		var gp: Dictionary = vs.get("gift_payload", {})
		var items: Dictionary = gp.get("items", {})
		var gain_parts: Array[String] = []
		for ik in items.keys():
			var amt: int = int(items[ik])
			if amt > 0:
				run_state.add_item(StringName(ik), amt)
				gain_parts.append("%s +%d" % [ItemDatabase.get_item_name(StringName(ik)), amt])
		# Remove delivered entry from pending_gifts
		for i in range(run_state.pending_gifts.size()):
			var pg: Dictionary = run_state.pending_gifts[i]
			if String(pg.get("source_title", "")) == String(gp.get("source_title", "")) and int(pg.get("deliver_day", 999)) <= run_state.day:
				run_state.pending_gifts.remove_at(i)
				break
		for sid in run_state.get_alive_survivor_ids():
			var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
			if st != null:
				st.mood = clampf(st.mood + 6.0, 0.0, 100.0)
				survival_stats_changed.emit(sid)
		vs["status"] = "resolved"
		inventory_changed.emit()
		visitor_state_changed.emit(vs)
		var msg: String = "收下了邻居的回礼：%s（全队心情回升）。" % "、".join(gain_parts)
		emit_toast(Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.6, 1.9, 0.0), msg, true)
		return {"ok": true, "summary": msg}

	var ev: Dictionary = DayEventDatabase.get_event(eid)
	if ev.is_empty():
		vs["status"] = "resolved"
		visitor_state_changed.emit(vs)
		return {"ok": false, "summary": "未知事件。"}

	var kind: String = String(ev.get("kind", ""))
	if not run_state.completed_event_ids.has(eid):
		run_state.completed_event_ids.append(eid)

	# Case 2: Recruit 3rd Survivor (Bruno)
	if kind == "recruit":
		var rec_id := StringName(String(ev.get("recruit_survivor_id", "bruno")))
		if accept:
			run_state.add_survivor_to_roster(rec_id)
			_apply_team_mood_delta(float(ev.get("accept_mood_delta", 8.0)))
			record_survivor_stat(actor, "neighbors_helped", 1)
			vs["status"] = "resolved"
			visitor_state_changed.emit(vs)
			survivor_recruited.emit(rec_id)
			var msg: String = String(ev.get("accept_result", "新成员已加入庇护所！"))
			emit_toast(Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.8, 1.95, 0.0), msg, true)
			return {"ok": true, "summary": msg, "recruited_id": rec_id}
		else:
			_apply_team_mood_delta(float(ev.get("decline_mood_delta", -5.0)))
			record_survivor_stat(actor, "neighbors_refused", 1)
			vs["status"] = "resolved"
			visitor_state_changed.emit(vs)
			var msg: String = String(ev.get("decline_result", "你婉言拒绝了对方。"))
			emit_toast(Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.8, 1.95, 0.0), msg, false)
			return {"ok": true, "summary": msg}

	# Case 3: Moral Donation + Delayed Gift Queue
	if kind == "donate":
		if accept:
			var cost: Dictionary = DayEventDatabase.resolve_affordable_cost(ev, run_state)
			if cost.is_empty() or not run_state.consume_items(cost):
				return {"ok": false, "summary": "公共仓库所需物资不足，无法答应请求。"}
			inventory_changed.emit()
			_apply_team_mood_delta(float(ev.get("accept_mood_delta", 12.0)))
			record_survivor_stat(actor, "neighbors_helped", 1)
			if ev.has("delayed_gift"):
				var dg: Dictionary = ev["delayed_gift"]
				run_state.pending_gifts.append({
					"deliver_day": run_state.day + int(dg.get("delay_days", 1)),
					"source_title": String(dg.get("source_title", "邻居谢礼")),
					"message": String(dg.get("message", "邻居送来谢礼。")),
					"items": (dg.get("items", {}) as Dictionary).duplicate(true),
				})
			vs["status"] = "resolved"
			visitor_state_changed.emit(vs)
			var msg: String = String(ev.get("accept_result", "你帮助了邻居。"))
			emit_toast(Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.8, 1.95, 0.0), msg, true)
			return {"ok": true, "summary": msg}
		else:
			_apply_team_mood_delta(float(ev.get("decline_mood_delta", -8.0)))
			record_survivor_stat(actor, "neighbors_refused", 1)
			vs["status"] = "resolved"
			visitor_state_changed.emit(vs)
			var msg: String = String(ev.get("decline_result", "你拒绝了请求。"))
			emit_toast(Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.8, 1.95, 0.0), msg, false)
			return {"ok": true, "summary": msg}

	# Case 4: Send 1 Survivor Out to Help Neighbor Until Dusk
	if kind == "away_help":
		if accept:
			var helper_id: StringName = chosen_helper_id if chosen_helper_id != &"" else actor
			var h_st: SurvivorSurvivalState = run_state.get_survivor_state(helper_id)
			if h_st == null or not h_st.is_alive:
				return {"ok": false, "summary": "选定的幸存者不可派遣。"}
			var h_node: Node = get_survivor(helper_id)
			if is_instance_valid(h_node) and h_node.has_method("interrupt_current_task"):
				h_node.interrupt_current_task(false)
			run_state.away_helper = {
				"survivor_id": String(helper_id),
				"return_minutes": ShelterConstants.AWAY_HELPER_RETURN_MINUTES,
				"event_title": String(ev.get("title", "邻里互助")),
				"reward": (ev.get("reward", {}) as Dictionary).duplicate(true),
				"helper_fatigue_cost": float(ev.get("helper_fatigue_cost", 24.0)),
				"helper_hunger_cost": float(ev.get("helper_hunger_cost", 14.0)),
				"helper_mood_gain": float(ev.get("helper_mood_gain", 16.0)),
				"team_mood_gain": float(ev.get("team_mood_gain", 6.0)),
			}
			vs["status"] = "resolved"
			visitor_state_changed.emit(vs)
			away_helper_changed.emit(run_state.away_helper)
			# Switch active selection to another present survivor if possible
			if selected_survivor_id == helper_id:
				for alt_sid in _survivor_order:
					if alt_sid != helper_id and not run_state.is_survivor_away_helping(alt_sid):
						select_survivor(alt_sid)
						break
			var msg: String = "%s随邻居出门帮忙搬运物资，将于傍晚 18:30 归来。" % _get_survivor_display_name(helper_id)
			emit_toast(Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.8, 1.95, 0.0), msg, true)
			return {"ok": true, "summary": msg}
		else:
			_apply_team_mood_delta(float(ev.get("decline_mood_delta", -4.0)))
			record_survivor_stat(actor, "neighbors_refused", 1)
			vs["status"] = "resolved"
			visitor_state_changed.emit(vs)
			var msg: String = String(ev.get("decline_result", "你推辞了帮忙请求。"))
			emit_toast(Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.8, 1.95, 0.0), msg, false)
			return {"ok": true, "summary": msg}

	vs["status"] = "resolved"
	visitor_state_changed.emit(vs)
	return {"ok": true, "summary": "事件已处理。"}


## Completes an active daytime neighbor-help mission, returning the helper with reward loot & mood boost.
func complete_away_helper_return(silent: bool = false) -> String:
	if run_state == null or run_state.away_helper.is_empty():
		return ""
	var ah: Dictionary = run_state.away_helper.duplicate(true)
	run_state.away_helper = {}

	var hid := StringName(String(ah.get("survivor_id", "")))
	var hname: String = _get_survivor_display_name(hid)
	var reward: Dictionary = ah.get("reward", {})
	var gain_parts: Array[String] = []
	for ik in reward.keys():
		var amt: int = int(reward[ik])
		if amt > 0:
			run_state.add_item(StringName(ik), amt)
			gain_parts.append("%s +%d" % [ItemDatabase.get_item_name(StringName(ik)), amt])

	var hst: SurvivorSurvivalState = run_state.get_survivor_state(hid)
	if hst != null and hst.is_alive:
		hst.fatigue = clampf(hst.fatigue + float(ah.get("helper_fatigue_cost", 24.0)), 0.0, 100.0)
		hst.hunger = clampf(hst.hunger + float(ah.get("helper_hunger_cost", 14.0)), 0.0, 100.0)
		hst.mood = clampf(hst.mood + float(ah.get("helper_mood_gain", 16.0)), 0.0, 100.0)
		hst.record_stat("neighbors_helped", 1)
		survival_stats_changed.emit(hid)

	var team_gain: float = float(ah.get("team_mood_gain", 6.0))
	for sid in run_state.get_alive_survivor_ids():
		if sid == hid:
			continue
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st != null:
			st.mood = clampf(st.mood + team_gain, 0.0, 100.0)
			survival_stats_changed.emit(sid)

	inventory_changed.emit()
	away_helper_changed.emit({})
	var line: String = "【助人归来】%s帮邻居搬运完物资平安返回，带回谢礼：%s（全队心情大好）。" % [hname, "、".join(gain_parts)]
	if not silent:
		emit_toast(Vector3(ShelterLayoutConfig.FRONT_DOOR_X + 0.8, 2.0, 0.0), line, true)
	return line


func _apply_team_mood_delta(delta: float) -> void:
	if run_state == null or absf(delta) < 0.01:
		return
	for sid in run_state.get_alive_survivor_ids():
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st != null:
			st.mood = clampf(st.mood + delta, 0.0, 100.0)
			survival_stats_changed.emit(sid)


func enter_endless_mode(auto_save: bool = true, save_path: String = SaveManager.DEFAULT_SAVE_PATH) -> void:
	if run_state == null:
		return
	run_state.endless_mode = true
	run_state.campaign_outcome = ""
	if auto_save:
		if SaveManager.save_run(run_state, save_path):
			save_state_changed.emit(true)


## Applies overnight indoor cold check, burns overnight heater fuel, and completes rain collectors.
func _settle_overnight_climate_and_facilities(report: Array[String], stay_ids: Array[StringName]) -> void:
	if run_state == null:
		return
	var overnight_temp: float = run_state.get_indoor_temperature()
	var had_lit_heater: bool = not run_state.get_lit_heater_fuels().is_empty()
	var was_cold_wave: bool = run_state.is_cold_wave_day()

	# 1. Cold sickness risk when indoor temp < 10°C
	if overnight_temp < ShelterConstants.COLD_DANGER_TEMP_C:
		var chilled_names: Array[String] = []
		for sid in stay_ids:
			var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
			if st != null and st.apply_overnight_cold(overnight_temp):
				chilled_names.append(_get_survivor_display_name(sid))
				survival_stats_changed.emit(sid)
		if not chilled_names.is_empty():
			report.append("【严寒侵袭】昨晚室内气温低至 +%d°C（低于 10°C），%s受寒导致病情加重！请尽快生起简易暖炉或封堵墙洞。" % [
				int(round(overnight_temp)), "、".join(chilled_names)
			])
	elif was_cold_wave and had_lit_heater:
		report.append("【暖炉供暖】简易暖炉彻夜燃烧，将室内温度维持在 +%d°C，庇护所平安抵御了室外寒潮。" % int(round(overnight_temp)))

	# 2. Consume overnight heater fuel & finish overnight rainwater accumulation
	for slot_key in run_state.built_facilities.keys():
		var ftype: String = String(run_state.built_facilities[slot_key])
		var slot_id := StringName(slot_key)
		if ftype == "heater":
			var hfs: Dictionary = run_state.get_facility_state(slot_id)
			var cur_f: float = float(hfs.get("fuel", 0.0))
			if cur_f > 0.0:
				hfs["fuel"] = snappedf(maxf(cur_f - ShelterConstants.HEATER_NIGHT_BURN, 0.0), 0.01)
		elif ftype == "rainwater_collector":
			var rfs: Dictionary = run_state.get_facility_state(slot_id)
			if bool(rfs.get("has_filter", false)) and int(rfs.get("ready_water", 0)) <= 0:
				rfs["has_filter"] = false
				rfs["progress"] = 1.0
				rfs["ready_water"] = ShelterConstants.RAINWATER_YIELD_PER_FILTER


func _append_dawn_war_and_weather_hints(report: Array[String]) -> void:
	if run_state == null:
		return
	if run_state.is_cold_wave_day() and run_state.day == run_state.cold_wave_start_day:
		report.append("【寒潮降临】第 %d 天室外气温骤降至 %+d°C，飘起了冷雪！请密切关注左上角温度计并及时给暖炉加柴。" % [
			run_state.day, int(round(run_state.get_outside_temperature()))
		])
	if not run_state.endless_mode and run_state.has_any_alive_survivor():
		var days_left: int = run_state.ceasefire_target_day - run_state.day + 1
		if days_left == 2:
			report.append("【战局缓和】远方炮火渐渐稀疏，传闻停火谈判已接近尾声——再坚持最后 2 天就能迎来和平！")
		elif days_left == 1:
			report.append("【停火前夜】明天黎明停火协议就将正式生效！撑过今天与今晚，我们就能活着走出这场战争！")


func _evaluate_campaign_outcome_after_advance() -> void:
	if run_state == null:
		return
	if not run_state.has_any_alive_survivor():
		run_state.campaign_outcome = "defeat"
		campaign_ended.emit("defeat")
	elif run_state.is_victory_reached():
		run_state.campaign_outcome = "victory"
		campaign_ended.emit("victory")


# ---- Home Defense / Night Theft Resolution ----

## Evaluates overnight shelter security based on stay-at-home assignments, patched wall breaches,
## and current city crime levels. Returns 1 concise morning diary line.
func resolve_night_home_defense(assignments: Dictionary, exclude_scavenger_id: StringName = &"") -> String:
	if run_state == null:
		return ""

	var guard_names: Array[String] = []
	var stay_ids: Array[StringName] = []
	for sid in run_state.get_roster_ids():
		var st_check: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st_check == null or not st_check.is_alive:
			continue
		if sid == exclude_scavenger_id:
			continue
		var assign: StringName = StringName(assignments.get(sid, &"sleep_floor"))
		if assign == &"scavenge":
			continue
		stay_ids.append(sid)
		if assign == &"guard":
			guard_names.append(_get_survivor_display_name(sid))

	var patched_n: int = run_state.get_patched_breach_count()
	var total_breaches: int = ShelterLayoutConfig.get_wall_breaches().size()
	var mev: Dictionary = WeatherSystem.get_market_event(run_state.market_event_id)
	var crime_bonus: float = float(mev.get("raid_risk_bonus", 0.0))
	var breach_reduction: float = float(patched_n) * 0.18
	var roll: float = night_raid_roll_override if night_raid_roll_override >= 0.0 else randf()

	if not guard_names.is_empty():
		var repel_chance: float = clampf(0.25 - breach_reduction * 0.45 + crime_bonus * 0.3, 0.08, 0.35)
		if roll < repel_chance:
			var seal_note: String = "（外墙破洞已封堵，窃贼无从潜入）" if patched_n >= total_breaches else ""
			return "【庇护所防卫】深夜有小偷试图撬门闯入，被守夜的%s及时喝退，所有物资安然无恙。%s" % ["、".join(guard_names), seal_note]
		return "【庇护所防卫】%s整夜保持警惕，庇护所度过了一个平安无事的夜晚。" % "、".join(guard_names)

	# Nobody guarded the shelter -> burglary risk mitigated strongly by sealed wall breaches!
	var raid_threshold: float = clampf(0.55 - breach_reduction + crime_bonus, 0.12, 0.72)
	if roll < raid_threshold:
		var stolen_parts: Array[String] = []
		var steal_pool: Array[StringName] = [&"wood", &"parts", &"fuel", &"water", &"raw_food", &"vegetables", &"cooked_food"]
		var max_types: int = 1 if patched_n >= total_breaches else 2
		var stolen_types: int = 0
		for iid in steal_pool:
			if stolen_types >= max_types:
				break
			var cur: int = run_state.get_item_count(iid)
			if cur >= 2:
				var take: int = 1 if patched_n >= total_breaches else mini(2, maxi(1, cur / 3))
				run_state.remove_item(iid, take)
				stolen_parts.append("%s x%d" % [ItemDatabase.get_item_name(iid), take])
				stolen_types += 1
			elif cur == 1 and stolen_types == 0:
				run_state.remove_item(iid, 1)
				stolen_parts.append("%s x1" % ItemDatabase.get_item_name(iid))
				stolen_types += 1

		var injury_note: String = ""
		if not stay_ids.is_empty() and patched_n < total_breaches:
			var victim_id: StringName = stay_ids[0]
			var vst: SurvivorSurvivalState = run_state.get_survivor_state(victim_id)
			if vst != null:
				vst.injury = clampf(vst.injury + 14.0, 0.0, 100.0)
				vst.mood = clampf(vst.mood - 8.0, 0.0, 100.0)
				survival_stats_changed.emit(victim_id)
				var vname: String = _get_survivor_display_name(victim_id)
				injury_note = "%s在慌乱中受了点轻伤。" % vname

		if stolen_parts.is_empty():
			return "【夜间遭窃】因无人守夜，盗贼摸进了庇护所，好在仓库里几乎空无一物，对方扫兴离开。%s" % injury_note
		inventory_changed.emit()
		return "【夜间遭窃】因无人守夜，庇护所夜间遭到窃贼光顾，损失了 %s。%s" % ["、".join(stolen_parts), injury_note]

	if patched_n > 0:
		return "【庇护所防卫】昨晚虽然无人守夜，但封堵好的外墙木板挡住了不怀好意的目光，一夜平安。"
	return "【庇护所防卫】昨晚虽然无人守夜，但侥幸没有遭到窃贼侵扰。"


func _get_survivor_display_name(survivor_id: StringName) -> String:
	var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(survivor_id)
	if not cfg.is_empty():
		return String(cfg["display_name"])
	return String(survivor_id)


## Settles a Night Scavenging run upon evacuation (voluntary or forced at 05:00 am):
## - Deposits all carried items & tools back into RunState.inventory
## - Generates scavenging loot summary + scavenger survival update
## - Settles stay-at-home survivors & home raid defense
## - Advances to Day N+1 (06:00 am) and auto-saves JSON snapshot
func settle_night_scavenge_and_advance_day(
	forced_late_return: bool,
	auto_save: bool = true,
	save_path: String = SaveManager.DEFAULT_SAVE_PATH
) -> Array[String]:
	if run_state == null:
		return []

	var loc_cfg: Dictionary = ScavengeLocationDatabase.get_location(active_location_id)
	var loc_name: String = loc_cfg.get("name", String(active_location_id))
	var carried: Dictionary = night_backpack.to_item_counts()

	# 1. Deposit ALL carried items (loot + brought tools) into public shelter warehouse
	for k in carried.keys():
		run_state.add_item(StringName(k), int(carried[k]))

	# 2. Compute net newly acquired loot vs brought-in items
	var gained_parts: Array[String] = []
	var gained_total: int = 0
	var returned_tools: Array[String] = []
	for iid in ItemDatabase.ITEM_ORDER:
		var k: String = String(iid)
		var back_amt: int = int(carried.get(k, 0))
		var out_amt: int = int(night_brought_in_items.get(k, 0))
		var net_gain: int = back_amt - out_amt
		if net_gain > 0:
			gained_parts.append("%s +%d" % [ItemDatabase.get_item_name(iid), net_gain])
			gained_total += net_gain
		elif back_amt > 0 and ItemDatabase.is_tool_item(iid):
			returned_tools.append("%s x%d" % [ItemDatabase.get_item_name(iid), back_amt])

	var report: Array[String] = []
	var away_line: String = complete_away_helper_return(true)
	if not away_line.is_empty():
		report.append(away_line)

	# 3. Scavenger diary line & survival update
	var scav_name: String = _get_survivor_display_name(night_scavenger_id)
	var scav_st: SurvivorSurvivalState = run_state.get_survivor_state(night_scavenger_id)
	if scav_st != null:
		report.append(scav_st.apply_night_scavenge(scav_name, loc_name, forced_late_return, gained_total))
		scav_st.record_stat("night_scavenges", 1)
		scav_st.record_stat("items_looted", gained_total)
		if scav_st.injury >= 25.0:
			report.append("【战伤记录】%s在夜间冲突中负伤归来（当前：%s），需要尽快使用绷带包扎。" % [scav_name, scav_st.get_health_tier()])
		survival_stats_changed.emit(night_scavenger_id)

	if night_killed_innocents > 0:
		report.append("【良心谴责】%s在「%s」杀害了无辜的占屋求生者，强烈的负罪感令其心情大幅下滑。" % [scav_name, loc_name])
	elif night_harmed_innocents > 0:
		report.append("【良心谴责】%s在「%s」主动伤及并非掠夺者的占屋者，内心深感不安与愧疚。" % [scav_name, loc_name])
	elif night_killed_hostiles > 0:
		report.append("【夜间交锋】%s在「%s」放倒了 %d 名敌对武装人员，惊险全身而退。" % [scav_name, loc_name, night_killed_hostiles])

	if not gained_parts.is_empty():
		var loot_line: String = "【拾荒收获】带回并存入仓库：%s。" % "、".join(gained_parts)
		if not returned_tools.is_empty():
			loot_line += "（随身工具已归库：%s）" % "、".join(returned_tools)
		report.append(loot_line)
	elif not returned_tools.is_empty():
		report.append("【拾荒收获】本次未带回额外新物资，随身工具已归库：%s。" % "、".join(returned_tools))
	else:
		report.append("【拾荒收获】本次空手而归。")

	# 4. Stay-at-home survivors overnight settlement (supports 2 or 3+ roster members!)
	var stay_ids: Array[StringName] = []
	for sid in run_state.get_roster_ids():
		if sid == night_scavenger_id:
			continue
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st == null or not st.is_alive:
			continue
		stay_ids.append(sid)
		var assign: StringName = StringName(night_assignments.get(sid, &"sleep_floor"))
		if assign == &"scavenge":
			assign = &"sleep_floor"
		report.append(st.apply_overnight(assign, _get_survivor_display_name(sid)))
		survival_stats_changed.emit(sid)

	# 4b. Overnight indoor temperature, heater fuel burn, & rainwater collection
	_settle_overnight_climate_and_facilities(report, stay_ids)

	# 5. Home defense / theft check
	var defense_line: String = resolve_night_home_defense(night_assignments, night_scavenger_id)
	if not defense_line.is_empty():
		report.append(defense_line)

	# 6. Advance to DAY N+1, schedule new day's weather/market/visitor, and check ceasefire victory!
	run_state.day += 1
	run_state.day_minutes = ShelterConstants.DAY_START_MINUTES
	run_state.prepare_for_new_day()
	_append_dawn_war_and_weather_hints(report)
	run_state.last_morning_report = report
	_day_end_emitted_for_day = -1
	_evaluate_campaign_outcome_after_advance()

	night_backpack.reset(ShelterConstants.DEFAULT_BACKPACK_SLOTS)
	night_brought_in_items.clear()
	night_assignments.clear()
	night_scavenger_id = &""
	active_location_id = &""
	night_action_mode = NightActionMode.SCAVENGE
	selected_weapon_id = &"fists"
	night_harmed_innocents = 0
	night_killed_innocents = 0
	night_killed_hostiles = 0
	_scavenger_death_emitted = false
	game_mode = GameMode.DAY_SHELTER
	is_overnight_active = true
	_night_dawn_emitted = false

	inventory_changed.emit()

	if auto_save:
		var ok: bool = SaveManager.save_run(run_state, save_path)
		if ok:
			save_state_changed.emit(true)

	return report


## Safely settles a Night Scavenging run when the scavenger dies in combat:
## - Drops carried backpack items at the death spot in visited_locations
## - Records death diary & applies grief mood drop to surviving teammates
## - Advances to Day N+1 without soft-locking (and lets UI present Memorial if all died)
func settle_night_scavenger_death_and_advance_day(
	dead_survivor_id: StringName,
	death_floor: int = 0,
	death_x: float = 0.0,
	auto_save: bool = true,
	save_path: String = SaveManager.DEFAULT_SAVE_PATH
) -> Array[String]:
	if run_state == null:
		return []

	var loc_cfg: Dictionary = ScavengeLocationDatabase.get_location(active_location_id)
	var loc_name: String = loc_cfg.get("name", String(active_location_id))
	var dead_name: String = _get_survivor_display_name(dead_survivor_id)
	var dead_st: SurvivorSurvivalState = run_state.get_survivor_state(dead_survivor_id)
	if dead_st != null:
		dead_st.is_alive = false
		dead_st.injury = 100.0
		dead_st.history["died_day"] = run_state.day
		if dead_st.death_note.is_empty():
			dead_st.death_note = "第 %d 晚在「%s」冲突中不幸阵亡。" % [run_state.day, loc_name]

	var carried: Dictionary = night_backpack.to_item_counts()
	if not carried.is_empty() and active_location_id != &"":
		var drop_cid := StringName("fallen_%s_d%d" % [String(dead_survivor_id), run_state.day])
		run_state.register_dynamic_loot_bundle(
			active_location_id,
			drop_cid,
			"%s的遗物背包" % dead_name,
			death_floor,
			death_x,
			-0.42,
			carried
		)

	var report: Array[String] = []
	var away_line: String = complete_away_helper_return(true)
	if not away_line.is_empty():
		report.append(away_line)
	report.append("【噩耗 · 阵亡】我们永远失去了%s……他在第 %d 晚前往「%s」拾荒时死于激烈冲突，未能回到庇护所。" % [dead_name, run_state.day, loc_name])
	if not carried.is_empty():
		report.append("【遗物散落】%s随身携带的背包与物资遗落在了「%s」。" % [dead_name, loc_name])

	var stay_ids: Array[StringName] = []
	for sid in run_state.get_roster_ids():
		if sid == dead_survivor_id:
			continue
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st == null or not st.is_alive:
			continue
		stay_ids.append(sid)
		var assign: StringName = StringName(night_assignments.get(sid, &"sleep_floor"))
		if assign == &"scavenge":
			assign = &"sleep_floor"
		var dname: String = _get_survivor_display_name(sid)
		report.append(st.apply_overnight(assign, dname))
		st.mood = clampf(st.mood - 18.0, 0.0, 100.0)
		report.append("【悲痛】得知%s再也没有回来，%s陷入了深深的绝望与哀痛。" % [dead_name, dname])
		survival_stats_changed.emit(sid)

	if run_state.has_any_alive_survivor():
		_settle_overnight_climate_and_facilities(report, stay_ids)
		var defense_line: String = resolve_night_home_defense(night_assignments, dead_survivor_id)
		if not defense_line.is_empty():
			report.append(defense_line)
	else:
		report.append("【全员阵亡】庇护所已空无一人，漫长的围城之夜吞噬了最后的幸存者。")

	run_state.day += 1
	run_state.day_minutes = ShelterConstants.DAY_START_MINUTES
	run_state.prepare_for_new_day()
	if run_state.has_any_alive_survivor():
		_append_dawn_war_and_weather_hints(report)
	run_state.last_morning_report = report
	_day_end_emitted_for_day = -1
	_evaluate_campaign_outcome_after_advance()

	night_backpack.reset(ShelterConstants.DEFAULT_BACKPACK_SLOTS)
	night_brought_in_items.clear()
	night_assignments.clear()
	night_scavenger_id = &""
	active_location_id = &""
	night_action_mode = NightActionMode.SCAVENGE
	selected_weapon_id = &"fists"
	night_harmed_innocents = 0
	night_killed_innocents = 0
	night_killed_hostiles = 0
	_scavenger_death_emitted = false
	game_mode = GameMode.DAY_SHELTER
	is_overnight_active = true
	_night_dawn_emitted = false

	inventory_changed.emit()

	if auto_save:
		var ok: bool = SaveManager.save_run(run_state, save_path)
		if ok:
			save_state_changed.emit(true)

	return report


## Settles one night directly without scavenging (Phase 2 path preserved cleanly).
## Set `include_raid_check = true` from gameplay UI to include home defense reporting.
func settle_overnight_and_advance_day(
	assignments: Dictionary,
	auto_save: bool = true,
	save_path: String = SaveManager.DEFAULT_SAVE_PATH,
	include_raid_check: bool = false
) -> Array[String]:
	if run_state == null:
		return []

	sync_survivor_positions_to_run_state()

	var report: Array[String] = []
	var away_line: String = complete_away_helper_return(true)
	if not away_line.is_empty():
		report.append(away_line)

	var stay_ids: Array[StringName] = []
	for sid in run_state.get_roster_ids():
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st == null or not st.is_alive:
			continue
		stay_ids.append(sid)
		var agent: Node = _survivors.get(sid, null)
		var dname: String = agent.display_name if is_instance_valid(agent) else _get_survivor_display_name(sid)
		var assign: StringName = StringName(assignments.get(sid, &"sleep_floor"))
		var line: String = st.apply_overnight(assign, dname)
		report.append(line)
		survival_stats_changed.emit(sid)

	_settle_overnight_climate_and_facilities(report, stay_ids)

	if include_raid_check:
		var def_line: String = resolve_night_home_defense(assignments, &"")
		if not def_line.is_empty():
			report.append(def_line)

	run_state.day += 1
	run_state.day_minutes = ShelterConstants.DAY_START_MINUTES
	run_state.prepare_for_new_day()
	_append_dawn_war_and_weather_hints(report)
	run_state.last_morning_report = report
	_day_end_emitted_for_day = -1
	_evaluate_campaign_outcome_after_advance()
	emit_temperature_update()
	visitor_state_changed.emit(run_state.visitor_state)

	if auto_save:
		var ok: bool = SaveManager.save_run(run_state, save_path)
		if ok:
			save_state_changed.emit(true)

	return report


func finish_morning_transition() -> void:
	is_overnight_active = false
	emit_time_update()
	if run_state != null:
		day_started.emit(run_state.day, run_state.last_morning_report)


func sync_survivor_positions_to_run_state() -> void:
	if run_state == null or is_night_scavenge_active():
		return
	for sid in _survivor_order:
		var agent: Node = _survivors.get(sid, null)
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if is_instance_valid(agent) and agent is Node3D and st != null:
			var pos: Vector3 = (agent as Node3D).position
			st.saved_x = clampf(pos.x, ShelterLayoutConfig.WALKABLE_X_MIN, ShelterLayoutConfig.WALKABLE_X_MAX)
			st.saved_floor = maxi(NavGraph.get_exact_floor_index(NavGraph.snap_to_nearest_floor_y(pos.y)), 0)
			if "facing_x" in agent:
				st.saved_facing = agent.facing_x


# ---- Inventory & Consumables ----

func use_item_on_survivor(item_id: StringName, survivor_id: StringName) -> Dictionary:
	if run_state == null:
		return {"ok": false, "summary": "状态未初始化。"}
	if run_state.get_item_count(item_id) <= 0:
		return {"ok": false, "summary": "库存不足。"}
	var st: SurvivorSurvivalState = run_state.get_survivor_state(survivor_id)
	if st == null:
		return {"ok": false, "summary": "未找到目标幸存者。"}

	var res: Dictionary = st.apply_consumable(item_id)
	if res.get("ok", false):
		run_state.remove_item(item_id, 1)
		inventory_changed.emit()
		survival_stats_changed.emit(survivor_id)
		var agent: Node = get_survivor(survivor_id)
		if is_instance_valid(agent) and agent is Node3D:
			emit_toast((agent as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "%s%s" % [agent.display_name, res["summary"]], true)
	return res


func take_item_from_container(container_id: StringName, item_id: StringName, amount: int = 1) -> int:
	if run_state == null:
		return 0
	var taken: int = run_state.take_from_container(container_id, item_id, amount)
	if taken > 0:
		inventory_changed.emit()
		container_loot_changed.emit(container_id)
	return taken


func take_all_from_container(container_id: StringName) -> int:
	if run_state == null:
		return 0
	var taken: int = run_state.take_all_from_container(container_id)
	if taken > 0:
		inventory_changed.emit()
		container_loot_changed.emit(container_id)
	return taken


# ---- Build Placement Mode ----

func start_placement_mode(recipe_id: StringName) -> void:
	if is_night_scavenge_active():
		return
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	if recipe.is_empty() or recipe.get("result_type", &"") != &"facility":
		return
	is_placement_mode = true
	active_placement_recipe_id = recipe_id
	placement_mode_started.emit(recipe_id, recipe["facility_type"])


func cancel_placement_mode() -> void:
	if not is_placement_mode:
		return
	is_placement_mode = false
	active_placement_recipe_id = &""
	placement_mode_ended.emit()


# ---- Survivors & Interactables Registry ----

func register_survivor(survivor: Node) -> void:
	var sid: StringName = survivor.survivor_id
	_survivors[sid] = survivor
	if not _survivor_order.has(sid):
		_survivor_order.append(sid)
	survivor_registered.emit(survivor)
	if selected_survivor_id == &"":
		select_survivor(sid)


func get_survivor(survivor_id: StringName) -> Node:
	return _survivors.get(survivor_id, null)


func get_selected_survivor() -> Node:
	return _survivors.get(selected_survivor_id, null)


func get_all_survivors() -> Array[Node]:
	var result: Array[Node] = []
	for sid in _survivor_order:
		var s: Node = _survivors.get(sid, null)
		if is_instance_valid(s):
			result.append(s)
	return result


func select_survivor(survivor_id: StringName) -> void:
	if not _survivors.has(survivor_id):
		return
	if run_state != null and run_state.is_survivor_away_helping(survivor_id):
		return
	if selected_survivor_id == survivor_id:
		return
	selected_survivor_id = survivor_id
	clear_focus_requested.emit()
	for sid in _survivor_order:
		var s: Node = _survivors.get(sid, null)
		if is_instance_valid(s) and s.has_method("set_selected"):
			s.set_selected(sid == selected_survivor_id)
	selected_survivor_changed.emit(selected_survivor_id)


func select_survivor_by_index(idx: int) -> void:
	if idx >= 0 and idx < _survivor_order.size():
		select_survivor(_survivor_order[idx])


func cycle_selected_survivor() -> void:
	if _survivor_order.is_empty():
		return
	var current_idx: int = _survivor_order.find(selected_survivor_id)
	for step in range(1, _survivor_order.size() + 1):
		var cand: StringName = _survivor_order[(current_idx + step) % _survivor_order.size()]
		if run_state == null or not run_state.is_survivor_away_helping(cand):
			select_survivor(cand)
			return


func request_focus_survivor(survivor_id: StringName = &"") -> void:
	var target_id: StringName = survivor_id if survivor_id != &"" else selected_survivor_id
	if _survivors.has(target_id):
		focus_survivor_requested.emit(target_id)


func request_clear_focus() -> void:
	clear_focus_requested.emit()


func register_interactable(interactable: Node) -> void:
	var iid: StringName = interactable.interactable_id
	_interactables[iid] = interactable
	interactable_registered.emit(interactable)


func unregister_interactable(interactable_id: StringName) -> void:
	if _interactables.erase(interactable_id):
		interactable_removed.emit(interactable_id)


func get_interactable(interactable_id: StringName) -> Node:
	return _interactables.get(interactable_id, null)


func get_all_interactables() -> Array[Node]:
	var result: Array[Node] = []
	for iid in _interactables.keys():
		var item: Node = _interactables[iid]
		if is_instance_valid(item):
			result.append(item)
	return result


func set_charcoal_enabled(enabled: bool) -> void:
	if charcoal_enabled == enabled:
		return
	charcoal_enabled = enabled
	charcoal_toggled.emit(charcoal_enabled)


func toggle_charcoal() -> void:
	set_charcoal_enabled(not charcoal_enabled)


func set_nav_debug_enabled(enabled: bool) -> void:
	if nav_debug_enabled == enabled:
		return
	nav_debug_enabled = enabled
	nav_debug_toggled.emit(nav_debug_enabled)


func toggle_nav_debug() -> void:
	set_nav_debug_enabled(not nav_debug_enabled)


func emit_toast(world_pos: Vector3, text: String, accent: bool = false) -> void:
	world_toast_requested.emit(world_pos, text, accent)
