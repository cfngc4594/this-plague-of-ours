class_name AudioSettingsPanel
extends ModalPanel

## Compact dark chalkboard audio settings popover (anchored below TopRightBar).
## Controls Master / SFX / Ambience / Music bus volumes + Mute toggle (key [M])
## with live persistence via AudioManager -> user://settings.cfg.

@onready var _mute_btn: Button = %MuteButton
var _sliders: Dictionary = {} # StringName -> HSlider
var _pct_labels: Dictionary = {} # StringName -> Label
@onready var _web_hint_lbl: Label = %WebHintLabel
var _syncing_ui: bool = false


func _ready() -> void:
	hide()
	for bus in AudioManager.ALL_BUSES:
		var slider := get_node("%" + String(bus) + "Slider") as HSlider
		_sliders[bus] = slider
		_pct_labels[bus] = slider.get_node("../TopLine/Percentage")
		slider.value_changed.connect(_on_volume_changed.bind(bus))
	_mute_btn.pressed.connect(AudioManager.toggle_mute)
	%TestButton.pressed.connect(func() -> void: AudioManager.play_sfx(&"barter_deal", -1.0, 0.03))
	%CloseButton.pressed.connect(close_panel)
	AudioManager.settings_changed.connect(_sync_from_audio_manager)
	AudioManager.web_audio_unlocked_changed.connect(_on_web_audio_unlocked_changed)
	_on_web_audio_unlocked_changed(AudioManager.is_web_audio_unlocked())
	_sync_from_audio_manager()


func _on_volume_changed(value: float, bus: StringName) -> void:
	if not _syncing_ui:
		AudioManager.set_bus_volume(bus, value / 100.0, true)


func _exit_tree() -> void:
	super._exit_tree()
	if AudioManager != null:
		if AudioManager.settings_changed.is_connected(_sync_from_audio_manager):
			AudioManager.settings_changed.disconnect(_sync_from_audio_manager)
		if AudioManager.web_audio_unlocked_changed.is_connected(_on_web_audio_unlocked_changed):
			AudioManager.web_audio_unlocked_changed.disconnect(_on_web_audio_unlocked_changed)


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
	_open_modal()
	_sync_from_audio_manager()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.08)
