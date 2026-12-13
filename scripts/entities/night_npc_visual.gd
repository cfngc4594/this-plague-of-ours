class_name NightNpcVisual
extends Node3D

## Stage 6 Skeletal Character Visual for Night Scavenging NPCs (strictly 1.75m tall).
## - Loads `npc_raider.glb` (hostile armed raiders) or `npc_squatter.glb` (cautious squatters)
##   via `CharacterRigAdapter` with zero extra dynamic lights (GL Compatibility safe).
## - Mounts real `.glb` melee weapons (`weapon_crowbar.glb`, `weapon_knife.glb`, `weapon_shovel.glb`)
##   precisely onto the right-hand `BoneAttachment3D`.
## - Supports smooth skeletal transitions (Idle, Walk, Run, Climb, Attack, Downed) + red hit flash.

@export_file("*.glb") var squatter_model := "res://assets/models/characters/npc_squatter.glb"

const Passage := preload("res://scripts/visual/traversal_geometry.gd")

const WEAPON_GLB_MAP: Dictionary = {
	&"knife": "res://assets/models/props/weapon_knife.glb",
	&"crowbar": "res://assets/models/props/weapon_crowbar.glb",
	&"shovel": "res://assets/models/props/weapon_shovel.glb",
}

var _rig_root: Node3D
var _rig_adapter: CharacterRigAdapter
var _use_skeletal_rig: bool = false

# Fallback greybox pivots (used strictly if .glb is missing)
var _body_pivot: Node3D
var _head_pivot: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D

var _weapon_mount: Node3D
var _tint_mats: Array[Material] = []
var _base_colors: Array[Color] = []

var _anim_phase: float = 0.0
var _current_yaw: float = -PI * 0.5
var _hit_flash_timer: float = 0.0
var _attack_swing_timer: float = 0.0
var _swing_clip := &"Attack"


func build(coat_color: Color, accent_color: Color, faction: StringName, weapon_id: StringName) -> void:
	_rig_root = $RigRoot
	_rig_adapter = $RigRoot/RigAdapter
	var glb_path := squatter_model if faction == &"cautious" else _rig_adapter.model_path
	var overrides: Dictionary = {
		"Char_Coat": coat_color,
		"Char_Accent": accent_color,
		"Char_Pants": coat_color.darkened(0.38),
	}
	if _rig_adapter.load_character_glb(glb_path, overrides):
		_use_skeletal_rig = true
		_tint_mats = _rig_adapter.collect_tint_materials(["Char_Skin", "Char_Coat", "Char_Accent"])
		for m in _tint_mats:
			_base_colors.append(ProceduralMaterials.get_material_albedo(m))
		var hand_socket: Node3D = _rig_adapter.get_weapon_socket()
		_weapon_mount = hand_socket if hand_socket != null else $RigRoot/FallbackSocket
		_build_weapon_prop(weapon_id)
	else:
		_rig_adapter.queue_free()
		_rig_adapter = null
		_build_fallback_greybox(coat_color, accent_color, faction, weapon_id)


func get_rig_adapter() -> CharacterRigAdapter:
	return _rig_adapter


func is_using_skeletal_rig() -> bool:
	return _use_skeletal_rig


func _build_fallback_greybox(coat_color: Color, accent_color: Color, faction: StringName, weapon_id: StringName) -> void:
	var skin_mat := _mat(Color(0.64, 0.54, 0.48), 0.80)
	var coat_mat := _mat(coat_color, 0.88)
	var pants_mat := _mat(coat_color.darkened(0.38), 0.92)
	var boot_mat := _mat(Color(0.09, 0.09, 0.10), 0.86)
	var accent_mat := _mat(accent_color, 0.82)
	var helm_mat := _mat(Color(0.16, 0.16, 0.17), 0.86)

	_tint_mats = [skin_mat, coat_mat, accent_mat]
	for m in _tint_mats:
		_base_colors.append(ProceduralMaterials.get_material_albedo(m))

	_leg_l = _create_limb(_rig_root, "LegL", Vector3(0.105, 0.86, 0.0), Vector3(0.135, 0.82, 0.14), pants_mat, boot_mat)
	_leg_r = _create_limb(_rig_root, "LegR", Vector3(-0.105, 0.86, 0.0), Vector3(0.135, 0.82, 0.14), pants_mat, boot_mat)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position = Vector3(0.0, 0.86, 0.0)
	_rig_root.add_child(_body_pivot)

	var torso_w: float = 0.40 if faction == &"hostile" else 0.36
	_add_box(_body_pivot, "Torso", Vector3(torso_w, 0.56, 0.24), Vector3(0.0, 0.29, 0.0), coat_mat)
	_add_box(_body_pivot, "FactionBand", Vector3(torso_w + 0.02, 0.12, 0.26), Vector3(0.0, 0.48, 0.01), accent_mat)
	_add_box(_body_pivot, "RearPack", Vector3(0.26, 0.34, 0.14), Vector3(0.0, 0.30, -0.17), boot_mat)

	_arm_l = _create_arm(_body_pivot, "ArmL", Vector3(0.24, 0.52, 0.0), coat_mat, skin_mat)
	_arm_r = _create_arm(_body_pivot, "ArmR", Vector3(-0.24, 0.52, 0.0), coat_mat, skin_mat)

	_weapon_mount = Node3D.new()
	_weapon_mount.name = "WeaponMount"
	_weapon_mount.position = Vector3(0.0, -0.50, 0.06)
	_arm_r.add_child(_weapon_mount)
	_build_weapon_prop(weapon_id)

	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.0, 0.58, 0.0)
	_body_pivot.add_child(_head_pivot)

	_add_box(_head_pivot, "Head", Vector3(0.21, 0.27, 0.22), Vector3(0.0, 0.16, 0.0), skin_mat)
	_add_box(_head_pivot, "CapCrown", Vector3(0.24, 0.12, 0.26), Vector3(0.0, 0.27, 0.01), helm_mat)


