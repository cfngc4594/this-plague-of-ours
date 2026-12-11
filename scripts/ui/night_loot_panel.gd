class_name NightLootPanel
extends Control

## Two-column chalkboard Night Scavenging Loot & Finite-Slot Backpack modal.
## Uses fully responsive container flow so 1280x720 and HiDPI screens never clip slots or buttons.

var _is_open: bool = false
var _backpack_only: bool = false
var _container_id: StringName = &""
var _container_title: String = ""
var _selected_inspect_item: StringName = &""

var _modal_shell: VBoxContainer
var _header_lbl: Label
var _left_title_lbl: Label
var _left_sub_lbl: Label
var _left_content_vbox: VBoxContainer
var _right_title_lbl: Label
var _right_sub_lbl: Label
var _right_flow: HFlowContainer
var _feedback_lbl: Label
var _take_all_btn: Button
var _exit_btn: Button


func setup() -> void:
	name = "NightLootPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.015, 0.018, 0.025, 0.76)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_modal_shell = VBoxContainer.new()
	_modal_shell.custom_minimum_size = Vector2(960.0, 560.0)
	_modal_shell.add_theme_constant_override("separation", 12)
	_modal_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_modal_shell)

	_header_lbl = Label.new()
	_header_lbl.add_theme_font_size_override("font_size", 24)
	_header_lbl.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	_modal_shell.add_child(_header_lbl)

	var cards_row := HBoxContainer.new()
	cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_row.add_theme_constant_override("separation", 16)
	_modal_shell.add_child(cards_row)

	# Left chalkboard card (Container Loot OR Backpack Inspection Details)
	var left_card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.0, 20, 16)
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_row.add_child(left_card)

	var lvbox := VBoxContainer.new()
	lvbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lvbox.add_theme_constant_override("separation", 8)
	left_card.add_child(lvbox)

	_left_title_lbl = Label.new()
	_left_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_left_title_lbl.add_theme_font_size_override("font_size", 18)
	_left_title_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	lvbox.add_child(_left_title_lbl)

	_left_sub_lbl = Label.new()
	_left_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_left_sub_lbl.add_theme_font_size_override("font_size", 11)
	_left_sub_lbl.add_theme_color_override("font_color", Color(0.75, 0.74, 0.72))
	lvbox.add_child(_left_sub_lbl)

	var lscroll := ScrollContainer.new()
	lscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvbox.add_child(lscroll)

	_left_content_vbox = VBoxContainer.new()
	_left_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_content_vbox.add_theme_constant_override("separation", 7)
	lscroll.add_child(_left_content_vbox)

	# Right chalkboard card (Finite-Slot Backpack Flow Grid)
	var right_card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.0, 20, 16)
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_row.add_child(right_card)

	var rvbox := VBoxContainer.new()
	rvbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rvbox.add_theme_constant_override("separation", 8)
	right_card.add_child(rvbox)

	_right_title_lbl = Label.new()
	_right_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_title_lbl.add_theme_font_size_override("font_size", 18)
	_right_title_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	rvbox.add_child(_right_title_lbl)

	_right_sub_lbl = Label.new()
	_right_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right_sub_lbl.add_theme_font_size_override("font_size", 11)
	_right_sub_lbl.add_theme_color_override("font_color", Color(0.75, 0.74, 0.72))
	rvbox.add_child(_right_sub_lbl)

	var rscroll := ScrollContainer.new()
	rscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rvbox.add_child(rscroll)

	_right_flow = HFlowContainer.new()
	_right_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_flow.add_theme_constant_override("h_separation", 8)
	_right_flow.add_theme_constant_override("v_separation", 8)
	rscroll.add_child(_right_flow)

	_feedback_lbl = Label.new()
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_feedback_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	rvbox.add_child(_feedback_lbl)

	# Bottom action buttons naturally in vertical flow
	var btn_row := HBoxContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 24)
	_modal_shell.add_child(btn_row)

	_exit_btn = ChalkIcons.make_paper_button("离开  EXIT", false, Vector2(160.0, 38.0))
	_exit_btn.pressed.connect(close_panel)
	btn_row.add_child(_exit_btn)

	_take_all_btn = ChalkIcons.make_paper_button("尽力全拿  TAKE ALL", true, Vector2(204.0, 38.0))
	_take_all_btn.pressed.connect(_on_take_all)
	btn_row.add_child(_take_all_btn)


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
		clampf(vp.x - 72.0, 700.0, 980.0),
		clampf(vp.y - 56.0, 450.0, 590.0)
	)


func open_for_container(container_id: StringName, title: String) -> void:
	_backpack_only = false
	_container_id = container_id
	_container_title = title
	_feedback_lbl.text = ""
	GameState.inspected_container_id = container_id
	_sync_responsive_size()
	if not _is_open:
		_is_open = true
		visible = true
		GameState.push_modal_pause()
	_refresh_all()


func open_backpack_only() -> void:
	_backpack_only = true
	_container_id = &""
	_container_title = ""
	_feedback_lbl.text = ""
	GameState.inspected_container_id = &""
	_sync_responsive_size()
	if not _is_open:
		_is_open = true
		visible = true
		GameState.push_modal_pause()
	_refresh_all()


