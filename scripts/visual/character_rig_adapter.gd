class_name CharacterRigAdapter
extends Node3D

## Unified Skeletal Character & Animation Adapter (Mixamo / Blender hot-swap friendly).
## - Loads a rigged `.glb` from `assets/models/characters/` and applies object-space
##   3D charcoal cross-hatching materials (`charcoal_surface.gdshader`).
## - Automatically discovers `Skeleton3D`, `AnimationPlayer`, and the Right Hand bone
##   (supporting both standard `RightHand` and Mixamo `mixamorig:RightHand` / `mixamorig_RightHand`).
## - Creates a `BoneAttachment3D` on the right hand for mounting `.glb` melee weapons.
## - Smoothly transitions between the 9 standard game states:
##   Idle, Walk, Run, Climb, Work, Hide, Sleep, Attack, Downed.

const STANDARD_ANIMS: Array[StringName] = [
	&"Idle",
	&"Walk",
	&"Run",
	&"Climb",
	&"Work",
	&"Hide",
	&"Sleep",
	&"Attack",
	&"Downed",
]

const LOOPING_ANIMS: Dictionary = {
	&"Idle": true,
	&"Walk": true,
	&"Run": true,
	&"Climb": true,
	&"Work": true,
	&"Hide": true,
	&"Sleep": true,
	&"Downed": true,
	&"Attack": false,
}

const ANIM_ALIASES: Dictionary = {
	&"Idle": ["idle", "breathing", "stand", "standing"],
	&"Walk": ["walk", "walking"],
	&"Run": ["run", "running", "sprint"],
	&"Climb": ["climb", "climbing", "ladder"],
	&"Work": ["work", "working", "dig", "digging", "craft", "crafting", "interact"],
	&"Hide": ["hide", "hiding", "crouch", "crouching", "sneak"],
	&"Sleep": ["sleep", "sleeping", "lie", "lying", "rest"],
	&"Attack": ["attack", "slash", "swing", "melee", "strike", "stab"],
	&"Downed": ["downed", "death", "dying", "dead", "prone", "fallen"],
}

const RIGHT_HAND_CANDIDATES: Array[String] = [
	"RightHand",
	"mixamorig:RightHand",
	"mixamorig_RightHand",
	"Hand.R",
	"Hand_R",
	"hand_r",
	"Bip01_R_Hand",
]

var _model_root: Node3D = null
var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _right_hand_attachment: BoneAttachment3D = null
var _weapon_socket: Node3D = null
var _resolved_anims: Dictionary = {} # Logical StringName -> actual AnimationPlayer clip StringName
var _current_state: StringName = &""
var _loaded_path: String = ""


func load_character_glb(res_path: String, color_overrides: Dictionary = {}) -> bool:
	_clear_rig()
	_loaded_path = res_path

	var inst: Node3D = ModelLibrary.instantiate_model(res_path, true, color_overrides, true, 1.42)
	if inst == null:
		return false

	_model_root = inst
	_model_root.name = "CharacterGlb"
	add_child(_model_root)

	_skeleton = _find_skeleton(_model_root)
	_anim_player = _find_animation_player(_model_root)
	_index_animations()
	_setup_right_hand_attachment()

	if has_animation(&"Idle"):
		play_state(&"Idle", 1.0, 0.0)
	return true


func _clear_rig() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_model_root = null
	_skeleton = null
	_anim_player = null
	_right_hand_attachment = null
	_weapon_socket = null
	_resolved_anims.clear()
	_current_state = &""


func has_rig() -> bool:
	return _model_root != null and is_instance_valid(_model_root)


func get_model_root() -> Node3D:
	return _model_root


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_animation_player() -> AnimationPlayer:
	return _anim_player


func get_right_hand_attachment() -> BoneAttachment3D:
	return _right_hand_attachment


func get_weapon_socket() -> Node3D:
	return _weapon_socket


func get_current_state() -> StringName:
	return _current_state


func get_loaded_path() -> String:
	return _loaded_path


func has_animation(logical_name: StringName) -> bool:
	return _resolved_anims.has(logical_name)