func _build_weapon_prop(weapon_id: StringName) -> void:
	if _weapon_mount == null:
		return
	var glb_path: String = String(WEAPON_GLB_MAP.get(weapon_id, ""))
	if not glb_path.is_empty():
		var w_inst: Node3D = ModelLibrary.instantiate_model(glb_path, true, {}, true, 1.8)
		if w_inst != null:
			w_inst.name = "NpcWeapon_%s" % String(weapon_id)
			_weapon_mount.add_child(w_inst)
			return

	var steel := _mat(Color(0.68, 0.70, 0.74), 0.36)
	steel.metallic = 0.65
	var iron := _mat(Color(0.28, 0.25, 0.24), 0.56)
	iron.metallic = 0.45
	var wood := _mat(Color(0.30, 0.21, 0.14), 0.85)
	match weapon_id:
		&"knife":
			_add_box(_weapon_mount, "Handle", Vector3(0.035, 0.04, 0.13), Vector3(0.0, 0.0, 0.04), wood)
			_add_box(_weapon_mount, "Blade", Vector3(0.024, 0.048, 0.28), Vector3(0.0, 0.005, 0.23), steel)
		&"crowbar":
			_add_box(_weapon_mount, "Shaft", Vector3(0.04, 0.04, 0.58), Vector3(0.0, 0.0, 0.24), iron)
			_add_box(_weapon_mount, "Hook", Vector3(0.04, 0.12, 0.05), Vector3(0.0, -0.05, 0.52), iron)
		&"shovel":
			_add_box(_weapon_mount, "Shaft", Vector3(0.04, 0.04, 0.76), Vector3(0.0, 0.0, 0.28), wood)
			_add_box(_weapon_mount, "Spade", Vector3(0.18, 0.025, 0.24), Vector3(0.0, 0.0, 0.72), steel)


func trigger_hit_flash() -> void:
	_hit_flash_timer = 0.22


func trigger_attack_swing(door := false) -> void:
	_swing_clip = &"Batter" if door else &"Attack"
	_attack_swing_timer = 0.64 if door else 0.50
	if _use_skeletal_rig and _rig_adapter != null:
		_rig_adapter.play_state(_swing_clip, 1.10, 0.05, true)


func snap_facing(facing_x: float) -> void:
	_current_yaw = PI * 0.5 if facing_x >= 0.0 else -PI * 0.5
	if _rig_root != null:
		_rig_root.rotation.y = _current_yaw


func snap_downed_pose() -> void:
	if _rig_root == null:
		return
	if _use_skeletal_rig and _rig_adapter != null:
		_rig_adapter.play_state(&"Downed", 1.0, 0.0, true)
		return
	_rig_root.rotation.z = PI * 0.48
	_rig_root.position.y = 0.16
	if _body_pivot != null:
		_body_pivot.position.y = 0.86
		_body_pivot.rotation.x = 0.0


