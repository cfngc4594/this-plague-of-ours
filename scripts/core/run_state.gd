class_name RunState
extends RefCounted

## Pure-data, JSON-serializable runtime snapshot of an entire shelter & night-scavenging run.
## Completely decoupled from Godot 3D scene nodes so Day <-> Night transitions and
## save/load seamlessly rebuild any building from this single source of truth.

const SAVE_VERSION: int = 4

var outbreak: OutbreakState:
	set(value):
		outbreak = value
		locations.extra_loot = OutbreakSites.SUPPLIES if value else {}
var version: int = SAVE_VERSION
var day: int = 1
var day_minutes: float = ShelterConstants.DAY_START_MINUTES

var inventory: Dictionary = {} # String(item_id) -> int
var survivors: Dictionary = {} # String(survivor_id) -> SurvivorSurvivalState
var survivor_roster: Array[String] = [] # Ordered roster of joined survivor IDs (2 initially, up to 3+)

## Persistent daytime shelter world state
var cleared_rubble_ids: Array[String] = []
var searched_containers: Array[String] = []
var container_loot: Dictionary = {} # String(container_id) -> Dictionary(String(item_id) -> int)
var door_states: Dictionary = {} # String(door_id) -> bool(is_open)
var built_facilities: Dictionary = {} # String(slot_id) -> String(facility_type)
var last_morning_report: Array[String] = []
## Optional snapshot of the expedition still in progress on this day.
## Home positions stay on the survivors, even while someone is away.
var night_resume: Dictionary = {}

## Phase 4: Climate, mid/late facilities, breaches, visitors, market & campaign closure
var ceasefire_target_day: int = ShelterConstants.DEFAULT_CEASEFIRE_DAYS
var endless_mode: bool = false
var campaign_outcome: String = "" # "" | "victory" | "defeat"
var cold_wave_start_day: int = 5
var cold_wave_end_day: int = 9
var weather_temp_override: float = -999.0

var facility_states: Dictionary = {} # String(slot_id) -> Dictionary (heater fuel / rainwater progress)
var patched_breaches: Array[String] = []
var radio_listened_day: int = 0
var last_radio_broadcast: Dictionary = {}

var market_event_id: String = "normal"
var visitor_state: Dictionary = {}
var completed_event_ids: Array[String] = []
var pending_gifts: Array[Dictionary] = [] # [{"deliver_day", "source_event_id", "helped_by", "source_title", "message", "items"}]
var away_helper: Dictionary = {} # {"survivor_id", "return_minutes", "reward", "event_title"}

## Persistent night scavenging location snapshots:
## String(location_id) -> {
##   "visited": bool,
##   "letter": Dictionary, # choice, day and receipt, empty on old saves
##   "cleared_rubble_ids": Array[String],
##   "searched_containers": Array[String],
##   "unlocked_doors": Array[String],
##   "unlocked_containers": Array[String],
##   "door_states": Dictionary(String(door_id) -> bool),
##   "container_loot": Dictionary(String(container_id) -> Dictionary(String(item_id) -> int)),
##   "npcs": Dictionary(String(npc_id) -> {"alive": bool, "hp": float, "downed_floor": int, "downed_x": float, "loot_bundle_id": String}),
##   "dynamic_loot_bundles": Dictionary(String(container_id) -> {"label": String, "floor": int, "x": float, "z": float}),
## }
var locations := LocationProgress.new()
var visited_locations: Dictionary:
	get:
		return locations.snapshots
	set(value):
		locations.snapshots = value


