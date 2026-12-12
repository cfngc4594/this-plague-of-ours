class_name ActionChoicePopup
extends Control

## Compact dark-charcoal world-anchored contextual action menu for multi-action interactables
## (e.g. Night Doors: Open / Peek / Unlock with Lockpick / Pry with Crowbar,
##  or Locked Cabinets: Unlock with Lockpick / Pry with Crowbar / Need Tool hint).

signal action_chosen(interactable: InteractableBase, action_id: StringName)

const ACTION := preload("res://scenes/ui/components/action_button.tscn")

var _camera: Camera3D
var _target: InteractableBase = null
@onready var _panel: PanelContainer = %Panel
@onready var _vbox: VBoxContainer = %Choices
var _is_open: bool = false


func setup(p_camera: Camera3D) -> void:
	_camera = p_camera
	hide()


func open_for_interactable(inter: InteractableBase) -> void:
	if not is_instance_valid(inter):
		close_popup()
		return
	var actions: Array[Dictionary] = inter.get_context_actions()
	if actions.is_empty():
		close_popup()
		return

	_target = inter
	_is_open = true
	visible = true

	DynamicControls.clear(_vbox)

	%Title.text = inter.display_label
	for action in actions:
		var row := ACTION.instantiate()
		row.configure(action)
		row.pressed_action.connect(_on_action_pressed.bind(action))
		_vbox.add_child(row)

	_panel.reset_size()
	_reposition()


func _on_action_pressed(action: Dictionary) -> void:
	var target := _target
	close_popup()
	if not is_instance_valid(target):
		return
	if not action.get("enabled", true):
		var reason := String(action.get("disabled_reason", ""))
		if not reason.is_empty():
			GameState.emit_toast(target.get_bubble_world_pos() + Vector3(0.0, 0.35, 0.0), reason, false)
		return
	action_chosen.emit(target, action["id"])


func close_popup() -> void:
	DynamicControls.clear(_vbox)
	_is_open = false
	_target = null
	visible = false


func is_popup_open() -> bool:
	return _is_open


func get_target() -> InteractableBase:
	return _target


func _process(_delta: float) -> void:
	if not _is_open:
		return
	if not is_instance_valid(_target) or _target.is_destroyed or GameState.is_modal_open():
		close_popup()
		return
	if GameState.is_night_scavenge_active() and is_instance_valid(GameState.active_fog_manager):
		if not GameState.active_fog_manager.is_interactable_visible(_target):
			close_popup()
			return
	_reposition()


func _reposition() -> void:
	if not is_instance_valid(_camera) or not is_instance_valid(_target):
		return
	var wp: Vector3 = _target.get_bubble_world_pos()
	if _camera.is_position_behind(wp):
		_panel.visible = false
		return
	_panel.visible = true
	var sp: Vector2 = _camera.unproject_position(wp)
	var psize: Vector2 = _panel.get_combined_minimum_size()
	var vp: Vector2 = get_viewport_rect().size
	var px: float = sp.x + 28.0
	if px + psize.x > vp.x - 14.0:
		px = sp.x - psize.x - 28.0
	var py: float = clampf(sp.y - psize.y * 0.5, 14.0, maxf(vp.y - psize.y - 14.0, 14.0))
	_panel.position = Vector2(clampf(px, 14.0, maxf(vp.x - psize.x - 14.0, 14.0)), py)
