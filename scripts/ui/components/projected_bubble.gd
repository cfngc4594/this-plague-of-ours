extends Control

## The input region stays large on high-density screens. Children paint
## the mark independently so its size need not match the click target.
var _camera: Camera3D
var _is_hovered := false
var _hover_anim := 0.0


func _project(world_pos: Vector3) -> bool:
	visible = not _camera.is_position_behind(world_pos)
	if visible:
		position = _camera.unproject_position(world_pos) - pivot_offset
	return visible


func _animate_hover(delta: float, enabled: bool) -> void:
	var amount := 1.0 if _is_hovered and enabled and not GameState.is_modal_open() else 0.0
	_hover_anim = lerpf(_hover_anim, amount, clampf(delta * 14.0, 0.0, 1.0))


func _get_viewport_scale_compensation() -> float:
	var vp: Viewport = get_viewport()
	if vp == null:
		return 1.0
	var vp_w: float = maxf(vp.get_visible_rect().size.x, 1.0)
	var win_w: float = float(DisplayServer.window_get_size().x) / maxf(DisplayServer.screen_get_scale(), 1.0)
	var px_per_unit: float = win_w / vp_w
	return clampf(1.0 / maxf(px_per_unit, 0.35), 1.0, 2.2)
