class_name RunState
extends RefCounted

## Pure-data, JSON-serializable runtime snapshot of an entire shelter & night-scavenging run.
## Completely decoupled from Godot 3D scene nodes so Day <-> Night transitions and
## save/load seamlessly rebuild any building from this single source of truth.

const SAVE_VERSION: int = 4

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
var pending_gifts: Array[Dictionary] = [] # [{"deliver_day", "source_title", "message", "items"}]
var away_helper: Dictionary = {} # {"survivor_id", "return_minutes", "reward", "event_title"}

## Persistent night scavenging location snapshots:
## String(location_id) -> {
##   "visited": bool,
##   "cleared_rubble_ids": Array[String],
##   "searched_containers": Array[String],
##   "unlocked_doors": Array[String],
##   "unlocked_containers": Array[String],
##   "door_states": Dictionary(String(door_id) -> bool),
##   "container_loot": Dictionary(String(container_id) -> Dictionary(String(item_id) -> int)),
##   "npcs": Dictionary(String(npc_id) -> {"alive": bool, "hp": float, "downed_floor": int, "downed_x": float, "loot_bundle_id": String}),
##   "dynamic_loot_bundles": Dictionary(String(container_id) -> {"label": String, "floor": int, "x": float, "z": float}),
## }
var visited_locations: Dictionary = {}


static func create_new_run(target_days: int = ShelterConstants.DEFAULT_CEASEFIRE_DAYS) -> RunState:
	var rs := RunState.new()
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
		var loot_raw: Dictionary = item.get("loot", {})
		var clean_loot: Dictionary = {}
		for k in loot_raw.keys():
			var amt: int = int(loot_raw[k])
			if amt > 0:
				clean_loot[String(k)] = amt
		rs.container_loot[cid] = clean_loot

	rs.prepare_for_new_day()
	rs.last_morning_report = [
		"第 1 天黎明。我们在废墟中找到了一栋两层老屋，必须尽快搜集物资、搭好床铺与炉灶，熬过 %d 天直至停火。" % rs.ceasefire_target_day,
	]
	return rs


## Refreshes daily market fluctuation and front-door visitor schedule for the current `day`.
func prepare_for_new_day() -> void:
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

## Initializes a location entry in `visited_locations` from ScavengeLocationDatabase on first visit,
## or returns the existing persisted dictionary on subsequent visits.
func get_or_init_location_state(location_id: StringName) -> Dictionary:
	var lkey: String = String(location_id)
	if visited_locations.has(lkey):
		return visited_locations[lkey]

	var cfg: Dictionary = ScavengeLocationDatabase.get_location(location_id)
	var loc_doors: Dictionary = {}
	for p in cfg.get("partition_walls", []):
		if p.get("has_door", false):
			loc_doors[String(p["door_id"])] = bool(p.get("starts_open", false))

	var loc_loot: Dictionary = {}
	for prop in cfg.get("props", []):
		var pid: String = String(prop["id"])
		var raw_loot: Dictionary = prop.get("loot", {})
		var clean_loot: Dictionary = {}
		for ik in raw_loot.keys():
			var amt: int = int(raw_loot[ik])
			if amt > 0:
				clean_loot[String(ik)] = amt
		if not clean_loot.is_empty():
			loc_loot[pid] = clean_loot

	var loc_npcs: Dictionary = {}
	for npc in cfg.get("npcs", []):
		var nid: String = String(npc["id"])
		loc_npcs[nid] = {
			"alive": true,
			"hp": float(npc.get("max_hp", 80.0)),
			"downed_floor": int(npc.get("floor", 0)),
			"downed_x": float(npc.get("x", 0.0)),
			"loot_bundle_id": "",
		}

	var loc_state: Dictionary = {
		"visited": true,
		"cleared_rubble_ids": [],
		"searched_containers": [],
		"unlocked_doors": [],
		"unlocked_containers": [],
		"door_states": loc_doors,
		"container_loot": loc_loot,
		"npcs": loc_npcs,
		"dynamic_loot_bundles": {},
	}
	visited_locations[lkey] = loc_state
	return loc_state


