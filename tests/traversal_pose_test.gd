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
		if _visual is SurvivorVisual:
			await _crouch_stop()
		await _ladder()
		await _stairs()
		if _visual is SurvivorVisual:
			await _stair_support(3.2)
			await _stair_support(3.0)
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
		var torso := TorsoMotion.new()
		# One full cycle for the blend, then the flat and rolling contact
		# of the left boot. Neither wall time nor heading changes the stride.
		for i in 47:
			await _sample(mode, segment, i / 80.0, dt)
			if i >= 16:
				torso.record(_rig)
			if i >= 40:
				var tip := _rig.to_global(_rig.get_bone_global_pose(foot) * toe)
				if i == 40:
					planted = tip
				drift = maxf(drift, absf(tip.x - planted.x))
				lift = maxf(lift, absf(tip.y))
		_check(drift < 0.01 and lift < 0.012, "%s support foot drift %.4f height %.4f" % [mode, drift, lift])
		_check(_contacts == 2, "%s expected two footfalls, got %d" % [mode, _contacts])
		_check(torso.excursion(torso.chest) >= 0.008, "%s shoulders rigid relative to hips" % mode)
		_check(torso.excursion(torso.head) >= 0.012, "%s head rigid relative to hips" % mode)
		if mode != &"crouch_walk":
			var phase := player.current_animation_position
			for tick in 4:
				await get_tree().process_frame
			_check(is_equal_approx(player.current_animation_position, phase), "Paused %s must hold the same pose" % mode)
	var yaw := CharacterRigAdapter.turn(-PI * 0.5, PI * 0.5, 1.0 / 24.0)
	_check(absf(angle_difference(-PI * 0.5, yaw)) < deg_to_rad(35.0), "Instant turn at 24 fps")


func _crouch_stop() -> void:
	var path := NavGraph.PathSegment.new(Vector3.ZERO, Vector3.RIGHT, NavGraph.EdgeType.WALK)
	var adapter := _visual.get_node("RigRoot/RigAdapter") as CharacterRigAdapter
	for phase in [0.113, 0.613]:
		await _sample(&"idle", path, 0.0)
		adapter._phase = phase
		var left: bool = phase < 0.5
		var foot := _rig.find_bone(&"LeftFoot" if left else &"RightFoot")
		var toe := _rig.get_bone_global_rest(foot).affine_inverse() * Vector3(0.095 if left else -0.095, 0, 0.191)
		await _sample(&"crouch_walk", path, 0.0, 0.22)
		var contact := _rig.to_global(_rig.get_bone_global_pose(foot) * toe)
		var drift := 0.0
		for frame in 14:
			await _sample(&"crouch", path, 0.0, 1.0 / 60.0)
			var point := _rig.to_global(_rig.get_bone_global_pose(foot) * toe)
			drift = maxf(drift, absf(point.x - contact.x))
		_check(drift < 0.001, "Crouch stop slid the planted toe %.3f m at phase %.3f" % [drift, phase])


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


## Probe both ends of the actual boot. A stationary ankle alone misses heel
## rotation, the rolling contact and a toe striking the next board in flight.
func _stair_support(run: float) -> void:
	var segment := NavGraph.PathSegment.new(Vector3.ZERO, Vector3(run, 3.2, 0), NavGraph.EdgeType.STAIR)
	var foot := _rig.find_bone(&"LeftFoot")
	var rest := _rig.get_bone_global_rest(foot).affine_inverse()
	var toe := rest * Vector3(0.095, 0, 0.191)
	var heel := rest * Vector3(0.095, 0, -0.065)
	var tread := run / Passage.TREAD_COUNT
	var planted := Vector3.ZERO
	var drift := 0.0
	var clearance := INF
	var heel_lift := 0.0
	var low_hip := INF
	var high_hip := -INF
	var compressed := INF
	var extended := 0.0
	# Left boot on tread 7, rolling off and clearing 8 on the way to 9.
	for sample in 101:
		var phase := sample / 50.0
		await _sample(&"stair", segment, (6.0 + phase) / Passage.TREAD_COUNT)
		var pose := _rig.get_bone_global_pose(foot)
		var tip := _rig.to_global(pose * toe)
		var rear := _rig.to_global(pose * heel)
		var hip := _bone(&"Hips").y - _visual.position.y
		if sample == 0:
			planted = tip
		if phase <= 1.06:
			drift = maxf(drift, planted.distance_to(tip))
			heel_lift = maxf(heel_lift, rear.y - tip.y)
			var reach := _bone(&"LeftUpperLeg").distance_to(_bone(&"LeftFoot"))
			extended = maxf(extended, reach)
			compressed = minf(compressed, reach)
			low_hip = minf(low_hip, hip)
			high_hip = maxf(high_hip, hip)
		else:
			for edge: int in [7, 8]:
				var overhang := Passage.TREAD_OVERHANG * run / 3.2
				var distance := tip.x - (edge * tread - overhang)
				if distance >= 0.0 and distance < 0.04:
					clearance = minf(clearance, tip.y - (edge + 1) * Passage.TREAD_RISE)
	_check(absf(planted.y - 7 * Passage.TREAD_RISE) < 0.003, "support boot off the seventh tread")
	_check(drift < 0.003, "toe moved %.3f m during stance" % drift)
	_check(heel_lift > 0.012, "heel failed to rise over a fixed toe")
	_check(clearance > 0.005 and clearance < INF, "toe clearance at board edge %.3f m" % clearance)
	_check(high_hip - low_hip > 0.04, "pelvis moves at constant speed up the incline")
	_check(extended > 0.78 and extended - compressed > 0.23, "support knee never extends")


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