static func create_new_run(target_days: int = ShelterConstants.DEFAULT_CEASEFIRE_DAYS, with_outbreak := false) -> RunState:
	var rs := RunState.new()
	if with_outbreak:
		rs.outbreak = OutbreakState.new()
	rs.day = 1
	rs.day_minutes = ShelterConstants.DAY_START_MINUTES
	rs.ceasefire_target_day = maxi(target_days, 2)
	rs.endless_mode = false
	rs.campaign_outcome = ""
	var cw: Vector2i = WeatherSystem.get_default_cold_wave_window(rs.ceasefire_target_day)
	rs.cold_wave_start_day = cw.x
	rs.cold_wave_end_day = cw.y
	rs.weather_temp_override = -999.0

	# Starter supplies
	rs.inventory = ShelterLayoutConfig.get_initial_inventory().duplicate(true)
	if with_outbreak:
		rs.add_item(&"blocker", 1)

	# Initial survivors
	rs.survivor_roster.clear()
	for cfg in ShelterLayoutConfig.get_survivor_configs():
		var st := SurvivorSurvivalState.new()
		st.init_from_config(cfg, 1)
		rs.survivors[st.survivor_id] = st
		rs.survivor_roster.append(st.survivor_id)

	# Initial doors
	for p in ShelterLayoutConfig.get_partition_walls():
		if p.get("has_door", false):
			rs.door_states[String(p["door_id"])] = bool(p.get("starts_open", false))

	# Initial loot inside rubble piles and cabinets
	for item in ShelterLayoutConfig.get_prop_interactables():
		var cid: String = String(item["id"])
		rs.container_loot[cid] = ItemDatabase.clean_counts(item.get("loot", {}))

	rs.prepare_for_new_day()
	rs.last_morning_report = [
		"北岭县，机修厂家属院三号楼。北桥断了，先清出能睡觉的地方，备足 %d 天的吃食和柴火。" % rs.ceasefire_target_day,
	]
	if rs.outbreak:
		rs.last_morning_report.append("白天也会有感染者搜楼。点左侧单元门加固，听见脚步就去暗处躲藏。")
	return rs


## Refreshes daily market fluctuation and front-door visitor schedule for the current `day`.
func prepare_for_new_day() -> void:
	if outbreak:
		outbreak.active = false
		outbreak.entry_busy = false
		outbreak.street = StreetNoise.new()
		outbreak.home.clear()
	night_resume.clear()
	var cold_now: bool = is_cold_wave_day()
	var cold_soon: bool = is_cold_wave_day(day + 1)
	market_event_id = WeatherSystem.pick_market_event_for_day(day, cold_now, cold_soon)
	visitor_state = DayEventDatabase.build_daily_visitor_state(self)
	if radio_listened_day != day:
		last_radio_broadcast = {}


# ---- Inventory Helpers ----

func get_item_count(item_id: StringName) -> int:
	return int(inventory.get(String(item_id), 0))


func get_total_item_count() -> int:
	var total: int = 0
	for k in inventory.keys():
		total += int(inventory[k])
	return total


func has_tool(tool_id: StringName) -> bool:
	return get_item_count(tool_id) > 0


func get_backpack_capacity(survivor_id: StringName) -> int:
	var profile := ShelterLayoutConfig.get_survivor_config(survivor_id)
	var slots := int(profile.get("backpack_slots", ShelterConstants.DEFAULT_BACKPACK_SLOTS))
	return slots + (2 if has_tool(&"satchel") else 0)


func has_items(cost: Dictionary) -> bool:
	for k in cost.keys():
		var need: int = int(cost[k])
		if get_item_count(StringName(k)) < need:
			return false
	return true


func add_item(item_id: StringName, amount: int) -> void:
	if amount <= 0:
		return
	var key: String = String(item_id)
	inventory[key] = int(inventory.get(key, 0)) + amount


func remove_item(item_id: StringName, amount: int) -> bool:
	if amount <= 0:
		return true
	var key: String = String(item_id)
	var cur: int = int(inventory.get(key, 0))
	if cur < amount:
		return false
	var next_val: int = cur - amount
	if next_val <= 0:
		inventory.erase(key)
	else:
		inventory[key] = next_val
	return true


func consume_items(cost: Dictionary) -> bool:
	if not has_items(cost):
		return false
	for k in cost.keys():
		remove_item(StringName(k), int(cost[k]))
	return true


func refund_items(cost: Dictionary) -> void:
	for k in cost.keys():
		add_item(StringName(k), int(cost[k]))


# ---- Daytime Shelter Container Loot Helpers (Phase 2 API preserved) ----

func get_container_loot(container_id: StringName) -> Dictionary:
	return container_loot.get(String(container_id), {})


func has_container_loot(container_id: StringName) -> bool:
	var d: Dictionary = get_container_loot(container_id)
	for k in d.keys():
		if int(d[k]) > 0:
			return true
	return false


func take_from_container(container_id: StringName, item_id: StringName, amount: int = 1) -> int:
	var cid: String = String(container_id)
	if not container_loot.has(cid):
		return 0
	var d: Dictionary = container_loot[cid]
	var ikey: String = String(item_id)
	var avail: int = int(d.get(ikey, 0))
	var taken: int = mini(avail, maxi(amount, 0))
	if taken <= 0:
		return 0
	if avail - taken <= 0:
		d.erase(ikey)
	else:
		d[ikey] = avail - taken
	add_item(item_id, taken)
	if d.is_empty():
		container_loot.erase(cid)
	return taken


