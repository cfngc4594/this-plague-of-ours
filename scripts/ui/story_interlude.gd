extends ModalPanel

## Time here is real time. The campaign clock and normal camera controls
## stay suspended until the last frame or an explicit skip.
enum Moment { OPENING, MORNING, COLD, LOSS, PEACE, DEFEAT }
signal finished(last: Moment)

const PAPER := ChalkIcons.PAPER
const AMBER := ChalkIcons.ACCENT
const ICE := ChalkIcons.COLD
const INK := ChalkIcons.INK
const DURATIONS := {
	Moment.OPENING: 19.0, Moment.MORNING: 2.1, Moment.COLD: 5.4,
	Moment.LOSS: 5.7, Moment.PEACE: 5.2, Moment.DEFEAT: 4.8,
}
const MEMORIES := {
	&"pavle": "他擦干净的那块门牌，还挂在门口。",
	&"katia": "她画过这扇窗。本子后面，还有几页空白。",
	&"bruno": "厨房里，那把缺了口的长柄勺还挂在原处。",
}
const OUTBREAK_LINES := [
	"送饺子到机修厂家属院，北桥断了。",
	"林岚把我拉进三号楼，关了我的手机。",
	"隔壁的闹钟一响，楼道里的脚步全停了。",
	"那些感染者挨家推门，推不开就撞。",
	"她凑到我耳边说，别出声。它们在听。",
]
const OPENING_LINES := [
	"北岭县断了桥。手机也没了信号。",
	"送到机修厂家属院，车在冰上摔了。",
	"林岚扶我进了三号楼。她也烧得厉害。",
	"楼牌上刻着一九五九。暖气早就凉了。",
	"我把两份饺子摆上桌，还冒着热气。",
]

var moment: Moment
var _ending: Moment
var _losses: Array[StringName] = []
var _remembered: StringName
var _seconds := 0.0
var _camera: ShelterCamera
var _home: Vector3
var _resume_camera := false
var _font: Font
var _headline: Font
var _paper: Texture2D
var _scuffs: Texture2D
var _tape: Texture2D
var _scale := 1.0

@onready var _wash: ShaderMaterial = $Wash.material


func _ready() -> void:
	set_process(false)
	set_process_input(false)
	$Skip.pressed.connect(skip)
	$Sound.pressed.connect(AudioManager.unlock_web_audio)
	AudioManager.web_audio_unlocked_changed.connect(_update_sound_prompt)
	AudioManager.settings_changed.connect(_update_sound_prompt)
	_font = ChalkIcons.get_ui_font()
	_headline = ChalkIcons.get_ui_theme().get_font("font", "Headline")
	_paper = ChalkIcons.paper_texture(Vector2(218, 255), ChalkIcons.Stock.HEADER)
	_scuffs = ChalkIcons.paper_texture(Vector2(198, 198), ChalkIcons.Stock.PRINT)
	_tape = ChalkIcons.paper_texture(Vector2(94, 26), ChalkIcons.Stock.HEADER, 3)


func _update_sound_prompt(_unlocked := false) -> void:
	$Sound.visible = not AudioManager.is_web_audio_unlocked() and not AudioManager.is_muted


func play_opening(camera: ShelterCamera) -> void:
	_begin(camera, Moment.OPENING, [])


func play_dawn(camera: ShelterCamera, lost: Array[StringName]) -> void:
	var run := GameState.run_state
	var last := Moment.MORNING
	if not run.has_any_alive_survivor():
		last = Moment.DEFEAT
	elif run.is_victory_reached():
		last = Moment.PEACE
	elif run.is_cold_wave_day() and not run.is_cold_wave_day(run.day - 1):
		last = Moment.COLD
	elif not lost.is_empty():
		last = Moment.LOSS
	_begin(camera, last, lost)


func _begin(camera: ShelterCamera, last: Moment, lost: Array[StringName]) -> void:
	close_panel()
	_ending = last
	_losses = lost.duplicate()
	camera.cancel_gestures()
	if last == Moment.OPENING:
		_camera = camera
		_resume_camera = camera.is_processing()
		_home = camera.position
		camera.set_process(false)
	_update_sound_prompt()
	_open_modal()
	set_process_input(true)
	set_process(true)
	_next()