## Measure in skeleton space so path motion, turning, and the vertical bounce
## of the whole rig cannot hide a stiff torso. The rig faces local +Z.
class TorsoMotion:
	var head := PackedVector2Array()
	var chest := PackedVector2Array()
	var shoulder_side := 0
	var alternations := 0
	var gaze_sum := 0.0

	func record(rig: Skeleton3D) -> void:
		var pelvis := rig.get_bone_global_pose(rig.find_bone(&"Hips")).origin
		var skull := rig.get_bone_global_pose(rig.find_bone(&"Head"))
		var left := rig.get_bone_global_pose(rig.find_bone(&"LeftUpperArm")).origin
		var right := rig.get_bone_global_pose(rig.find_bone(&"RightUpperArm")).origin
		var center := (left + right) * 0.5 - pelvis
		var offset := skull.origin - pelvis
		head.append(Vector2(offset.z, offset.y))
		chest.append(Vector2(center.z, center.y))
		gaze_sum += rad_to_deg(asin(clampf(skull.basis.z.normalized().y, -1.0, 1.0)))
		# Require the high shoulder to alternate, with a dead zone near level.
		if absf(left.y - right.y) >= 0.005:
			var side := 1 if left.y > right.y else -1
			if shoulder_side == -side:
				alternations += 1
			shoulder_side = side

	## Check both halves to reject a single lurch or a brief entry blend.
	func excursion(points: PackedVector2Array) -> float:
		var halfway := floori(points.size() * 0.5)
		var first := Rect2(points[0], Vector2.ZERO)
		var second := Rect2(points[halfway], Vector2.ZERO)
		for i in range(1, halfway):
			first = first.expand(points[i])
		for i in range(halfway + 1, points.size()):
			second = second.expand(points[i])
		return minf(first.size.length(), second.size.length())


func _check_climb(motion: TorsoMotion, ladder: bool, up: bool) -> void:
	var label := "%s %s" % ["ladder" if ladder else "stairs", "up" if up else "down"]
	if motion.head.size() < 8:
		_check(false, "%s did not sample a full change of support" % label)
		return
	var head := motion.excursion(motion.head)
	var chest := motion.excursion(motion.chest)
	var gaze := motion.gaze_sum / motion.head.size()
	_check(head >= 0.012, "%s head moved only %.1f mm relative to hips" % [label, head * 1000])
	_check(chest >= 0.008, "%s chest moved only %.1f mm relative to hips" % [label, chest * 1000])
	_check(motion.alternations >= 2, "%s high shoulder switched %d times" % [label, motion.alternations])
	if ladder:
		_check((gaze if up else -gaze) >= 3.0, "%s mean gaze %.1f degrees" % [label, gaze])
	elif not up:
		_check(gaze <= -5.0, "%s mean gaze %.1f degrees" % [label, gaze])


## The hand bone starts at the wrist. Test the centre of the curled palm
## against the actual finite rung, including its angle to the camera.
func _grip_error() -> float:
	var axis := Vector3.BACK.rotated(Vector3.UP, Passage.LADDER_YAW)
	var across := Vector3.RIGHT.rotated(Vector3.UP, Passage.LADDER_YAW)
	var origin := Vector3(0.0, Passage.FIRST_RUNG, Passage.LADDER_Z) + axis * Passage.LADDER_REACH
	var nearest := INF
	for hand in [&"LeftHand", &"RightHand"]:
		var pose := _rig.get_bone_global_pose(_rig.find_bone(hand))
		var palm := _rig.to_global(pose * (Vector3.UP * 0.067)) - origin
		var rung := roundf(palm.y / Passage.RUNG_HEIGHT) * Passage.RUNG_HEIGHT
		var contact := across * clampf(palm.dot(across), -0.25, 0.25) + Vector3.UP * rung
		nearest = minf(nearest, palm.distance_to(contact))
	return nearest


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
		var max_grip_error := 0.0
		var ladder: bool = sample[0] == &"ladder"
		var climb := TorsoMotion.new() if ladder or sample[0] == &"stair" else null
		for frame in range(frames + 1):
			await _sample(sample[0], segment, float(frame) / frames, DT)
			# Exclude entering, leaving, and the pull over the top rail.
			if climb and _visual.position.y > 0.80 and _visual.position.y < (1.86 if ladder else 2.40):
				climb.record(_rig)
				if ladder:
					max_grip_error = maxf(max_grip_error, _grip_error())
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
		if climb:
			_check_climb(climb, ladder, segment.to_pos.y > segment.from_pos.y)
		if ladder:
			_check(max_grip_error < 0.02, "Both hands off the rungs by %.3f m" % max_grip_error)
		_check(peak_turn < deg_to_rad(52.0), "%s joint snap %.1f degrees" % [sample[0], rad_to_deg(peak_turn)])
		_check(peak_change < 0.14, "%s hip displacement changed by %.3f m" % [sample[0], peak_change])
