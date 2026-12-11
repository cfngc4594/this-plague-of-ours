class_name SimpleHeater
extends InteractableBase

## Built greybox Simple Heater facility (strictly decoupled under Visual).
## - Consumes firewood `fuel` (or emergency `wood`) via contextual action choices.
## - While fueled (> 0), burns continuously to raise indoor shelter temperature (+9..+12°C)
##   and protect survivors from overnight cold sickness during cold waves.

var slot_id: StringName = &""
var _ember_mat: StandardMaterial3D
var _glow_mesh: MeshInstance3D


func build_heater(p_slot_id: StringName, p_floor: int, pos: Vector3, mats: ProceduralMaterials) -> void:
	slot_id = p_slot_id
	var hid := StringName("heater_%s" % String(p_slot_id))
	setup_base(hid, "简易暖炉", &"heater", p_floor, ShelterConstants.HEATER_FUEL_DURATION)
	position = pos
	bubble_offset = Vector3(0.0, 1.50, 0.58)

	# Stage 6 low-poly .glb Cast-Iron Ribbed Heater (bind dynamic glowing Ember_Glow slot)
	var glb_inst: Node3D = ModelLibrary.instantiate_model("res://assets/models/facilities/simple_heater.glb")
	if glb_inst != null:
		glb_inst.name = "SimpleHeaterModel"
		_visual_root.add_child(glb_inst)
		var em_mat: Material = ModelLibrary.find_material_by_prefix(glb_inst, "Ember_Glow")
		if em_mat is StandardMaterial3D:
			_ember_mat = em_mat as StandardMaterial3D
	else:
		_ember_mat = StandardMaterial3D.new()
		_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ember_mat.albedo_color = Color(0.20, 0.12, 0.09, 1.0)

		var drum := MeshInstance3D.new()
		drum.name = "HeaterDrum"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.34
		cyl.bottom_radius = 0.36
		cyl.height = 0.92
		cyl.radial_segments = 14
		drum.mesh = cyl
		drum.material_override = mats.roof_dark
		drum.position = Vector3(0.0, 0.58, 0.0)
		_visual_root.add_child(drum)

		for lx in [-0.24, 0.24]:
			for lz in [-0.20, 0.20]:
				_add_box("Leg", Vector3(0.06, 0.16, 0.06), Vector3(lx, 0.08, lz), mats.metal_ladder)

		_add_box("TopCap", Vector3(0.76, 0.06, 0.72), Vector3(0.0, 1.06, 0.0), mats.metal_ladder)

		var pipe := MeshInstance3D.new()
		pipe.name = "FluePipe"
		var pcyl := CylinderMesh.new()
		pcyl.top_radius = 0.08
		pcyl.bottom_radius = 0.08
		pcyl.height = 1.48
		pcyl.radial_segments = 10
		pipe.mesh = pcyl
		pipe.material_override = mats.metal_ladder
		pipe.position = Vector3(0.0, 1.80, -0.14)
		_visual_root.add_child(pipe)

		_glow_mesh = _add_box("FireGrate", Vector3(0.32, 0.28, 0.06), Vector3(0.0, 0.50, 0.34), _ember_mat, false)

	GameState.facility_runtime_changed.connect(_on_runtime_changed)
	_sync_visuals()
	register_to_state()


func _exit_tree() -> void:
	if GameState.facility_runtime_changed.is_connected(_on_runtime_changed):
		GameState.facility_runtime_changed.disconnect(_on_runtime_changed)


func _add_box(node_name: String, size: Vector3, pos: Vector3, mat: Material, cast_shadows: bool = true) -> MeshInstance3D:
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


func _on_runtime_changed(changed_slot: StringName) -> void:
	if changed_slot == slot_id:
		_sync_visuals()


func get_fuel_level() -> float:
	if GameState.run_state == null:
		return 0.0
	var fs: Dictionary = GameState.run_state.get_facility_state(slot_id)
	return float(fs.get("fuel", 0.0))


func is_burning() -> bool:
	return get_fuel_level() > 0.05


