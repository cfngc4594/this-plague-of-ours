class_name DayTopBar
extends Control

signal our_things_pressed()
signal end_day_pressed()
signal front_door_alert_pressed()

@onready var _temp_label: Label = $TimeStrip/Temperature
@onready var _day_info_lbl: Label = $DayInfo
@onready var _visitor_alert_btn: Button = $VisitorAlert


func setup() -> void:
	$TimeStrip.speed_requested.connect(GameState.set_time_scale)
	$Inventory.clicked.connect(our_things_pressed.emit)
	$EndDay.clicked.connect(end_day_pressed.emit)
	_visitor_alert_btn.pressed.connect(front_door_alert_pressed.emit)
	GameState.time_updated.connect(_on_day_time_updated)
	GameState.inventory_changed.connect(_refresh_count_badge)
	GameState.inventory_changed.connect(_refresh_temperature_and_alerts)
	GameState.temperature_changed.connect(_on_temperature_changed)
	GameState.visitor_state_changed.connect(_on_visitor_state_changed)


func fit_layout(compact: bool) -> void:
	$TimeStrip.fit_layout(compact)
	$Inventory.fit_layout(compact, Rect2(-4, 62, 193, 46))
	$EndDay.fit_layout(compact, Rect2(201, 62, 154, 46))
	_day_info_lbl.position.y = 115 if compact else 141
	_visitor_alert_btn.position.y = 152 if compact else 178


func _on_day_time_updated(day: int, minutes: float, speed: float, paused: bool) -> void:
	$TimeStrip.apply_time(day, minutes, speed, paused)
	_refresh_temperature_and_alerts()


func _refresh_count_badge() -> void:
	if GameState.run_state != null:
		%Count.text = "%d" % GameState.run_state.get_total_item_count()


func _on_temperature_changed(_indoor_c: float, _outside_c: float, _is_cold: bool) -> void:
	_refresh_temperature_and_alerts()


func _on_visitor_state_changed(_vs: Dictionary) -> void:
	_refresh_temperature_and_alerts()


func _refresh_temperature_and_alerts() -> void:
	if GameState.run_state == null:
		return
	var rs: RunState = GameState.run_state
	var indoor_temp_c := rs.get_indoor_temperature()
	var is_cold_wave := rs.is_cold_wave_day()
	var out_c: float = rs.get_outside_temperature()

	var t_int: int = int(round(indoor_temp_c))
	_temp_label.text = "%+d°C" % t_int if t_int >= 0 else "%d°C" % t_int
	if indoor_temp_c < 8.0:
		_temp_label.add_theme_color_override("font_color", Color(0.10, 0.36, 0.72))
	elif indoor_temp_c < ShelterConstants.COLD_DANGER_TEMP_C:
		_temp_label.add_theme_color_override("font_color", Color(0.76, 0.30, 0.06))
	else:
		_temp_label.add_theme_color_override("font_color", Color(0.16, 0.16, 0.18))

	$TimeStrip.indoor_temp_c = indoor_temp_c
	$TimeStrip.queue_redraw()

	var goal_txt: String = "无尽生存模式" if rs.endless_mode else "守到第 %d 夜" % rs.ceasefire_target_day
	var drill := GameState.is_turning_drill()
	if drill:
		goal_txt = "演练 · 最后一支"
	$EndDay/Caption.text = "返回本局" if drill else "结束白天"
	var weather_txt: String = "  ·  寒潮（室外 %+d°C）" % int(round(out_c)) if is_cold_wave else ("  ·  微冷（室外 %+d°C）" % int(round(out_c)) if out_c <= 8.0 else "")
	if _day_info_lbl.text != goal_txt + weather_txt:
		_day_info_lbl.text = goal_txt + weather_txt
		_day_info_lbl.reset_size()
	if indoor_temp_c < ShelterConstants.COLD_DANGER_TEMP_C:
		_day_info_lbl.add_theme_color_override("font_color", ChalkIcons.COLD)
	else:
		_day_info_lbl.add_theme_color_override("font_color", ChalkIcons.TEXT)

	var active_v: bool = GameState.has_active_front_door_visitor()
	_visitor_alert_btn.visible = active_v
	if active_v:
		_visitor_alert_btn.text = "前门敲门：%s" % GameState.get_active_visitor_display_name()
