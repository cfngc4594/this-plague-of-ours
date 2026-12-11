class_name TradePanel
extends Control

## Pure currency-free Barter Trade Panel for Wandering Trader "Franko" (ref_03 chalkboard aesthetic).
## - 3-column responsive flow (Left: Franko's stock | Center: Offer scale & verdict | Right: OUR THINGS)
## - Live market fluctuation banner & Katia negotiation bonus display
## - Trade button stays strictly locked until pure barter valuation reaches acceptable fairness.

var _is_open: bool = false
var _player_offer: Dictionary = {} # String(item_id) -> int
var _trader_offer: Dictionary = {} # String(item_id) -> int
var _feedback_text: String = ""

var _modal_shell: VBoxContainer
var _market_lbl: Label
var _trader_list: VBoxContainer
var _warehouse_list: VBoxContainer
var _player_offer_list: VBoxContainer
var _trader_offer_list: VBoxContainer
var _scale_viz: _BarterScaleWidget
var _verdict_lbl: Label
var _feedback_lbl: Label
var _trade_btn: Button
var _clear_btn: Button


func setup() -> void:
	name = "TradePanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.024, 0.03, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_modal_shell = VBoxContainer.new()
	_modal_shell.custom_minimum_size = Vector2(1060.0, 580.0)
	_modal_shell.add_theme_constant_override("separation", 10)
	_modal_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_modal_shell)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 14)
	_modal_shell.add_child(hdr_row)

	var franko_tex: Texture2D = ModelLibrary.get_portrait_texture(&"trader_franko")
	if franko_tex != null:
		var p_frame := PanelContainer.new()
		p_frame.custom_minimum_size = Vector2(54.0, 54.0)
		var p_sb := StyleBoxFlat.new()
		p_sb.bg_color = ShelterConstants.COLOR_PAPER_WHITE
		p_sb.set_content_margin_all(3)
		p_frame.add_theme_stylebox_override("panel", p_sb)
		var p_rect := TextureRect.new()
		p_rect.texture = franko_tex
		p_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		p_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		p_rect.custom_minimum_size = Vector2(48.0, 48.0)
		p_frame.add_child(p_rect)
		hdr_row.add_child(p_frame)

	var title := Label.new()
	title.text = "BARTER  ·  流浪商人「弗兰科」以物易物"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	hdr_row.add_child(title)

	_market_lbl = Label.new()
	_market_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_market_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_market_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_market_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_market_lbl.add_theme_font_size_override("font_size", 12)
	_market_lbl.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78))
	hdr_row.add_child(_market_lbl)

	# 3-Column Chalkboard Main Body
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	_modal_shell.add_child(columns)

	# Left Column: Franko's Stock
	var left_card: PanelContainer = ChalkIcons.make_chalk_board_panel(5.5, 16, 14)
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_card.size_flags_stretch_ratio = 1.0
	columns.add_child(left_card)
	_trader_list = _build_column_scroll(left_card, "弗兰科的存货（点击换取 +1）", Color(0.95, 0.94, 0.90))

	# Center Column: Dual Offers + Tilting Barter Scale + Verdict
	var mid_card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.0, 16, 14)
	mid_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_card.size_flags_stretch_ratio = 1.08
	columns.add_child(mid_card)

	var mid_v := VBoxContainer.new()
	mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_v.add_theme_constant_override("separation", 8)
	mid_card.add_child(mid_v)

	_scale_viz = _BarterScaleWidget.new()
	_scale_viz.custom_minimum_size = Vector2(240.0, 72.0)
	mid_v.add_child(_scale_viz)

	_verdict_lbl = Label.new()
	_verdict_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_verdict_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_verdict_lbl.add_theme_font_size_override("font_size", 14)
	mid_v.add_child(_verdict_lbl)

	var offer_split := HBoxContainer.new()
	offer_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	offer_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	offer_split.add_theme_constant_override("separation", 10)
	mid_v.add_child(offer_split)

	var t_box := VBoxContainer.new()
	t_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	offer_split.add_child(t_box)
	_trader_offer_list = _build_sub_scroll(t_box, "商人给出（点击 -1）", ShelterConstants.COLOR_ACCENT_ORANGE)

	var p_box := VBoxContainer.new()
	p_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	offer_split.add_child(p_box)
	_player_offer_list = _build_sub_scroll(p_box, "我方出价（点击 -1）", Color(0.76, 0.88, 0.78))

	_feedback_lbl = Label.new()
	_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_feedback_lbl.add_theme_color_override("font_color", Color(0.94, 0.78, 0.46))
	mid_v.add_child(_feedback_lbl)

	# Right Column: Player's OUR THINGS Warehouse
	var right_card: PanelContainer = ChalkIcons.make_chalk_board_panel(5.5, 16, 14)
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.size_flags_stretch_ratio = 1.0
	columns.add_child(right_card)
	_warehouse_list = _build_column_scroll(right_card, "我家公共仓库（点击出价 +1）", Color(0.84, 0.92, 0.86))

	# Footer Action Buttons
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	_modal_shell.add_child(btn_row)

	var pause_btn: Button = ChalkIcons.make_paper_button("暂别（稍后再谈）", false, Vector2(158.0, 38.0))
	pause_btn.pressed.connect(close_panel)
	btn_row.add_child(pause_btn)

	var leave_btn: Button = ChalkIcons.make_dark_button("送走商人", Vector2(110.0, 38.0))
	leave_btn.pressed.connect(_on_dismiss_trader_pressed)
	btn_row.add_child(leave_btn)

	_clear_btn = ChalkIcons.make_dark_button("清空报价", Vector2(104.0, 38.0))
	_clear_btn.pressed.connect(func() -> void:
		_player_offer.clear()
		_trader_offer.clear()
		_feedback_text = ""
		_refresh_all()
	)
	btn_row.add_child(_clear_btn)

	_trade_btn = ChalkIcons.make_paper_button("成交  TRADE", true, Vector2(174.0, 38.0))
	_trade_btn.pressed.connect(_on_confirm_trade_pressed)
	btn_row.add_child(_trade_btn)