func _next() -> void:
	_seconds = 0.0
	moment = _ending if _losses.is_empty() else Moment.LOSS
	_remembered = _losses.pop_front() if moment == Moment.LOSS else &""
	_wash.set_shader_parameter("opening", 1.0 if moment == Moment.OPENING else 0.0)
	var tint := Color("101113")
	if moment == Moment.COLD:
		tint = Color("102237")
	elif moment == Moment.PEACE:
		tint = Color("2b2119")
	_wash.set_shader_parameter("tint", tint)
	$Skip.text = "跳过" if DisplayServer.is_touchscreen_available() else "跳过  [空格]"
	if moment == Moment.PEACE:
		AudioManager.play_sfx(&"radio_static", -9.0)
	elif moment != Moment.OPENING:
		AudioManager.play_sfx(&"ui_paper", -10.0)
	_refresh()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode != KEY_M:
		get_viewport().set_input_as_handled()
		AudioManager.unlock_web_audio()
		if not event.echo and event.keycode in [KEY_SPACE, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
			skip()


func skip() -> void:
	if not is_panel_open():
		return
	var last := _ending
	close_panel()
	finished.emit(last)


## Cancel on a reload or area change without running a stale continuation.
func close_panel() -> void:
	if not is_panel_open():
		return
	set_process_input(false)
	set_process(false)
	if is_instance_valid(_camera):
		_camera.position = _home
		_camera.set_process(_resume_camera)
	_camera = null
	_losses.clear()
	super.close_panel()


func _exit_tree() -> void:
	close_panel()


func _process(delta: float) -> void:
	var before := _seconds
	_seconds += delta
	if moment == Moment.OPENING:
		for beat in [1.25, 3.5]:
			if before < beat and _seconds >= beat:
				AudioManager.play_sfx(&"ui_paper", -7.0)
		if before < 8.6 and _seconds >= 8.6:
			if GameState.run_state.outbreak:
				AudioManager.play_sfx(&"door_batter", -6.0)
			else:
				AudioManager.play_sfx(&"door_close", -11.0)
	if _seconds >= DURATIONS[moment]:
		if not _losses.is_empty() or moment != _ending:
			_next()
		else:
			skip()
	else:
		_refresh()


func _refresh() -> void:
	var remaining: float = DURATIONS[moment] - _seconds
	if moment == Moment.OPENING:
		# A slow track along the telephone wires, then pull back to reveal all three floors.
		var street := Vector3(-17.8 + 0.21 * _seconds, 5.5, 14.6)
		_camera.position = street.lerp(_home, smoothstep(12.3, DURATIONS[moment], _seconds))
		_wash.set_shader_parameter("blackout", 1.0 - smoothstep(0.15, 1.65, _seconds))
		_wash.set_shader_parameter("shade", 0.89)
		$Wash.modulate.a = smoothstep(0.0, 5.0, remaining)
	else:
		# Keep a continuous dark exposure between consecutive memories. Only
		# the last transition back to play should bring up the house lights.
		var into_story := moment != _ending or not _losses.is_empty() or moment in [Moment.PEACE, Moment.DEFEAT]
		_wash.set_shader_parameter("blackout", 1.0 - smoothstep(0.0, 0.6, remaining) if into_story else 0.0)
		_wash.set_shader_parameter("shade", 0.65 if moment == Moment.MORNING else 0.82)
		$Wash.modulate.a = 1.0 if into_story else smoothstep(0.0, 0.66, remaining)
	queue_redraw()


func _draw() -> void:
	if not is_panel_open():
		return
	_scale = minf(size.x / 1200.0, size.y / 640.0)
	if moment == Moment.OPENING:
		_draw_opening()
	else:
		_draw_dawn()


func _at(offset: Vector2, angle := 0.0) -> void:
	draw_set_transform((size * 0.5 + offset * _scale).round(), deg_to_rad(angle), Vector2.ONE * _scale)


func _line(pos: Vector2, width: float, tint: Color) -> void:
	draw_texture_rect(_tape, Rect2(pos, Vector2(width, 3.5)), false, tint)


func _draw_opening() -> void:
	var out := 1.0 - smoothstep(13.45, 15.2, _seconds)
	if out <= 0.0:
		return
	var title := out * smoothstep(0.52, 1.55, _seconds)
	_at(Vector2(-516, -180))
	var outbreak := GameState.run_state.outbreak != null
	var lines := OUTBREAK_LINES if outbreak else OPENING_LINES
	var caption := "北岭县 · 失序     /     周远的手记" if outbreak else "第 1 天    ·    周远的手记"
	draw_string(_headline, Vector2.ZERO, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size", "SectionTitle"), Color(AMBER, title))
	draw_string(_headline, Vector2(0, 74), "最后一单", HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size", "StoryTitle"), Color(PAPER, title))
	_line(Vector2(0, 97), 108 * title, Color(AMBER, title))
	for i in lines.size():
		var beat: float = [1.7, 3.3, 3.95, 6.3, 7.4][i]
		var a := smoothstep(beat, beat + 0.85, _seconds)
		var y := 149.0 + i * 38 + (16 if i > 0 else 0) + (16 if i > 2 else 0)
		draw_string(_font, Vector2(0, y + (1.0 - a) * 6), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size", "CompactTitle"), Color(PAPER, a * out))
	_photo(&"pavle", Vector2(158, -68), -8, smoothstep(1.25, 2.6, _seconds), out)
	_photo(&"katia", Vector2(355, 64), 6, smoothstep(3.5, 4.85, _seconds), out)


func _photo(id: StringName, center: Vector2, angle: float, reveal: float, alpha: float) -> void:
	if reveal <= 0.0:
		return
	var a := reveal * alpha
	_at(center + Vector2(4, -12) * (1.0 - reveal), angle * (1.15 - reveal * 0.15))
	var print_rect := Rect2(-115, -135, 230, 270)
	var face := Rect2(-102, -122, 204, 204)
	draw_texture_rect(_paper, Rect2(print_rect.position + Vector2(7, 11), print_rect.size), false, Color(0, 0, 0, a * 0.54))
	draw_texture_rect(_paper, print_rect, false, Color(PAPER, a))
	var portrait := ModelLibrary.get_portrait_texture(id)
	if portrait:
		draw_texture_rect(portrait, face, false, Color(PAPER, a))
	draw_texture_rect(_scuffs, face, false, Color(PAPER, a))
	draw_string(_headline, Vector2(-104, 116), ShelterLayoutConfig.get_survivor_display_name(id), HORIZONTAL_ALIGNMENT_CENTER, 208, get_theme_font_size("font_size", "CompactTitle"), Color(INK, a))
	draw_texture_rect(_tape, Rect2(-46, -145, 97, 28), false, Color(Color("d3bf95"), a * 0.78))
	if moment == Moment.LOSS:
		var ribbon := PackedVector2Array([Vector2(-115, -97), Vector2(-77, -135),
			Vector2(-56, -135), Vector2(-115, -76)])
		draw_colored_polygon(ribbon, Color(Color("171517"), a))


func _draw_flurry(alpha: float) -> void:
	# Stable tracks in three depth bands. No draws on the gameplay RNG.
	for i in 120:
		var layer := 1.0 + (i % 3) * 0.6
		var drift := _seconds * layer
		var x := fposmod(i * 137.1 - drift * 62.0 + sin(_seconds + i) * 10, size.x)
		var y := fposmod(i * 341.7 + drift * 82.0, size.y)
		var edge := smoothstep(0.16, 0.47, absf(x / size.x - 0.5))
		var p := Vector2(x, y)
		draw_line(p, p + Vector2(-1.6, 2.4) * layer, Color(ICE, edge * alpha * 0.19), layer, true)


func _draw_dawn() -> void:
	var run := GameState.run_state
	var caption := "第 %d 天   ·   清晨" % run.day
	var title := "第 %d 天" % run.day
	var text := "清晨    ·    屋内 %d°C" % roundi(run.get_indoor_temperature())
	var accent := AMBER
	var quick := moment == Moment.MORNING
	var fade := 0.4 if quick else 0.75
	var alpha := smoothstep(0.0, fade, _seconds) * smoothstep(0.0, fade, DURATIONS[moment] - _seconds)
	var origin := Vector2.ZERO
	match moment:
		Moment.LOSS:
			var name_text := ShelterLayoutConfig.get_survivor_display_name(_remembered)
			title = name_text + ("离开了我们" if run.outbreak else "没有回来")
			text = MEMORIES.get(_remembered, "今早，餐桌旁多了一把空椅子。")
			if run.outbreak and run.outbreak.turned.has(_remembered):
				title = name_text + "尸变了"
				var prior := run.outbreak.turned[_remembered]
				text = "楼道里的脚步还在响。别再喊名字了。" if prior.is_home() else "去时留下的脚印，只有一行。"
			_photo(_remembered, Vector2(-316, 0), -5, 1.0, alpha)
			origin = Vector2(135, 0)
		Moment.COLD:
			_draw_flurry(alpha)
			title = "寒潮来了"
			caption += "    ·    室外 %d°C" % roundi(run.get_outside_temperature())
			if run.count_facilities(&"heater") == 0:
				text = "窗上结了冰。天黑以前，得想办法搭个暖炉。"
			elif run.get_lit_heater_fuels().is_empty():
				text = "窗上结了冰。得给暖炉添点燃料了。"
			else:
				text = "炉子还是热的。今晚记得多备些柴火。"
			accent = ICE
		Moment.PEACE:
			title = "北桥通车了"
			text = "第一辆班车开过铁道口，司机按了三声喇叭。"
			if run.outbreak:
				title = "接驳车来了"
				text = "车停在厂门口，没按喇叭。司机朝三号楼挥了挥手。"
		Moment.DEFEAT:
			title = "最后一页"
			text = "风翻过了手记，今天这一页没有人写。"
			accent = Color("c7bdb0")
	_at(origin + Vector2(0, 4 * (1.0 - alpha)))
	if not quick:
		draw_string(_headline, Vector2(-320, -75), caption, HORIZONTAL_ALIGNMENT_CENTER, 640, get_theme_font_size("font_size", "SectionTitle"), Color(accent, alpha))
	draw_string(_headline, Vector2(-320, 5), title, HORIZONTAL_ALIGNMENT_CENTER, 640, get_theme_font_size("font_size", "StoryTitle"), Color(PAPER, alpha))
	_line(Vector2(-53 * alpha, 28), 106 * alpha, Color(accent, alpha))
	draw_string(_font, Vector2(-320, 78), text, HORIZONTAL_ALIGNMENT_CENTER, 640, get_theme_font_size("font_size", "CompactTitle"), Color(PAPER, alpha))
