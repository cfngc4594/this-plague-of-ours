@tool
class_name ModelLibrary
extends RefCounted

## Central resource-cached loader for Stage 6 `.glb` 3D assets & charcoal portrait textures.
## - Caches ONLY PackedScene / Texture2D resources (never live Nodes -> strictly zero orphan leaks).
## - Automatically upgrades imported GLB StandardMaterial3D surfaces to our WebGL2-safe 3D
##   world-space charcoal cross-hatching shader (`charcoal_surface.gdshader`) while preserving
##   special unshaded / glowing / glass material slots (Ember_Glow, Dial_Glow, Bulb_Glow, etc.).
## - Safe hot-swap friendly: returns `null` cleanly if an external `.glb` file is absent.

const PORTRAIT_MAP: Dictionary = {
	&"pavle": "res://assets/textures/portraits/portrait_pavle.png",
	&"katia": "res://assets/textures/portraits/portrait_katia.png",
	&"bruno": "res://assets/textures/portraits/portrait_bruno.png",
	&"trader_franko": "res://assets/textures/portraits/portrait_franko.png",
	&"recruit_bruno": "res://assets/textures/portraits/portrait_bruno.png",
	&"neighbor_mother_meds": "res://assets/textures/portraits/portrait_neighbor_mother.png",
	&"neighbor_elder_food": "res://assets/textures/portraits/portrait_neighbor_elder.png",
	&"neighbor_haul_help": "res://assets/textures/portraits/portrait_neighbor_craftsman.png",
	&"neighbor_wood_fuel": "res://assets/textures/portraits/portrait_neighbor_father.png",
	&"delayed_gift": "res://assets/textures/portraits/portrait_neighbor_mother.png",
}

static var _scene_cache: Dictionary = {} # String -> PackedScene
static var _portrait_cache: Dictionary = {} # String -> Texture2D


static func load_packed_scene(res_path: String) -> PackedScene:
	if _scene_cache.has(res_path):
		return _scene_cache[res_path] as PackedScene
	if not ResourceLoader.exists(res_path):
		return null
	var res: Resource = load(res_path)
	if res is PackedScene:
		_scene_cache[res_path] = res
		return res as PackedScene
	return null


static func instantiate_model(
	res_path: String,
	object_space_charcoal: bool = false,
	color_overrides: Dictionary = {},
	cast_shadows: bool = true,
	hatch_scale_override: float = -1.0
) -> Node3D:
	var packed: PackedScene = load_packed_scene(res_path)
	if packed == null:
		return null
	var inst: Node = packed.instantiate()
	if not (inst is Node3D):
		if inst != null:
			inst.free()
		return null
	var root := inst as Node3D
	apply_charcoal_materials_recursive(root, object_space_charcoal, color_overrides, cast_shadows, hatch_scale_override)
	return root


