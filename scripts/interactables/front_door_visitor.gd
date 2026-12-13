class_name FrontDoorVisitor
extends InteractableBase

## Daytime shelter front-door knocking interactable + Stage 6 rigged `.glb` exterior visitor figure.
## - Visuals strictly under Visual (exterior visitor figure appears outside the left front door
##   ONLY when a visitor is actively waiting/trading, styled dynamically by visitor type).
## - Clicking sends the selected survivor to the front door to greet Franko / Neighbor / Bruno.

var integrity: DoorIntegrity
var _brace: Node3D
var _leaf: Node3D
var _closed_pose: Transform3D
var _visitor_visual: Node3D
var _visitor_rig: CharacterRigAdapter
var _coat_mat: Material
var _accent_mat: Material
var _pack_mesh: MeshInstance3D
var _bob_phase: float = 0.0


func build_front_door(mats: ProceduralMaterials, floor_idx: int = ShelterLayoutConfig.FRONT_DOOR_FLOOR) -> void:
	setup_base(
		ShelterLayoutConfig.FRONT_DOOR_ID,
		"庇护所前门",
		&"front_door",
		floor_idx,
		ShelterConstants.FRONT_DOOR_ANSWER_DURATION
	)

	# Interior front door leaf (.glb with safe fallback)
	var door_inst: Node3D = $Visual/ModelMount.instantiate_model()
	if door_inst != null:
		door_inst.name = "FrontDoorModel"
	else:
		_add_box(_visual_root, "FrontDoorLeaf", Vector3(0.10, 2.24, 1.24), Vector3(-0.20, 1.12, 0.0), mats.door_mat)
		_add_box(_visual_root, "FrontDoorKnob", Vector3(0.08, 0.08, 0.14), Vector3(-0.12, 1.02, 0.36), mats.metal_ladder)

	if GameState.run_state and GameState.run_state.outbreak:
		integrity = GameState.run_state.entrance()
		if integrity.remaining == 0 and GameState.run_state.outbreak.gate_outward:
			integrity.direction = -1
		_leaf = $Visual/ModelMount
		_closed_pose = _leaf.transform
		# Place the outside leaf in front of the recessed porch. Otherwise
		# the cutaway wall and drainpipe cover the entire point of contact.
		_closed_pose.origin.x = -0.71
		var edge := StandardMaterial3D.new()
		edge.albedo_color = Color("813f29")
		edge.emission_enabled = true
		edge.emission = Color("773821")
		# In side view only the jamb and the ends of the boards are visible.
		_add_box(_leaf, "PaintedEdge", Vector3(0.17, 2.12, 0.16), Vector3(-0.06, 1.23, 2.32), edge)
		for y in [0.34, 1.09, 2.02]:
			_add_box(_leaf, "Strap", Vector3(0.2, 0.12, 0.22), Vector3(-0.06, y, 2.32), mats.metal_ladder)
		_brace = Node3D.new()
		_leaf.add_child(_brace)
		for h in [0.65, 1.62]:
			_add_box(_brace, "Brace", Vector3(0.33, 0.16, 2.60), Vector3(0.05, h, 1.18), mats.wood_stairs)
		_update_leaf(0.0)
	_visitor_visual = $Visual/VisitorVisual
	_visitor_rig = $Visual/VisitorVisual/VisitorRig
	if _visitor_rig.load_character_glb(_visitor_rig.model_path, {
		"Char_Coat": Color(0.28, 0.25, 0.22),
		"Char_Accent": ShelterConstants.COLOR_ACCENT_ORANGE,
	}):
		_coat_mat = _visitor_rig.find_material("Char_Coat")
		_accent_mat = _visitor_rig.find_material("Char_Accent")
		_visitor_rig.play_state(&"Idle", 0.9, 0.0)
	else:
		_visitor_rig.queue_free()
		_visitor_rig = null
		_build_fallback_visitor(mats)

	GameState.visitor_state_changed.connect(_on_visitor_state_changed)
	_sync_visitor_visuals()
	register_to_state()


