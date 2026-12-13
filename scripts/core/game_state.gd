class_name GameSession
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
signal survivor_removed
signal survivor_state_changed(survivor_id: StringName, state_label: String, is_busy: bool)
signal survival_stats_changed(survivor_id: StringName)

signal interactable_registered(interactable: Node)
signal interactable_removed(interactable_id: StringName)
signal interactable_state_changed(interactable_id: StringName)

signal focus_survivor_requested(survivor_id: StringName)
signal clear_focus_requested()
signal world_toast_requested(world_pos: Vector3, text: String, accent: bool)
signal speech_requested(actor: Node3D, text: String, kind: StringName)
signal charcoal_toggled(enabled: bool)
signal nav_debug_toggled(enabled: bool)
signal floor_click_feedback(world_pos: Vector3, is_run: bool)

## Signals (Inventory, Clock, Modals, Placement, Overnight, Save/Reload)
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

## Signals (Night Scavenging Loop, Backpack, Fog, Doors, Evacuation)
signal game_mode_changed(mode: int, location_id: StringName)
signal backpack_changed()
signal night_time_updated(night_num: int, night_minutes: float, time_scale: float, modal_paused: bool)
signal night_evacuation_triggered(forced_by_dawn: bool)
signal letter_panel_requested(letter_id: StringName)
signal letter_resolved
signal night_loot_panel_requested(container_id: StringName, title: String)
signal backpack_panel_requested()
signal door_unlocked(door_id: StringName)
signal door_state_changed(door_id: StringName, is_open: bool)
signal peek_state_changed(door_id: StringName, room_id: String, active: bool)
signal room_visibility_changed()

## Signals (Stealth Noise, Combat Mode, Weapons, Night NPCs, Scavenger Death)
signal noise_emitted(world_pos: Vector3, radius: float, source_kind: StringName, source_id: StringName, intensity: float)
signal night_action_mode_changed(mode: int)
signal equipped_weapon_changed(weapon_id: StringName)
signal npc_registered(npc: Node)
signal npc_removed(npc_id: StringName)
signal npc_downed(npc_id: StringName, loot_container_id: StringName, label: String, floor_idx: int, world_pos: Vector3)
signal night_scavenger_died(survivor_id: StringName)
signal player_loot_activity_spotted_check(world_pos: Vector3, floor_idx: int)

## Signals (Climate, Visitors, Barter, Radio, Breaches, 3rd Survivor, Campaign Closure)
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

# Services live with this session and always read its current RunState.
# They retain neither scene nodes nor a previous save after a reload.
var facilities := FacilitySystem.new(self)
var survival := SurvivalSystem.new(self)
var infection := InfectionSystem.new(self)
var visitors := VisitorEvents.new(self)
var _expedition_inventory := ExpeditionInventory.new(self)
var _overnight := OvernightSettlement.new(self)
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

## Night stealth / combat session state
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

## Active world floor layout metadata (updated when switching between the shelter and night locations)
var active_floor_levels: Array[float] = ShelterLayoutConfig.FLOOR_LEVELS.duplicate()
var active_floor_x_bounds: Array[Vector2] = ShelterLayoutConfig.get_floor_x_bounds()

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
		_reset_night_session()


func _reset_night_session() -> void:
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
	active_floor_levels = ShelterLayoutConfig.FLOOR_LEVELS.duplicate()
	active_floor_x_bounds = ShelterLayoutConfig.get_floor_x_bounds()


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


## Fresh day 1 reset for standard and short campaigns.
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
		var previous: String = st.journal.back() if not st.journal.is_empty() else ""
		st.record_stat(stat_key, delta, run_state.day)
		if not st.journal.is_empty() and st.journal.back() != previous:
			survival_stats_changed.emit(survivor_id)


func is_turning_drill() -> bool:
	return run_state != null and run_state.outbreak != null and run_state.outbreak.drill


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


func campaign_minutes() -> float:
	return BiteClock.at(run_state.day, night_minutes if is_night_scavenge_active() else run_state.day_minutes)