func take_all_from_container(container_id: StringName) -> int:
	var cid: String = String(container_id)
	if not container_loot.has(cid):
		return 0
	var d: Dictionary = container_loot[cid]
	var total_taken: int = 0
	for ikey in d.keys():
		var amt: int = int(d[ikey])
		if amt > 0:
			add_item(StringName(ikey), amt)
			total_taken += amt
	container_loot.erase(cid)
	return total_taken


# ---- Night Location Persistence Helpers ----

func get_or_init_location_state(location_id: StringName) -> Dictionary:
	return locations.get_or_init_location_state(location_id)


func get_location_npc_state(location_id: StringName, npc_id: StringName) -> Dictionary:
	return locations.get_location_npc_state(location_id, npc_id)


func set_location_npc_hp(location_id: StringName, npc_id: StringName, hp: float) -> void:
	locations.set_location_npc_hp(location_id, npc_id, hp)


func mark_location_npc_downed(
	location_id: StringName,
	npc_id: StringName,
	npc_name: String,
	floor_idx: int,
	world_x: float,
	loot: Dictionary
) -> StringName:
	return locations.mark_location_npc_downed(location_id, npc_id, npc_name, floor_idx, world_x, loot)


func register_dynamic_loot_bundle(
	location_id: StringName,
	container_id: StringName,
	label: String,
	floor_idx: int,
	world_x: float,
	world_z: float,
	loot: Dictionary
) -> void:
	locations.register_dynamic_loot_bundle(location_id, container_id, label, floor_idx, world_x, world_z, loot)


func get_dynamic_loot_bundles(location_id: StringName) -> Dictionary:
	return locations.get_dynamic_loot_bundles(location_id)


func get_location_summary(location_id: StringName) -> Dictionary:
	var summary := locations.get_location_summary(location_id)
	if outbreak and not summary.is_empty():
		var data: Dictionary = visited_locations.get(String(location_id), {})
		summary["infected"] = OutbreakSites.scout(location_id, data.get("npcs", {}), summary.alive_npcs, outbreak.turned)
	return summary


func cleanup_empty_dynamic_bundle(location_id: StringName, container_id: StringName) -> void:
	if location_id == &"" or not visited_locations.has(String(location_id)):
		return
	var loc: Dictionary = visited_locations[String(location_id)]
	if not has_world_container_loot(container_id, location_id):
		var dyn: Dictionary = loc.get("dynamic_loot_bundles", {})
		dyn.erase(String(container_id))


func has_visited_location(location_id: StringName) -> bool:
	return visited_locations.has(String(location_id))


# ---- Unified World Context Helpers (Day Shelter when location_id == &"", Night Location otherwise) ----

func _get_world_loot_dict(location_id: StringName) -> Dictionary:
	if location_id == &"":
		return container_loot
	var loc: Dictionary = get_or_init_location_state(location_id)
	return loc["container_loot"]


func get_world_container_loot(container_id: StringName, location_id: StringName = &"") -> Dictionary:
	var loot_dict: Dictionary = _get_world_loot_dict(location_id)
	return loot_dict.get(String(container_id), {})


func has_world_container_loot(container_id: StringName, location_id: StringName = &"") -> bool:
	var d: Dictionary = get_world_container_loot(container_id, location_id)
	for k in d.keys():
		if int(d[k]) > 0:
			return true
	return false


## Removes up to `amount` of `item_id` from a world container WITHOUT auto-adding to shelter warehouse
## (used by night backpack looting). Returns actual quantity removed.
func remove_from_world_container(container_id: StringName, item_id: StringName, amount: int = 1, location_id: StringName = &"") -> int:
	var loot_dict: Dictionary = _get_world_loot_dict(location_id)
	var cid: String = String(container_id)
	if not loot_dict.has(cid):
		return 0
	var d: Dictionary = loot_dict[cid]
	var ikey: String = String(item_id)
	var avail: int = int(d.get(ikey, 0))
	var taken: int = mini(avail, maxi(amount, 0))
	if taken <= 0:
		return 0
	if avail - taken <= 0:
		d.erase(ikey)
	else:
		d[ikey] = avail - taken
	if d.is_empty():
		loot_dict.erase(cid)
	return taken


