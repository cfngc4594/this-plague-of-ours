@tool
class_name BackpackSlot
extends Control

## Empty slots ignore input. Packed and in-world slots share a grid and click target.
signal clicked(index: int)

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
	$Empty.hide()
	$ItemName.show()
	$ItemName.text = ItemDatabase.get_item_name(_item)
	$Count.show()
	$Count.text = "%d/%d" % [count, limit]
	if _selected:
		$ItemName.add_theme_color_override("font_color", ChalkIcons.ACCENT)
	if count >= limit:
		$Count.add_theme_color_override("font_color", ChalkIcons.ACCENT)
	queue_redraw()


func _set_hovered(value: bool) -> void:
	_hovered = value
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _index >= 0 and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		clicked.emit(_index)


func _draw() -> void:
	ItemTile.draw_frame(self, _selected, _hovered, _index < 0)
	if _index >= 0:
		ChalkIcons.draw_icon(self, _item, Vector2(size.x * 0.5, 22.0), 14.0, ChalkIcons.PAPER)
