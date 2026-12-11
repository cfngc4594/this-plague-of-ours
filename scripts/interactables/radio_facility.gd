class_name RadioFacility
extends InteractableBase

## Built greybox Wartime Radio facility (strictly decoupled under Visual).
## - First listen each day sends a survivor to tune the dial, revealing 3 wartime intelligence channels
##   (Weather/Cold Wave Warning, City Crime & Market Prices, Ceasefire Progress) + boosting team mood (+5).
## - Once tuned today, clicking re-opens today's broadcast immediately (`opens_modal_directly`).

var slot_id: StringName = &""
var _dial_mat: StandardMaterial3D


func build_radio(p_slot_id: StringName, p_floor: int, pos: Vector3, mats: ProceduralMaterials) -> void:
	slot_id = p_slot_id
	var rid := StringName("radio_%s" % String(p_slot_id))
	setup_base(rid, "收音机", &"radio", p_floor, ShelterConstants.RADIO_TUNE_DURATION)
	position = pos
	bubble_offset = Vector3(0.0, 1.38, 0.52)

	# Stage 6 low-poly .glb Vintage Wartime Radio & side table (safe fallback)
	var glb_inst: Node3D = ModelLibrary.instantiate_model("res://assets/models/facilities/radio_facility.glb")
	if glb_inst != null:
		glb_inst.name = "RadioModel"
		_visual_root.add_child(glb_inst)
		var dm: Material = ModelLibrary.find_material_by_prefix(glb_inst, "Dial_Glow")
		if dm is StandardMaterial3D:
			_dial_mat = dm as StandardMaterial3D
	else:
		_dial_mat = StandardMaterial3D.new()
		_dial_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dial_mat.albedo_color = Color(0.86, 0.62, 0.24, 1.0)

		_add_box("StandTop", Vector3(0.76, 0.06, 0.44), Vector3(0.0, 0.64, 0.0), mats.wood_stairs)
		for lx in [-0.32, 0.32]:
			for lz in [-0.16, 0.16]:
				_add_box("StandLeg", Vector3(0.06, 0.62, 0.06), Vector3(lx, 0.31, lz), mats.wood_dark)

		_add_box("RadioBody", Vector3(0.54, 0.34, 0.26), Vector3(0.0, 0.84, 0.0), mats.cabinet_mat)
		_add_box("SpeakerGrille", Vector3(0.24, 0.22, 0.03), Vector3(-0.11, 0.85, 0.135), mats.wood_dark)
		_add_box("TuningDial", Vector3(0.18, 0.10, 0.03), Vector3(0.13, 0.89, 0.135), _dial_mat, false)

		var ant := MeshInstance3D.new()
		ant.name = "Antenna"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.012
		cyl.bottom_radius = 0.016
		cyl.height = 0.62
		cyl.radial_segments = 8
		ant.mesh = cyl
		ant.material_override = mats.metal_ladder
		ant.position = Vector3(0.22, 1.28, -0.06)
		ant.rotation = Vector3(0.0, 0.0, -0.22)
		_visual_root.add_child(ant)

	register_to_state()


func _add_box(node_name: String, size: Vector3, pos: Vector3, mat: Material, cast_shadows: bool = true) -> void:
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


func has_listened_today() -> bool:
	if GameState.run_state == null:
		return false
	return GameState.run_state.radio_listened_day == GameState.run_state.day


func opens_modal_directly() -> bool:
	return not is_working() and has_listened_today()


func open_modal() -> void:
	if opens_modal_directly():
		AudioManager.play_sfx(&"radio_static", -4.0, 0.05, 0.25)
		GameState.listen_to_radio(&"")


func has_urgent_alert() -> bool:
	return not has_listened_today()


func get_work_status_text() -> String:
	return "收听战时广播"


func get_action_tooltip() -> String:
	if has_listened_today():
		return "重听今日战时广播（气象 / 物价 / 停火进展）"
	return "派人收听今日广播（获取寒潮/物价/停火情报 · 提振全队心情）"


func get_icon_variant() -> StringName:
	return &"radio"


func begin_work(survivor_id: StringName) -> bool:
	var ok: bool = super.begin_work(survivor_id)
	if ok:
		AudioManager.play_sfx(&"radio_static", -2.5, 0.05, 0.25)
	return ok


func complete_work(survivor_id: StringName) -> void:
	work_progress = 0.0
	AudioManager.play_sfx(&"radio_static", -4.5, 0.04, 0.25)
	GameState.listen_to_radio(survivor_id)
	GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "已收听当日战时广播，全队心情稍有缓和。", true)
	GameState.interactable_state_changed.emit(interactable_id)
