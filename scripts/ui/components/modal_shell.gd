extends VBoxContainer

## Bounds are per panel, in logical viewport pixels. The authored minimum
## size remains visible in the editor even without a running viewport.
@export var margins := Vector2(72, 56)
@export var min_extent := Vector2(700, 450)
@export var max_extent := Vector2(980, 590)
## Multi-column dialogs can use the extra height for stacked scroll panes.
@export var portrait_columns: Array[BoxContainer] = []
@export var portrait_height := 0.0


func _ready() -> void:
	# Godot 4.7's macOS debugger can process the next resize while handling
	# this signal, leaving the previous OpenGL screen rectangle attached.
	get_viewport().size_changed.connect(_fit_viewport, CONNECT_DEFERRED)
	_fit_viewport()


func _fit_viewport() -> void:
	var extent := get_viewport_rect().size
	if extent.x <= 10.0 or extent.y <= 10.0:
		return
	var portrait := extent.x < 800 and extent.y > extent.x
	for column in portrait_columns:
		column.vertical = portrait

	var available := extent - Vector2(28, 40)
	if portrait:
		var height := portrait_height if portrait_height > 0 else max_extent.y
		custom_minimum_size = available.min(Vector2(max_extent.x, height))
	else:
		custom_minimum_size = (extent - margins).clamp(min_extent, max_extent).min(available)