func close_panel() -> void:
	if not _is_open:
		return
	var closed_cid: StringName = _container_id
	_is_open = false
	visible = false
	_container_id = &""
	GameState.inspected_container_id = &""
	GameState.pop_modal_pause()

	if closed_cid != &"":
		var bundle: Node = GameState.get_interactable(StringName("loot_%s" % String(closed_cid)))
		if bundle is LootBundle:
			(bundle as LootBundle).check_empty_cleanup()


func is_panel_open() -> bool:
	return _is_open


func _refresh_all() -> void:
	var bp: BackpackInventory = GameState.night_backpack
	var used: int = bp.get_used_slots() if bp != null else 0
	var cap: int = bp.capacity if bp != null else ShelterConstants.DEFAULT_BACKPACK_SLOTS

	if _backpack_only:
		_header_lbl.text = "BACKPACK  ·  随身背包"
		_left_title_lbl.text = "物品详情"
		_left_sub_lbl.text = "点击右侧背包格查看物品说明与堆叠上限。"
		_right_title_lbl.text = "随身背包  （已用 %d / %d 格）" % [used, cap]
		_right_sub_lbl.text = "撤离回家后，背包内所有物资与工具将自动汇入庇护所公共仓库。"
		_take_all_btn.visible = false
	else:
		_header_lbl.text = "SCAVENGE  ·  夜间搜刮"
		_left_title_lbl.text = "容器物资 · %s" % _container_title
		_left_sub_lbl.text = "点击装入背包；留在这里的物资会持久保留，下次夜晚仍可来取。"
		_right_title_lbl.text = "随身背包  （已用 %d / %d 格）" % [used, cap]
		_right_sub_lbl.text = "点击任意背包格可将 1 件物品放回容器，腾出格子做取舍。"
		_take_all_btn.visible = true

	_rebuild_left_column()
	_rebuild_backpack_grid()


func _rebuild_left_column() -> void:
	for c in _left_content_vbox.get_children():
		c.queue_free()

	if _backpack_only:
		_render_inspect_details()
		return

	if GameState.run_state == null:
		return
	var loot: Dictionary = GameState.run_state.get_world_container_loot(_container_id, GameState.active_location_id)
	var has_any: bool = false

	for iid in ItemDatabase.ITEM_ORDER:
		var amt: int = int(loot.get(String(iid), 0))
		if amt <= 0:
			continue
		has_any = true
		_left_content_vbox.add_child(_make_container_row(iid, amt))

	if not has_any:
		var empty := Label.new()
		empty.text = "容器目前为空（可点击右侧背包格将物品暂存于此）。"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_size_override("font_size", 13)
		empty.add_theme_color_override("font_color", Color(0.62, 0.62, 0.60))
		_left_content_vbox.add_child(empty)

	_take_all_btn.disabled = not has_any


func _render_inspect_details() -> void:
	var bp: BackpackInventory = GameState.night_backpack
	if bp == null or bp.slots.is_empty():
		var empty := Label.new()
		empty.text = "背包目前空空如也。快去搜刮这栋建筑里的柜子与废墟吧！"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_size_override("font_size", 13)
		empty.add_theme_color_override("font_color", Color(0.72, 0.72, 0.70))
		_left_content_vbox.add_child(empty)
		return

	if _selected_inspect_item == &"" or not bp.has_item(_selected_inspect_item):
		_selected_inspect_item = bp.slots[0]["item_id"]

	var info: Dictionary = ItemDatabase.get_item(_selected_inspect_item)
	var title := Label.new()
	title.text = "%s（随身携带 x%d · 每格上限 %d）" % [
		info.get("name", String(_selected_inspect_item)),
		bp.get_item_count(_selected_inspect_item),
		ItemDatabase.get_max_stack(_selected_inspect_item),
	]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.96, 0.95, 0.91))
	_left_content_vbox.add_child(title)

	var desc := Label.new()
	desc.text = String(info.get("description", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.84, 0.83, 0.80))
	_left_content_vbox.add_child(desc)


func _make_container_row(item_id: StringName, count: int) -> Control:
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.115, 0.125, 0.86)
	sb.border_color = Color(0.75, 0.74, 0.70, 0.25)
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	row.add_child(hbox)

	var ic := _IconWidget.new()
	ic.setup(item_id, 12.0)
	ic.custom_minimum_size = Vector2(28.0, 28.0)
	hbox.add_child(ic)

	var lbl := Label.new()
	lbl.text = "%s x%d  (%d/格)" % [ItemDatabase.get_item_name(item_id), count, ItemDatabase.get_max_stack(item_id)]
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.91))
	hbox.add_child(lbl)

	var room: int = GameState.night_backpack.get_max_addable(item_id) if GameState.night_backpack != null else 0
	var take_btn: Button = ChalkIcons.make_dark_button("装入 +1" if room > 0 else "背包已满", Vector2(78.0, 28.0))
	take_btn.disabled = (room <= 0)
	take_btn.pressed.connect(func() -> void:
		var moved: int = GameState.transfer_container_to_backpack(_container_id, item_id, 1)
		if moved <= 0:
			_feedback_lbl.text = "背包空间不足！请点击右侧背包格将不需要的物品放回容器。"
		else:
			_feedback_lbl.text = "已将 %s x1 装入背包。" % ItemDatabase.get_item_name(item_id)
		_refresh_all()
	)
	hbox.add_child(take_btn)

	return row


