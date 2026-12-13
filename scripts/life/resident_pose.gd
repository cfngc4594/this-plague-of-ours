extends SkeletonModifier3D

## Applied after the imported clips. The actor's navigation point never leaves
## the walk plane, even when its visible skeleton sits further into the room.
const BONES := [
	"Hips", "Spine", "Spine1", "Neck", "Head",
	"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
]
const HOLD := [&"read", &"window", &"warm", &"meds", &"eat", &"bandage"]
var _actor: SurvivorAgent
var _rig: Skeleton3D
var _index: Dictionary
var _book: Node3D
var _prop: MeshInstance3D
var _pose := &""
var _time := 0.0
var _settled := 0.0
var _weight := 0.0
var _target: Vector3
var _age := 0.0
var _last: Array[Transform3D] = []
var _from: Array[Transform3D] = []
var _release := 0.0
var _whole_body := false
var chat_turn := 0
var discouraged := false


static func attach(actor: SurvivorAgent) -> SkeletonModifier3D:
	var adapter := actor.get_node_or_null("Visual/RigRoot/RigAdapter") as CharacterRigAdapter
	if not is_instance_valid(adapter) or adapter.get_skeleton() == null:
		return null
	var skeleton := adapter.get_skeleton()
	var existing := skeleton.get_node_or_null("ResidentPose") as SkeletonModifier3D
	if existing:
		return existing
	# Other rigs can still play their own clips even without the bundled joints.
	var ids := {}
	for bone in BONES:
		var idx := skeleton.find_bone(bone)
		if idx < 0:
			return null
		ids[bone] = idx
	if skeleton.get_bone_parent(ids.Hips) != -1 or skeleton.get_bone_rest(ids.LeftLowerArm).origin.y < 0.20:
		return null
	var result := new()
	result.name = "ResidentPose"
	result.active = false
	result._rig = skeleton
	result._actor = actor
	result._index = ids
	# Offset breathing and glances without advancing the game's random stream.
	result._age = float(hash(actor.survivor_id) % 503) / 37.0
	skeleton.add_child(result)
	return result


func stop() -> void:
	active = false
	_pose = &""
	_last.clear()
	_from.clear()
	if is_instance_valid(_actor) and _actor.has_meta(&"life_head"):
		_actor.remove_meta(&"life_head")
	_hide_props()


func _hide_props() -> void:
	if _book:
		_book.hide()
	if _prop:
		_prop.hide()


func _change_pose(kind: StringName) -> void:
	_hide_props()
	_whole_body = _pose not in [&"talk", &"listen", &"idle", &"release", &""]
	_release = 0.38 if _whole_body else 0.3
	if kind == &"release":
		_release = 0.25 if _whole_body else 0.2
	_from = _last.duplicate()
	_pose = kind
	_time = 0.0
	if kind == &"read" and not _book:
		_make_book()
	if kind in [&"meds", &"eat", &"bandage"]:
		_prepare_prop(kind)


func advance(dt: float, action: StringName, anchor: Vector3, remaining: float) -> void:
	_age += dt
	var kind := action
	_target = anchor
	if _actor.state == SurvivorAgent.State.INTERACTING:
		var item := _actor.get_active_interactable()
		if not is_instance_valid(item) or _actor.is_hiding() or _actor.is_peeking():
			stop()
			return
		kind = item.interactable_type
		_target = item.global_position
		if kind == &"reading":
			kind = &"read"
			_target += Vector3(-0.12, 0.0, 0.32)
			remaining = item.get_effective_duration() * (1.0 - item.work_progress)
		elif kind in [&"planter", &"crock"]:
			kind = &"workshop"
	elif _actor.state == SurvivorAgent.State.MOVING and _actor.current_edge_type == NavGraph.EdgeType.WALK:
		# The feet start walking immediately. Let the arms finish lowering.
		if not active:
			return
		kind = &"release"
	elif _actor.is_busy():
		stop()
		return
	elif action == &"":
		var st := _actor.get_survival_state()
		if GameState.run_state.get_indoor_temperature() < ShelterConstants.COLD_DANGER_TEMP_C:
			kind = &"cold"
		elif st.illness >= 25.0:
			kind = &"ill"
		elif st.injury >= 25.0:
			kind = &"hurt"
		elif st.mood < 45.0:
			kind = &"sad"
		elif st.fatigue >= 45.0:
			kind = &"tired"
		elif st.hunger >= 50.0:
			kind = &"hungry"
		else:
			kind = &"idle"
	if kind != _pose:
		_change_pose(kind)
	_time += dt
	if _time >= _release:
		_from.clear()
	if kind == &"release" and _from.is_empty():
		stop()
		return
	var depth_move := kind in [&"window", &"warm", &"read"]
	var approach := 0.65 if depth_move or kind == &"bed" else 0.32
	_weight = smoothstep(0.0, approach, _time)
	if kind in HOLD:
		_weight *= smoothstep(0.0, 0.65 if depth_move else 0.48, remaining)
	_settled = smoothstep(0.52, 1.19, minf(remaining, _time))
	active = kind != &""


