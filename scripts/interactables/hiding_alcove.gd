class_name HidingAlcove
extends InteractableBase

## Night-scavenging shadow hiding recess (alcove / pillar shadow) modeled after This War of Mine.
## - Clicking sends the survivor into the recessed dark shadow on the back wall.
## - If entered outside active enemy line-of-sight, patrolling/suspicious NPCs walking right past
##   will NOT detect the hidden survivor.
## - Leaving happens seamlessly when clicking the floor, another interactable, or ambushing an NPC.
## - Zero extra dynamic lights (GL Compatibility safe); all geometry lives under `Visual`.

const EXPOSED := "已暴露"
var _shadow_mat: StandardMaterial3D
var _is_occupied: bool = false


func build_alcove(
	p_id: StringName,
	p_label: String,
	p_floor: int,
	pos: Vector3,
	mats: ProceduralMaterials
) -> void:
	setup_base(p_id, p_label, &"hide", p_floor, 9999.0)
	position = pos

	# Stage 6 low-poly .glb Recessed Shadow Hiding Alcove (with safe fallback)
	var glb_inst: Node3D = $Visual/ModelMount.instantiate_model()
	if glb_inst != null:
		glb_inst.name = "HidingAlcoveModel"
	else:
		_shadow_mat = StandardMaterial3D.new()
		_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shadow_mat.albedo_color = Color(0.012, 0.014, 0.018, 1.0)

		var frame_mat: Material = mats.wood_dark
		var trim_mat: Material = mats.exterior_wall

		_add_box("ShadowBack", Vector3(1.12, 2.22, 0.14), Vector3(0.0, 1.11, -0.18), _shadow_mat, false)
		_add_box("AlcoveLeftPost", Vector3(0.16, 2.28, 0.44), Vector3(-0.62, 1.14, 0.02), trim_mat)
		_add_box("AlcoveRightPost", Vector3(0.16, 2.28, 0.44), Vector3(0.62, 1.14, 0.02), trim_mat)
		_add_box("AlcoveHeader", Vector3(1.44, 0.22, 0.48), Vector3(0.0, 2.34, 0.04), frame_mat)
		_add_box("ShadowOverhang", Vector3(1.12, 0.42, 0.28), Vector3(0.0, 2.04, 0.08), _shadow_mat, false)
		_add_box("ShadowFloorPool", Vector3(1.26, 0.02, 0.92), Vector3(0.0, 0.01, 0.34), _shadow_mat, false)

	register_to_state()


func _add_box(
	node_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	cast_shadows: bool = true
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(mi)
	return mi


func is_continuous_action() -> bool:
	return true


func is_hiding_interaction() -> bool:
	return true


func get_work_anim_mode() -> StringName:
	return &"hide"


func get_work_status_text() -> String:
	if GameState.run_state and GameState.run_state.outbreak:
		var actor := GameState.get_survivor(active_worker_id) as SurvivorAgent
		if actor and actor.is_hiding() and not actor.is_hiding_undetected():
			return EXPOSED
		return "躲藏中" if GameState.is_night_scavenge_active() else display_label
	return "暗影潜行中"


func get_action_tooltip() -> String:
	if not GameState.is_night_scavenge_active():
		if is_working():
			return "%s · 点击地面离开" % display_label
		return "躲进%s · 别让它看见你进去" % display_label
	if is_working():
		return "%s（隐蔽中 · 点击别处离开或背刺伏击）" % display_label
	return "躲入 %s（潜行隐蔽）" % display_label


func get_icon_variant() -> StringName:
	return &"hide"


func occupy(survivor_id: StringName) -> bool:
	if not super.begin_work(survivor_id):
		return false
	_is_occupied = true
	return true


func begin_work(survivor_id: StringName) -> bool:
	if not occupy(survivor_id):
		return false
	var worker := GameState.get_survivor(survivor_id) as SurvivorAgent
	if worker:
		worker.on_entered_hiding_alcove(self)
	return true


func update_work(_delta: float, _survivor_id: StringName, _speed_mult: float = 1.0) -> bool:
	work_progress = 0.0
	return false


func cancel_work(survivor_id: StringName) -> void:
	var was_active: bool = (active_worker_id == survivor_id)
	_is_occupied = false
	super.cancel_work(survivor_id)
	if was_active:
		var worker: Node = GameState.get_survivor(survivor_id)
		if is_instance_valid(worker) and worker.has_method("on_exited_hiding_alcove"):
			worker.on_exited_hiding_alcove()
