class_name ShelterHud
extends CanvasLayer

## Top-level crisp UI CanvasLayer (layer = 10, cleanly above the CharcoalOverlay at layer = 5).
## Single landscape anchor-adaptive layout supporting BOTH Daytime Shelter & Night Scavenging:
## - Top-left torn-paper DAY / NIGHT bar (OUR THINGS / END DAY in day; BACKPACK / RUN TO EXIT at night)
## - Top-right compact Charcoal / NavDebug / Save-Load / Controls strip
## - World-projected interaction bubbles, contextual multi-action popup, placement slot badges & toasts
## - Bottom-right tilted monochrome survivor cards (2 cards in day, 1 card at night — ref_02 & ref_04)
## - Modal chalkboard panels: Daytime Loot, Night Dual-Column Loot/Backpack, Inventory, Crafting, Overnight Prep

signal interactable_bubble_activated(interactable: InteractableBase, is_double_click: bool)
signal interactable_action_selected(interactable: InteractableBase, action_id: StringName)
signal npc_attack_activated(npc: NightNpcAgent)
signal build_slot_chosen(slot_id: StringName)
signal craft_confirmed(station_id: StringName, recipe_id: StringName, quantity: int)
signal overnight_confirmed(assignments: Dictionary)
signal night_scavenge_started(scavenger_id: StringName, location_id: StringName, assignments: Dictionary, packed_backpack: BackpackInventory)
signal morning_continued()
signal restart_game_requested()
signal new_run_mode_requested(target_days: int)
signal endless_mode_requested()
signal front_door_alert_pressed()
signal run_to_exit_pressed()
signal load_save_pressed()
signal new_game_pressed()

var _camera: Camera3D
var sound_wave_layer: SoundWaveLayer
var _bubbles_root: Control
var _bubbles: Dictionary = {} # StringName -> WorldInteractionBubble
var _npc_bubbles_root: Control
var _npc_bubbles: Dictionary = {} # StringName -> NpcTargetBubble
var _slot_badges_root: Control
var _slot_badges: Dictionary = {} # StringName -> Button
var _build_slot_manager: BuildSlotManager
var _toast_layer: WorldToastLayer
var _switcher_panel: SurvivorSwitcherPanel
var _day_top_bar: DayTopBar
var _modals_root: Control

var action_choice_popup: ActionChoicePopup
var loot_panel: LootPanel
var night_loot_panel: NightLootPanel
var inventory_panel: InventoryPanel
var crafting_panel: CraftingPanel
var overnight_panel: OvernightPanel
var trade_panel: TradePanel
var visitor_event_panel: VisitorEventPanel
var radio_panel: RadioPanel
var epilogue_panel: EpiloguePanel
var new_run_dialog: NewRunDialog
var audio_settings_panel: AudioSettingsPanel

var _hint_panel: PanelContainer
var _hint_lbl: Label
var _charcoal_btn: Button
var _nav_btn: Button
var _audio_btn: Button
var _load_btn: Button
var _new_btn: Button
var _nav_legend: Label
var _placement_banner: PanelContainer
var _placement_lbl: Label
var _focus_badge: PanelContainer


