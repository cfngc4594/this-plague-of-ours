class_name OvernightPanel
extends Control

## Four-stage End-of-Day Overnight Prep, City Map, Backpack Packing & Morning Summary modal.
## Uses fully responsive container flow layouts (zero hardcoded card/button pixel offsets)
## so 1280x720 and HiDPI screens never clip cards or misalign bottom action buttons.

signal overnight_confirmed(assignments: Dictionary)
signal night_scavenge_started(scavenger_id: StringName, location_id: StringName, assignments: Dictionary, packed_backpack: BackpackInventory)
signal morning_continued()
signal restart_game_requested()

enum Stage {
	ASSIGN = 0,
	CITY_MAP = 1,
	PACKING = 2,
	MORNING = 3,
	GAME_OVER = 4,
	VICTORY = 5,
}

var epilogue_panel: EpiloguePanel = null

var _is_open: bool = false
var _stage: Stage = Stage.ASSIGN
var _forced_by_clock: bool = false
var _assignments: Dictionary = {} # StringName -> StringName (&"sleep_bed", &"sleep_floor", &"guard", &"scavenge")
var _selected_location_id: StringName = &"abandoned_house"
var _packing_backpack: BackpackInventory = BackpackInventory.new()
var _packing_feedback: String = ""

var _modal_shell: VBoxContainer
var _card: PanelContainer
var _title_lbl: Label
var _sub_lbl: Label
var _content_root: VBoxContainer
var _back_btn: Button
var _confirm_btn: Button


func setup() -> void:
	name = "OvernightPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.015, 0.018, 0.024, 0.86)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Responsive outer vertical flow: Chalkboard Card (expand) + Action Buttons Row (natural footer)
	_modal_shell = VBoxContainer.new()
	_modal_shell.custom_minimum_size = Vector2(980.0, 580.0)
	_modal_shell.add_theme_constant_override("separation", 14)
	_modal_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_modal_shell)

	_card = ChalkIcons.make_chalk_board_panel(6.5, 26, 20)
	_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_shell.add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	_card.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	vbox.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.add_theme_font_size_override("font_size", 12)
	_sub_lbl.add_theme_color_override("font_color", Color(0.80, 0.79, 0.76))
	vbox.add_child(_sub_lbl)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	_content_root = VBoxContainer.new()
	_content_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_root.add_theme_constant_override("separation", 10)
	vbox.add_child(_content_root)

	# Naturally positioned bottom button bar inside the VBoxContainer flow
	var btn_row := HBoxContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 24)
	_modal_shell.add_child(btn_row)

	_back_btn = ChalkIcons.make_paper_button("返回白天", false, Vector2(168.0, 40.0))
	_back_btn.pressed.connect(_on_back_pressed)
	btn_row.add_child(_back_btn)

	_confirm_btn = ChalkIcons.make_paper_button("确认过夜", true, Vector2(220.0, 40.0))
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	btn_row.add_child(_confirm_btn)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_responsive_size()


func _sync_responsive_size() -> void:
	if _modal_shell == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 10.0 or vp.y <= 10.0:
		return
	var target_w: float = clampf(vp.x - 72.0, 680.0, 1020.0)
	var target_h: float = clampf(vp.y - 56.0, 460.0, 620.0)
	_modal_shell.custom_minimum_size = Vector2(target_w, target_h)


func open_assignment(forced_by_clock: bool) -> void:
	_return_all_packed_items_to_warehouse()
	_forced_by_clock = forced_by_clock
	_stage = Stage.ASSIGN
	_is_open = true
	visible = true
	_sync_responsive_size()

	# Smart default assignment: allocate available beds to most fatigued survivors first
	_assignments.clear()
	var beds_left: int = GameState.run_state.count_facilities(&"bed") if GameState.run_state != null else 0
	var survivors: Array[Node] = GameState.get_all_survivors()
	survivors.sort_custom(func(a: Node, b: Node) -> bool:
		var sa: SurvivorSurvivalState = GameState.run_state.get_survivor_state(a.survivor_id)
		var sb: SurvivorSurvivalState = GameState.run_state.get_survivor_state(b.survivor_id)
		var fa: float = sa.fatigue if sa != null else 0.0
		var fb: float = sb.fatigue if sb != null else 0.0
		return fa > fb
	)
	for s in survivors:
		if beds_left > 0:
			_assignments[s.survivor_id] = &"sleep_bed"
			beds_left -= 1
		else:
			_assignments[s.survivor_id] = &"sleep_floor"

	_render_current_stage()


