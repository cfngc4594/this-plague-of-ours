extends VBoxContainer

## Bounds are per panel, in logical viewport pixels. The authored minimum
## size remains visible in the editor even without a running viewport.
@export var margins := Vector2(72, 56)
@export var min_extent := Vector2(700, 450)
@export var max_extent := Vector2(980, 590)


func _ready() -> void:
	# Godot 4.7's macOS debugger can process the next resize while handling
	# this signal, leaving the previous OpenGL screen rectangle attached.
	get_viewport().size_changed.connect(_fit_viewport, CONNECT_DEFERRED)
	_fit_viewport()


func _fit_viewport() -> void:
	var extent := get_viewport_rect().size
	if extent.x <= 10.0 or extent.y <= 10.0:
		return
	var available := extent - Vector2(28, 40)
	custom_minimum_size = (extent - margins).clamp(min_extent, max_extent).min(available)
