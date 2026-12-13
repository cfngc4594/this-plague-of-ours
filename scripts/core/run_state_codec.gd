class_name RunStateCodec
extends RefCounted

## Versioned snapshot conversion. No file I/O and no access to live scene nodes.
## Missing roster, location, facility and event data still follow v1-v3 defaults.

## Keep the stable IDs on disk. Only prose persisted by older builds used names.
const LEGACY_NAMES := {
	"帕夫洛": "周远", "卡蒂娅": "林岚", "布鲁诺": "马师傅", "弗兰科": "老邱",
	"废弃老宅": "西货场宿舍", "荒废杂货铺": "铁道口副食店", "占领诊所": "厂职工医院",
}


static func _localize(text: String) -> String:
	for name: String in LEGACY_NAMES:
		text = text.replace(name, LEGACY_NAMES[name])
	return text


static func encode(run: RunState) -> Dictionary:
	var surv_dict: Dictionary = {}
	for sid in run.survivors.keys():
		var st: SurvivorSurvivalState = run.survivors[sid]
		surv_dict[sid] = st.to_dict()

	var data := {
		"version": run.version,
		"day": run.day,
		"day_minutes": snappedf(run.day_minutes, 0.1),
		"inventory": run.inventory.duplicate(true),
		"survivors": surv_dict,
		"survivor_roster": run.survivor_roster.duplicate(),
		"cleared_rubble_ids": run.cleared_rubble_ids.duplicate(),
		"searched_containers": run.searched_containers.duplicate(),
		"shelter_floors": ShelterLayoutConfig.FLOOR_LEVELS.size(),
		"container_loot": run.container_loot.duplicate(true),
		"door_states": run.door_states.duplicate(true),
		"built_facilities": run.built_facilities.duplicate(true),
		"last_morning_report": run.last_morning_report.duplicate(),
		"visited_locations": run.visited_locations.duplicate(true),
		"ceasefire_target_day": run.ceasefire_target_day,
		"endless_mode": run.endless_mode,
		"campaign_outcome": run.campaign_outcome,
		"cold_wave_start_day": run.cold_wave_start_day,
		"cold_wave_end_day": run.cold_wave_end_day,
		"weather_temp_override": run.weather_temp_override,
		"facility_states": run.facility_states.duplicate(true),
		"patched_breaches": run.patched_breaches.duplicate(),
		"radio_listened_day": run.radio_listened_day,
		"last_radio_broadcast": run.last_radio_broadcast.duplicate(true),
		"market_event_id": run.market_event_id,
		"visitor_state": run.visitor_state.duplicate(true),
		"completed_event_ids": run.completed_event_ids.duplicate(),
		"pending_gifts": run.pending_gifts.duplicate(true),
		"away_helper": run.away_helper.duplicate(true),
	}
	if run.outbreak:
		data["outbreak"] = run.outbreak.snapshot()
	if not run.night_resume.is_empty():
		data["night_resume"] = run.night_resume.duplicate(true)
	return data


static func restore(run: RunState, data: Dictionary) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	run.outbreak = OutbreakState.restore(data.outbreak) if data.get("outbreak") is Dictionary else null
	run.version = int(data.get("version", RunState.SAVE_VERSION))
	run.day = maxi(int(data.get("day", 1)), 1)
	run.day_minutes = clampf(float(data.get("day_minutes", ShelterConstants.DAY_START_MINUTES)), ShelterConstants.DAY_START_MINUTES, ShelterConstants.DAY_END_MINUTES)

	run.ceasefire_target_day = maxi(int(data.get("ceasefire_target_day", ShelterConstants.DEFAULT_CEASEFIRE_DAYS)), 2)
	run.endless_mode = bool(data.get("endless_mode", false))
	run.campaign_outcome = String(data.get("campaign_outcome", ""))
	var default_cw: Vector2i = WeatherSystem.get_default_cold_wave_window(run.ceasefire_target_day)
	run.cold_wave_start_day = int(data.get("cold_wave_start_day", default_cw.x))
	run.cold_wave_end_day = int(data.get("cold_wave_end_day", default_cw.y))
	run.weather_temp_override = float(data.get("weather_temp_override", -999.0))

	run.inventory = ItemDatabase.clean_counts(data.get("inventory", {}))
	run.night_resume = data.night_resume.duplicate(true) if data.get("night_resume") is Dictionary else {}
	_restore_roster(run, data)
	if run.outbreak:
		for id in run.outbreak.turned.keys():
			var st := run.get_survivor_state(id)
			if not st or st.is_alive or not st.history.has("turned_day") or ShelterLayoutConfig.get_survivor_config(id).is_empty():
				run.outbreak.turned.erase(id)
		for id in run.outbreak.bites.keys():
			if not run.get_alive_survivor_ids().has(id) or ShelterLayoutConfig.get_survivor_config(id).is_empty():
				run.outbreak.bites.erase(id)
	_restore_shelter(run, data)
	_restore_locations(run, data)
	if run.outbreak and not data.outbreak.has("bites"):
		# One starter dose on the first upgrade of an older outbreak save.
		# Never refill a cabinet the household has already searched.
		if run.get_item_count(&"blocker") == 0:
			run.add_item(&"blocker", 1)
		for site in run.locations.extra_loot:
			if not run.has_visited_location(site):
				continue
			for cabinet in run.locations.extra_loot[site]:
				if not run.is_world_container_searched(StringName(cabinet), site):
					run.put_into_world_container(StringName(cabinet), &"blocker", 1, site)
	_restore_facilities(run, data)
	_restore_visitors(run, data)
	if String(run.last_radio_broadcast.get("war_title", "")).begins_with("国际频道"):
		run.last_radio_broadcast = WeatherSystem.generate_radio_broadcast(run)
	return true


