class_name ExitZone
extends InteractableBase

## Night scavenging exterior evacuation point at the left or right edge of a night map.
## Reaching it (via clicking the exit bubble OR clicking top-left RUN TO EXIT) safely
## evacuates the scavenger back to the shelter with all carried backpack loot.


func build_exit(p_id: StringName, p_label: String, exit_x: float, mats: ProceduralMaterials) -> void:
	setup_base(p_id, p_label, &"exit_zone", 0, ShelterConstants.EXIT_EVAC_DURATION)
	position = Vector3(exit_x, 0.0, 0.0)
	bubble_offset = Vector3(0.0, 1.55, 0.45)

	# Stage 6 low-poly .glb Night Exit Signpost + Sandbags (with safe fallback)
	var glb_inst: Node3D = ModelLibrary.instantiate_model("res://assets/models/props/exit_signpost.glb")
	if glb_inst != null:
		glb_inst.name = "ExitSignpostModel"
		glb_inst.scale.x = -1.0 if exit_x < 0.0 else 1.0
		_visual_root.add_child(glb_inst)
	else:
		var sign_glow := StandardMaterial3D.new()
		sign_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sign_glow.albedo_color = Color(0.92, 0.62, 0.24, 1.0)

		var post := MeshInstance3D.new()
		post.name = "ExitPost"
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.11, 2.05, 0.11)
		post.mesh = pbox
		post.material_override = mats.wood_dark
		post.position = Vector3(0.0, 1.025, -0.88)
		_visual_root.add_child(post)

		var board := MeshInstance3D.new()
		board.name = "ExitBoard"
		var bbox := BoxMesh.new()
		bbox.size = Vector3(0.86, 0.28, 0.06)
		board.mesh = bbox
		board.material_override = sign_glow
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		board.position = Vector3(0.0, 1.88, -0.82)
		_visual_root.add_child(board)

		var curb := MeshInstance3D.new()
		curb.name = "ExitCurb"
		var cbox := BoxMesh.new()
		cbox.size = Vector3(1.15, 0.18, 0.90)
		curb.mesh = cbox
		curb.material_override = mats.exterior_wall
		curb.position = Vector3(0.0, 0.09, -0.55)
		_visual_root.add_child(curb)

	register_to_state()


func get_work_anim_mode() -> StringName:
	return &"run"


func get_work_status_text() -> String:
	return "撤离回家"


func get_action_tooltip() -> String:
	return "从 %s 安全撤离回家" % display_label


func get_icon_variant() -> StringName:
	return &"exit_zone"


func complete_work(_survivor_id: StringName) -> void:
	work_progress = 0.0
	GameState.night_evacuation_triggered.emit(false)
