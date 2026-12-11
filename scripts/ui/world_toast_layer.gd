class_name WorldToastLayer
extends Control

## Renders world-projected dark-background speech/toast bubbles (ref_02 style),
## hover action tooltips, and subtle Walk/Run floor click destination ripples.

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
	name = "WorldToastLayer"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	GameState.world_toast_requested.connect(_on_toast_requested)
	GameState.floor_click_feedback.connect(_on_floor_click_feedback)


func set_hover_tooltip(active: bool, text: String, screen_pos: Vector2) -> void:
	_hover_active = active
	_hover_text = text
	_hover_screen_pos = screen_pos
	queue_redraw()


func _on_toast_requested(world_pos: Vector3, text: String, accent: bool) -> void:
	_toasts.append({
		"world_pos": world_pos,
		"text": text,
		"accent": accent,
		"age": 0.0,
		"lifetime": 2.6,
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
		var col: Color = ShelterConstants.COLOR_ACCENT_ORANGE if is_run else ShelterConstants.COLOR_RING_WHITE
		col.a = alpha

		var r1: float = lerpf(5.0, 22.0, t)
		draw_arc(sp, r1, 0.0, TAU, 28, col, 2.0, true)
		if is_run:
			var r2: float = lerpf(2.0, 32.0, t)
			var col2 := Color(col.r, col.g, col.b, alpha * 0.65)
			draw_arc(sp, r2, 0.0, TAU, 28, col2, 1.6, true)

	# 2. World-projected dark-background toast/bark bubbles (ref_02 speech box aesthetic!)
	for toast in _toasts:
		var wp: Vector3 = toast["world_pos"]
		if _camera.is_position_behind(wp):
			continue
		var age: float = toast["age"]
		var life: float = toast["lifetime"]
		var alpha: float = 1.0
		if age < 0.14:
			alpha = age / 0.14
		elif age > life - 0.55:
			alpha = clampf((life - age) / 0.55, 0.0, 1.0)

		var sp: Vector2 = _camera.unproject_position(wp) - Vector2(0.0, age * 14.0)
		_draw_dark_pill(font, sp, toast["text"], alpha, toast["accent"], 13)

	# 3. Hover action tooltip right above hovered interaction bubble
	if _hover_active and not _hover_text.is_empty():
		_draw_dark_pill(font, _hover_screen_pos + Vector2(0.0, -34.0), _hover_text, 0.96, false, 12)


func _draw_dark_pill(font: Font, anchor_center: Vector2, text: String, alpha: float, accent: bool, font_size: int) -> void:
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pad := Vector2(12.0, 6.0)
	var box_size := Vector2(text_size.x + pad.x * 2.0, text_size.y + pad.y * 2.0)
	var box_pos := Vector2(anchor_center.x - box_size.x * 0.5, anchor_center.y - box_size.y)

	# Clamp inside viewport horizontally
	var vp_w: float = get_viewport_rect().size.x
	box_pos.x = clampf(box_pos.x, 10.0, maxf(vp_w - box_size.x - 10.0, 10.0))
	box_pos.y = maxf(box_pos.y, 10.0)

	var bg := Color(0.06, 0.065, 0.075, 0.88 * alpha)
	var border := ShelterConstants.COLOR_ACCENT_ORANGE if accent else Color(0.72, 0.72, 0.70, 0.42)
	border.a *= alpha

	var rect := Rect2(box_pos, box_size)
	draw_rect(rect, bg, true)
	draw_rect(rect, border, false, 1.2)

	var text_col := Color(0.95, 0.94, 0.91, alpha)
	var baseline := Vector2(box_pos.x + pad.x, box_pos.y + pad.y + font.get_ascent(font_size) - 1.0)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)
