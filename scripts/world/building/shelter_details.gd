extends CutawaySection

## Details are children of the occupied shelter. A restored scene gets the
## same broken tiles and water stains, but the day and temperature can change.
const GRAIN := preload("res://assets/textures/paper_grain.png")
var _glass: Array[ShaderMaterial] = []
var _line: Node3D
var _drop: MeshInstance3D
var _ripple: MeshInstance3D
var _tallies: Array[MeshInstance3D] = []
var _elapsed := 0.0
var _ice := 0.0
var _shown_day := -1


func build(mats: ProceduralMaterials) -> void:
	materials = mats
	name = "ShelterDetails"
	_line = get_parent().get_node("InteriorDecorVisual/UpperFloor/Line10")
	_rooftop()
	_windows()
	_leak()
	_dates()
	GameState.temperature_changed.connect(_temperature)
	_temperature(GameState.run_state.get_indoor_temperature(), GameState.run_state.get_outside_temperature(), GameState.run_state.is_cold_wave_day())


func _rooftop() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 38517
	var roof := ShelterLayoutConfig.ROOF_Y
	var snow := materials.make_room_wall_material(Color("afb6c2"))
	ProceduralMaterials.set_material_emission(snow, Color("ccd6df"), 0.28)
	for i in 26:
		var drift := _add_box(self, "SnowLip", Vector3(rng.randf_range(0.48, 1.29), rng.randf_range(0.06, 0.14), 0.63),
			Vector3(-8.63 + i * 0.69, roof + 0.43, 1.84), snow, false)
		drift.rotation.z = rng.randf_range(-0.057, 0.046)
	# Old television aerial above the heating riser.
	var base := Vector3(5.42, roof + 0.28, 0.78)
	var mast := _add_cylinder(self, "BentAerial", 0.032, 2.43, base + Vector3(0.29, 0.92, 0), materials.cut_black, false)
	mast.rotation.z = -0.29
	var tip := base + Vector3(0.59, 1.96, 0)
	var beam := _add_box(self, "Dipole", Vector3(1.62, 0.038, 0.04), tip, materials.cut_black, false)
	beam.rotation.z = 0.25
	for i in [-2, -1, 0, 1, 2]:
		var bar := _add_box(self, "Receiver", Vector3(0.03, 0.59 - i * 0.08, 0.04), tip + Vector3(i * 0.33, i * 0.084, 0), materials.cut_black, false)
		bar.rotation.z = rng.randf_range(-0.73, -0.56) if i != 2 else 0.43
	_hang_cable(self, tip - Vector3(0.03, 0.16, 0.0), Vector3(3.7, roof + 0.86, 0.42), 0.58)
	_hang_cable(self, base, Vector3(8.94, roof + 0.28, 1.71), 0.15)
	# Jagged clods visible where the floor slab cuts into the earth.
	for i in 36:
		var x := rng.randf_range(-11.3, 11.0)
		var clod := _add_box(self, "Foundation", Vector3(rng.randf_range(0.26, 1.1), rng.randf_range(0.045, 0.19), 0.18), Vector3(x, -0.092, 2.09), materials.rubble_mat if i % 3 else materials.wood_dark, false)
		clod.rotation = Vector3(rng.randf_range(-0.54, 0.44), 0, rng.randf_range(-0.24, 0.24))


