class_name LocationProgress
extends RefCounted

## One set of location snapshots per run. The city map can query a summary
## without marking the location visited or initializing loot.
var snapshots: Dictionary = {}
var extra_loot: Dictionary = {}


func _initial_loot(location_id: StringName, prop: Dictionary) -> Dictionary:
	var loot := ItemDatabase.clean_counts(prop.get("loot", {}))
	var supplies: Dictionary = extra_loot.get(location_id, {})
	if supplies.has(prop.id):
		loot.merge(supplies[prop.id])
	return loot


## Initializes a location entry in `snapshots` from ScavengeLocationDatabase on first visit,
## or returns the existing persisted dictionary on subsequent visits.
func get_or_init_location_state(location_id: StringName) -> Dictionary:
	var lkey: String = String(location_id)
	if snapshots.has(lkey):
		return snapshots[lkey]

	var cfg: Dictionary = ScavengeLocationDatabase.get_location(location_id)
	var loc_doors: Dictionary = {}
	for p in cfg.get("partition_walls", []):
		if p.get("has_door", false):
			loc_doors[String(p["door_id"])] = bool(p.get("starts_open", false))

	var loc_loot: Dictionary = {}
	for prop in cfg.get("props", []):
		var pid: String = String(prop["id"])
		var clean_loot := _initial_loot(location_id, prop)
		if not clean_loot.is_empty():
			loc_loot[pid] = clean_loot

	var loc_npcs: Dictionary = {}
	for npc in cfg.get("npcs", []):
		var nid: String = String(npc["id"])
		loc_npcs[nid] = _initial_npc(npc)

	var loc_state: Dictionary = {
		"visited": true,
		"letter": {},
		"cleared_rubble_ids": [],
		"searched_containers": [],
		"unlocked_doors": [],
		"unlocked_containers": [],
		"door_states": loc_doors,
		"container_loot": loc_loot,
		"npcs": loc_npcs,
		"dynamic_loot_bundles": {},
	}
	snapshots[lkey] = loc_state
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
			npc_map[nid] = _initial_npc(npc)


func ensure_population(location_id: StringName, inhabitants: Array[Dictionary]) -> void:
	var loc := get_or_init_location_state(location_id)
	_ensure_location_npc_entries(location_id, loc)
	for npc in inhabitants:
		var key := String(npc.id)
		if not loc.npcs.has(key):
			loc.npcs[key] = _initial_npc(npc)


static func _initial_npc(npc: Dictionary) -> Dictionary:
	return {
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
	var clean_loot: Dictionary = ItemDatabase.clean_counts(loot)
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
	var clean_loot: Dictionary = ItemDatabase.clean_counts(loot)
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


## Computes live summary stats for the City Map selection UI without mutating `snapshots`.
func get_location_summary(location_id: StringName) -> Dictionary:
	var cfg: Dictionary = ScavengeLocationDatabase.get_location(location_id)
	var lkey: String = String(location_id)
	var visited: bool = snapshots.has(lkey)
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
			var loot := _initial_loot(location_id, prop)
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
		var st: Dictionary = snapshots[lkey]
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
		"letter_choice": snapshots.get(lkey, {}).get("letter", {}).get("choice", ""),
		"total_props": total_props,
		"remaining_containers": remaining_containers,
		"remaining_locked": remaining_locked,
		"remaining_items": remaining_items,
		"alive_npcs": alive_npcs,
	}