func _process_modification_with_delta(_delta: float) -> void:
	if not is_instance_valid(_actor):
		return
	if _actor.state == SurvivorAgent.State.MOVING:
		if _actor.current_edge_type != NavGraph.EdgeType.WALK:
			return
		# An input event can arrive after life.tick but before the skeleton
		# redraws. Start from the seated pose even on that first frame.
		if _pose != &"release":
			_change_pose(&"release")
	var wave := sin(_age * 1.57)
	match _pose:
		&"bed":
			_rest(wave)
		&"window", &"warm", &"read":
			_leisure(wave)
		&"talk", &"listen", &"idle":
			_standing(wave)
		&"meds", &"eat", &"bandage":
			_consume(wave)
		&"cold", &"ill", &"hurt", &"sad", &"tired", &"hungry":
			_discomfort(wave)
		&"rubble", &"cabinet", &"stove", &"workshop", &"radio", &"heater", &"construction", &"wall_breach", &"rainwater_collector", &"door":
			_work()
	# Godot restores the underlying clip after drawing. Retain only local bone
	# poses, never the old actor transform or a path through the level.
	_last.resize(BONES.size())
	for i in BONES.size():
		var idx: int = _index[BONES[i]]
		var local := _rig.get_bone_pose(idx)
		var lower_body := i == 0 or i >= 11
		var duration := 0.11 if _pose == &"release" and lower_body else _release
		if not _from.is_empty() and _time < duration and (_whole_body or not lower_body):
			local = _from[i].interpolate_with(local, smoothstep(0.0, duration, _time))
			_rig.set_bone_pose(idx, local)
		_last[i] = local
	var head := _rig.get_bone_global_pose(_index.Head)
	_actor.set_meta(&"life_head", _rig.to_global(head * Vector3(0.0, 0.23, 0.0)))


## Small additive movements preserve the weight shift and bent elbows in Idle.
func _offset(bone: String, pitch: float, yaw := 0.0, roll := 0.0) -> void:
	var idx: int = _index[bone]
	var rotation := _rig.get_bone_pose_rotation(idx)
	var local := Quaternion.from_euler(Vector3(pitch, yaw, roll) * _weight)
	_rig.set_bone_pose_rotation(idx, rotation * local)


func _beat(t: float, start: float, peak: float, end: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(peak, end, t))


