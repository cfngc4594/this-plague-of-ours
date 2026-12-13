@tool
class_name ProceduralMaterials
extends RefCounted

## Stage 6 World-Space Charcoal Cross-Hatching Material Factory (WebGL2 / GL Compatibility safe).
## Uses `res://shaders/charcoal_surface.gdshader` paired with seamless weathered grunge textures
## (`grunge_plaster.png`, `grunge_wood.png`, `grunge_brick_metal.png`) and 3-tier hand-drawn
## charcoal cross-hatching textures (`hatch_light.png`, `hatch_mid.png`, `hatch_dark.png`).
## Pure-black cutaway borders stay crisp Unshaded pitch-black (`cut_black`).

const CHARCOAL_SHADER_PATH: String = "res://shaders/charcoal_surface.gdshader"
const HATCH_LIGHT_PATH: String = "res://assets/textures/hatch_light.png"
const HATCH_MID_PATH: String = "res://assets/textures/hatch_mid.png"
const HATCH_DARK_PATH: String = "res://assets/textures/hatch_dark.png"
const GRUNGE_PLASTER_PATH: String = "res://assets/textures/grunge_plaster.png"
const GRUNGE_WOOD_PATH: String = "res://assets/textures/grunge_wood.png"
const GRUNGE_BRICK_METAL_PATH: String = "res://assets/textures/grunge_brick_metal.png"
const LAMP_HALO_PATH: String = "res://assets/textures/lamp_halo.png"

const DEFAULT_CHARCOAL_STRENGTH: float = 0.86
const PRUNE_BATCH := 380

static var _shared_shader: Shader = null
static var _tex_hatch_light: Texture2D = null
static var _tex_hatch_mid: Texture2D = null
static var _tex_hatch_dark: Texture2D = null
static var _tex_plaster: Texture2D = null
static var _tex_wood: Texture2D = null
static var _tex_brick_metal: Texture2D = null
static var _tex_lamp_halo: Texture2D = null
static var _global_charcoal_enabled: bool = true
static var _live_charcoal_mats: Array[WeakRef] = []
static var _next_prune_at := PRUNE_BATCH

var cut_black: StandardMaterial3D
var exterior_wall: Material
var roof_dark: Material
var wood_dark: Material
var wood_stairs: Material
var metal_ladder: Material
var rubble_mat: Material
var cabinet_mat: Material
var cabinet_searched_mat: Material
var door_mat: Material
var bulb_emissive: StandardMaterial3D
var window_glass_glow: StandardMaterial3D
var exterior_ground: Material
var exterior_ruin: Material


func _init() -> void:
	_ensure_shared_resources()

	# Iconic pure-black unshaded cutaway planes (never lit & immune to depth fog -> stays razor pitch-black at all zoom!)
	cut_black = StandardMaterial3D.new()
	cut_black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cut_black.disable_fog = true
	cut_black.albedo_color = ShelterConstants.COLOR_CUT_BLACK

	exterior_wall = make_charcoal_material(Color(0.26, 0.27, 0.29), 0.92, 0.0, &"brick_metal", 0.65)
	roof_dark = make_charcoal_material(Color(0.13, 0.135, 0.145), 0.95, 0.0, &"brick_metal", 0.60)
	wood_dark = make_charcoal_material(Color(0.20, 0.16, 0.125), 0.88, 0.0, &"wood", 0.85)
	wood_stairs = make_charcoal_material(Color(0.34, 0.26, 0.19), 0.85, 0.0, &"wood", 0.85)
	metal_ladder = make_charcoal_material(Color(0.40, 0.41, 0.43), 0.60, 0.45, &"brick_metal", 1.05)

	rubble_mat = make_charcoal_material(Color(0.35, 0.31, 0.28), 0.96, 0.0, &"brick_metal", 0.95)
	cabinet_mat = make_charcoal_material(Color(0.38, 0.30, 0.22), 0.82, 0.0, &"wood", 0.95)
	cabinet_searched_mat = make_charcoal_material(Color(0.23, 0.21, 0.19), 0.92, 0.0, &"wood", 0.95)
	door_mat = make_charcoal_material(Color(0.34, 0.28, 0.22), 0.84, 0.0, &"wood", 0.90)

	bulb_emissive = StandardMaterial3D.new()
	bulb_emissive.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_emissive.albedo_color = Color(1.0, 0.91, 0.72, 1.0)

	# Bright cold overcast atmospheric light filtering softly through back windows (ref_01/02)
	window_glass_glow = StandardMaterial3D.new()
	window_glass_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	window_glass_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	window_glass_glow.albedo_color = Color(0.72, 0.82, 0.96, 0.32)
	window_glass_glow.cull_mode = BaseMaterial3D.CULL_DISABLED

	exterior_ground = make_charcoal_material(Color(0.68, 0.75, 0.89), 0.96, 0.0, &"plaster", 0.44)
	set_material_emission(exterior_ground, Color(0.44, 0.52, 0.68), 0.86)
	exterior_ruin = make_charcoal_material(Color(0.28, 0.33, 0.39), 0.94, 0.0, &"brick_metal", 0.42)