func setup(p_camera: Camera3D, p_slot_manager: BuildSlotManager) -> void:
	_camera = p_camera
	_build_slot_manager = p_slot_manager
	layer = 10
	name = "ShelterHud"

	var ui_font: Font = ChalkIcons.get_ui_font()
	var ui_theme: Theme = ChalkIcons.get_ui_theme()

	var root := Control.new()
	root.name = "HudRoot"
	root.theme = ui_theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# 0. Phase 3B: Acoustic Radar Sound Wave Layer (behind-wall crimson NPC waves + player foot ripples)
	sound_wave_layer = SoundWaveLayer.new()
	sound_wave_layer.setup(_camera)
	root.add_child(sound_wave_layer)

	# 1. World-projected interaction bubbles
	_bubbles_root = Control.new()
	_bubbles_root.name = "WorldBubbles"
	_bubbles_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bubbles_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bubbles_root)

	# 1b. World-projected NPC awareness / COMBAT attack bubbles
	_npc_bubbles_root = Control.new()
	_npc_bubbles_root.name = "NpcBubbles"
	_npc_bubbles_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_npc_bubbles_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_npc_bubbles_root)

	# 2. World-projected contextual multi-action popup (Night doors: Open/Peek/Lockpick/Crowbar)
	action_choice_popup = ActionChoicePopup.new()
	action_choice_popup.setup(_camera)
	action_choice_popup.z_index = 40
	action_choice_popup.action_chosen.connect(func(inter: InteractableBase, aid: StringName) -> void:
		interactable_action_selected.emit(inter, aid)
	)
	root.add_child(action_choice_popup)

	# 3. World-projected build slot badges (visible only during daytime placement mode)
	_slot_badges_root = Control.new()
	_slot_badges_root.name = "BuildSlotBadges"
	_slot_badges_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slot_badges_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_slot_badges_root)

	# 4. World-projected toasts, hover tooltip, and floor click ripples
	_toast_layer = WorldToastLayer.new()
	_toast_layer.setup(_camera, ui_font)
	root.add_child(_toast_layer)

	# 5. Top-left ref_01 / ref_04 Day & Night Header + Action Ribbons
	_day_top_bar = DayTopBar.new()
	_day_top_bar.setup()
	_day_top_bar.our_things_pressed.connect(open_inventory_panel)
	_day_top_bar.end_day_pressed.connect(func() -> void: GameState.request_end_day(false))
	_day_top_bar.backpack_pressed.connect(open_night_backpack_panel)
	_day_top_bar.run_to_exit_pressed.connect(func() -> void: run_to_exit_pressed.emit())
	_day_top_bar.front_door_alert_pressed.connect(func() -> void: front_door_alert_pressed.emit())
	root.add_child(_day_top_bar)

	# 6. Bottom-right tilted monochrome survivor cards
	_switcher_panel = SurvivorSwitcherPanel.new()
	_switcher_panel.setup()
	root.add_child(_switcher_panel)

	# 7. Top-right compact visual toggles + save/new-run strip + toggleable key hint
	_build_top_right_controls(root)

	# 8. Placement banner & Camera Follow indicator badge
	_build_status_banners(root)

	# 9. Modal chalkboard panels (isolated on dedicated high z_index layer strictly above
	#    SurvivorCard z_index=4 & Bio popover z_index=20 so modals are NEVER occluded!)
	_modals_root = Control.new()
	_modals_root.name = "ModalsRoot"
	_modals_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modals_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modals_root.z_index = 100
	root.add_child(_modals_root)

	loot_panel = LootPanel.new()
	loot_panel.setup()
	_modals_root.add_child(loot_panel)

	night_loot_panel = NightLootPanel.new()
	night_loot_panel.setup()
	_modals_root.add_child(night_loot_panel)

	inventory_panel = InventoryPanel.new()
	inventory_panel.setup()
	_modals_root.add_child(inventory_panel)

	crafting_panel = CraftingPanel.new()
	crafting_panel.setup()
	crafting_panel.craft_requested.connect(func(sid: StringName, rid: StringName, qty: int) -> void:
		craft_confirmed.emit(sid, rid, qty)
	)
	_modals_root.add_child(crafting_panel)

	overnight_panel = OvernightPanel.new()
	overnight_panel.setup()
	overnight_panel.overnight_confirmed.connect(func(assigns: Dictionary) -> void:
		overnight_confirmed.emit(assigns)
	)
	overnight_panel.night_scavenge_started.connect(func(scav: StringName, loc: StringName, assigns: Dictionary, bp: BackpackInventory) -> void:
		night_scavenge_started.emit(scav, loc, assigns, bp)
	)
	overnight_panel.morning_continued.connect(func() -> void:
		morning_continued.emit()
	)
	overnight_panel.restart_game_requested.connect(func() -> void:
		restart_game_requested.emit()
	)
	_modals_root.add_child(overnight_panel)

	trade_panel = TradePanel.new()
	trade_panel.setup()
	_modals_root.add_child(trade_panel)

	visitor_event_panel = VisitorEventPanel.new()
	visitor_event_panel.setup()
	_modals_root.add_child(visitor_event_panel)

	radio_panel = RadioPanel.new()
	radio_panel.setup()
	_modals_root.add_child(radio_panel)

	epilogue_panel = EpiloguePanel.new()
	epilogue_panel.setup()
	epilogue_panel.new_run_requested.connect(func(days: int) -> void:
		overnight_panel.close_panel()
		new_run_mode_requested.emit(days)
	)
	epilogue_panel.endless_mode_requested.connect(func() -> void:
		overnight_panel.close_panel()
		endless_mode_requested.emit()
	)
	_modals_root.add_child(epilogue_panel)
	overnight_panel.epilogue_panel = epilogue_panel

	new_run_dialog = NewRunDialog.new()
	new_run_dialog.setup()
	new_run_dialog.new_run_mode_selected.connect(func(days: int) -> void:
		new_run_mode_requested.emit(days)
	)
	_modals_root.add_child(new_run_dialog)

	audio_settings_panel = AudioSettingsPanel.new()
	audio_settings_panel.setup()
	_modals_root.add_child(audio_settings_panel)

	# Wire global state signals
	GameState.interactable_registered.connect(_on_interactable_registered)
	GameState.interactable_removed.connect(_on_interactable_removed)
	GameState.npc_registered.connect(_on_npc_registered)
	GameState.npc_removed.connect(_on_npc_removed)
	GameState.charcoal_toggled.connect(_on_visual_toggles_updated)
	GameState.nav_debug_toggled.connect(_on_visual_toggles_updated)
	GameState.loot_panel_requested.connect(_on_loot_panel_requested)
	GameState.night_loot_panel_requested.connect(_on_night_loot_panel_requested)
	GameState.backpack_panel_requested.connect(open_night_backpack_panel)
	GameState.workshop_panel_requested.connect(_on_workshop_panel_requested)
	GameState.stove_panel_requested.connect(_on_stove_panel_requested)
	GameState.inventory_panel_requested.connect(open_inventory_panel)
	GameState.trade_panel_requested.connect(_on_trade_panel_requested)
	GameState.visitor_event_panel_requested.connect(_on_visitor_event_panel_requested)
	GameState.radio_panel_requested.connect(_on_radio_panel_requested)
	GameState.placement_mode_started.connect(_on_placement_mode_started)
	GameState.placement_mode_ended.connect(_on_placement_mode_ended)
	GameState.day_end_requested.connect(_on_day_end_requested)
	GameState.save_state_changed.connect(_on_save_state_changed)
	GameState.game_mode_changed.connect(_on_game_mode_changed)
	AudioManager.settings_changed.connect(_on_audio_settings_updated)

	if _camera is ShelterCamera:
		(_camera as ShelterCamera).focus_state_changed.connect(_on_camera_focus_changed)

	for item in GameState.get_all_interactables():
		_on_interactable_registered(item)
	for n in GameState.get_all_npcs():
		_on_npc_registered(n)
	_on_visual_toggles_updated(false)
	_on_audio_settings_updated()
	_on_save_state_changed(SaveManager.has_save())
	_on_game_mode_changed(GameState.game_mode, GameState.active_location_id)


