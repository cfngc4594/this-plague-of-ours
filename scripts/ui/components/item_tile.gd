@tool
class_name ItemTile
extends Control

signal clicked(id: StringName)

@export var recipe_style := false
var _id: StringName
var _selected := false
var _hovered := false
var _motion: Tween


func _ready() -> void:
	if not Engine.is_editor_hint():
		mouse_entered.connect(_set_hovered.bind(true))
		mouse_exited.connect(_set_hovered.bind(false))


func configure(id: StringName, icon: StringName, caption: String, selected: bool, available: bool) -> void:
	_id = id
	_selected = selected
	var label: Label = $Caption
	label.text = caption
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tooltip_text = caption
	if selected:
		label.add_theme_color_override("font_color", Color("ffc48d"))
	if not available:
		if not selected:
			label.add_theme_color_override("font_color", Color(0.65, 0.64, 0.61) if recipe_style else Color(0.58, 0.58, 0.55))
		$Icon.ink = Color("e9ccb1") if selected else Color(0.67, 0.66, 0.61, 0.8 if recipe_style else 0.6)
	$Icon.set_icon(icon)
	queue_redraw()


func _set_hovered(value: bool) -> void:
	_hovered = value
	if _motion:
		_motion.kill()
	$Icon.pivot_offset = $Icon.size * 0.5
	_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_property($Icon, "scale", Vector2.ONE * (1.11 if value else 1.0), 0.12)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		clicked.emit(_id)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size).grow(-3.0 if recipe_style else -2.0)
	var edge := Color(0.85, 0.80, 0.71, 0.35)
	if _selected:
		edge = Color("f1a35d")
		draw_rect(rect, Color(0.92, 0.53, 0.20, 0.155))
		draw_line(rect.position, rect.position + Vector2(rect.size.x, 0), edge, 2.5)
	elif _hovered:
		edge = Color("ece2d1")
		draw_rect(rect, Color(1.0, 0.96, 0.85, 0.10))
	else:
		draw_rect(rect, Color(0.0, 0.0, 0.0, 0.20))
	ChalkIcons.draw_corner_brackets(self, rect, edge, 7.0, 2.0 if _selected else 1.2)
