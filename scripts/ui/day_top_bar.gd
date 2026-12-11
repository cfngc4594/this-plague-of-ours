class_name DayTopBar
extends Control

## Top-left torn-paper Day/Night header & stacked dark action ribbons modeled 1:1 on ref_01 & ref_04:
## - Daytime Mode (ref_01): "DAY N" + clock + pause/1x/2x + "OUR THINGS" + "END DAY"
## - Night Mode (ref_04):   "NIGHT N" + clock (09:00 pm..05:00 am) + pause/1x/2x
##                          + "BACKPACK (used/cap)" + "RUN TO EXIT" + burnt-orange "SCAVENGE" location tag

signal our_things_pressed()
signal end_day_pressed()
signal backpack_pressed()
signal run_to_exit_pressed()
signal front_door_alert_pressed()

var _is_night: bool = false
var _day: int = 1
var _clock_minutes: float = ShelterConstants.DAY_START_MINUTES
var _time_scale: float = 1.0
var _modal_paused: bool = false
var _indoor_temp_c: float = 15.0
var _is_cold_wave: bool = false

var _paper_strip: Control
var _phase_word_label: Label
var _day_num_label: Label
var _clock_label: Label
var _temp_label: Label
var _speed_row: HBoxContainer
var _pause_btn: Button
var _speed1_btn: Button
var _speed2_btn: Button
var _ribbon_1: _RibbonButton
var _ribbon_2: _RibbonButton
var _count_badge_lbl: Label
var _mode_toggle_bar: _ModeToggleRibbon
var _weapon_strip: _WeaponRibbon
var _location_sub_lbl: Label
var _day_info_lbl: Label
var _visitor_alert_btn: Button


func setup() -> void:
	name = "DayTopBar"
	anchor_left = 0.0
	anchor_top = 0.0
	offset_left = 0.0
	offset_top = 10.0
	size = Vector2(465.0, 260.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_torn_paper_header()
	_build_dark_ribbons()

	GameState.time_updated.connect(_on_day_time_updated)
	GameState.night_time_updated.connect(_on_night_time_updated)
	GameState.inventory_changed.connect(_refresh_count_badge)
	GameState.backpack_changed.connect(_on_backpack_or_weapon_changed)
	GameState.game_mode_changed.connect(_on_game_mode_changed)
	GameState.night_action_mode_changed.connect(_on_night_action_mode_changed)
	GameState.equipped_weapon_changed.connect(_on_equipped_weapon_changed)
	GameState.temperature_changed.connect(_on_temperature_changed)
	GameState.visitor_state_changed.connect(_on_visitor_state_changed)

	set_night_mode(GameState.is_night_scavenge_active(), GameState.active_location_id)
	if GameState.run_state != null:
		_on_day_time_updated(GameState.run_state.day, GameState.run_state.day_minutes, GameState.time_scale, GameState.is_modal_open())
		_refresh_count_badge()
		_refresh_temperature_and_alerts()


func _build_torn_paper_header() -> void:
	_paper_strip = _TornDayHeader.new()
	_paper_strip.position = Vector2(-6.0, 2.0)
	_paper_strip.size = Vector2(448.0, 52.0)
	_paper_strip.rotation_degrees = -1.2
	_paper_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_paper_strip)

	_phase_word_label = Label.new()
	_phase_word_label.text = "DAY"
	_phase_word_label.position = Vector2(18.0, 17.0)
	_phase_word_label.add_theme_font_size_override("font_size", 15)
	_phase_word_label.add_theme_color_override("font_color", Color(0.14, 0.14, 0.15))
	_phase_word_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_strip.add_child(_phase_word_label)

	_day_num_label = Label.new()
	_day_num_label.text = "1"
	_day_num_label.position = Vector2(58.0, 7.0)
	_day_num_label.add_theme_font_size_override("font_size", 30)
	_day_num_label.add_theme_color_override("font_color", Color(0.68, 0.25, 0.08))
	_day_num_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_strip.add_child(_day_num_label)

	_clock_label = Label.new()
	_clock_label.text = "06:00 am"
	_clock_label.position = Vector2(138.0, 14.0)
	_clock_label.add_theme_font_size_override("font_size", 18)
	_clock_label.add_theme_color_override("font_color", Color(0.12, 0.12, 0.13))
	_clock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_strip.add_child(_clock_label)

	# ref_01 thermometer live indoor temperature readout right beside clock!
	_temp_label = Label.new()
	_temp_label.text = "+15°C"
	_temp_label.position = Vector2(246.0, 14.0)
	_temp_label.add_theme_font_size_override("font_size", 18)
	_temp_label.add_theme_color_override("font_color", Color(0.16, 0.16, 0.18))
	_temp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_strip.add_child(_temp_label)

	_speed_row = HBoxContainer.new()
	_speed_row.position = Vector2(318.0, 12.0)
	_speed_row.add_theme_constant_override("separation", 4)
	_paper_strip.add_child(_speed_row)

	_pause_btn = _make_speed_btn("||", 0.0)
	_speed1_btn = _make_speed_btn("1x", 1.0)
	_speed2_btn = _make_speed_btn("2x", 2.0)
	_speed_row.add_child(_pause_btn)
	_speed_row.add_child(_speed1_btn)
	_speed_row.add_child(_speed2_btn)