## Places `amount` of `item_id` into a world container (e.g. dropping backpack items back into a cabinet!).
func put_into_world_container(container_id: StringName, item_id: StringName, amount: int = 1, location_id: StringName = &"") -> void:
	if amount <= 0:
		return
	var loot_dict: Dictionary = _get_world_loot_dict(location_id)
	var cid: String = String(container_id)
	if not loot_dict.has(cid):
		loot_dict[cid] = {}
	var d: Dictionary = loot_dict[cid]
	var ikey: String = String(item_id)
	d[ikey] = int(d.get(ikey, 0)) + amount


func is_world_rubble_cleared(rubble_id: StringName, location_id: StringName = &"") -> bool:
	var key: String = String(rubble_id)
	if location_id == &"":
		return cleared_rubble_ids.has(key)
	var loc: Dictionary = get_or_init_location_state(location_id)
	return (loc["cleared_rubble_ids"] as Array).has(key)


func mark_world_rubble_cleared(rubble_id: StringName, location_id: StringName = &"") -> void:
	var key: String = String(rubble_id)
	if location_id == &"":
		mark_rubble_cleared(rubble_id)
		return
	var loc: Dictionary = get_or_init_location_state(location_id)
	var arr: Array = loc["cleared_rubble_ids"]
	if not arr.has(key):
		arr.append(key)


func is_world_container_searched(container_id: StringName, location_id: StringName = &"") -> bool:
	var key: String = String(container_id)
	if location_id == &"":
		return searched_containers.has(key)
	var loc: Dictionary = get_or_init_location_state(location_id)
	return (loc["searched_containers"] as Array).has(key)


func mark_world_container_searched(container_id: StringName, location_id: StringName = &"") -> void:
	var key: String = String(container_id)
	if location_id == &"":
		mark_container_searched(container_id)
		return
	var loc: Dictionary = get_or_init_location_state(location_id)
	var arr: Array = loc["searched_containers"]
	if not arr.has(key):
		arr.append(key)


func is_world_door_open(door_id: StringName, default_open: bool, location_id: StringName = &"") -> bool:
	var key: String = String(door_id)
	if location_id == &"":
		return bool(door_states.get(key, default_open))
	var loc: Dictionary = get_or_init_location_state(location_id)
	return bool((loc["door_states"] as Dictionary).get(key, default_open))


func set_world_door_open(door_id: StringName, is_open: bool, location_id: StringName = &"") -> void:
	var key: String = String(door_id)
	if location_id == &"":
		door_states[key] = is_open
		return
	var loc: Dictionary = get_or_init_location_state(location_id)
	(loc["door_states"] as Dictionary)[key] = is_open


func is_world_door_locked(door_id: StringName, starts_locked: bool, location_id: StringName = &"") -> bool:
	if not starts_locked:
		return false
	if location_id == &"":
		return false
	var loc: Dictionary = get_or_init_location_state(location_id)
	return not (loc["unlocked_doors"] as Array).has(String(door_id))


func mark_world_door_unlocked(door_id: StringName, location_id: StringName = &"") -> void:
	if location_id == &"":
		return
	var loc: Dictionary = get_or_init_location_state(location_id)
	var arr: Array = loc["unlocked_doors"]
	var key: String = String(door_id)
	if not arr.has(key):
		arr.append(key)


func is_world_container_locked(container_id: StringName, starts_locked: bool, location_id: StringName = &"") -> bool:
	if not starts_locked:
		return false
	if location_id == &"":
		return false
	var loc: Dictionary = get_or_init_location_state(location_id)
	return not (loc["unlocked_containers"] as Array).has(String(container_id))


func mark_world_container_unlocked(container_id: StringName, location_id: StringName = &"") -> void:
	if location_id == &"":
		return
	var loc: Dictionary = get_or_init_location_state(location_id)
	var arr: Array = loc["unlocked_containers"]
	var key: String = String(container_id)
	if not arr.has(key):
		arr.append(key)


# ---- Shelter Facilities & World Flags (Phase 2 API preserved) ----

func is_rubble_cleared(rubble_id: StringName) -> bool:
	return cleared_rubble_ids.has(String(rubble_id))


func mark_rubble_cleared(rubble_id: StringName) -> void:
	var key: String = String(rubble_id)
	if not cleared_rubble_ids.has(key):
		cleared_rubble_ids.append(key)


func is_container_searched(container_id: StringName) -> bool:
	return searched_containers.has(String(container_id))