static func _ensure_shared_resources() -> void:
	if _shared_shader == null and ResourceLoader.exists(CHARCOAL_SHADER_PATH):
		_shared_shader = load(CHARCOAL_SHADER_PATH) as Shader
	if _tex_hatch_light == null and ResourceLoader.exists(HATCH_LIGHT_PATH):
		_tex_hatch_light = load(HATCH_LIGHT_PATH) as Texture2D
	if _tex_hatch_mid == null and ResourceLoader.exists(HATCH_MID_PATH):
		_tex_hatch_mid = load(HATCH_MID_PATH) as Texture2D
	if _tex_hatch_dark == null and ResourceLoader.exists(HATCH_DARK_PATH):
		_tex_hatch_dark = load(HATCH_DARK_PATH) as Texture2D
	if _tex_plaster == null and ResourceLoader.exists(GRUNGE_PLASTER_PATH):
		_tex_plaster = load(GRUNGE_PLASTER_PATH) as Texture2D
	if _tex_wood == null and ResourceLoader.exists(GRUNGE_WOOD_PATH):
		_tex_wood = load(GRUNGE_WOOD_PATH) as Texture2D
	if _tex_brick_metal == null and ResourceLoader.exists(GRUNGE_BRICK_METAL_PATH):
		_tex_brick_metal = load(GRUNGE_BRICK_METAL_PATH) as Texture2D
	if _tex_lamp_halo == null and ResourceLoader.exists(LAMP_HALO_PATH):
		_tex_lamp_halo = load(LAMP_HALO_PATH) as Texture2D


static func get_charcoal_surface_shader() -> Shader:
	_ensure_shared_resources()
	return _shared_shader


static func get_lamp_halo_texture() -> Texture2D:
	_ensure_shared_resources()
	return _tex_lamp_halo


static func set_global_charcoal_enabled(enabled: bool) -> void:
	_global_charcoal_enabled = enabled
	var target_strength: float = DEFAULT_CHARCOAL_STRENGTH if enabled else 0.0
	var alive: Array[WeakRef] = []
	for wr in _live_charcoal_mats:
		var obj: Variant = wr.get_ref()
		if obj is ShaderMaterial:
			(obj as ShaderMaterial).set_shader_parameter("u_charcoal_strength", target_strength)
			alive.append(wr)
	_live_charcoal_mats = alive
	_next_prune_at = alive.size() + PRUNE_BATCH


static func is_global_charcoal_enabled() -> bool:
	return _global_charcoal_enabled


static func set_material_albedo(mat: Material, color: Color) -> void:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("u_albedo_color", color)
	elif mat is StandardMaterial3D:
		(mat as StandardMaterial3D).albedo_color = color


static func get_material_albedo(mat: Material) -> Color:
	if mat is ShaderMaterial:
		var v: Variant = (mat as ShaderMaterial).get_shader_parameter("u_albedo_color")
		if v is Color:
			return v as Color
	elif mat is StandardMaterial3D:
		return (mat as StandardMaterial3D).albedo_color
	return Color.WHITE


static func set_material_emission(mat: Material, color: Color, energy: float) -> void:
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		sm.set_shader_parameter("u_emission_color", Vector3(color.r, color.g, color.b))
		sm.set_shader_parameter("u_emission_energy", energy)
	elif mat is StandardMaterial3D:
		var std := mat as StandardMaterial3D
		std.emission_enabled = energy > 0.001
		std.emission = color
		std.emission_energy_multiplier = energy


func apply_night_palette() -> void:
	window_glass_glow.albedo_color = Color(0.22, 0.30, 0.28, 0.26)
	set_material_albedo(exterior_ground, Color(0.25, 0.29, 0.33))
	set_material_emission(exterior_ground, Color.BLACK, 0.0)
	if exterior_ground is ShaderMaterial:
		exterior_ground.set_shader_parameter("u_wet_road", true)
	set_material_albedo(exterior_ruin, Color(0.14, 0.18, 0.22))
	set_material_albedo(exterior_wall, Color(0.27, 0.29, 0.31))
	set_material_albedo(roof_dark, Color(0.14, 0.155, 0.17))


func make_room_wall_material(base_color: Color) -> Material:
	return make_charcoal_material(base_color, 0.93, 0.0, &"plaster", 0.68)


