class_name WorldToastLayer
extends Control

## Short system messages stay in the margin. ActorOverlay owns speech.
## Action hints and movement feedback remain projected into the scene.

var _camera: Camera3D
var _font: Font
var _toasts: Array[Dictionary] = []
var _ripples: Array[Dictionary] = []

var _hover_active: bool = false
var _hover_text: String = ""
var _hover_screen_pos := Vector2.ZERO


func setup(p_camera: Camera3D, p_font: Font = null) -> void:
	_camera = p_camera
	_font = p_font if p_font != null else ChalkIcons.get_ui_font()
	GameState.world_toast_requested.connect(_on_toast_requested)
	GameState.floor_click_feedback.connect(_on_floor_click_feedback)


func clear_feedback() -> void:
	_toasts.clear()
	_ripples.clear()
	set_hover_tooltip(false, "", Vector2.ZERO)


func set_hover_tooltip(active: bool, text: String, screen_pos: Vector2) -> void:
	_hover_active = active
	_hover_text = text
	_hover_screen_pos = screen_pos
	queue_redraw()


func _on_toast_requested(world_pos: Vector3, text: String, accent: bool) -> void:
	if _toasts.size() >= 3:
		_toasts.pop_front()
	_toasts.append({
		"world_pos": world_pos,
		"text": text,
		"accent": accent,
		"age": 0.0,
		"lifetime": clampf(2.0 + text.length() * 0.09, 2.6, 6.5),
	})


func _on_floor_click_feedback(world_pos: Vector3, is_run: bool) -> void:
	_ripples.append({
		"world_pos": world_pos,
		"is_run": is_run,
		"age": 0.0,
		"lifetime": 0.55,
	})


func _process(delta: float) -> void:
	var needs_redraw: bool = _hover_active

	for i in range(_toasts.size() - 1, -1, -1):
		_toasts[i]["age"] += delta
		if _toasts[i]["age"] >= _toasts[i]["lifetime"]:
			_toasts.remove_at(i)
		needs_redraw = true

	for i in range(_ripples.size() - 1, -1, -1):
		_ripples[i]["age"] += delta
		if _ripples[i]["age"] >= _ripples[i]["lifetime"]:
			_ripples.remove_at(i)
		needs_redraw = true

	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_camera):
		return
	var font: Font = _font if _font != null else ChalkIcons.get_ui_font()

	# 1. Floor click Walk / Run feedback ripples
	for rp in _ripples:
		var wp: Vector3 = rp["world_pos"]
		if _camera.is_position_behind(wp):
			continue
		var sp: Vector2 = _camera.unproject_position(wp)
		var t: float = clampf(rp["age"] / rp["lifetime"], 0.0, 1.0)
		var alpha: float = (1.0 - t) * 0.85
		var is_run: bool = rp["is_run"]
		var col: Color = ChalkIcons.ACCENT if is_run else ShelterConstants.COLOR_RING_WHITE
		col.a = alpha

		var r1: float = lerpf(5.0, 22.0, t)
		draw_arc(sp, r1, 0.0, TAU, 28, col, 2.0, true)
		if is_run:
			var r2: float = lerpf(2.0, 32.0, t)
			var col2 := Color(col.r, col.g, col.b, alpha * 0.65)
			draw_arc(sp, r2, 0.0, TAU, 28, col2, 1.6, true)

	var caption_size := get_theme_font_size(&"font_size", &"Caption")
	var above_cards := size.x < 1060
	var bottom := size.y - (174.0 if above_cards else 18.0)
	for idx in range(_toasts.size() - 1, -1, -1):
		var toast: Dictionary = _toasts[idx]
		var age: float = toast["age"]
		var life: float = toast["lifetime"]
		var alpha: float = 1.0
		if age < 0.14:
			alpha = age / 0.14
		elif age > life - 0.55:
			alpha = clampf((life - age) / 0.55, 0.0, 1.0)

		var body: String = toast.text
		var width := minf(475, size.x - 68 if above_cards else size.x * 0.41)
		var extent := font.get_multiline_string_size(body, HORIZONTAL_ALIGNMENT_LEFT, width, caption_size) + Vector2(36, 12)
		bottom -= extent.y
		var rect := Rect2(Vector2(16 * alpha, bottom), extent)
		var tint := ChalkIcons.ACCENT if toast.accent else Color("aea895")
		draw_texture_rect(ChalkIcons.paper_texture(Vector2(272, 52), ChalkIcons.Stock.INK), rect, false, Color(0.08, 0.08, 0.08, 0.93 * alpha))
		draw_line(rect.position + Vector2(6, 6), rect.position + Vector2(6, extent.y - 6), Color(tint, alpha), 2)
		var start := rect.position + Vector2(16, 6 + font.get_ascent(caption_size))
		draw_multiline_string(font, start, body, HORIZONTAL_ALIGNMENT_LEFT, width, caption_size, -1, Color(ChalkIcons.PAPER, alpha))
		bottom -= 3

	# 3. Hover action tooltip right above hovered interaction bubble
	if _hover_active and not _hover_text.is_empty():
		_draw_dark_pill(font, _hover_screen_pos + Vector2(0.0, -34.0), _hover_text, 0.96, false, caption_size)


func _draw_dark_pill(font: Font, anchor_center: Vector2, text: String, alpha: float, accent: bool, font_size: int) -> void:
	var width := size.x - 44
	var text_size := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size)
	var pad := Vector2(12.0, 6.0)
	var box_size := Vector2(text_size.x + pad.x * 2.0, text_size.y + pad.y * 2.0)
	var box_pos := Vector2(anchor_center.x - box_size.x * 0.5, anchor_center.y - box_size.y)

	# Clamp inside viewport horizontally
	var vp_w: float = get_viewport_rect().size.x
	box_pos.x = clampf(box_pos.x, 10.0, maxf(vp_w - box_size.x - 10.0, 10.0))
	box_pos.y = maxf(box_pos.y, 10.0)

	var bg := Color(0.06, 0.065, 0.075, 0.88 * alpha)
	var border := ChalkIcons.ACCENT if accent else Color(0.72, 0.72, 0.70, 0.42)
	border.a *= alpha

	var rect := Rect2(box_pos, box_size)
	draw_texture_rect(ChalkIcons.paper_texture(Vector2(272, 52), ChalkIcons.Stock.INK), rect.grow(3), false, bg)
	draw_line(rect.position, rect.position + Vector2(0, rect.size.y), border, 2.2)

	var text_col := Color(ChalkIcons.PAPER, alpha)
	var baseline := Vector2(box_pos.x + pad.x, box_pos.y + pad.y + font.get_ascent(font_size) - 1.0)
	draw_multiline_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, -1, text_col)
