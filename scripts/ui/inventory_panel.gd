class_name InventoryPanel
extends Control

## OUR THINGS (公共仓库) two-card chalkboard modal matching ref_03 aesthetic.
## Uses responsive container flow so all 12 items & consumable details fit cleanly at 1280x720+.

var _is_open: bool = false
var _selected_item_id: StringName = &""
var _target_survivor_id: StringName = &""

var _modal_shell: VBoxContainer
var _grid_vbox: VBoxContainer
var _detail_title: Label
var _detail_count: Label
var _detail_desc: Label
var _detail_icon: _LargeIconBox
var _survivor_btn_row: HFlowContainer
var _survivor_stat_lbl: Label
var _feedback_lbl: Label
var _use_btn: Button


func setup() -> void:
	name = "InventoryPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.03, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_modal_shell = VBoxContainer.new()
	_modal_shell.custom_minimum_size = Vector2(920.0, 540.0)
	_modal_shell.add_theme_constant_override("separation", 10)
	_modal_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_modal_shell)

	var header := Label.new()
	header.text = "OUR THINGS  ·  公共仓库"
	header.add_theme_font_size_override("font_size", 26)
	header.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	_modal_shell.add_child(header)

	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 18)
	_modal_shell.add_child(split)

	# Left chalkboard card (Inventory Grid)
	var left_card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.0, 20, 18)
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.size_flags_stretch_ratio = 1.15
	left_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(left_card)

	var lvbox := VBoxContainer.new()
	lvbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lvbox.add_theme_constant_override("separation", 8)
	left_card.add_child(lvbox)

	var lsub := Label.new()
	lsub.text = "庇护所全部物资储备"
	lsub.add_theme_font_size_override("font_size", 16)
	lsub.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	lvbox.add_child(lsub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvbox.add_child(scroll)

	_grid_vbox = VBoxContainer.new()
	_grid_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(_grid_vbox)

	# Right Column: Detail Card + Natural Action Buttons Footer
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 0.92
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 12)
	split.add_child(right_col)

	var right_card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.0, 22, 18)
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(right_card)

	var rscroll := ScrollContainer.new()
	rscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_card.add_child(rscroll)

	var rvbox := VBoxContainer.new()
	rvbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvbox.add_theme_constant_override("separation", 10)
	rscroll.add_child(rvbox)

	_detail_title = Label.new()
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_title.add_theme_font_size_override("font_size", 21)
	_detail_title.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	rvbox.add_child(_detail_title)

	_detail_count = Label.new()
	_detail_count.add_theme_font_size_override("font_size", 12)
	_detail_count.add_theme_color_override("font_color", Color(0.75, 0.74, 0.72))
	rvbox.add_child(_detail_count)

	var top_info := HBoxContainer.new()
	top_info.add_theme_constant_override("separation", 14)
	rvbox.add_child(top_info)

	_detail_icon = _LargeIconBox.new()
	_detail_icon.custom_minimum_size = Vector2(72.0, 72.0)
	top_info.add_child(_detail_icon)

	_detail_desc = Label.new()
	_detail_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.add_theme_font_size_override("font_size", 13)
	_detail_desc.add_theme_color_override("font_color", Color(0.90, 0.89, 0.86))
	top_info.add_child(_detail_desc)

	var sep := HSeparator.new()
	rvbox.add_child(sep)

	var tgt_hdr := Label.new()
	tgt_hdr.text = "使用对象（点击切换幸存者）"
	tgt_hdr.add_theme_font_size_override("font_size", 12)
	tgt_hdr.add_theme_color_override("font_color", Color(0.78, 0.77, 0.74))
	rvbox.add_child(tgt_hdr)

	_survivor_btn_row = HFlowContainer.new()
	_survivor_btn_row.add_theme_constant_override("h_separation", 8)
	_survivor_btn_row.add_theme_constant_override("v_separation", 6)
	rvbox.add_child(_survivor_btn_row)

	_survivor_stat_lbl = Label.new()
	_survivor_stat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_survivor_stat_lbl.add_theme_font_size_override("font_size", 12)
	_survivor_stat_lbl.add_theme_color_override("font_color", Color(0.86, 0.85, 0.82))
	rvbox.add_child(_survivor_stat_lbl)

	_feedback_lbl = Label.new()
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_feedback_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	rvbox.add_child(_feedback_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 18)
	right_col.add_child(btn_row)

	var exit_btn: Button = ChalkIcons.make_paper_button("关闭  EXIT", false, Vector2(138.0, 38.0))
	exit_btn.pressed.connect(close_panel)
	btn_row.add_child(exit_btn)

	_use_btn = ChalkIcons.make_paper_button("使用  USE", true, Vector2(180.0, 38.0))
	_use_btn.pressed.connect(_on_use_pressed)
	btn_row.add_child(_use_btn)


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
		clampf(vp.x - 72.0, 700.0, 940.0),
		clampf(vp.y - 56.0, 450.0, 570.0)
	)