func mark_container_searched(container_id: StringName) -> void:
	var key: String = String(container_id)
	if not searched_containers.has(key):
		searched_containers.append(key)


func count_facilities(facility_type: StringName) -> int:
	var target: String = String(facility_type)
	var n: int = 0
	for slot_id in built_facilities.keys():
		if String(built_facilities[slot_id]) == target:
			n += 1
	return n


func is_slot_occupied(slot_id: StringName) -> bool:
	return built_facilities.has(String(slot_id))


func set_slot_facility(slot_id: StringName, facility_type: StringName) -> void:
	var key: String = String(slot_id)
	built_facilities[key] = String(facility_type)
	if not facility_states.has(key):
		if facility_type == &"heater":
			facility_states[key] = {"fuel": 0.0}
		elif facility_type == &"rainwater_collector":
			facility_states[key] = {"has_filter": false, "progress": 0.0, "ready_water": 0}


func get_facility_state(slot_id: StringName) -> Dictionary:
	var key: String = String(slot_id)
	if not facility_states.has(key):
		var ftype: String = String(built_facilities.get(key, ""))
		if ftype == "heater":
			facility_states[key] = {"fuel": 0.0}
		elif ftype == "rainwater_collector":
			facility_states[key] = {"has_filter": false, "progress": 0.0, "ready_water": 0}
		else:
			facility_states[key] = {}
	return facility_states[key]


func set_facility_state(slot_id: StringName, state_dict: Dictionary) -> void:
	facility_states[String(slot_id)] = state_dict.duplicate(true)


# ---- Wall Breaches & Home Defense Rating ----

func is_breach_patched(breach_id: StringName) -> bool:
	return patched_breaches.has(String(breach_id))


func mark_breach_patched(breach_id: StringName) -> void:
	var key: String = String(breach_id)
	if not patched_breaches.has(key):
		patched_breaches.append(key)


func get_patched_breach_count() -> int:
	var total: int = 0
	for b in ShelterLayoutConfig.get_wall_breaches():
		if patched_breaches.has(String(b["id"])):
			total += 1
	return total


func get_unpatched_breach_count() -> int:
	var total_defined: int = ShelterLayoutConfig.get_wall_breaches().size()
	return maxi(total_defined - get_patched_breach_count(), 0)


## Returns a readable 0..100 defense rating reflecting sealed breaches and night guard presence.
func get_defense_score(has_guard: bool) -> int:
	if outbreak:
		return mini(100, entrance().remaining * 5 + get_patched_breach_count() * 12 + (36 if has_guard else 0))
	var base: int = 25
	base += get_patched_breach_count() * 22
	if has_guard:
		base += 31
	return clampi(base, 0, 100)


func entrance() -> DoorIntegrity:
	return DoorIntegrity.new(outbreak, &"", ShelterLayoutConfig.FRONT_DOOR_ID, DoorIntegrity.ENTRY)


# ---- Weather & Indoor Temperature ----

func is_cold_wave_day(check_day: int = -1) -> bool:
	var d: int = day if check_day < 0 else check_day
	return WeatherSystem.is_cold_wave_day(d, cold_wave_start_day, cold_wave_end_day, endless_mode)


func get_outside_temperature() -> float:
	if weather_temp_override > -900.0:
		return weather_temp_override
	return WeatherSystem.get_outside_temp_c(day, cold_wave_start_day, cold_wave_end_day, endless_mode)


func get_lit_heater_fuels() -> Array[float]:
	var fuels: Array[float] = []
	for slot_key in built_facilities.keys():
		if String(built_facilities[slot_key]) == "heater":
			var fs: Dictionary = get_facility_state(StringName(slot_key))
			var f: float = float(fs.get("fuel", 0.0))
			if f > 0.05:
				fuels.append(f)
	return fuels


func get_indoor_temperature() -> float:
	var base := WeatherSystem.compute_indoor_temp_c(
		get_outside_temperature(),
		get_unpatched_breach_count(),
		get_lit_heater_fuels()
	)
	return minf(24.0, base + get_curtain_warmth() + CountyErrands.district_heat(self))


func get_curtain_warmth() -> float:
	return 2.0 * mini(2, get_item_count(&"curtain"))


func get_heater_warmth_bonus() -> float:
	var no_heater: float = WeatherSystem.compute_indoor_temp_c(get_outside_temperature(), get_unpatched_breach_count(), [])
	return maxf(get_indoor_temperature() - minf(24.0, no_heater + get_curtain_warmth() + CountyErrands.district_heat(self)), 0.0)


