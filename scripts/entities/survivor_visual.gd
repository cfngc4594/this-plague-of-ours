class_name SurvivorVisual
extends Node3D

## Stage 6 Skeletal Character Visual for Survivors (strictly 1.75m tall, feet at Y = 0).
## - Loads rigged low-poly `.glb` from `assets/models/characters/` via `CharacterRigAdapter`
##   (100% Mixamo hot-swap friendly; safely falls back to procedural greybox if `.glb` is absent).
## - Plays smooth skeletal animations (Idle, Walk, Run, Climb, Work, Hide, Sleep, Attack, Downed)
##   and dynamically slows stride & adds weary posture slouch when fatigued or injured.
## - Mounts real `.glb` melee weapons (`weapon_knife.glb`, `weapon_crowbar.glb`, `weapon_shovel.glb`)
##   precisely onto the right-hand `BoneAttachment3D`.

const CHARACTER_GLB_MAP: Dictionary = {
	&"pavle": "res://assets/models/characters/survivor_pavle.glb",
	&"katia": "res://assets/models/characters/survivor_katia.glb",
	&"bruno": "res://assets/models/characters/survivor_bruno.glb",
}
const DEFAULT_CHARACTER_GLB: String = "res://assets/models/characters/survivor_pavle.glb"

const WEAPON_GLB_MAP: Dictionary = {
	&"knife": "res://assets/models/props/weapon_knife.glb",
	&"crowbar": "res://assets/models/props/weapon_crowbar.glb",
	&"shovel": "res://assets/models/props/weapon_shovel.glb",
}

var _rig_root: Node3D
var _rig_adapter: CharacterRigAdapter
var _use_skeletal_rig: bool = false
var _travel_pack: MeshInstance3D

# Fallback greybox pivots (used strictly if .glb is missing)
var _body_pivot: Node3D
var _head_pivot: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D

var _weapon_mount: Node3D
var _weapon_meshes: Dictionary = {} # StringName -> Node3D
var _selection_ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _night_fill_light: OmniLight3D
var _silhouette_mats: Array[Material] = []

var _anim_phase: float = 0.0
var _current_yaw: float = PI * 0.5
var _is_hidden_in_shadow: bool = false
var _night_boost_enabled: bool = false
var _attack_swing_timer: float = 0.0
var _attack_was_backstab: bool = false
var _in_combat_stance: bool = false
var _equipped_weapon_id: StringName = &"fists"


func build(coat_color: Color, accent_color: Color, survivor_id: StringName = &"") -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_silhouette_mats.clear()
	_weapon_meshes.clear()
	_night_fill_light = null
	_travel_pack = null
	_rig_adapter = null
	_use_skeletal_rig = false

	# Ground selection ring (bright warm-white ring when active survivor)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(0.95, 0.92, 0.84, 0.78)
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_selection_ring = MeshInstance3D.new()
	_selection_ring.name = "SelectionRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.30
	torus.outer_radius = 0.37
	torus.rings = 24
	torus.ring_segments = 6
	_selection_ring.mesh = torus
	_selection_ring.material_override = _ring_mat
	_selection_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_selection_ring.position = Vector3(0.0, 0.025, 0.0)
	_selection_ring.scale = Vector3(1.0, 0.25, 1.0)
	add_child(_selection_ring)

	# Rig root rotates around Y so +Z local is the survivor's forward direction
	_rig_root = Node3D.new()
	_rig_root.name = "RigRoot"
	add_child(_rig_root)

	var glb_path: String = String(CHARACTER_GLB_MAP.get(survivor_id, DEFAULT_CHARACTER_GLB))
	_rig_adapter = CharacterRigAdapter.new()
	_rig_adapter.name = "RigAdapter"
	_rig_root.add_child(_rig_adapter)

	var overrides: Dictionary = {
		"Char_Coat": coat_color,
		"Char_Accent": accent_color,
		"Char_Pants": coat_color.darkened(0.38),
	}
	if _rig_adapter.load_character_glb(glb_path, overrides):
		_use_skeletal_rig = true
		# The pack shares the character's skeleton and is only worn on outings.
		# A replacement rig can omit it.
		_travel_pack = _rig_adapter.find_child("TravelPack", true, false) as MeshInstance3D
		if _travel_pack != null:
			_travel_pack.visible = _night_boost_enabled
		_silhouette_mats = _rig_adapter.collect_tint_materials(["Char_Skin", "Char_Coat", "Char_Accent"])
		var hand_socket: Node3D = _rig_adapter.get_weapon_socket()
		if hand_socket != null:
			_weapon_mount = hand_socket
		else:
			_weapon_mount = Node3D.new()
			_weapon_mount.name = "WeaponMount"
			_weapon_mount.position = Vector3(-0.22, 0.84, 0.08)
			_rig_root.add_child(_weapon_mount)
		_build_weapon_props()
	else:
		_rig_adapter.queue_free()
		_rig_adapter = null
		_build_fallback_greybox(coat_color, accent_color)


