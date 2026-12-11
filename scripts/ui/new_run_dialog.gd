class_name NewRunDialog
extends Control

## Compact chalkboard campaign duration selector when starting a new run:
## - Standard Campaign (12 Days to Ceasefire, default)
## - Quick Experience (6 Days to Ceasefire)

signal new_run_mode_selected(target_days: int)

var _is_open: bool = false
var _modal_shell: VBoxContainer


func setup() -> void:
	name = "NewRunDialog"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.015, 0.018, 0.024, 0.80)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_modal_shell = VBoxContainer.new()
	_modal_shell.custom_minimum_size = Vector2(620.0, 340.0)
	_modal_shell.add_theme_constant_override("separation", 12)
	_modal_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_modal_shell)

	var card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.0, 24, 20)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_modal_shell.add_child(card)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "NEW RUN  ·  选择战局时长"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "选择本局停火目标天数（熬过目标日次日黎明触发停火结局回忆录，胜利后可进入无尽生存模式）。"
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color(0.80, 0.79, 0.76))
	vb.add_child(sub)

	vb.add_child(HSeparator.new())

	_add_mode_card(
		vb,
		"标准战局  ·  12 天停火（推荐）",
		"完整体验寒潮周期（第 5~9 天）、多次流浪商人换物、邻居抉择、第 3 人入队与夜间三档拾荒节奏。",
		ShelterConstants.DEFAULT_CEASEFIRE_DAYS,
		true
	)
	_add_mode_card(
		vb,
		"快速体验  ·  6 天停火",
		"紧凑战局节奏：第 3 天新成员入队、第 3~5 天寒潮降临，适合快速通关体验完整结局照片墙。",
		ShelterConstants.QUICK_CEASEFIRE_DAYS,
		false
	)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_modal_shell.add_child(btn_row)

	var cancel_btn: Button = ChalkIcons.make_paper_button("取消  CANCEL", false, Vector2(150.0, 36.0))
	cancel_btn.pressed.connect(close_panel)
	btn_row.add_child(cancel_btn)


func _add_mode_card(parent_v: VBoxContainer, title_txt: String, desc_txt: String, days: int, accent: bool) -> void:
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.125, 0.135, 0.90)
	sb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE if accent else Color(0.68, 0.67, 0.64, 0.38)
	sb.set_border_width_all(1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	row.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	row.add_child(hb)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 3)
	hb.add_child(tv)

	var t := Label.new()
	t.text = title_txt
	t.add_theme_font_size_override("font_size", 15)
	t.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE if accent else Color(0.95, 0.94, 0.90))
	tv.add_child(t)

	var d := Label.new()
	d.text = desc_txt
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 12)
	d.add_theme_color_override("font_color", Color(0.82, 0.81, 0.78))
	tv.add_child(d)

	var go_btn: Button = ChalkIcons.make_paper_button("开始 %d 天局" % days, accent, Vector2(126.0, 36.0))
	go_btn.pressed.connect(func() -> void:
		close_panel()
		new_run_mode_selected.emit(days)
	)
	hb.add_child(go_btn)

	parent_v.add_child(row)


func open_panel() -> void:
	if not _is_open:
		_is_open = true
		visible = true
		GameState.push_modal_pause()


func close_panel() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	GameState.pop_modal_pause()


func is_panel_open() -> bool:
	return _is_open
