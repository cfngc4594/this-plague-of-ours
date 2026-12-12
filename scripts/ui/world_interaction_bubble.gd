class_name WorldInteractionBubble
extends Control

## World-projected circular interaction bubble modeled after This War of Mine:
## - Dark translucent circle + crisp white outer ring (brightens & scales gently on hover)
## - Pure code-drawn chalk-white vector glyphs via ChalkIcons
## - Warm orange circular progress arc sweeping clockwise during active work

signal bubble_clicked(interactable: InteractableBase, is_double_click: bool)
signal bubble_hover_changed(interactable: InteractableBase, hovered: bool, screen_pos: Vector2)

const BASE_SIZE: float = 46.0
const CIRCLE_RADIUS: float = 16.2

var interactable: InteractableBase
var _camera: Camera3D
var _is_hovered: bool = false
var _hover_anim: float = 0.0
var _last_click_sec: float = -10.0


func setup(p_interactable: InteractableBase, p_camera: Camera3D) -> void:
	interactable = p_interactable
	_camera = p_camera
	name = "Bubble_%s" % String(interactable.interactable_id)
	custom_minimum_size = Vector2(BASE_SIZE, BASE_SIZE)
	size = Vector2(BASE_SIZE, BASE_SIZE)
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _on_mouse_entered() -> void:
	_is_hovered = true
	if is_instance_valid(interactable):
		bubble_hover_changed.emit(interactable, true, position + size * 0.5)


func _on_mouse_exited() -> void:
	_is_hovered = false
	if is_instance_valid(interactable):
		bubble_hover_changed.emit(interactable, false, position + size * 0.5)


func _gui_input(event: InputEvent) -> void:
	if GameState.is_modal_open() or GameState.is_placement_mode:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			accept_event()
			if not is_instance_valid(interactable):
				return
			var now_sec: float = float(Time.get_ticks_msec()) * 0.001
			var is_double: bool = (now_sec - _last_click_sec) <= ShelterConstants.DOUBLE_CLICK_MAX_DELAY
			_last_click_sec = now_sec
			bubble_clicked.emit(interactable, is_double)


func _process(delta: float) -> void:
	if not is_instance_valid(interactable) or interactable.is_destroyed or not interactable.should_show_bubble():
		if _is_hovered and is_instance_valid(interactable):
			_is_hovered = false
			bubble_hover_changed.emit(interactable, false, position + size * 0.5)
		visible = false
		return
	if not is_instance_valid(_camera) or GameState.is_placement_mode:
		visible = false
		return
	if GameState.is_night_scavenge_active() and is_instance_valid(GameState.active_fog_manager):
		if not GameState.active_fog_manager.is_interactable_visible(interactable):
			if _is_hovered:
				_is_hovered = false
				bubble_hover_changed.emit(interactable, false, position + size * 0.5)
			visible = false
			return

	var world_pos: Vector3 = interactable.get_bubble_world_pos()
	if _camera.is_position_behind(world_pos):
		visible = false
		return

	visible = true
	var screen_pos: Vector2 = _camera.unproject_position(world_pos)
	position = screen_pos - size * 0.5

	var target_hover: float = 1.0 if (_is_hovered and interactable.can_interact() and not GameState.is_modal_open()) else 0.0
	_hover_anim = lerpf(_hover_anim, target_hover, clampf(delta * 14.0, 0.0, 1.0))
	var s: float = lerpf(1.0, 1.13, _hover_anim) * _get_viewport_scale_compensation()
	scale = Vector2(s, s)

	if _is_hovered and not GameState.is_modal_open():
		bubble_hover_changed.emit(interactable, true, screen_pos)

	queue_redraw()


