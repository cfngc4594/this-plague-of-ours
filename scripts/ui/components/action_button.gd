@tool
extends MarginContainer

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
		$Caption.add_theme_color_override("font_color", Color(ChalkIcons.MUTED, 0.72))
	queue_redraw()


func _set_hovered(value: bool) -> void:
	_hovered = value
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		pressed_action.emit()


func _draw() -> void:
	var highlighted := _enabled and (_hovered or _accent)
	var bg := Color("49382a") if highlighted else Color("101012")
	ChalkIcons.draw_ink_strip(self, size, Color(bg, 0.92 if _enabled else 0.45))
	if highlighted:
		ChalkIcons.draw_corner_brackets(self, Rect2(Vector2.ZERO, size).grow(-2), ChalkIcons.ACCENT)
	var ink := ChalkIcons.ACCENT if highlighted else ChalkIcons.PAPER
	ChalkIcons.draw_icon(self, _icon_id, Vector2(21, size.y * 0.5), 10.5, Color(ink, 1.0 if _enabled else 0.54))
