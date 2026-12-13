@tool
class_name CharacterRigAdapter
extends ModelMount

## Unified Skeletal Character & Animation Adapter (Mixamo / Blender hot-swap friendly).
## - Loads a rigged `.glb` from `assets/models/characters/` and applies object-space
##   3D charcoal cross-hatching materials (`charcoal_surface.gdshader`).
## - Automatically discovers `Skeleton3D`, `AnimationPlayer`, and the Right Hand bone
##   (supporting both standard `RightHand` and Mixamo `mixamorig:RightHand` / `mixamorig_RightHand`).
## - Creates a `BoneAttachment3D` on the right hand for mounting `.glb` melee weapons.
## - Smoothly transitions between the 9 standard game states:
##   Idle, Walk, Run, Climb, Work, Hide, Sleep, Attack, Downed.

const TraversalPose := preload("res://scripts/visual/traversal_pose.gd")

## Distance covered by one left-to-left cycle in generate_characters.py.
const WALK_CYCLE := 1.65 / 1.08
const RUN_CYCLE := 3.55 / 1.68
signal foot_planted(running: bool)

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

const OPTIONAL_ANIMS: Array[StringName] = [&"Listen", &"Brace", &"Batter", &"Stagger", &"Turn", &"Bite"]

const LOOPING_ANIMS: Dictionary = {
	&"Batter": false,
	&"Turn": false,
	&"Bite": false,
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

var _traversal: TraversalPose
var _phase := 0.125
var _travel := 0.0
var _last_x := INF
var _skeleton: Skeleton3D = null
var _head_bone := -1
var _head_in_rig := Vector3.UP * 1.52
var _anim_player: AnimationPlayer = null
var _right_hand_attachment: BoneAttachment3D = null
var _weapon_socket: Node3D = null
var _resolved_anims: Dictionary = {} # Logical StringName -> actual AnimationPlayer clip StringName
var _current_state: StringName = &""
var _loaded_path: String = ""


func load_character_glb(res_path: String, color_overrides: Dictionary = {}) -> bool:
	_clear_animation_bindings()
	_loaded_path = res_path

	_set_model(ModelLibrary.instantiate_model(res_path, true, color_overrides, cast_shadows, 1.42))
	if _model_root == null:
		return false

	_model_root.name = "CharacterGlb"
	_skeleton = _find_skeleton(_model_root)
	_anim_player = _find_animation_player(_model_root)
	_index_animations()
	if _skeleton != null and not Engine.is_editor_hint():
		_head_bone = _skeleton.find_bone("Head")
		if _head_bone >= 0:
			_skeleton.skeleton_updated.connect(_capture_head)
			_capture_head()
		_traversal = TraversalPose.new()
		if not _traversal.bind_to(_skeleton):
			_traversal.free()
			_traversal = null
	_setup_right_hand_attachment()

	if has_animation(&"Idle"):
		play_state(&"Idle", 1.0, 0.0)
	return true


## Skeleton3D restores the original clip once its modifiers have run. Capture
## the rendered pose inside the signal, but use the current rig transform
## when projecting it so an actor moving between frames keeps its label.
func _capture_head() -> void:
	_head_in_rig = _skeleton.get_bone_global_pose(_head_bone).origin


## Share the animated vertex stream with an inverted hull. Each actor
## has one focus parameter across all of the skinned parts of their outfit.
static func outline(root: Node3D) -> ShaderMaterial:
	var rim := ShaderMaterial.new()
	rim.shader = preload("res://shaders/figure_edge.gdshader")
	for piece: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if piece.skin != null:
			piece.material_overlay = rim
	return rim


func get_visual_head() -> Vector3:
	var head := _skeleton.to_global(_head_in_rig) if _skeleton else to_global(_head_in_rig)
	return head + Vector3.UP * 0.26


## Blend back to standing at both landings. Fading a raised-arm Climb
## clip back in during the last frames would make the hands jump above the rail.
func traversal_base_clip(fallback: StringName = &"Climb") -> StringName:
	return &"Idle" if _traversal else fallback


func has_stride_contacts() -> bool:
	return _traversal != null


## Turn at a bounded angular speed, easing into the new heading. The first
## frame of a reversal used to rotate the whole rig by more than 90 degrees.
static func turn(current: float, target: float, delta: float) -> float:
	var remaining := absf(angle_difference(current, target))
	var speed := lerpf(4.5, 14.0, smoothstep(0.0, 0.85, remaining))
	return rotate_toward(current, target, speed * delta)


## The supplied walk and run share heel-strike phases at 0 and 0.5.
## Advance the blend and the clip only when the simulation covers ground.
func play_stride(running: bool, fallback_rate: float) -> void:
	var clip := &"Run" if running else &"Walk"
	if not _traversal or not has_animation(clip):
		play_state(clip, fallback_rate, 0.14)
		return
	if _travel == 0.0 and _current_state not in [&"Walk", &"Run"]:
		play_state(&"Idle")
		return
	play_state(clip, 1.0, 0.12)
	_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var length := _anim_player.current_animation_length
	_anim_player.seek(fposmod(_phase - _travel, 1.0) * length)
	_anim_player.advance(_travel * length)


func update_traversal(delta: float, mode: StringName, pos: Vector3, segment: NavGraph.PathSegment,
		weariness := 0.0, turn_angle := 0.0, next_edge := NavGraph.EdgeType.WALK) -> Vector3:
	if _traversal == null:
		return Vector3.ZERO
	_travel = 0.0
	if mode in [&"walk", &"run", &"crouch_walk"]:
		var cycle := RUN_CYCLE if mode == &"run" else (TraversalPose.LOW_CYCLE if mode == &"crouch_walk" else WALK_CYCLE)
		# Exclude teleports and the last part of a preceding ladder/stair.
		var distance := absf(pos.x - _last_x)
		if segment:
			distance = minf(distance, absf(pos.x - segment.from_pos.x))
		if distance <= ShelterConstants.RUN_SPEED * delta + 0.001:
			_travel = distance / cycle
		if floori((_phase + _travel) * 2.0) > floori(_phase * 2.0):
			foot_planted.emit(mode == &"run")
		_phase = fposmod(_phase + _travel, 1.0)
	elif mode != &"crouch":
		_phase = 0.125
	_last_x = pos.x
	return _traversal.sample(delta, mode, pos, segment, _phase, weariness, turn_angle, next_edge)


func _clear_animation_bindings() -> void:
	_last_x = INF
	_phase = 0.125
	_travel = 0.0
	if is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_capture_head):
		_skeleton.skeleton_updated.disconnect(_capture_head)
	_head_bone = -1
	_head_in_rig = Vector3.UP * 1.52
	_traversal = null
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


## Use a gameplay timer for actions whose exact pose must survive a pause,
## speed change or reload. The next normal state restores idle processing.
func sample_pose(clip: StringName, progress: float) -> bool:
	if not has_animation(clip) or not play_state(clip, 1.0, 0.0):
		return false
	_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_anim_player.seek(_anim_player.current_animation_length * clampf(progress, 0, 1), true)
	return true


func play_state(logical_name: StringName, speed_scale: float = 1.0, blend: float = 0.16, force_restart: bool = false) -> bool:
	if _anim_player == null or not is_instance_valid(_anim_player):
		return false
	var target_logical: StringName = logical_name
	if not _resolved_anims.has(target_logical):
		target_logical = &"Idle"
	if not _resolved_anims.has(target_logical):
		return false

	var clip_name: StringName = _resolved_anims[target_logical]
	if _current_state != target_logical:
		_anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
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
	for std_name in STANDARD_ANIMS + OPTIONAL_ANIMS:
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
