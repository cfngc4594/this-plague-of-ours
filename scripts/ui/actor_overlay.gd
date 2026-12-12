extends Control

## This layer never grabs mouse input. Camera releases still handle a drag
## across a portrait, an actor, or a speech balloon as one continuous pan.
signal talk_requested(actor: SurvivorAgent, other: SurvivorAgent)

const PAPER := Color("f3eeda")
const CHARCOAL := Color("181919")
const RUST := Color("eca267")
const FONT_SIZE := 16
var _camera: Camera3D
var _font: Font
var _lines: Dictionary = {}
var _events: Array[Dictionary] = []
var _heads: Dictionary = {}
var _bodies: Dictionary = {}
var _talk: Dictionary = {}
var _buttons: Control
var _hover: SurvivorAgent
var _time := 0.0
var _frost := false
var _paper: Texture2D
var _ink: Texture2D


func setup(camera: Camera3D) -> void:
	_camera = camera
	_buttons = get_node("../../WorldBubbles")
	_font = ChalkIcons.get_ui_font()
	_paper = ChalkIcons.paper_texture(Vector2(240, 62), ChalkIcons.Stock.HEADER, 2)
	_ink = ChalkIcons.paper_texture(Vector2(292, 74), ChalkIcons.Stock.INK, 1)
	GameState.speech_requested.connect(speak)
	GameState.survivor_recruited.connect(_welcome)
	GameState.temperature_changed.connect(_on_temperature)


func clear() -> void:
	_lines.clear()
	_events.clear()
	_heads.clear()
	_bodies.clear()
	_talk.clear()
	_hover = null
	queue_redraw()


func _on_temperature(indoor: float, outside: float, _wave: bool) -> void:
	_frost = (outside if GameState.is_night_scavenge_active() else indoor) < 10.0


func _welcome(id: StringName) -> void:
	announce(ShelterLayoutConfig.get_survivor_display_name(id) + " 加入了我们", "今晚餐桌旁要多添一个位子。", id)


func announce(title: String, detail: String, id: StringName = &"") -> void:
	_events.append({"title": title, "detail": detail, "portrait": ModelLibrary.get_portrait_texture(id), "age": 0.0})


func end_turn() -> void:
	# Only the pair chatting in the shelter share a turn. Other characters'
	# thoughts and night dialogue have independent lifetimes.
	for id in _lines.keys():
		if _lines[id].turn:
			_lines.erase(id)


