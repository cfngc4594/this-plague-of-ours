class_name BedFacility
extends InteractableBase

## Built greybox Bed facility.
## - Survivors can rest/sleep here during daytime to steadily recover Fatigue (and mild Mood/Health).
## - Counts toward available shelter beds during Overnight Assignment.

var _quilt: MeshInstance3D
var slot_id: StringName = &""


func build_bed(p_slot_id: StringName, p_floor: int, pos: Vector3, mats: ProceduralMaterials) -> void:
	slot_id = p_slot_id
	var bed_id := StringName("bed_%s" % String(p_slot_id))
	setup_base(bed_id, "简易木床", &"bed", p_floor, 10.0)
	position = pos

	# Stage 6 low-poly .glb Bed with sculpted mattress, pillow & draped blanket (safe fallback)
	var glb_inst: Node3D = $Visual/ModelMount.instantiate_model()
	if glb_inst != null:
		glb_inst.name = "BedModel"
	else:
		var mattress_mat := StandardMaterial3D.new()
		mattress_mat.albedo_color = Color(0.56, 0.54, 0.50)
		mattress_mat.roughness = 0.94

		var blanket_mat := StandardMaterial3D.new()
		blanket_mat.albedo_color = Color(0.30, 0.34, 0.37)
		blanket_mat.roughness = 0.92

		_add_box("BedFrame", Vector3(1.56, 0.14, 0.78), Vector3(0.0, 0.28, 0.0), mats.wood_stairs)
		_add_box("Headboard", Vector3(0.09, 0.74, 0.80), Vector3(-0.75, 0.37, 0.0), mats.wood_dark)
		_add_box("Footboard", Vector3(0.08, 0.44, 0.80), Vector3(0.75, 0.22, 0.0), mats.wood_dark)
		for lx in [-0.72, 0.72]:
			for lz in [-0.34, 0.34]:
				_add_box("BedLeg", Vector3(0.07, 0.26, 0.07), Vector3(lx, 0.13, lz), mats.wood_dark)
		_add_box("Mattress", Vector3(1.42, 0.18, 0.72), Vector3(0.0, 0.44, 0.0), mattress_mat)
		_add_box("Pillow", Vector3(0.32, 0.12, 0.54), Vector3(-0.50, 0.57, 0.0), mattress_mat)
		_add_box("Blanket", Vector3(0.96, 0.08, 0.74), Vector3(0.18, 0.55, 0.0), blanket_mat)

	_quilt = MeshInstance3D.new()
	_quilt.name = "RestQuilt"
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(0.86, 0.818)
	cloth.center_offset = Vector3(0.285, 0.615, 0)
	cloth.subdivide_width = 35
	cloth.subdivide_depth = 20
	var wool := ShaderMaterial.new()
	wool.shader = preload("res://shaders/rest_quilt.gdshader")
	wool.set_shader_parameter("yarn", preload("res://assets/textures/paper_grain.png"))
	_quilt.mesh = cloth
	_quilt.material_override = wool
	_quilt.extra_cull_margin = 0.55
	_quilt.visible = false
	_visual_root.add_child(_quilt)
	register_to_state()


func _add_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	_visual_root.add_child(mi)


func begin_work(survivor_id: StringName) -> bool:
	if not super.begin_work(survivor_id):
		return false
	_quilt.visible = true
	return true


func cancel_work(survivor_id: StringName) -> void:
	super.cancel_work(survivor_id)
	_quilt.visible = is_working()


func is_sleep_interaction() -> bool:
	return true


func get_work_anim_mode() -> StringName:
	return &"sleep"


func get_work_status_text() -> String:
	return "卧床休息"


func get_action_tooltip() -> String:
	if is_working():
		return "正在卧床休息（点击别处起身）"
	return "上床休息（快速回复疲劳）"


func get_icon_variant() -> StringName:
	return &"bed"


## Sleep progresses continuously in sync with daytime fatigue recovery until well-rested (fatigue <= 5).
func update_work(_delta: float, survivor_id: StringName, _speed_mult: float = 1.0) -> bool:
	if active_worker_id != survivor_id or not can_interact():
		return false
	if GameState.run_state == null:
		return false
	var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(survivor_id)
	if st == null:
		return false

	# Show rest fullness on the warm orange circular progress ring
	work_progress = clampf(1.0 - (st.fatigue / 100.0), 0.04, 1.0)
	if st.fatigue <= 5.0:
		active_worker_id = &""
		complete_work(survivor_id)
		return true
	return false


func complete_work(_survivor_id: StringName) -> void:
	_quilt.visible = false
	work_progress = 0.0
	GameState.emit_toast(global_position + Vector3(0.0, 1.55, 0.0), "休息充分，疲惫已消散。", true)
	GameState.interactable_state_changed.emit(interactable_id)
