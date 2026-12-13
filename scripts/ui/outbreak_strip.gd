extends Control

## The live watch and three orders share the space between the clock and
## the menu. Each order is a real button, with the same handler as its key.
signal order(action: StringName)

const STAGE := ShelterWatch.Stage
const PAPER := ChalkIcons.PAPER
const RUST := ChalkIcons.ACCENT
const RED := ChalkIcons.DANGER
const ASH := Color("b2aca1")
const KEYS := {&"cover": "G", &"clock": "R", &"evade": "X"}
const TIPS := {
	&"cover": "全员放下手里的活，各自走到暗处。被看见时躲不住。",
	&"clock": "留在脚下，4 秒后连响三次。放好就离开这里。",
	&"evade": "趁感染者靠近时将它推开，争取 3 秒脱身。",
}

var alert := preload("res://scripts/ui/bite_alert.gd").new()
var status: BaseButton
var buttons: Dictionary[StringName, BaseButton] = {}
var headline := ""
var _world: WorldRoot
var _camera: ShelterCamera
var _actions: Control
var _alert_top := 0.0
var _night := false
var _noise := 0.0
var _danger := false
var _gate := -1
var _threat_note := ""
var _near := false
var _yard := false
var _hidden := 0
var _count := 0
var _target: Node3D
var _font: Font
var _ink: Texture2D
var _grain: Texture2D
var _touch := DisplayServer.is_touchscreen_available()


func _button(id: StringName, tip: String) -> BaseButton:
	var button := BaseButton.new()
	button.name = String(id).capitalize()
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.tooltip_text = tip
	add_child(button)
	return button


func setup(world: WorldRoot, camera: ShelterCamera, actions: Control) -> void:
	_actions = actions
	name = "OutbreakStrip"
	mouse_filter = MOUSE_FILTER_IGNORE
	_world = world
	_camera = camera
	_font = ChalkIcons.get_ui_font()
	_ink = ChalkIcons.paper_texture(Vector2(306, 54), ChalkIcons.Stock.INK, 1)
	_grain = ChalkIcons.paper_texture(Vector2(116, 48), ChalkIcons.Stock.INK, 2)
	status = _button(&"watch", "查看单元门。楼内有动静时，点这里看向感染者。")
	status.pressed.connect(_look)
	for id: StringName in KEYS:
		var button := _button(id, TIPS[id])
		button.pressed.connect(order.emit.bind(id))
		buttons[id] = button
	add_child(alert)
	alert.order.connect(order.emit)
	get_viewport().size_changed.connect(fit_layout, CONNECT_DEFERRED)
	GameState.noise_emitted.connect(_sound)
	fit_layout()


func fit_layout() -> void:
	var extent := get_viewport().get_visible_rect().size
	var left := (376.0 if _night else 452.0) + (34 if extent.y < 620 else 0)
	var width := minf(470 if _night else 634, extent.x - left - 109.0)
	size = Vector2(width, 52)
	position = Vector2(extent.x - width - 109, 5)
	# Short displays use the second row for the location and event notices.
	_alert_top = 146.0 if extent.x < 1110 else 56.0
	alert.position = Vector2(extent.x - position.x - alert.size.x - 10, _alert_top)
	buttons[&"cover"].visible = not _night
	var count := 2 if _night else 3
	var w := floorf(clampf(width / (count + 2.1), 51, 123))
	status.size = Vector2(width - w * count - 3, size.y)
	var x := status.size.x + 3
	for id: StringName in KEYS:
		var button := buttons[id]
		if button.visible:
			button.position = Vector2(x, 0)
			button.size = Vector2(w, size.y)
			x += w
	queue_redraw()


func _sound(_where: Vector3, radius: float, kind: StringName, source: StringName, intensity: float) -> void:
	if GameState.is_night_scavenge_active() and (kind == &"lure" or source == GameState.night_scavenger_id):
		_noise = maxf(_noise, minf(1.0, intensity * radius / 10.0))


func _look() -> void:
	if not GameState.is_modal_open() and is_instance_valid(_target):
		# Snap to a point, never follow an unseen NPC into the next room.
		_camera.focus_on_world_point(_target.global_position)