func show_morning_report(day_num: int, report_lines: Array[String]) -> void:
	if GameState.run_state != null and not GameState.run_state.has_any_alive_survivor():
		show_game_over_memorial(day_num, report_lines)
		return
	if GameState.run_state != null and GameState.run_state.is_victory_reached():
		show_victory_epilogue(day_num, report_lines)
		return

	if epilogue_panel != null:
		epilogue_panel.close_panel()
	_stage = Stage.MORNING
	_is_open = true
	visible = true
	_sync_responsive_size()

	_title_lbl.text = "DAY %d 黎明  ·  清晨摘要" % day_num
	_sub_lbl.text = "漫长的夜晚过去了。庇护所设施、气温状态、新带回物资与拾荒地点进度均已持久保存并自动存档。"
	_back_btn.visible = false
	_confirm_btn.text = "开始第 %d 天" % day_num
	_confirm_btn.disabled = false

	_clear_content()

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content_root.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(list_vbox)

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
		list_vbox.add_child(row)

	if GameState.run_state != null:
		var summary_parts: Array[String] = []
		for sid in GameState.run_state.get_roster_ids():
			var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(sid)
			var dname: String = String(cfg.get("display_name", String(sid)))
			var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(sid)
			if st != null:
				if not st.is_alive:
					summary_parts.append("%s（已阵亡 · %s）" % [dname, st.death_note])
				else:
					summary_parts.append("%s（饥饿:%s / 疲劳:%s / 健康:%s / 心情:%s）" % [
						dname,
						st.get_hunger_tier(), st.get_fatigue_tier(), st.get_health_tier(), st.get_mood_tier()
					])
		var st_lbl := Label.new()
		st_lbl.text = "\n".join(summary_parts)
		st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st_lbl.add_theme_font_size_override("font_size", 12)
		st_lbl.add_theme_color_override("font_color", Color(0.78, 0.77, 0.74))
		_content_root.add_child(st_lbl)


## Somber monochrome Polaroid Epilogue shown when all shelter survivors have perished (ref_06 motif).
func show_game_over_memorial(day_num: int, report_lines: Array[String]) -> void:
	_stage = Stage.GAME_OVER
	_is_open = true
	if epilogue_panel != null and GameState.run_state != null:
		visible = false
		epilogue_panel.show_epilogue(false, GameState.run_state, report_lines)
		return

	visible = true
	_sync_responsive_size()
	_title_lbl.text = "结局摘要  ·  全员阵亡（坚守至第 %d 天）" % maxi(day_num - 1, 1)
	_sub_lbl.text = "在残酷的围城之夜中，庇护所的所有幸存者均已离世。你可以点击下方按钮重新开始一段新的求生历程。"
	_back_btn.visible = false
	_confirm_btn.text = "重新开始新档案  NEW RUN"
	_confirm_btn.disabled = false
	_clear_content()


## Victory Polaroid Photo Wall Memoir shown upon surviving past the ceasefire target day (ref_06 motif).
func show_victory_epilogue(day_num: int, report_lines: Array[String]) -> void:
	_stage = Stage.VICTORY
	_is_open = true
	if epilogue_panel != null and GameState.run_state != null:
		visible = false
		epilogue_panel.show_epilogue(true, GameState.run_state, report_lines)
		return

	visible = true
	_sync_responsive_size()
	_title_lbl.text = "战争停火 · 胜利结局（第 %d 天黎明）" % day_num
	_sub_lbl.text = "你们熬过了漫长的围城岁月，迎来了停火的曙光。"
	_back_btn.visible = false
	_confirm_btn.text = "开启新的一局  NEW RUN"
	_confirm_btn.disabled = false
	_clear_content()


func close_panel() -> void:
	_return_all_packed_items_to_warehouse()
	_is_open = false
	visible = false
	if epilogue_panel != null:
		epilogue_panel.close_panel()


func is_panel_open() -> bool:
	return _is_open


func get_selected_scavenger_id() -> StringName:
	for sid in _assignments.keys():
		if _assignments[sid] == &"scavenge":
			return sid
	return &""


func _count_assigned_beds() -> int:
	var n: int = 0
	for sid in _assignments.keys():
		if _assignments[sid] == &"sleep_bed":
			n += 1
	return n


func _has_any_guard() -> bool:
	for sid in _assignments.keys():
		if _assignments[sid] == &"guard":
			return true
	return false