func update_animation(
	delta: float, mode: StringName, facing_x: float, is_running: bool,
	segment: NavGraph.PathSegment = null, bite_progress := -1.0
) -> void:
	if _rig_root == null:
		return

	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(_hit_flash_timer - delta, 0.0)
		var f: float = _hit_flash_timer / 0.22
		for i in range(_tint_mats.size()):
			ProceduralMaterials.set_material_albedo(_tint_mats[i], _base_colors[i].lerp(Color(0.95, 0.26, 0.18), f * 0.75))
	elif not _tint_mats.is_empty():
		for i in range(_tint_mats.size()):
			if ProceduralMaterials.get_material_albedo(_tint_mats[i]) != _base_colors[i]:
				ProceduralMaterials.set_material_albedo(_tint_mats[i], _base_colors[i])

	if _attack_swing_timer > 0.0:
		_attack_swing_timer = maxf(_attack_swing_timer - delta, 0.0)

	var t_lerp: float = clampf(delta * 12.0, 0.0, 1.0)
	var target_yaw := PI * 0.5 if facing_x >= 0.0 else -PI * 0.5
	if mode == &"ladder":
		target_yaw = Passage.LADDER_YAW
	if mode != &"downed":
		_current_yaw = CharacterRigAdapter.turn(_current_yaw, target_yaw, delta)
		_rig_root.rotation.y = _current_yaw
	if _use_skeletal_rig and _rig_adapter != null:
		_rig_root.position = _rig_adapter.update_traversal(delta, mode, global_position, segment,
			0.0, angle_difference(_current_yaw, target_yaw))
	if mode == &"downed":
		if _use_skeletal_rig and _rig_adapter != null:
			_rig_adapter.play_state(&"Downed", 1.0, 0.15)
		else:
			_rig_root.rotation.z = lerpf(_rig_root.rotation.z, PI * 0.48, t_lerp)
			_rig_root.position.y = lerpf(_rig_root.position.y, 0.16, t_lerp)
		return

	_rig_root.rotation.z = lerpf(_rig_root.rotation.z, 0.0, t_lerp)
	if not _use_skeletal_rig:
		_rig_root.position.y = lerpf(_rig_root.position.y, 0.0, t_lerp)

	if _use_skeletal_rig and _rig_adapter != null:
		if bite_progress >= 0.0 and _rig_adapter.sample_pose(&"Bite", bite_progress):
			_attack_swing_timer = 0.0
			return
		if mode == &"Stagger":
			_attack_swing_timer = 0.0
		if _attack_swing_timer > 0.0:
			_rig_adapter.play_state(_swing_clip, 1.10, 0.06)
			return
		match mode:
			&"Listen", &"Brace", &"Stagger":
				_rig_adapter.play_state(mode, 1.0, 0.1)
			&"idle":
				_rig_adapter.play_state(&"Idle", 0.92, 0.18)
			&"alert", &"combat":
				_rig_adapter.play_state(&"Idle", 1.30, 0.12)
			&"walk", &"run":
				_rig_adapter.play_stride(mode == &"run", 1.10 if is_running else 0.95)
			&"stair", &"jump", &"drop":
				var base := _rig_adapter.traversal_base_clip(&"Run" if is_running else &"Walk")
				_rig_adapter.play_state(base, 0.92, 0.14)
			&"ladder", &"mantle":
				_rig_adapter.play_state(_rig_adapter.traversal_base_clip(), 1.15 if is_running else 0.88, 0.14)
			_:
				_rig_adapter.play_state(&"Idle", 1.0, 0.18)
		return

	# Fallback greybox animation
	if _body_pivot == null:
		return
	match mode:
		&"idle", &"alert", &"combat":
			_anim_phase += delta * 2.5
			_body_pivot.position.y = lerpf(_body_pivot.position.y, 0.86 + sin(_anim_phase) * 0.012, t_lerp)
		&"walk", &"run", &"stair":
			var freq: float = 9.5 if is_running else 5.8
			var swing: float = 0.68 if is_running else 0.40
			_anim_phase += delta * freq
			var s: float = sin(_anim_phase)
			_leg_l.rotation.x = s * swing
			_leg_r.rotation.x = -s * swing
		&"ladder":
			_anim_phase += delta * 6.0
			var s: float = sin(_anim_phase)
			_arm_l.rotation.x = -2.2 + s * 0.52
			_arm_r.rotation.x = -2.2 - s * 0.52


static func _create_limb(parent: Node3D, limb_name: String, pivot_pos: Vector3, size: Vector3, mat: Material, boot_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = limb_name
	pivot.position = pivot_pos
	parent.add_child(pivot)
	_add_box(pivot, "Shaft", size, Vector3(0.0, -size.y * 0.5, 0.0), mat)
	_add_box(pivot, "Boot", Vector3(size.x + 0.01, 0.11, size.z + 0.07), Vector3(0.0, -size.y + 0.02, 0.03), boot_mat)
	return pivot


static func _create_arm(parent: Node3D, arm_name: String, pivot_pos: Vector3, coat_mat: Material, skin_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = arm_name
	pivot.position = pivot_pos
	parent.add_child(pivot)
	_add_box(pivot, "Sleeve", Vector3(0.11, 0.46, 0.11), Vector3(0.0, -0.23, 0.0), coat_mat)
	_add_box(pivot, "Hand", Vector3(0.085, 0.12, 0.085), Vector3(0.0, -0.50, 0.0), skin_mat)
	return pivot


static func _add_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m