func get_rig_adapter() -> CharacterRigAdapter:
	return _rig_adapter


func is_using_skeletal_rig() -> bool:
	return _use_skeletal_rig


func _build_fallback_greybox(coat_color: Color, accent_color: Color) -> void:
	var skin_mat := _mat(Color(0.68, 0.58, 0.51), 0.78)
	var coat_mat := _mat(coat_color, 0.88)
	var pants_mat := _mat(coat_color.darkened(0.35), 0.92)
	var boot_mat := _mat(Color(0.11, 0.10, 0.10), 0.86)
	var accent_mat := _mat(accent_color, 0.84)
	var hair_mat := _mat(Color(0.14, 0.12, 0.11), 0.90)
	_silhouette_mats = [skin_mat, coat_mat, accent_mat]

	_leg_l = _create_limb(_rig_root, "LegL", Vector3(0.10, 0.86, 0.0), Vector3(0.13, 0.82, 0.14), pants_mat, boot_mat)
	_leg_r = _create_limb(_rig_root, "LegR", Vector3(-0.10, 0.86, 0.0), Vector3(0.13, 0.82, 0.14), pants_mat, boot_mat)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position = Vector3(0.0, 0.86, 0.0)
	_rig_root.add_child(_body_pivot)

	_add_box(_body_pivot, "Torso", Vector3(0.36, 0.56, 0.22), Vector3(0.0, 0.29, 0.0), coat_mat)
	_add_box(_body_pivot, "Scarf", Vector3(0.30, 0.11, 0.25), Vector3(0.0, 0.54, 0.02), accent_mat)
	_add_box(_body_pivot, "Backpack", Vector3(0.28, 0.36, 0.14), Vector3(0.0, 0.32, -0.16), boot_mat)

	_arm_l = _create_arm(_body_pivot, "ArmL", Vector3(0.23, 0.52, 0.0), coat_mat, skin_mat)
	_arm_r = _create_arm(_body_pivot, "ArmR", Vector3(-0.23, 0.52, 0.0), coat_mat, skin_mat)

	_weapon_mount = Node3D.new()
	_weapon_mount.name = "WeaponMount"
	_weapon_mount.position = Vector3(0.0, -0.50, 0.06)
	_arm_r.add_child(_weapon_mount)
	_build_weapon_props()

	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.0, 0.58, 0.0)
	_body_pivot.add_child(_head_pivot)

	_add_box(_head_pivot, "Head", Vector3(0.21, 0.27, 0.22), Vector3(0.0, 0.16, 0.0), skin_mat)
	_add_box(_head_pivot, "Hair", Vector3(0.225, 0.10, 0.235), Vector3(0.0, 0.26, -0.015), hair_mat)
	_add_box(_head_pivot, "NoseCue", Vector3(0.05, 0.07, 0.06), Vector3(0.0, 0.16, 0.125), skin_mat)