func _make_speed_btn(txt: String, speed_val: float) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(30.0, 26.0)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 11)
	b.pressed.connect(func() -> void: GameState.set_time_scale(speed_val))
	return b


func _build_dark_ribbons() -> void:
	_ribbon_1 = _RibbonButton.new()
	_ribbon_1.setup("OUR THINGS  公共仓库", &"box")
	_ribbon_1.position = Vector2(-4.0, 62.0)
	_ribbon_1.size = Vector2(266.0, 34.0)
	_ribbon_1.rotation_degrees = -0.8
	_ribbon_1.clicked.connect(func() -> void:
		if _is_night:
			backpack_pressed.emit()
		else:
			our_things_pressed.emit()
	)
	add_child(_ribbon_1)

	_count_badge_lbl = Label.new()
	_count_badge_lbl.position = Vector2(12.0, 8.0)
	_count_badge_lbl.add_theme_font_size_override("font_size", 11)
	_count_badge_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	_count_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon_1.add_child(_count_badge_lbl)

	_ribbon_2 = _RibbonButton.new()
	_ribbon_2.setup("END DAY  结束白天", &"end_day")
	_ribbon_2.position = Vector2(-4.0, 102.0)
	_ribbon_2.size = Vector2(248.0, 34.0)
	_ribbon_2.rotation_degrees = -0.5
	_ribbon_2.clicked.connect(func() -> void:
		if _is_night:
			run_to_exit_pressed.emit()
		else:
			end_day_pressed.emit()
	)
	add_child(_ribbon_2)

	# ref_04 signature burnt-orange / crimson SCAVENGE <-> COMBAT toggle strip
	_mode_toggle_bar = _ModeToggleRibbon.new()
	_mode_toggle_bar.setup()
	_mode_toggle_bar.position = Vector2(-4.0, 146.0)
	_mode_toggle_bar.size = Vector2(236.0, 32.0)
	_mode_toggle_bar.rotation_degrees = -0.6
	_mode_toggle_bar.visible = false
	_mode_toggle_bar.clicked.connect(func() -> void: GameState.toggle_night_action_mode())
	add_child(_mode_toggle_bar)

	# ref_04 weapon sub-strip directly beneath SCAVENGE/COMBAT (shows Fists / Crowbar / Shovel / Knife)
	_weapon_strip = _WeaponRibbon.new()
	_weapon_strip.setup()
	_weapon_strip.position = Vector2(-4.0, 181.0)
	_weapon_strip.size = Vector2(226.0, 28.0)
	_weapon_strip.rotation_degrees = -0.5
	_weapon_strip.visible = false
	_weapon_strip.clicked.connect(func() -> void: GameState.cycle_equipped_weapon())
	add_child(_weapon_strip)

	_location_sub_lbl = Label.new()
	_location_sub_lbl.position = Vector2(10.0, 212.0)
	_location_sub_lbl.add_theme_font_size_override("font_size", 11)
	_location_sub_lbl.add_theme_color_override("font_color", Color(0.76, 0.78, 0.79, 0.90))
	_location_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_location_sub_lbl.visible = false
	add_child(_location_sub_lbl)

	# Daytime campaign progress + climate tag directly below END DAY (with crisp dark shadow over bright winter sky)
	_day_info_lbl = Label.new()
	_day_info_lbl.position = Vector2(10.0, 142.0)
	_day_info_lbl.add_theme_font_size_override("font_size", 11)
	_day_info_lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.90, 0.96))
	_day_info_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	_day_info_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_day_info_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_day_info_lbl.add_theme_constant_override("outline_size", 2)
	_day_info_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.045, 0.055, 0.85))
	_day_info_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_day_info_lbl)

	# Daytime clickable visitor knock alert pill
	_visitor_alert_btn = ChalkIcons.make_dark_button("前门有人敲门！", Vector2(228.0, 28.0))
	_visitor_alert_btn.position = Vector2(8.0, 164.0)
	_visitor_alert_btn.visible = false
	var asb := StyleBoxFlat.new()
	asb.bg_color = Color(0.42, 0.20, 0.06, 0.94)
	asb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
	asb.set_border_width_all(2)
	asb.content_margin_left = 8
	asb.content_margin_right = 8
	_visitor_alert_btn.add_theme_stylebox_override("normal", asb)
	_visitor_alert_btn.add_theme_stylebox_override("hover", asb)
	_visitor_alert_btn.pressed.connect(func() -> void: front_door_alert_pressed.emit())
	add_child(_visitor_alert_btn)


