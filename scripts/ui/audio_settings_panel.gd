class_name AudioSettingsPanel
extends Control

## Compact dark chalkboard audio settings popover (anchored below TopRightBar).
## Controls Master / SFX / Ambience / Music bus volumes + Mute toggle (key [M])
## with live persistence via AudioManager -> user://settings.cfg.

var _is_open: bool = false
var _panel_box: PanelContainer
var _mute_btn: Button
var _sliders: Dictionary = {} # StringName -> HSlider
var _pct_labels: Dictionary = {} # StringName -> Label
var _web_hint_lbl: Label
var _syncing_ui: bool = false


func setup() -> void:
	name = "AudioSettingsPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel_box = ChalkIcons.make_chalk_board_panel(4.5, 16, 14)
	_panel_box.anchor_left = 1.0
	_panel_box.anchor_top = 0.0
	_panel_box.anchor_right = 1.0
	_panel_box.anchor_bottom = 0.0
	_panel_box.offset_left = -336.0
	_panel_box.offset_top = 48.0
	_panel_box.offset_right = -14.0
	_panel_box.offset_bottom = 304.0
	_panel_box.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel_box)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel_box.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "音频设置  AUDIO"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	hdr.add_child(title)

	_mute_btn = ChalkIcons.make_dark_button("静音 [M]: 关", Vector2(96.0, 26.0))
	_mute_btn.pressed.connect(func() -> void:
		AudioManager.toggle_mute()
	)
	hdr.add_child(_mute_btn)

	vbox.add_child(HSeparator.new())

	var bus_defs: Array[Array] = [
		[AudioManager.BUS_MASTER, "主音量  Master"],
		[AudioManager.BUS_SFX, "动作音效  SFX"],
		[AudioManager.BUS_AMBIENCE, "环境氛围  Ambience"],
		[AudioManager.BUS_MUSIC, "背景音乐  Music"],
	]

	for bdef in bus_defs:
		var bname: StringName = bdef[0]
		var blabel: String = bdef[1]

		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		vbox.add_child(row)

		var top_line := HBoxContainer.new()
		row.add_child(top_line)

		var lbl := Label.new()
		lbl.text = blabel
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88))
		top_line.add_child(lbl)

		var pct := Label.new()
		pct.text = "85%"
		pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pct.custom_minimum_size = Vector2(40.0, 0.0)
		pct.add_theme_font_size_override("font_size", 12)
		pct.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
		top_line.add_child(pct)
		_pct_labels[bname] = pct

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.custom_minimum_size = Vector2(260.0, 18.0)
		slider.focus_mode = Control.FOCUS_NONE
		slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_style_slider(slider)
		slider.value_changed.connect(func(v: float) -> void:
			if _syncing_ui:
				return
			AudioManager.set_bus_volume(bname, v / 100.0, true)
		)
		row.add_child(slider)
		_sliders[bname] = slider

	_web_hint_lbl = Label.new()
	_web_hint_lbl.text = "浏览器提示：点击任意位置后自动淡入环境音"
	_web_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_web_hint_lbl.add_theme_font_size_override("font_size", 10)
	_web_hint_lbl.add_theme_color_override("font_color", Color(0.76, 0.78, 0.80, 0.9))
	_web_hint_lbl.visible = not AudioManager.is_web_audio_unlocked()
	vbox.add_child(_web_hint_lbl)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	vbox.add_child(footer)

	var test_btn: Button = ChalkIcons.make_dark_button("试听提示音", Vector2(88.0, 26.0))
	test_btn.pressed.connect(func() -> void:
		AudioManager.play_sfx(&"barter_deal", -1.0, 0.03)
	)
	footer.add_child(test_btn)

	var close_btn: Button = ChalkIcons.make_paper_button("关闭", false, Vector2(72.0, 26.0))
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.pressed.connect(close_panel)
	footer.add_child(close_btn)

	AudioManager.settings_changed.connect(_sync_from_audio_manager)
	AudioManager.web_audio_unlocked_changed.connect(_on_web_audio_unlocked_changed)
	_sync_from_audio_manager()


func _exit_tree() -> void:
	if AudioManager != null:
		if AudioManager.settings_changed.is_connected(_sync_from_audio_manager):
			AudioManager.settings_changed.disconnect(_sync_from_audio_manager)
		if AudioManager.web_audio_unlocked_changed.is_connected(_on_web_audio_unlocked_changed):
			AudioManager.web_audio_unlocked_changed.disconnect(_on_web_audio_unlocked_changed)


func _style_slider(slider: HSlider) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.18, 0.185, 0.20, 0.95)
	bg.content_margin_top = 4
	bg.content_margin_bottom = 4
	bg.set_corner_radius_all(2)

	var fill := StyleBoxFlat.new()
	fill.bg_color = ShelterConstants.COLOR_ACCENT_ORANGE
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	fill.set_corner_radius_all(2)

	slider.add_theme_stylebox_override("slider", bg)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)


func _on_web_audio_unlocked_changed(unlocked: bool) -> void:
	if _web_hint_lbl != null:
		_web_hint_lbl.visible = not unlocked


func _sync_from_audio_manager() -> void:
	_syncing_ui = true
	for bname in AudioManager.ALL_BUSES:
		var vol: float = AudioManager.get_bus_volume(bname)
		var pct_i: int = int(round(vol * 100.0))
		if _sliders.has(bname):
			(_sliders[bname] as HSlider).value = float(pct_i)
		if _pct_labels.has(bname):
			(_pct_labels[bname] as Label).text = "%d%%" % pct_i
	if _mute_btn != null:
		_mute_btn.text = "静音 [M]: 开" if AudioManager.is_muted else "静音 [M]: 关"
		var col: Color = ShelterConstants.COLOR_DANGER_RED if AudioManager.is_muted else Color(0.92, 0.91, 0.88)
		_mute_btn.add_theme_color_override("font_color", col)
	_syncing_ui = false


func toggle_panel() -> void:
	if _is_open:
		close_panel()
	else:
		open_panel()


func open_panel() -> void:
	_is_open = true
	visible = true
	_sync_from_audio_manager()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.08)


func close_panel() -> void:
	_is_open = false
	visible = false


func is_panel_open() -> bool:
	return _is_open
