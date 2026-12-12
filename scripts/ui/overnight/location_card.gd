extends PanelContainer

signal chosen(location_id: StringName)


func configure(loc: Dictionary, summary: Dictionary, selected: bool) -> void:
	%Title.text = String(loc["name"])
	if selected:
		var panel := get_theme_stylebox("panel") as StyleBoxFlat
		panel.bg_color = Color(0.16, 0.14, 0.12, 0.94)
		panel.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
		panel.set_border_width_all(2)
		%Title.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
		%Select.text = "已选定"
		%Select.disabled = true
	%Select.pressed.connect(chosen.emit.bind(loc["id"]))
	var danger_tier := int(loc.get("danger_tier", 0))
	var danger_col := Color(0.62, 0.84, 0.68) if danger_tier == 0 else (
		ShelterConstants.COLOR_ACCENT_ORANGE if danger_tier == 1 else ShelterConstants.COLOR_DANGER_RED
	)
	%Danger.text = "%s  ·  %s" % [String(loc["subtitle"]), String(loc.get("danger_label", ""))]
	%Danger.add_theme_color_override("font_color", danger_col)
	%LootBias.text = String(loc["loot_bias"])
	%Description.text = String(loc["description"])

	var alive_npcs: int = int(summary.get("alive_npcs", 0))
	var threat_note: String = " · 存活人员 %d 名" % alive_npcs if alive_npcs > 0 else (" · 威胁已肃清" if danger_tier > 0 else "")
	var status_text: String
	if not bool(summary.get("visited", false)):
		status_text = "探索状态：尚未探索 · %d 处点位（%d 处上锁）%s" % [int(summary.get("total_props", 0)), int(summary.get("remaining_locked", 0)), threat_note]
	elif int(summary.get("remaining_items", 0)) <= 0 and int(summary.get("remaining_locked", 0)) <= 0:
		status_text = "探索状态：已探索 · 物资已搜刮殆尽%s" % threat_note
	else:
		status_text = "探索状态：已探索 · 剩余有物资点位 %d 处（%d 件）· 未开锁 %d 处%s" % [
			int(summary.get("remaining_containers", 0)),
			int(summary.get("remaining_items", 0)),
			int(summary.get("remaining_locked", 0)),
			threat_note,
		]

	%Progress.text = status_text
	%Progress.add_theme_color_override("font_color",
		Color(0.78, 0.86, 0.78) if bool(summary.get("visited", false)) else Color(0.94, 0.70, 0.42)
	)