func make_bay_material(bay: Dictionary, floor_y: float, is_floor: bool) -> Material:
	var room := String(bay["id"])
	var tiled := room in ["g_right", "t_right"] or room.begins_with("oc_") or room in ["rg_f0_shop", "rg_f0_counter"]
	var paper := room in ["u_left", "u_hall_east", "ah_f0_hall", "ah_f1_west", "rg_f1_office"]
	var finish := 3 if tiled else (2 if paper else 1)
	var color: Color = bay["floor_color"] if is_floor else bay["wall_color"]
	if is_floor:
		finish = 5 if tiled else 4
		color = color.lightened(0.14)
	var mat := make_charcoal_material(color, 0.90, 0.0, &"wood" if is_floor else &"plaster", 0.68)
	if mat is ShaderMaterial:
		var left := float(bay["x_min"])
		mat.set_shader_parameter("u_bay", Vector4(left, floor_y, float(bay["x_max"]) - left, finish))
		if is_floor and bay.get("has_window", false) and (room.begins_with("g_") or room.begins_with("u_") or room.begins_with("t_")):
			mat.set_shader_parameter("u_window_x", float(bay["window_x"]))
		mat.set_shader_parameter("u_variation", float(room.hash() % 101) / 100.0)
		mat.set_shader_parameter("u_masonry", preload("res://assets/textures/scarred_plaster.png"))
	return mat


func make_survivor_material(base_color: Color, roughness: float = 0.86) -> Material:
	return make_charcoal_material(base_color, roughness, 0.0, &"plaster", 1.35, true)


func make_lamp_halo_material(light_color: Color, opacity: float = 0.36) -> StandardMaterial3D:
	_ensure_shared_resources()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.no_depth_test = false
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(light_color.r, light_color.g, light_color.b, opacity)
	if _tex_lamp_halo != null:
		mat.albedo_texture = _tex_lamp_halo
	return mat


func make_light_beam_material(light_color: Color, opacity: float = 0.14) -> StandardMaterial3D:
	_ensure_shared_resources()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(light_color.r, light_color.g, light_color.b, opacity)
	if _tex_lamp_halo != null:
		mat.albedo_texture = _tex_lamp_halo
	return mat


static func make_charcoal_material(
	color: Color,
	roughness: float = 0.88,
	metallic: float = 0.0,
	grunge_kind: StringName = &"plaster",
	hatch_scale: float = 0.75,
	object_space: bool = false
) -> Material:
	_ensure_shared_resources()
	if _shared_shader == null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = color
		fallback.roughness = roughness
		fallback.metallic = metallic
		return fallback

	var sm := ShaderMaterial.new()
	sm.shader = _shared_shader
	sm.set_shader_parameter("u_albedo_color", color)
	sm.set_shader_parameter("u_roughness", roughness)
	sm.set_shader_parameter("u_metallic", metallic)
	sm.set_shader_parameter("u_grunge_scale", 0.45 if not object_space else 1.25)
	sm.set_shader_parameter("u_hatch_scale", hatch_scale)
	sm.set_shader_parameter("u_charcoal_strength", DEFAULT_CHARCOAL_STRENGTH if _global_charcoal_enabled else 0.0)
	sm.set_shader_parameter("u_use_object_space", 1.0 if object_space else 0.0)
	sm.set_shader_parameter("u_emission_color", Vector3.ZERO)
	sm.set_shader_parameter("u_emission_energy", 0.0)

	var g_tex: Texture2D = _tex_plaster
	if grunge_kind == &"wood" and _tex_wood != null:
		g_tex = _tex_wood
	elif grunge_kind == &"brick_metal" and _tex_brick_metal != null:
		g_tex = _tex_brick_metal
	if g_tex != null:
		sm.set_shader_parameter("u_grunge_tex", g_tex)
	if _tex_hatch_light != null:
		sm.set_shader_parameter("u_hatch_light", _tex_hatch_light)
	if _tex_hatch_mid != null:
		sm.set_shader_parameter("u_hatch_mid", _tex_hatch_mid)
	if _tex_hatch_dark != null:
		sm.set_shader_parameter("u_hatch_dark", _tex_hatch_dark)

	# More than one area can be alive until the end of the frame. Scan once
	# per batch, even when the retained set itself exceeds the batch size.
	if _live_charcoal_mats.size() >= _next_prune_at:
		var pruned: Array[WeakRef] = []
		for wr in _live_charcoal_mats:
			if wr.get_ref() != null:
				pruned.append(wr)
		_live_charcoal_mats = pruned
		_next_prune_at = pruned.size() + PRUNE_BATCH
	_live_charcoal_mats.append(weakref(sm))
	return sm