func _ensure_location_npc_entries(location_id: StringName, loc_state: Dictionary) -> void:
	if not loc_state.has("npcs") or not (loc_state["npcs"] is Dictionary):
		loc_state["npcs"] = {}
	if not loc_state.has("dynamic_loot_bundles") or not (loc_state["dynamic_loot_bundles"] is Dictionary):
		loc_state["dynamic_loot_bundles"] = {}
	var cfg: Dictionary = ScavengeLocationDatabase.get_location(location_id)
	var npc_map: Dictionary = loc_state["npcs"]
	for npc in cfg.get("npcs", []):
		var nid: String = String(npc["id"])
		if not npc_map.has(nid):
			npc_map[nid] = {
				"alive": true,
				"hp": float(npc.get("max_hp", 80.0)),
				"downed_floor": int(npc.get("floor", 0)),
				"downed_x": float(npc.get("x", 0.0)),
				"loot_bundle_id": "",
			}


func get_location_npc_state(location_id: StringName, npc_id: StringName) -> Dictionary:
	var loc: Dictionary = get_or_init_location_state(location_id)
	_ensure_location_npc_entries(location_id, loc)
	return (loc["npcs"] as Dictionary).get(String(npc_id), {})


func set_location_npc_hp(location_id: StringName, npc_id: StringName, hp: float) -> void:
	if location_id == &"":
		return
	var loc: Dictionary = get_or_init_location_state(location_id)
	_ensure_location_npc_entries(location_id, loc)
	var nid: String = String(npc_id)
	if (loc["npcs"] as Dictionary).has(nid):
		var rec: Dictionary = (loc["npcs"] as Dictionary)[nid]
		rec["hp"] = maxf(hp, 0.0)
		if rec["hp"] <= 0.0:
			rec["alive"] = false


func mark_location_npc_downed(
	location_id: StringName,
	npc_id: StringName,
	npc_name: String,
	floor_idx: int,
	world_x: float,
	loot: Dictionary
) -> StringName:
	if location_id == &"":
		return &""
	var loc: Dictionary = get_or_init_location_state(location_id)
	_ensure_location_npc_entries(location_id, loc)
	var nid: String = String(npc_id)
	var bundle_cid := StringName("npc_loot_%s" % nid)
	var clean_loot: Dictionary = _clean_item_dict(loot)
	(loc["npcs"] as Dictionary)[nid] = {
		"alive": false,
		"hp": 0.0,
		"downed_floor": floor_idx,
		"downed_x": snappedf(world_x, 0.01),
		"loot_bundle_id": String(bundle_cid) if not clean_loot.is_empty() else "",
	}
	if not clean_loot.is_empty():
		register_dynamic_loot_bundle(
			location_id,
			bundle_cid,
			"%s的随身物资" % npc_name,
			floor_idx,
			world_x,
			-0.38,
			clean_loot
		)
	return bundle_cid


func register_dynamic_loot_bundle(
	location_id: StringName,
	container_id: StringName,
	label: String,
	floor_idx: int,
	world_x: float,
	world_z: float,
	loot: Dictionary
) -> void:
	if location_id == &"":
		return
	var clean_loot: Dictionary = _clean_item_dict(loot)
	if clean_loot.is_empty():
		return
	var loc: Dictionary = get_or_init_location_state(location_id)
	_ensure_location_npc_entries(location_id, loc)
	var cid: String = String(container_id)
	(loc["container_loot"] as Dictionary)[cid] = clean_loot
	(loc["dynamic_loot_bundles"] as Dictionary)[cid] = {
		"label": label,
		"floor": floor_idx,
		"x": snappedf(world_x, 0.01),
		"z": snappedf(world_z, 0.01),
	}


func get_dynamic_loot_bundles(location_id: StringName) -> Dictionary:
	if location_id == &"":
		return {}
	var loc: Dictionary = get_or_init_location_state(location_id)
	_ensure_location_npc_entries(location_id, loc)
	return loc["dynamic_loot_bundles"]


func cleanup_empty_dynamic_bundle(location_id: StringName, container_id: StringName) -> void:
	if location_id == &"" or not visited_locations.has(String(location_id)):
		return
	var loc: Dictionary = visited_locations[String(location_id)]
	if not has_world_container_loot(container_id, location_id):
		var dyn: Dictionary = loc.get("dynamic_loot_bundles", {})
		dyn.erase(String(container_id))


func has_visited_location(location_id: StringName) -> bool:
	return visited_locations.has(String(location_id))


