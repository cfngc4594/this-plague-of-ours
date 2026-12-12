class_name CharcoalOverlay
extends CanvasLayer

## Hosts the lightweight full-screen WebGL2-safe charcoal atmospheric finishing pass
## on a CanvasLayer strictly BELOW the crisp HUD layer, and synchronizes toggling (C / F2)
## with the 3D world-space charcoal surface shader (`ProceduralMaterials`).

var _camera: Camera3D
@onready var _shader_mat: ShaderMaterial = $CharcoalPostRect.material


func setup(camera: Camera3D) -> void:
	_camera = camera
	visible = GameState.charcoal_enabled
	ProceduralMaterials.set_global_charcoal_enabled(GameState.charcoal_enabled)
	GameState.charcoal_toggled.connect(_on_charcoal_toggled)
	GameState.game_mode_changed.connect(_on_game_mode_changed)
	_on_game_mode_changed(GameState.game_mode, GameState.active_location_id)


func _exit_tree() -> void:
	if GameState.charcoal_toggled.is_connected(_on_charcoal_toggled):
		GameState.charcoal_toggled.disconnect(_on_charcoal_toggled)
	if GameState.game_mode_changed.is_connected(_on_game_mode_changed):
		GameState.game_mode_changed.disconnect(_on_game_mode_changed)


func _on_charcoal_toggled(enabled: bool) -> void:
	visible = enabled
	ProceduralMaterials.set_global_charcoal_enabled(enabled)


func _on_game_mode_changed(mode: int, _location_id: StringName) -> void:
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("u_night_mode", 1.0 if mode == GameState.GameMode.NIGHT_SCAVENGE else 0.0)


func get_shader_material() -> ShaderMaterial:
	return _shader_mat


func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(_camera) or _shader_mat == null:
		return
	var cam_pos: Vector3 = _camera.global_position
	var visible_world_h: float = 2.0 * maxf(cam_pos.z, 1.0) * tan(deg_to_rad(_camera.fov * 0.5))
	_shader_mat.set_shader_parameter("u_camera_xy", Vector2(cam_pos.x, cam_pos.y))
	_shader_mat.set_shader_parameter("u_visible_world_h", visible_world_h)
