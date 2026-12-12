@tool
extends Control

@export var radius := 16.2
@export var preview_icon: StringName = &"box"
var interactable: InteractableBase
var _is_hovered := false
var _hover_anim := 0.0
var _screen_scale := 1.0


func refresh(hovered: bool, amount: float, screen_scale: float) -> void:
	_is_hovered = hovered
	_hover_anim = amount
	_screen_scale = screen_scale
	queue_redraw()


func _draw() -> void:
	var preview := Engine.is_editor_hint()
	if not preview and not is_instance_valid(interactable):
		return

	var c: Vector2 = size * 0.5
	# Preserve the compensated pointer target on small screens while limiting
	# how much of the room the painted circle can cover at overview zoom.
	var mark_scale := minf(1.0, 1.0 / maxf(_screen_scale, 0.1)) * lerpf(0.90, 1.12, _hover_anim)
	draw_set_transform(c * (1.0 - mark_scale), 0.0, Vector2.ONE * mark_scale)
	var r: float = radius
	var usable: bool = true if preview else interactable.can_interact()
	var working: bool = false if preview else interactable.is_working()
	var progress: float = 0.0 if preview else interactable.work_progress

	# Keep the quiet markers behind the hover and work states.
	draw_circle(c + Vector2(0.0, 1.8), r + 2.8, Color(0.0, 0.0, 0.0, 0.32))

	# Dark translucent backing
	var bg_col: Color = Color(0.14, 0.145, 0.16, 0.88) if _is_hovered else Color(0.05, 0.055, 0.065, 0.72)
	if not usable:
		bg_col = Color(0.08, 0.085, 0.095, 0.48)
	draw_circle(c, r, bg_col)

	# Outer crisp white ring (or pulsing burnt-orange accent when visitor knocks / water ready!)
	var urgent: bool = false if preview else interactable.has_urgent_alert()
	var ring_col := Color(0.84, 0.82, 0.78, 0.69)
	if not usable:
		ring_col = Color(0.55, 0.55, 0.55, 0.45)
	elif urgent:
		ring_col = ShelterConstants.COLOR_ACCENT_ORANGE
	elif _is_hovered:
		ring_col = Color(1.0, 0.98, 0.92, 1.0)
	var ring_w := 2.0 if (urgent or _is_hovered) else 1.3
	draw_arc(c, r, -2.6, 3.40, 40, ring_col, ring_w, true)
	draw_arc(c, r + 1.6, -3.35, -1.9, 15, Color(ring_col, 0.52), 1.0, true)
	if urgent and not working and usable:
		var t := fmod(float(Time.get_ticks_msec()) * 0.00065, 1.0)
		draw_arc(c, r + 1.0 + 6.0 * t, 0.0, TAU, 40, Color(ring_col, 0.75 * (1.0 - t)), 1.8, true)

	# Warm orange circular progress ring when actively working (ref_02 style)
	var passive_p: float = -1.0 if preview else interactable.get_passive_progress()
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
	ChalkIcons.draw_icon(self, preview_icon if preview else interactable.get_icon_variant(), c, 11.4, icon_col)
