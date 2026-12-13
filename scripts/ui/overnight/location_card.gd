extends PanelContainer

signal chosen(location_id: StringName)
var _pressed_inside := false
var _origin := Vector2.ZERO


func configure(loc: Dictionary, summary: Dictionary, selected: bool) -> void:
	%Title.text = String(loc["name"])
	var panel := get_theme_stylebox("panel") as StyleBoxFlat
	if selected:
		panel.bg_color = Color(ChalkIcons.ACCENT, 0.07)
		panel.border_color = ChalkIcons.ACCENT
		panel.border_width_bottom = 0
		panel.border_width_left = 3
		%Select.text = "✓ 已选定"
		%Select.disabled = true
		%Select.add_theme_color_override("font_disabled_color", ChalkIcons.ACCENT)
	else:
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
	%Select.pressed.connect(chosen.emit.bind(loc["id"]))

	# Keep risk, main supplies and visit status visible for every location.
	# Only the selected destination needs the long scouting report.
	var danger_tier := int(loc.get("danger_tier", 0))
	var risk := ChalkIcons.GOOD if danger_tier == 0 else (ChalkIcons.ACCENT if danger_tier == 1 else ChalkIcons.DANGER)
	var visited := bool(summary.get("visited", false))
	var visit_text := "已探索" if visited else "尚未探索"
	var danger := String(loc.get("danger_label", ""))
	%Danger.text = danger if selected else "%s  ·  %s" % [danger.get_slice(" · ", 0), visit_text]
	%Danger.add_theme_color_override("font_color", risk)
	%LootBias.text = String(loc["loot_bias"])
	%Subtitle.visible = selected
	%Description.visible = selected
	%Progress.visible = selected
	if not selected:
		return
	%Subtitle.text = String(loc["subtitle"])
	%Description.text = String(loc["description"])
	var hint := CountyStories.hint(loc.id, summary.get("letter_choice", ""))
	if not hint.is_empty():
		%Description.text += "\n" + hint

	var alive_npcs := int(summary.get("alive_npcs", 0))
	var threat_note := "  ·  还有 %d 人" % alive_npcs if alive_npcs > 0 else ("  ·  现已无人" if visited and danger_tier > 0 else "")
	if summary.has("infected"):
		threat_note = "  ·  另有 %d 人" % alive_npcs if alive_npcs else ""
	var remaining := int(summary.get("remaining_items", 0))
	var locked := int(summary.get("remaining_locked", 0))
	var status: String
	if not visited:
		status = "%d 处点位（%d 处上锁）" % [int(summary.get("total_props", 0)), locked]
	elif remaining <= 0 and locked <= 0:
		status = "物资已搜刮殆尽"
	else:
		status = "剩余 %d 处物资（%d 件） · 未开锁 %d 处" % [int(summary.get("remaining_containers", 0)), remaining, locked]
	%Progress.text = "%s  ·  %s%s" % [visit_text, status, threat_note]
	%Progress.add_theme_color_override("font_color", ChalkIcons.GOOD if visited else ChalkIcons.ACCENT)


func _gui_input(event: InputEvent) -> void:
	if %Select.disabled:
		return
	if event is InputEventMouseMotion and _origin.distance_to(event.position) > 10.0:
		_pressed_inside = false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed_inside = true
			_origin = event.position
		elif _pressed_inside and Rect2(Vector2.ZERO, size).has_point(event.position):
			_pressed_inside = false
			accept_event()
			%Select.pressed.emit()