static func _restore_roster(run: RunState, data: Dictionary) -> void:
	run.survivors.clear()
	run.survivor_roster.clear()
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
				st.death_note = _localize(st.death_note)
				for i in st.journal.size():
					st.journal[i] = _localize(st.journal[i])
		run.survivors[sid] = st
		run.survivor_roster.append(sid)


static func _restore_shelter(run: RunState, data: Dictionary) -> void:
	run.cleared_rubble_ids.clear()
	var cr_raw: Variant = data.get("cleared_rubble_ids", [])
	if cr_raw is Array:
		for id_v in cr_raw:
			run.cleared_rubble_ids.append(String(id_v))

	run.searched_containers.clear()
	var sc_raw: Variant = data.get("searched_containers", [])
	if sc_raw is Array:
		for id_v in sc_raw:
			run.searched_containers.append(String(id_v))

	run.container_loot.clear()
	var cl_raw: Variant = data.get("container_loot", {})
	if cl_raw is Dictionary:
		for cid in (cl_raw as Dictionary).keys():
			var inner: Variant = cl_raw[cid]
			if inner is Dictionary:
				var cleaned: Dictionary = ItemDatabase.clean_counts(inner as Dictionary)
				if not cleaned.is_empty():
					run.container_loot[String(cid)] = cleaned

	# Saves from the two-storey shelter predate the new props. A fully
	# looted cabinet has no entry, but does have a persistent search mark.
	var old_floors := maxi(2, int(data.get("shelter_floors", 2)))
	if old_floors < ShelterLayoutConfig.FLOOR_LEVELS.size():
		for prop in ShelterLayoutConfig.get_prop_interactables():
			if prop.floor < old_floors or run.container_loot.has(prop.id):
				continue
			if not prop.id in run.searched_containers and not prop.id in run.cleared_rubble_ids:
				run.container_loot[prop.id] = ItemDatabase.clean_counts(prop.loot)

	run.door_states.clear()
	var ds_raw: Variant = data.get("door_states", {})
	if ds_raw is Dictionary:
		for did in (ds_raw as Dictionary).keys():
			run.door_states[String(did)] = bool(ds_raw[did])

	run.built_facilities.clear()
	var bf_raw: Variant = data.get("built_facilities", {})
	if bf_raw is Dictionary:
		for slot_id in (bf_raw as Dictionary).keys():
			run.built_facilities[String(slot_id)] = String(bf_raw[slot_id])

	run.last_morning_report.clear()
	var mr_raw: Variant = data.get("last_morning_report", [])
	if mr_raw is Array:
		for line in mr_raw:
			run.last_morning_report.append(_localize(String(line)))


static func _restore_locations(run: RunState, data: Dictionary) -> void:
	run.visited_locations.clear()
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
						var cleaned_inner: Dictionary = ItemDatabase.clean_counts(inner_v as Dictionary)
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
							"label": _localize(String(dd.get("label", "掉落物资"))),
							"floor": int(dd.get("floor", 0)),
							"x": float(dd.get("x", 0.0)),
							"z": float(dd.get("z", -0.38)),
						}

			# Older visits predate the loading bay. Never replenish an emptied locker.
			if String(loc_id) == "abandoned_house" and not "ah_dock_locker" in clean_searched and not clean_loot_map.has("ah_dock_locker"):
				for prop in ScavengeLocationDatabase.get_location(&"abandoned_house").props:
					if prop.id == "ah_dock_locker":
						clean_loot_map[prop.id] = ItemDatabase.clean_counts(prop.loot)
			run.visited_locations[String(loc_id)] = {
				"visited": bool(ld.get("visited", true)),
				"letter": CountyErrands.restore(loc_id, ld.get("letter", {}), run.day),
				"cleared_rubble_ids": clean_cleared,
				"searched_containers": clean_searched,
				"unlocked_doors": clean_ud,
				"unlocked_containers": clean_uc,
				"door_states": clean_doors,
				"container_loot": clean_loot_map,
				"npcs": clean_npcs,
				"dynamic_loot_bundles": clean_dyn,
			}