func _build_column_scroll(parent_card: PanelContainer, title_txt: String, col: Color) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	parent_card.add_child(vb)

	var hdr := Label.new()
	hdr.text = title_txt
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.add_theme_color_override("font_color", col)
	vb.add_child(hdr)

	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)

	var list_v := VBoxContainer.new()
	list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_v.add_theme_constant_override("separation", 5)
	sc.add_child(list_v)
	return list_v


func _build_sub_scroll(parent_v: VBoxContainer, title_txt: String, col: Color) -> VBoxContainer:
	var hdr := Label.new()
	hdr.text = title_txt
	hdr.add_theme_font_size_override("font_size", 12)
	hdr.add_theme_color_override("font_color", col)
	parent_v.add_child(hdr)

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.065, 0.78)
	sb.border_color = Color(0.55, 0.54, 0.52, 0.30)
	sb.set_border_width_all(1)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	frame.add_theme_stylebox_override("panel", sb)
	parent_v.add_child(frame)

	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(sc)

	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 4)
	sc.add_child(lv)
	return lv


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
		clampf(vp.x - 56.0, 760.0, 1100.0),
		clampf(vp.y - 48.0, 470.0, 620.0)
	)


func open_panel() -> void:
	_sync_responsive_size()
	_player_offer.clear()
	_trader_offer.clear()
	_feedback_text = ""
	if not _is_open:
		_is_open = true
		visible = true
		GameState.push_modal_pause()
	_refresh_all()


func close_panel() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	_player_offer.clear()
	_trader_offer.clear()
	GameState.pop_modal_pause()


func is_panel_open() -> bool:
	return _is_open