## A room-by-room search takes nearly a minute of real time. Keep movement,
## impacts and orders at normal speed without skipping the whole afternoon.
func daytime_rate() -> float:
	if run_state and run_state.outbreak and run_state.outbreak.active:
		return 1.5
	return ShelterConstants.GAME_MINUTES_PER_REAL_SEC


## Advances the daytime clock, survivors' survival needs, heaters, rainwater collectors,
## front-door visitors, and away-helping missions deterministically.
## Driven by GameFlow and directly by headless tests.
func advance_daytime_clock(real_delta: float) -> void:
	if is_night_scavenge_active():
		return
	if run_state == null or not is_clock_running():
		return
	var rate := daytime_rate()
	var game_mins := real_delta * rate * time_scale
	if game_mins <= 0.0:
		return
	var prev_mins: float = run_state.day_minutes
	run_state.day_minutes = minf(run_state.day_minutes + game_mins, ShelterConstants.DAY_END_MINUTES)
	var actual_hours: float = (run_state.day_minutes - prev_mins) / 60.0

	if actual_hours > 0.0:
		if run_state.outbreak:
			run_state.outbreak.street.tick(actual_hours * 60.0 / rate)
		facilities.advance_daytime(actual_hours)
		survival.advance_daytime(actual_hours)
		visitors.advance_daytime()
		infection.advance(BiteClock.at(run_state.day, prev_mins))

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
	var before := campaign_minutes()
	night_minutes = minf(night_minutes + game_mins, ShelterConstants.NIGHT_END_MINUTES)
	infection.advance(before)
	if infection.due(night_scavenger_id, campaign_minutes()):
		_finish_scavenger_death()
		return
	emit_time_update()

	if night_minutes >= ShelterConstants.NIGHT_END_MINUTES and not _night_dawn_emitted:
		_night_dawn_emitted = true
		night_evacuation_triggered.emit(true)


func request_end_day(forced_by_clock: bool = false) -> void:
	if is_overnight_active or is_night_scavenge_active():
		return
	if not forced_by_clock and run_state and run_state.outbreak and run_state.outbreak.active:
		var actor := get_selected_survivor() as Node3D
		var pos := actor.position if actor else get_front_door_position()
		emit_toast(pos + Vector3.UP * 2, "附近还有感染者，暂时不能提前过夜。", true)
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

## Only durable session data belongs in a checkpoint. The exploration area
## contributes positions and explored rooms, never scene or path references.
func capture_night_session() -> Dictionary:
	return {
		"location": String(active_location_id), "scavenger": String(night_scavenger_id),
		"minutes": night_minutes, "assignments": night_assignments.duplicate(),
		"capacity": night_backpack.capacity, "slots": night_backpack.get_slots_copy(),
		"brought_in": night_brought_in_items.duplicate(),
		"action_mode": night_action_mode, "equipped": String(selected_weapon_id),
		"harmed": night_harmed_innocents, "innocents": night_killed_innocents,
		"hostiles": night_killed_hostiles,
	}


func resume_night_session(snapshot: Dictionary) -> bool:
	if snapshot.is_empty() or not snapshot.get("slots") is Array or not snapshot.get("assignments") is Dictionary:
		return false
	var location := StringName(str(snapshot.get("location", "")))
	var scavenger := StringName(str(snapshot.get("scavenger", "")))
	if not ScavengeLocationDatabase.LOCATION_ORDER.has(location) or not run_state.get_alive_survivor_ids().has(scavenger):
		return false
	var pack := BackpackInventory.from_saved_slots(int(snapshot.get("capacity", 0)), snapshot.slots)
	if not pack:
		return false
	var assignments := {}
	for id in snapshot.assignments:
		assignments[StringName(id)] = StringName(snapshot.assignments[id])
	begin_night_scavenge_session(scavenger, location, assignments, pack, snapshot)
	return true