func _exit_tree() -> void:
	if AudioManager != null and AudioManager.settings_changed.is_connected(_on_audio_settings_updated):
		AudioManager.settings_changed.disconnect(_on_audio_settings_updated)


func clear_dynamic_world_ui() -> void:
	if action_choice_popup != null:
		action_choice_popup.close_popup()
	for k in _bubbles.keys():
		var b: Node = _bubbles[k]
		if is_instance_valid(b):
			if b.get_parent() != null:
				b.get_parent().remove_child(b)
			b.queue_free()
	_bubbles.clear()
	for k in _npc_bubbles.keys():
		var nb: Node = _npc_bubbles[k]
		if is_instance_valid(nb):
			if nb.get_parent() != null:
				nb.get_parent().remove_child(nb)
			nb.queue_free()
	_npc_bubbles.clear()
	if sound_wave_layer != null:
		sound_wave_layer.clear_waves()
	if _toast_layer != null:
		_toast_layer.set_hover_tooltip(false, "", Vector2.ZERO)
	if _switcher_panel != null:
		_switcher_panel.clear_cards()


func sync_after_world_rebuild() -> void:
	_on_save_state_changed(SaveManager.has_save())
	_on_game_mode_changed(GameState.game_mode, GameState.active_location_id)


func open_inventory_panel() -> void:
	if GameState.is_night_scavenge_active():
		open_night_backpack_panel()
		return
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	GameState.cancel_placement_mode()
	inventory_panel.open_panel()


