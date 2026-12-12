extends VBoxContainer


func clear_rows() -> void:
	DynamicControls.clear(%Reports)
	$Scroll.scroll_vertical = 0


func refresh(run: RunState, report_lines: Array[String]) -> void:
	%Summary.visible = run != null
	$Divider.visible = run != null
	for line in report_lines:
		%Reports.add_child(ChalkIcons.make_note(line, _mark_for(line)))

	if run == null:
		return
	var summary_parts: Array[String] = []
	for sid in run.get_roster_ids():
		var st := run.get_survivor_state(sid)
		if st == null:
			continue
		var dname := ShelterLayoutConfig.get_survivor_display_name(sid)
		if not st.is_alive:
			summary_parts.append("%s    已阵亡  ·  %s" % [dname, st.death_note])
		else:
			summary_parts.append("%s    %s  ·  %s  ·  %s  ·  %s" % [
				dname, st.get_hunger_tier(), st.get_fatigue_tier(), st.get_health_tier(), st.get_mood_tier()
			])
	%Summary.text = "\n".join(summary_parts)


func _mark_for(line: String) -> Color:
	if line.contains("严寒侵袭") or line.contains("寒潮降临"):
		return ChalkIcons.COLD
	for warning in ["遭窃", "未能及时撤离", "阵亡", "良心谴责", "悲痛", "战伤"]:
		if line.contains(warning):
			return ChalkIcons.DANGER
	for good in ["暖炉供暖", "助人归来", "停火", "战局缓和"]:
		if line.contains(good):
			return ChalkIcons.GOOD
	if line.contains("拾荒收获"):
		return ChalkIcons.ACCENT
	return Color(ChalkIcons.MUTED, 0.52)
