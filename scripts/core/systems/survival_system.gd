class_name SurvivalSystem
extends RefCounted

## Apply needs to present residents only, including cold exposure and grief.
var session: GameSession
var run_state: RunState:
	get:
		return session.run_state


func _init(runtime: GameSession) -> void:
	session = runtime


func advance_daytime(actual_hours: float) -> void:
	var indoor_temp := run_state.get_indoor_temperature()
	for agent in session.get_all_survivors():
		var sid: StringName = agent.survivor_id
		if run_state.is_survivor_away_helping(sid):
			continue
		var st := run_state.get_survivor_state(sid)
		if st != null:
			var sleeping: bool = agent.has_method("is_sleeping") and agent.is_sleeping()
			var working: bool = agent.has_method("is_working_task") and agent.is_working_task()
			st.advance_daytime(actual_hours, sleeping, working, indoor_temp)
			session.survival_stats_changed.emit(sid)


func settle_residents(
	assignments: Dictionary, report: Array[String],
	away_id: StringName = &"", fallen_name: String = ""
) -> Array[StringName]:
	var stay_ids: Array[StringName] = []
	for sid in run_state.get_alive_survivor_ids():
		if sid == away_id:
			continue
		stay_ids.append(sid)
		var st := run_state.get_survivor_state(sid)
		var agent := session.get_survivor(sid) if away_id == &"" else null
		var dname: String = agent.display_name if is_instance_valid(agent) else ShelterLayoutConfig.get_survivor_display_name(sid)
		var assignment := StringName(assignments.get(sid, &"sleep_floor"))
		if away_id != &"" and assignment == &"scavenge":
			assignment = &"sleep_floor"
		report.append(st.apply_overnight(assignment, dname))
		if not fallen_name.is_empty():
			st.mood = clampf(st.mood - 18.0, 0.0, 100.0)
			report.append("【悲痛】得知%s再也没有回来，%s陷入了深深的绝望与哀痛。" % [fallen_name, dname])
		session.survival_stats_changed.emit(sid)
	return stay_ids


func settle_temperature(report: Array[String], stay_ids: Array[StringName]) -> void:
	var overnight_temp: float = run_state.get_indoor_temperature()
	var had_lit_heater: bool = not run_state.get_lit_heater_fuels().is_empty()
	var was_cold_wave: bool = run_state.is_cold_wave_day()

	# 1. Cold sickness risk when indoor temp < 10°C
	if overnight_temp < ShelterConstants.COLD_DANGER_TEMP_C:
		var chilled_names: Array[String] = []
		for sid in stay_ids:
			var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
			if st != null and st.apply_overnight_cold(overnight_temp):
				chilled_names.append(ShelterLayoutConfig.get_survivor_display_name(sid))
				session.survival_stats_changed.emit(sid)
		if not chilled_names.is_empty():
			report.append("【严寒侵袭】昨晚室内气温低至 +%d°C（低于 10°C），%s受寒导致病情加重！请尽快生起简易暖炉或封堵墙洞。" % [
				int(round(overnight_temp)), "、".join(chilled_names)
			])
	elif was_cold_wave and had_lit_heater:
		report.append("【暖炉供暖】简易暖炉彻夜燃烧，将室内温度维持在 +%d°C，庇护所平安抵御了室外寒潮。" % int(round(overnight_temp)))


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
		session.inventory_changed.emit()
		session.survival_stats_changed.emit(survivor_id)
		var agent: Node = session.get_survivor(survivor_id)
		if is_instance_valid(agent) and agent is Node3D:
			session.emit_toast((agent as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "%s%s" % [agent.display_name, res["summary"]], true)
	return res