func open_night_backpack_panel() -> void:
	if not GameState.is_night_scavenge_active() or overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	night_loot_panel.open_backpack_only()


func close_action_popup() -> bool:
	if action_choice_popup != null and action_choice_popup.is_popup_open():
		action_choice_popup.close_popup()
		return true
	return false


func close_non_overnight_modals() -> bool:
	var closed_any: bool = false
	if _switcher_panel != null:
		_switcher_panel.close_all_bio_popovers()
	if close_action_popup():
		closed_any = true
	if loot_panel != null and loot_panel.is_panel_open():
		loot_panel.close_panel()
		closed_any = true
	if night_loot_panel != null and night_loot_panel.is_panel_open():
		night_loot_panel.close_panel()
		closed_any = true
	if inventory_panel != null and inventory_panel.is_panel_open():
		inventory_panel.close_panel()
		closed_any = true
	if crafting_panel != null and crafting_panel.is_panel_open():
		crafting_panel.close_panel()
		closed_any = true
	if trade_panel != null and trade_panel.is_panel_open():
		trade_panel.close_panel()
		closed_any = true
	if visitor_event_panel != null and visitor_event_panel.is_panel_open():
		visitor_event_panel.close_panel()
		closed_any = true
	if radio_panel != null and radio_panel.is_panel_open():
		radio_panel.close_panel()
		closed_any = true
	if new_run_dialog != null and new_run_dialog.is_panel_open():
		new_run_dialog.close_panel()
		closed_any = true
	if audio_settings_panel != null and audio_settings_panel.is_panel_open():
		audio_settings_panel.close_panel()
		closed_any = true
	return closed_any


func toggle_controls_hint() -> void:
	if _hint_panel != null:
		_hint_panel.visible = not _hint_panel.visible


func _build_top_right_controls(parent: Control) -> void:
	var margin := MarginContainer.new()
	margin.name = "TopRightBar"
	margin.anchor_left = 1.0
	margin.anchor_top = 0.0
	margin.anchor_right = 1.0
	margin.anchor_bottom = 0.0
	margin.offset_left = -640.0
	margin.offset_top = 12.0
	margin.offset_right = -14.0
	margin.offset_bottom = 145.0
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(margin)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	outer_vbox.add_theme_constant_override("separation", 6)
	outer_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(outer_vbox)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 4)
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_vbox.add_child(btn_row)

	_charcoal_btn = _make_minimal_top_btn("炭笔 [C]: 开", Vector2(78.0, 22.0))
	_charcoal_btn.pressed.connect(func() -> void: GameState.toggle_charcoal())
	btn_row.add_child(_charcoal_btn)

	_nav_btn = _make_minimal_top_btn("路点 [V]: 关", Vector2(78.0, 22.0))
	_nav_btn.pressed.connect(func() -> void: GameState.toggle_nav_debug())
	btn_row.add_child(_nav_btn)

	_audio_btn = _make_minimal_top_btn("音频 [M]: 开", Vector2(78.0, 22.0))
	_audio_btn.pressed.connect(func() -> void:
		if audio_settings_panel != null:
			audio_settings_panel.toggle_panel()
	)
	btn_row.add_child(_audio_btn)

	_load_btn = _make_minimal_top_btn("读档", Vector2(46.0, 22.0))
	_load_btn.pressed.connect(func() -> void: load_save_pressed.emit())
	btn_row.add_child(_load_btn)

	_new_btn = _make_minimal_top_btn("重开", Vector2(46.0, 22.0))
	_new_btn.pressed.connect(func() -> void:
		if overnight_panel != null and overnight_panel.is_panel_open():
			return
		close_non_overnight_modals()
		new_run_dialog.open_panel()
	)
	btn_row.add_child(_new_btn)

	var hint_btn: Button = _make_minimal_top_btn("键位 [H]", Vector2(60.0, 22.0))
	hint_btn.pressed.connect(toggle_controls_hint)
	btn_row.add_child(hint_btn)

	_hint_panel = PanelContainer.new()
	# Hidden by default so the atmospheric winter sky & attic roof stay completely unobstructed (ref_01!);
	# press H or click "键位 [H]" anytime to view keybindings.
	_hint_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.065, 0.86)
	sb.border_color = Color(0.65, 0.65, 0.63, 0.30)
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_hint_panel.add_theme_stylebox_override("panel", sb)
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_vbox.add_child(_hint_panel)

	var hint_vbox := VBoxContainer.new()
	hint_vbox.add_theme_constant_override("separation", 2)
	hint_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.add_child(hint_vbox)

	_hint_lbl = Label.new()
	_hint_lbl.add_theme_font_size_override("font_size", 11)
	_hint_lbl.add_theme_color_override("font_color", Color(0.84, 0.83, 0.80, 0.90))
	_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_vbox.add_child(_hint_lbl)

	_nav_legend = Label.new()
	_nav_legend.text = "路点图例: 绿=平地  红=锁门阻断  黄=斜梯  粉=竖梯  白/橙=实时路径"
	_nav_legend.add_theme_font_size_override("font_size", 11)
	_nav_legend.add_theme_color_override("font_color", Color(0.95, 0.74, 0.34, 0.95))
	_nav_legend.visible = false
	_nav_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_vbox.add_child(_nav_legend)


