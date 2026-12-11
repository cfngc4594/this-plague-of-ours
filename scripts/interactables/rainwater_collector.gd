class_name RainwaterCollector
extends InteractableBase

## Built greybox Rainwater Collector facility (strictly decoupled under Visual).
## - Install 1 `filter` consumable -> passively collects & purifies rainwater over daytime hours.
## - When full, yields 4 units of clean `water` into OUR THINGS on click.

var slot_id: StringName = &""
var _water_level_mesh: MeshInstance3D
var _filter_disc: MeshInstance3D


func build_collector(p_slot_id: StringName, p_floor: int, pos: Vector3, mats: ProceduralMaterials) -> void:
	slot_id = p_slot_id
	var cid := StringName("rain_%s" % String(p_slot_id))
	setup_base(cid, "雨水收集器", &"rainwater_collector", p_floor, ShelterConstants.RAIN_FILTER_DURATION)
	position = pos
	bubble_offset = Vector3(0.0, 1.52, 0.58)

	# Stage 6 low-poly .glb Rainwater Collector (timber frame + hooped barrel + galvanized funnel)
	var glb_inst: Node3D = ModelLibrary.instantiate_model("res://assets/models/facilities/rainwater_collector.glb")
	if glb_inst != null:
		glb_inst.name = "RainwaterCollectorModel"
		_visual_root.add_child(glb_inst)
	else:
		var barrel := MeshInstance3D.new()
		barrel.name = "WaterBarrel"
		var bcyl := CylinderMesh.new()
		bcyl.top_radius = 0.36
		bcyl.bottom_radius = 0.34
		bcyl.height = 0.82
		bcyl.radial_segments = 14
		barrel.mesh = bcyl
		barrel.material_override = mats.wood_stairs
		barrel.position = Vector3(0.0, 0.44, 0.0)
		_visual_root.add_child(barrel)

		for rx in [-0.36, 0.36]:
			_add_box("Post", Vector3(0.07, 1.24, 0.07), Vector3(rx, 0.62, -0.26), mats.wood_dark)
		_add_box("CrossBeam", Vector3(0.84, 0.07, 0.08), Vector3(0.0, 1.24, -0.26), mats.wood_dark)

		var funnel := MeshInstance3D.new()
		funnel.name = "RainFunnel"
		var fcyl := CylinderMesh.new()
		fcyl.top_radius = 0.44
		fcyl.bottom_radius = 0.14
		fcyl.height = 0.36
		fcyl.radial_segments = 14
		funnel.mesh = fcyl
		funnel.material_override = mats.metal_ladder
		funnel.position = Vector3(0.0, 1.12, 0.0)
		_visual_root.add_child(funnel)

	# Dynamic filter mesh disc sitting inside funnel & rising clean water surface inside barrel top
	var filter_mat := StandardMaterial3D.new()
	filter_mat.albedo_color = Color(0.82, 0.80, 0.74)
	filter_mat.roughness = 0.90
	_filter_disc = MeshInstance3D.new()
	_filter_disc.name = "FilterDisc"
	var fdisc := CylinderMesh.new()
	fdisc.top_radius = 0.26
	fdisc.bottom_radius = 0.26
	fdisc.height = 0.05
	fdisc.radial_segments = 12
	_filter_disc.mesh = fdisc
	_filter_disc.material_override = filter_mat
	_filter_disc.position = Vector3(0.0, 1.18, 0.02)
	_visual_root.add_child(_filter_disc)

	var water_mat := StandardMaterial3D.new()
	water_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water_mat.albedo_color = Color(0.42, 0.74, 0.92, 0.92)
	_water_level_mesh = MeshInstance3D.new()
	_water_level_mesh.name = "WaterSurface"
	var wcyl := CylinderMesh.new()
	wcyl.top_radius = 0.30
	wcyl.bottom_radius = 0.30
	wcyl.height = 0.04
	wcyl.radial_segments = 12
	_water_level_mesh.mesh = wcyl
	_water_level_mesh.material_override = water_mat
	_water_level_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_water_level_mesh)

	GameState.facility_runtime_changed.connect(_on_runtime_changed)
	_sync_visuals()
	register_to_state()