func set_night_mode(is_night: bool, location_id: StringName = &"") -> void:
	_is_night = is_night
	if _is_night:
		_phase_word_label.text = "NIGHT"
		_day_num_label.position.x = 72.0
		_paper_strip.size = Vector2(364.0, 52.0)
		_temp_label.visible = false
		_speed_row.position.x = 246.0
		_ribbon_1.set_content("BACKPACK  随身背包", &"backpack")
		_ribbon_2.set_content("RUN TO EXIT  撤离回家", &"run_exit")
		var loc_cfg: Dictionary = ScavengeLocationDatabase.get_location(location_id)
		_location_sub_lbl.text = "地点：%s" % loc_cfg.get("name", "拾荒地点")
		_mode_toggle_bar.visible = true
		_weapon_strip.visible = true
		_location_sub_lbl.visible = true
		_day_info_lbl.visible = false
		_visitor_alert_btn.visible = false
		_refresh_combat_and_weapon_bars()
	else:
		_phase_word_label.text = "DAY"
		_day_num_label.position.x = 58.0
		_paper_strip.size = Vector2(448.0, 52.0)
		_temp_label.visible = true
		_speed_row.position.x = 318.0
		_ribbon_1.set_content("OUR THINGS  公共仓库", &"box")
		_ribbon_2.set_content("END DAY  结束白天", &"end_day")
		_mode_toggle_bar.visible = false
		_weapon_strip.visible = false
		_location_sub_lbl.visible = false
		_day_info_lbl.visible = true
		_refresh_temperature_and_alerts()
	_paper_strip.set("is_night", _is_night)
	_paper_strip.queue_redraw()
	_refresh_count_badge()


func _on_temperature_changed(_indoor_c: float, _outside_c: float, _is_cold: bool) -> void:
	_refresh_temperature_and_alerts()


func _on_visitor_state_changed(_vs: Dictionary) -> void:
	_refresh_temperature_and_alerts()


func _refresh_temperature_and_alerts() -> void:
	if GameState.run_state == null:
		return
	var rs: RunState = GameState.run_state
	_indoor_temp_c = rs.get_indoor_temperature()
	_is_cold_wave = rs.is_cold_wave_day()
	var out_c: float = rs.get_outside_temperature()

	if _temp_label != null:
		var t_int: int = int(round(_indoor_temp_c))
		_temp_label.text = "%+d°C" % t_int if t_int >= 0 else "%d°C" % t_int
		if _indoor_temp_c < 8.0:
			_temp_label.add_theme_color_override("font_color", Color(0.10, 0.36, 0.72))
		elif _indoor_temp_c < ShelterConstants.COLD_DANGER_TEMP_C:
			_temp_label.add_theme_color_override("font_color", Color(0.76, 0.30, 0.06))
		else:
			_temp_label.add_theme_color_override("font_color", Color(0.16, 0.16, 0.18))

	if _paper_strip != null:
		_paper_strip.set("indoor_temp_c", _indoor_temp_c)
		_paper_strip.set("is_cold_wave", _is_cold_wave)
		_paper_strip.queue_redraw()

	if _day_info_lbl != null and not _is_night:
		var goal_txt: String = "无尽生存模式" if rs.endless_mode else "停火目标：第 %d/%d 天" % [rs.day, rs.ceasefire_target_day]
		var weather_txt: String = "  ·  寒潮（室外 %+d°C）" % int(round(out_c)) if _is_cold_wave else ("  ·  微冷（室外 %+d°C）" % int(round(out_c)) if out_c <= 8.0 else "")
		_day_info_lbl.text = goal_txt + weather_txt
		if _indoor_temp_c < ShelterConstants.COLD_DANGER_TEMP_C:
			_day_info_lbl.add_theme_color_override("font_color", Color(0.68, 0.86, 1.0))
		else:
			_day_info_lbl.add_theme_color_override("font_color", Color(0.84, 0.84, 0.80, 0.92))

	if _visitor_alert_btn != null and not _is_night:
		var active_v: bool = GameState.has_active_front_door_visitor()
		_visitor_alert_btn.visible = active_v
		if active_v:
			_visitor_alert_btn.text = "前门敲门：%s" % GameState.get_active_visitor_display_name()


