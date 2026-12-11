class_name RadioPanel
extends Control

## Wartime Shortwave Radio modal (ref_03 chalkboard aesthetic) displaying 3 practical channels:
## 1. Weather & Cold Wave Early Warning
## 2. City Crime & Black Market Price Fluctuation
## 3. Ceasefire Negotiation Progress / Endless Reconstruction Feed

var _is_open: bool = false
var _modal_shell: VBoxContainer
var _title_lbl: Label
var _channels_box: VBoxContainer


func setup() -> void:
	name = "RadioPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.024, 0.03, 0.76)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_modal_shell = VBoxContainer.new()
	_modal_shell.custom_minimum_size = Vector2(760.0, 490.0)
	_modal_shell.add_theme_constant_override("separation", 12)
	_modal_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_modal_shell)

	var card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.5, 24, 18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_shell.add_child(card)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.text = "SHORTWAVE RADIO  ·  战时短波广播"
	_title_lbl.add_theme_font_size_override("font_size", 21)
	_title_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	vb.add_child(_title_lbl)

	var dial := _RadioDialStrip.new()
	dial.custom_minimum_size = Vector2(0.0, 40.0)
	vb.add_child(dial)

	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)

	_channels_box = VBoxContainer.new()
	_channels_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_channels_box.add_theme_constant_override("separation", 10)
	sc.add_child(_channels_box)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_modal_shell.add_child(btn_row)

	var close_btn: Button = ChalkIcons.make_paper_button("关闭收音机  CLOSE", false, Vector2(184.0, 38.0))
	close_btn.pressed.connect(close_panel)
	btn_row.add_child(close_btn)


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
		clampf(vp.x - 100.0, 620.0, 800.0),
		clampf(vp.y - 96.0, 410.0, 540.0)
	)


func open_with_broadcast(broadcast: Dictionary) -> void:
	_sync_responsive_size()
	if not _is_open:
		_is_open = true
		visible = true
		GameState.push_modal_pause()

	_title_lbl.text = "DAY %d 战时短波广播  ·  情报总览" % int(broadcast.get("day", 1))
	for c in _channels_box.get_children():
		c.queue_free()

	var weather_col: Color = ShelterConstants.COLOR_COLD_BLUE if bool(broadcast.get("weather_alert", false)) else Color(0.76, 0.80, 0.82)
	_add_channel_card("FM 88.4", String(broadcast.get("weather_title", "")), String(broadcast.get("weather_body", "")), weather_col)
	_add_channel_card("AM 640", String(broadcast.get("market_title", "")), String(broadcast.get("market_body", "")), ShelterConstants.COLOR_ACCENT_ORANGE)
	_add_channel_card("SW 11.8", String(broadcast.get("war_title", "")), String(broadcast.get("war_body", "")), ShelterConstants.COLOR_GOOD_GREEN)


func _add_channel_card(freq: String, title_txt: String, body_txt: String, accent: Color) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.096, 0.106, 0.90)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)

	var h := Label.new()
	h.text = "[%s]  %s" % [freq, title_txt]
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_theme_font_size_override("font_size", 15)
	h.add_theme_color_override("font_color", accent)
	v.add_child(h)

	var b := Label.new()
	b.text = body_txt
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88))
	v.add_child(b)

	_channels_box.add_child(card)


func close_panel() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	GameState.pop_modal_pause()


func is_panel_open() -> bool:
	return _is_open


class _RadioDialStrip extends Control:
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.05, 0.055, 0.062, 0.95), true)
		draw_rect(r, Color(0.65, 0.62, 0.56, 0.40), false, 1.2)
		var y_mid: float = size.y * 0.52
		draw_line(Vector2(18.0, y_mid), Vector2(size.x - 18.0, y_mid), Color(0.76, 0.72, 0.64, 0.65), 1.4, true)
		for i in range(25):
			var t: float = float(i) / 24.0
			var x: float = lerpf(24.0, size.x - 24.0, t)
			var tick_h: float = 10.0 if (i % 4 == 0) else 5.0
			draw_line(Vector2(x, y_mid - tick_h), Vector2(x, y_mid + tick_h), Color(0.80, 0.76, 0.68, 0.55), 1.2, true)
		# Glowing amber tuning needle
		var nx: float = lerpf(24.0, size.x - 24.0, 0.62)
		draw_line(Vector2(nx, 5.0), Vector2(nx, size.y - 5.0), ShelterConstants.COLOR_ACCENT_ORANGE, 2.6, true)