func _build_fallback_visitor(mats: ProceduralMaterials) -> void:
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.28, 0.25, 0.22)
	cmat.roughness = 0.88
	_coat_mat = cmat

	var amat := StandardMaterial3D.new()
	amat.albedo_color = ShelterConstants.COLOR_ACCENT_ORANGE
	amat.roughness = 0.84
	_accent_mat = amat

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.68, 0.58, 0.51)
	skin_mat.roughness = 0.78

	var pants_mat := StandardMaterial3D.new()
	pants_mat.albedo_color = Color(0.16, 0.16, 0.17)
	pants_mat.roughness = 0.92

	_add_box(_visitor_visual, "LegL", Vector3(0.14, 0.84, 0.14), Vector3(0.0, 0.42, -0.10), pants_mat)
	_add_box(_visitor_visual, "LegR", Vector3(0.14, 0.84, 0.14), Vector3(0.0, 0.42, 0.10), pants_mat)
	_add_box(_visitor_visual, "Torso", Vector3(0.24, 0.56, 0.36), Vector3(0.0, 1.14, 0.0), _coat_mat)
	_add_box(_visitor_visual, "Scarf", Vector3(0.27, 0.11, 0.32), Vector3(0.02, 1.39, 0.0), _accent_mat)
	_add_box(_visitor_visual, "Head", Vector3(0.22, 0.27, 0.22), Vector3(0.0, 1.59, 0.0), skin_mat)
	_add_box(_visitor_visual, "Hat", Vector3(0.25, 0.09, 0.25), Vector3(0.0, 1.72, 0.0), pants_mat)
	_pack_mesh = _add_box(_visitor_visual, "TraderPack", Vector3(0.26, 0.54, 0.42), Vector3(-0.24, 1.18, 0.0), mats.cabinet_mat)


func _exit_tree() -> void:
	if GameState.visitor_state_changed.is_connected(_on_visitor_state_changed):
		GameState.visitor_state_changed.disconnect(_on_visitor_state_changed)


func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _on_visitor_state_changed(_vs: Dictionary) -> void:
	_sync_visitor_visuals()
	GameState.interactable_state_changed.emit(interactable_id)


func _sync_visitor_visuals() -> void:
	var active: bool = GameState.has_active_front_door_visitor()
	if _visitor_visual != null:
		_visitor_visual.visible = active
	if not active or GameState.run_state == null:
		return
	var eid: String = String(GameState.run_state.visitor_state.get("event_id", ""))
	var coat_c := Color(0.29, 0.24, 0.20)
	var accent_c := Color(0.88, 0.52, 0.16)
	var show_pack: bool = false
	if eid == "trader_franko":
		coat_c = Color(0.29, 0.24, 0.20)
		accent_c = Color(0.88, 0.52, 0.16)
		show_pack = true
	elif eid == "delayed_gift":
		coat_c = Color(0.32, 0.34, 0.28)
		accent_c = Color(0.62, 0.80, 0.58)
		show_pack = true
	else:
		var ev: Dictionary = DayEventDatabase.get_event(eid)
		coat_c = ev.get("visitor_coat", Color(0.30, 0.30, 0.32))
		accent_c = ev.get("visitor_accent", Color(0.76, 0.62, 0.42))
		show_pack = (eid == "recruit_bruno")

	if _coat_mat != null:
		ProceduralMaterials.set_material_albedo(_coat_mat, coat_c)
	if _accent_mat != null:
		ProceduralMaterials.set_material_albedo(_accent_mat, accent_c)
	if _pack_mesh != null:
		_pack_mesh.visible = show_pack


func _process(delta: float) -> void:
	if integrity and integrity.recoil > 0.0 and GameState.is_clock_running():
		_update_leaf(delta * GameState.time_scale)
	if _visitor_visual != null and _visitor_visual.visible and _visitor_rig == null:
		_bob_phase += delta * 2.4
		_visitor_visual.position.y = absf(sin(_bob_phase)) * 0.025


func can_interact() -> bool:
	if is_destroyed:
		return false
	if integrity and not GameState.run_state.outbreak.entry_busy and integrity.remaining < DoorIntegrity.REINFORCED:
		return true
	return GameState.has_active_front_door_visitor()


func should_show_bubble() -> bool:
	return can_interact()


func has_urgent_alert() -> bool:
	return GameState.has_active_front_door_visitor() or (integrity != null and integrity.remaining == 0)


func get_passive_progress() -> float:
	return float(integrity.remaining) / DoorIntegrity.REINFORCED if integrity else -1.0


