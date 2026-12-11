class_name EpiloguePanel
extends Control

## Postwar Epilogue & Polaroid Photo Wall Memoir modeled directly on ref_06_epilogue_cards.jpg.
## - Displays 2 or 3 tilted high-contrast B&W Polaroid character cards across the upper stage
## - Dark charcoal narrative plate with dynamically generated per-survivor postwar destinies
##   & full-run summary metrics
## - Victory offers BOTH "进入无尽生存模式" and "开启新的一局 (12天/6天)";
##   Defeat offers "开启新的一局 (12天/6天)".

signal new_run_requested(target_days: int)
signal endless_mode_requested()

var _is_open: bool = false
var _is_victory: bool = false

var _modal_shell: VBoxContainer
var _polaroid_row: HBoxContainer
var _headline_lbl: Label
var _story_box: VBoxContainer
var _stats_lbl: Label
var _endless_btn: Button
var _new_12_btn: Button
var _new_6_btn: Button


func setup() -> void:
	name = "EpiloguePanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.012, 0.014, 0.018, 0.92)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_modal_shell = VBoxContainer.new()
	_modal_shell.custom_minimum_size = Vector2(960.0, 620.0)
	_modal_shell.add_theme_constant_override("separation", 10)
	_modal_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_modal_shell)

	# 1. Top Polaroid photo strip (tilted weathered B&W character cards, ref_06 anchor!)
	_polaroid_row = HBoxContainer.new()
	_polaroid_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_polaroid_row.add_theme_constant_override("separation", 22)
	_polaroid_row.custom_minimum_size = Vector2(0.0, 184.0)
	_polaroid_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_shell.add_child(_polaroid_row)

	# 2. Dark charcoal memoir narrative plate (ref_06 dark translucent card under photos)
	var plate := PanelContainer.new()
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.055, 0.058, 0.066, 0.96)
	psb.border_color = Color(0.84, 0.82, 0.78, 0.42)
	psb.set_border_width_all(2)
	psb.content_margin_left = 24
	psb.content_margin_right = 24
	psb.content_margin_top = 16
	psb.content_margin_bottom = 14
	plate.add_theme_stylebox_override("panel", psb)
	_modal_shell.add_child(plate)

	var pv := VBoxContainer.new()
	pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_theme_constant_override("separation", 10)
	plate.add_child(pv)

	_headline_lbl = Label.new()
	_headline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_headline_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_headline_lbl.add_theme_font_size_override("font_size", 22)
	pv.add_child(_headline_lbl)

	pv.add_child(HSeparator.new())

	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(sc)

	_story_box = VBoxContainer.new()
	_story_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_box.add_theme_constant_override("separation", 10)
	sc.add_child(_story_box)

	pv.add_child(HSeparator.new())

	_stats_lbl = Label.new()
	_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_lbl.add_theme_font_size_override("font_size", 12)
	_stats_lbl.add_theme_color_override("font_color", Color(0.82, 0.80, 0.76))
	pv.add_child(_stats_lbl)

	# 3. Footer Action Buttons
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	_modal_shell.add_child(btn_row)

	_endless_btn = ChalkIcons.make_paper_button("进入无尽生存模式", true, Vector2(210.0, 40.0))
	_endless_btn.pressed.connect(func() -> void:
		close_panel()
		endless_mode_requested.emit()
	)
	btn_row.add_child(_endless_btn)

	_new_12_btn = ChalkIcons.make_paper_button("开启新的一局（12 天标准）", false, Vector2(220.0, 40.0))
	_new_12_btn.pressed.connect(func() -> void:
		close_panel()
		new_run_requested.emit(ShelterConstants.DEFAULT_CEASEFIRE_DAYS)
	)
	btn_row.add_child(_new_12_btn)

	_new_6_btn = ChalkIcons.make_dark_button("开启快速新局（6 天）", Vector2(168.0, 40.0))
	_new_6_btn.pressed.connect(func() -> void:
		close_panel()
		new_run_requested.emit(ShelterConstants.QUICK_CEASEFIRE_DAYS)
	)
	btn_row.add_child(_new_6_btn)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_responsive_size()


