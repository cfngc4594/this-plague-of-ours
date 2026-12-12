class_name WorldInteractionBubble
extends "res://scripts/ui/components/projected_bubble.gd"

## World-projected circular interaction bubble modeled after This War of Mine:
## - Dark translucent circle + crisp white outer ring (brightens & scales gently on hover)
## - Pure code-drawn chalk-white vector glyphs via ChalkIcons
## - Warm orange circular progress arc sweeping clockwise during active work

signal bubble_clicked(interactable: InteractableBase, is_double_click: bool)
signal bubble_hover_changed(interactable: InteractableBase, hovered: bool, screen_pos: Vector2)

const Mark = preload("res://scripts/ui/components/interaction_mark.gd")

var interactable: InteractableBase
var talk_target_at: Callable
var _last_click_sec: float = -10.0

@onready var _mark: Mark = $Visual


func setup(p_interactable: InteractableBase, p_camera: Camera3D) -> void:
	interactable = p_interactable
	_camera = p_camera
	name = "Bubble_%s" % String(interactable.interactable_id)
	$Visual.interactable = interactable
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


func _has_point(point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return false
	# At overview zoom the invisible padding can extend over an invitation.
	# Let the camera handle that click (or drag) just as on open ground.
	return not talk_target_at.is_valid() or talk_target_at.call(get_global_transform() * point) == null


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

	if not _project(interactable.get_bubble_world_pos()):
		return
	_animate_hover(delta, _is_hovered and interactable.can_interact())
	# The mark animates on hover. Its input padding must stay put or it
	# can move a neighbouring invitation as the pointer approaches it.
	scale = Vector2.ONE * _get_viewport_scale_compensation()
	if _is_hovered and not GameState.is_modal_open():
		bubble_hover_changed.emit(interactable, true, position + pivot_offset)
	_mark.refresh(_is_hovered, _hover_anim, scale.x)