func open_panel() -> void:
	_sync_responsive_size()
	if not _is_open:
		_is_open = true
		visible = true
		GameState.push_modal_pause()
	_target_survivor_id = GameState.selected_survivor_id
	_feedback_lbl.text = ""
	_select_first_available_if_needed()
	_refresh_all()


func close_panel() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	GameState.pop_modal_pause()


func is_panel_open() -> bool:
	return _is_open


func _select_first_available_if_needed() -> void:
	if GameState.run_state == null:
		return
	if _selected_item_id != &"" and GameState.run_state.get_item_count(_selected_item_id) > 0:
		return
	for iid in ItemDatabase.ITEM_ORDER:
		if GameState.run_state.get_item_count(iid) > 0:
			_selected_item_id = iid
			return
	_selected_item_id = ItemDatabase.ITEM_ORDER[0]


func _refresh_all() -> void:
	_rebuild_grid()
	_rebuild_survivor_row()
	_refresh_detail()


func _rebuild_grid() -> void:
	for c in _grid_vbox.get_children():
		c.queue_free()
	if GameState.run_state == null:
		return

	for cat in ItemDatabase.CATEGORY_ORDER:
		var cat_items: Array[StringName] = []
		for iid in ItemDatabase.ITEM_ORDER:
			var d: Dictionary = ItemDatabase.get_item(iid)
			if d.get("category", &"") == cat:
				cat_items.append(iid)
		if cat_items.is_empty():
			continue

		var cat_lbl := Label.new()
		cat_lbl.text = ItemDatabase.get_category_label(cat)
		cat_lbl.add_theme_font_size_override("font_size", 12)
		cat_lbl.add_theme_color_override("font_color", Color(0.75, 0.74, 0.71))
		_grid_vbox.add_child(cat_lbl)

		var row := HFlowContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 8)
		_grid_vbox.add_child(row)

		for iid in cat_items:
			var cnt: int = GameState.run_state.get_item_count(iid)
			var tile := _StockTile.new()
			tile.setup(iid, cnt, iid == _selected_item_id)
			tile.tile_clicked.connect(func(clicked_id: StringName) -> void:
				_selected_item_id = clicked_id
				_feedback_lbl.text = ""
				_refresh_all()
			)
			row.add_child(tile)


func _rebuild_survivor_row() -> void:
	for c in _survivor_btn_row.get_children():
		c.queue_free()
	for s in GameState.get_all_survivors():
		if not (s is SurvivorAgent):
			continue
		var agent := s as SurvivorAgent
		var btn: Button = ChalkIcons.make_dark_button(agent.display_name, Vector2(92.0, 28.0))
		if agent.survivor_id == _target_survivor_id:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.24, 0.16, 0.08, 0.96)
			sb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
			sb.set_border_width_all(2)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", sb)
		btn.pressed.connect(func() -> void:
			_target_survivor_id = agent.survivor_id
			GameState.select_survivor(agent.survivor_id)
			_feedback_lbl.text = ""
			_rebuild_survivor_row()
			_refresh_detail()
		)
		_survivor_btn_row.add_child(btn)