func _watch(watch: ShelterWatch) -> void:
	_threat_note = ""
	_target = watch.hunter if watch.hunter else watch.front
	_gate = watch.front.integrity.remaining
	var street := GameState.run_state.outbreak.street
	var limit := StreetNoise.ALARM if watch.stage == STAGE.CLEAR else StreetNoise.NOTICE
	_noise = minf(1.0, street.level / limit)
	_danger = GameState.run_state.outbreak.active
	_count = 0
	_hidden = 0
	for node in GameState.get_all_survivors():
		var actor := node as SurvivorAgent
		if actor and actor.visible and actor.get_survival_state().is_alive:
			_count += 1
			_hidden += int(actor.is_hiding_undetected())
	match watch.stage:
		STAGE.QUIET: headline = "街口安静" if _noise < 1 else "传到街上"
		STAGE.WARNING: headline = "脚步 %d秒" % ceili(watch.seconds)
		STAGE.APPROACH: headline = "正在靠近"
		STAGE.BATTER: headline = "正在撞门"
		STAGE.ENTER: headline = "破门而入"
		STAGE.SEARCH:
			var floor_idx := watch.hunter.position.y / ShelterLayoutConfig.FLOOR_LEVELS[1]
			headline = "%d楼 %s" % [roundi(floor_idx) + 1, watch.hunter.get_state_label()]
		STAGE.RETREAT: headline = "正在离开"
		STAGE.CLEAR:
			headline = "脚步远了" if _gate > 0 else "楼门已破"
			if watch.may_return():
				headline = "小心折返"
	var former := watch.residents.priority()
	if not former:
		return
	_danger = true
	var total := watch.residents.agents.size() + int(watch.hunter != null or watch.stage == STAGE.WARNING)
	var pressing := former.rising > 0 or former.activity == InfectedAgent.Activity.HUNT
	if pressing or watch.stage in [STAGE.QUIET, STAGE.CLEAR, STAGE.RETREAT]:
		_target = former
		headline = former.status_title()
		_threat_note = "院内" if former.outside else "%d楼" % (roundi(former.position.y / ShelterConstants.FLOOR_HEIGHT) + 1)
	else:
		_threat_note = "楼内"
	if total > 1:
		_threat_note += " +%d" % (total - 1)


func _outside(actor: SurvivorAgent, delta: float) -> void:
	_gate = -1
	_target = null
	_danger = false
	_noise = maxf(0.0, _noise - delta * 0.48 * GameState.time_scale)
	headline = "留意脚步"
	var best := INF
	for node in GameState.get_all_npcs():
		var npc := node as InfectedAgent
		if not npc or not npc.is_visible_in_fog or npc.is_downed() or not actor:
			continue
		var distance := npc.position.distance_squared_to(actor.position)
		if distance < best:
			best = distance
			_target = npc
			headline = npc.status_title()
			_danger = npc.is_alert_or_hostile()


func current_response() -> OutbreakResponse:
	return _world.area.response if is_instance_valid(_world.area) else null


func _process(delta: float) -> void:
	var area := _world.area
	visible = is_instance_valid(area) and area.response != null and not GameState.is_modal_open() \
			and not GameState.is_placement_mode and GameState.run_state != null
	if not visible:
		return
	if _night != GameState.is_night_scavenge_active():
		_night = not _night
		_noise = 0.0
		status.tooltip_text = "点按查看视野中的感染者" if _night else "点按查看单元门或楼内的感染者"
		fit_layout()
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	if area is ShelterArea:
		_watch(area.watch)
	else:
		_outside(actor, delta)
	alert.refresh()
	if alert.visible:
		# Keep both menu rows and the dose clickable, even mid-chase.
		var below_menu := _actions.get_global_rect().end.y + 6 - global_position.y if _actions.visible else 0.0
		alert.position.y = maxf(_alert_top, below_menu)
	status.disabled = not is_instance_valid(_target)
	_near = area.response.nearest(actor) != null
	_yard = area.response.at_exit(actor)
	buttons[&"clock"].tooltip_text = "扔到院里。楼里的感染者可能撞坏单元门，离开后别再弄出动静。" if _yard else TIPS[&"clock"]
	buttons[&"cover"].disabled = _hidden == _count
	buttons[&"clock"].disabled = area.response.clock_cooldown > 0 or not actor or actor.is_hiding()
	buttons[&"evade"].disabled = not _near or area.response.escape_cooldown > 0
	queue_redraw()


func _text(s: String, at: Vector2, w: float, px: int, color: Color) -> void:
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, px, color)


func _draw() -> void:
	if not status or not is_instance_valid(_world.area) or not _world.area.response:
		return
	_clock_pin(_world.area.response)
	_readout()
	for id: StringName in KEYS:
		if buttons[id].visible:
			_action(id, buttons[id], _world.area.response)


func _clock_pin(response: OutbreakResponse) -> void:
	if response.rings == 0 or _camera.is_position_behind(response.clock_position):
		return
	var p := _camera.unproject_position(response.clock_position) - position + Vector2(0, 15)
	draw_circle(p, 15, Color("191816"))
	draw_arc(p, 15, -PI / 2, -PI / 2 + TAU * response.next_ring / OutbreakResponse.ARM_TIME, 27, RUST, 2.0, true)
	draw_clock(self, p, PAPER if response.rings == OutbreakResponse.RINGS else RUST)


