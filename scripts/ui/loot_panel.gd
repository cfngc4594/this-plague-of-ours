class_name LootPanel
extends Control

## Chalkboard-styled daytime scavenge/loot container modal.
## Uses responsive container flow so items and buttons never clip or misalign.

var _container_id: StringName = &""
var _title_text: String = ""
var _is_open: bool = false

var _modal_shell: VBoxContainer
var _title_lbl: Label
var _rows_vbox: VBoxContainer
var _empty_lbl: Label
var _take_all_btn: Button


func setup() -> void:
	name = "LootPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.03, 0.68)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_modal_shell = VBoxContainer.new()
	_modal_shell.custom_minimum_size = Vector2(500.0, 440.0)
	_modal_shell.add_theme_constant_override("separation", 12)
	_modal_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_modal_shell)

	var card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.0, 22, 18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_shell.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_size_override("font_size", 21)
	_title_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	vbox.add_child(_title_lbl)

	var sub := Label.new()
	sub.text = "点击单件拿取或全部带回公共仓库，未拿完的物资会留在原地。"
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", 11)
	sub.add_theme_color_override("font_color", Color(0.76, 0.75, 0.72))
	vbox.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_rows_vbox = VBoxContainer.new()
	_rows_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(_rows_vbox)

	_empty_lbl = Label.new()
	_empty_lbl.text = "这里已经没有任何物资了。"
	_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_lbl.add_theme_font_size_override("font_size", 14)
	_empty_lbl.add_theme_color_override("font_color", Color(0.65, 0.65, 0.64))
	_empty_lbl.visible = false
	vbox.add_child(_empty_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 24)
	_modal_shell.add_child(btn_row)

	var exit_btn: Button = ChalkIcons.make_paper_button("离开  EXIT", false, Vector2(150.0, 38.0))
	exit_btn.pressed.connect(close_panel)
	btn_row.add_child(exit_btn)

	_take_all_btn = ChalkIcons.make_paper_button("全部拿走  TAKE ALL", true, Vector2(190.0, 38.0))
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
		clampf(vp.x - 80.0, 420.0, 520.0),
		clampf(vp.y - 64.0, 360.0, 460.0)
	)


func open_for_container(container_id: StringName, title: String) -> void:
	_container_id = container_id
	_title_text = title
	_sync_responsive_size()
	if not _is_open:
		_is_open = true
		visible = true
		GameState.push_modal_pause()
	_rebuild_rows()


func close_panel() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	_container_id = &""
	GameState.pop_modal_pause()


func is_panel_open() -> bool:
	return _is_open


func _rebuild_rows() -> void:
	_title_lbl.text = "搜刮物资 · %s" % _title_text
	for c in _rows_vbox.get_children():
		c.queue_free()

	if GameState.run_state == null:
		return
	var loot: Dictionary = GameState.run_state.get_container_loot(_container_id)
	var has_any: bool = false

	for iid in ItemDatabase.ITEM_ORDER:
		var k: String = String(iid)
		var amt: int = int(loot.get(k, 0))
		if amt <= 0:
			continue
		has_any = true
		_rows_vbox.add_child(_make_loot_row(iid, amt))

	_empty_lbl.visible = not has_any
	_take_all_btn.disabled = not has_any


func _make_loot_row(item_id: StringName, count: int) -> Control:
	var row_panel := PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.115, 0.125, 0.85)
	sb.border_color = Color(0.75, 0.74, 0.70, 0.25)
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	row_panel.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	row_panel.add_child(hbox)

	var icon := _ChalkIconWidget.new()
	icon.setup(item_id, 13.0)
	icon.custom_minimum_size = Vector2(30.0, 30.0)
	hbox.add_child(icon)

	var name_lbl := Label.new()
	name_lbl.text = "%s   x%d" % [ItemDatabase.get_item_name(item_id), count]
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 15)
	name_lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.91))
	hbox.add_child(name_lbl)

	var take_one_btn: Button = ChalkIcons.make_dark_button("拿取 1 个", Vector2(88.0, 28.0))
	take_one_btn.pressed.connect(func() -> void:
		GameState.take_item_from_container(_container_id, item_id, 1)
		_rebuild_rows()
		if GameState.run_state == null or not GameState.run_state.has_container_loot(_container_id):
			close_panel()
	)
	hbox.add_child(take_one_btn)

	return row_panel


func _on_take_all() -> void:
	GameState.take_all_from_container(_container_id)
	close_panel()


class _ChalkIconWidget extends Control:
	var _icon_id: StringName = &""
	var _radius: float = 12.0

	func setup(p_id: StringName, p_rad: float) -> void:
		_icon_id = p_id
		_radius = p_rad
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		ChalkIcons.draw_icon(self, _icon_id, size * 0.5, _radius, Color(0.95, 0.94, 0.91))
