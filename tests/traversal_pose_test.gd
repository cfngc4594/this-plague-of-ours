extends Node

## Check final bone transforms while the SkeletonModifier3D results are live.
## Godot restores the AnimationPlayer pose after skeleton_updated returns.
const Passage := preload("res://scripts/visual/traversal_geometry.gd")
const HERO := preload("res://scenes/characters/survivor.tscn")
const NPC := preload("res://scenes/characters/night_npc.tscn")
var _visual: Node3D
var _rig: Skeleton3D
var _passed := 0
var _failed := 0
var _contacts := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(label)


func _bone(joint: StringName) -> Vector3:
	return _rig.to_global(_rig.get_bone_global_pose(_rig.find_bone(joint)).origin)


func _sample(mode: StringName, segment: NavGraph.PathSegment, t: float, delta := 0.25) -> void:
	await get_tree().process_frame
	_visual.position = segment.from_pos.lerp(segment.to_pos, t)
	var facing := -1.0 if segment.to_pos.x < segment.from_pos.x else 1.0
	if _visual is SurvivorVisual:
		(_visual as SurvivorVisual).update_animation(delta, mode, facing, mode == &"run", 0.0, segment)
	else:
		(_visual as NightNpcVisual).update_animation(delta, mode, facing, mode == &"run", segment)
	await _rig.skeleton_updated