func _on_backpack_or_weapon_changed() -> void:
	_refresh_count_badge()
	_refresh_combat_and_weapon_bars()


func _on_night_action_mode_changed(_mode: int) -> void:
	_refresh_combat_and_weapon_bars()


func _on_equipped_weapon_changed(_wid: StringName) -> void:
	_refresh_combat_and_weapon_bars()


func _refresh_combat_and_weapon_bars() -> void:
	if not _is_night:
		return
	var is_combat: bool = GameState.is_combat_mode()
	if _mode_toggle_bar != null:
		_mode_toggle_bar.set_combat_state(is_combat)
	if _weapon_strip != null:
		var wstats: Dictionary = GameState.get_equipped_weapon_stats()
		var avail_count: int = GameState.get_available_night_weapons().size()
		_weapon_strip.set_weapon_info(wstats["id"], String(wstats["name"]), int(round(float(wstats["damage"]))), float(wstats["backstab_mult"]), avail_count > 1, is_combat)


func _on_game_mode_changed(mode: int, location_id: StringName) -> void:
	set_night_mode(mode == GameState.GameMode.NIGHT_SCAVENGE, location_id)


func _on_day_time_updated(day: int, day_minutes: float, time_scale: float, modal_paused: bool) -> void:
	if _is_night:
		return
	_apply_clock_display(day, day_minutes, time_scale, modal_paused)


func _on_night_time_updated(night_num: int, night_minutes: float, time_scale: float, modal_paused: bool) -> void:
	if not _is_night:
		return
	_apply_clock_display(night_num, night_minutes, time_scale, modal_paused)


func _apply_clock_display(day_or_night: int, minutes: float, time_scale: float, modal_paused: bool) -> void:
	_day = day_or_night
	_clock_minutes = minutes
	_time_scale = time_scale
	_modal_paused = modal_paused

	if _day_num_label != null:
		_day_num_label.text = str(_day)
	if _clock_label != null:
		_clock_label.text = RunState.format_clock_minutes(minutes)
	if _paper_strip != null:
		_paper_strip.set("clock_minutes", _clock_minutes)
		_paper_strip.set("is_paused", _modal_paused or _time_scale <= 0.0)
		_paper_strip.queue_redraw()
	_refresh_speed_buttons()
	if not _is_night:
		_refresh_temperature_and_alerts()


func _refresh_speed_buttons() -> void:
	var btns: Array[Array] = [
		[_pause_btn, _time_scale <= 0.01 or _modal_paused],
		[_speed1_btn, not _modal_paused and absf(_time_scale - 1.0) < 0.05],
		[_speed2_btn, not _modal_paused and _time_scale >= 1.5],
	]
	for pair in btns:
		var b: Button = pair[0]
		var active: bool = pair[1]
		if b == null:
			continue
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.14, 0.14, 0.15, 0.95) if active else Color(0.76, 0.74, 0.70, 0.85)
		sb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE if active else Color(0.25, 0.24, 0.23, 0.55)
		sb.set_border_width_all(1)
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92) if active else Color(0.14, 0.14, 0.15))


func _refresh_count_badge() -> void:
	if _count_badge_lbl == null:
		return
	if _is_night:
		if GameState.night_backpack != null:
			_count_badge_lbl.text = "%d/%d" % [GameState.night_backpack.get_used_slots(), GameState.night_backpack.capacity]
	elif GameState.run_state != null:
		_count_badge_lbl.text = "(%d)" % GameState.run_state.get_total_item_count()