func _refresh_detail() -> void:
	if GameState.run_state == null:
		return
	var data: Dictionary = ItemDatabase.get_item(_selected_item_id)
	var cnt: int = GameState.run_state.get_item_count(_selected_item_id)
	_detail_title.text = data.get("name", "未选择")
	_detail_count.text = "公共仓库库存: %d" % cnt
	_detail_desc.text = data.get("description", "")
	_detail_icon.set_icon(_selected_item_id)

	var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(_target_survivor_id)
	var snode: Node = GameState.get_survivor(_target_survivor_id)
	var sname: String = snode.display_name if is_instance_valid(snode) else ""
	if st != null:
		_survivor_stat_lbl.text = "%s 当前：饥饿[%s] · 疲劳[%s] · 健康[%s] · 心情[%s]" % [
			sname, st.get_hunger_tier(), st.get_fatigue_tier(), st.get_health_tier(), st.get_mood_tier()
		]
	else:
		_survivor_stat_lbl.text = ""

	var consumable: bool = ItemDatabase.is_consumable(_selected_item_id)
	if consumable and cnt > 0:
		_use_btn.disabled = false
		_use_btn.text = "%s (%s)" % [data.get("use_verb", "使用"), sname]
	elif consumable:
		_use_btn.disabled = true
		_use_btn.text = "库存不足"
	else:
		_use_btn.disabled = true
		_use_btn.text = "非直接消耗品"


func _on_use_pressed() -> void:
	var res: Dictionary = GameState.use_item_on_survivor(_selected_item_id, _target_survivor_id)
	_feedback_lbl.text = res.get("summary", "")
	_refresh_all()


class _LargeIconBox extends Control:
	var _icon_id: StringName = &""
	func set_icon(p_id: StringName) -> void:
		_icon_id = p_id
		queue_redraw()
	func _draw() -> void:
		ChalkIcons.draw_corner_brackets(self, Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(0.65, 0.65, 0.63, 0.55), 10.0, 1.5)
		if _icon_id != &"":
			ChalkIcons.draw_icon(self, _icon_id, size * 0.5, 22.0, Color(0.96, 0.95, 0.92))


class _StockTile extends Control:
	signal tile_clicked(item_id: StringName)

	var _item_id: StringName = &""
	var _count: int = 0
	var _selected: bool = false
	var _hovered: bool = false

	func setup(p_id: StringName, p_count: int, p_sel: bool) -> void:
		_item_id = p_id
		_count = p_count
		_selected = p_sel
		custom_minimum_size = Vector2(78.0, 68.0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

		var lbl := Label.new()
		lbl.text = "%s x%d" % [ItemDatabase.get_item_name(p_id), p_count]
		lbl.position = Vector2(2.0, 48.0)
		lbl.size = Vector2(74.0, 18.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88) if p_count > 0 else Color(0.48, 0.48, 0.47))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lbl)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				accept_event()
				tile_clicked.emit(_item_id)

	func _draw() -> void:
		var r := Rect2(Vector2(2, 2), size - Vector2(4, 4))
		var bracket_col := ShelterConstants.COLOR_ACCENT_ORANGE if _selected else (Color(0.88, 0.87, 0.84, 0.85) if _hovered else Color(0.55, 0.55, 0.54, 0.45))
		ChalkIcons.draw_corner_brackets(self, r, bracket_col, 9.0, 2.0 if _selected else 1.4)
		var ic_col := Color(0.96, 0.95, 0.92) if _count > 0 else Color(0.45, 0.45, 0.44, 0.55)
		ChalkIcons.draw_icon(self, _item_id, Vector2(size.x * 0.5, 25.0), 14.0, ic_col)