func set_selected(selected: bool) -> void:
	if _selection_ring != null:
		_selection_ring.visible = selected


## Adds a soft local moonlit fill light and gentle silhouette lift strictly during Night Scavenging
## so the player's survivor stays unmistakably readable on dark streets and unlit rooms.
func set_night_visibility_boost(enabled: bool) -> void:
	_night_boost_enabled = enabled
	if _travel_pack != null:
		_travel_pack.visible = enabled
	_apply_night_visibility_style()


func set_hidden_in_shadow(hidden: bool) -> void:
	_is_hidden_in_shadow = hidden
	_apply_night_visibility_style()


func _apply_night_visibility_style() -> void:
	var lit_boost: bool = _night_boost_enabled and not _is_hidden_in_shadow
	for m in _silhouette_mats:
		if m == null:
			continue
		if lit_boost:
			var base_c: Color = ProceduralMaterials.get_material_albedo(m)
			ProceduralMaterials.set_material_emission(m, base_c.lerp(Color(0.76, 0.84, 0.90), 0.25), 0.16)
		else:
			ProceduralMaterials.set_material_emission(m, Color.BLACK, 0.0)
	if _night_boost_enabled:
		if _night_fill_light == null or not is_instance_valid(_night_fill_light):
			_night_fill_light = OmniLight3D.new()
			_night_fill_light.name = "NightHeroFillLight"
			_night_fill_light.position = Vector3(0.0, 1.38, 1.05)
			_night_fill_light.light_color = Color(0.84, 0.92, 0.96)
			_night_fill_light.light_energy = 0.78
			_night_fill_light.omni_range = 4.6
			_night_fill_light.omni_attenuation = 1.55
			_night_fill_light.shadow_enabled = false
			add_child(_night_fill_light)
		_night_fill_light.visible = true
		_night_fill_light.light_energy = 0.16 if _is_hidden_in_shadow else 0.78
	elif is_instance_valid(_night_fill_light):
		_night_fill_light.visible = false
	if _ring_mat != null:
		if _is_hidden_in_shadow:
			_ring_mat.albedo_color = Color(0.45, 0.56, 0.68, 0.42)
		elif _in_combat_stance:
			_ring_mat.albedo_color = Color(0.94, 0.42, 0.16, 0.88)
		else:
			_ring_mat.albedo_color = Color(0.95, 0.92, 0.84, 0.78)


func set_weapon_visual(weapon_id: StringName, in_combat: bool) -> void:
	_equipped_weapon_id = weapon_id
	_in_combat_stance = in_combat
	for wid in _weapon_meshes.keys():
		var node: Node3D = _weapon_meshes[wid]
		if is_instance_valid(node):
			node.visible = in_combat and (wid == weapon_id)
	_apply_night_visibility_style()


func trigger_attack_swing(is_backstab: bool = false) -> void:
	_attack_swing_timer = 0.52
	_attack_was_backstab = is_backstab
	if _use_skeletal_rig and _rig_adapter != null:
		_rig_adapter.play_state(&"Attack", 1.25 if is_backstab else 1.05, 0.05, true)


