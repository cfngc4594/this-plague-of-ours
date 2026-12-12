@tool
extends Control

## Disabled actions still accept a click so the popup can explain why.
signal pressed_action()

var _icon_id: StringName = &"peek"
var _enabled := true
var _accent := false
var _hovered := false


func _ready() -> void:
	if not Engine.is_editor_hint():
		mouse_entered.connect(_set_hovered.bind(true))
		mouse_exited.connect(_set_hovered.bind(false))


func configure(action: Dictionary) -> void:
	_icon_id = action["icon"]
	_enabled = action.get("enabled", true)
	_accent = action.get("accent", false)
	$Caption.text = action["label"]
	if not _enabled:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		$Caption.add_theme_color_override("font_color", Color(0.54, 0.54, 0.52))
	queue_redraw()


func _set_hovered(value: bool) -> void:
	_hovered = value
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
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
