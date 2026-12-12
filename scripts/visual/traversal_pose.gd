extends SkeletonModifier3D

## Applied after imported clips, in model space (+Z forward, +X left).
## Contacts follow distance along the path so turning back or changing speed
## on a ladder keeps the same hand on the same rung.
const Passage := preload("res://scripts/visual/traversal_geometry.gd")
const STOREY := ShelterConstants.FLOOR_HEIGHT
const ANKLE := 0.085
const LOW_CYCLE := 1.22
const LEFT := 1
const RIGHT := -1

var _rig: Skeleton3D
var _hips: int
var _spine: int
var _chest: int
var _head: int
var _arms: Array[PackedInt32Array]
var _legs: Array[PackedInt32Array]
var _mode: StringName
var _height := 0.0
var _run := 0.0
var _rise := 0.0
var _t := 0.0
var _depth := 0.0
var _stride := 0.0
var _moving := 0.0
var _slouch := 0.0
var _turn := 0.0
var _breath := 0.0
var _mantle_lag := 0.0
var _low_crossing := false
var _cross_weight := 0.0


## Only the supplied skeleton has these bone axes and proportions. Imported
## replacements with another hierarchy continue using their authored clips.
func bind_to(skeleton: Skeleton3D) -> bool:
	_rig = skeleton
	_hips = _rig.find_bone("Hips")
	_spine = _rig.find_bone("Spine")
	_chest = _rig.find_bone("Spine1")
	_head = _rig.find_bone("Head")
	if mini(mini(_hips, _spine), mini(_chest, _head)) < 0:
		return false
	for side in ["Left", "Right"]:
		var arm := _chain(side, "Arm", "Hand")
		var leg := _chain(side, "Leg", "Foot")
		if arm.is_empty() or leg.is_empty():
			return false
		_arms.append(arm)
		_legs.append(leg)
	active = false
	name = "TraversalPose"
	skeleton.add_child(self)
	return true


func _chain(side: String, limb: String, end: String) -> PackedInt32Array:
	var chain := PackedInt32Array([_rig.find_bone(side + "Upper" + limb),
		_rig.find_bone(side + "Lower" + limb), _rig.find_bone(side + end)])
	if -1 in chain:
		return PackedInt32Array()
	for i in [1, 2]:
		if _rig.get_bone_parent(chain[i]) != chain[i - 1] or _rig.get_bone_rest(chain[i]).origin.y < 0.20:
			return PackedInt32Array()
	return chain