func _rebuild_backpack_grid() -> void:
	for c in _right_flow.get_children():
		c.queue_free()

	var bp: BackpackInventory = GameState.night_backpack
	if bp == null:
		return

	for i in range(bp.capacity):
		var tile := _BackpackSlotTile.new()
		if i < bp.slots.size():
			var s: Dictionary = bp.slots[i]
			var iid: StringName = s["item_id"]
			var cnt: int = int(s["count"])
			var max_s: int = ItemDatabase.get_max_stack(iid)
			var is_sel: bool = _backpack_only and iid == _selected_inspect_item
			tile.setup_occupied(i, iid, cnt, max_s, not _backpack_only, is_sel)
			tile.slot_clicked.connect(func(slot_idx: int) -> void:
				if _backpack_only:
					_selected_inspect_item = iid
					_refresh_all()
				else:
					var dropped: int = GameState.transfer_backpack_slot_to_container(_container_id, slot_idx, 1)
					if dropped > 0:
						_feedback_lbl.text = "已将 %s x1 放回容器，腾出了空间。" % ItemDatabase.get_item_name(iid)
					_refresh_all()
			)
		else:
			tile.setup_empty()
		_right_flow.add_child(tile)


func _on_take_all() -> void:
	var moved: int = GameState.transfer_all_container_to_backpack(_container_id)
	var still_left: bool = GameState.run_state != null and GameState.run_state.has_world_container_loot(_container_id, GameState.active_location_id)
	if still_left:
		_feedback_lbl.text = "已尽力装入 %d 件物品，但背包已满！可放回部分物品再做取舍。" % moved
		_refresh_all()
	else:
		close_panel()


class _IconWidget extends Control:
	var _icon_id: StringName = &""
	var _rad: float = 12.0
	func setup(p_id: StringName, p_rad: float) -> void:
		_icon_id = p_id
		_rad = p_rad
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		ChalkIcons.draw_icon(self, _icon_id, size * 0.5, _rad, Color(0.95, 0.94, 0.91))


class _BackpackSlotTile extends Control:
	signal slot_clicked(slot_idx: int)

	var _slot_idx: int = -1
	var _occupied: bool = false
	var _item_id: StringName = &""
	var _selected: bool = false
	var _hovered: bool = false
	var _can_drop: bool = false

	func setup_occupied(p_idx: int, p_item_id: StringName, count: int, max_stack: int, can_drop: bool, is_sel: bool) -> void:
		_slot_idx = p_idx
		_occupied = true
		_item_id = p_item_id
		_can_drop = can_drop
		_selected = is_sel
		custom_minimum_size = Vector2(92.0, 76.0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

		var name_lbl := Label.new()
		name_lbl.text = ItemDatabase.get_item_name(p_item_id)
		name_lbl.position = Vector2(2.0, 44.0)
		name_lbl.size = Vector2(88.0, 14.0)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 10)
		name_lbl.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(name_lbl)

		var cnt_lbl := Label.new()
		cnt_lbl.text = "%d/%d" % [count, max_stack]
		cnt_lbl.position = Vector2(2.0, 58.0)
		cnt_lbl.size = Vector2(88.0, 14.0)
		cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cnt_lbl.add_theme_font_size_override("font_size", 10)
		cnt_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE if count >= max_stack else Color(0.75, 0.75, 0.72))
		cnt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(cnt_lbl)

	func setup_empty() -> void:
		_occupied = false
		custom_minimum_size = Vector2(92.0, 76.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lbl := Label.new()
		lbl.text = "空"
		lbl.position = Vector2(0.0, 29.0)
		lbl.size = Vector2(92.0, 18.0)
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
				slot_clicked.emit(_slot_idx)

	func _draw() -> void:
		var r := Rect2(Vector2(2, 2), size - Vector2(4, 4))
		if _occupied:
			draw_rect(r, Color(0.14, 0.145, 0.16, 0.90) if _hovered else Color(0.09, 0.095, 0.105, 0.80), true)
			var bcol := ShelterConstants.COLOR_ACCENT_ORANGE if (_hovered or _selected) else Color(0.72, 0.71, 0.68, 0.62)
			ChalkIcons.draw_corner_brackets(self, r, bcol, 9.0, 1.8 if (_hovered or _selected) else 1.3)
			ChalkIcons.draw_icon(self, _item_id, Vector2(size.x * 0.5, 24.0), 13.0, Color(0.96, 0.95, 0.92))
		else:
			draw_rect(r, Color(0.05, 0.055, 0.065, 0.45), true)
			ChalkIcons.draw_corner_brackets(self, r, Color(0.42, 0.42, 0.41, 0.35), 7.0, 1.0)