func _sync_visuals() -> void:
	if _ember_mat == null:
		return
	var f: float = get_fuel_level()
	if f >= 2.0:
		_ember_mat.albedo_color = Color(1.0, 0.56, 0.14, 1.0)
	elif f > 0.05:
		_ember_mat.albedo_color = Color(0.92, 0.38, 0.10, 1.0)
	else:
		_ember_mat.albedo_color = Color(0.18, 0.12, 0.10, 1.0)


func get_passive_progress() -> float:
	var f: float = get_fuel_level()
	if f > 0.05:
		return clampf(f / ShelterConstants.HEATER_MAX_FUEL, 0.04, 1.0)
	return -1.0


func has_urgent_alert() -> bool:
	if GameState.run_state == null:
		return false
	return GameState.run_state.get_indoor_temperature() < ShelterConstants.COLD_DANGER_TEMP_C and not is_burning()


func get_context_actions() -> Array[Dictionary]:
	if is_working() or GameState.run_state == null:
		return []
	var cur_f: float = get_fuel_level()
	var full: bool = cur_f >= ShelterConstants.HEATER_MAX_FUEL - 0.05
	var have_fuel: int = GameState.run_state.get_item_count(&"fuel")
	var have_wood: int = GameState.run_state.get_item_count(&"wood")
	var acts: Array[Dictionary] = []

	acts.append({
		"id": &"add_fuel_1",
		"label": "添柴 +1 木材燃料（当前 %.1f/%d）" % [cur_f, int(ShelterConstants.HEATER_MAX_FUEL)] if not full else "炉膛燃料已满",
		"icon": &"fuel",
		"enabled": (not full and have_fuel >= 1),
	})
	acts.append({
		"id": &"add_fuel_2",
		"label": "加满 +2 木材燃料（整夜强效供暖）",
		"icon": &"heater",
		"enabled": (cur_f <= ShelterConstants.HEATER_MAX_FUEL - 1.5 and have_fuel >= 2),
	})
	acts.append({
		"id": &"add_wood_fuel",
		"label": "应急烧木头 x1（+0.8 燃料）",
		"icon": &"wood",
		"enabled": (not full and have_wood >= 1),
	})
	return acts


func get_work_status_text() -> String:
	return "给暖炉添柴"


func get_action_tooltip() -> String:
	var f: float = get_fuel_level()
	if f > 0.05:
		var boost: int = 12 if f >= 2.0 else 9
		return "简易暖炉（燃烧中 · 燃料 %.1f/%d · 增温 +%d°C）" % [f, int(ShelterConstants.HEATER_MAX_FUEL), boost]
	return "简易暖炉（已熄灭 · 点击添柴点火抵御严寒）"


func get_icon_variant() -> StringName:
	return &"heater_lit" if is_burning() else &"heater"


func complete_work(_survivor_id: StringName) -> void:
	work_progress = 0.0
	var ok: bool = false
	var added_msg: String = ""
	match active_action_id:
		&"add_fuel_2":
			ok = GameState.add_heater_fuel(slot_id, 2.0, {&"fuel": 2})
			added_msg = "向暖炉添入 2 份燃料，炉火熊熊燃起！"
		&"add_wood_fuel":
			ok = GameState.add_heater_fuel(slot_id, 0.8, {&"wood": 1})
			added_msg = "将 1 根木头投入暖炉，室内渐渐回暖。"
		_:
			ok = GameState.add_heater_fuel(slot_id, 1.0, {&"fuel": 1})
			added_msg = "向暖炉添入 1 份燃料，室内气温回升！"

	if ok:
		_sync_visuals()
		AudioManager.play_sfx(&"fire_ignite", -2.0, 0.05, 0.20)
		var t_now: int = int(round(GameState.run_state.get_indoor_temperature())) if GameState.run_state != null else 14
		GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "%s（室内 +%d°C）" % [added_msg, t_now], true)
	else:
		GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "燃料不足或暖炉已满。", false)
	GameState.interactable_state_changed.emit(interactable_id)