func _make_minimal_top_btn(label_text: String, min_sz: Vector2) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = min_sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 10)
	btn.add_theme_color_override("font_color", Color(0.90, 0.89, 0.86, 0.84))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.94, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.55, 0.55, 0.48))
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.04, 0.045, 0.055, 0.52)
	nsb.border_color = Color(0.75, 0.74, 0.70, 0.22)
	nsb.set_border_width_all(1)
	nsb.content_margin_left = 5
	nsb.content_margin_right = 5
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.08, 0.09, 0.11, 0.82)
	hsb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
	hsb.set_border_width_all(1)
	hsb.content_margin_left = 5
	hsb.content_margin_right = 5
	btn.add_theme_stylebox_override("normal", nsb)
	btn.add_theme_stylebox_override("hover", hsb)
	btn.add_theme_stylebox_override("pressed", hsb)
	btn.add_theme_stylebox_override("disabled", nsb)
	return btn


func _build_status_banners(parent: Control) -> void:
	_placement_banner = PanelContainer.new()
	_placement_banner.anchor_left = 0.5
	_placement_banner.anchor_top = 1.0
	_placement_banner.anchor_right = 0.5
	_placement_banner.anchor_bottom = 1.0
	_placement_banner.offset_left = -240.0
	_placement_banner.offset_top = -62.0
	_placement_banner.offset_right = 240.0
	_placement_banner.offset_bottom = -20.0
	_placement_banner.visible = false

	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.06, 0.065, 0.075, 0.92)
	psb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
	psb.set_border_width_all(2)
	psb.content_margin_left = 16
	psb.content_margin_right = 16
	psb.content_margin_top = 8
	psb.content_margin_bottom = 8
	_placement_banner.add_theme_stylebox_override("panel", psb)
	parent.add_child(_placement_banner)

	_placement_lbl = Label.new()
	_placement_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_placement_lbl.add_theme_font_size_override("font_size", 13)
	_placement_lbl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.90))
	_placement_banner.add_child(_placement_lbl)

	_focus_badge = PanelContainer.new()
	_focus_badge.anchor_left = 0.5
	_focus_badge.anchor_top = 0.0
	_focus_badge.anchor_right = 0.5
	_focus_badge.anchor_bottom = 0.0
	_focus_badge.offset_left = -155.0
	_focus_badge.offset_top = 12.0
	_focus_badge.offset_right = 155.0
	_focus_badge.offset_bottom = 40.0
	_focus_badge.visible = false
	_focus_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.06, 0.065, 0.075, 0.82)
	fsb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
	fsb.set_border_width_all(1)
	fsb.content_margin_left = 10
	fsb.content_margin_right = 10
	fsb.content_margin_top = 4
	fsb.content_margin_bottom = 4
	_focus_badge.add_theme_stylebox_override("panel", fsb)
	parent.add_child(_focus_badge)

	var flbl := Label.new()
	flbl.text = "镜头跟随中 · 拖拽/WASD 或按 F / ESC 解除"
	flbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flbl.add_theme_font_size_override("font_size", 11)
	flbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	_focus_badge.add_child(flbl)


