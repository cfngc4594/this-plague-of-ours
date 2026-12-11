class_name WallBreach
extends InteractableBase

## Exterior shelter wall breach that can be boarded up with wood + parts.
## - Visuals strictly under Visual (HoleVisual when open -> BoardsVisual once nailed shut).
## - Sealing a breach significantly lowers overnight burglary probability & losses,
##   and reduces indoor heat draft loss by +1.5°C per patched breach.

var cost: Dictionary = {&"wood": 4, &"parts": 2}
var is_patched: bool = false
var wall_side: float = 1.0 # +1.0 right outer wall, -1.0 left outer wall

var _hole_visual: Node3D
var _boards_visual: Node3D
var _paid_cost: Dictionary = {}
var _reserved_worker_id: StringName = &""
var _work_sfx_timer: float = 0.0


func build_breach(cfg: Dictionary, mats: ProceduralMaterials, patched: bool) -> void:
	var bid := StringName(cfg["id"])
	var fidx: int = int(cfg["floor"])
	var fy: float = ShelterLayoutConfig.FLOOR_LEVELS[fidx]
	wall_side = float(cfg.get("side", 1.0))
	cost = (cfg.get("cost", {&"wood": 4, &"parts": 2}) as Dictionary).duplicate(true)
	is_patched = patched

	setup_base(bid, String(cfg.get("label", "破损墙洞")), &"wall_breach", fidx, ShelterConstants.WALL_BREACH_PATCH_DURATION)
	position = Vector3(float(cfg["x"]), fy, float(cfg.get("z", -0.42)))
	bubble_offset = Vector3(-wall_side * 0.16, 1.88, 0.62)

	# 1. Unpatched jagged wall hole + fallen masonry (.glb with safe fallback)
	_hole_visual = Node3D.new()
	_hole_visual.name = "HoleVisual"
	_visual_root.add_child(_hole_visual)

	var hole_glb: Node3D = ModelLibrary.instantiate_model(
		"res://assets/models/props/wall_breach_hole.glb",
		false,
		{"Window_Glass": Color(0.40, 0.46, 0.52, 0.45)}
	)
	if hole_glb != null:
		hole_glb.name = "WallBreachHoleModel"
		if wall_side < 0.0:
			hole_glb.rotation.y = PI
		_hole_visual.add_child(hole_glb)
	else:
		var hole_mat := StandardMaterial3D.new()
		hole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hole_mat.albedo_color = Color(0.08, 0.11, 0.15, 1.0)
		_add_box(_hole_visual, "BreachGap", Vector3(0.24, 1.05, 0.92), Vector3(0.0, 1.15, 0.0), hole_mat, false)
		_add_box(_hole_visual, "DraftGlow", Vector3(0.10, 0.82, 0.66), Vector3(wall_side * 0.06, 1.15, 0.0), mats.window_glass_glow, false)
		_add_box(_hole_visual, "CrackedLintel", Vector3(0.28, 0.14, 1.08), Vector3(0.0, 1.72, 0.0), mats.rubble_mat)
		_add_box(_hole_visual, "CrackedSill", Vector3(0.28, 0.14, 1.08), Vector3(0.0, 0.58, 0.0), mats.rubble_mat)
		_add_box(_hole_visual, "FallenBrick1", Vector3(0.22, 0.12, 0.24), Vector3(-wall_side * 0.25, 0.06, 0.18), mats.rubble_mat)
		_add_box(_hole_visual, "FallenBrick2", Vector3(0.18, 0.10, 0.20), Vector3(-wall_side * 0.30, 0.05, -0.22), mats.rubble_mat)

	# 2. Patched nailed timber planks (.glb with safe fallback)
	_boards_visual = Node3D.new()
	_boards_visual.name = "BoardsVisual"
	_visual_root.add_child(_boards_visual)

	var boards_glb: Node3D = ModelLibrary.instantiate_model("res://assets/models/props/wall_breach_boards.glb")
	if boards_glb != null:
		boards_glb.name = "WallBreachBoardsModel"
		if wall_side < 0.0:
			boards_glb.rotation.y = PI
		_boards_visual.add_child(boards_glb)
	else:
		var plank_x: float = -wall_side * 0.08
		for i in range(4):
			var py: float = 0.72 + float(i) * 0.27
			var plank := _add_box(_boards_visual, "Plank_%d" % i, Vector3(0.07, 0.19, 1.18), Vector3(plank_x, py, 0.0), mats.wood_stairs)
			plank.rotation.x = 0.05 if (i % 2 == 0) else -0.04
		var brace := _add_box(_boards_visual, "CrossBrace", Vector3(0.08, 1.12, 0.16), Vector3(plank_x - wall_side * 0.04, 1.14, 0.0), mats.wood_dark)
		brace.rotation.x = 0.42

	_sync_visuals()
	register_to_state()