func _windows() -> void:
	for bay in ShelterLayoutConfig.get_room_bays():
		if not bay.has_window:
			continue
		var x: float = bay.window_x
		var y: float = ShelterLayoutConfig.FLOOR_LEVELS[bay.floor]
		var pane := QuadMesh.new()
		pane.size = Vector2(1.39, 1.49)
		var fog := ShaderMaterial.new()
		fog.shader = preload("res://shaders/winter_glass.gdshader")
		fog.set_shader_parameter("dust", GRAIN)
		fog.set_shader_parameter("seed", x)
		_glass.append(fog)
		var glass := MeshInstance3D.new()
		glass.name = "Condensation"
		glass.mesh = pane
		glass.material_override = fog
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glass.position = Vector3(x, y + 1.72, -1.86)
		add_child(glass)
		if bay.id in ["u_hall_west", "g_left"]:
			var side := 1.0 if bay.floor == 0 else -1.0
			var veil := MeshInstance3D.new()
			veil.name = "Curtain"
			var strip := QuadMesh.new()
			strip.size = Vector2(0.48, 1.94)
			strip.subdivide_width = 24
			strip.subdivide_depth = 9
			veil.mesh = strip
			var cotton := ShaderMaterial.new()
			cotton.shader = preload("res://shaders/worn_curtain.gdshader")
			cotton.set_shader_parameter("fabric", GRAIN)
			cotton.set_shader_parameter("offset", x)
			veil.material_override = cotton
			veil.position = Vector3(x + side * 0.72, y + 1.7, -1.65)
			veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(veil)
			_add_box(self, "CurtainRail", Vector3(2.18, 0.049, 0.07), Vector3(x, y + 2.69, -1.65), materials.wood_dark, false)


func _leak() -> void:
	var pool := Vector3(5.47, 3.218, -0.59)
	var water := StandardMaterial3D.new()
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water.albedo_color = Color(0.38, 0.45, 0.52, 0.33)
	var shape := _add_cylinder(self, "DampFloor", 0.36, 0.009, pool, water, false)
	shape.scale = Vector3(1.55, 1.0, 0.86)
	_add_cylinder(self, "Spill", 0.23, 0.009, pool + Vector3(0.38, 0, -0.15), water, false)
	var silver := water.duplicate() as StandardMaterial3D
	silver.albedo_color = Color(0.83, 0.89, 0.97, 0.66)
	_drop = _add_cylinder(self, "Drip", 0.016, 0.095, pool, silver, false)
	_ripple = MeshInstance3D.new()
	_ripple.name = "Ripple"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.28
	ring.outer_radius = 0.305
	ring.rings = 16
	ring.ring_segments = 5
	_ripple.mesh = ring
	_ripple.material_override = silver
	_ripple.position = pool + Vector3.UP * 0.016
	_ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ripple)


func _dates() -> void:
	var chalk := StandardMaterial3D.new()
	chalk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	chalk.albedo_color = Color("bbb4a4")
	for i in 25:
		var slash := i % 5 == 4
		var size_3d := Vector3(0.024, 0.39 if slash else 0.23, 0.015)
		var mark := _add_box(self, "ChalkMark", size_3d, Vector3(0, 2.12, -1.77), chalk, false)
		mark.position.x = -2.37 + (i / 5) * 0.44 + (0.148 if slash else 0.084 * (i % 5))
		mark.rotation.z = 1.17 if slash else 0.11 * sin(i * 8.0 + 0.3)
		_tallies.append(mark)


func _temperature(inside: float, outside: float, cold: bool) -> void:
	_ice = clampf((12.0 - inside) / 12.0 + (0.34 if cold else 0.0) + maxf(-outside, 0) * 0.018, 0.0, 1.0)
	for fog in _glass:
		fog.set_shader_parameter("chill", _ice)
	var day := GameState.run_state.day
	if day != _shown_day:
		_shown_day = day
		for i in _tallies.size():
			_tallies[i].visible = i < day


func _process(delta: float) -> void:
	if not GameState.is_clock_running():
		return
	_elapsed += delta
	_line.rotation.x = 0.091 * sin(_elapsed * 1.43) + 0.038 * sin(_elapsed * 3.14)
	var t := fmod(_elapsed, 2.16)
	var dripping := _ice < 0.92
	_drop.visible = dripping and t < 0.76
	_drop.position.y = 6.05 - 2.81 * pow(minf(t / 0.76, 1.0), 2.0)
	_ripple.visible = dripping and t >= 0.76 and t < 1.51
	if _ripple.visible:
		_ripple.scale = Vector3.ONE * (0.07 + (t - 0.76) * 1.27)


func _exit_tree() -> void:
	if GameState.temperature_changed.is_connected(_temperature):
		GameState.temperature_changed.disconnect(_temperature)