static func apply_charcoal_materials_recursive(
	node: Node,
	object_space_charcoal: bool = false,
	color_overrides: Dictionary = {},
	cast_shadows: bool = true,
	hatch_scale_override: float = -1.0
) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if not cast_shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh: Mesh = mi.mesh
		if mesh != null:
			var scount: int = mesh.get_surface_count()
			if scount > 0:
				var dup_mesh: Mesh = mesh.duplicate(false)
				for s_idx in range(scount):
					var orig_mat: Material = mi.get_active_material(s_idx)
					if orig_mat == null:
						orig_mat = dup_mesh.surface_get_material(s_idx)
					var upgraded: Material = _upgrade_surface_material(
						orig_mat,
						object_space_charcoal,
						color_overrides,
						hatch_scale_override
					)
					if upgraded != null:
						dup_mesh.surface_set_material(s_idx, upgraded)
						if upgraded is StandardMaterial3D and (upgraded as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
							if orig_mat != null and (orig_mat.resource_name.begins_with("Window_Glass") or orig_mat.resource_name.begins_with("Bulb_Glow")):
								mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.mesh = dup_mesh
	for child in node.get_children():
		apply_charcoal_materials_recursive(child, object_space_charcoal, color_overrides, cast_shadows, hatch_scale_override)


static func _upgrade_surface_material(
	orig_mat: Material,
	object_space_charcoal: bool,
	color_overrides: Dictionary,
	hatch_scale_override: float
) -> Material:
	var mname: String = orig_mat.resource_name if orig_mat != null else ""
	var base_col := Color(0.35, 0.33, 0.30, 1.0)
	var rough: float = 0.88
	var metal: float = 0.0
	if orig_mat is BaseMaterial3D:
		var bm := orig_mat as BaseMaterial3D
		base_col = bm.albedo_color
		rough = bm.roughness
		metal = bm.metallic

	# Apply semantic color overrides (e.g. Char_Coat, Char_Accent, Window_Glass, Bulb_Glow)
	for ov_key in color_overrides.keys():
		var prefix: String = String(ov_key)
		if mname == prefix or mname.begins_with(prefix):
			base_col = color_overrides[ov_key]
			break

	# Special unshaded / emissive / transparent slots stay crisp StandardMaterial3D
	if mname.begins_with("Ember_Glow") or mname.begins_with("Dial_Glow") or mname.begins_with("Bulb_Glow") or mname.begins_with("Sign_Accent"):
		var glow := StandardMaterial3D.new()
		glow.resource_name = mname
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = base_col
		return glow

	if mname.begins_with("Shadow_Black") or mname.begins_with("Cut_Black"):
		var blk := StandardMaterial3D.new()
		blk.resource_name = mname
		blk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		blk.disable_fog = true
		blk.albedo_color = ShelterConstants.COLOR_CUT_BLACK
		return blk

	if mname.begins_with("Window_Glass"):
		var glass := StandardMaterial3D.new()
		glass.resource_name = mname
		glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		glass.albedo_color = Color(base_col.r, base_col.g, base_col.b, 0.36 if base_col.a > 0.9 else base_col.a)
		return glass

	# Pick grunge texture family from semantic material prefix
	var grunge_kind: StringName = &"plaster"
	var default_hatch_scale: float = 1.28 if object_space_charcoal else 0.88
	if mname.begins_with("Wood_"):
		grunge_kind = &"wood"
		default_hatch_scale = 0.92
	elif mname.begins_with("Metal_") or mname.begins_with("Brick_") or mname.begins_with("Concrete_") or mname.begins_with("Ruin_"):
		grunge_kind = &"brick_metal"
		default_hatch_scale = 0.82 if not mname.begins_with("Ruin_") else 0.42
	elif mname.begins_with("Char_"):
		grunge_kind = &"plaster"
		default_hatch_scale = 1.45

	var final_scale: float = hatch_scale_override if hatch_scale_override > 0.0 else default_hatch_scale
	var sm: Material = ProceduralMaterials.make_charcoal_material(
		base_col,
		rough,
		metal,
		grunge_kind,
		final_scale,
		object_space_charcoal
	)
	sm.resource_name = mname
	return sm


static func find_material_by_prefix(root: Node, prefix: String) -> Material:
	if root == null:
		return null
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for s_idx in range(mi.mesh.get_surface_count()):
				var m: Material = mi.get_surface_override_material(s_idx)
				if m == null:
					m = mi.mesh.surface_get_material(s_idx)
				if m != null and (m.resource_name == prefix or m.resource_name.begins_with(prefix)):
					return m
	for child in root.get_children():
		var found: Material = find_material_by_prefix(child, prefix)
		if found != null:
			return found
	return null


static func collect_materials_by_prefixes(root: Node, prefixes: Array[String]) -> Array[Material]:
	var result: Array[Material] = []
	_collect_mats_walk(root, prefixes, result)
	return result


static func _collect_mats_walk(node: Node, prefixes: Array[String], out: Array[Material]) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s_idx in range(mi.mesh.get_surface_count()):
				var m: Material = mi.get_surface_override_material(s_idx)
				if m == null:
					m = mi.mesh.surface_get_material(s_idx)
				if m != null:
					for p in prefixes:
						if m.resource_name.begins_with(p) and not out.has(m):
							out.append(m)
							break
	for child in node.get_children():
		_collect_mats_walk(child, prefixes, out)


static func count_triangles_in_subtree(root: Node) -> int:
	if root == null:
		return 0
	var total: int = 0
	if root is MeshInstance3D:
		var mesh: Mesh = (root as MeshInstance3D).mesh
		if mesh != null:
			for s_idx in range(mesh.get_surface_count()):
				var arrays: Array = mesh.surface_get_arrays(s_idx)
				if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null:
					total += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				elif arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null:
					total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	for child in root.get_children():
		total += count_triangles_in_subtree(child)
	return total


static func get_portrait_texture(key: StringName) -> Texture2D:
	var path: String = String(PORTRAIT_MAP.get(key, ""))
	if path.is_empty():
		return null
	return load_texture(path)


static func get_portrait_by_style(style_idx: int) -> Texture2D:
	match style_idx:
		0:
			return get_portrait_texture(&"pavle")
		1:
			return get_portrait_texture(&"katia")
		2:
			return get_portrait_texture(&"bruno")
		_:
			return get_portrait_texture(&"pavle")


static func load_texture(res_path: String) -> Texture2D:
	if _portrait_cache.has(res_path):
		return _portrait_cache[res_path] as Texture2D
	if not ResourceLoader.exists(res_path):
		return null
	var res: Resource = load(res_path)
	if res is Texture2D:
		_portrait_cache[res_path] = res
		return res as Texture2D
	return null
