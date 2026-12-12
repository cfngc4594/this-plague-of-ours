@tool
class_name ItemTile
extends Control

signal clicked(id: StringName)

var _id: StringName
var _selected := false
var _hovered := false
var _motion: Tween


## Stock and recipes share the same category labels and icon grid.
static func add_group(groups: VBoxContainer, caption: String) -> HFlowContainer:
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	groups.add_child(heading)
	var label := Label.new()
	label.theme_type_variation = &"Body"
	label.text = caption
	heading.add_child(label)
	var rule := HSeparator.new()
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.modulate.a = 0.55
	heading.add_child(rule)

	var row := HFlowContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	groups.add_child(row)
	return row


func _ready() -> void:
	if not Engine.is_editor_hint():
		mouse_entered.connect(_set_hovered.bind(true))
		mouse_exited.connect(_set_hovered.bind(false))


func configure(id: StringName, icon: StringName, caption: String, selected: bool, available: bool, quantity := -1) -> void:
	_id = id
	_selected = selected
	$Caption.text = caption
	$Caption.clip_text = true
	$Caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	$Count.visible = quantity >= 0
	tooltip_text = caption
	if quantity >= 0:
		$Count.text = "×%d" % quantity
		tooltip_text += "  " + $Count.text
		# Keep even large stock counts separate from the pictogram.
		var count_width: float = $Count.get_minimum_size().x + 7.0
		custom_minimum_size.x = maxf(custom_minimum_size.x, 52.0 + count_width)
		$Count.offset_left = -count_width
		$Icon.offset_right = minf(0.0, custom_minimum_size.x - 46.0 - 2.0 * count_width)
	var ink := ChalkIcons.PAPER if available else Color(ChalkIcons.MUTED, 0.74)
	$Caption.add_theme_color_override("font_color", ChalkIcons.ACCENT if selected else ink)
	$Count.add_theme_color_override("font_color", ChalkIcons.ACCENT if selected else ink)
	$Icon.ink = ChalkIcons.PAPER if selected else ink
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
	draw_frame(self, _selected, _hovered)


static func draw_frame(tile: Control, selected: bool, hovered: bool, empty := false) -> void:
	var rect := Rect2(Vector2.ZERO, tile.size).grow(-2.0)
	var edge := Color(ChalkIcons.MUTED, 0.22 if empty else 0.52)
	if selected:
		edge = ChalkIcons.ACCENT
		tile.draw_rect(rect, Color(edge, 0.16))
		tile.draw_line(rect.position, rect.position + Vector2(rect.size.x, 0), edge, 2.5)
	elif hovered:
		edge = ChalkIcons.PAPER
		tile.draw_rect(rect, Color(edge, 0.10))
	else:
		tile.draw_rect(rect, Color(0.0, 0.0, 0.0, 0.12 if empty else 0.20))
	ChalkIcons.draw_corner_brackets(tile, rect, edge, 8.0, 2.0 if selected else 1.2)
