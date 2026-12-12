extends VBoxContainer


func clear_rows() -> void:
	DynamicControls.clear(%Reports)
	$Scroll.scroll_vertical = 0


func refresh(run: RunState, report_lines: Array[String]) -> void:
	%Summary.visible = run != null
	for line in report_lines:
		var row := PanelContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		var is_warn: bool = line.contains("遭窃") or line.contains("未能及时撤离") or line.contains("阵亡") or line.contains("良心谴责") or line.contains("悲痛") or line.contains("战伤") or line.contains("严寒侵袭") or line.contains("寒潮降临")
		var is_loot: bool = line.contains("拾荒收获") or line.contains("暖炉供暖") or line.contains("助人归来") or line.contains("停火") or line.contains("战局缓和")
		sb.bg_color = Color(0.18, 0.09, 0.09, 0.90) if is_warn else (Color(0.12, 0.13, 0.11, 0.88) if is_loot else Color(0.11, 0.115, 0.125, 0.85))
		sb.border_color = ShelterConstants.COLOR_DANGER_RED if is_warn else (ShelterConstants.COLOR_ACCENT_ORANGE if is_loot else Color(0.75, 0.74, 0.70, 0.25))
		sb.set_border_width_all(1)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		row.add_theme_stylebox_override("panel", sb)

		var lbl := Label.new()
		lbl.text = "• %s" % line
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.90))
		row.add_child(lbl)
		%Reports.add_child(row)

	if run != null:
		var summary_parts: Array[String] = []
		for sid in run.get_roster_ids():
			var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(sid)
			var dname: String = String(cfg.get("display_name", String(sid)))
			var st: SurvivorSurvivalState = run.get_survivor_state(sid)
			if st != null:
				if not st.is_alive:
					summary_parts.append("%s（已阵亡 · %s）" % [dname, st.death_note])
				else:
					summary_parts.append("%s（饥饿:%s / 疲劳:%s / 健康:%s / 心情:%s）" % [
						dname,
						st.get_hunger_tier(), st.get_fatigue_tier(), st.get_health_tier(), st.get_mood_tier()
					])
		%Summary.text = "\n".join(summary_parts)
