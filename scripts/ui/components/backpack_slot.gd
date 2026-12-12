@tool
class_name BackpackSlot
extends Control

## Empty slots ignore input. Packed and in-world slots share the same click
## contract, with separate original measurements and chalk stroke weights.
signal clicked(index: int)

@export var compact := false
var _index := -1
var _item: StringName
var _selected := false
var _hovered := false


func configure(index: int, slot: Dictionary, selected_item: StringName = &"") -> void:
	_index = index
	_item = slot["item_id"]
	_selected = selected_item == _item
	mouse_filter = MOUSE_FILTER_STOP
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	var count: int = slot["count"]
	var limit := ItemDatabase.get_max_stack(_item)
	var quantity := "%d/%d" % [count, limit]
	$Empty.hide()
	$ItemName.show()
	$ItemName.text = ItemDatabase.get_item_name(_item)
	if compact:
		$ItemName.text += " " + quantity
	else:
		$Count.show()
		$Count.text = quantity
		if count >= limit:
			$Count.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	queue_redraw()


func _set_hovered(value: bool) -> void:
	_hovered = value
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _index >= 0 and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		clicked.emit(_index)


func _draw() -> void:
	var r := Rect2(Vector2(2, 2), size - Vector2(4, 4))
	if _index < 0:
		draw_rect(r, Color(0.05, 0.055, 0.065, 0.42 if compact else 0.45), true)
		var stroke := Color(0.45, 0.45, 0.44, 0.35) if compact else Color(0.42, 0.42, 0.41, 0.35)
		ChalkIcons.draw_corner_brackets(self, r, stroke, 6.5 if compact else 7.0, 1.0)
	elif compact:
		draw_rect(r, Color(0.16, 0.14, 0.12, 0.92) if _hovered else Color(0.09, 0.095, 0.105, 0.82), true)
		var stroke := ShelterConstants.COLOR_ACCENT_ORANGE if _hovered else Color(0.75, 0.74, 0.70, 0.60)
		ChalkIcons.draw_corner_brackets(self, r, stroke, 8.0, 1.5)
		ChalkIcons.draw_icon(self, _item, Vector2(size.x * 0.5, 24.0), 12.0, Color(0.96, 0.95, 0.91))
	else:
		draw_rect(r, Color(0.14, 0.145, 0.16, 0.90) if _hovered else Color(0.09, 0.095, 0.105, 0.80), true)
		var active := _hovered or _selected
		var stroke := ShelterConstants.COLOR_ACCENT_ORANGE if active else Color(0.72, 0.71, 0.68, 0.62)
		ChalkIcons.draw_corner_brackets(self, r, stroke, 9.0, 1.8 if active else 1.3)
		ChalkIcons.draw_icon(self, _item, Vector2(size.x * 0.5, 24.0), 13.0, Color(0.96, 0.95, 0.92))