func get_context_actions() -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	if not integrity:
		return actions
	if GameState.has_active_front_door_visitor():
		actions.append({"id": &"greet", "label": "接待" + GameState.get_active_visitor_display_name(),
				"icon": &"visitor_knock", "enabled": true, "accent": true})
	if not GameState.run_state.outbreak.entry_busy:
		if integrity.remaining < DoorIntegrity.ENTRY:
			actions.append(integrity.action(false))
		if integrity.remaining < DoorIntegrity.REINFORCED:
			actions.append(integrity.action(true))
	return actions


func get_effective_duration() -> float:
	return 2.4 if DoorIntegrity.is_upkeep(active_action_id) else super.get_effective_duration()


func begin_work(survivor_id: StringName) -> bool:
	if DoorIntegrity.is_upkeep(active_action_id):
		if not integrity or GameState.run_state.outbreak.entry_busy:
			return false
	elif not GameState.has_active_front_door_visitor():
		return false
	return super.begin_work(survivor_id)


func opens_modal_directly() -> bool:
	# If Franko was already greeted once today, clicking re-opens the Trade Panel directly!
	if not can_interact() or GameState.run_state == null:
		return false
	var vs: Dictionary = GameState.run_state.visitor_state
	return String(vs.get("event_id", "")) == "trader_franko" and String(vs.get("status", "")) == "answered"


func open_modal() -> void:
	if opens_modal_directly():
		GameState.trade_panel_requested.emit()


func get_work_status_text() -> String:
	if DoorIntegrity.is_upkeep(active_action_id):
		return "加固楼门" if active_action_id == &"brace" else "修补楼门"
	return "前往前门接待"


func get_action_tooltip() -> String:
	if integrity and not GameState.has_active_front_door_visitor():
		return "单元门 · 剩 %d 格 · 点击修补或加固" % integrity.remaining
	var vname: String = GameState.get_active_visitor_display_name()
	if opens_modal_directly():
		return "继续与 %s 以物易物" % vname
	return "开门接待：%s（敲门中）" % vname


func get_icon_variant() -> StringName:
	if integrity and not GameState.has_active_front_door_visitor():
		return &"workshop" if integrity.remaining == 0 else &"door_closed"
	if GameState.run_state != null and String(GameState.run_state.visitor_state.get("event_id", "")) == "trader_franko":
		return &"trade"
	return &"visitor_knock"


func complete_work(survivor_id: StringName) -> void:
	work_progress = 0.0
	if integrity and DoorIntegrity.is_upkeep(active_action_id):
		if not GameState.run_state.outbreak.entry_busy and integrity.mend(self, survivor_id):
			_update_leaf(0)
	else:
		GameState.answer_front_door(survivor_id)
	GameState.interactable_state_changed.emit(interactable_id)


func _update_leaf(delta: float) -> void:
	_leaf.transform = _closed_pose
	_brace.visible = integrity.remaining > DoorIntegrity.ENTRY
	_leaf.position.x += integrity.update(delta)
	if integrity.remaining == 0:
		# The bottom stays on the threshold as the top falls into the hall.
		# A restored broken door starts at rest, without replaying the fall.
		var t := 1.0 - integrity.recoil / DoorIntegrity.IMPACT_TIME
		var angle := 1.54 * t * (0.48 + 0.52 * t)
		_leaf.rotate_z(-angle * integrity.direction)
		_leaf.position.y += 0.025 * t


func refresh_integrity() -> void:
	_update_leaf(0)
	GameState.interactable_state_changed.emit(interactable_id)


func take_impact(from_left := true) -> bool:
	if not integrity or not integrity.strike(from_left):
		return false
	if integrity.remaining == 0:
		GameState.run_state.outbreak.gate_outward = not from_left
	var chips := preload("res://scripts/outbreak/door_splinters.gd").new()
	_visual_root.add_child(chips)
	chips.scatter(Vector3(_closed_pose.origin.x, 0, 1.27), integrity)
	_update_leaf(0.0)
	GameState.interactable_state_changed.emit(interactable_id)
	return true


func suspend_work() -> void:
	var worker := GameState.get_survivor(active_worker_id) as SurvivorAgent
	if worker and worker.get_active_interactable() == self:
		worker.interrupt_current_task()
	elif is_working():
		cancel_work(active_worker_id)
	_sync_visitor_visuals()
	GameState.interactable_state_changed.emit(interactable_id)