func _get_survivor_backpack_capacity(survivor_id: StringName) -> int:
	var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(survivor_id)
	if not cfg.is_empty():
		return int(cfg.get("backpack_slots", ShelterConstants.DEFAULT_BACKPACK_SLOTS))
	return ShelterConstants.DEFAULT_BACKPACK_SLOTS


func _get_survivor_name(survivor_id: StringName) -> String:
	var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(survivor_id)
	if not cfg.is_empty():
		return String(cfg["display_name"])
	return String(survivor_id)


func _clear_content() -> void:
	for c in _content_root.get_children():
		c.queue_free()


func _render_current_stage() -> void:
	match _stage:
		Stage.ASSIGN:
			_render_assignment_stage()
		Stage.CITY_MAP:
			_render_city_map_stage()
		Stage.PACKING:
			_render_packing_stage()


# ---- STAGE 0: Overnight Survivor Assignment ----

func _render_assignment_stage() -> void:
	var cur_day: int = GameState.run_state.day if GameState.run_state != null else 1
	var bed_cap: int = GameState.run_state.count_facilities(&"bed") if GameState.run_state != null else 0
	var used_beds: int = _count_assigned_beds()
	var scav_id: StringName = get_selected_scavenger_id()

	_title_lbl.text = "DAY %d 夜幕降临  ·  过夜安排" % cur_day
	_sub_lbl.text = "为每位幸存者安排今晚去向（每晚最多派 1 人外出拾荒 · 可用床位：%d / %d）。" % [used_beds, bed_cap]
	_back_btn.visible = not _forced_by_clock
	_back_btn.text = "返回白天"
	_confirm_btn.disabled = false
	_confirm_btn.text = "选择拾荒地点 →" if scav_id != &"" else "确认过夜结算"

	_clear_content()

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content_root.add_child(scroll)

	var list_v := VBoxContainer.new()
	list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_v.add_theme_constant_override("separation", 10)
	scroll.add_child(list_v)

	for s in GameState.get_all_survivors():
		if not (s is SurvivorAgent):
			continue
		var agent := s as SurvivorAgent
		var sid: StringName = agent.survivor_id
		var cur_choice: StringName = _assignments.get(sid, &"sleep_floor")
		var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(sid)

		var row_box := PanelContainer.new()
		row_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.11, 0.115, 0.125, 0.85)
		sb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE if cur_choice == &"scavenge" else Color(0.75, 0.74, 0.70, 0.25)
		sb.set_border_width_all(1)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		row_box.add_theme_stylebox_override("panel", sb)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		row_box.add_child(hbox)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_child(info_v)

		var nm := Label.new()
		nm.text = "%s  （背包 %d 格）" % [agent.display_name, agent.backpack_slots]
		nm.add_theme_font_size_override("font_size", 16)
		nm.add_theme_color_override("font_color", Color(0.95, 0.94, 0.91))
		info_v.add_child(nm)

		if st != null:
			var desc := Label.new()
			desc.text = "饥饿:%s · 疲劳:%s · 健康:%s · 心情:%s" % [st.get_hunger_tier(), st.get_fatigue_tier(), st.get_health_tier(), st.get_mood_tier()]
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.add_theme_font_size_override("font_size", 11)
			desc.add_theme_color_override("font_color", Color(0.74, 0.73, 0.70))
			info_v.add_child(desc)

		var options: Array[Dictionary] = [
			{"id": &"sleep_bed", "label": "睡床"},
			{"id": &"sleep_floor", "label": "睡地板"},
			{"id": &"guard", "label": "守夜"},
			{"id": &"scavenge", "label": "外出拾荒"},
		]
		for opt in options:
			var opt_id: StringName = opt["id"]
			var btn_w: float = 88.0 if opt_id == &"scavenge" else 72.0
			var btn: Button = ChalkIcons.make_dark_button(opt["label"], Vector2(btn_w, 32.0))
			var is_sel: bool = (cur_choice == opt_id)
			var bed_blocked: bool = (opt_id == &"sleep_bed" and not is_sel and used_beds >= bed_cap)
			btn.disabled = bed_blocked
			if is_sel:
				var sel_sb := StyleBoxFlat.new()
				sel_sb.bg_color = Color(0.30, 0.16, 0.06, 0.96)
				sel_sb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
				sel_sb.set_border_width_all(2)
				btn.add_theme_stylebox_override("normal", sel_sb)
				btn.add_theme_stylebox_override("hover", sel_sb)
			btn.pressed.connect(func() -> void:
				if opt_id == &"scavenge":
					for other_sid in _assignments.keys():
						if other_sid != sid and _assignments[other_sid] == &"scavenge":
							_assignments[other_sid] = &"sleep_floor"
				_assignments[sid] = opt_id
				_render_assignment_stage()
			)
			hbox.add_child(btn)

		list_v.add_child(row_box)

	if GameState.run_state != null:
		for dsid in GameState.run_state.get_roster_ids():
			var dst: SurvivorSurvivalState = GameState.run_state.get_survivor_state(dsid)
			if dst != null and not dst.is_alive:
				var dead_lbl := Label.new()
				dead_lbl.text = "† %s（已阵亡 · %s）" % [_get_survivor_name(dsid), dst.death_note]
				dead_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				dead_lbl.add_theme_font_size_override("font_size", 11)
				dead_lbl.add_theme_color_override("font_color", Color(0.68, 0.42, 0.40))
				list_v.add_child(dead_lbl)

	var guard_panel := PanelContainer.new()
	guard_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gsb := StyleBoxFlat.new()
	var guarded: bool = _has_any_guard()
	var patched_n: int = GameState.run_state.get_patched_breach_count() if GameState.run_state != null else 0
	var total_b: int = ShelterLayoutConfig.get_wall_breaches().size()
	var def_score: int = GameState.run_state.get_defense_score(guarded) if GameState.run_state != null else 25
	var in_temp: float = GameState.run_state.get_indoor_temperature() if GameState.run_state != null else 15.0
	var cold_warn: bool = in_temp < ShelterConstants.COLD_DANGER_TEMP_C
	gsb.bg_color = Color(0.16, 0.10, 0.09, 0.84) if (cold_warn or not guarded) else Color(0.09, 0.12, 0.10, 0.80)
	gsb.border_color = ShelterConstants.COLOR_COLD_BLUE if cold_warn else (Color(0.55, 0.74, 0.58, 0.45) if guarded else ShelterConstants.COLOR_ACCENT_ORANGE)
	gsb.set_border_width_all(1)
	gsb.content_margin_left = 12
	gsb.content_margin_right = 12
	gsb.content_margin_top = 8
	gsb.content_margin_bottom = 8
	guard_panel.add_theme_stylebox_override("panel", gsb)
	var glbl := Label.new()
	var def_text: String = "庇护所防卫评分：%d/100（已封堵墙洞 %d/%d · %s）" % [
		def_score, patched_n, total_b, "有人守夜" if guarded else "无人守夜，存在遭窃风险"
	]
	var temp_text: String = "  |  当前室内气温：+%d°C%s" % [
		int(round(in_temp)),
		"（过低！过夜极易受寒生病）" if cold_warn else "（保暖良好）"
	]
	glbl.text = def_text + temp_text
	glbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	glbl.add_theme_font_size_override("font_size", 12)
	glbl.add_theme_color_override("font_color", Color(0.76, 0.90, 1.0) if cold_warn else (Color(0.84, 0.92, 0.84) if guarded else Color(0.96, 0.74, 0.46)))
	guard_panel.add_child(glbl)
	_content_root.add_child(guard_panel)


