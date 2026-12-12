class_name HudControls
extends Control

## Persistent shortcuts and status banners, above both day and night bars.
signal audio_pressed()
signal load_pressed()
signal new_run_pressed()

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


func toggle_hint() -> void:
	_hint_panel.visible = not _hint_panel.visible


func set_placement(recipe_id: StringName) -> void:
	_placement_banner.visible = recipe_id != &""
	if _placement_banner.visible:
		var recipe := RecipeDatabase.get_recipe(recipe_id)
		_placement_lbl.text = "点击高亮地板空槽建造【%s】  |  右键 / ESC 取消" % recipe.get("name", "设施")


func set_night_mode(is_night: bool) -> void:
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


func set_has_save(has_save_file: bool) -> void:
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