class _TornDayHeader extends Control:
	var clock_minutes: float = 360.0
	var is_paused: bool = false
	var is_night: bool = false
	var indoor_temp_c: float = 15.0
	var is_cold_wave: bool = false

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		draw_rect(Rect2(Vector2(2.0, 4.0), Vector2(w - 4.0, h)), Color(0.0, 0.0, 0.0, 0.45), true)
		var poly := PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(w - 6.0, 0.0),
			Vector2(w, h * 0.28),
			Vector2(w - 9.0, h * 0.62),
			Vector2(w - 15.0, h),
			Vector2(0.0, h - 2.0),
		])
		draw_colored_polygon(poly, ShelterConstants.COLOR_PAPER_WHITE)
		draw_rect(Rect2(Vector2(24.0, 0.0), Vector2(56.0, 2.5)), Color(0.32, 0.30, 0.28, 0.32), true)
		draw_rect(Rect2(Vector2(140.0, h - 3.5), Vector2(68.0, 3.0)), Color(0.30, 0.29, 0.27, 0.28), true)

		# Analog circular clock dial (x = 116, y = 26)
		var cc := Vector2(116.0, 26.0)
		var cr: float = 13.0
		var dial_col := Color(0.55, 0.26, 0.12) if is_paused else Color(0.28, 0.26, 0.25)
		draw_arc(cc, cr, 0.0, TAU, 32, dial_col, 2.2, true)
		var ratio: float = 0.0
		if is_night:
			ratio = clampf((clock_minutes - ShelterConstants.NIGHT_START_MINUTES) / (ShelterConstants.NIGHT_END_MINUTES - ShelterConstants.NIGHT_START_MINUTES), 0.0, 1.0)
		else:
			ratio = clampf((clock_minutes - ShelterConstants.DAY_START_MINUTES) / (ShelterConstants.DAY_END_MINUTES - ShelterConstants.DAY_START_MINUTES), 0.0, 1.0)
		var ang: float = -PI * 0.5 + ratio * TAU
		draw_line(cc, cc + Vector2(cos(ang), sin(ang)) * (cr - 3.2), Color(0.76, 0.30, 0.10), 2.0, true)
		draw_line(cc, cc + Vector2(0.0, -(cr - 5.5)), dial_col, 1.8, true)
		draw_circle(cc, 2.0, dial_col)

		# ref_01 thermometer icon next to indoor temperature readout (Daytime mode)
		if not is_night:
			var tc := Vector2(232.0, 26.0)
			var t_col := Color(0.14, 0.42, 0.78) if indoor_temp_c < 8.0 else (Color(0.78, 0.34, 0.08) if indoor_temp_c < ShelterConstants.COLD_DANGER_TEMP_C else Color(0.26, 0.25, 0.24))
			ChalkIcons.draw_icon(self, &"thermometer", tc, 12.5, t_col)


class _RibbonButton extends Control:
	signal clicked()

	var _text: String = ""
	var _icon_id: StringName = &""
	var _hovered: bool = false
	var _lbl: Label

	func setup(p_text: String, p_icon: StringName) -> void:
		_text = p_text
		_icon_id = p_icon
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

		_lbl = Label.new()
		_lbl.text = _text
		_lbl.position = Vector2(54.0, 6.0)
		_lbl.add_theme_font_size_override("font_size", 14)
		_lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.91))
		_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_lbl)

	func set_content(p_text: String, p_icon: StringName) -> void:
		_text = p_text
		_icon_id = p_icon
		if _lbl != null:
			_lbl.text = _text
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				accept_event()
				AudioManager.play_sfx(&"ui_paper", -4.5, 0.05, 0.06)
				clicked.emit()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var bg := Color(0.14, 0.145, 0.16, 0.94) if _hovered else Color(0.05, 0.055, 0.065, 0.88)
		var ribbon_end: float = w - 38.0
		var poly := PackedVector2Array([
			Vector2(0.0, 1.0),
			Vector2(ribbon_end, 0.0),
			Vector2(ribbon_end - 5.0, h * 0.55),
			Vector2(ribbon_end - 1.0, h),
			Vector2(0.0, h - 1.0),
		])
		draw_colored_polygon(poly, bg)
		if _hovered:
			draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(4.0, h)), ShelterConstants.COLOR_ACCENT_ORANGE, true)
		var ic_pos := Vector2(w - 19.0, h * 0.5)
		# Crisp dark halo behind external white icon so it stays razor visible over bright overcast sky (ref_01!)
		draw_circle(ic_pos + Vector2(0.0, 1.0), 13.5, Color(0.04, 0.045, 0.055, 0.52))
		var ic_col := Color(1.0, 0.98, 0.92) if _hovered else Color(0.95, 0.94, 0.91)
		ChalkIcons.draw_icon(self, _icon_id, ic_pos, 10.8, ic_col)