func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material, cast_shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _sync_visuals() -> void:
	if _hole_visual != null:
		_hole_visual.visible = not is_patched
	if _boards_visual != null:
		_boards_visual.visible = is_patched


func can_interact() -> bool:
	return not is_destroyed and not is_patched


func should_show_bubble() -> bool:
	return not is_destroyed and not is_patched


func get_interaction_stand_point(_from_pos: Vector3) -> Vector3:
	var fy: float = GameState.get_floor_y(floor_index)
	var stand_x: float = clampf(position.x - wall_side * 0.48, ShelterLayoutConfig.WALKABLE_X_MIN, ShelterLayoutConfig.WALKABLE_X_MAX)
	return Vector3(stand_x, fy, ShelterConstants.PLAY_Z)


func get_work_status_text() -> String:
	return "钉板封堵墙洞"


func get_action_tooltip() -> String:
	if is_patched:
		return "%s（已钉板封堵）" % display_label
	var parts: Array[String] = []
	for k in cost.keys():
		parts.append("%s x%d" % [ItemDatabase.get_item_name(StringName(k)), int(cost[k])])
	var afford: bool = GameState.run_state != null and GameState.run_state.has_items(cost)
	var suffix: String = "提升防盗与保暖" if afford else "材料不足"
	return "封堵 %s（%s · %s）" % [display_label, "、".join(parts), suffix]


func get_icon_variant() -> StringName:
	return &"wall_breach"


func begin_work(survivor_id: StringName) -> bool:
	if is_patched or GameState.run_state == null:
		return false
	if not GameState.run_state.has_items(cost):
		GameState.emit_toast(global_position + Vector3(-wall_side * 0.5, 1.65, 0.0), "材料不足！封堵墙洞需要 木头 x4、零件 x2。", false)
		return false
	if not super.begin_work(survivor_id):
		return false
	GameState.run_state.consume_items(cost)
	_paid_cost = cost.duplicate(true)
	_reserved_worker_id = survivor_id
	_work_sfx_timer = 0.0
	AudioManager.play_sfx(&"build_hammer", -2.5, 0.06, 0.20)
	GameState.inventory_changed.emit()
	return true


func update_work(delta: float, survivor_id: StringName, speed_mult: float = 1.0) -> bool:
	_work_sfx_timer += delta
	if _work_sfx_timer >= 0.76:
		_work_sfx_timer = 0.0
		AudioManager.play_sfx(&"build_hammer", -2.5, 0.07, 0.22)
	return super.update_work(delta, survivor_id, speed_mult)


func cancel_work(survivor_id: StringName) -> void:
	var was_active: bool = (active_worker_id == survivor_id)
	super.cancel_work(survivor_id)
	if (was_active or _reserved_worker_id == survivor_id) and not _paid_cost.is_empty():
		if GameState.run_state != null:
			GameState.run_state.refund_items(_paid_cost)
			GameState.inventory_changed.emit()
		_paid_cost.clear()
		_reserved_worker_id = &""


func complete_work(survivor_id: StringName) -> void:
	is_patched = true
	_paid_cost.clear()
	_reserved_worker_id = &""
	work_progress = 0.0
	_sync_visuals()
	if GameState.run_state != null:
		GameState.run_state.mark_breach_patched(interactable_id)
		GameState.record_survivor_stat(survivor_id, "breaches_patched", 1)
	GameState.breach_patched.emit(interactable_id)
	GameState.emit_temperature_update()
	GameState.emit_toast(
		global_position + Vector3(-wall_side * 0.6, 1.65, 0.0),
		"%s已用木板封堵！夜间防卫与室内保暖提升！" % display_label,
		true
	)
	GameState.interactable_state_changed.emit(interactable_id)
