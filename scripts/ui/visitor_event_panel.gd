class_name VisitorEventPanel
extends ModalPanel

## Visitor portraits, decisions and the consequences available at the door.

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
	%Scroll.scroll_vertical = 0
	_open_modal()
	_render_event()


func _render_event() -> void:
	DynamicControls.clear(_dynamic_box)
	if GameState.run_state == null:
		return

	var gp: Dictionary = GameState.run_state.visitor_state.get("gift_payload", {})
	var portrait_id := StringName(gp.get("source_event_id", "")) if _event_id == "delayed_gift" else StringName(_event_id)
	_portrait_rect.texture = ModelLibrary.get_portrait_texture(portrait_id if portrait_id != &"" else &"delayed_gift")
	_portrait_frame.visible = _portrait_rect.texture != null

	if _event_id == "delayed_gift":
		var source := DayEventDatabase.get_event(String(portrait_id))
		_title_lbl.text = String(gp.get("source_title", "邻居送来谢礼"))
		_visitor_lbl.text = String(source.get("visitor_name", "此前受助的街坊邻居"))
		_body_lbl.text = String(gp.get("message", "邻居带着谢礼物资上门致谢。"))

		var items: Dictionary = gp.get("items", {})
		var parts: Array[String] = []
		for k in items.keys():
			parts.append("%s ×%d" % [ItemDatabase.get_item_name(StringName(k)), int(items[k])])
		_add_note("收下 %s，全队心情 +6。" % "、".join(parts), ChalkIcons.GOOD)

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
	_visitor_lbl.text = String(ev.get("visitor_name", "陌生人"))
	_body_lbl.text = String(ev.get("body", ""))

	_decline_btn.visible = true
	_decline_btn.text = String(ev.get("decline_label", "拒绝"))
	_accept_btn.visible = true
	_accept_btn.text = String(ev.get("accept_label", "答应"))
	_accept_btn.disabled = false

	if kind == "recruit":
		_add_note("收留马师傅，全队心情 +8。他的背包有 10 格，按 3 键可以切换到他。", ChalkIcons.GOOD)
		_add_note("拒绝收留，全队心情 -5。", ChalkIcons.MUTED)
	elif kind == "donate":
		var cost: Dictionary = DayEventDatabase.resolve_affordable_cost(ev, GameState.run_state)
		if cost.is_empty():
			var needs: Array = ev.get("cost_any_of", [ev.get("cost", {})])
			var options := PackedStringArray()
			for need in needs:
				options.append(CountyStories.quantities(need))
			_add_note("仓库物资不足，需要" + "或".join(options) + "。", ChalkIcons.DANGER)
			_accept_btn.disabled = true
			_accept_btn.text = "物资不足"
		else:
			_add_note("交出%s，全员心情 +%d。" % [CountyStories.quantities(cost), ev.accept_mood_delta], ChalkIcons.GOOD)
		if ev.has("reward"):
			_add_note("当场收到" + CountyStories.quantities(ev.reward) + "。", ChalkIcons.GOOD)
		elif ev.has("perk"):
			_add_note(ev.perk + "。", ChalkIcons.GOOD)
		elif ev.has("delayed_gift"):
			_add_note("邻居会在一两天后登门回礼。", ChalkIcons.GOOD)
		var suffix := "，全员心情 %d" % ev.decline_mood_delta if ev.decline_mood_delta < 0 else ""
		_add_note("婉拒会保留仓库物资%s。" % suffix, ChalkIcons.MUTED)
	elif kind == "away_help":
		var rew: Dictionary = ev.get("reward", {})
		var rparts: Array[String] = []
		for k in rew.keys():
			rparts.append("%s ×%d" % [ItemDatabase.get_item_name(StringName(k)), int(rew[k])])
		_add_note("预计 18:30 回家，带回 %s。大家的心情也会好起来。" % "、".join(rparts), ChalkIcons.GOOD)

		var pick_lbl := Label.new()
		pick_lbl.text = "谁去帮忙？外出会消耗体力，也会让人更饿。"
		pick_lbl.theme_type_variation = &"Headline"
		pick_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_dynamic_box.add_child(pick_lbl)

		var hrow := HFlowContainer.new()
		hrow.add_theme_constant_override("h_separation", 8)
		hrow.add_theme_constant_override("v_separation", 6)
		_dynamic_box.add_child(hrow)

		var alive_ids: Array[StringName] = GameState.run_state.get_alive_survivor_ids()
		var outbreak := GameState.run_state.outbreak
		if outbreak and not outbreak.bites.is_empty():
			for id in outbreak.bites:
				alive_ids.erase(id)
			_add_note("有咬伤的人不能跟邻居出门。", ChalkIcons.DANGER)
			_accept_btn.disabled = alive_ids.is_empty()
		if not alive_ids.has(_chosen_helper_id) and not alive_ids.is_empty():
			_chosen_helper_id = alive_ids[0]
		var group := ButtonGroup.new()
		for sid in alive_ids:
			var cfg := ShelterLayoutConfig.get_survivor_config(sid)
			var st := GameState.run_state.get_survivor_state(sid)
			var caption := "%s（%s）" % [String(cfg.get("display_name", String(sid))), st.get_fatigue_tier() if st != null else "正常"]
			var btn := ChalkIcons.make_dark_button(caption, Vector2(152, 34))
			btn.toggle_mode = true
			btn.button_group = group
			btn.button_pressed = sid == _chosen_helper_id
			btn.pressed.connect(func() -> void: _chosen_helper_id = sid)
			hrow.add_child(btn)


func _add_note(text: String, mark: Color) -> void:
	_dynamic_box.add_child(ChalkIcons.make_note(text, mark))


func _commit_choice(accept: bool) -> void:
	var helper: StringName = _chosen_helper_id
	close_panel()
	GameState.resolve_visitor_event(accept, &"", helper)
