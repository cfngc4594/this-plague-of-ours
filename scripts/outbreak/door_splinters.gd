extends MultiMeshInstance3D

## Small pieces of paint and dry wood from a single blow. One draw call,
## no physics bodies, no changes to the campaign's random sequence.
const AIR_TIME := 0.84
var _age := 0.0
var _offsets: Array[Vector3] = []
var _speeds: Array[Vector3] = []
var _sizes: Array[Vector3] = []


func scatter(origin: Vector3, impact: DoorIntegrity) -> void:
	position = origin
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 31691 + impact.remaining
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var chip := BoxMesh.new()
	chip.material = paint
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.use_colors = true
	pieces.mesh = chip
	var broken := impact.remaining == 0
	pieces.instance_count = 18 if broken else 6
	for i in pieces.instance_count:
		var length := rng.randf_range(0.055, 0.21 if broken else 0.1)
		var side := impact.direction * (-0.55 if i % 4 == 0 else 1.0)
		_sizes.append(Vector3(length, length * 0.26, 0.02))
		_offsets.append(Vector3(0, rng.randf_range(0.8, 1.85), rng.randf_range(-0.17, 0.18)))
		_speeds.append(Vector3(rng.randf_range(0.4, 2.9) * side, rng.randf_range(-1.1, 2.4), rng.randf_range(-0.6, 0.6)))
		pieces.set_instance_color(i, Color("5d382d").lerp(Color("dbbb8b"), rng.randf()))
	multimesh = pieces
	_update()


func _process(delta: float) -> void:
	if not GameState.is_clock_running():
		return
	_age += delta * GameState.time_scale
	if _age >= AIR_TIME:
		queue_free()
	else:
		_update()


func _update() -> void:
	var size_scale := 1.0 - smoothstep(0.43, AIR_TIME, _age)
	for i in _offsets.size():
		var at := _offsets[i] + _speeds[i] * _age + Vector3.DOWN * (5.4 * _age * _age)
		at.y = maxf(0.045, at.y)
		var tilt := sin(i * 19.3) * (1.9 + _age * 16) * smoothstep(0.05, 0.17, at.y)
		var basis := Basis(Vector3.BACK, tilt).scaled_local(_sizes[i] * size_scale)
		multimesh.set_instance_transform(i, Transform3D(basis, at))
