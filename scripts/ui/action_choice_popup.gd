class_name ActionChoicePopup
extends Control

## Compact dark-charcoal world-anchored contextual action menu for multi-action interactables
## (e.g. Night Doors: Open / Peek / Unlock with Lockpick / Pry with Crowbar,
##  or Locked Cabinets: Unlock with Lockpick / Pry with Crowbar / Need Tool hint).

signal action_chosen(interactable: InteractableBase, action_id: StringName)

var _camera: Camera3D
var _target: InteractableBase = null
var _panel: PanelContainer
var _vbox: VBoxContainer
var _is_open: bool = false


func setup(p_camera: Camera3D) -> void:
	_camera = p_camera
	name = "ActionChoicePopup"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.06, 0.072, 0.95)
	sb.border_color = Color(0.86, 0.85, 0.81, 0.72)
	sb.set_border_width_all(1)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 6)
	_panel.add_child(_vbox)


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

	for c in _vbox.get_children():
		c.queue_free()

	var title := Label.new()
	title.text = inter.display_label
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	_vbox.add_child(title)

	for act in actions:
		var aid: StringName = act["id"]
		var enabled: bool = bool(act.get("enabled", true))
		var reason: String = String(act.get("disabled_reason", ""))
		var row := _ActionButton.new()
		row.setup(act["icon"], String(act["label"]), enabled, bool(act.get("accent", false)))
		row.pressed_action.connect(func() -> void:
			var tgt: InteractableBase = _target
			close_popup()
			if not is_instance_valid(tgt):
				return
			if not enabled:
				if not reason.is_empty():
					GameState.emit_toast(tgt.get_bubble_world_pos() + Vector3(0.0, 0.35, 0.0), reason, false)
				return
			action_chosen.emit(tgt, aid)
		)
		_vbox.add_child(row)

	_panel.reset_size()
	_reposition()


func close_popup() -> void:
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


class _ActionButton extends Control:
	signal pressed_action()

	var _icon_id: StringName = &""
	var _enabled: bool = true
	var _accent: bool = false
	var _hovered: bool = false

	func setup(p_icon: StringName, p_label: String, p_enabled: bool, p_accent: bool) -> void:
		_icon_id = p_icon
		_enabled = p_enabled
		_accent = p_accent
		custom_minimum_size = Vector2(204.0, 32.0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if p_enabled else Control.CURSOR_ARROW
		mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

		var lbl := Label.new()
		lbl.text = p_label
		lbl.position = Vector2(34.0, 6.0)
		lbl.size = Vector2(166.0, 20.0)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.91) if p_enabled else Color(0.54, 0.54, 0.52))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lbl)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				accept_event()
				pressed_action.emit()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var bg: Color
		if not _enabled:
			bg = Color(0.08, 0.085, 0.095, 0.72)
		elif _hovered:
			bg = Color(0.22, 0.16, 0.10, 0.96)
		else:
			bg = Color(0.11, 0.115, 0.128, 0.92)
		draw_rect(r, bg, true)
		var border := ShelterConstants.COLOR_ACCENT_ORANGE if (_enabled and (_hovered or _accent)) else Color(0.55, 0.55, 0.53, 0.35)
		draw_rect(r, border, false, 1.4 if (_enabled and _hovered) else 1.0)
		var ic_col := Color(0.96, 0.95, 0.91) if _enabled else Color(0.50, 0.50, 0.49, 0.65)
		ChalkIcons.draw_icon(self, _icon_id, Vector2(17.0, size.y * 0.5), 9.5, ic_col)
