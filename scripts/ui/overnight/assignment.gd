extends VBoxContainer

signal role_picked(survivor_id: StringName, role: StringName)

const ROW: PackedScene = preload("res://scenes/ui/overnight/assignment_row.tscn")


func clear_rows() -> void:
	DynamicControls.clear(%Roster)
	$Scroll.scroll_vertical = 0


func refresh(assignments: Dictionary, beds_full: bool, guarded: bool) -> void:
	var run := GameState.run_state
	for agent in GameState.get_all_survivors():
		if not agent is SurvivorAgent:
			continue
		var sid: StringName = agent.survivor_id
		var row := ROW.instantiate()
		%Roster.add_child(row)
		row.configure(agent, run.get_survivor_state(sid), assignments.get(sid, &"sleep_floor"), beds_full)
		row.role_picked.connect(role_picked.emit)

	if run != null:
		for dsid in run.get_roster_ids():
			var dst: SurvivorSurvivalState = run.get_survivor_state(dsid)
			if dst != null and not dst.is_alive:
				var dead_lbl := Label.new()
				dead_lbl.text = "† %s（已阵亡 · %s）" % [ShelterLayoutConfig.get_survivor_config(dsid).get("display_name", String(dsid)), dst.death_note]
				dead_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				dead_lbl.add_theme_font_size_override("font_size", 11)
				dead_lbl.add_theme_color_override("font_color", Color(0.68, 0.42, 0.40))
				%Roster.add_child(dead_lbl)

	var gsb := $Guard.get_theme_stylebox("panel") as StyleBoxFlat
	var patched_n: int = run.get_patched_breach_count() if run != null else 0
	var total_b: int = ShelterLayoutConfig.get_wall_breaches().size()
	var def_score: int = run.get_defense_score(guarded) if run != null else 25
	var in_temp: float = run.get_indoor_temperature() if run != null else 15.0
	var cold_warn: bool = in_temp < ShelterConstants.COLD_DANGER_TEMP_C
	gsb.bg_color = Color(0.16, 0.10, 0.09, 0.84) if (cold_warn or not guarded) else Color(0.09, 0.12, 0.10, 0.80)
	gsb.border_color = ShelterConstants.COLOR_COLD_BLUE if cold_warn else (Color(0.55, 0.74, 0.58, 0.45) if guarded else ShelterConstants.COLOR_ACCENT_ORANGE)
	var def_text: String = "庇护所防卫评分：%d/100（已封堵墙洞 %d/%d · %s）" % [
		def_score, patched_n, total_b, "有人守夜" if guarded else "无人守夜，存在遭窃风险"
	]
	var temp_text: String = "  |  当前室内气温：+%d°C%s" % [
		int(round(in_temp)),
		"（过低！过夜极易受寒生病）" if cold_warn else "（保暖良好）"
	]
	%Defense.text = def_text + temp_text
	%Defense.add_theme_color_override("font_color", Color(0.76, 0.90, 1.0) if cold_warn else (Color(0.84, 0.92, 0.84) if guarded else Color(0.96, 0.74, 0.46)))