func _standing(breath: float) -> void:
	var shift := sin(_age * 0.72) * 0.035
	# The base clip crouches on both knees. Bring the hips slightly higher and
	# let one leg bear the weight. Counter-rotate the ankles to keep soles flat.
	var stride := sin(_age * 0.76) * 0.022
	var hip_pos := _rig.get_bone_pose_position(_index.Hips)
	_rig.set_bone_pose_position(_index.Hips, hip_pos + Vector3(0, 0.007, stride) * _weight)
	for side in ["Left", "Right"]:
		var flex := 0.061 + stride * (-1.9 if side == "Left" else 1.9)
		_offset(side + "UpperLeg", -flex - stride * 1.23)
		_offset(side + "LowerLeg", 2.0 * flex)
		_offset(side + "Foot", -flex + stride * 1.23)
	_offset("Spine", shift, -0.07 * _actor.facing_x, 0.026 * breath)
	_offset("LeftLowerArm", 0.14 + 0.04 * breath)
	_offset("RightUpperArm", -0.04 + shift)
	if _pose == &"idle":
		var glance := _beat(fmod(_age, 9.7), 3.2, 4.5, 6.8)
		_offset("Neck", 0.08 * glance, 0.24 * glance)
		return

	# A quiet reply drops the gaze. The companion leans in a moment later.
	# Only the opener offers a hand, then lets it fall well before the reply.
	var speaking := _pose == &"talk"
	var emphasis := _beat(_time, 0.16, 0.85, 2.35) if speaking else 0.0
	var listen := _beat(_time, 0.58, 1.65, 3.16) if not speaking else 0.0
	var gaze_down := 0.0
	if discouraged:
		gaze_down = 0.12 + (0.28 * _beat(_time, 0.1, 1.48, 3.1) if speaking else 0.12 * listen)
	elif not speaking and chat_turn == 1:
		gaze_down = 0.13 * _beat(_time, 1.48, 1.86, 2.52)
	var lean := 0.065 * listen + (0.065 if chat_turn == 2 else -0.015) * emphasis
	_offset("Spine1", lean, -0.11 * _actor.facing_x, -0.025 * emphasis)
	_offset("Neck", -0.08 - lean * 0.65 + gaze_down * 0.45, 0.12 * _actor.facing_x)
	_offset("Head", -0.065 + gaze_down * 0.55 - 0.06 * emphasis, 0.04, 0.055 * listen)
	if speaking and chat_turn == 0:
		var arm := "Left" if _actor.facing_x < 0.0 else "Right"
		var lift := _beat(_time, 0.32, 0.98, 2.22)
		var wrist := _beat(_time, 0.5, 1.15, 2.38)
		_offset(arm + "UpperArm", 0.18 * lift)
		_offset(arm + "LowerArm", 0.87 * lift, -0.28 * wrist * _actor.facing_x)
		_offset(arm + "Hand", -0.14 * wrist)


func _rest(wave: float) -> void:
	var center := _target + Vector3(0.075, 0.64 + 0.005 * wave, 0.0)
	# The headboard is on the left. Bend the knees to fit the short mattress.
	_place(center, PI * 0.5, -1.57)
	_turn("Spine", 0.025 + 0.01 * wave)
	_turn("Spine1", 0.085 + 0.015 * wave)
	_turn("Head", 0.32, 0.38)
	for side in ["Left", "Right"]:
		var bend := 0.87 if side == "Left" else 0.73
		_turn(side + "UpperLeg", bend)
		_turn(side + "LowerLeg", -bend * 2.0 - 0.16)
		_turn(side + "Foot", bend * 0.6)
	_reach(-1, Vector3(-0.10, 0.10, 0.19))
	_reach(1, Vector3(0.09, 0.16, 0.23))


func _leisure(wave: float) -> void:
	var center := _target
	if _pose == &"read":
		# Turn before sitting, and stand before walking back into the room.
		var turn := smoothstep(0.0, 0.53, _settled)
		var sit := smoothstep(0.22, 1.0, _settled)
		# Follow the thigh's arc so the heels stay at floor height.
		var hip_y := 0.485 + 0.415 * cos(sit * 1.52)
		center += Vector3(0, hip_y, (1.0 - sit) * 0.47)
		_place(center, lerpf(PI, 0.13, turn), 0.02)
		_turn("Spine", 0.135)
		_turn("Head", 0.38 + wave * 0.025, sin(_time * 1.4) * 0.075)
		for side in ["Left", "Right"]:
			var knee := 1.51 if side == "Left" else 1.57
			_turn(side + "UpperLeg", sit * knee)
			_turn(side + "LowerLeg", -1.52 * sit)
			_turn(side + "Foot", (1.52 - knee) * sit)
		var book_pos := Vector3(0, 0.26 + wave * 0.013, 0.35)
		_book.visible = sit > 0.8 and _weight > 0.75
		_book.transform = _hips() * Transform3D(Basis(Vector3.RIGHT, -0.68), book_pos)
		for sign_x in [-1, 1]:
			_reach(sign_x, book_pos + Vector3(sign_x * 0.145, 0.005, 0.0), sit)
	else:
		var warm := _pose == &"warm"
		var side := -1.0 if center.x > 0 else 1.0
		center += Vector3(side * (0.52 if warm else 0.16), 0.88, 0.55 if warm else 0.13)
		_place(center, PI + side * (0.78 if warm else 0.49), 0.03)
		_turn("Spine", 0.16 if warm else 0.06)
		_turn("Head", 0.19 if warm else -0.22, sin(_time * 0.9) * 0.22)
		if warm:
			_reach(-1, Vector3(-0.1, 0.15 + 0.03 * wave, 0.49))
			_reach(1, Vector3(0.1, 0.19 - 0.03 * wave, 0.48))