func _on_game_mode_changed(mode: int, _location_id: StringName) -> void:
	var is_night: bool = (mode == GameState.GameMode.NIGHT_SCAVENGE)
	if _load_btn != null:
		_load_btn.visible = not is_night
	if _new_btn != null:
		_new_btn.visible = not is_night
	if _hint_lbl != null:
		if is_night:
			_hint_lbl.text = "单击慢走(小声) / 双击奔跑(大声) | Q: 切换拾荒/战斗模式 | E: 切换近战武器 | I/B: 背包 | M: 静音\n门前点击: 开门/门缝偷窥/撬锁 | 阴影凹槽: 潜行隐蔽/背刺伏击 | 红声波: 隔墙辨位"
		else:
			_hint_lbl.text = "单击地面: 步行 | 双击: 奔跑 | 拖拽/WASD: 平移 | 滚轮 / = / - / Z: 独立缩放\n1/2/3/Tab: 切人 | F/Space/双击头像: 开关跟随 | I: 公共仓库 | P: 暂停 | M: 静音"


func _on_camera_focus_changed(focused_node: Node3D) -> void:
	if _focus_badge != null:
		_focus_badge.visible = is_instance_valid(focused_node)


func _on_save_state_changed(has_save_file: bool) -> void:
	if _load_btn != null:
		_load_btn.disabled = not has_save_file


func _on_visual_toggles_updated(_ignored: bool) -> void:
	if _charcoal_btn != null:
		_charcoal_btn.text = "炭笔 [C]: %s" % ("开" if GameState.charcoal_enabled else "关")
	if _nav_btn != null:
		_nav_btn.text = "路点 [V]: %s" % ("开" if GameState.nav_debug_enabled else "关")
	if _nav_legend != null:
		_nav_legend.visible = GameState.nav_debug_enabled


func _on_audio_settings_updated() -> void:
	if _audio_btn != null and AudioManager != null:
		if AudioManager.is_muted:
			_audio_btn.text = "音频 [M]: 静音"
			_audio_btn.add_theme_color_override("font_color", ShelterConstants.COLOR_DANGER_RED)
		else:
			_audio_btn.text = "音频 [M]: 开"
			_audio_btn.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88))


func _on_loot_panel_requested(container_id: StringName, title: String) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	loot_panel.open_for_container(container_id, title)


func _on_night_loot_panel_requested(container_id: StringName, title: String) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	night_loot_panel.open_for_container(container_id, title)


func _on_workshop_panel_requested(station_id: StringName) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	var has_slot: bool = _build_slot_manager != null and not _build_slot_manager.get_available_slots().is_empty()
	crafting_panel.open_for_station(&"workshop", station_id, has_slot)


func _on_stove_panel_requested(station_id: StringName) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	crafting_panel.open_for_station(&"stove", station_id, false)


func _on_trade_panel_requested() -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	trade_panel.open_panel()


func _on_visitor_event_panel_requested(event_id: String) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	visitor_event_panel.open_for_event(event_id)


func _on_radio_panel_requested(broadcast: Dictionary) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	radio_panel.open_with_broadcast(broadcast)


func _on_day_end_requested(forced_by_clock: bool) -> void:
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -4.5, 0.04, 0.15)
	overnight_panel.open_assignment(forced_by_clock)


func _on_placement_mode_started(recipe_id: StringName, _facility_type: StringName) -> void:
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	_placement_lbl.text = "点击高亮地板空槽建造【%s】  |  右键 / ESC 取消" % recipe.get("name", "设施")
	_placement_banner.visible = true
	_rebuild_slot_badges()