func _build_weapon_props() -> void:
	_weapon_meshes.clear()
	if _weapon_mount == null:
		return

	var steel_mat := _mat(Color(0.70, 0.72, 0.75), 0.35)
	steel_mat.metallic = 0.65
	var dark_iron := _mat(Color(0.28, 0.24, 0.23), 0.55)
	dark_iron.metallic = 0.50
	var wood_handle := _mat(Color(0.32, 0.22, 0.14), 0.85)

	for wid in [&"knife", &"crowbar", &"shovel"]:
		var glb_path: String = String(WEAPON_GLB_MAP.get(wid, ""))
		var w_inst: Node3D = ModelLibrary.instantiate_model(glb_path, true, {}, true, 1.8)
		if w_inst != null:
			w_inst.name = "Weapon_%s" % String(wid)
			w_inst.visible = false
			_weapon_mount.add_child(w_inst)
			_weapon_meshes[wid] = w_inst
			continue

		# Safe fallback procedural weapon if .glb missing
		var root := Node3D.new()
		root.name = "Weapon_%s" % String(wid)
		match wid:
			&"knife":
				_add_box(root, "Handle", Vector3(0.035, 0.04, 0.13), Vector3(0.0, 0.0, 0.04), wood_handle)
				_add_box(root, "Blade", Vector3(0.022, 0.045, 0.26), Vector3(0.0, 0.005, 0.22), steel_mat)
			&"crowbar":
				_add_box(root, "Shaft", Vector3(0.038, 0.038, 0.58), Vector3(0.0, 0.0, 0.24), dark_iron)
				_add_box(root, "Hook", Vector3(0.04, 0.12, 0.05), Vector3(0.0, -0.05, 0.52), dark_iron)
			&"shovel":
				_add_box(root, "Shaft", Vector3(0.04, 0.04, 0.78), Vector3(0.0, 0.0, 0.28), wood_handle)
				_add_box(root, "Spade", Vector3(0.18, 0.025, 0.24), Vector3(0.0, 0.0, 0.74), steel_mat)
		root.visible = false
		_weapon_mount.add_child(root)
		_weapon_meshes[wid] = root


## Visual adapter method called every frame by SurvivorAgent.
## `weariness` in [0..1] dynamically slows stride frequency and adds subtle fatigued hunch!
func update_animation(
	delta: float,
	mode: StringName,
	facing_x: float,
	is_running: bool,
	weariness: float = 0.0
) -> void:
	if _rig_root == null:
		return

	# Target orientation: +X facing => yaw +PI/2, -X facing => yaw -PI/2, ladder/back work => face -Z (PI)
	var target_yaw: float = PI * 0.5 if facing_x >= 0.0 else -PI * 0.5
	if mode == &"ladder" or mode == &"work_back":
		target_yaw = PI

	_current_yaw = lerp_angle(_current_yaw, target_yaw, clampf(delta * 14.0, 0.0, 1.0))
	_rig_root.rotation.y = _current_yaw

	var t_lerp: float = clampf(delta * 12.0, 0.0, 1.0)
	if _attack_swing_timer > 0.0:
		_attack_swing_timer = maxf(_attack_swing_timer - delta, 0.0)

	var target_z: float = -0.96 if (_is_hidden_in_shadow or mode == &"hide") else 0.0
	_rig_root.position.z = lerpf(_rig_root.position.z, target_z, t_lerp)

	if _use_skeletal_rig and _rig_adapter != null:
		_update_skeletal_animation(delta, mode, is_running, weariness, t_lerp)
	else:
		_update_fallback_animation(delta, mode, is_running, t_lerp)


