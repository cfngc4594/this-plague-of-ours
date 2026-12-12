@tool
class_name ItemTile
extends Control

signal clicked(id: StringName)

@export var recipe_style := false
var _id: StringName
var _selected := false
var _hovered := false


func _ready() -> void:
	if not Engine.is_editor_hint():
		mouse_entered.connect(_set_hovered.bind(true))
		mouse_exited.connect(_set_hovered.bind(false))


func configure(id: StringName, icon: StringName, caption: String, selected: bool, available: bool) -> void:
	_id = id
	_selected = selected
	var label: Label = $Caption
	label.text = caption
	# The original tiles centered text in a box measured at the theme's base
	# size, then drew a smaller caption. Measure with the inherited font.
	label.size.x = maxf(label.size.x, label.get_theme_font("font").get_string_size(caption).x)
	if not available:
		label.add_theme_color_override("font_color", Color(0.54, 0.54, 0.52) if recipe_style else Color(0.48, 0.48, 0.47))
		$Icon.ink = Color(0.52, 0.52, 0.50, 0.65) if recipe_style else Color(0.45, 0.45, 0.44, 0.55)
	$Icon.set_icon(icon)
	queue_redraw()


func _set_hovered(value: bool) -> void:
	_hovered = value
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		clicked.emit(_id)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size).grow(-3.0 if recipe_style else -2.0)
	var color := Color(0.55, 0.55, 0.54, 0.45)
	if _selected:
		color = ShelterConstants.COLOR_ACCENT_ORANGE
	elif _hovered:
		color = Color(0.88, 0.87, 0.84, 0.85)
	if recipe_style:
		ChalkIcons.draw_corner_brackets(self, rect, color, 10.0, 2.2 if _selected else 1.5)
	else:
		ChalkIcons.draw_corner_brackets(self, rect, color, 9.0, 2.0 if _selected else 1.4)