static func _restore_facilities(run: RunState, data: Dictionary) -> void:
	run.facility_states.clear()
	var fs_raw: Variant = data.get("facility_states", {})
	if fs_raw is Dictionary:
		for fkey in (fs_raw as Dictionary).keys():
			var fval: Variant = fs_raw[fkey]
			if fval is Dictionary:
				run.facility_states[String(fkey)] = (fval as Dictionary).duplicate(true)

	run.patched_breaches.clear()
	var pb_raw: Variant = data.get("patched_breaches", [])
	if pb_raw is Array:
		for bid in pb_raw:
			var bstr: String = String(bid)
			if not run.patched_breaches.has(bstr):
				run.patched_breaches.append(bstr)

	run.radio_listened_day = int(data.get("radio_listened_day", 0))
	var rb_raw: Variant = data.get("last_radio_broadcast", {})
	run.last_radio_broadcast = (rb_raw as Dictionary).duplicate(true) if rb_raw is Dictionary else {}


static func _restore_visitors(run: RunState, data: Dictionary) -> void:
	run.market_event_id = String(data.get("market_event_id", WeatherSystem.pick_market_event_for_day(run.day, run.is_cold_wave_day(), run.is_cold_wave_day(run.day + 1))))

	run.completed_event_ids.clear()
	var ce_raw: Variant = data.get("completed_event_ids", [])
	if ce_raw is Array:
		for cid in ce_raw:
			var cstr: String = String(cid)
			if not run.completed_event_ids.has(cstr):
				run.completed_event_ids.append(cstr)

	run.pending_gifts.clear()
	var pg_raw: Variant = data.get("pending_gifts", [])
	if pg_raw is Array:
		for g_item in pg_raw:
			if g_item is Dictionary:
				var gd: Dictionary = g_item as Dictionary
				run.pending_gifts.append({
					"deliver_day": int(gd.get("deliver_day", run.day + 1)),
					"source_event_id": String(gd.get("source_event_id", "")),
					"helped_by": String(gd.get("helped_by", "")),
					"source_title": String(gd.get("source_title", "邻居谢礼")),
					"message": String(gd.get("message", "邻居送来了感谢物资。")),
					"items": ItemDatabase.clean_counts(gd.get("items", {}) as Dictionary) if gd.get("items", {}) is Dictionary else {},
				})

	var ah_raw: Variant = data.get("away_helper", {})
	if ah_raw is Dictionary and not (ah_raw as Dictionary).is_empty():
		var ahd: Dictionary = ah_raw as Dictionary
		run.away_helper = {
			"survivor_id": String(ahd.get("survivor_id", "")),
			"return_minutes": float(ahd.get("return_minutes", ShelterConstants.AWAY_HELPER_RETURN_MINUTES)),
			"event_title": String(ahd.get("event_title", "邻里互助")),
			"reward": ItemDatabase.clean_counts(ahd.get("reward", {}) as Dictionary) if ahd.get("reward", {}) is Dictionary else {},
			"helper_fatigue_cost": float(ahd.get("helper_fatigue_cost", 24.0)),
			"helper_hunger_cost": float(ahd.get("helper_hunger_cost", 14.0)),
			"helper_mood_gain": float(ahd.get("helper_mood_gain", 16.0)),
			"team_mood_gain": float(ahd.get("team_mood_gain", 6.0)),
		}
	else:
		run.away_helper = {}

	var vs_raw: Variant = data.get("visitor_state", {})
	if vs_raw is Dictionary and not (vs_raw as Dictionary).is_empty():
		var vsd: Dictionary = vs_raw as Dictionary
		run.visitor_state = {
			"day": int(vsd.get("day", run.day)),
			"event_id": String(vsd.get("event_id", "")),
			"status": String(vsd.get("status", "none")),
			"arrive_minutes": float(vsd.get("arrive_minutes", ShelterConstants.VISITOR_ARRIVE_MINUTES)),
			"leave_minutes": float(vsd.get("leave_minutes", ShelterConstants.VISITOR_LEAVE_MINUTES)),
			"answered_by": String(vsd.get("answered_by", "")),
			"trader_stock": ItemDatabase.clean_counts(vsd.get("trader_stock", {}) as Dictionary) if vsd.get("trader_stock", {}) is Dictionary else {},
			"gift_payload": (vsd.get("gift_payload", {}) as Dictionary).duplicate(true) if vsd.get("gift_payload", {}) is Dictionary else {},
		}
	else:
		run.visitor_state = DayEventDatabase.build_daily_visitor_state(run)