# ---- STAGE 1: City Map Location Select ----

func _render_city_map_stage() -> void:
	var scav_id: StringName = get_selected_scavenger_id()
	var scav_name: String = _get_survivor_name(scav_id)

	_title_lbl.text = "NIGHT %d  ·  城市地图 — 选择拾荒地点" % (GameState.run_state.day if GameState.run_state != null else 1)
	_sub_lbl.text = "外出幸存者：%s（背包 %d 格）。点击地图标记或右侧地点卡片查看物资偏向与历史探索进度。" % [scav_name, _get_survivor_backpack_capacity(scav_id)]
	_back_btn.visible = true
	_back_btn.text = "← 返回安排"
	_confirm_btn.text = "整备背包 →"
	_confirm_btn.disabled = false

	_clear_content()

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	_content_root.add_child(split)

	# Left: Stylized charcoal city sketch map with clickable pins
	var map_canvas := _CharcoalCityMap.new()
	map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_canvas.size_flags_stretch_ratio = 0.92
	map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_canvas.custom_minimum_size = Vector2(320.0, 260.0)
	map_canvas.setup(_selected_location_id)
	map_canvas.location_picked.connect(func(lid: StringName) -> void:
		_selected_location_id = lid
		_render_city_map_stage()
	)
	split.add_child(map_canvas)

	# Right: Scrollable location list (zero horizontal overflow & zero vertical clipping!)
	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_stretch_ratio = 1.18
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(right_scroll)

	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 10)
	right_scroll.add_child(right_v)

	for loc in ScavengeLocationDatabase.get_all_locations():
		var lid: StringName = loc["id"]
		var is_sel: bool = (lid == _selected_location_id)
		var summary: Dictionary = GameState.run_state.get_location_summary(lid) if GameState.run_state != null else {}

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.16, 0.14, 0.12, 0.94) if is_sel else Color(0.10, 0.105, 0.115, 0.85)
		sb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE if is_sel else Color(0.65, 0.64, 0.62, 0.32)
		sb.set_border_width_all(2 if is_sel else 1)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		card.add_theme_stylebox_override("panel", sb)

		var cv := VBoxContainer.new()
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var top_r := HBoxContainer.new()
		top_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_theme_constant_override("separation", 8)
		cv.add_child(top_r)

		var nm := Label.new()
		nm.text = String(loc["name"])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.add_theme_font_size_override("font_size", 16)
		nm.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE if is_sel else Color(0.95, 0.94, 0.90))
		top_r.add_child(nm)

		var pick_btn: Button = ChalkIcons.make_dark_button("已选定" if is_sel else "选择此处", Vector2(78.0, 26.0))
		pick_btn.disabled = is_sel
		pick_btn.pressed.connect(func() -> void:
			_selected_location_id = lid
			_render_city_map_stage()
		)
		top_r.add_child(pick_btn)

		var danger_tier: int = int(loc.get("danger_tier", 0))
		var danger_col: Color = Color(0.62, 0.84, 0.68) if danger_tier == 0 else (ShelterConstants.COLOR_ACCENT_ORANGE if danger_tier == 1 else ShelterConstants.COLOR_DANGER_RED)

		var sub_loc := Label.new()
		sub_loc.text = "%s  ·  %s" % [String(loc["subtitle"]), String(loc.get("danger_label", ""))]
		sub_loc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub_loc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub_loc.add_theme_font_size_override("font_size", 11)
		sub_loc.add_theme_color_override("font_color", danger_col)
		cv.add_child(sub_loc)

		var bias := Label.new()
		bias.text = String(loc["loot_bias"])
		bias.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bias.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bias.add_theme_font_size_override("font_size", 12)
		bias.add_theme_color_override("font_color", Color(0.93, 0.86, 0.72))
		cv.add_child(bias)

		var desc := Label.new()
		desc.text = String(loc["description"])
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 11)
		desc.add_theme_color_override("font_color", Color(0.76, 0.75, 0.72))
		cv.add_child(desc)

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

		var st_lbl := Label.new()
		st_lbl.text = status_text
		st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.78) if bool(summary.get("visited", false)) else Color(0.94, 0.70, 0.42))
		cv.add_child(st_lbl)

		right_v.add_child(card)