func speak(actor: Node3D, text: String, kind: StringName = &"speech", turn_seconds := 0.0) -> void:
	if not is_instance_valid(actor) or text.is_empty():
		return
	var turn := turn_seconds > 0.0
	if turn:
		end_turn()
	var lines := PackedStringArray()
	var line := ""
	var width := 0.0
	for letter in text:
		if letter == "\n" or (line.length() >= 13 and not "。，！？、…」".contains(letter)):
			lines.append(line)
			line = ""
		if letter != "\n":
			line += letter
	if not line.is_empty():
		lines.append(line)
	for row in lines:
		width = maxf(width, _font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	_lines[actor.get_instance_id()] = {
		"actor": weakref(actor), "lines": lines, "thought": kind == &"thought",
		"size": Vector2(width + 36, lines.size() * 22 + 19),
		"turn": turn, "anchor": _head_world(actor) - actor.global_position if turn else Vector3.ZERO,
		"age": 0.0, "duration": turn_seconds if turn else clampf(2.25 + text.length() * 0.095, 3.4, 7.2),
	}


func _seen(actor: Node3D) -> bool:
	if not is_instance_valid(actor) or not actor.is_visible_in_tree():
		return false
	if actor is NightNpcAgent and not actor.is_visible_in_fog:
		return false
	return not _camera.is_position_behind(actor.global_position)


func _head_world(actor: Node3D) -> Vector3:
	if actor is SurvivorAgent or actor is NightNpcAgent:
		return actor.head_position()
	return actor.global_position + Vector3.UP * 1.9


func _project(actor: Node3D) -> Vector2:
	return _camera.unproject_position(_head_world(actor))


func _pick(pos: Vector2) -> SurvivorAgent:
	var closest: SurvivorAgent
	var best := INF
	for actor in _bodies:
		if not is_instance_valid(actor):
			continue
		var box: Rect2 = _bodies[actor]
		var distance := pos.distance_squared_to(box.get_center())
		if box.has_point(pos) and distance < best:
			best = distance
			closest = actor
	return closest


func handle_click(pos: Vector2) -> bool:
	if GameState.is_night_scavenge_active() or GameState.is_placement_mode or GameState.is_modal_open():
		return false
	var selected := GameState.get_selected_survivor() as SurvivorAgent
	for other in _talk:
		if is_instance_valid(other) and pos.distance_to(_talk[other]) <= 18 and selected and selected != other:
			talk_requested.emit(selected, other)
			return true
	var hit := _pick(pos)
	if not hit:
		return false
	GameState.select_survivor(hit.survivor_id)
	return true


func _talk_position(head: Vector2, dx: float, radius: float) -> Vector2:
	# The existing action buttons have padded hit targets. Keep the three
	# dots clear of their entire click regions, including on touch screens.
	var obstacles: Array[Rect2] = []
	for button: Control in _buttons.get_children():
		if button.visible:
			obstacles.append(button.get_global_rect().grow(16.0))
	for other: Vector2 in _talk.values():
		obstacles.append(Rect2(other - Vector2(33, 33), Vector2(66, 66)))
	for point: Vector2 in [head + Vector2(dx, 12), head + Vector2(-dx, 12),
			head + Vector2(dx, -19), head + Vector2(-dx, -19), head - Vector2(0, 26)]:
		if not get_viewport_rect().grow(-radius).has_point(point):
			continue
		var clear_spot := true
		for obstacle in obstacles:
			if obstacle.has_point(point):
				clear_spot = false
				break
		if clear_spot:
			return point
	return head - Vector2(0, 26)


func _process(delta: float) -> void:
	if not is_instance_valid(_camera):
		return
	visible = not GameState.is_modal_open()
	_bodies.clear()
	_heads.clear()
	_talk.clear()
	if not visible:
		return
	_time += delta
	if not _events.is_empty():
		_events[0].age += delta
		if _events[0].age > 3.7:
			_events.pop_front()
	for id in _lines.keys():
		var entry: Dictionary = _lines[id]
		entry.age += delta * GameState.time_scale if entry.turn else delta
		if entry.age > entry.duration or not _seen(entry.actor.get_ref()):
			_lines.erase(id)

	var mouse := get_local_mouse_position()
	var day := not GameState.is_night_scavenge_active()
	for actor in GameState.get_all_survivors():
		if not actor is SurvivorAgent or not _seen(actor):
			continue
		var head := _project(actor)
		var feet := _camera.unproject_position(actor.global_position)
		var h := absf(feet.y - head.y)
		var half := maxf(h * 0.18, 14.0)
		_heads[actor] = head
		_bodies[actor] = Rect2(head - Vector2(half, 2), Vector2(half * 2, h + 2)).expand(feet)
		if day and not GameState.is_placement_mode and actor.survivor_id != GameState.selected_survivor_id and not actor.is_sleeping() and actor.status_label not in ["交谈", "倾听"]:
			var offset := (1.0 if head.x < size.x - 65 else -1.0) * (half + 16)
			_talk[actor] = _talk_position(head, offset, 17.0)
	_hover = _pick(mouse) if not GameState.is_placement_mode else null
	for other in _talk:
		if mouse.distance_to(_talk[other]) < 18.0:
			_hover = other
	for actor in _heads:
		actor.set_hovered(_hover == actor)
	queue_redraw()


func _draw() -> void:
	var occupied: Array[Rect2] = []
	for actor in _heads:
		var head: Vector2 = _heads[actor]
		if _frost and not actor.is_sleeping():
			_draw_breath(head, actor)
		if _talk.has(actor):
			var c: Vector2 = _talk[actor]
			var active: bool = actor == _hover
			var ink := RUST if active else Color(PAPER, 0.78)
			draw_circle(c, 13.0, Color(CHARCOAL, 0.88), true, -1, true)
			draw_arc(c, 12.2, 0.15, 5.91, 28, ink, 1.5, true)
			for i in [-1, 0, 1]:
				draw_circle(c + Vector2(5 * i, 0), 1.54, ink, true, -1, true)
			occupied.append(Rect2(c - Vector2(14, 14), Vector2(28, 28)))
			if active:
				var verb := "安慰" if actor.get_survival_state().mood < 45.0 else "交谈"
				var p := c + (Vector2(16, -14) if c.x < size.x - 78 else Vector2(-68, -14))
				draw_texture_rect(_ink, Rect2(p, Vector2(54, 28)), false, CHARCOAL)
				draw_string(_font, p + Vector2(12, 19), verb, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, PAPER)
				occupied.append(Rect2(p, Vector2(54, 28)))
	if not _events.is_empty():
		occupied.append(_draw_event(_events[0]))
	for entry in _lines.values():
		var actor: Node3D = entry.actor.get_ref()
		if _seen(actor):
			var head := _project(actor)
			if get_viewport_rect().grow(5).has_point(head):
				# Keep the text steady when the speaker nods. Camera and actor
				# movement still track exactly, and the pointer follows the head.
				var anchor := _camera.unproject_position(actor.global_position + entry.anchor) if entry.turn else head
				_draw_balloon(head, anchor, entry, occupied)


func _balloon_box(anchor: Vector2, entry: Dictionary, occupied: Array[Rect2]) -> Rect2:
	var extent: Vector2 = entry.size
	var lower := Vector2(6, 74)
	var upper := (size - extent - Vector2(6, 6)).max(lower)
	# Choose an offset once per utterance. Fading or removing another
	# balloon must never reflow a sentence the player is already reading.
	if not entry.has("offset"):
		entry.below = anchor.y < lower.y + extent.y + 25
		var origin := Vector2(-extent.x * 0.5, -extent.y - 25)
		if entry.below:
			origin = Vector2(36 if anchor.x < size.x * 0.5 else -36 - extent.x, 0)
		var least_overlap := INF
		for shift: Vector2 in [Vector2.ZERO, Vector2(-0.48, 0), Vector2(0.48, 0), Vector2(0, -1.1), Vector2(-0.48, -1.1), Vector2(0.48, -1.1)]:
			var offset := origin + extent * shift
			var candidate := Rect2((anchor + offset).clamp(lower, upper), extent)
			var overlap := 0.0
			for previous in occupied:
				overlap += candidate.grow(3).intersection(previous).get_area()
			if overlap < least_overlap:
				entry.offset = offset
				least_overlap = overlap
			if is_zero_approx(overlap):
				break
	var pos: Vector2 = anchor + entry.offset
	return Rect2(pos.clamp(lower, upper).round(), extent)


func _draw_balloon(head: Vector2, anchor: Vector2, entry: Dictionary, occupied: Array[Rect2]) -> void:
	var alpha := smoothstep(0.0, 0.16, entry.age) * smoothstep(0.0, 0.42, entry.duration - entry.age)
	var tip := head - Vector2(0.0, 4.0)
	var box := _balloon_box(anchor, entry, occupied)
	occupied.append(box)
	var paper := Color(PAPER if entry.thought else CHARCOAL, alpha)
	var ink := Color(CHARCOAL if entry.thought else PAPER, alpha)
	var base := Vector2(clampf(tip.x - 6, box.position.x + 13, box.end.x - 14), box.end.y - 4)
	if entry.below:
		base.y = box.position.y + 4
		tip.y += 12
	if entry.thought:
		for i in 3:
			draw_circle(base.lerp(tip, (i + 1.0) / 4.0), 3.9 - i, paper, true, -1.0, true)
	else:
		draw_colored_polygon(PackedVector2Array([base - Vector2(7,0), base + Vector2(8,0), tip]), paper)
	var shadow := box
	shadow.position += Vector2(1.5, 2.5)
	draw_texture_rect(_ink, shadow, false, Color(0, 0, 0, alpha * 0.65))
	draw_texture_rect(_paper if entry.thought else _ink, box, false, paper)
	for i in entry.lines.size():
		draw_string(_font, box.position + Vector2(0, 26 + 22 * i), entry.lines[i], HORIZONTAL_ALIGNMENT_CENTER, box.size.x, FONT_SIZE, ink)


func _draw_event(event: Dictionary) -> Rect2:
	var alpha := smoothstep(0.0, 0.3, event.age) * smoothstep(0.0, 0.6, 3.7 - event.age)
	var rect := Rect2(Vector2(size.x / 2 - 162, 70 - (1.0 - alpha) * 8), Vector2(324, 76))
	draw_texture_rect(_ink, rect, false, Color(CHARCOAL, alpha * 0.92))
	var inset := 0
	if event.portrait:
		inset = 52
		draw_texture_rect(event.portrait, Rect2(rect.position + Vector2(11, 9), Vector2(55, 58)), false, Color(PAPER, alpha))
	var p := rect.position + Vector2(inset, 0)
	draw_string(_font, p + Vector2(0, 32), event.title, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - inset, 21, Color(PAPER, alpha))
	draw_string(_font, p + Vector2(0, 57), event.detail, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - inset, 14, Color(RUST, alpha))
	return rect


func _draw_breath(head: Vector2, actor: SurvivorAgent) -> void:
	var phase := fmod(_time * 0.41 + actor.get_instance_id() % 29 * 0.1, 1.0)
	if phase > 0.58:
		return
	var t := phase / 0.58
	var scale_px: float = _bodies[actor].size.y / 90
	var start := head + Vector2(actor.facing_x * 6, 13) * scale_px
	for i in 7:
		var p := start + Vector2(actor.facing_x * (6 + 19 * t + i * 1.3), -t * (7 + i * 2.1)) * scale_px
		draw_circle(p, (2.2 + t * 4 + sin(i * 4)) * scale_px, Color(0.9, 0.94, 1.0, 0.065 * sin(t * PI)), true, -1, true)