func _refresh_all() -> void:
	if GameState.run_state == null:
		return
	var rs: RunState = GameState.run_state
	var mev: Dictionary = WeatherSystem.get_market_event(rs.market_event_id)
	var neg: float = GameState.get_active_trade_negotiation_bonus()
	var neg_tag: String = "  |  卡蒂娅交涉加成 +12%" if neg > 1.01 else ""
	_market_lbl.text = "今日行情：%s%s" % [String(mev["title"]), neg_tag]

	_rebuild_trader_stock_list()
	_rebuild_warehouse_list()
	_rebuild_offer_column(_trader_offer_list, _trader_offer, true)
	_rebuild_offer_column(_player_offer_list, _player_offer, false)

	var eval: Dictionary = DayEventDatabase.evaluate_barter_offer(
		_player_offer, _trader_offer, rs.market_event_id, neg
	)
	_scale_viz.set_state(float(eval["tilt"]), String(eval["tier"]))
	_verdict_lbl.text = String(eval["verdict"])
	match String(eval["tier"]):
		"great":
			_verdict_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_GOOD_GREEN)
		"fair":
			_verdict_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.84))
		"close":
			_verdict_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
		"far":
			_verdict_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_DANGER_RED)
		_:
			_verdict_lbl.add_theme_color_override("font_color", Color(0.76, 0.75, 0.72))

	_trade_btn.disabled = not bool(eval["acceptable"])
	_clear_btn.disabled = _player_offer.is_empty() and _trader_offer.is_empty()
	_feedback_lbl.text = _feedback_text


func _rebuild_trader_stock_list() -> void:
	for c in _trader_list.get_children():
		c.queue_free()
	var rs: RunState = GameState.run_state
	var stock: Dictionary = rs.visitor_state.get("trader_stock", {})
	var any_item: bool = false
	for iid in ItemDatabase.ITEM_ORDER:
		var k: String = String(iid)
		var total_have: int = int(stock.get(k, 0))
		var offered: int = int(_trader_offer.get(k, 0))
		var rem: int = total_have - offered
		if total_have <= 0:
			continue
		any_item = true
		var mult: float = WeatherSystem.get_market_price_multiplier(rs.market_event_id, iid)
		var price_tag: String = " ↑" if mult > 1.05 else (" ↓" if mult < 0.95 else "")
		_trader_list.add_child(_make_stock_row(
			iid, rem, price_tag, rem > 0, "换 +1",
			func() -> void:
				_trader_offer[k] = int(_trader_offer.get(k, 0)) + 1
				_feedback_text = ""
				_refresh_all()
		))
	if not any_item:
		var empty_l := Label.new()
		empty_l.text = "弗兰科今天已无剩余货物。"
		empty_l.add_theme_font_size_override("font_size", 12)
		empty_l.add_theme_color_override("font_color", Color(0.62, 0.62, 0.60))
		_trader_list.add_child(empty_l)


func _rebuild_warehouse_list() -> void:
	for c in _warehouse_list.get_children():
		c.queue_free()
	var rs: RunState = GameState.run_state
	var any_item: bool = false
	for iid in ItemDatabase.ITEM_ORDER:
		var k: String = String(iid)
		var total_have: int = rs.get_item_count(iid)
		var offered: int = int(_player_offer.get(k, 0))
		var rem: int = total_have - offered
		if total_have <= 0:
			continue
		any_item = true
		var mult: float = WeatherSystem.get_market_price_multiplier(rs.market_event_id, iid)
		var price_tag: String = " ↑" if mult > 1.05 else (" ↓" if mult < 0.95 else "")
		_warehouse_list.add_child(_make_stock_row(
			iid, rem, price_tag, rem > 0, "出 +1",
			func() -> void:
				_player_offer[k] = int(_player_offer.get(k, 0)) + 1
				_feedback_text = ""
				_refresh_all()
		))
	if not any_item:
		var empty_l := Label.new()
		empty_l.text = "公共仓库暂时空空如也。"
		empty_l.add_theme_font_size_override("font_size", 12)
		empty_l.add_theme_color_override("font_color", Color(0.62, 0.62, 0.60))
		_warehouse_list.add_child(empty_l)


func _make_stock_row(
	iid: StringName,
	rem: int,
	price_tag: String,
	enabled: bool,
	btn_txt: String,
	on_click: Callable
) -> PanelContainer:
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.115, 0.125, 0.86)
	sb.border_color = Color(0.72, 0.71, 0.68, 0.24)
	sb.set_border_width_all(1)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	row.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	row.add_child(hb)

	var ic := _TradeItemIcon.new()
	ic.setup(iid)
	ic.custom_minimum_size = Vector2(22.0, 22.0)
	hb.add_child(ic)

	var lbl := Label.new()
	lbl.text = "%s%s  x%d" % [ItemDatabase.get_item_name(iid), price_tag, rem]
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.90) if rem > 0 else Color(0.50, 0.50, 0.48))
	hb.add_child(lbl)

	var btn: Button = ChalkIcons.make_dark_button(btn_txt, Vector2(54.0, 24.0))
	btn.disabled = not enabled
	btn.pressed.connect(on_click)
	hb.add_child(btn)
	return row


