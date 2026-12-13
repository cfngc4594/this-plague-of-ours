extends Control

## Only the named, selected survivor can spend a dose. When the selection
## is healthy, the alert offers to switch to the most urgent patient first.
signal order(action: StringName)

const PAPER := ChalkIcons.PAPER
const RUST := ChalkIcons.ACCENT
const RED := ChalkIcons.DANGER
var patient: StringName
var focus := BaseButton.new()
var use := BaseButton.new()
var _clock: BiteClock
var _now: float
var _doses: int
var _selected: bool
var _at_home: Array[StringName] = []
var _waiting_ink: Texture2D
var _touch := DisplayServer.is_touchscreen_available()
var _ink: Texture2D
var _action: Texture2D
var _font: Font


func _ready() -> void:
	name = "BiteAlert"
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(342, 59)
	_font = ChalkIcons.get_ui_font()
	_waiting_ink = ChalkIcons.paper_texture(Vector2(342, 38), ChalkIcons.Stock.INK, 2)
	_ink = ChalkIcons.paper_texture(Vector2(221, 60), ChalkIcons.Stock.INK, 0)
	_action = ChalkIcons.paper_texture(Vector2(120, 60), ChalkIcons.Stock.INK, 2)
	for target: BaseButton in [focus, use]:
		target.focus_mode = FOCUS_NONE
		target.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		add_child(target)
	focus.name = "Patient"
	focus.size = Vector2(217, size.y)
	focus.tooltip_text = "点按切换到伤员。再次被咬会加快尸变。"
	focus.pressed.connect(_focus)
	use.name = "Blocker"
	use.position.x = 219
	use.size = Vector2(size.x - 219, size.y)
	use.pressed.connect(_on_use)
	hide()


func _focus() -> void:
	if GameState.is_modal_open() or not GameState.infection.clock_for(patient):
		return
	GameState.select_survivor(patient)
	GameState.request_focus_survivor(patient)


func _on_use() -> void:
	if not _selected or patient != GameState.selected_survivor_id:
		_focus()
	else:
		order.emit(&"treat")


func refresh() -> void:
	var outbreak := GameState.run_state.outbreak
	patient = GameState.selected_survivor_id
	_clock = GameState.infection.clock_for(patient)
	_selected = _clock != null
	if not _selected and not GameState.is_night_scavenge_active():
		for id in outbreak.bites:
			if not _clock or outbreak.bites[id].due < _clock.due:
				patient = id
				_clock = outbreak.bites[id]
	_at_home.clear()
	if GameState.is_night_scavenge_active():
		for id in outbreak.bites:
			if id != GameState.night_scavenger_id:
				_at_home.append(id)
	visible = _clock != null or not _at_home.is_empty()
	focus.visible = _clock != null
	use.visible = _clock != null
	if not visible:
		return
	size.y = (59 if _clock else 0) + 39 * _at_home.size()
	_now = GameState.campaign_minutes()
	if not _clock:
		queue_redraw()
		return
	_doses = GameState.infection.doses()
	use.disabled = _selected and (_doses == 0 or _clock.remaining(_now) == 0)
	if not _selected:
		use.tooltip_text = "先选中这位伤员"
	elif _doses == 0:
		use.tooltip_text = "厂职工医院的一楼药房、三楼药库能找到阻断剂。带在身上可立即使用，也可以回家后再用。"
	else:
		use.tooltip_text = "用一支阻断剂，解除当前感染。外伤需要另行包扎。"
	queue_redraw()


func _line(text: String, x: float, y: float, w: float, px: int, ink: Color) -> void:
	draw_string(_font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, w, px, ink)


func _draw() -> void:
	var top := 60 if _clock else 0
	for id in _at_home:
		_draw_waiting(id, top)
		top += 39
	if not _clock:
		return
	var tint := RUST if _clock.stage(_now) == BiteClock.Stage.LATENT else RED
	var bg := Color("331e1b") if focus.is_hovered() else Color("191718")
	draw_texture_rect(_ink, focus.get_rect(), false, Color(bg, 0.97))
	var dial := Vector2(31, 29)
	var ratio := float(_clock.remaining(_now)) / BiteClock.DURATION
	draw_arc(dial, 18, 0, TAU, 40, Color(tint, 0.21), 3, true)
	draw_arc(dial, 18, -PI / 2, TAU * ratio - PI / 2, 40, tint, 3, true)
	# A hand-drawn drop in the countdown dial.
	draw_circle(dial + Vector2.DOWN * 3, 6, tint, true, -1, true)
	draw_colored_polygon(PackedVector2Array([dial + Vector2(-5.5, 1), dial + Vector2(0, -10), dial + Vector2(5.5, 1)]), tint)
	draw_circle(dial + Vector2(-2, 4), 1.5, bg)
	var who := ShelterLayoutConfig.get_survivor_display_name(patient)
	_line(who + "  ·  " + _clock.label(_now), 60, 24, 148, 16, PAPER)
	_line("距尸变", 60, 47, 58, 15, tint)
	_line(_clock.countdown(_now), 118, 48, 87, 23, tint)

	var tone := Color("723623") if _selected else Color("34302d")
	if use.disabled:
		tone = Color("211f1e")
	elif use.is_hovered():
		tone = tone.lightened(0.13)
	draw_texture_rect(_action, use.get_rect(), false, Color(tone, 0.98))
	if not _selected:
		_line("切换伤员", 247, 35, 85, 16, PAPER)
	elif _doses == 0:
		_line("背包没药" if GameState.is_night_scavenge_active() else "无阻断剂", 245, 25, 92, 16, PAPER)
		var hint := "厂职工医院"
		if GameState.is_night_scavenge_active():
			hint = "回家可用药" if GameState.run_state.get_item_count(&"blocker") > 0 else "厂医院有药"
		_line(hint, 245, 45, 92, 13, RUST)
	else:
		ChalkIcons.draw_icon(self, &"blocker", Vector2(241, 30), 14, PAPER)
		_line("阻断剂 ×%d" % _doses, 258, 25, 80, 15, PAPER)
		_line("立即使用" if _touch else "使用   [T]", 258, 45, 78, 14, RUST)


## This is a reminder, not a remote treatment or selection target.
func _draw_waiting(id: StringName, top: float) -> void:
	var clock := GameState.infection.clock_for(id)
	if not clock:
		return
	var who := ShelterLayoutConfig.get_survivor_display_name(id)
	var expired := clock.remaining(_now) == 0
	var color := RUST if clock.stage(_now) == BiteClock.Stage.LATENT else RED
	draw_texture_rect(_waiting_ink, Rect2(0, top, size.x, 38), false, Color("1d1918", 0.96))
	_line("家中  ·  " + who, 14, top + 25, 111, 16, PAPER)
	if expired:
		_line("已尸变    ·    回家时当心", 127, top + 25, 202, 15, RED)
		return
	_line("距尸变 " + clock.countdown(_now), 127, top + 25, 110, 16, color)
	var stock := GameState.infection.doses() + GameState.run_state.get_item_count(&"blocker")
	_line("赶回去用药" if stock > 0 else "带药回家", 245, top + 25, 87, 15, PAPER)
