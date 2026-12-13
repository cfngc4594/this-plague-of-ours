extends Control

## This layer never grabs mouse input. Camera releases still handle a drag
## across a portrait, an actor, or a speech balloon as one continuous pan.
signal talk_requested(actor: SurvivorAgent, other: SurvivorAgent)

const PAPER := ChalkIcons.PAPER
const CHARCOAL := Color("181919")
const RUST := ChalkIcons.ACCENT
const TALK_RADIUS := 18.0
const STANDING := Vector3.UP * 1.78
const Life = preload("res://scripts/life/shelter_life.gd")
var _camera: Camera3D
var _alert: Control
var _font: Font
var _font_size: int
var _caption_size: int
var _line_height: int
var _lines: Dictionary = {}
var _events: Array[Dictionary] = []
var _heads: Dictionary = {}
var _bodies: Dictionary = {}
var _talk: Dictionary = {}
var _talk_sides: Dictionary = {}
var _buttons: Control
var _hover: SurvivorAgent
var _time := 0.0
var _frost := false
var _ink: Texture2D
@onready var _end_day: Control = $"../../DayHUD/EndDay"
@onready var _night_equipment: Control = $"../../NightHUD/Equipment"


func setup(camera: Camera3D, alert: Control = null) -> void:
	_camera = camera
	_alert = alert
	if alert:
		alert.visibility_changed.connect(_reset_balloon_offsets)
	_buttons = get_node("../../WorldBubbles")
	resized.connect(_reset_balloon_offsets)
	_font = ChalkIcons.get_ui_font()
	_font_size = get_theme_font_size(&"font_size", &"Body")
	_caption_size = get_theme_font_size(&"font_size", &"Caption")
	_line_height = _font_size + 6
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
	_talk_sides.clear()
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
		width = maxf(width, _font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x)
	var anchor := _anchor_offset(actor)
	if actor is SurvivorAgent and anchor == STANDING:
		# Aim at the resting head, slightly forward of the spine. Don't
		# change the pointer if the speaker turns or bends mid-sentence.
		anchor.x += actor.facing_x * 0.08
	_lines[actor.get_instance_id()] = {
		"actor": weakref(actor), "lines": lines, "thought": kind == &"thought",
		"size": Vector2(width + 24, lines.size() * _line_height + 12),
		"turn": turn, "anchor": anchor, "box": Rect2(),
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


func _anchor_offset(actor: Node3D) -> Vector3:
	# A nod or cough can move the head by a whole button width. Use the
	# walk-plane root for upright poses, even if a line starts mid-cough.
	# Sitting, leaning at a window and working can shift the entire rig.
	if actor is SurvivorAgent:
		if actor.state == SurvivorAgent.State.IDLE and actor.status_label not in [
				Life.LABELS.read, Life.LABELS.warm, Life.LABELS.window]:
			return STANDING
		if actor.state == SurvivorAgent.State.MOVING and actor.current_edge_type == NavGraph.EdgeType.WALK:
			return STANDING
	return _head_world(actor) - actor.global_position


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


func talk_target_at(pos: Vector2) -> SurvivorAgent:
	for other in _talk:
		if is_instance_valid(other) and pos.distance_to(_talk[other]) <= TALK_RADIUS:
			return other
	return null


func handle_click(pos: Vector2) -> bool:
	if GameState.is_night_scavenge_active() or GameState.is_placement_mode or GameState.is_modal_open():
		return false
	var selected := GameState.get_selected_survivor() as SurvivorAgent
	var other := talk_target_at(pos)
	if other and selected and selected != other:
		talk_requested.emit(selected, other)
		return true
	var hit := _pick(pos)
	if not hit:
		return false
	GameState.select_survivor(hit.survivor_id)
	return true


func _shoulder_point(origin: Vector2, blocked: Array[Rect2]) -> Vector2:
	# Start lifting just before a nearby control enters the hit area. Use
	# the same shoulder all the way past it, including at overview zoom.
	var top := origin.y
	for obstacle in blocked:
		if origin.y <= obstacle.position.y or origin.y >= obstacle.end.y:
			continue
		var dx := absf(origin.x - obstacle.get_center().x) - obstacle.size.x * 0.5
		var weight := smoothstep(0.0, 36.0, dx)
		top = minf(top, lerpf(obstacle.position.y, origin.y, weight))
	return Vector2(origin.x, top)


func _place_talk(actor: SurvivorAgent, anchor: Vector2, height: float, blocked: Array[Rect2]) -> void:
	# Allow room for the face and raised hand at full extension.
	var dx := maxf(32, height * 0.22 + 16)
	var origin := anchor + Vector2.DOWN * maxf(10, height * 0.13)
	var screen := get_viewport_rect().grow(-TALK_RADIUS)
	var side: float = _talk_sides.get(actor, -signf(actor.facing_x))
	var point := _shoulder_point(origin + Vector2(side * dx, 0), blocked)
	if not _talk_sides.has(actor) or not screen.has_point(point):
		var other := _shoulder_point(origin - Vector2(side * dx, 0), blocked)
		if screen.has_point(other) and (not screen.has_point(point) or other.y > point.y + 4):
			point = other
			side = -side
	if screen.has_point(point):
		_talk_sides[actor] = side
		_talk[actor] = point
		blocked.append(Rect2(point, Vector2.ZERO).grow(TALK_RADIUS * 2))


func _reset_balloon_offsets() -> void:
	for entry in _lines.values():
		entry.erase("offset")


func _ribbon_bounds() -> Rect2:
	# On short displays the action ribbons extend across two columns.
	var last := _night_equipment if GameState.is_night_scavenge_active() else _end_day
	return Rect2(Vector2.ZERO, last.get_global_rect().end)


func _layout_lines() -> void:
	if _lines.is_empty():
		return
	var occupied: Array[Rect2] = [_ribbon_bounds()]
	if is_instance_valid(_alert) and _alert.is_visible_in_tree():
		occupied.append(_alert.get_global_rect())
	for point: Vector2 in _talk.values():
		occupied.append(Rect2(point, Vector2.ZERO).grow(12))
	if not _events.is_empty():
		occupied.append(_event_bounds())
	for entry in _lines.values():
		var actor: Node3D = entry.actor.get_ref()
		var anchor := _camera.unproject_position(actor.global_position + entry.anchor)
		entry.box = Rect2()
		if get_viewport_rect().grow(5).has_point(anchor):
			if not entry.has("offset") and _talk.has(actor):
				entry.gap = maxf(14, anchor.y - _talk[actor].y + 16)
			entry.box = _balloon_box(anchor, entry, occupied)
			entry.tip = anchor
			occupied.append(entry.box)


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
	var blocked: Array[Rect2] = []
	if day:
		for button: Control in _buttons.get_children():
			if button.visible:
				# The visible mark stays small even when the touch padding
				# grows. Only this extra padding may yield to a talk target.
				var hit := button.get_global_rect()
				var radius := maxf(hit.size.x * 0.5 + 1, button.size.x * 0.5 + TALK_RADIUS)
				blocked.append(Rect2(hit.get_center(), Vector2.ZERO).grow(radius))
	for actor in GameState.get_all_survivors():
		if not actor is SurvivorAgent or not _seen(actor):
			continue
		var head := _project(actor)
		var feet := _camera.unproject_position(actor.global_position)
		var h := absf(feet.y - head.y)
		var half := maxf(h * 0.18, 14.0)
		_heads[actor] = head
		_bodies[actor] = Rect2(head - Vector2(half, 2), Vector2(half * 2, h + 2)).expand(feet)
		if not day or GameState.is_placement_mode or actor.survivor_id == GameState.selected_survivor_id:
			continue
		if actor.is_sleeping() or actor.status_label in [Life.LABELS.talk, Life.LABELS.listen]:
			continue
		var anchor := _camera.unproject_position(actor.global_position + _anchor_offset(actor))
		_place_talk(actor, anchor, absf(feet.y - anchor.y), blocked)
	for actor in _talk_sides.keys():
		if not _talk.has(actor):
			_talk_sides.erase(actor)
	_layout_lines()
	_hover = talk_target_at(mouse)
	if not _hover and not GameState.is_placement_mode:
		_hover = _pick(mouse)
	for actor in _heads:
		actor.set_hovered(_hover == actor)
	queue_redraw()


func _draw() -> void:
	for actor in _heads:
		if _frost and not actor.is_sleeping():
			_draw_breath(_heads[actor], actor)
	for actor in _talk:
		var c: Vector2 = _talk[actor]
		var active: bool = actor == _hover
		var ink := RUST if active else Color(PAPER, 0.78)
		draw_circle(c, 11.5, Color(CHARCOAL, 0.8), true, -1, true)
		draw_arc(c, 11.0, 0.15, 5.91, 28, ink, 1.2, true)
		for i in [-1, 0, 1]:
			draw_circle(c + Vector2(4.2 * i, 0), 1.4, ink, true, -1, true)
		if active:
			var verb := "安慰" if actor.get_survival_state().mood < 45.0 else "交谈"
			var left: bool = _talk_sides[actor] < 0
			var p := c + (Vector2(-68, -14) if left else Vector2(14, -14))
			if p.x < 4 or p.x + 54 > size.x - 4:
				p = Vector2(clampf(c.x - 27, 4, size.x - 58), c.y + 14)
			draw_texture_rect(_ink, Rect2(p, Vector2(54, 28)), false, CHARCOAL)
			draw_string(_font, p + Vector2(12, 19), verb, HORIZONTAL_ALIGNMENT_LEFT, -1, _caption_size, PAPER)
	if not _events.is_empty():
		_draw_event(_events[0])
	for entry in _lines.values():
		if entry.box.has_area():
			_draw_balloon(entry)


func _balloon_box(anchor: Vector2, entry: Dictionary, occupied: Array[Rect2]) -> Rect2:
	var extent: Vector2 = entry.size
	# The clock and the menu only occupy the corners. A speaker near the
	# top of the centre room can still have a caption directly above them.
	if not entry.has("offset"):
		var center_clear := anchor.x - extent.x * 0.5 > 450 and anchor.x + extent.x * 0.5 < size.x - 120
		entry.top = 8 if center_clear else 74
	var lower := Vector2(6, entry.top)
	var upper := (size - extent - Vector2(6, 6)).max(lower)
	# Choose an offset once per utterance. Fading or removing another
	# balloon must never reflow a sentence the player is already reading.
	if not entry.has("offset"):
		var gap: float = entry.get("gap", 14.0)
		entry.below = anchor.y < lower.y + extent.y + gap
		var origin := Vector2(-extent.x * 0.5, -extent.y - gap)
		if entry.below:
			origin = Vector2(36 if anchor.x < size.x * 0.5 else -36 - extent.x, 0)
		var least_overlap := INF
		for shift: Vector2 in [Vector2.ZERO, Vector2(0, -1.1), Vector2(-0.48, 0), Vector2(0.48, 0),
				Vector2(-0.48, -1.1), Vector2(0.48, -1.1), Vector2(0.72, 0.18)]:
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


func _draw_balloon(entry: Dictionary) -> void:
	var alpha := smoothstep(0.0, 0.16, entry.age) * smoothstep(0.0, 0.42, entry.duration - entry.age)
	var box: Rect2 = entry.box
	var paper := Color(CHARCOAL, alpha * (0.83 if entry.thought else 0.91))
	var ink := Color(Color("e0ddd2") if entry.thought else PAPER, alpha)
	draw_texture_rect(_ink, box, false, paper)
	# An aside has no tail. Bound the spoken cue even if another caption
	# or a screen edge pushes the text away from its speaker.
	if not entry.thought:
		var tip: Vector2 = entry.tip
		var base := Vector2(clampf(tip.x, box.position.x + 14, box.end.x - 14), box.end.y - 2)
		if entry.below:
			base.y = box.position.y + 2
		tip = base.move_toward(tip, 11)
		draw_colored_polygon(PackedVector2Array([base - Vector2(7, 0), base + Vector2(6, 0), tip]), paper)
	for i in entry.lines.size():
		draw_string(_font, box.position + Vector2(0, _line_height * (i + 1)), entry.lines[i], HORIZONTAL_ALIGNMENT_CENTER, box.size.x, _font_size, ink)


func _event_bounds() -> Rect2:
	var left := maxf(size.x * 0.5 - 162, _ribbon_bounds().end.x + 14)
	return Rect2(left, 62, 324, 84)


func _draw_event(event: Dictionary) -> void:
	var alpha := smoothstep(0.0, 0.3, event.age) * smoothstep(0.0, 0.6, 3.7 - event.age)
	var rect := _event_bounds()
	rect.position.y += alpha * 8
	rect.size.y -= 8
	draw_texture_rect(_ink, rect, false, Color(CHARCOAL, alpha * 0.92))
	var inset := 0
	if event.portrait:
		inset = 52
		draw_texture_rect(event.portrait, Rect2(rect.position + Vector2(11, 9), Vector2(55, 58)), false, Color(PAPER, alpha))
	var p := rect.position + Vector2(inset, 0)
	# Custom drawing needs the actual bundled font, not the Label variation.
	var title_font := get_theme_font(&"font", &"Headline")
	var title_size := get_theme_font_size(&"font_size", &"SectionTitle")
	draw_string(title_font, p + Vector2(0, 32), event.title, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - inset, title_size, Color(PAPER, alpha))
	draw_string(_font, p + Vector2(0, 57), event.detail, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - inset, _caption_size, Color(RUST, alpha))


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