func _consume(wave: float) -> void:
	_prop.visible = _weight > 0.65
	if _pose == &"bandage":
		_turn("Spine1", 0.22)
		_turn("Head", 0.42)
		_reach(1, Vector3(-0.06, 0.10, 0.30))
		_reach(-1, Vector3(0.03, 0.11 + 0.055 * wave, 0.33 + 0.04 * cos(6.2 * _time)))
		_prop.transform = _hips() * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.035, 0.10, 0.27))
		return
	var sip := _pose == &"meds"
	var lift := smoothstep(0.38, 1.05, _time) * (1.0 - smoothstep(1.63, 2.22, _time))
	_turn("Head", lerpf(0.28, -0.23 if sip else 0.1, lift))
	var palm := Vector3(-0.12, 0.18, 0.33).lerp(Vector3(-0.06, 0.64, 0.22), lift)
	_reach(-1, palm)
	if not sip:
		_reach(1, Vector3(0.09, 0.16, 0.34))
	if sip:
		_prop.transform = _hips() * Transform3D(Basis(Vector3.RIGHT, -0.86 * lift), palm)
	else:
		_prop.transform = _hips() * Transform3D(Basis.IDENTITY, Vector3(0.035, 0.19, 0.35))


func _discomfort(wave: float) -> void:
	match _pose:
		&"cold":
			var tremor := sin(_time * 23.0) * 0.019 * _beat(fmod(_age, 6.5), 0.2, 0.8, 2.2)
			_turn("Spine1", 0.19 + tremor)
			_turn("Head", 0.26)
			_reach(1, Vector3(-0.15, 0.28, 0.27))
			_reach(-1, Vector3(0.15, 0.36 + tremor, 0.25))
		&"ill":
			var cough_time := fmod(_time + 8.5, 11.0)
			var cough := smoothstep(0.0, 0.46, cough_time) * (1.0 - smoothstep(1.28, 1.76, cough_time))
			_turn("Spine1", 0.12 + cough * (0.19 + sin(_time * 14.0) * 0.08))
			_turn("Head", 0.11 + cough * 0.24)
			_reach(-1, Vector3(-0.055, 0.56, 0.36), cough)
		&"hurt", &"hungry":
			var hold := _beat(fmod(_age, 12.7), 1.4, 2.9, 6.5)
			if _pose == &"hurt":
				hold = 0.5 + 0.5 * hold
			_offset("Spine1", 0.095 * hold, -0.08 * hold, 0.06 * hold)
			_reach(-1, Vector3(0.035, 0.17 + wave * 0.015, 0.19), hold)
		&"sad":
			_offset("Spine", 0.055 + 0.018 * wave)
			_offset("Head", 0.24 + 0.05 * wave, -0.15)
		&"tired":
			_offset("Spine", 0.08)
			_offset("Head", 0.12 + 0.18 * _beat(fmod(_age, 8.5), 1.0, 3.7, 4.4))


func _work() -> void:
	var phase := _time * 4.35 + 0.36 * sin(_time * 2.5)
	var reach := sin(phase)
	var height := 0.88
	var distance := 0.85
	var hips_y := 0.84
	match _pose:
		&"rubble", &"construction":
			height = 0.50 + 0.16 * reach
			distance = 0.88
			hips_y = 0.647 + reach * 0.026
			_turn("Spine", 0.49 - 0.07 * reach, 0.09 * cos(phase))
			_turn("Head", 0.27)
			for side in ["Left", "Right"]:
				_turn(side + "UpperLeg", 1.04 - reach * 0.04)
				_turn(side + "LowerLeg", -1.63 + reach * 0.08)
				_turn(side + "Foot", 0.59 - reach * 0.04)
		&"radio":
			height = 0.95
			_turn("Head", 0.14, 0.4, -0.19)
		&"wall_breach", &"cabinet":
			height = 1.2 + 0.23 * reach
			_turn("Head", 0.12 - 0.16 * reach)
		&"door":
			height = 1.02
			distance = 0.56
	var diff := _target - _actor.global_position
	diff.y = 0
	if diff.length() > 0.01:
		# Approach from the accessible side, leaving the lower legs clear of debris.
		var yaw := atan2(diff.x, diff.z)
		if _pose in [&"rubble", &"construction", &"cabinet", &"radio", &"stove", &"workshop"]:
			var side := -1.0 if _target.x > 0 else 1.0
			yaw += side * (0.38 if _pose == &"cabinet" else 0.56)
		var offset := diff - Vector3(sin(yaw), 0.0, cos(yaw)) * distance
		_place(_actor.global_position + offset + Vector3.UP * hips_y, yaw, 0.12)
	# Let one hand steady the object while the other searches or stirs.
	var side := 0.08 * cos(phase) if _pose == &"stove" else 0.0
	_reach(-1, Vector3(-0.08 + side, height - hips_y, 0.52 + 0.08 * reach))
	if _pose == &"door":
		return
	var brace := 0.84
	if _pose in [&"rubble", &"construction"]:
		brace = 0.49 + 0.055 * sin(phase - 1.55)
	elif _pose in [&"wall_breach", &"cabinet"]:
		brace = 1.12
	_reach(1, Vector3(0.16, brace - hips_y, 0.48 + 0.024 * cos(phase)))