## Logical coordinates stay on the navigation plane. Return the displacement
## of just the drawn rig, including the ballistic portion of an airborne step.
func sample(delta: float, mode: StringName, pos: Vector3, segment: NavGraph.PathSegment,
		phase := 0.0, weariness := 0.0, turn_angle := 0.0, next_edge := NavGraph.EdgeType.WALK) -> Vector3:
	_slouch = move_toward(_slouch, weariness * 0.11, 0.38 * delta)
	_turn = move_toward(_turn, clampf(turn_angle, -1.0, 1.0), 8.0 * delta)
	var low := mode == &"crouch_walk" or mode == &"crouch"
	var was_low := _mode == &"crouch_walk" or _mode == &"crouch"
	if low:
		if not was_low:
			influence = 1.0 if _low_crossing else 0.0
			_moving = 0.0
		_low_crossing = false
		influence = move_toward(influence, 1.0, delta * 5.8)
		_mode = mode
		_breath = fmod(_breath + delta * 2.6, TAU)
		_moving = move_toward(_moving, 1.0 if mode == &"crouch_walk" else 0.0, delta * 5.6)
		if segment and next_edge != NavGraph.EdgeType.WALK:
			var remaining := absf(segment.to_pos.x - pos.x)
			if next_edge in [NavGraph.EdgeType.STAIR, NavGraph.EdgeType.LADDER]:
				influence = minf(influence, smoothstep(0.0, 0.38, remaining))
			else:
				_moving = minf(_moving, remaining / 0.30)
		_stride = phase
		active = true
		return Vector3.ZERO
	if _mode != mode:
		_low_crossing = was_low and mode in [&"mantle", &"jump", &"drop"]
	if segment == null or mode not in [&"ladder", &"stair", &"jump", &"mantle", &"drop"]:
		if was_low:
			influence = move_toward(influence, 0.0, delta * 7.0)
			if influence > 0.0:
				return Vector3.ZERO
		_mode = mode
		active = mode in [&"walk", &"run", &"idle"] and (_slouch > 0.0 or _turn != 0.0)
		influence = 1.0
		return Vector3.ZERO

	active = true
	_mode = mode
	var span := segment.to_pos - segment.from_pos
	_rise = span.y
	_run = absf(span.x)
	_t = clampf((pos - segment.from_pos).dot(span) / maxf(span.length_squared(), 0.0001), 0.0, 1.0)
	if mode == &"ladder" or mode == &"stair":
		# The pathfinder may split the segment at an arbitrary reversal point.
		var bottom := segment.to_pos.y - (STOREY if _rise > 0.0 else 0.0)
		_height = clampf(pos.y - bottom, 0.0, STOREY)
		influence = smoothstep(0.0, 0.33, minf(_height, STOREY - _height))
		var approach := 0.0
		if mode == &"ladder":
			_depth = Passage.LADDER_Z * smoothstep(0.0, 0.52, _height) * (1.0 - smoothstep(2.52, STOREY, _height))
			# Get close enough to grasp a rung before lifting off the floor.
			approach = 0.22 * (1.0 - exp(-_height / 0.22)) * (1.0 - smoothstep(0.22, 1.70, _height))
			_height -= approach
		else:
			_depth = Passage.STAIR_Z * smoothstep(0.0, 0.76, _height) * (1.0 - smoothstep(2.52, STOREY, _height))
		var settle := (STOREY - _height) * (1.0 - influence) if _height > STOREY * 0.5 else 0.0
		return Vector3(0, settle - approach, _depth)
	_cross_weight = smoothstep(0.0, 0.23, minf(_t, 1.0 - _t))
	influence = 1.0 if _low_crossing else _cross_weight
	if mode == &"mantle":
		# The pelvis stays outside the deck until the supporting knee clears it.
		_mantle_lag = 0.96 * (_t - smoothstep(0.46, 1.0, _t))
		var settle := _rise * (1.0 - _t) * (1.0 - _cross_weight) if _t > 0.5 else -_rise * _t * (1.0 - _cross_weight)
		settle += 0.019 * sin(PI * _cross_weight) if _t > 0.5 else 0.0
		return Vector3(-signf(span.x) * _run * _mantle_lag, settle, 0.0)
	if mode == &"jump":
		# Continuous vertical speed into takeoff and out of the landing.
		return Vector3.UP * (0.28 * pow(sin(PI * _t), 2))
	if mode == &"drop":
		# Step past the lip before gravity takes over. The trailing boot must
		# clear the boards even when descending towards the left.
		var fall := smoothstep(0.0, 1.0, pow(clampf((_t - 0.21) / 0.68, 0, 1), 1.42))
		var push := 0.14 * sin(PI * smoothstep(0.10, 0.91, _t))
		return Vector3(signf(span.x) * push, _rise * (fall - _t), 0.0)
	return Vector3.ZERO


func _process_modification_with_delta(_delta: float) -> void:
	match _mode:
		&"ladder": _ladder()
		&"stair": _stairs()
		&"crouch", &"crouch_walk": _low_walk()
		&"walk", &"run", &"idle":
			# Hunch from the spine. Tilting the entire rig around its origin
			# lifts the rear heel and sinks the forward boot into the floor.
			_offset(_spine, _slouch * 0.55, _turn * 0.11)
			_offset(_chest, _slouch * 0.45, _turn * 0.14)
			_offset(_head, -_slouch * 0.44, _turn * 0.37)
		&"mantle", &"jump", &"drop": _cross_ledge()


## Crouching at a lip and landing low on the far side must not pass through
## upright Idle. Capture local transforms only during these short blends.
func _cross_ledge() -> void:
	var base: Array[Transform3D] = []
	if _low_crossing and _cross_weight < 1.0:
		_low_walk(0.0)
		for i in _rig.get_bone_count():
			base.append(_rig.get_bone_pose(i))
	if _mode == &"mantle":
		_mantle()
	else:
		_airborne()
	for i in base.size():
		_rig.set_bone_pose(i, base[i].interpolate_with(_rig.get_bone_pose(i), _cross_weight))


func _offset(bone: int, pitch: float, yaw: float) -> void:
	var rotation := _rig.get_bone_pose_rotation(bone)
	_rig.set_bone_pose_rotation(bone, rotation * Quaternion.from_euler(Vector3(pitch, yaw, 0)))