# ---- STAGE 2: Pre-Departure Backpack Packing ----

func _enter_packing_stage() -> void:
	_return_all_packed_items_to_warehouse()
	var scav_id: StringName = get_selected_scavenger_id()
	_packing_backpack.reset(_get_survivor_backpack_capacity(scav_id))
	_packing_feedback = "提示：撬锁器无声开锁、撬棍耐用但噪音大；前往中/高危地图建议携带匕首、撬棍或绷带。"
	_stage = Stage.PACKING
	_render_packing_stage()


func _return_all_packed_items_to_warehouse() -> void:
	if GameState.run_state == null or _packing_backpack == null:
		return
	var carried: Dictionary = _packing_backpack.to_item_counts()
	if carried.is_empty():
		return
	for k in carried.keys():
		GameState.run_state.add_item(StringName(k), int(carried[k]))
	_packing_backpack.reset()
	GameState.inventory_changed.emit()


func _render_packing_stage() -> void:
	var scav_id: StringName = get_selected_scavenger_id()
	var loc_cfg: Dictionary = ScavengeLocationDatabase.get_location(_selected_location_id)
	var used: int = _packing_backpack.get_used_slots()
	var cap: int = _packing_backpack.capacity

	_title_lbl.text = "出发整备  ·  %s 前往「%s」" % [_get_survivor_name(scav_id), loc_cfg.get("name", "")]
	_sub_lbl.text = "左侧为庇护所公共仓库，右侧为有限格子背包（%d / %d 格）。点击仓库物品装入背包，点击背包格放回仓库。" % [used, cap]
	_back_btn.visible = true
	_back_btn.text = "← 返回选点"
	_confirm_btn.text = "出发拾荒  SCAVENGE →"
	_confirm_btn.disabled = false

	_clear_content()

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	_content_root.add_child(split)

	# Left: Public Shelter Warehouse
	var left_v := VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 6)
	split.add_child(left_v)

	var lhdr := Label.new()
	lhdr.text = "庇护所公共仓库（点击装入 1 件）"
	lhdr.add_theme_font_size_override("font_size", 13)
	lhdr.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88))
	left_v.add_child(lhdr)

	var lscroll := ScrollContainer.new()
	lscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_v.add_child(lscroll)

	var llist := VBoxContainer.new()
	llist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	llist.add_theme_constant_override("separation", 5)
	lscroll.add_child(llist)

	var has_stock: bool = false
	if GameState.run_state != null:
		var ordered: Array[StringName] = []
		for iid in ItemDatabase.ITEM_ORDER:
			if ItemDatabase.is_tool_item(iid):
				ordered.append(iid)
		for iid in ItemDatabase.ITEM_ORDER:
			if not ItemDatabase.is_tool_item(iid):
				ordered.append(iid)

		for iid in ordered:
			var cnt: int = GameState.run_state.get_item_count(iid)
			if cnt <= 0:
				continue
			has_stock = true
			var row := PanelContainer.new()
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var rsb := StyleBoxFlat.new()
			rsb.bg_color = Color(0.11, 0.115, 0.125, 0.85)
			rsb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE if ItemDatabase.is_tool_item(iid) else Color(0.72, 0.71, 0.68, 0.25)
			rsb.set_border_width_all(1)
			rsb.content_margin_left = 8
			rsb.content_margin_right = 8
			rsb.content_margin_top = 4
			rsb.content_margin_bottom = 4
			row.add_theme_stylebox_override("panel", rsb)

			var rh := HBoxContainer.new()
			rh.add_theme_constant_override("separation", 8)
			row.add_child(rh)

			var ic := _PackIcon.new()
			ic.setup(iid)
			ic.custom_minimum_size = Vector2(24.0, 24.0)
			rh.add_child(ic)

			var lbl := Label.new()
			lbl.text = "%s x%d  (%d/格)" % [ItemDatabase.get_item_name(iid), cnt, ItemDatabase.get_max_stack(iid)]
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.90))
			rh.add_child(lbl)

			var room: int = _packing_backpack.get_max_addable(iid)
			var add_btn: Button = ChalkIcons.make_dark_button("携带 +1" if room > 0 else "已满", Vector2(68.0, 24.0))
			add_btn.disabled = (room <= 0)
			add_btn.pressed.connect(func() -> void:
				if GameState.run_state.remove_item(iid, 1):
					var ok_n: int = _packing_backpack.add_item(iid, 1)
					if ok_n <= 0:
						GameState.run_state.add_item(iid, 1)
						_packing_feedback = "背包已满！请先移出其他物品。"
					else:
						_packing_feedback = "已将 %s x1 装入出发背包。" % ItemDatabase.get_item_name(iid)
						GameState.inventory_changed.emit()
				_render_packing_stage()
			)
			rh.add_child(add_btn)
			llist.add_child(row)

	if not has_stock:
		var empty_w := Label.new()
		empty_w.text = "仓库中已无剩余可带物资。"
		empty_w.add_theme_font_size_override("font_size", 12)
		empty_w.add_theme_color_override("font_color", Color(0.62, 0.62, 0.60))
		llist.add_child(empty_w)

	# Right: Scrollable Finite-Slot Backpack Flow Grid
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 6)
	split.add_child(right_v)

	var rhdr := Label.new()
	rhdr.text = "随身背包（已用 %d / %d 格 · 点击移回仓库）" % [used, cap]
	rhdr.add_theme_font_size_override("font_size", 13)
	rhdr.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	right_v.add_child(rhdr)

	var rscroll := ScrollContainer.new()
	rscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_v.add_child(rscroll)

	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	rscroll.add_child(flow)

	for i in range(cap):
		var slot_btn := _PackSlotTile.new()
		if i < _packing_backpack.slots.size():
			var s: Dictionary = _packing_backpack.slots[i]
			var iid: StringName = s["item_id"]
			slot_btn.setup_occupied(i, iid, int(s["count"]), ItemDatabase.get_max_stack(iid))
			slot_btn.clicked.connect(func(slot_idx: int) -> void:
				var res: Dictionary = _packing_backpack.remove_from_slot(slot_idx, 1)
				var rem: int = int(res.get("removed", 0))
				var rid: StringName = res.get("item_id", &"")
				if rem > 0 and rid != &"":
					GameState.run_state.add_item(rid, rem)
					GameState.inventory_changed.emit()
					_packing_feedback = "已将 %s x1 放回仓库。" % ItemDatabase.get_item_name(rid)
				_render_packing_stage()
			)
		else:
			slot_btn.setup_empty()
		flow.add_child(slot_btn)

	var fb := Label.new()
	fb.text = _packing_feedback
	fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fb.add_theme_font_size_override("font_size", 11)
	fb.add_theme_color_override("font_color", Color(0.92, 0.72, 0.44))
	right_v.add_child(fb)