func _rebuild_offer_column(list_v: VBoxContainer, offer_dict: Dictionary, is_trader_side: bool) -> void:
	for c in list_v.get_children():
		c.queue_free()
	var any_item: bool = false
	for iid in ItemDatabase.ITEM_ORDER:
		var k: String = String(iid)
		var q: int = int(offer_dict.get(k, 0))
		if q <= 0:
			continue
		any_item = true
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		list_v.add_child(hb)

		var lbl := Label.new()
		lbl.text = "%s x%d" % [ItemDatabase.get_item_name(iid), q]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.90))
		hb.add_child(lbl)

		var rm_btn: Button = ChalkIcons.make_dark_button("-1", Vector2(32.0, 22.0))
		rm_btn.pressed.connect(func() -> void:
			var next_q: int = int(offer_dict.get(k, 0)) - 1
			if next_q <= 0:
				offer_dict.erase(k)
			else:
				offer_dict[k] = next_q
			_feedback_text = ""
			_refresh_all()
		)
		hb.add_child(rm_btn)

	if not any_item:
		var ph := Label.new()
		ph.text = "（待选货物）" if is_trader_side else "（待添筹码）"
		ph.add_theme_font_size_override("font_size", 11)
		ph.add_theme_color_override("font_color", Color(0.52, 0.52, 0.50))
		list_v.add_child(ph)


func _on_confirm_trade_pressed() -> void:
	var res: Dictionary = GameState.execute_barter_trade(_player_offer, _trader_offer)
	_feedback_text = String(res.get("summary", ""))
	if bool(res.get("ok", false)):
		_player_offer.clear()
		_trader_offer.clear()
	_refresh_all()


func _on_dismiss_trader_pressed() -> void:
	close_panel()
	GameState.dismiss_trader()


class _TradeItemIcon extends Control:
	var _iid: StringName = &""
	func setup(p_iid: StringName) -> void:
		_iid = p_iid
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		ChalkIcons.draw_icon(self, _iid, size * 0.5, 9.5, Color(0.95, 0.94, 0.90))


class _BarterScaleWidget extends Control:
	var _tilt: float = 0.0
	var _tier: String = "empty"

	func set_state(p_tilt: float, p_tier: String) -> void:
		_tilt = clampf(p_tilt, -1.0, 1.0)
		_tier = p_tier
		queue_redraw()

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y * 0.56)
		var col := Color(0.84, 0.83, 0.80)
		match _tier:
			"great":
				col = ShelterConstants.COLOR_GOOD_GREEN
			"fair":
				col = Color(0.95, 0.94, 0.86)
			"close":
				col = ShelterConstants.COLOR_ACCENT_ORANGE
			"far":
				col = ShelterConstants.COLOR_DANGER_RED

		# Center pillar & base
		draw_line(c + Vector2(0.0, -24.0), c + Vector2(0.0, 22.0), col, 2.4, true)
		draw_line(c + Vector2(-24.0, 22.0), c + Vector2(24.0, 22.0), col, 3.0, true)

		# Tilted balance beam (positive tilt = player offers more -> right side dips slightly)
		var ang: float = _tilt * 0.28
		var half_w: float = 74.0
		var left_pt := c + Vector2(0.0, -18.0) + Vector2(-cos(ang), -sin(ang)) * half_w
		var right_pt := c + Vector2(0.0, -18.0) + Vector2(cos(ang), sin(ang)) * half_w
		draw_line(left_pt, right_pt, col, 2.6, true)
		draw_circle(c + Vector2(0.0, -18.0), 3.6, col)

		# Left pan (Trader offer) & Right pan (Player offer)
		for pt in [left_pt, right_pt]:
			var pan_y: float = pt.y + 22.0
			draw_line(pt, Vector2(pt.x - 12.0, pan_y), col, 1.4, true)
			draw_line(pt, Vector2(pt.x + 12.0, pan_y), col, 1.4, true)
			draw_arc(Vector2(pt.x, pan_y), 14.0, 0.0, PI, 14, col, 2.2, true)