func _update_skeletal_animation(
	_delta: float,
	mode: StringName,
	is_running: bool,
	weariness: float,
	t_lerp: float
) -> void:
	var w: float = clampf(weariness, 0.0, 1.0)
	var cadence: float = lerpf(1.0, 0.66, w)

	# Subtle weary forward slouch when exhausted/wounded (reset during sleep/downed)
	var target_slouch: float = w * 0.11 if (mode != &"sleep" and mode != &"downed" and mode != &"hide") else 0.0
	_rig_adapter.rotation.x = lerpf(_rig_adapter.rotation.x, target_slouch, t_lerp)
	_rig_root.rotation.z = lerpf(_rig_root.rotation.z, 0.0, t_lerp)
	_rig_root.position.y = lerpf(_rig_root.position.y, 0.0, t_lerp)

	if _attack_swing_timer > 0.0:
		_rig_adapter.play_state(&"Attack", 1.25 if _attack_was_backstab else 1.05, 0.06)
		return

	match mode:
		&"idle":
			_rig_adapter.play_state(&"Idle", lerpf(1.0, 0.80, w), 0.18)
		&"hide", &"peek":
			_rig_adapter.play_state(&"Hide", 0.95, 0.16)
		&"combat":
			_rig_adapter.play_state(&"Idle", 1.25, 0.12)
		&"walk":
			_rig_adapter.play_state(&"Walk", 1.08 * cadence, 0.14)
		&"run":
			_rig_adapter.play_state(&"Run", 1.12 * cadence, 0.12)
		&"stair":
			var st_anim: StringName = &"Run" if is_running else &"Walk"
			_rig_adapter.play_state(st_anim, (0.95 if is_running else 0.88) * cadence, 0.14)
		&"ladder":
			_rig_adapter.play_state(&"Climb", (1.28 if is_running else 0.92) * cadence, 0.14)
		&"work", &"work_back":
			_rig_adapter.play_state(&"Work", 1.05 * cadence, 0.15)
		&"sleep":
			_rig_adapter.play_state(&"Sleep", 0.85, 0.22)
		&"downed":
			_rig_adapter.play_state(&"Downed", 1.0, 0.12)
		_:
			_rig_adapter.play_state(&"Idle", 1.0, 0.18)


func _update_fallback_animation(delta: float, mode: StringName, is_running: bool, t_lerp: float) -> void:
	if _body_pivot == null:
		return
	match mode:
		&"idle":
			_anim_phase += delta * 2.1
			var breath: float = sin(_anim_phase) * 0.012
			_body_pivot.position.y = lerpf(_body_pivot.position.y, (0.83 if _in_combat_stance else 0.86) + breath, t_lerp)
			_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.12 if _in_combat_stance else 0.0, t_lerp)
			_leg_l.rotation.x = lerpf(_leg_l.rotation.x, -0.14 if _in_combat_stance else 0.0, t_lerp)
			_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.16 if _in_combat_stance else 0.0, t_lerp)
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.62 if _in_combat_stance else 0.04, t_lerp)
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.88 if _in_combat_stance else -0.04, t_lerp)
		&"hide", &"peek":
			_anim_phase += delta * 1.6
			_body_pivot.position.y = lerpf(_body_pivot.position.y, 0.68, t_lerp)
			_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.36, t_lerp)
		&"walk", &"run", &"stair":
			var freq: float = 10.5 if is_running else 6.2
			var swing: float = 0.72 if is_running else 0.42
			_anim_phase += delta * freq
			var s: float = sin(_anim_phase)
			_body_pivot.position.y = lerpf(_body_pivot.position.y, 0.86 + absf(cos(_anim_phase)) * 0.03, t_lerp)
			_leg_l.rotation.x = s * swing
			_leg_r.rotation.x = -s * swing
			_arm_l.rotation.x = -s * swing * 0.85
			_arm_r.rotation.x = s * swing * 0.85
		&"ladder":
			_anim_phase += delta * (8.2 if is_running else 5.6)
			var s: float = sin(_anim_phase)
			_arm_l.rotation.x = -2.25 + s * 0.55
			_arm_r.rotation.x = -2.25 - s * 0.55
		&"work", &"work_back":
			_anim_phase += delta * 7.5
			var s: float = sin(_anim_phase)
			_arm_l.rotation.x = -0.85 + s * 0.35
			_arm_r.rotation.x = -0.85 - s * 0.35
		&"sleep":
			_rig_root.rotation.z = lerpf(_rig_root.rotation.z, PI * 0.42, t_lerp)
			_rig_root.position.y = lerpf(_rig_root.position.y, 0.46, t_lerp)
	if mode != &"sleep":
		_rig_root.rotation.z = lerpf(_rig_root.rotation.z, 0.0, t_lerp)
		_rig_root.position.y = lerpf(_rig_root.position.y, 0.0, t_lerp)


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
	_add_box(pivot, "Sleeve", Vector3(0.105, 0.46, 0.105), Vector3(0.0, -0.23, 0.0), coat_mat)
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