# ---- Navigation Buttons ----

func _on_back_pressed() -> void:
	match _stage:
		Stage.ASSIGN:
			if not _forced_by_clock:
				close_panel()
				GameState.cancel_end_day_prompt()
		Stage.CITY_MAP:
			_stage = Stage.ASSIGN
			_render_current_stage()
		Stage.PACKING:
			_return_all_packed_items_to_warehouse()
			_stage = Stage.CITY_MAP
			_render_current_stage()


func _on_confirm_pressed() -> void:
	match _stage:
		Stage.ASSIGN:
			var scav_id: StringName = get_selected_scavenger_id()
			if scav_id == &"":
				overnight_confirmed.emit(_assignments.duplicate(true))
			else:
				_stage = Stage.CITY_MAP
				_render_current_stage()
		Stage.CITY_MAP:
			_enter_packing_stage()
		Stage.PACKING:
			var scav_id: StringName = get_selected_scavenger_id()
			var packed := BackpackInventory.new(_packing_backpack.capacity)
			for s in _packing_backpack.slots:
				packed.add_item(s["item_id"], int(s["count"]))
			_packing_backpack.reset()
			_is_open = false
			visible = false
			night_scavenge_started.emit(scav_id, _selected_location_id, _assignments.duplicate(true), packed)
		Stage.MORNING:
			_is_open = false
			visible = false
			morning_continued.emit()
		Stage.GAME_OVER, Stage.VICTORY:
			_is_open = false
			visible = false
			if epilogue_panel != null:
				epilogue_panel.close_panel()
			restart_game_requested.emit()