## Begins a Night Scavenging session after the player has chosen scavenger, location, and packed items.
## Packed items have already been deducted from RunState.inventory into `packed_backpack`.
func begin_night_scavenge_session(
	scavenger_id: StringName,
	location_id: StringName,
	assignments: Dictionary,
	packed_backpack: BackpackInventory,
	resume: Dictionary = {}
) -> void:
	if run_state == null:
		return
	# Also support direct session callers with no attached world.
	sync_survivor_positions_to_run_state()

	# Snapshot packed items so morning summary accurately distinguishes newly looted items
	night_brought_in_items = ItemDatabase.clean_counts(resume.brought_in) if resume.has("brought_in") else packed_backpack.to_item_counts()
	night_backpack = packed_backpack
	night_scavenger_id = scavenger_id
	active_location_id = location_id
	night_assignments = assignments.duplicate(true)
	night_minutes = clampf(float(resume.get("minutes", ShelterConstants.NIGHT_START_MINUTES)),
		ShelterConstants.NIGHT_START_MINUTES, ShelterConstants.NIGHT_END_MINUTES)
	night_action_mode = NightActionMode.COMBAT if resume.get("action_mode") == NightActionMode.COMBAT else NightActionMode.SCAVENGE
	night_harmed_innocents = int(resume.get("harmed", 0))
	night_killed_innocents = int(resume.get("innocents", 0))
	night_killed_hostiles = int(resume.get("hostiles", 0))
	_scavenger_death_emitted = false
	_night_dawn_emitted = false
	var equipped := StringName(resume.get("equipped", ""))
	selected_weapon_id = equipped if get_available_night_weapons().has(equipped) else get_best_available_night_weapon()

	# Ensure persistent location entry is initialized in RunState
	run_state.get_or_init_location_state(location_id)
	# Even an empty registry can hold the end-of-day pause or a placement.
	reset_scene_registries(false)
	game_mode = GameMode.NIGHT_SCAVENGE
	time_scale = 1.0
	game_mode_changed.emit(game_mode, active_location_id)
	night_action_mode_changed.emit(night_action_mode)
	equipped_weapon_changed.emit(selected_weapon_id)
	backpack_changed.emit()
	emit_time_update()


# ---- Stealth Noise, Combat Mode, Weapons & NPC Registry ----

func noise_enabled() -> bool:
	return is_night_scavenge_active() or (run_state != null and run_state.outbreak != null)


func emit_noise(world_pos: Vector3, radius: float, source_kind: StringName, source_id: StringName = &"", intensity: float = 1.0) -> void:
	if radius <= 0.05 or not noise_enabled():
		return
	if not is_night_scavenge_active() and source_kind in [&"player", &"lure"]:
		run_state.outbreak.street.add(radius, intensity)
	noise_emitted.emit(world_pos, radius, source_kind, source_id, intensity)


func is_combat_mode() -> bool:
	return is_night_scavenge_active() and night_action_mode == NightActionMode.COMBAT


func set_night_action_mode(mode: NightActionMode) -> void:
	if not is_night_scavenge_active():
		return
	if night_action_mode == mode:
		return
	night_action_mode = mode
	_expedition_inventory.sync_equipment()
	night_action_mode_changed.emit(night_action_mode)


func toggle_night_action_mode() -> void:
	if not is_night_scavenge_active():
		return
	var next_mode: NightActionMode = NightActionMode.COMBAT if night_action_mode == NightActionMode.SCAVENGE else NightActionMode.SCAVENGE
	set_night_action_mode(next_mode)


func get_available_night_weapons() -> Array[StringName]:
	return _expedition_inventory.get_available_night_weapons()


func get_best_available_night_weapon() -> StringName:
	return _expedition_inventory.get_best_available_night_weapon()


func get_equipped_weapon_id() -> StringName:
	return _expedition_inventory.get_equipped_weapon_id()


func get_equipped_weapon_stats() -> Dictionary:
	return _expedition_inventory.get_equipped_weapon_stats()


func set_equipped_weapon(weapon_id: StringName) -> void:
	_expedition_inventory.set_equipped_weapon(weapon_id)


func cycle_equipped_weapon() -> StringName:
	return _expedition_inventory.cycle_equipped_weapon()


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