func _hips() -> Transform3D:
	return _rig.get_bone_global_pose(_index.Hips)


func _place(world_pos: Vector3, yaw: float, pitch: float) -> void:
	var direction := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var local := _rig.global_transform.affine_inverse() * Transform3D(direction, world_pos)
	_rig.set_bone_pose(_index.Hips, _hips().interpolate_with(local, _weight))


func _turn(bone: String, pitch: float, yaw := 0.0, roll := 0.0) -> void:
	var i: int = _index[bone]
	var start := _rig.get_bone_pose_rotation(i)
	var rest := _rig.get_bone_rest(i).basis.get_rotation_quaternion()
	var end := rest * Quaternion.from_euler(Vector3(pitch, yaw, roll))
	_rig.set_bone_pose_rotation(i, start.slerp(end, _weight))


## Analytic two-segment reach in skeleton space. Keep elbows down and out,
## and cap the distance so arms never stretch through a distant prop.
func _reach(side: int, palm: Vector3, amount := 1.0) -> void:
	var prefix := "Left" if side > 0 else "Right"
	var upper: int = _index[prefix + "UpperArm"]
	var lower: int = _index[prefix + "LowerArm"]
	var shoulder := _rig.get_bone_global_pose(upper).origin
	var delta := _hips() * palm - shoulder
	var length_a := _rig.get_bone_rest(lower).origin.length()
	var length_b := _rig.get_bone_rest(_index[prefix + "Hand"]).origin.length() + 0.055
	var span := clampf(delta.length(), 0.10, length_a + length_b - 0.003)
	var along := delta.normalized()
	var pole := _hips().basis * Vector3(side * 0.55, -1.0, 0.0)
	var out := pole.slide(along).normalized()
	var mid := (span * span + length_a * length_a - length_b * length_b) / (2.0 * span)
	var elbow := shoulder + along * mid + out * sqrt(maxf(0.0, length_a * length_a - mid * mid))
	_aim(upper, elbow - shoulder, amount)
	_aim(lower, shoulder + along * span - elbow, amount)


func _aim(index: int, direction: Vector3, amount: float) -> void:
	var bone := _rig.get_bone_global_pose(index)
	var rotation := Quaternion(bone.basis.y.normalized(), direction.normalized())
	bone.basis = Basis(Quaternion.IDENTITY.slerp(rotation, _weight * amount)) * bone.basis
	_rig.set_bone_global_pose(index, bone)


func _make_book() -> void:
	_book = Node3D.new()
	_book.name = "Notebook"
	add_child(_book)
	for side in [-1, 1]:
		for cover in [false, true]:
			var page := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.155, 0.006, 0.208) if cover else Vector3(0.15, 0.022, 0.20)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("544336") if cover else Color("d1c7ae")
			box.material = mat
			page.mesh = box
			page.rotation.z = 0.21 * side
			page.position = Vector3(0.077 * side, 0.0 if cover else 0.014, 0.0)
			_book.add_child(page)


func _prepare_prop(kind: StringName) -> void:
	if not _prop:
		_prop = MeshInstance3D.new()
		_prop.name = "Handheld"
		add_child(_prop)
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 12
	mesh.height = 0.11 if kind == &"meds" else 0.073
	mesh.top_radius = 0.094 if kind == &"eat" else 0.052
	mesh.bottom_radius = 0.052 if kind == &"bandage" else 0.042
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color("d4c9ae") if kind == &"bandage" else Color("706d65")
	mesh.material = surface
	_prop.mesh = mesh