func _run() -> void:
	for scene in [HERO, NPC]:
		# A detached visual has no agent updating its state in _process.
		var actor: Node3D = scene.instantiate()
		_visual = actor.get_node("Visual")
		actor.remove_child(_visual)
		actor.free()
		add_child(_visual)
		if _visual is SurvivorVisual:
			(_visual as SurvivorVisual).build(Color.GRAY, Color.WHITE)
		else:
			(_visual as NightNpcVisual).build(Color.GRAY, Color.WHITE, &"neutral", &"")
		_rig = (_visual.get_node("RigRoot/RigAdapter") as CharacterRigAdapter).get_skeleton()
		await _ground()
		await _ladder()
		await _stairs()
		if _visual is SurvivorVisual:
			await _yard()
			await _continuous()
		_visual.queue_free()
		await get_tree().process_frame
	print("=== Traversal poses: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _ground() -> void:
	var adapter := _visual.get_node("RigRoot/RigAdapter") as CharacterRigAdapter
	var player := adapter.get_animation_player()
	var foot := _rig.find_bone("LeftFoot")
	var toe := _rig.get_bone_global_rest(foot).affine_inverse() * Vector3(0.095, 0.0, 0.191)
	adapter.foot_planted.connect(func(_running: bool): _contacts += 1)
	for gait in [
		[&"walk", CharacterRigAdapter.WALK_CYCLE, 0.83],
		[&"run", -CharacterRigAdapter.RUN_CYCLE, 3.55],
		[&"crouch_walk", 1.22, 1.65]
	]:
		var mode: StringName = gait[0]
		if mode == &"crouch_walk" and _visual is NightNpcVisual:
			continue
		var length: float = gait[1]
		var segment := NavGraph.PathSegment.new(Vector3.ZERO, Vector3.RIGHT * length * 2, NavGraph.EdgeType.WALK)
		await _sample(&"idle", segment, 0.0)
		_contacts = 0
		var dt := absf(length) / (40.0 * float(gait[2]))
		var planted := Vector3.ZERO
		var drift := 0.0
		var lift := 0.0
		# One full cycle for the blend, then the flat and rolling contact
		# of the left boot. Neither wall time nor heading changes the stride.
		for i in 47:
			await _sample(mode, segment, i / 80.0, dt)
			if i >= 40:
				var tip := _rig.to_global(_rig.get_bone_global_pose(foot) * toe)
				if i == 40:
					planted = tip
				drift = maxf(drift, absf(tip.x - planted.x))
				lift = maxf(lift, absf(tip.y))
		_check(drift < 0.01 and lift < 0.012, "%s support foot drift %.4f height %.4f" % [mode, drift, lift])
		_check(_contacts == 2, "%s expected two footfalls, got %d" % [mode, _contacts])
		if mode != &"crouch_walk":
			var phase := player.current_animation_position
			for tick in 4:
				await get_tree().process_frame
			_check(is_equal_approx(player.current_animation_position, phase), "Paused %s must hold the same pose" % mode)
	var yaw := CharacterRigAdapter.turn(-PI * 0.5, PI * 0.5, 1.0 / 24.0)
	_check(absf(angle_difference(-PI * 0.5, yaw)) < deg_to_rad(35.0), "Instant turn at 24 fps")


func _ladder() -> void:
	var ascent := NavGraph.PathSegment.new(Vector3.ZERO, Vector3.UP * 3.2, NavGraph.EdgeType.LADDER)
	await _sample(&"ladder", ascent, 2.40 / 3.20)
	var grip := _bone(&"RightHand")
	_check(absf(grip.y - Passage.RAIL_TOP) < 0.025, "Wrist misses rail top")
	_check(absf(_bone(&"Hips").z - Passage.LADDER_Z) < 0.02, "Pelvis intersects rear walkway")
	await _sample(&"ladder", ascent, 2.55 / 3.20)
	_check(_bone(&"RightHand").distance_to(grip) < 0.02, "Wrist slides during pull-up")
	_check(_bone(&"LeftFoot").y > _bone(&"RightFoot").y + 0.20, "No leading knee lift")
	var reversed := NavGraph.PathSegment.new(_visual.position, Vector3.ZERO, NavGraph.EdgeType.LADDER)
	await _sample(&"ladder", reversed, 0.0)
	_check(_bone(&"RightHand").distance_to(grip) < 0.02, "Reversing direction resets grip")
	await _sample(&"ladder", ascent, 0.98)
	_check(_bone(&"RightHand").y < _bone(&"Head").y - 0.38, "Arms raise again after exit")
	_check(_bone(&"LeftFoot").z < Passage.LANDING_EDGE and absf(_bone(&"LeftFoot").y - 3.285) < 0.04,
		"Leading foot did not plant on the upper deck")


func _stairs() -> void:
	var low := Vector3(-1.6, 0, 0)
	var high := Vector3(1.6, 3.2, 0)
	for up in [true, false]:
		var stair := NavGraph.PathSegment.new(low if up else high, high if up else low, NavGraph.EdgeType.STAIR)
		await _sample(&"stair", stair, 0.5)
		var foot := _bone(&"LeftFoot")
		_check(absf(foot.z - Passage.STAIR_Z) < 0.15, "Foot outside stairwell")
		_check(absf(foot.y - _bone(&"RightFoot").y) > 0.18, "Both feet use the same tread")
		var tread := (foot.y - 0.085) * Passage.TREAD_COUNT / 3.2
		_check(absf(tread - roundf(tread)) < 0.025, "Foot not on a tread")


func _yard() -> void:
	var deck := Vector3(-12.35, 1.05, 0)
	var yard := Vector3(-11.45, 0, 0)
	var ledge := NavGraph.PathSegment.new(yard, deck, NavGraph.EdgeType.MANTLE)
	await _sample(&"mantle", ledge, 0.30)
	_check(absf(_bone(&"RightHand").x + 11.9) < 0.08 and absf(_bone(&"RightHand").y - 1.05) < 0.10,
		"Missing grip on loading platform")
	var drop := NavGraph.PathSegment.new(deck, yard, NavGraph.EdgeType.DROP)
	await _sample(&"drop", drop, 0.65)
	_check(_bone(&"RightFoot").x > -11.81 and _bone(&"RightFoot").y < 1.05, "Trailing boot caught on loading platform")
	var gap := NavGraph.PathSegment.new(Vector3(-13.3, 1.05, 0), Vector3(-14.65, 1.05, 0), NavGraph.EdgeType.JUMP)
	await _sample(&"jump", gap, 0.50)
	_check(minf(_bone(&"LeftFoot").y, _bone(&"RightFoot").y) > 1.45, "Insufficient gap clearance")
	var path := NavGraph.PathSegment.new(Vector3.ZERO, Vector3.RIGHT, NavGraph.EdgeType.WALK)
	await _sample(&"crouch_walk", path, 0.50)
	_check(_bone(&"Head").y < 1.25, "Crouch walk remains upright")
	var expected := _bone(&"Head") + Vector3.UP * 0.26
	await get_tree().process_frame
	var adapter := _visual.get_node("RigRoot/RigAdapter") as CharacterRigAdapter
	_check(adapter.get_visual_head().distance_to(expected) < 0.01, "Speech anchor lost the modified head position")
	await _sample(&"walk", path, 0.90)
	_check(_bone(&"Head").y > 1.35, "Normal motion did not recover")


## Sample a fast traversal at 30 Hz. A contact may be correct at its key pose
## even though the elbow flips or the pelvis snaps on the way into it.
func _continuous() -> void:
	const DT := 1.0 / 30.0
	var stairs := Vector3(3.2, 3.2, 0)
	var ledge := Vector3(0.90, 1.05, 0)
	for sample in [
		[&"ladder", Vector3.ZERO, Vector3.UP * 3.2, 1.15, NavGraph.EdgeType.LADDER],
		[&"ladder", Vector3.UP * 3.2, Vector3.ZERO, 1.15, NavGraph.EdgeType.LADDER],
		[&"stair", Vector3.ZERO, stairs, 1.25, NavGraph.EdgeType.STAIR],
		[&"stair", stairs, Vector3.ZERO, 1.25, NavGraph.EdgeType.STAIR],
		[&"mantle", Vector3.ZERO, ledge, 1.34, NavGraph.EdgeType.MANTLE],
		[&"jump", Vector3.ZERO, Vector3.RIGHT * 1.35, 2.28, NavGraph.EdgeType.JUMP],
		[&"drop", Vector3.UP * 1.05, Vector3.RIGHT * 0.90, 1.79, NavGraph.EdgeType.DROP]
	]:
		var segment := NavGraph.PathSegment.new(sample[1], sample[2], sample[4])
		var frames := ceili(segment.length / (DT * float(sample[3])))
		for idle_frame in range(9):
			await _sample(&"idle", segment, 0.0, DT)
		var previous: Array[Quaternion] = []
		previous.resize(_rig.get_bone_count())
		var last_hip := _bone(&"Hips")
		var last_step := Vector3.ZERO
		var peak_turn := 0.0
		var peak_change := 0.0
		for frame in range(frames + 1):
			await _sample(sample[0], segment, float(frame) / frames, DT)
			for i in _rig.get_bone_count():
				var rotation := _rig.get_bone_pose_rotation(i)
				if frame > 0:
					peak_turn = maxf(peak_turn, previous[i].angle_to(rotation))
				previous[i] = rotation
			var hip := _bone(&"Hips")
			var step := hip - last_hip
			if frame > 1:
				peak_change = maxf(peak_change, step.distance_to(last_step))
			last_hip = hip
			last_step = step
		_check(peak_turn < deg_to_rad(52.0), "%s joint snap %.1f degrees" % [sample[0], rad_to_deg(peak_turn)])
		_check(peak_change < 0.14, "%s hip displacement changed by %.3f m" % [sample[0], peak_change])