func _sync_responsive_size() -> void:
	if _modal_shell == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 10.0 or vp.y <= 10.0:
		return
	_modal_shell.custom_minimum_size = Vector2(
		clampf(vp.x - 64.0, 740.0, 1020.0),
		clampf(vp.y - 42.0, 520.0, 660.0)
	)


func show_epilogue(is_victory: bool, run_state: RunState, extra_report: Array[String] = []) -> void:
	_is_victory = is_victory
	_is_open = true
	visible = true
	AudioManager.set_epilogue_theme_active(true)
	_sync_responsive_size()

	for c in _polaroid_row.get_children():
		c.queue_free()
	for c in _story_box.get_children():
		c.queue_free()

	if run_state == null:
		return

	var summary: Dictionary = run_state.get_run_summary_stats()
	var days_survived: int = int(summary["days_survived"])

	if _is_victory:
		_headline_lbl.text = "战争停火 · 活过围城（坚守 %d 天）" % days_survived
		_headline_lbl.add_theme_color_override("font_color", Color(0.96, 0.88, 0.68))
		_endless_btn.visible = true
	else:
		_headline_lbl.text = "庇护所覆灭 · 漫长黑夜的终结（坚守 %d 天）" % days_survived
		_headline_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_DANGER_RED)
		_endless_btn.visible = false

	# 1. Build tilted B&W Polaroid character cards (ref_06 alternating tilt angles!)
	var roster: Array[StringName] = run_state.get_roster_ids()
	var tilts: Array[float] = [-5.0, 3.2, -3.6, 4.0]
	for i in range(roster.size()):
		var sid: StringName = roster[i]
		var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(sid)
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		var polaroid := _PolaroidPortraitCard.new()
		var dname: String = String(cfg.get("display_name", String(sid)))
		var pstyle: int = int(cfg.get("portrait_style", i % 3))
		var alive: bool = st != null and st.is_alive
		var status_tag: String = "幸存至停火" if (alive and _is_victory) else ("阵亡于第 %d 天" % int(st.history.get("died_day", days_survived)) if st != null else "已失联")
		polaroid.setup(dname, String(cfg.get("subtitle", "")), status_tag, pstyle, alive, tilts[i % tilts.size()], sid)
		_polaroid_row.add_child(polaroid)

	# 2. Opening war epilogue prose
	var intro := Label.new()
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 14)
	intro.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88))
	if _is_victory:
		intro.text = "第 %d 天黎明，连绵不断的炮火终于停歇，广播里传来了正式停火的消息。在断水断粮、严寒袭城与夜间劫掠的夹缝中，你们用双手撑起了一座温暖的庇护所，活着见到了和平的晨光。" % run_state.day
	else:
		intro.text = "第 %d 天黎明，庇护所里再也没有人醒来。风雪穿过寂静的房间，只剩下未燃尽的炭灰与残缺的日记，铭记着他们曾为活下去拼尽全力。" % run_state.day
	_story_box.add_child(intro)

	# 3. Dynamic per-survivor destiny paragraphs + personal deed counts
	for sid in roster:
		var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(sid)
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st == null:
			continue
		var dname: String = String(cfg.get("display_name", String(sid)))

		var entry := PanelContainer.new()
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var esb := StyleBoxFlat.new()
		esb.bg_color = Color(0.10, 0.105, 0.115, 0.84) if st.is_alive else Color(0.15, 0.09, 0.09, 0.86)
		esb.border_color = Color(0.76, 0.74, 0.68, 0.30) if st.is_alive else ShelterConstants.COLOR_DANGER_RED
		esb.set_border_width_all(1)
		esb.content_margin_left = 14
		esb.content_margin_right = 14
		esb.content_margin_top = 8
		esb.content_margin_bottom = 8
		entry.add_theme_stylebox_override("panel", esb)

		var ev := VBoxContainer.new()
		ev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ev.add_theme_constant_override("separation", 4)
		entry.add_child(ev)

		var fate_lbl := Label.new()
		fate_lbl.text = st.build_epilogue_fate_text(dname, days_survived, _is_victory)
		fate_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fate_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fate_lbl.add_theme_font_size_override("font_size", 13)
		fate_lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.90))
		ev.add_child(fate_lbl)

		var deed_lbl := Label.new()
		deed_lbl.text = "经历记录：拾荒 %d 次（带回 %d 件） · 清废墟 %d 处 · 建设施 %d 项 · 封墙洞 %d 处 · 助邻 %d 次 · 交易 %d 次" % [
			st.get_stat("night_scavenges"),
			st.get_stat("items_looted"),
			st.get_stat("rubble_cleared"),
			st.get_stat("facilities_built"),
			st.get_stat("breaches_patched"),
			st.get_stat("neighbors_helped"),
			st.get_stat("trades_done"),
		]
		deed_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		deed_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		deed_lbl.add_theme_font_size_override("font_size", 11)
		deed_lbl.add_theme_color_override("font_color", Color(0.75, 0.74, 0.70))
		ev.add_child(deed_lbl)

		_story_box.add_child(entry)

	if not extra_report.is_empty():
		var last_l := Label.new()
		last_l.text = "终夜摘要：" + "  |  ".join(extra_report)
		last_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		last_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		last_l.add_theme_font_size_override("font_size", 11)
		last_l.add_theme_color_override("font_color", Color(0.68, 0.67, 0.65))
		_story_box.add_child(last_l)

	# 4. Run Totals Bar
	_stats_lbl.text = "全战局总览：坚守 %d 天  |  幸存 %d / %d 人  |  建成设施 %d 座  |  封堵墙洞 %d / %d  |  累计拾荒 %d 次  |  商贸成交 %d 次  |  助邻 %d 次" % [
		days_survived,
		int(summary["alive_count"]),
		int(summary["total_roster"]),
		int(summary["facilities_built"]),
		int(summary["breaches_patched"]),
		ShelterLayoutConfig.get_wall_breaches().size(),
		int(summary["night_scavenges"]),
		int(summary["trades_done"]),
		int(summary["neighbors_helped"]),
	]


