class_name FacilitySystem
extends RefCounted

## Daytime operation, overnight fuel and collection, and facility commands.
var session: GameSession
var run_state: RunState:
	get:
		return session.run_state


func _init(runtime: GameSession) -> void:
	session = runtime


func advance_daytime(actual_hours: float) -> void:
	var prev_temp: float = run_state.get_indoor_temperature()
	var temp_changed: bool = false

	# Daytime heater fuel and rainwater accumulation.
	for slot_key in run_state.built_facilities.keys():
		var ftype: String = String(run_state.built_facilities[slot_key])
		var slot_id := StringName(slot_key)
		if ftype == "heater":
			var fs: Dictionary = run_state.get_facility_state(slot_id)
			var fuel_cur: float = float(fs.get("fuel", 0.0))
			if fuel_cur > 0.0:
				var next_fuel: float = maxf(fuel_cur - ShelterConstants.HEATER_DAY_BURN_PER_HOUR * actual_hours, 0.0)
				fs["fuel"] = snappedf(next_fuel, 0.01)
				session.facility_runtime_changed.emit(slot_id)
				if next_fuel <= 0.0 and fuel_cur > 0.0:
					temp_changed = true
					var h_node: Node = session.get_interactable(StringName("heater_%s" % slot_key))
					if is_instance_valid(h_node) and h_node is Node3D:
						session.emit_toast((h_node as Node3D).global_position + Vector3(0.0, 1.5, 0.0), "简易暖炉燃料已耗尽，室内开始降温！", true)
		elif ftype == "rainwater_collector":
			var rfs: Dictionary = run_state.get_facility_state(slot_id)
			if bool(rfs.get("has_filter", false)) and int(rfs.get("ready_water", 0)) <= 0:
				var cold_factor: float = 0.70 if run_state.get_outside_temperature() < 0.0 else 1.0
				var p: float = float(rfs.get("progress", 0.0)) + (actual_hours / ShelterConstants.RAINWATER_FILL_GAME_HOURS) * cold_factor
				if p >= 1.0:
					rfs["has_filter"] = false
					rfs["progress"] = 1.0
					rfs["ready_water"] = ShelterConstants.RAINWATER_YIELD_PER_FILTER
					session.facility_runtime_changed.emit(slot_id)
					var rc_node: Node = session.get_interactable(StringName("rain_%s" % slot_key))
					if is_instance_valid(rc_node) and rc_node is Node3D:
						session.emit_toast((rc_node as Node3D).global_position + Vector3(0.0, 1.55, 0.0), "雨水收集器已蓄满净水（+%d），点击收取！" % ShelterConstants.RAINWATER_YIELD_PER_FILTER, true)
				else:
					rfs["progress"] = clampf(p, 0.0, 1.0)
					session.facility_runtime_changed.emit(slot_id)

	var indoor_temp: float = run_state.get_indoor_temperature()
	if temp_changed or absf(indoor_temp - prev_temp) > 0.1:
		session.emit_temperature_update()


func settle_overnight() -> void:
	# Consume heater fuel and finish overnight rainwater accumulation.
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
		session.inventory_changed.emit()
	session.facility_runtime_changed.emit(slot_id)
	session.emit_temperature_update()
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
	session.inventory_changed.emit()
	session.facility_runtime_changed.emit(slot_id)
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
	session.inventory_changed.emit()
	session.facility_runtime_changed.emit(slot_id)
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
				session.survival_stats_changed.emit(sid)
		if survivor_id != &"":
			session.record_survivor_stat(survivor_id, "radio_listens", 1)
	session.radio_panel_requested.emit(broadcast)
	return broadcast