func _on_placement_mode_ended() -> void:
	_placement_banner.visible = false
	for k in _slot_badges.keys():
		var b: Node = _slot_badges[k]
		if is_instance_valid(b):
			b.queue_free()
	_slot_badges.clear()


func _rebuild_slot_badges() -> void:
	for k in _slot_badges.keys():
		var b: Node = _slot_badges[k]
		if is_instance_valid(b):
			b.queue_free()
	_slot_badges.clear()
	if _build_slot_manager == null:
		return

	for cfg in _build_slot_manager.get_available_slots():
		var sid := StringName(cfg["id"])
		var btn: Button = ChalkIcons.make_paper_button("在此建造", true, Vector2(90.0, 30.0))
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(func() -> void: build_slot_chosen.emit(sid))
		_slot_badges_root.add_child(btn)
		_slot_badges[sid] = btn


func _process(_delta: float) -> void:
	if not _slot_badges.is_empty() and is_instance_valid(_camera) and _build_slot_manager != null:
		for sid in _slot_badges.keys():
			var btn: Button = _slot_badges[sid]
			if not is_instance_valid(btn):
				continue
			var wp: Vector3 = _build_slot_manager.get_slot_world_pos(sid) + Vector3(0.0, 1.05, 0.5)
			if _camera.is_position_behind(wp):
				btn.visible = false
			else:
				btn.visible = true
				var sp: Vector2 = _camera.unproject_position(wp)
				btn.position = sp - btn.size * 0.5


func _on_interactable_registered(item: Node) -> void:
	if not (item is InteractableBase):
		return
	var inter := item as InteractableBase
	if _bubbles.has(inter.interactable_id):
		return
	var bubble := WorldInteractionBubble.new()
	bubble.setup(inter, _camera)
	bubble.bubble_clicked.connect(_on_bubble_clicked)
	bubble.bubble_hover_changed.connect(_on_bubble_hover_changed)
	_bubbles_root.add_child(bubble)
	_bubbles[inter.interactable_id] = bubble


func _on_interactable_removed(interactable_id: StringName) -> void:
	var bubble: WorldInteractionBubble = _bubbles.get(interactable_id, null)
	if is_instance_valid(bubble):
		bubble.queue_free()
	_bubbles.erase(interactable_id)
	_toast_layer.set_hover_tooltip(false, "", Vector2.ZERO)


func _on_bubble_clicked(interactable: InteractableBase, is_double_click: bool) -> void:
	interactable_bubble_activated.emit(interactable, is_double_click)


func _on_bubble_hover_changed(interactable: InteractableBase, hovered: bool, screen_pos: Vector2) -> void:
	if hovered and is_instance_valid(interactable):
		_toast_layer.set_hover_tooltip(true, interactable.get_action_tooltip(), screen_pos)
	else:
		_toast_layer.set_hover_tooltip(false, "", Vector2.ZERO)


func _on_npc_registered(npc_node: Node) -> void:
	if not (npc_node is NightNpcAgent):
		return
	var npc := npc_node as NightNpcAgent
	if _npc_bubbles.has(npc.npc_id):
		return
	var bubble := NpcTargetBubble.new()
	bubble.setup(npc, _camera)
	bubble.npc_clicked.connect(func(clicked_npc: NightNpcAgent) -> void:
		npc_attack_activated.emit(clicked_npc)
	)
	bubble.npc_hover_changed.connect(func(hovered_npc: NightNpcAgent, hovered: bool, screen_pos: Vector2) -> void:
		if hovered and is_instance_valid(hovered_npc):
			_toast_layer.set_hover_tooltip(true, bubble.get_action_tooltip(), screen_pos)
		else:
			_toast_layer.set_hover_tooltip(false, "", Vector2.ZERO)
	)
	_npc_bubbles_root.add_child(bubble)
	_npc_bubbles[npc.npc_id] = bubble


func _on_npc_removed(npc_id: StringName) -> void:
	var bubble: NpcTargetBubble = _npc_bubbles.get(npc_id, null)
	if is_instance_valid(bubble):
		bubble.queue_free()
	_npc_bubbles.erase(npc_id)
	_toast_layer.set_hover_tooltip(false, "", Vector2.ZERO)
