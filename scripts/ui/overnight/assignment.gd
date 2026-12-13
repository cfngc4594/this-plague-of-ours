extends VBoxContainer

signal role_picked(survivor_id: StringName, role: StringName)
signal treat_requested(survivor_id: StringName)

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
		row.treat_requested.connect(treat_requested.emit)

	if run != null:
		for dsid in run.get_roster_ids():
			var dst: SurvivorSurvivalState = run.get_survivor_state(dsid)
			if dst != null and not dst.is_alive:
				var dead_lbl := Label.new()
				dead_lbl.text = "† %s（已阵亡 · %s）" % [ShelterLayoutConfig.get_survivor_config(dsid).get("display_name", String(dsid)), dst.death_note]
				if dst.history.has("turned_day"):
					dead_lbl.text = dst.death_note
				dead_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				dead_lbl.theme_type_variation = &"Caption"
				dead_lbl.add_theme_color_override("font_color", ChalkIcons.DANGER)
				%Roster.add_child(dead_lbl)

	var patched_n: int = run.get_patched_breach_count() if run != null else 0
	var total_b: int = ShelterLayoutConfig.get_wall_breaches().size()
	var def_score: int = run.get_defense_score(guarded) if run != null else 25
	var in_temp: float = run.get_indoor_temperature() if run != null else 15.0
	var cold_warn: bool = in_temp < ShelterConstants.COLD_DANGER_TEMP_C
	$Conditions/House.set_icon(&"wall_breach")
	%Score.text = "防卫评分  %d / 100    ·    已补墙洞  %d / %d" % [def_score, patched_n, total_b]
	%Guard.text = "今晚有人守夜" if guarded else "无人守夜，仓库有遭窃风险"
	if run and run.outbreak:
		%Score.text = "单元门 %d 格   ·   守楼 %d / 100" % [run.entrance().remaining, def_score]
		%Guard.text = "有人守夜，能提前避开" if guarded else "无人守夜，破门后容易受伤"
		if not guarded and assignments.values().has(&"guard"):
			%Guard.text = "守夜的人撑不到天亮，先用药或换人"
	%Guard.add_theme_color_override("font_color", ChalkIcons.GOOD if guarded else ChalkIcons.ACCENT)

	$Conditions/Thermometer.set_icon(&"thermometer")
	%Temperature.text = "室内温度  %+d°C" % roundi(in_temp)
	if run and run.get_item_count(&"quilt") > 0:
		%Temperature.text += "  ·  棉被 %d 床" % run.get_item_count(&"quilt")
	%Warning.text = "气温过低，容易受寒生病" if cold_warn else "保暖良好"
	%Warning.add_theme_color_override("font_color", ChalkIcons.COLD if cold_warn else ChalkIcons.MUTED)
