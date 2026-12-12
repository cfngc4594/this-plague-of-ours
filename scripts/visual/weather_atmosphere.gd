class_name WeatherAtmosphere
extends Node3D

## Lightweight WebGL2 / GL Compatibility safe atmospheric particle effects:
## 1. Cold-wave exterior slanted snowfall (`ColdWaveSnowBack`, `ColdWaveSnowPorch`)
## 2. Subtle floating indoor dust motes (`IndoorDustMotes`) catching room lamplight (ref_01/02/04)
## 3. Night scavenging rain behind the cutaway, visible through windows and in the street.
## Strictly uses CPUParticles3D + unshaded quad billboards under `Visual` (zero extra lights,
## zero GPU transform-feedback shaders, safe in headless & WebGL2).

var _visual_root: Node3D
var _snow_root: Node3D
var _snow_back: CPUParticles3D
var _snow_side: CPUParticles3D
var _dust_motes: CPUParticles3D
var _ambient_flurry: CPUParticles3D
var _rain: CPUParticles3D
var _cold_active: bool = false


func setup() -> void:
	name = "WeatherAtmosphere"
	_visual_root = Node3D.new()
	_visual_root.name = "Visual"
	add_child(_visual_root)

	var halo_tex: Texture2D = ProceduralMaterials.get_lamp_halo_texture()

	# ---- 1. Cold-Wave Snowfall Subtree ----
	_snow_root = Node3D.new()
	_snow_root.name = "ColdWaveSnow"
	_visual_root.add_child(_snow_root)

	var flake_mat := StandardMaterial3D.new()
	flake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flake_mat.albedo_color = Color(0.86, 0.92, 0.98, 0.76)
	flake_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flake_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if halo_tex != null:
		flake_mat.albedo_texture = halo_tex

	var flake_mesh := QuadMesh.new()
	flake_mesh.size = Vector2(0.13, 0.13)
	flake_mesh.material = flake_mat

	_snow_back = CPUParticles3D.new()
	_snow_back.name = "ColdWaveSnowBack"
	_snow_back.mesh = flake_mesh
	_snow_back.amount = 156
	_snow_back.lifetime = 5.4
	_snow_back.preprocess = 3.6
	_snow_back.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow_back.emission_box_extents = Vector3(17.5, 0.8, 1.7)
	_snow_back.position = Vector3(0.0, 11.2, -7.2)
	_snow_back.direction = Vector3(-0.35, -1.0, 0.0)
	_snow_back.spread = 14.0
	_snow_back.gravity = Vector3(-0.45, -1.35, 0.0)
	_snow_back.initial_velocity_min = 1.1
	_snow_back.initial_velocity_max = 2.2
	_snow_back.scale_amount_min = 0.75
	_snow_back.scale_amount_max = 1.45
	_snow_back.emitting = false
	_snow_root.add_child(_snow_back)

	_snow_side = CPUParticles3D.new()
	_snow_side.name = "ColdWaveSnowPorch"
	_snow_side.mesh = flake_mesh
	_snow_side.amount = 44
	_snow_side.lifetime = 4.2
	_snow_side.preprocess = 1.5
	_snow_side.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow_side.emission_box_extents = Vector3(2.8, 0.6, 1.4)
	_snow_side.position = Vector3(-11.4, 8.8, -0.5)
	_snow_side.direction = Vector3(-0.30, -1.0, 0.0)
	_snow_side.spread = 12.0
	_snow_side.gravity = Vector3(-0.35, -1.25, 0.0)
	_snow_side.initial_velocity_min = 0.9
	_snow_side.initial_velocity_max = 1.7
	_snow_side.scale_amount_min = 0.7
	_snow_side.scale_amount_max = 1.25
	_snow_side.emitting = false
	_snow_root.add_child(_snow_side)
	_snow_root.visible = false

	# ---- 2. Subtle Floating Indoor Dust Motes (WebGL2 safe, ultra-lightweight!) ----
	var dust_mat := StandardMaterial3D.new()
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dust_mat.albedo_color = Color(0.92, 0.86, 0.76, 0.24)
	dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dust_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dust_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if halo_tex != null:
		dust_mat.albedo_texture = halo_tex

	var dust_mesh := QuadMesh.new()
	dust_mesh.size = Vector2(0.055, 0.055)
	dust_mesh.material = dust_mat

	_dust_motes = CPUParticles3D.new()
	_dust_motes.name = "IndoorDustMotes"
	_dust_motes.mesh = dust_mesh
	_dust_motes.amount = 44
	_dust_motes.lifetime = 8.5
	_dust_motes.preprocess = 3.0
	_dust_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust_motes.emission_box_extents = Vector3(8.0, 2.8, 1.4)
	_dust_motes.position = Vector3(0.0, 3.2, -0.3)
	_dust_motes.direction = Vector3(0.15, 0.25, 0.0)
	_dust_motes.spread = 180.0
	_dust_motes.gravity = Vector3(0.0, -0.025, 0.0)
	_dust_motes.initial_velocity_min = 0.03
	_dust_motes.initial_velocity_max = 0.10
	_dust_motes.scale_amount_min = 0.65
	_dust_motes.scale_amount_max = 1.45
	_dust_motes.emitting = true
	_visual_root.add_child(_dust_motes)

	# ---- 3. Gentle Ambient Overcast Mist / Ash Flurry (always subtle in bleak winter air, ref_01!) ----
	var mist_mat := StandardMaterial3D.new()
	mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_mat.albedo_color = Color(0.88, 0.92, 0.96, 0.55)
	mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mist_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if halo_tex != null:
		mist_mat.albedo_texture = halo_tex
	var mist_mesh := QuadMesh.new()
	mist_mesh.size = Vector2(0.105, 0.105)
	mist_mesh.material = mist_mat

	_ambient_flurry = CPUParticles3D.new()
	_ambient_flurry.name = "OvercastFlurry"
	_ambient_flurry.mesh = mist_mesh
	_ambient_flurry.amount = 80
	_ambient_flurry.lifetime = 6.2
	_ambient_flurry.preprocess = 4.4
	_ambient_flurry.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ambient_flurry.emission_box_extents = Vector3(17.5, 1.0, 1.4)
	_ambient_flurry.position = Vector3(0.0, 11.4, -6.6)
	_ambient_flurry.direction = Vector3(-0.42, -1.0, 0.0)
	_ambient_flurry.spread = 16.0
	_ambient_flurry.gravity = Vector3(-0.28, -0.85, 0.0)
	_ambient_flurry.initial_velocity_min = 0.75
	_ambient_flurry.initial_velocity_max = 1.45
	_ambient_flurry.scale_amount_min = 0.65
	_ambient_flurry.scale_amount_max = 1.25
	_visual_root.add_child(_ambient_flurry)

	_rain = _make_night_rain()
	_visual_root.add_child(_rain)
	GameState.game_mode_changed.connect(_on_game_mode_changed)
	_on_game_mode_changed(GameState.game_mode, GameState.get_active_location_id())