func _torso(height: float, lean: float, gaze: float, twist: float = 0.0, forward: float = 0.0) -> void:
	_rig.set_bone_pose_position(_hips, Vector3(0.0, height, forward))
	_rig.set_bone_pose_rotation(_hips, Quaternion.IDENTITY)
	_rig.set_bone_pose_rotation(_spine, Quaternion(Vector3.RIGHT, lean * 0.54))
	_rig.set_bone_pose_rotation(_chest, Quaternion(Vector3.UP, twist) * Quaternion(Vector3.RIGHT, lean * 0.46))
	_rig.set_bone_pose_rotation(_head, Quaternion(Vector3.RIGHT, gaze - lean))


## Two-link inverse kinematics with fixed bone lengths. The elbow bends back
## and out, the knee bends forward. Reject unreachable targets without scaling
## or translating bones, which would stretch the coat and boots.
func _reach(chain: PackedInt32Array, target: Vector3, pole: Vector3) -> void:
	var start := _rig.get_bone_global_pose(chain[0]).origin
	var a := _rig.get_bone_rest(chain[1]).origin.y
	var b := _rig.get_bone_rest(chain[2]).origin.y
	var ray := target - start
	var length := clampf(ray.length(), absf(a - b) + 0.001, a + b - 0.001)
	var direction := ray.normalized() if not ray.is_zero_approx() else Vector3.DOWN
	var mid := (length * length + a * a - b * b) / (2.0 * length)
	var bend := (pole - direction * pole.dot(direction)).normalized()
	var joint := direction * mid + bend * sqrt(maxf(0.0, a * a - mid * mid))
	_aim(chain[0], joint.normalized())
	_aim(chain[1], (direction * length - joint).normalized())


func _aim(bone: int, axis: Vector3) -> void:
	var lateral := Vector3.LEFT if absf(axis.x) < 0.999 else Vector3.UP
	var normal := lateral.cross(axis).normalized()
	_rotate(bone, Basis(axis.cross(normal), axis, normal))


func _rotate(bone: int, basis: Basis) -> void:
	var parent := _rig.get_bone_global_pose(_rig.get_bone_parent(bone)).basis.orthonormalized()
	_rig.set_bone_pose_rotation(bone, (parent.transposed() * basis).get_rotation_quaternion())


func _foot(side: int, forward: float, sole: float, width: float = 0.095, pitch: float = 0.0) -> void:
	var chain := _legs[0 if side == LEFT else 1]
	var ankle := ANKLE * cos(pitch) + maxf(0.065 * sin(pitch), -0.191 * sin(pitch))
	_reach(chain, Vector3(side * width, sole + ankle, forward), Vector3(side * 0.09, 0, 1))
	_rotate(chain[2], Basis(Vector3.RIGHT, -pitch) * _rig.get_bone_global_rest(chain[2]).basis.orthonormalized())


func _hand(side: int, forward: float, y: float, width: float = 0.19) -> void:
	var chain := _arms[0 if side == LEFT else 1]
	_reach(chain, Vector3(side * width, y, forward), Vector3(side * 0.54, -1, -0.52))
	_rig.set_bone_pose_rotation(chain[2], _rig.get_bone_rest(chain[2]).basis.get_rotation_quaternion())


## Let a free arm swing about the shoulder. Solving to an unconstrained
## wrist instead used to flip the elbow when its target crossed the pole.
func _swing_arm(side: int, angle: float, flexion: float, outward: float) -> void:
	var chain := _arms[0 if side == LEFT else 1]
	_aim(chain[0], Vector3(side * outward, -cos(angle), sin(angle)).normalized())
	_aim(chain[1], Vector3(side * 0.018, -cos(angle + flexion), sin(angle + flexion)).normalized())
	_rig.set_bone_pose_rotation(chain[2], _rig.get_bone_rest(chain[2]).basis.get_rotation_quaternion())


## Alternating contacts, indexed from the floor. For almost half a cycle the
## limb stays on one rung, then clears it and transfers to the next.
func _rung(level: float, side: int) -> Vector2:
	var step := (level - Passage.FIRST_RUNG) / Passage.RUNG_HEIGHT + 0.52
	var phase := fposmod(step + (1.0 if side == LEFT else 0.0), 2.0)
	var release := smoothstep(0.86, 1.96, phase)
	var index := clampf(step - phase + 2.0 * release, -1.0, Passage.RUNG_COUNT - 1.0)
	return Vector2(maxf(0.0, Passage.FIRST_RUNG + Passage.RUNG_HEIGHT * index), sin(release * PI))