func _exit_tree() -> void:
	if GameState.facility_runtime_changed.is_connected(_on_runtime_changed):
		GameState.facility_runtime_changed.disconnect(_on_runtime_changed)


func _add_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	_visual_root.add_child(mi)


func _on_runtime_changed(changed_slot: StringName) -> void:
	if changed_slot == slot_id:
		_sync_visuals()


func _get_state() -> Dictionary:
	if GameState.run_state == null:
		return {}
	return GameState.run_state.get_facility_state(slot_id)


func is_collecting() -> bool:
	var st: Dictionary = _get_state()
	return bool(st.get("has_filter", false)) and int(st.get("ready_water", 0)) <= 0


func get_ready_water() -> int:
	return int(_get_state().get("ready_water", 0))


func get_collection_progress() -> float:
	return float(_get_state().get("progress", 0.0))


func _sync_visuals() -> void:
	var collecting: bool = is_collecting()
	var ready: int = get_ready_water()
	var p: float = 1.0 if ready > 0 else get_collection_progress()
	if _filter_disc != null:
		_filter_disc.visible = collecting
	if _water_level_mesh != null:
		_water_level_mesh.visible = (ready > 0 or (collecting and p > 0.05))
		_water_level_mesh.position = Vector3(0.0, lerpf(0.24, 0.84, clampf(p, 0.0, 1.0)), 0.0)


func can_interact() -> bool:
	if is_destroyed:
		return false
	# While actively collecting without ready water, bubble displays passive progress ring & waits cleanly
	if is_collecting():
		return false
	return true


func get_passive_progress() -> float:
	if is_collecting():
		return clampf(get_collection_progress(), 0.03, 0.99)
	return -1.0


func has_urgent_alert() -> bool:
	return get_ready_water() > 0


func get_effective_duration() -> float:
	if get_ready_water() > 0:
		return ShelterConstants.RAIN_COLLECT_DURATION
	return ShelterConstants.RAIN_FILTER_DURATION


func get_work_status_text() -> String:
	if get_ready_water() > 0:
		return "收取净水"
	return "安装滤网"


func get_action_tooltip() -> String:
	var ready: int = get_ready_water()
	if ready > 0:
		return "收取 净水 +%d（雨水已蓄满）" % ready
	if is_collecting():
		return "正在过滤蓄水中（%d%%）..." % int(round(get_collection_progress() * 100.0))
	var have_f: int = GameState.run_state.get_item_count(&"filter") if GameState.run_state != null else 0
	if have_f > 0:
		return "装入 滤网 x1 开始蓄水（库存：%d · 产出 4 份净水）" % have_f
	return "需要 滤网 x1（请先在简易工作台制作滤网）"


func get_icon_variant() -> StringName:
	if get_ready_water() > 0:
		return &"water"
	return &"rainwater_collector"


func begin_work(survivor_id: StringName) -> bool:
	if get_ready_water() <= 0 and not is_collecting():
		if GameState.run_state == null or GameState.run_state.get_item_count(&"filter") <= 0:
			GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "公共仓库缺少【滤网】，请先在工作台制作！", false)
			return false
	return super.begin_work(survivor_id)


func complete_work(_survivor_id: StringName) -> void:
	work_progress = 0.0
	if get_ready_water() > 0:
		var got: int = GameState.collect_rainwater(slot_id)
		_sync_visuals()
		if got > 0:
			AudioManager.play_sfx(&"water_collect", -2.5, 0.05, 0.20)
			GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "收取成功：净水 +%d 已存入公共仓库！" % got, true)
	else:
		if GameState.install_rainwater_filter(slot_id):
			_sync_visuals()
			AudioManager.play_sfx(&"water_collect", -5.5, 0.06, 0.20)
			GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "已装入滤网，雨水收集器开始缓慢蓄水。", true)
		else:
			GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "仓库中没有可用的滤网。", false)
	GameState.interactable_state_changed.emit(interactable_id)