class _ModeToggleRibbon extends Control:
	signal clicked()

	var _is_combat: bool = false
	var _hovered: bool = false
	var _lbl: Label
	var _hint: Label

	func setup() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

		_lbl = Label.new()
		_lbl.position = Vector2(14.0, 5.0)
		_lbl.add_theme_font_size_override("font_size", 14)
		_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.92))
		_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_lbl)

		_hint = Label.new()
		_hint.text = "[Q]"
		_hint.position = Vector2(180.0, 7.0)
		_hint.add_theme_font_size_override("font_size", 11)
		_hint.add_theme_color_override("font_color", Color(0.98, 0.88, 0.72, 0.88))
		_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_hint)
		set_combat_state(false)

	func set_combat_state(in_combat: bool) -> void:
		_is_combat = in_combat
		if _lbl != null:
			_lbl.text = "COMBAT  战斗模式" if _is_combat else "SCAVENGE  拾荒模式"
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				accept_event()
				AudioManager.play_sfx(&"ui_paper", -4.5, 0.05, 0.06)
				clicked.emit()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var bg: Color
		if _is_combat:
			bg = Color(0.84, 0.24, 0.12, 0.96) if _hovered else Color(0.70, 0.18, 0.09, 0.94)
		else:
			bg = Color(0.72, 0.34, 0.10, 0.96) if _hovered else Color(0.56, 0.24, 0.06, 0.92)
		var poly := PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(w, 1.0),
			Vector2(w - 9.0, h * 0.52),
			Vector2(w - 3.0, h),
			Vector2(0.0, h - 1.0),
		])
		draw_colored_polygon(poly, bg)
		if _is_combat or _hovered:
			draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(4.0, h)), Color(1.0, 0.84, 0.52, 0.95), true)
		var ic_id: StringName = &"combat" if _is_combat else &"scavenge"
		ChalkIcons.draw_icon(self, ic_id, Vector2(w - 22.0, h * 0.5), 9.5, Color(0.98, 0.96, 0.92))


class _WeaponRibbon extends Control:
	signal clicked()

	var _weapon_id: StringName = &"fists"
	var _in_combat: bool = false
	var _can_cycle: bool = false
	var _hovered: bool = false
	var _lbl: Label

	func setup() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

		_lbl = Label.new()
		_lbl.position = Vector2(14.0, 5.0)
		_lbl.add_theme_font_size_override("font_size", 12)
		_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.84))
		_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_lbl)

	func set_weapon_info(wid: StringName, wname: String, dmg: int, bs_mult: float, can_cycle: bool, in_combat: bool) -> void:
		_weapon_id = wid
		_can_cycle = can_cycle
		_in_combat = in_combat
		if _lbl != null:
			var cycle_tip: String = " ⇄" if can_cycle else ""
			_lbl.text = "%s  攻%d · 背刺%.1fx%s" % [wname, dmg, bs_mult, cycle_tip]
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				accept_event()
				AudioManager.play_sfx(&"ui_paper", -4.5, 0.05, 0.06)
				clicked.emit()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var bg: Color
		if _in_combat:
			bg = Color(0.28, 0.14, 0.10, 0.92) if _hovered else Color(0.20, 0.10, 0.08, 0.88)
		else:
			bg = Color(0.16, 0.14, 0.13, 0.88) if _hovered else Color(0.08, 0.075, 0.075, 0.82)
		var poly := PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(w, 1.0),
			Vector2(w - 7.0, h * 0.55),
			Vector2(w - 2.0, h),
			Vector2(0.0, h - 1.0),
		])
		draw_colored_polygon(poly, bg)
		ChalkIcons.draw_icon(self, _weapon_id, Vector2(w - 20.0, h * 0.5), 9.0, Color(0.95, 0.92, 0.88))
