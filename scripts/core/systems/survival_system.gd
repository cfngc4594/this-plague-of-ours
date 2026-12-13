class_name SurvivalSystem
extends RefCounted

const CONSUMPTION_POSE := &"shelter_consumption_pose"
const ITEM_NOTES := {
	&"bandage": "新换的绷带干干净净，终于能透口气了。",
	&"meds": "药片是苦的，吞了两次才咽下去。",
	&"cooked_food": "端起热饭，先捧在手里暖了一会儿。",
	&"dumplings": "盘里剩的那只破皮饺子，我拿醋蘸着吃了。",
	&"porridge": "小米粥熬出了米油，刮到碗底也没舍得剩。",
	&"bread": "烙饼掰开的时候，焦边掉了一桌子。",
	&"noodles": "一碗面片汤下肚，鼻尖都冒汗了。",
	&"hot_tea": "缸沿磕掉了一块瓷。花茶还是老味道。",
	&"stew": "闻见楼道里的酸菜味，恍惚以为快过年了。",
}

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
	var quilts := run_state.get_item_count(&"quilt")
	for sid in run_state.get_alive_survivor_ids():
		var st := run_state.get_survivor_state(sid)
		if sid == away_id:
			var place := ScavengeLocationDatabase.get_location(session.active_location_id)
			var location := String(place.get("name", "外面"))
			st.add_journal_entry(run_state.day, "从%s回来了。进门前，我把鞋底的泥蹭了又蹭。" % location)
			session.survival_stats_changed.emit(sid)
			continue
		stay_ids.append(sid)
		var agent := session.get_survivor(sid) if away_id == &"" else null
		var dname: String = agent.display_name if is_instance_valid(agent) else ShelterLayoutConfig.get_survivor_display_name(sid)
		var assignment := StringName(assignments.get(sid, &"sleep_floor"))
		if away_id != &"" and assignment == &"scavenge":
			assignment = &"sleep_floor"
		var covered := assignment == &"sleep_floor" and quilts > 0
		if covered:
			quilts -= 1
		report.append(st.apply_overnight(assignment, dname, covered))
		if not fallen_name.is_empty():
			st.add_journal_entry(run_state.day, "听到%s的消息时，我还在给大家数碗。少了一只。" % fallen_name)
			st.mood = clampf(st.mood - 18.0, 0.0, 100.0)
			report.append("【悲痛】得知%s再也没有回来，%s陷入了深深的绝望与哀痛。" % [fallen_name, dname])
		elif assignment == &"guard":
			st.add_journal_entry(run_state.day, "今晚轮到我守夜。屋子里每一声响动都听得清。")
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
				st.add_journal_entry(run_state.day, "天快亮时冻醒了。裹紧外套还是发冷。")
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
		st.add_journal_entry(run_state.day, ITEM_NOTES.get(item_id, ""))
		session.inventory_changed.emit()
		session.survival_stats_changed.emit(survivor_id)
		var agent: Node = session.get_survivor(survivor_id)
		if is_instance_valid(agent) and agent is Node3D:
			# A modal may still be open. The actor consumes this cue once play resumes.
			# Keep the autoload independent of the 3D actor class. Its door
			# and material scripts would otherwise load the autoload in turn.
			if not session.is_night_scavenge_active() and agent.has_method("is_busy") and not agent.is_busy():
				agent.set_meta(CONSUMPTION_POSE, item_id)
			session.emit_toast((agent as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "%s%s" % [agent.display_name, res["summary"]], true)
	return res