func _get_viewport_scale_compensation() -> float:
	var vp: Viewport = get_viewport()
	if vp == null:
		return 1.0
	var vp_w: float = maxf(vp.get_visible_rect().size.x, 1.0)
	var win_w: float = float(DisplayServer.window_get_size().x) / maxf(DisplayServer.screen_get_scale(), 1.0)
	var px_per_unit: float = win_w / vp_w
	return clampf(1.0 / maxf(px_per_unit, 0.35), 1.0, 2.2)


func _draw() -> void:
	if not is_instance_valid(interactable):
		return

	var c: Vector2 = size * 0.5
	# Preserve the compensated pointer target on small screens while limiting
	# how much of the room the painted circle can cover at overview zoom.
	var mark_scale := minf(1.0, 1.0 / maxf(scale.x, 0.1)) * lerpf(0.90, 1.12, _hover_anim)
	draw_set_transform(c * (1.0 - mark_scale), 0.0, Vector2.ONE * mark_scale)
	var r: float = CIRCLE_RADIUS
	var usable: bool = interactable.can_interact()
	var working: bool = interactable.is_working()
	var progress: float = interactable.work_progress

	# Soft drop shadow + subtle outer photographic ring (ref_01 / ref_02 sleek bubble feel)
	draw_circle(c + Vector2(0.0, 1.8), r + 2.8, Color(0.0, 0.0, 0.0, 0.34))

	# Dark translucent backing
	var bg_col: Color = Color(0.14, 0.145, 0.16, 0.88) if _is_hovered else Color(0.05, 0.055, 0.065, 0.72)
	if not usable:
		bg_col = Color(0.08, 0.085, 0.095, 0.48)
	draw_circle(c, r, bg_col)

	# Outer crisp white ring (or pulsing burnt-orange accent when visitor knocks / water ready!)
	var urgent: bool = interactable.has_urgent_alert()
	var ring_col := Color(0.84, 0.82, 0.78, 0.69)
	if not usable:
		ring_col = Color(0.55, 0.55, 0.55, 0.45)
	elif urgent:
		ring_col = ShelterConstants.COLOR_ACCENT_ORANGE
	elif _is_hovered:
		ring_col = Color(1.0, 0.98, 0.92, 1.0)
	var ring_w: float = 2.2 if (urgent or _is_hovered) else 1.3
	draw_arc(c, r, 0.0, TAU, 40, ring_col, ring_w, true)
	draw_arc(c, r + 2.4, 0.0, TAU, 40, Color(ring_col.r, ring_col.g, ring_col.b, 0.22), 0.9, true)

	# Warm orange circular progress ring when actively working (ref_02 style)
	var passive_p: float = interactable.get_passive_progress()
	if working and progress > 0.001:
		var start_ang: float = -PI * 0.5
		var end_ang: float = start_ang + TAU * clampf(progress, 0.0, 1.0)
		draw_arc(c, r + 3.4, 0.0, TAU, 44, Color(0.05, 0.05, 0.06, 0.72), 4.2, true)
		draw_arc(c, r + 3.4, start_ang, end_ang, 44, ShelterConstants.COLOR_ACCENT_ORANGE, 3.4, true)
	elif passive_p >= 0.0:
		var start_ang: float = -PI * 0.5
		var end_ang: float = start_ang + TAU * clampf(passive_p, 0.0, 1.0)
		var p_col: Color = ShelterConstants.COLOR_COLD_BLUE if interactable.interactable_type == &"rainwater_collector" else ShelterConstants.COLOR_ACCENT_ORANGE
		draw_arc(c, r + 3.2, 0.0, TAU, 40, Color(0.05, 0.05, 0.06, 0.65), 3.6, true)
		draw_arc(c, r + 3.2, start_ang, end_ang, 40, p_col, 2.9, true)

	# Code-drawn crisp white vector icon
	var icon_col: Color = Color(0.95, 0.94, 0.91, 1.0) if usable else Color(0.62, 0.62, 0.62, 0.55)
	ChalkIcons.draw_icon(self, interactable.get_icon_variant(), c, 10.4, icon_col)