func close_panel() -> void:
	_is_open = false
	visible = false
	if AudioManager != null:
		AudioManager.set_epilogue_theme_active(false)


func is_panel_open() -> bool:
	return _is_open


func is_victory_shown() -> bool:
	return _is_open and _is_victory


## Tilted weathered B&W Polaroid photo card (ref_06_epilogue_cards.jpg motif).
class _PolaroidPortraitCard extends Control:
	var _name: String = ""
	var _status: String = ""
	var _style: int = 0
	var _alive: bool = true
	var _portrait_tex: Texture2D = null

	func setup(p_name: String, _p_sub: String, p_status: String, p_style: int, p_alive: bool, tilt_deg: float, p_sid: StringName = &"") -> void:
		_name = p_name
		_status = p_status
		_style = p_style
		_alive = p_alive
		_portrait_tex = ModelLibrary.get_portrait_texture(p_sid)
		if _portrait_tex == null:
			_portrait_tex = ModelLibrary.get_portrait_by_style(p_style)
		custom_minimum_size = Vector2(158.0, 174.0)
		size = Vector2(158.0, 174.0)
		pivot_offset = size * 0.5
		rotation_degrees = tilt_deg
		mouse_filter = Control.MOUSE_FILTER_IGNORE

		var nm := Label.new()
		nm.text = _name
		nm.position = Vector2(8.0, 134.0)
		nm.size = Vector2(142.0, 18.0)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 14)
		nm.add_theme_color_override("font_color", Color(0.10, 0.10, 0.11))
		add_child(nm)

		var st := Label.new()
		st.text = _status
		st.position = Vector2(8.0, 152.0)
		st.size = Vector2(142.0, 16.0)
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st.add_theme_font_size_override("font_size", 10)
		st.add_theme_color_override("font_color", Color(0.24, 0.42, 0.28) if _alive else Color(0.62, 0.18, 0.16))
		add_child(st)

	func _draw() -> void:
		var full := Rect2(Vector2.ZERO, size)
		# Drop shadow
		draw_rect(Rect2(Vector2(4.0, 6.0), size), Color(0.0, 0.0, 0.0, 0.65), true)
		# Polaroid weathered off-white paper border (extra bottom chin for caption!)
		draw_rect(full, ShelterConstants.COLOR_PAPER_WHITE, true)
		var photo := Rect2(Vector2(8.0, 8.0), Vector2(size.x - 16.0, 122.0))
		draw_rect(photo, Color(0.14, 0.145, 0.155, 1.0), true)

		if _portrait_tex != null:
			var tint: Color = Color(0.96, 0.95, 0.92, 1.0) if _alive else Color(0.62, 0.60, 0.60, 0.92)
			var tsz: Vector2 = _portrait_tex.get_size()
			var aspect: float = photo.size.x / maxf(photo.size.y, 1.0)
			var src_w: float = tsz.x
			var src_h: float = minf(tsz.y, src_w / maxf(aspect, 0.1))
			draw_texture_rect_region(_portrait_tex, photo, Rect2(Vector2.ZERO, Vector2(src_w, src_h)), tint)
			for s in range(4):
				var sx: float = photo.position.x + 22.0 + float(s) * 30.0
				draw_line(Vector2(sx, photo.position.y + 4.0), Vector2(sx - 12.0, photo.end.y - 4.0), Color(0.05, 0.05, 0.06, 0.16), 1.0, true)
			if not _alive:
				draw_rect(photo, Color(0.05, 0.02, 0.02, 0.34), true)
				draw_line(photo.position + Vector2(8.0, 8.0), photo.end - Vector2(8.0, 8.0), Color(0.72, 0.20, 0.18, 0.72), 2.4, true)
			return

		# High-contrast B&W portrait silhouette fallback (0=Pavle, 1=Katia, 2=Bruno)
		var cx: float = photo.position.x + photo.size.x * 0.5
		var cy: float = photo.position.y + photo.size.y * 0.54
		var light := Color(0.82, 0.82, 0.80) if _alive else Color(0.56, 0.56, 0.56)
		var mid := Color(0.48, 0.48, 0.47) if _alive else Color(0.32, 0.32, 0.32)
		var dark := Color(0.10, 0.10, 0.11)

		var sh := PackedVector2Array([
			Vector2(cx - 52.0, photo.end.y),
			Vector2(cx - 38.0, cy + 26.0),
			Vector2(cx - 12.0, cy + 18.0),
			Vector2(cx + 12.0, cy + 18.0),
			Vector2(cx + 38.0, cy + 26.0),
			Vector2(cx + 52.0, photo.end.y),
		])
		draw_colored_polygon(sh, dark)
		draw_rect(Rect2(Vector2(cx - 10.0, cy + 8.0), Vector2(20.0, 18.0)), mid)

		if _style == 1:
			# Katia: long hair silhouette
			draw_rect(Rect2(Vector2(cx - 34.0, cy - 34.0), Vector2(68.0, 84.0)), dark)
			var face := PackedVector2Array([
				Vector2(cx - 20.0, cy - 28.0), Vector2(cx + 20.0, cy - 28.0),
				Vector2(cx + 22.0, cy - 2.0), Vector2(cx + 13.0, cy + 17.0),
				Vector2(cx, cy + 22.0), Vector2(cx - 13.0, cy + 17.0), Vector2(cx - 22.0, cy - 2.0),
			])
			draw_colored_polygon(face, light)
			var bangs := PackedVector2Array([
				Vector2(cx - 28.0, cy - 36.0), Vector2(cx + 26.0, cy - 36.0),
				Vector2(cx + 22.0, cy - 16.0), Vector2(cx + 2.0, cy - 24.0), Vector2(cx - 22.0, cy - 12.0),
			])
			draw_colored_polygon(bangs, dark)
		elif _style == 2:
			# Bruno (ref_06 middle portrait!): glasses + full beard!
			var face := PackedVector2Array([
				Vector2(cx - 23.0, cy - 30.0), Vector2(cx + 23.0, cy - 30.0),
				Vector2(cx + 25.0, cy - 2.0), Vector2(cx + 18.0, cy + 18.0),
				Vector2(cx, cy + 25.0), Vector2(cx - 18.0, cy + 18.0), Vector2(cx - 25.0, cy - 2.0),
			])
			draw_colored_polygon(face, light)
			var hair := PackedVector2Array([
				Vector2(cx - 25.0, cy - 14.0), Vector2(cx - 23.0, cy - 38.0),
				Vector2(cx + 22.0, cy - 38.0), Vector2(cx + 25.0, cy - 16.0),
				Vector2(cx + 16.0, cy - 24.0), Vector2(cx - 16.0, cy - 24.0),
			])
			draw_colored_polygon(hair, dark)
			# Full beard
			var beard := PackedVector2Array([
				Vector2(cx - 23.0, cy + 2.0), Vector2(cx - 12.0, cy + 10.0),
				Vector2(cx + 12.0, cy + 10.0), Vector2(cx + 23.0, cy + 2.0),
				Vector2(cx + 18.0, cy + 22.0), Vector2(cx, cy + 28.0), Vector2(cx - 18.0, cy + 22.0),
			])
			draw_colored_polygon(beard, dark)
			# Glasses frames
			draw_rect(Rect2(Vector2(cx - 19.0, cy - 11.0), Vector2(15.0, 9.0)), dark, false, 1.8)
			draw_rect(Rect2(Vector2(cx + 4.0, cy - 11.0), Vector2(15.0, 9.0)), dark, false, 1.8)
			draw_line(Vector2(cx - 4.0, cy - 7.0), Vector2(cx + 4.0, cy - 7.0), dark, 1.6)
		else:
			# Pavle: short buzz/angular jawline
			var face := PackedVector2Array([
				Vector2(cx - 22.0, cy - 30.0), Vector2(cx + 22.0, cy - 30.0),
				Vector2(cx + 24.0, cy - 4.0), Vector2(cx + 17.0, cy + 16.0),
				Vector2(cx, cy + 22.0), Vector2(cx - 17.0, cy + 16.0), Vector2(cx - 24.0, cy - 4.0),
			])
			draw_colored_polygon(face, light)
			var hair := PackedVector2Array([
				Vector2(cx - 24.0, cy - 16.0), Vector2(cx - 21.0, cy - 38.0),
				Vector2(cx + 19.0, cy - 38.0), Vector2(cx + 24.0, cy - 18.0),
				Vector2(cx + 16.0, cy - 25.0), Vector2(cx - 15.0, cy - 25.0),
			])
			draw_colored_polygon(hair, dark)

		# Eyes & brow
		draw_rect(Rect2(Vector2(cx - 13.0, cy - 8.0), Vector2(7.0, 3.0)), dark)
		draw_rect(Rect2(Vector2(cx + 6.0, cy - 8.0), Vector2(7.0, 3.0)), dark)
		draw_line(Vector2(cx, cy - 4.0), Vector2(cx - 1.5, cy + 5.0), mid, 1.6, true)

		# Subtle film grain scratches & fallen cross overlay if deceased
		for s in range(5):
			var sx: float = photo.position.x + 18.0 + float(s) * 26.0
			draw_line(Vector2(sx, photo.position.y + 4.0), Vector2(sx - 18.0, photo.end.y - 4.0), Color(0.05, 0.05, 0.06, 0.22), 1.0, true)
		if not _alive:
			draw_rect(photo, Color(0.04, 0.02, 0.02, 0.36), true)
			draw_line(photo.position + Vector2(8.0, 8.0), photo.end - Vector2(8.0, 8.0), Color(0.72, 0.20, 0.18, 0.72), 2.4, true)