func _readout() -> void:
	var w := status.size.x
	var compact := w < 202 or _night
	var tone := Color("241f1b") if status.is_hovered() else Color("131415")
	draw_texture_rect(_ink, status.get_rect(), false, Color(tone, 0.94))
	var color := RED if _danger else (RUST if _noise >= 1 else PAPER)
	var span := w - (100 if not compact else 0)
	var px := 14 if compact or span < 132 else 16
	_text(headline, Vector2(1, 22), span, px, color)
	if _gate >= 0:
		var bar := RUST if _gate > 2 else RED
		if not compact:
			var note := "楼门  %d/8" % _gate
			if _threat_note:
				note = _threat_note + "   门%d/8" % _gate
			_text(note, Vector2(0, 41), span, 14, bar)
		if compact:
			ChalkIcons.draw_icon(self, &"door_closed", Vector2(14, 36), 8.0, bar)
		var start := span if not compact else 25.0
		var pitch := (w - start - 10) / 8.0
		for i in 8:
			draw_rect(Rect2(start + i * pitch, 33, pitch - 2, 6), bar if i < _gate else Color("5d544a"))
	var right := w - 13
	var x := span if not compact else right - 28
	var y := 23 if not compact or _gate >= 0 else 40
	if compact and _gate >= 0:
		y = 46
	var label := "响动" if _night else "声响"
	if not compact:
		_text(label, Vector2(x, 22), 34, 14, ASH)
		x += 38
	elif _gate < 0:
		var inset := maxf(6, (w - 132) * 0.5)
		_text(label, Vector2(inset, 41), 40, 14, ASH)
		x = inset + 46
		right = w - inset
	else:
		x = 25
	var pitch := (right - x) / 9.0
	for i in 9:
		var h := 3.0 if compact and _gate >= 0 else 4.0 + absf(sin(i * 1.8)) * 11.0
		var c := (RED if i >= 7 else RUST) if _noise * 9 > i else Color("62594f")
		draw_rect(Rect2(x + i * pitch, y - h, pitch - 2.0, h), c)


func _action(id: StringName, button: BaseButton, response: OutbreakResponse) -> void:
	var w := button.size.x
	var large := w >= 112
	var px := 16 if w >= 80 else 14
	var key := "" if _touch or w < 86 else KEYS[id] as String
	var label := ""
	var urgent := false
	match id:
		&"cover":
			label = "躲藏" if _hidden == 0 else "躲 %d/%d" % [_hidden, _count]
			urgent = _danger and _hidden < _count
		&"clock":
			label = "门外响" if _yard else "闹钟"
			if response.rings > 0:
				label = "%d秒响" % ceili(response.next_ring) if response.rings == OutbreakResponse.RINGS else "响铃中"
				urgent = true
			elif response.clock_cooldown > 0:
				label = "%d秒" % ceili(response.clock_cooldown)
		&"evade":
			label = "推开" if response.escape_cooldown <= 0 else "%d秒" % ceili(response.escape_cooldown)
			urgent = _near and not button.disabled
	var x := button.position.x
	var bg := Color("211f1e") if not button.disabled else Color("151617")
	if urgent:
		bg = Color("88341d")
	if button.is_hovered() and not button.disabled:
		bg = bg.lightened(0.17)
	draw_texture_rect(_grain, button.get_rect().grow(-1), false, Color(bg, 0.96))
	var c := ASH if button.disabled and not urgent else PAPER
	var baseline := 34 if button.is_pressed() else 32
	var end := w - (25 if key else 0)
	var left := 0.0
	if large:
		var middle := Vector2(x + 21, baseline - 6)
		if id == &"clock":
			draw_clock(self, middle, c)
		else:
			ChalkIcons.draw_icon(self, &"hide" if id == &"cover" else &"cabinet", middle, 11, c)
		left = 33.0
	if _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > end - left:
		px = 14
	_text(label, Vector2(x + left, baseline), end - left, px, c)
	if key:
		draw_rect(Rect2(x + w - 27, baseline - 16, 19, 20), Color(c, 0.44), false, 1.0)
		_text(key, Vector2(x + w - 27, baseline - 1), 19, 13, RUST if not urgent else c)


static func draw_clock(canvas: CanvasItem, point: Vector2, color: Color) -> void:
	canvas.draw_arc(point, 8.2, 0, TAU, 25, color, 1.9, true)
	canvas.draw_polyline(PackedVector2Array([point + Vector2(0, -6), point, point + Vector2(4, 2)]), color, 1.8, true)
	for side in [-1, 1]:
		canvas.draw_line(point + Vector2(4 * side, -10), point + Vector2(9 * side, -6), color, 3.0, true)
		canvas.draw_line(point + Vector2(4 * side, 7), point + Vector2(6 * side, 10), color, 1.8, true)
