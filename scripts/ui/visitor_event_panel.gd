class_name VisitorEventPanel
extends ModalPanel

## Chalkboard modal for Front-Door Neighbor Moral Dilemmas, Away-Help Survivor Assignment,
## Stray Survivor Recruitment (Bruno), and Delayed Thank-You Gift Reception (ref_03 aesthetic).

var _event_id: String = ""
var _chosen_helper_id: StringName = &""

@onready var _portrait_frame: PanelContainer = %PortraitFrame
@onready var _portrait_rect: TextureRect = %PortraitRect
@onready var _title_lbl: Label = %Title
@onready var _visitor_lbl: Label = %VisitorLabel
@onready var _body_lbl: Label = %BodyLabel
@onready var _dynamic_box: VBoxContainer = %DynamicBox
@onready var _decline_btn: Button = %DeclineButton
@onready var _accept_btn: Button = %AcceptButton


func _ready() -> void:
	hide()
	_decline_btn.pressed.connect(func() -> void: _commit_choice(false))
	_accept_btn.pressed.connect(func() -> void: _commit_choice(true))


func open_for_event(event_id: String) -> void:
	_event_id = event_id
	_chosen_helper_id = GameState.selected_survivor_id
	_open_modal()
	_render_event()


func _render_event() -> void:
	DynamicControls.clear(_dynamic_box)
	if GameState.run_state == null:
		return

	if _portrait_rect != null and _portrait_frame != null:
		var ptex: Texture2D = ModelLibrary.get_portrait_texture(StringName(_event_id))
		_portrait_rect.texture = ptex
		_portrait_frame.visible = (ptex != null)

	# Delayed thank-you gift delivery
	if _event_id == "delayed_gift":
		var gp: Dictionary = GameState.run_state.visitor_state.get("gift_payload", {})
		_title_lbl.text = "前门敲门 · %s" % String(gp.get("source_title", "邻居送来谢礼"))
		_visitor_lbl.text = "来访者：此前受助的街坊邻居"
		_body_lbl.text = String(gp.get("message", "邻居带着谢礼物资上门致谢。"))

		var items: Dictionary = gp.get("items", {})
		var parts: Array[String] = []
		for k in items.keys():
			parts.append("%s x%d" % [ItemDatabase.get_item_name(StringName(k)), int(items[k])])
		_add_info_pill("收到谢礼：%s（全队心情 +6）" % "、".join(parts), ShelterConstants.COLOR_GOOD_GREEN)

		_decline_btn.visible = false
		_accept_btn.visible = true
		_accept_btn.disabled = false
		_accept_btn.text = "道谢并收下物资"
		return

	var ev: Dictionary = DayEventDatabase.get_event(_event_id)
	if ev.is_empty():
		close_panel()
		return

	var kind: String = String(ev.get("kind", ""))
	_title_lbl.text = String(ev.get("title", "前门访客"))
	_visitor_lbl.text = "来访者：%s" % String(ev.get("visitor_name", "陌生人"))
	_body_lbl.text = String(ev.get("body", ""))

	_decline_btn.visible = true
	_decline_btn.text = String(ev.get("decline_label", "拒绝"))
	_accept_btn.visible = true
	_accept_btn.text = String(ev.get("accept_label", "答应"))
	_accept_btn.disabled = false

	if kind == "recruit":
		_add_info_pill("收留效果：动态加入第 3 名可操控幸存者【布鲁诺】（背包 10 格，按 3 键切换），全队心情 +8。", ShelterConstants.COLOR_GOOD_GREEN)
		_add_info_pill("拒绝效果：维持当前队伍规模，全队心情 -5。", Color(0.80, 0.78, 0.74))
	elif kind == "donate":
		var cost: Dictionary = DayEventDatabase.resolve_affordable_cost(ev, GameState.run_state)
		if cost.is_empty():
			_add_info_pill("公共仓库缺少所需物资，目前无法答应此请求。", ShelterConstants.COLOR_DANGER_RED)
			_accept_btn.disabled = true
			_accept_btn.text = "物资不足"
		else:
			var cost_parts: Array[String] = []
			for k in cost.keys():
				cost_parts.append("%s x%d" % [ItemDatabase.get_item_name(StringName(k)), int(cost[k])])
			_add_info_pill("答应消耗：%s  |  全队心情显著提升，且邻居将在 1~2 天后登门回礼。" % "、".join(cost_parts), ShelterConstants.COLOR_GOOD_GREEN)
		_add_info_pill("拒绝后果：保住库存物资，但全队成员心情下降。", ShelterConstants.COLOR_ACCENT_ORANGE)
	elif kind == "away_help":
		var rew: Dictionary = ev.get("reward", {})
		var rparts: Array[String] = []
		for k in rew.keys():
			rparts.append("%s x%d" % [ItemDatabase.get_item_name(StringName(k)), int(rew[k])])
		_add_info_pill("回报预估：傍晚 18:30 归来带回 %s，全队心情大幅回升。" % "、".join(rparts), ShelterConstants.COLOR_GOOD_GREEN)

		var pick_lbl := Label.new()
		pick_lbl.text = "选择派谁白天外出帮忙（将消耗精力与少量饥饿）："
		pick_lbl.add_theme_font_size_override("font_size", 12)
		pick_lbl.add_theme_color_override("font_color", Color(0.86, 0.85, 0.82))
		_dynamic_box.add_child(pick_lbl)

		var hrow := HFlowContainer.new()
		hrow.add_theme_constant_override("h_separation", 8)
		hrow.add_theme_constant_override("v_separation", 6)
		_dynamic_box.add_child(hrow)

		var alive_ids: Array[StringName] = GameState.run_state.get_alive_survivor_ids()
		if not alive_ids.has(_chosen_helper_id) and not alive_ids.is_empty():
			_chosen_helper_id = alive_ids[0]
		for sid in alive_ids:
			var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(sid)
			var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(sid)
			var lbl_txt: String = "%s（%s）" % [String(cfg.get("display_name", String(sid))), st.get_fatigue_tier() if st != null else "正常"]
			var btn: Button = ChalkIcons.make_dark_button(lbl_txt, Vector2(142.0, 30.0))
			if sid == _chosen_helper_id:
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(0.28, 0.16, 0.06, 0.96)
				sb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
				sb.set_border_width_all(2)
				btn.add_theme_stylebox_override("normal", sb)
				btn.add_theme_stylebox_override("hover", sb)
			btn.pressed.connect(func() -> void:
				_chosen_helper_id = sid
				_render_event()
			)
			hrow.add_child(btn)


func _add_info_pill(text: String, border_col: Color) -> void:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.095, 0.105, 0.88)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.94, 0.93, 0.90))
	p.add_child(l)
	_dynamic_box.add_child(p)


func _commit_choice(accept: bool) -> void:
	var helper: StringName = _chosen_helper_id
	close_panel()
	GameState.resolve_visitor_event(accept, &"", helper)