func _make_night_rain() -> CPUParticles3D:
	# A single instanced strip with fading ends. The side-view camera always faces
	# down -Z, so aligning each quad's Y axis with velocity also aligns the streak.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.18, 0.76, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)
	])
	var streak := GradientTexture2D.new()
	streak.width = 4
	streak.height = 32
	streak.fill_to = Vector2.DOWN
	streak.gradient = gradient

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.72, 0.84, 0.87, 0.38)
	mat.albedo_texture = streak
	var drop := QuadMesh.new()
	drop.size = Vector2(0.019, 0.27)
	drop.material = mat

	var rain := CPUParticles3D.new()
	rain.name = "NightRain"
	rain.mesh = drop
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.amount = 480
	rain.lifetime = 1.95
	rain.preprocess = rain.lifetime
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	# Even at maximum spread, every drop stays behind the back wall (Z = -2.36).
	rain.emission_box_extents = Vector3(21.0, 0.45, 1.5)
	rain.position = Vector3(2.3, 14.2, -5.0)
	rain.direction = Vector3(-0.30, -1.0, 0.0).normalized()
	rain.spread = 1.5
	rain.gravity = Vector3(-0.5, -1.5, 0.0)
	rain.initial_velocity_min = 6.7
	rain.initial_velocity_max = 8.8
	rain.particle_flag_align_y = true
	rain.scale_amount_min = 0.65
	rain.scale_amount_max = 1.32
	rain.emitting = false
	return rain


func _on_game_mode_changed(mode: int, _location_id: StringName) -> void:
	var night := mode == GameState.GameMode.NIGHT_SCAVENGE
	_rain.visible = night
	_rain.emitting = night
	_ambient_flurry.visible = not night
	_ambient_flurry.emitting = not night
	if night:
		set_cold_wave_active(false)


func set_cold_wave_active(active: bool) -> void:
	_cold_active = active
	if _snow_root != null:
		_snow_root.visible = active
	if _snow_back != null:
		_snow_back.emitting = active
	if _snow_side != null:
		_snow_side.emitting = active


func is_cold_wave_active() -> bool:
	return _cold_active