## Computes live summary stats for the City Map selection UI without mutating `visited_locations`.
func get_location_summary(location_id: StringName) -> Dictionary:
	var cfg: Dictionary = ScavengeLocationDatabase.get_location(location_id)
	var lkey: String = String(location_id)
	var visited: bool = visited_locations.has(lkey)
	var total_props: int = 0
	for prop in cfg.get("props", []):
		if String(prop.get("type", "")) != "hiding_alcove":
			total_props += 1
	var remaining_containers: int = 0
	var remaining_locked: int = 0
	var remaining_items: int = 0
	var alive_npcs: int = 0

	if not visited:
		alive_npcs = cfg.get("npcs", []).size()
		for prop in cfg.get("props", []):
			var loot: Dictionary = prop.get("loot", {})
			var c_sum: int = 0
			for ik in loot.keys():
				c_sum += int(loot[ik])
			if c_sum > 0:
				remaining_containers += 1
				remaining_items += c_sum
			if bool(prop.get("starts_locked", false)):
				remaining_locked += 1
		for p in cfg.get("partition_walls", []):
			if bool(p.get("starts_locked", false)):
				remaining_locked += 1
	else:
		var st: Dictionary = visited_locations[lkey]
		var npc_map: Dictionary = st.get("npcs", {})
		for npc in cfg.get("npcs", []):
			var nid: String = String(npc["id"])
			if not npc_map.has(nid) or bool((npc_map[nid] as Dictionary).get("alive", true)):
				alive_npcs += 1
		var cloot: Dictionary = st.get("container_loot", {})
		for cid in cloot.keys():
			var inner: Dictionary = cloot[cid]
			var c_sum: int = 0
			for ik in inner.keys():
				c_sum += int(inner[ik])
			if c_sum > 0:
				remaining_containers += 1
				remaining_items += c_sum
		var unlocked_doors: Array = st.get("unlocked_doors", [])
		var unlocked_cabs: Array = st.get("unlocked_containers", [])
		for p in cfg.get("partition_walls", []):
			if bool(p.get("starts_locked", false)) and not unlocked_doors.has(String(p["door_id"])):
				remaining_locked += 1
		for prop in cfg.get("props", []):
			if bool(prop.get("starts_locked", false)) and not unlocked_cabs.has(String(prop["id"])):
				remaining_locked += 1

	return {
		"visited": visited,
		"total_props": total_props,
		"remaining_containers": remaining_containers,
		"remaining_locked": remaining_locked,
		"remaining_items": remaining_items,
		"alive_npcs": alive_npcs,
	}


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
	var base: int = 25
	base += get_patched_breach_count() * 22
	if has_guard:
		base += 31
	return clampi(base, 0, 100)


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
	return WeatherSystem.compute_indoor_temp_c(
		get_outside_temperature(),
		get_unpatched_breach_count(),
		get_lit_heater_fuels()
	)


func get_heater_warmth_bonus() -> float:
	var no_heater: float = WeatherSystem.compute_indoor_temp_c(get_outside_temperature(), get_unpatched_breach_count(), [])
	return maxf(get_indoor_temperature() - no_heater, 0.0)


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
	var surv_dict: Dictionary = {}
	for sid in survivors.keys():
		var st: SurvivorSurvivalState = survivors[sid]
		surv_dict[sid] = st.to_dict()

	return {
		"version": version,
		"day": day,
		"day_minutes": snappedf(day_minutes, 0.1),
		"inventory": inventory.duplicate(true),
		"survivors": surv_dict,
		"survivor_roster": survivor_roster.duplicate(),
		"cleared_rubble_ids": cleared_rubble_ids.duplicate(),
		"searched_containers": searched_containers.duplicate(),
		"container_loot": container_loot.duplicate(true),
		"door_states": door_states.duplicate(true),
		"built_facilities": built_facilities.duplicate(true),
		"last_morning_report": last_morning_report.duplicate(),
		"visited_locations": visited_locations.duplicate(true),
		"ceasefire_target_day": ceasefire_target_day,
		"endless_mode": endless_mode,
		"campaign_outcome": campaign_outcome,
		"cold_wave_start_day": cold_wave_start_day,
		"cold_wave_end_day": cold_wave_end_day,
		"weather_temp_override": weather_temp_override,
		"facility_states": facility_states.duplicate(true),
		"patched_breaches": patched_breaches.duplicate(),
		"radio_listened_day": radio_listened_day,
		"last_radio_broadcast": last_radio_broadcast.duplicate(true),
		"market_event_id": market_event_id,
		"visitor_state": visitor_state.duplicate(true),
		"completed_event_ids": completed_event_ids.duplicate(),
		"pending_gifts": pending_gifts.duplicate(true),
		"away_helper": away_helper.duplicate(true),
	}