func _ladder() -> void:
	var h := _height
	var enter := smoothstep(0.0, 0.31, h)
	var brace := smoothstep(1.88, 2.58, h)
	var stand := smoothstep(2.75, STOREY, h)
	var lean := 0.16 + 0.39 * brace - 0.42 * stand
	var weight := sin(TAU * (h - Passage.FIRST_RUNG) / Passage.RUNG_HEIGHT)
	var hip := lerpf(0.86, 0.71, enter) + 0.035 * brace + 0.115 * stand
	hip -= 0.012 * weight * enter * (1.0 - brace)
	_torso(hip, lean, lerpf(-0.19, 0.22, brace), 0.18 * brace * (1.0 - stand))

	for side: int in [LEFT, RIGHT]:
		var left := side == LEFT
		# Transfer the hands to the rail caps, bend the elbows, then let go
		# one at a time as the first boot takes weight on the landing.
		var grip := _rung(h + 1.36, -side)
		# Avoid reaching for a second rung before the first contact is secure.
		grip.x = lerpf(1.71 if left else 1.42, grip.x, smoothstep(0.26, 0.64, h))
		var cap := smoothstep(2.02 if left else 2.09, 2.35 if left else 2.39, h)
		var release := smoothstep(2.60 if left else 2.69, 2.86 if left else 2.98, h)
		var hold := enter * (1.0 - release)
		var palm_y := lerpf(grip.x, Passage.RAIL_TOP, cap) - h
		var palm_z := Passage.LADDER_REACH - 0.05 - 0.07 * grip.y * (1.0 - cap)
		palm_z += (Passage.LADDER_Z - _depth) * cos(Passage.LADDER_YAW)
		var width := lerpf(0.16, 0.25, cap) + side * (_depth - Passage.LADDER_Z) * sin(Passage.LADDER_YAW)
		_hand(side, lerpf(0.12, palm_z, hold), lerpf(hip + 0.02, palm_y, hold), lerpf(0.21, width, hold))

		var boot := _rung(h, side)
		var transfer := smoothstep(2.28 if left else 2.53, 2.85 if left else 3.10, h)
		var lift := sin(PI * transfer)
		var sole := lerpf(minf(boot.x, 2.29 if left else 2.58), STOREY, transfer) - h + 0.12 * lift
		var forward := lerpf(0.245 - 0.11 * boot.y * (1.0 - transfer), side * 0.10, transfer)
		# The near foot stays behind until the far foot is on the deck.
		var spread := 0.095 + (0.14 if left else 0.07) * lift
		_foot(side, lerpf(0.04, forward, enter), sole, spread)


func _stairs() -> void:
	var step_height := STOREY / Passage.TREAD_COUNT
	var tread := step_height * _run / maxf(absf(_rise), 0.001)
	var number := _height / step_height
	var up := _rise > 0.0
	var hip := 0.833 - 0.011 * cos(TAU * number)
	_torso(hip, 0.30 if up else 0.11, 0.06 if up else 0.24, 0.07 * sin(PI * number))
	for side: int in [LEFT, RIGHT]:
		var phase := fposmod(number + 1.0 + (1.0 if side == LEFT else 0.0), 2.0)
		var planted := number + 1.0 - phase
		var swing := smoothstep(0.96, 1.98, phase)
		var index := planted + 2.0 * swing
		var level := clampf(planted + 2.0 * smoothstep(0.99, 1.93, phase), 0, Passage.TREAD_COUNT)
		var sole := level * step_height - _height + 0.06 * sin(PI * swing)
		# The toe and heel need different clearances on a narrow step.
		var forward := (index - number) * tread * signf(_rise) - (0.217 if up else -0.096)
		_foot(side, forward, sole)
		var swing_angle := -0.22 * side * cos(PI * number - 0.22) * signf(_rise)
		_swing_arm(side, -0.08 + swing_angle, 0.58 + 0.24 * swing_angle, 0.10)