class _PackIcon extends Control:
	var _iid: StringName = &""
	func setup(p_id: StringName) -> void:
		_iid = p_id
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		ChalkIcons.draw_icon(self, _iid, size * 0.5, 10.0, Color(0.95, 0.94, 0.91))


class _PackSlotTile extends Control:
	signal clicked(slot_idx: int)
	var _idx: int = -1
	var _occupied: bool = false
	var _iid: StringName = &""
	var _hovered: bool = false

	func setup_occupied(p_idx: int, p_iid: StringName, cnt: int, max_s: int) -> void:
		_idx = p_idx
		_occupied = true
		_iid = p_iid
		custom_minimum_size = Vector2(90.0, 70.0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

		var nm := Label.new()
		nm.text = "%s %d/%d" % [ItemDatabase.get_item_name(p_iid), cnt, max_s]
		nm.position = Vector2(2.0, 46.0)
		nm.size = Vector2(86.0, 18.0)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 10)
		nm.add_theme_color_override("font_color", Color(0.94, 0.93, 0.90))
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(nm)

	func setup_empty() -> void:
		_occupied = false
		custom_minimum_size = Vector2(90.0, 70.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lbl := Label.new()
		lbl.text = "空"
		lbl.position = Vector2(0.0, 26.0)
		lbl.size = Vector2(90.0, 18.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.42, 0.42, 0.42, 0.65))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lbl)

	func _gui_input(event: InputEvent) -> void:
		if not _occupied:
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				accept_event()
				clicked.emit(_idx)

	func _draw() -> void:
		var r := Rect2(Vector2(2, 2), size - Vector2(4, 4))
		if _occupied:
			draw_rect(r, Color(0.16, 0.14, 0.12, 0.92) if _hovered else Color(0.09, 0.095, 0.105, 0.82), true)
			ChalkIcons.draw_corner_brackets(self, r, ShelterConstants.COLOR_ACCENT_ORANGE if _hovered else Color(0.75, 0.74, 0.70, 0.60), 8.0, 1.5)
			ChalkIcons.draw_icon(self, _iid, Vector2(size.x * 0.5, 24.0), 12.0, Color(0.96, 0.95, 0.91))
		else:
			draw_rect(r, Color(0.05, 0.055, 0.065, 0.42), true)
			ChalkIcons.draw_corner_brackets(self, r, Color(0.45, 0.45, 0.44, 0.35), 6.5, 1.0)