func from_dict(data: Dictionary) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	version = int(data.get("version", SAVE_VERSION))
	day = maxi(int(data.get("day", 1)), 1)
	day_minutes = clampf(float(data.get("day_minutes", ShelterConstants.DAY_START_MINUTES)), ShelterConstants.DAY_START_MINUTES, ShelterConstants.DAY_END_MINUTES)

	ceasefire_target_day = maxi(int(data.get("ceasefire_target_day", ShelterConstants.DEFAULT_CEASEFIRE_DAYS)), 2)
	endless_mode = bool(data.get("endless_mode", false))
	campaign_outcome = String(data.get("campaign_outcome", ""))
	var default_cw: Vector2i = WeatherSystem.get_default_cold_wave_window(ceasefire_target_day)
	cold_wave_start_day = int(data.get("cold_wave_start_day", default_cw.x))
	cold_wave_end_day = int(data.get("cold_wave_end_day", default_cw.y))
	weather_temp_override = float(data.get("weather_temp_override", -999.0))

	inventory.clear()
	var inv_raw: Variant = data.get("inventory", {})
	if inv_raw is Dictionary:
		for k in (inv_raw as Dictionary).keys():
			var amt: int = int(inv_raw[k])
			if amt > 0:
				inventory[String(k)] = amt

	survivors.clear()
	survivor_roster.clear()
	var surv_raw: Variant = data.get("survivors", {})
	var roster_raw: Variant = data.get("survivor_roster", [])
	var ordered_ids: Array[String] = []
	if roster_raw is Array and not (roster_raw as Array).is_empty():
		for r_id in (roster_raw as Array):
			var sid_s: String = String(r_id)
			if not ordered_ids.has(sid_s):
				ordered_ids.append(sid_s)
	else:
		# Backward compatibility for v1/v2/v3 saves without `survivor_roster`
		for cfg in ShelterLayoutConfig.get_survivor_configs():
			ordered_ids.append(String(cfg["id"]))
		if surv_raw is Dictionary:
			for k in (surv_raw as Dictionary).keys():
				var ks: String = String(k)
				if not ordered_ids.has(ks):
					ordered_ids.append(ks)

	for sid in ordered_ids:
		var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(StringName(sid))
		var st := SurvivorSurvivalState.new()
		if not cfg.is_empty():
			st.init_from_config(cfg, 1)
		else:
			st.survivor_id = sid
		if surv_raw is Dictionary and (surv_raw as Dictionary).has(sid):
			var sd: Variant = (surv_raw as Dictionary)[sid]
			if sd is Dictionary:
				st.from_dict(sd as Dictionary)
		survivors[sid] = st
		survivor_roster.append(sid)

	cleared_rubble_ids.clear()
	var cr_raw: Variant = data.get("cleared_rubble_ids", [])
	if cr_raw is Array:
		for id_v in cr_raw:
			cleared_rubble_ids.append(String(id_v))

	searched_containers.clear()
	var sc_raw: Variant = data.get("searched_containers", [])
	if sc_raw is Array:
		for id_v in sc_raw:
			searched_containers.append(String(id_v))

	container_loot.clear()
	var cl_raw: Variant = data.get("container_loot", {})
	if cl_raw is Dictionary:
		for cid in (cl_raw as Dictionary).keys():
			var inner: Variant = cl_raw[cid]
			if inner is Dictionary:
				var cleaned: Dictionary = _clean_item_dict(inner as Dictionary)
				if not cleaned.is_empty():
					container_loot[String(cid)] = cleaned

	door_states.clear()
	var ds_raw: Variant = data.get("door_states", {})
	if ds_raw is Dictionary:
		for did in (ds_raw as Dictionary).keys():
			door_states[String(did)] = bool(ds_raw[did])

	built_facilities.clear()
	var bf_raw: Variant = data.get("built_facilities", {})
	if bf_raw is Dictionary:
		for slot_id in (bf_raw as Dictionary).keys():
			built_facilities[String(slot_id)] = String(bf_raw[slot_id])

	last_morning_report.clear()
	var mr_raw: Variant = data.get("last_morning_report", [])
	if mr_raw is Array:
		for line in mr_raw:
			last_morning_report.append(String(line))

	# Phase 3A: deserialize visited_locations safely (v1 saves seamlessly default to empty {})
	visited_locations.clear()
	var vl_raw: Variant = data.get("visited_locations", {})
	if vl_raw is Dictionary:
		for loc_id in (vl_raw as Dictionary).keys():
			var loc_v: Variant = vl_raw[loc_id]
			if not (loc_v is Dictionary):
				continue
			var ld: Dictionary = loc_v as Dictionary
			var clean_cleared: Array = []
			for x in ld.get("cleared_rubble_ids", []):
				clean_cleared.append(String(x))
			var clean_searched: Array = []
			for x in ld.get("searched_containers", []):
				clean_searched.append(String(x))
			var clean_ud: Array = []
			for x in ld.get("unlocked_doors", []):
				clean_ud.append(String(x))
			var clean_uc: Array = []
			for x in ld.get("unlocked_containers", []):
				clean_uc.append(String(x))
			var clean_doors: Dictionary = {}
			var lds_raw: Variant = ld.get("door_states", {})
			if lds_raw is Dictionary:
				for did in (lds_raw as Dictionary).keys():
					clean_doors[String(did)] = bool(lds_raw[did])
			var clean_loot_map: Dictionary = {}
			var lcl_raw: Variant = ld.get("container_loot", {})
			if lcl_raw is Dictionary:
				for cid in (lcl_raw as Dictionary).keys():
					var inner_v: Variant = lcl_raw[cid]
					if inner_v is Dictionary:
						var cleaned_inner: Dictionary = _clean_item_dict(inner_v as Dictionary)
						if not cleaned_inner.is_empty():
							clean_loot_map[String(cid)] = cleaned_inner

			var clean_npcs: Dictionary = {}
			var lnpc_raw: Variant = ld.get("npcs", {})
			if lnpc_raw is Dictionary:
				for nid in (lnpc_raw as Dictionary).keys():
					var nval: Variant = lnpc_raw[nid]
					if nval is Dictionary:
						var nd: Dictionary = nval as Dictionary
						clean_npcs[String(nid)] = {
							"alive": bool(nd.get("alive", true)),
							"hp": float(nd.get("hp", 80.0)),
							"downed_floor": int(nd.get("downed_floor", 0)),
							"downed_x": float(nd.get("downed_x", 0.0)),
							"loot_bundle_id": String(nd.get("loot_bundle_id", "")),
						}

			var clean_dyn: Dictionary = {}
			var ldyn_raw: Variant = ld.get("dynamic_loot_bundles", {})
			if ldyn_raw is Dictionary:
				for cid in (ldyn_raw as Dictionary).keys():
					var dval: Variant = ldyn_raw[cid]
					if dval is Dictionary and clean_loot_map.has(String(cid)):
						var dd: Dictionary = dval as Dictionary
						clean_dyn[String(cid)] = {
							"label": String(dd.get("label", "掉落物资")),
							"floor": int(dd.get("floor", 0)),
							"x": float(dd.get("x", 0.0)),
							"z": float(dd.get("z", -0.38)),
						}

			visited_locations[String(loc_id)] = {
				"visited": bool(ld.get("visited", true)),
				"cleared_rubble_ids": clean_cleared,
				"searched_containers": clean_searched,
				"unlocked_doors": clean_ud,
				"unlocked_containers": clean_uc,
				"door_states": clean_doors,
				"container_loot": clean_loot_map,
				"npcs": clean_npcs,
				"dynamic_loot_bundles": clean_dyn,
			}

	# Phase 4: safely deserialize climate, facility runtimes, breaches, visitors, market & queues (v1-v3 safe!)
	facility_states.clear()
	var fs_raw: Variant = data.get("facility_states", {})
	if fs_raw is Dictionary:
		for fkey in (fs_raw as Dictionary).keys():
			var fval: Variant = fs_raw[fkey]
			if fval is Dictionary:
				facility_states[String(fkey)] = (fval as Dictionary).duplicate(true)

	patched_breaches.clear()
	var pb_raw: Variant = data.get("patched_breaches", [])
	if pb_raw is Array:
		for bid in pb_raw:
			var bstr: String = String(bid)
			if not patched_breaches.has(bstr):
				patched_breaches.append(bstr)

	radio_listened_day = int(data.get("radio_listened_day", 0))
	var rb_raw: Variant = data.get("last_radio_broadcast", {})
	last_radio_broadcast = (rb_raw as Dictionary).duplicate(true) if rb_raw is Dictionary else {}

	market_event_id = String(data.get("market_event_id", WeatherSystem.pick_market_event_for_day(day, is_cold_wave_day(), is_cold_wave_day(day + 1))))

	completed_event_ids.clear()
	var ce_raw: Variant = data.get("completed_event_ids", [])
	if ce_raw is Array:
		for cid in ce_raw:
			var cstr: String = String(cid)
			if not completed_event_ids.has(cstr):
				completed_event_ids.append(cstr)

	pending_gifts.clear()
	var pg_raw: Variant = data.get("pending_gifts", [])
	if pg_raw is Array:
		for g_item in pg_raw:
			if g_item is Dictionary:
				var gd: Dictionary = g_item as Dictionary
				pending_gifts.append({
					"deliver_day": int(gd.get("deliver_day", day + 1)),
					"source_title": String(gd.get("source_title", "邻居谢礼")),
					"message": String(gd.get("message", "邻居送来了感谢物资。")),
					"items": _clean_item_dict(gd.get("items", {}) as Dictionary) if gd.get("items", {}) is Dictionary else {},
				})

	var ah_raw: Variant = data.get("away_helper", {})
	if ah_raw is Dictionary and not (ah_raw as Dictionary).is_empty():
		var ahd: Dictionary = ah_raw as Dictionary
		away_helper = {
			"survivor_id": String(ahd.get("survivor_id", "")),
			"return_minutes": float(ahd.get("return_minutes", ShelterConstants.AWAY_HELPER_RETURN_MINUTES)),
			"event_title": String(ahd.get("event_title", "邻里互助")),
			"reward": _clean_item_dict(ahd.get("reward", {}) as Dictionary) if ahd.get("reward", {}) is Dictionary else {},
			"helper_fatigue_cost": float(ahd.get("helper_fatigue_cost", 24.0)),
			"helper_hunger_cost": float(ahd.get("helper_hunger_cost", 14.0)),
			"helper_mood_gain": float(ahd.get("helper_mood_gain", 16.0)),
			"team_mood_gain": float(ahd.get("team_mood_gain", 6.0)),
		}
	else:
		away_helper = {}

	var vs_raw: Variant = data.get("visitor_state", {})
	if vs_raw is Dictionary and not (vs_raw as Dictionary).is_empty():
		var vsd: Dictionary = vs_raw as Dictionary
		visitor_state = {
			"day": int(vsd.get("day", day)),
			"event_id": String(vsd.get("event_id", "")),
			"status": String(vsd.get("status", "none")),
			"arrive_minutes": float(vsd.get("arrive_minutes", ShelterConstants.VISITOR_ARRIVE_MINUTES)),
			"leave_minutes": float(vsd.get("leave_minutes", ShelterConstants.VISITOR_LEAVE_MINUTES)),
			"answered_by": String(vsd.get("answered_by", "")),
			"trader_stock": _clean_item_dict(vsd.get("trader_stock", {}) as Dictionary) if vsd.get("trader_stock", {}) is Dictionary else {},
			"gift_payload": (vsd.get("gift_payload", {}) as Dictionary).duplicate(true) if vsd.get("gift_payload", {}) is Dictionary else {},
		}
	else:
		visitor_state = DayEventDatabase.build_daily_visitor_state(self)

	return true


static func _clean_item_dict(raw: Dictionary) -> Dictionary:
	var cleaned: Dictionary = {}
	for ik in raw.keys():
		var amt: int = int(raw[ik])
		if amt > 0:
			cleaned[String(ik)] = amt
	return cleaned


func to_json() -> String:
	return JSON.stringify(to_dict(), "\t")


func from_json(json_text: String) -> bool:
	var parsed: Variant = JSON.parse_string(json_text)
	if parsed == null or not (parsed is Dictionary):
		return false
	return from_dict(parsed as Dictionary)