# ---- Dynamic Survivor Roster & Campaign Progress ----

func get_roster_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	if survivor_roster.is_empty():
		for cfg in ShelterLayoutConfig.get_survivor_configs():
			var sid: String = String(cfg["id"])
			if survivors.has(sid):
				survivor_roster.append(sid)
		for k in survivors.keys():
			if not survivor_roster.has(String(k)):
				survivor_roster.append(String(k))
	for sid_str in survivor_roster:
		if survivors.has(sid_str):
			ids.append(StringName(sid_str))
	return ids


func has_survivor_in_roster(survivor_id: StringName) -> bool:
	return survivors.has(String(survivor_id))


func add_survivor_to_roster(survivor_id: StringName) -> SurvivorSurvivalState:
	var sid: String = String(survivor_id)
	if survivors.has(sid):
		return survivors[sid]
	var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(survivor_id)
	if cfg.is_empty():
		return null
	var st := SurvivorSurvivalState.new()
	st.init_from_config(cfg, day)
	survivors[sid] = st
	if not survivor_roster.has(sid):
		survivor_roster.append(sid)
	return st


func get_survivor_state(survivor_id: StringName) -> SurvivorSurvivalState:
	return survivors.get(String(survivor_id), null)


func is_survivor_away_helping(survivor_id: StringName) -> bool:
	if away_helper.is_empty():
		return false
	return String(away_helper.get("survivor_id", "")) == String(survivor_id)


func get_alive_survivor_ids() -> Array[StringName]:
	var alive: Array[StringName] = []
	for sid in get_roster_ids():
		var st: SurvivorSurvivalState = get_survivor_state(sid)
		if st != null and st.is_alive:
			alive.append(sid)
	return alive


func has_any_alive_survivor() -> bool:
	return not get_alive_survivor_ids().is_empty()


func is_victory_reached() -> bool:
	return not endless_mode and day > ceasefire_target_day and has_any_alive_survivor()


func get_run_summary_stats() -> Dictionary:
	var total_rubble: int = cleared_rubble_ids.size()
	var total_scavenges: int = 0
	var total_looted: int = 0
	var total_helped: int = 0
	var total_trades: int = 0
	var total_hostiles: int = 0
	var total_innocents_harmed: int = 0
	for sid in get_roster_ids():
		var st: SurvivorSurvivalState = get_survivor_state(sid)
		if st == null:
			continue
		total_scavenges += st.get_stat("night_scavenges")
		total_looted += st.get_stat("items_looted")
		total_helped += st.get_stat("neighbors_helped")
		total_trades += st.get_stat("trades_done")
		total_hostiles += st.get_stat("hostiles_downed")
		total_innocents_harmed += st.get_stat("innocents_harmed") + st.get_stat("innocents_killed")
	return {
		"days_survived": maxi(day - 1, 1) if campaign_outcome != "" else day,
		"alive_count": get_alive_survivor_ids().size(),
		"total_roster": get_roster_ids().size(),
		"facilities_built": built_facilities.size(),
		"breaches_patched": get_patched_breach_count(),
		"rubble_cleared": total_rubble,
		"night_scavenges": total_scavenges,
		"items_looted": total_looted,
		"neighbors_helped": total_helped,
		"trades_done": total_trades,
		"hostiles_downed": total_hostiles,
		"innocents_harmed": total_innocents_harmed,
	}


# ---- Clock Formatting ----

static func format_clock_minutes(minutes: float) -> String:
	var total_min: int = int(floor(minutes))
	var hour_24: int = (total_min / 60) % 24
	var minute: int = total_min % 60
	var suffix: String = "am" if hour_24 < 12 else "pm"
	var hour_12: int = hour_24 % 12
	if hour_12 == 0:
		hour_12 = 12
	return "%02d:%02d %s" % [hour_12, minute, suffix]


func get_formatted_clock() -> String:
	return format_clock_minutes(day_minutes)


# ---- JSON Serialization ----

func to_dict() -> Dictionary:
	return RunStateCodec.encode(self)


func from_dict(data: Dictionary) -> bool:
	return RunStateCodec.restore(self, data)


func to_json() -> String:
	return JSON.stringify(to_dict(), "\t")


func from_json(json_text: String) -> bool:
	var parsed: Variant = JSON.parse_string(json_text)
	if parsed == null or not (parsed is Dictionary):
		return false
	return from_dict(parsed as Dictionary)
