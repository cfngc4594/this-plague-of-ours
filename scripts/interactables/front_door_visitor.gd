class_name FrontDoorVisitor
extends InteractableBase

## Daytime shelter front-door knocking interactable + Stage 6 rigged `.glb` exterior visitor figure.
## - Visuals strictly under Visual (exterior visitor figure appears outside the left front door
##   ONLY when a visitor is actively waiting/trading, styled dynamically by visitor type).
## - Clicking sends the selected survivor to the front door to greet Franko / Neighbor / Bruno.

const DOOR_GLB: String = "res://assets/models/props/interior_door.glb"
const VISITOR_GLB: String = "res://assets/models/characters/visitor_trader.glb"

var _visitor_visual: Node3D
var _visitor_rig: CharacterRigAdapter
var _coat_mat: Material
var _accent_mat: Material
var _pack_mesh: MeshInstance3D
var _bob_phase: float = 0.0


func build_front_door(mats: ProceduralMaterials) -> void:
	setup_base(
		ShelterLayoutConfig.FRONT_DOOR_ID,
		"庇护所前门",
		&"front_door",
		ShelterLayoutConfig.FRONT_DOOR_FLOOR,
		ShelterConstants.FRONT_DOOR_ANSWER_DURATION
	)
	position = Vector3(ShelterLayoutConfig.FRONT_DOOR_X, 0.0, ShelterLayoutConfig.FRONT_DOOR_Z)
	bubble_offset = Vector3(-0.25, 1.72, 0.55)

	# Interior front door leaf (.glb with safe fallback)
	var door_inst: Node3D = ModelLibrary.instantiate_model(DOOR_GLB)
	if door_inst != null:
		door_inst.name = "FrontDoorModel"
		door_inst.position = Vector3(-0.20, 0.0, -0.61)
		_visual_root.add_child(door_inst)
	else:
		_add_box(_visual_root, "FrontDoorLeaf", Vector3(0.10, 2.24, 1.24), Vector3(-0.20, 1.12, 0.0), mats.door_mat)
		_add_box(_visual_root, "FrontDoorKnob", Vector3(0.08, 0.08, 0.14), Vector3(-0.12, 1.02, 0.36), mats.metal_ladder)

	# Exterior visitor silhouette standing outside on the front porch (X = -9.45 -> local X = -1.10)
	_visitor_visual = Node3D.new()
	_visitor_visual.name = "VisitorVisual"
	_visitor_visual.position = Vector3(ShelterLayoutConfig.FRONT_VISITOR_X - ShelterLayoutConfig.FRONT_DOOR_X, 0.0, 0.0)
	_visual_root.add_child(_visitor_visual)

	_visitor_rig = CharacterRigAdapter.new()
	_visitor_rig.name = "VisitorRig"
	# Face +X (toward shelter front door)
	_visitor_rig.rotation.y = PI * 0.5
	_visitor_visual.add_child(_visitor_rig)

	if _visitor_rig.load_character_glb(VISITOR_GLB, {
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
	if _visitor_visual != null and _visitor_visual.visible and _visitor_rig == null:
		_bob_phase += delta * 2.4
		_visitor_visual.position.y = absf(sin(_bob_phase)) * 0.025


func can_interact() -> bool:
	return not is_destroyed and GameState.has_active_front_door_visitor()


func should_show_bubble() -> bool:
	return can_interact()


func has_urgent_alert() -> bool:
	return can_interact()


func opens_modal_directly() -> bool:
	# If Franko was already greeted once today, clicking re-opens the Trade Panel directly!
	if not can_interact() or GameState.run_state == null:
		return false
	var vs: Dictionary = GameState.run_state.visitor_state
	return String(vs.get("event_id", "")) == "trader_franko" and String(vs.get("status", "")) == "answered"


func open_modal() -> void:
	if opens_modal_directly():
		GameState.trade_panel_requested.emit()


func get_interaction_stand_point(_from_pos: Vector3) -> Vector3:
	return Vector3(ShelterLayoutConfig.WALKABLE_X_MIN + 0.12, 0.0, ShelterConstants.PLAY_Z)


func get_work_status_text() -> String:
	return "前往前门接待"


func get_action_tooltip() -> String:
	var vname: String = GameState.get_active_visitor_display_name()
	if opens_modal_directly():
		return "继续与 %s 以物易物" % vname
	return "开门接待：%s（敲门中）" % vname


func get_icon_variant() -> StringName:
	if GameState.run_state != null and String(GameState.run_state.visitor_state.get("event_id", "")) == "trader_franko":
		return &"trade"
	return &"visitor_knock"


func complete_work(survivor_id: StringName) -> void:
	work_progress = 0.0
	GameState.answer_front_door(survivor_id)
	GameState.interactable_state_changed.emit(interactable_id)