func get_resolved_animation_name(logical_name: StringName) -> StringName:
	return _resolved_anims.get(logical_name, &"")


func get_available_logical_animations() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in _resolved_anims.keys():
		out.append(k)
	return out


func play_state(logical_name: StringName, speed_scale: float = 1.0, blend: float = 0.16, force_restart: bool = false) -> bool:
	if _anim_player == null or not is_instance_valid(_anim_player):
		return false
	var target_logical: StringName = logical_name
	if not _resolved_anims.has(target_logical):
		target_logical = &"Idle"
	if not _resolved_anims.has(target_logical):
		return false

	var clip_name: StringName = _resolved_anims[target_logical]
	if not force_restart and _current_state == target_logical and _anim_player.is_playing():
		_anim_player.speed_scale = maxf(speed_scale, 0.15)
		return true

	_current_state = target_logical
	_anim_player.speed_scale = maxf(speed_scale, 0.15)
	if force_restart:
		_anim_player.stop()
		_anim_player.play(clip_name, 0.05)
	else:
		_anim_player.play(clip_name, blend)
	return true


func collect_tint_materials(prefixes: Array[String]) -> Array[Material]:
	if _model_root == null:
		return []
	return ModelLibrary.collect_materials_by_prefixes(_model_root, prefixes)


func find_material(prefix: String) -> Material:
	if _model_root == null:
		return null
	return ModelLibrary.find_material_by_prefix(_model_root, prefix)


func _index_animations() -> void:
	_resolved_anims.clear()
	if _anim_player == null:
		return
	var raw_list: PackedStringArray = _anim_player.get_animation_list()
	if raw_list.is_empty():
		return

	# Match each standard logical animation name by exact match first, then lowercase alias contains
	for std_name in STANDARD_ANIMS:
		var matched: StringName = &""
		var std_lower: String = String(std_name).to_lower()
		for raw in raw_list:
			var r_lower: String = raw.to_lower()
			if r_lower == std_lower or r_lower.ends_with("/" + std_lower):
				matched = StringName(raw)
				break
		if matched == &"":
			var aliases: Array = ANIM_ALIASES.get(std_name, [])
			for raw in raw_list:
				var r_lower: String = raw.to_lower()
				for al in aliases:
					if r_lower.contains(String(al)):
						matched = StringName(raw)
						break
				if matched != &"":
					break
		if matched != &"":
			_resolved_anims[std_name] = matched
			var anim: Animation = _anim_player.get_animation(matched)
			if anim != null:
				var should_loop: bool = bool(LOOPING_ANIMS.get(std_name, true))
				anim.loop_mode = Animation.LOOP_LINEAR if should_loop else Animation.LOOP_NONE


func _setup_right_hand_attachment() -> void:
	if _skeleton == null:
		return
	var bone_name: String = ""
	for cand in RIGHT_HAND_CANDIDATES:
		if _skeleton.find_bone(cand) >= 0:
			bone_name = cand
			break
	if bone_name.is_empty():
		# Fuzzy fallback for custom/Mixamo rigs containing both "right" and "hand"
		for i in range(_skeleton.get_bone_count()):
			var bn: String = _skeleton.get_bone_name(i)
			var bl: String = bn.to_lower()
			if bl.contains("hand") and (bl.contains("right") or bl.ends_with("_r") or bl.ends_with(".r")):
				bone_name = bn
				break
	if bone_name.is_empty():
		return

	_right_hand_attachment = BoneAttachment3D.new()
	_right_hand_attachment.name = "RightHandAttachment"
	_right_hand_attachment.bone_name = bone_name
	_skeleton.add_child(_right_hand_attachment)

	_weapon_socket = Node3D.new()
	_weapon_socket.name = "WeaponSocket"
	# Align weapon grip cleanly in hand palm (pointing forward along character's strike plane)
	_weapon_socket.position = Vector3(0.0, 0.05, 0.02)
	_right_hand_attachment.add_child(_weapon_socket)


static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var s: Skeleton3D = _find_skeleton(c)
		if s != null:
			return s
	return null


static func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var ap: AnimationPlayer = _find_animation_player(c)
		if ap != null:
			return ap
	return null
