class_name HudControls
extends Control

## Utility controls fold away between uses. Keyboard shortcuts stay active.
signal audio_pressed()
signal load_pressed()
signal new_run_pressed()

var _touch := DisplayServer.is_touchscreen_available()

@onready var _menu: Button = %Menu
@onready var _actions: GridContainer = %Actions
@onready var _hint_panel: PanelContainer = %HintPanel
@onready var _hint_lbl: Label = %HintLabel
@onready var _charcoal_btn: Button = %CharcoalButton
@onready var _nav_btn: Button = %NavButton
@onready var _audio_btn: Button = %AudioButton
@onready var _load_btn: Button = %LoadButton
@onready var _new_btn: Button = %NewButton
@onready var _nav_legend: Label = %NavLegend
@onready var _placement_banner: PanelContainer = %PlacementBanner
@onready var _placement_lbl: Label = %PlacementLabel
@onready var _focus_badge: PanelContainer = %FocusBadge


func setup(camera: Camera3D) -> void:
	if _touch:
		%HintButton.text = "操作说明"
		$FocusBadge/FollowText.text = "镜头跟随中"
	_menu.pressed.connect(_toggle_menu)
	_actions.draw.connect(_draw_menu_backing)
	_placement_banner.gui_input.connect(_on_placement_input)
	for button in [_audio_btn, _load_btn, _new_btn]:
		button.pressed.connect(close_menu)
	_charcoal_btn.pressed.connect(GameState.toggle_charcoal)
	_nav_btn.pressed.connect(GameState.toggle_nav_debug)
	_audio_btn.pressed.connect(audio_pressed.emit)
	_load_btn.pressed.connect(load_pressed.emit)
	_new_btn.pressed.connect(new_run_pressed.emit)
	%HintButton.pressed.connect(toggle_hint)
	GameState.charcoal_toggled.connect(_on_visual_toggles_updated)
	GameState.nav_debug_toggled.connect(_on_visual_toggles_updated)
	GameState.save_state_changed.connect(set_has_save)
	AudioManager.settings_changed.connect(_on_audio_settings_updated)
	if camera is ShelterCamera:
		camera.focus_state_changed.connect(_on_camera_focus_changed)
	_on_visual_toggles_updated(false)
	_on_audio_settings_updated()


func fit_layout(narrow: bool, compact: bool) -> void:
	$TopRightBar.offset_left = -466 if narrow else -694
	$TopRightBar.offset_top = 72 if narrow else 12
	_menu.custom_minimum_size.y = 46 if compact else 36
	_actions.columns = (3 if _load_btn.visible else 2) if narrow else 6
	_actions.size_flags_horizontal = SIZE_FILL if narrow else SIZE_SHRINK_END
	_actions.mouse_filter = MOUSE_FILTER_STOP if narrow else MOUSE_FILTER_IGNORE
	for button: Button in _actions.get_children():
		button.size_flags_horizontal = SIZE_EXPAND_FILL if narrow else SIZE_FILL
		button.custom_minimum_size.y = 46 if compact else 32
	# Leave the time strip clear even in short landscape windows.
	var badge_x := maxf(490, (size.x - _focus_badge.size.x) * 0.5)
	_focus_badge.position = Vector2(size.x - 166, 178) if narrow else Vector2(badge_x, 12)
	_placement_banner.offset_top = -218 if size.x < 1060 else -62
	_placement_banner.offset_bottom = _placement_banner.offset_top + 42
	_actions.queue_redraw()


func _draw_menu_backing() -> void:
	# On phones the menu temporarily occupies the secondary HUD rows.
	if _actions.columns < 6:
		var band := Rect2(-_actions.global_position.x, 0, size.x, _actions.size.y)
		_actions.draw_rect(band, Color("131416"))


func _on_placement_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_placement_banner.accept_event()
		GameState.cancel_placement_mode()


func _toggle_menu() -> void:
	if _actions.visible:
		close_menu()
	else:
		_actions.show()
		_menu.text = "收起"


func close_menu() -> bool:
	var was_open := _actions.visible or _hint_panel.visible
	_actions.hide()
	_hint_panel.hide()
	_menu.text = "菜单"
	return was_open


func _input(event: InputEvent) -> void:
	if not (_actions.visible or _hint_panel.visible):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for target in [_menu, _actions, _hint_panel]:
			if target.visible and target.get_global_rect().has_point(event.position):
				return
		close_menu()


func toggle_hint() -> void:
	_hint_panel.visible = not _hint_panel.visible


func set_placement(recipe_id: StringName) -> void:
	_placement_banner.visible = recipe_id != &""
	if _placement_banner.visible:
		var recipe := RecipeDatabase.get_recipe(recipe_id)
		var cancel_hint := "点此取消" if _touch else "右键 / Esc 取消"
		_placement_lbl.text = "点击高亮位置建造%s    ·    %s" % [recipe.get("name", "设施"), cancel_hint]


func set_night_mode(is_night: bool) -> void:
	close_menu()
	if _load_btn != null:
		_load_btn.visible = not is_night
	if _new_btn != null:
		_new_btn.visible = not is_night
	if _actions.columns != 6:
		_actions.columns = 2 if is_night else 3
	if _hint_lbl != null:
		if _touch:
			_hint_lbl.text = "轻点地面步行，双击奔跑。拖动画面移动视角。\n轻点角色卡切换角色，双击角色卡切换跟随。\n轻点时钟旁的按钮暂停或调整速度。"
			if is_night:
				_hint_lbl.text += "\n轻点模式栏切换行动方式，轻点门查看可选操作。"
		elif is_night:
			_hint_lbl.text = "单击慢走    双击奔跑    I / B 背包    M 静音\nQ 切换拾荒与战斗    E 切换近战武器\n点击门选择开门、偷窥或撬锁\n阴影凹槽可隐蔽或伏击    红色声波指示动静"
		else:
			_hint_lbl.text = "单击步行    双击奔跑    拖拽 / WASD 平移\n滚轮 / = / - / Z 缩放    1 / 2 / 3 / Tab 切人\nF / 空格 / 双击头像切换跟随\nI 公共仓库    P 暂停    M 静音"


func _on_camera_focus_changed(focused_node: Node3D) -> void:
	if _focus_badge != null:
		_focus_badge.visible = is_instance_valid(focused_node)


func set_has_save(has_save_file: bool) -> void:
	if _load_btn != null:
		_load_btn.disabled = not has_save_file


func _on_visual_toggles_updated(_ignored: bool) -> void:
	if _charcoal_btn != null:
		_charcoal_btn.text = ("炭笔  " if _touch else "炭笔 [C]  ") + ("开" if GameState.charcoal_enabled else "关")
	if _nav_btn != null:
		_nav_btn.text = ("路点  " if _touch else "路点 [V]  ") + ("开" if GameState.nav_debug_enabled else "关")
	if _nav_legend != null:
		_nav_legend.visible = GameState.nav_debug_enabled


func _on_audio_settings_updated() -> void:
	if _audio_btn != null and AudioManager != null:
		_audio_btn.text = ("音频  " if _touch else "音频 [M]  ") + ("静音" if AudioManager.is_muted else "开")
		_audio_btn.add_theme_color_override("font_color", ChalkIcons.DANGER if AudioManager.is_muted else ChalkIcons.PAPER)