class _CharcoalCityMap extends Control:
	signal location_picked(location_id: StringName)

	var _selected_id: StringName = &""
	var _pins: Array[Dictionary] = []

	func setup(p_selected: StringName) -> void:
		_selected_id = p_selected
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_pins.clear()
		for loc in ScavengeLocationDatabase.get_all_locations():
			_pins.append({
				"id": loc["id"],
				"name": loc["name"],
				"norm_pos": loc["map_pos"],
				"danger_tier": int(loc.get("danger_tier", 0)),
			})

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				for p in _pins:
					var pos: Vector2 = Vector2(p["norm_pos"].x * size.x, p["norm_pos"].y * size.y)
					if mb.position.distance_to(pos) <= 36.0:
						accept_event()
						location_picked.emit(p["id"])
						return

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.05, 0.058, 0.068, 0.92), true)
		draw_rect(r, Color(0.62, 0.61, 0.58, 0.35), false, 1.5)

		var road_col := Color(0.32, 0.34, 0.36, 0.45)
		for i in range(1, 5):
			var y: float = size.y * float(i) / 5.0
			draw_line(Vector2(14.0, y), Vector2(size.x - 14.0, y + sin(float(i)) * 12.0), road_col, 1.4, true)
		for j in range(1, 6):
			var x: float = size.x * float(j) / 6.0
			draw_line(Vector2(x, 14.0), Vector2(x + cos(float(j)) * 14.0, size.y - 14.0), road_col, 1.3, true)

		var river := PackedVector2Array([
			Vector2(0.0, size.y * 0.78),
			Vector2(size.x * 0.35, size.y * 0.70),
			Vector2(size.x * 0.68, size.y * 0.84),
			Vector2(size.x, size.y * 0.74),
		])
		draw_polyline(river, Color(0.16, 0.22, 0.28, 0.85), 14.0, true)

		var home_pt := Vector2(size.x * 0.48, size.y * 0.62)
		draw_circle(home_pt, 7.0, Color(0.86, 0.85, 0.82, 0.85))
		draw_circle(home_pt, 12.0, Color(0.86, 0.85, 0.82, 0.25))

		# Always use unified Simplified-Chinese-first Font for CanvasItem.draw_string()!
		var font: Font = ChalkIcons.get_ui_font()
		var home_sz: Vector2 = font.get_string_size("庇护所", HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		draw_string(font, home_pt + Vector2(-home_sz.x * 0.5, 24.0), "庇护所", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.82, 0.82, 0.80))

		for p in _pins:
			var pt := Vector2(p["norm_pos"].x * size.x, p["norm_pos"].y * size.y)
			var is_sel: bool = (p["id"] == _selected_id)
			var tier: int = int(p.get("danger_tier", 0))
			var tier_col: Color = Color(0.58, 0.82, 0.64) if tier == 0 else (ShelterConstants.COLOR_ACCENT_ORANGE if tier == 1 else ShelterConstants.COLOR_DANGER_RED)
			var line_col := tier_col if is_sel else Color(0.55, 0.55, 0.53, 0.45)
			draw_line(home_pt, pt, line_col, 2.0 if is_sel else 1.2, true)
			draw_circle(pt, 17.0 if is_sel else 13.0, Color(0.06, 0.065, 0.075, 0.94))
			draw_arc(pt, 17.0 if is_sel else 13.0, 0.0, TAU, 28, tier_col, 2.6 if is_sel else 1.8, true)
			ChalkIcons.draw_icon(self, &"combat" if tier == 2 else &"scavenge", pt, 8.5 if is_sel else 7.0, Color(0.96, 0.95, 0.92))
			var tier_tag: String = "[安全]" if tier == 0 else ("[警惕]" if tier == 1 else "[高危]")
			var pname: String = "%s %s" % [String(p["name"]), tier_tag]
			var fsz: int = 12 if is_sel else 10
			var tsz: Vector2 = font.get_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
			var tx: float = clampf(pt.x - tsz.x * 0.5, 10.0, maxf(size.x - tsz.x - 10.0, 10.0))
			draw_string(font, Vector2(tx, pt.y - 23.0), pname, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tier_col if is_sel else Color(0.90, 0.89, 0.86))