func apply_damage_to_night_scavenger(dmg: float, attacker_name: String = "敌人", is_bite := false) -> bool:
	if not is_night_scavenge_active() or run_state == null or night_scavenger_id == &"":
		return false
	var st: SurvivorSurvivalState = run_state.get_survivor_state(night_scavenger_id)
	if st == null or not st.is_alive:
		return true
	var died: bool = st.apply_combat_damage(dmg)
	if is_bite and dmg > 0 and not died:
		infection.bite(night_scavenger_id)
	AudioManager.play_sfx(&"player_hurt", -0.5, 0.05, 0.12)
	survival_stats_changed.emit(night_scavenger_id)
	var scav: Node = get_survivor(night_scavenger_id)
	if is_instance_valid(scav) and scav is Node3D:
		if died:
			emit_toast((scav as Node3D).global_position + Vector3(0.0, 2.05, 0.0), "重伤倒下！%s阵亡……" % ShelterLayoutConfig.get_survivor_display_name(night_scavenger_id), true)
		else:
			emit_toast((scav as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "遭%s重击 -%d 生命（当前 %d%%）" % [attacker_name, int(round(dmg)), int(round(st.get_combat_hp()))], true)
	if died:
		_finish_scavenger_death(attacker_name, is_bite)
	return died


func _finish_scavenger_death(attacker_name := "", fatal_bite := false) -> void:
	if _scavenger_death_emitted or not is_night_scavenge_active():
		return
	_scavenger_death_emitted = true
	if not infection.turn(night_scavenger_id, active_location_id, fatal_bite):
		var st := run_state.get_survivor_state(night_scavenger_id)
		var loc_cfg: Dictionary = ScavengeLocationDatabase.get_location(active_location_id)
		st.death_note = "第 %d 晚在「%s」与%s冲突时不幸身亡。" % [run_state.day, loc_cfg.get("name", String(active_location_id)), attacker_name]
	night_scavenger_died.emit(night_scavenger_id)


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


func transfer_container_to_backpack(container_id: StringName, item_id: StringName, amount: int = 1) -> int:
	return _expedition_inventory.transfer_container_to_backpack(container_id, item_id, amount)


func transfer_all_container_to_backpack(container_id: StringName) -> int:
	return _expedition_inventory.transfer_all_container_to_backpack(container_id)


func transfer_backpack_to_container(container_id: StringName, item_id: StringName, amount: int = 1) -> int:
	return _expedition_inventory.transfer_backpack_to_container(container_id, item_id, amount)


func transfer_backpack_slot_to_container(container_id: StringName, slot_idx: int, amount: int = 1) -> int:
	return _expedition_inventory.transfer_backpack_slot_to_container(container_id, slot_idx, amount)


# ---- Climate Facilities, Radio, Front-Door Visitors, Barter & Away-Help ----

func add_heater_fuel(slot_id: StringName, fuel_units: float, item_cost: Dictionary) -> bool:
	return facilities.add_heater_fuel(slot_id, fuel_units, item_cost)


func install_rainwater_filter(slot_id: StringName) -> bool:
	return facilities.install_rainwater_filter(slot_id)


func collect_rainwater(slot_id: StringName) -> int:
	return facilities.collect_rainwater(slot_id)


func listen_to_radio(survivor_id: StringName = &"") -> Dictionary:
	return facilities.listen_to_radio(survivor_id)


func get_front_door_position() -> Vector3:
	var door := get_interactable(ShelterLayoutConfig.FRONT_DOOR_ID) as Node3D
	if is_instance_valid(door) and door.is_inside_tree():
		return door.global_position
	return Vector3(ShelterLayoutConfig.FRONT_DOOR_X, 0.0, ShelterLayoutConfig.FRONT_DOOR_Z)


func force_trigger_daily_visitor(override_event_id: String = "") -> bool:
	return visitors.force_trigger_daily_visitor(override_event_id)


func has_active_front_door_visitor() -> bool:
	return visitors.has_active_front_door_visitor()


func get_active_visitor_display_name() -> String:
	return visitors.get_active_visitor_display_name()


func answer_front_door(survivor_id: StringName) -> String:
	return visitors.answer_front_door(survivor_id)


func dismiss_trader() -> void:
	visitors.dismiss_trader()


func get_active_trade_negotiation_bonus(negotiator_id: StringName = &"") -> float:
	return visitors.get_active_trade_negotiation_bonus(negotiator_id)


func execute_barter_trade(
	player_offer: Dictionary,
	trader_offer: Dictionary,
	negotiator_id: StringName = &""
) -> Dictionary:
	return visitors.execute_barter_trade(player_offer, trader_offer, negotiator_id)


func resolve_visitor_event(
	accept: bool,
	actor_id: StringName = &"",
	chosen_helper_id: StringName = &""
) -> Dictionary:
	return visitors.resolve_visitor_event(accept, actor_id, chosen_helper_id)


func complete_away_helper_return(silent: bool = false) -> String:
	return visitors.complete_away_helper_return(silent)


func enter_endless_mode(auto_save: bool = true, save_path: String = SaveManager.DEFAULT_SAVE_PATH) -> void:
	if run_state == null:
		return
	run_state.endless_mode = true
	run_state.campaign_outcome = ""
	if auto_save:
		if SaveManager.save_run(run_state, save_path):
			save_state_changed.emit(true)


func resolve_night_home_defense(assignments: Dictionary, exclude_scavenger_id: StringName = &"") -> String:
	return HomeDefense.resolve(self, assignments, exclude_scavenger_id)


func settle_night_scavenge_and_advance_day(
	forced_late_return: bool,
	auto_save: bool = true,
	save_path: String = SaveManager.DEFAULT_SAVE_PATH,
	patients: Array[StringName] = []
) -> Array[String]:
	if run_state == null:
		return []

	return _start_dawn(_overnight.settle_return(forced_late_return, patients), true, auto_save, save_path)


func settle_night_scavenger_death_and_advance_day(
	dead_survivor_id: StringName,
	death_floor: int = 0,
	death_x: float = 0.0,
	auto_save: bool = true,
	save_path: String = SaveManager.DEFAULT_SAVE_PATH
) -> Array[String]:
	if run_state == null:
		return []

	var report := _overnight.settle_death(dead_survivor_id, death_floor, death_x)
	return _start_dawn(report, true, auto_save, save_path)


func settle_overnight_and_advance_day(
	assignments: Dictionary,
	auto_save: bool = true,
	save_path: String = SaveManager.DEFAULT_SAVE_PATH,
	include_raid_check: bool = false
) -> Array[String]:
	if run_state == null:
		return []

	return _start_dawn(_overnight.settle_at_home(assignments, include_raid_check), false, auto_save, save_path)


func _start_dawn(report: Array[String], from_exploration: bool, auto_save: bool, save_path: String) -> Array[String]:
	_day_end_emitted_for_day = -1
	_evaluate_campaign_outcome_after_advance()
	if from_exploration:
		_reset_night_session()
		is_overnight_active = true
		inventory_changed.emit()
	else:
		emit_temperature_update()
		visitor_state_changed.emit(run_state.visitor_state)
	if auto_save and SaveManager.save_run(run_state, save_path):
		save_state_changed.emit(true)
	return report


func _evaluate_campaign_outcome_after_advance() -> void:
	if run_state == null:
		return
	if not run_state.has_any_alive_survivor():
		run_state.campaign_outcome = "defeat"
		campaign_ended.emit("defeat")
	elif run_state.is_victory_reached():
		run_state.campaign_outcome = "victory"
		campaign_ended.emit("victory")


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
	if item_id == &"blocker":
		return infection.treat(survivor_id)
	return survival.use_item_on_survivor(item_id, survivor_id)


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


func unregister_survivor(id: StringName) -> void:
	if not _survivors.erase(id):
		return
	_survivor_order.erase(id)
	if selected_survivor_id == id:
		selected_survivor_id = &""
		clear_focus_requested.emit()
		for other in _survivor_order:
			if not run_state.is_survivor_away_helping(other):
				select_survivor(other)
				break
	survivor_removed.emit()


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