func _low_walk(movement := _moving) -> void:
	var weight := smoothstep(0.0, 1.0, movement)
	var angle := _stride * TAU
	var breath := sin(_breath)
	var hip := 0.654 + 0.006 * breath - 0.014 * weight * cos(2.0 * angle)
	var lean := 0.55 + 0.065 * weight + 0.014 * breath + 0.3 * _slouch
	_torso(hip, lean, 0.09, 0.10 * weight * cos(angle) + _turn * 0.18, -0.08)
	_offset(_head, 0.0, _turn * 0.29)
	for side: int in [LEFT, RIGHT]:
		var phase := fposmod(_stride + (0.5 if side == RIGHT else 0.0), 1.0)
		# Keep the sole still until the other boot accepts the weight, then
		# roll over the toe and recover with a low, bent-knee step.
		var swing := smoothstep(0.54, 0.99, phase)
		var pitch := -0.38 * smoothstep(0.36, 0.62, phase) * (1.0 - smoothstep(0.62, 0.92, phase))
		var forward := 0.295 - LOW_CYCLE * (phase - swing) + 0.191 * (1.0 - cos(pitch)) - ANKLE * sin(pitch)
		_foot(side, lerpf(0.13 * side, forward, weight), 0.054 * sin(PI * swing) * weight, 0.115, pitch * weight)
		var arm := -side * cos(angle - 0.24) * weight
		_swing_arm(side, -0.21 + 0.30 * arm, 0.86 + 0.23 * arm + 0.05 * side, 0.15)


func _mantle() -> void:
	var t := _t
	var press := smoothstep(0.0, 0.23, t) * (1.0 - smoothstep(0.53, 0.92, t))
	var ledge := _rise * (1.0 - t)
	var hip := 0.87 - 0.20 * smoothstep(0.02, 0.22, t) + 0.20 * smoothstep(0.29, 0.72, t)
	# Keep the hand braced until the lead knee clears the platform.
	hip -= 0.020 * smoothstep(0.31, 0.53, t) * (1.0 - smoothstep(0.56, 0.77, t))
	var progress := t - _mantle_lag
	var leg_progress := t - 0.16 * sin(PI * smoothstep(0.02, 0.90, t))
	_torso(hip, 0.17 + 0.74 * press, 0.14, 0.14 * press)
	for side: int in [LEFT, RIGHT]:
		var left := side == LEFT
		var reach := smoothstep(0.0, 0.23, t) * (1.0 - smoothstep(0.41 if left else 0.48, 0.84, t))
		_hand(side, lerpf(0.18, _run * (0.535 - progress), reach), lerpf(hip + 0.06, ledge + 0.08, reach), 0.225)
		var over := smoothstep(0.12 if left else 0.36, 0.57 if left else 0.78, t)
		var sole := _rise * (over - t) + 0.125 * sin(PI * over)
		var swing := smoothstep(0.36 if left else 0.62, 0.67 if left else 0.92, t)
		var forward := _run * (lerpf(0.08, 0.82 if left else 0.94, swing) - leg_progress)
		if left:
			forward += 0.085 * smoothstep(0.50, 0.64, t) * (1.0 - smoothstep(0.60, 0.86, t))
		_foot(side, forward, sole, 0.12)


func _airborne() -> void:
	var dropping := _mode == &"drop"
	var flight := sin(PI * _t)
	var tuck := smoothstep(0.08, 0.46, _t) * (1.0 - smoothstep(0.53, 0.93, _t))
	var push := pow(sin(PI * clampf(_t / 0.33, 0.0, 1.0)), 2)
	var land := pow(sin(PI * clampf((_t - 0.64) / 0.36, 0.0, 1.0)), 2)
	var compress := push * (0.048 if dropping else 0.086) + land * (0.17 if dropping else 0.115)
	var hip := 0.847 - compress
	_torso(hip, 0.17 + compress * 1.05 + 0.09 * flight, 0.15, -0.08 * flight)
	for side: int in [LEFT, RIGHT]:
		var lead := side == LEFT
		var reach := side * 0.095 + (0.21 if lead else -0.235) * tuck
		if dropping:
			reach = 0.09 + 0.16 * tuck if lead else -0.12 + 0.18 * sin(PI * smoothstep(0.26, 0.93, _t))
		var lift := (0.11 if lead else 0.15) * tuck
		_foot(side, reach, lift, 0.10, -0.32 * tuck if not lead else 0.0)
		var swing := -0.10 + (-0.44 if lead else 0.57) * flight
		_swing_arm(side, swing, 0.38 + (0.12 if lead else 0.49) * flight, 0.10 + 0.19 * flight)
