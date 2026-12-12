class_name ShelterBuilder
extends Node3D

## Stage 6 3D Cutaway World Builder (Daytime Shelter + 2/3-story Night Scavenging Locations).
## Combines chunked GL Compatibility room geometry (using world-space charcoal surface materials)
## with Blender 5.1 low-poly `.glb` architectural assets (stairs, ladders, windows, door frames,
## hanging lamps with soft glow halos, lived-in interior decorative props, and exterior war-torn
## building/pole/tree/streetlamp silhouettes).

const GLB_STAIRCASE: String = "res://assets/models/architecture/staircase_wood.glb"
const GLB_LADDER: String = "res://assets/models/architecture/ladder_wood_metal.glb"
const GLB_WINDOW: String = "res://assets/models/architecture/window_frame.glb"
const GLB_DOOR_FRAME: String = "res://assets/models/architecture/door_frame.glb"
const GLB_HANGING_LAMP: String = "res://assets/models/architecture/hanging_lamp.glb"
const GLB_ATTIC_REPAIRS: String = "res://assets/models/architecture/attic_repairs.glb"
const GLB_FRAGMENT: String = "res://assets/models/architecture/plaster_fragments.glb"
const GLB_ATTIC_ROOF: String = "res://assets/models/architecture/shelter_attic_roof.glb"
const GLB_UTILITY_POLE: String = "res://assets/models/architecture/exterior_utility_pole.glb"
const GLB_DEAD_TREE: String = "res://assets/models/architecture/exterior_dead_tree.glb"
const GLB_PINE_TREE: String = "res://assets/models/architecture/exterior_pine_tree.glb"
const GLB_YARD_FENCE: String = "res://assets/models/architecture/exterior_yard_fence.glb"
const GLB_WALL: String = "res://assets/models/architecture/garden_wall.glb"
const GLB_LINE: String = "res://assets/models/architecture/clothesline.glb"
const GLB_PANTRY: String = "res://assets/models/architecture/pantry.glb"
const GLB_NOTICES: String = "res://assets/models/architecture/notices.glb"
const GLB_STREETLAMP: String = "res://assets/models/architecture/exterior_streetlamp.glb"

const GLB_PROP_RADIATOR: String = "res://assets/models/props/prop_radiator.glb"
const GLB_PROP_SOFA: String = "res://assets/models/props/prop_broken_sofa.glb"
const GLB_PROP_TABLE_CHAIR: String = "res://assets/models/props/prop_wood_table_chair.glb"
const GLB_PROP_CRATES: String = "res://assets/models/props/prop_empty_crates.glb"
const GLB_PROP_FRAME: String = "res://assets/models/props/prop_tilted_frame.glb"
const GLB_PORTRAIT: String = "res://assets/models/props/prop_frame_portrait.glb"
const GLB_TOWN: String = "res://assets/models/props/prop_frame_town.glb"
const GLB_PROP_CLUTTER: String = "res://assets/models/props/prop_floor_clutter.glb"

var materials: ProceduralMaterials


func build_shelter() -> void:
	materials = ProceduralMaterials.new()

	for child in get_children():
		remove_child(child)
		child.queue_free()

	var rooms_root := Node3D.new()
	rooms_root.name = "Rooms"
	add_child(rooms_root)

	for bay in ShelterLayoutConfig.get_room_bays():
		_build_room_bay(rooms_root, bay, ShelterLayoutConfig.FLOOR_LEVELS, false)

	var structure_root := Node3D.new()
	structure_root.name = "Structure"
	add_child(structure_root)

	_build_outer_shell_and_roof(structure_root)
	_build_partition_walls(structure_root)
	_build_open_archways(structure_root)
	_build_staircase(structure_root)
	_build_ladder(structure_root)
	_build_shelter_interior_decor(structure_root)
	_build_cutaway_black_frame(structure_root)
	_build_exterior_backdrop(structure_root)


## Builds a 2-story or 3-story Night Scavenging 3D cutaway building
## strictly following the same GL Compatibility per-bay chunking & Visual decoupling.
func build_night_location(loc: Dictionary) -> void:
	materials = ProceduralMaterials.new()
	materials.apply_night_palette()

	for child in get_children():
		remove_child(child)
		child.queue_free()

	var floor_levels: Array = loc.get("floor_levels", [0.0, 3.2])

	var rooms_root := Node3D.new()
	rooms_root.name = "Rooms"
	add_child(rooms_root)

	for bay in loc.get("room_bays", []):
		_build_room_bay(rooms_root, bay, floor_levels, true)

	var structure_root := Node3D.new()
	structure_root.name = "Structure"
	add_child(structure_root)

	_build_night_outer_shell_and_roof(structure_root, loc)
	_build_partition_walls_from_list(structure_root, loc.get("partition_walls", []), floor_levels)
	_build_open_archways_from_list(structure_root, loc.get("open_archways", []), floor_levels)
	for st in loc.get("stairs", []):
		var y0: float = float(floor_levels[int(st["from_floor"])])
		var y1: float = float(floor_levels[int(st["to_floor"])])
		_build_staircase_parametric(structure_root, float(st["x_bottom"]), float(st["x_top"]), y0, y1)
	for ld in loc.get("ladders", []):
		var y0: float = float(floor_levels[int(ld["from_floor"])])
		var y1: float = float(floor_levels[int(ld["to_floor"])])
		_build_ladder_parametric(structure_root, float(ld["x"]), y0, y1)
	_build_night_interior_decor(structure_root, loc, floor_levels)
	_build_night_cutaway_black_frame(structure_root, loc)
	_build_night_exterior_and_lamps(structure_root, loc)


func _build_room_bay(parent: Node3D, bay: Dictionary, floor_levels: Array = ShelterLayoutConfig.FLOOR_LEVELS, is_night: bool = false) -> void:
	var room_node := Node3D.new()
	room_node.name = "Room_%s" % bay["id"]
	parent.add_child(room_node)

	var visual := Node3D.new()
	visual.name = "Visual"
	room_node.add_child(visual)

	var x_min: float = bay["x_min"]
	var x_max: float = bay["x_max"]
	var width: float = x_max - x_min
	var x_center: float = (x_min + x_max) * 0.5
	var floor_idx: int = bay["floor"]
	var floor_y: float = float(floor_levels[floor_idx])
	var ceil_y: float = floor_y + ShelterConstants.FLOOR_HEIGHT
	var slab_t: float = ShelterConstants.SLAB_THICKNESS

	var wall_mat := materials.make_bay_material(bay, floor_y, false)
	var floor_mat := materials.make_bay_material(bay, floor_y, true)
	var ceil_mat: Material = materials.make_room_wall_material(bay["wall_color"].darkened(0.28))

	# 1. Floor deck (chunked per bay, with real stairwell or ladder hatch cutouts)
	if bay.has("stair_cutout"):
		var cut: Vector2 = bay["stair_cutout"]
		_build_floor_with_cutout(visual, x_min, x_max, floor_y, slab_t, cut.x, cut.y, -1.55, -0.22, floor_mat)
	elif bay.has("ladder_cutout"):
		var cut: Vector2 = bay["ladder_cutout"]
		_build_floor_with_cutout(visual, x_min, x_max, floor_y, slab_t, cut.x, cut.y, -1.02, -0.18, floor_mat)
	else:
		_add_box(
			visual,
			"Floor",
			Vector3(width, slab_t, ShelterConstants.ROOM_DEPTH),
			Vector3(x_center, floor_y - slab_t * 0.5, 0.0),
			floor_mat
		)

	# Split planks and scattered fragments live in front of the path.
	var fragments := ModelLibrary.instantiate_model(GLB_FRAGMENT, false, {}, false)
	if fragments:
		fragments.position = Vector3(x_center, floor_y, 0.0)
		fragments.scale.x = width / 5.6 * (1.0 if String(bay["id"]).hash() % 2 == 0 else -1.0)
		visual.add_child(fragments)

	# 2. Ceiling underside panel (only top floor needs its own ceiling slab)
	if floor_idx == floor_levels.size() - 1:
		_add_box(
			visual,
			"Ceiling",
			Vector3(width, slab_t, ShelterConstants.ROOM_DEPTH),
			Vector3(x_center, ceil_y + slab_t * 0.5, 0.0),
			ceil_mat
		)

	# 3. Back wall (with recessed war-torn .glb window if configured)
	var back_z: float = ShelterConstants.ROOM_Z_BACK - ShelterConstants.BACK_WALL_THICKNESS * 0.5
	var back_t: float = ShelterConstants.BACK_WALL_THICKNESS
	if bay.get("has_window", false):
		var wx: float = bay["window_x"]
		var ww: float = 1.45
		var wh: float = 1.55
		var wy_bot: float = floor_y + 0.95
		var wy_top: float = wy_bot + wh
		var w_left: float = wx - ww * 0.5
		var w_right: float = wx + ww * 0.5

		if w_left > x_min + 0.05:
			_add_box(visual, "BackWall_L", Vector3(w_left - x_min, ShelterConstants.FLOOR_HEIGHT, back_t), Vector3((x_min + w_left) * 0.5, floor_y + ShelterConstants.FLOOR_HEIGHT * 0.5, back_z), wall_mat)
		if x_max > w_right + 0.05:
			_add_box(visual, "BackWall_R", Vector3(x_max - w_right, ShelterConstants.FLOOR_HEIGHT, back_t), Vector3((w_right + x_max) * 0.5, floor_y + ShelterConstants.FLOOR_HEIGHT * 0.5, back_z), wall_mat)
		_add_box(visual, "BackWall_Bot", Vector3(ww, wy_bot - floor_y, back_t), Vector3(wx, (floor_y + wy_bot) * 0.5, back_z), wall_mat)
		_add_box(visual, "BackWall_Top", Vector3(ww, ceil_y - wy_top, back_t), Vector3(wx, (wy_top + ceil_y) * 0.5, back_z), wall_mat)

		var win_inst: Node3D = ModelLibrary.instantiate_model(
			GLB_WINDOW,
			false,
			{"Window_Glass": materials.window_glass_glow.albedo_color}
		)
		if win_inst != null:
			win_inst.name = "WindowFrameModel"
			win_inst.position = Vector3(wx, (wy_bot + wy_top) * 0.5, back_z)
			if floor_idx % 2 == 1:
				win_inst.scale.x = -1.0
			var shutters := win_inst.find_child("Shutters", true, false) as Node3D
			if shutters:
				shutters.visible = is_night or bay["id"] in ["g_left", "u_left"]
			visual.add_child(win_inst)
		else:
			_add_box(visual, "WinFrame_B", Vector3(ww + 0.14, 0.09, back_t + 0.08), Vector3(wx, wy_bot, back_z + 0.02), materials.wood_dark)
			_add_box(visual, "WinFrame_T", Vector3(ww + 0.14, 0.09, back_t + 0.08), Vector3(wx, wy_top, back_z + 0.02), materials.wood_dark)
			_add_box(visual, "WinFrame_L", Vector3(0.08, wh, back_t + 0.06), Vector3(w_left, (wy_bot + wy_top) * 0.5, back_z + 0.02), materials.wood_dark)
			_add_box(visual, "WinFrame_R", Vector3(0.08, wh, back_t + 0.06), Vector3(w_right, (wy_bot + wy_top) * 0.5, back_z + 0.02), materials.wood_dark)
			_add_box(visual, "WinMullion_V", Vector3(0.05, wh, 0.05), Vector3(wx, (wy_bot + wy_top) * 0.5, back_z), materials.wood_dark)
			_add_box(visual, "WinMullion_H", Vector3(ww, 0.05, 0.05), Vector3(wx, wy_bot + wh * 0.54, back_z), materials.wood_dark)
			_add_box(visual, "WinGlow", Vector3(ww - 0.06, wh - 0.06, 0.02), Vector3(wx, (wy_bot + wy_top) * 0.5, back_z - 0.04), materials.window_glass_glow, false)

		if not is_night:
			# A cold bounce from the opening falls on the radiator, stairs and
			# people passing the window. It does not reach the adjacent room.
			var light := OmniLight3D.new()
			light.name = "WindowBounce"
			light.position = Vector3(wx, floor_y + 1.65, -1.29)
			light.light_color = Color(0.65, 0.80, 1.0)
			light.light_energy = 0.76 if floor_idx > 0 else 0.64
			light.omni_range = 3.4
			light.omni_attenuation = 1.4
			visual.add_child(light)
			var shaft := MeshInstance3D.new()
			shaft.name = "WindowLightShaft"
			var sq := QuadMesh.new()
			sq.size = Vector2(3.8, 2.75)
			shaft.mesh = sq
			var ray_mat := ShaderMaterial.new()
			ray_mat.shader = preload("res://shaders/window_dust.gdshader")
			ray_mat.set_shader_parameter("offset", wx)
			shaft.material_override = ray_mat
			shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shaft.position = Vector3(wx - 0.45, floor_y + 1.34, -0.75)
			visual.add_child(shaft)
	else:
		_add_box(
			visual,
			"BackWall",
			Vector3(width, ShelterConstants.FLOOR_HEIGHT, back_t),
			Vector3(x_center, floor_y + ShelterConstants.FLOOR_HEIGHT * 0.5, back_z),
			wall_mat
		)

	# 4. Architectural trim (baseboard + ceiling cornice beam + pilasters)
	_add_box(
		visual,
		"Baseboard",
		Vector3(width - 0.04, 0.16, 0.06),
		Vector3(x_center, floor_y + 0.08, ShelterConstants.ROOM_Z_BACK + 0.03),
		materials.wood_dark
	)
	_add_box(
		visual,
		"CeilingBeam",
		Vector3(width - 0.04, 0.14, 0.22),
		Vector3(x_center, ceil_y - 0.07, ShelterConstants.ROOM_Z_BACK + 0.11),
		materials.wood_dark
	)
	for px in [x_min + 0.45, x_max - 0.45]:
		_add_box(
			visual,
			"Pilaster",
			Vector3(0.14, ShelterConstants.FLOOR_HEIGHT - 0.2, 0.08),
			Vector3(px, floor_y + ShelterConstants.FLOOR_HEIGHT * 0.5, ShelterConstants.ROOM_Z_BACK + 0.04),
			materials.wood_dark
		)

	# 5. Hanging iron-shade lamp .glb + soft atmospheric bulb halo + localized OmniLight3D
	if bay.get("has_light", true):
		var light_pos: Vector3 = bay["light_pos"]
		var light_col: Color = bay["light_color"]
		var variation: int = String(bay["id"]).hash() % 5
		# Stagger fixtures and vary the colour of salvaged bulbs between rooms.
		light_pos.x += (float(variation) - 2.0) * 0.37
		light_pos.y -= 0.075 * variation
		if not is_night and variation <= 1:
			light_col = Color(0.76, 0.87, 1.0)
		var lamp_inst: Node3D = ModelLibrary.instantiate_model(
			GLB_HANGING_LAMP,
			false,
			{"Bulb_Glow": light_col.lightened(0.28)},
			false
		)
		if lamp_inst != null:
			lamp_inst.name = "HangingLampModel"
			lamp_inst.position = light_pos
			var extra_cord := ceil_y - light_pos.y - 0.44
			if extra_cord > 0.0:
				_add_cylinder(visual, "Flex", 0.009, extra_cord, light_pos + Vector3.UP * (0.44 + extra_cord * 0.5), materials.cut_black, false)
			visual.add_child(lamp_inst)
		else:
			var cord_len: float = (ceil_y - 0.02) - light_pos.y
			if cord_len > 0.05:
				_add_cylinder(visual, "LampCord", 0.012, cord_len, Vector3(light_pos.x, light_pos.y + cord_len * 0.5, light_pos.z), materials.cut_black, false)
			_add_cylinder(visual, "LampShade", 0.14, 0.05, Vector3(light_pos.x, light_pos.y + 0.06, light_pos.z), materials.wood_dark, false)
			var bulb := MeshInstance3D.new()
			bulb.name = "Bulb"
			var sphere := SphereMesh.new()
			sphere.radius = 0.055
			sphere.height = 0.11
			bulb.mesh = sphere
			var bmat := StandardMaterial3D.new()
			bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bmat.albedo_color = light_col.lightened(0.25)
			bulb.material_override = bmat
			bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bulb.position = light_pos
			visual.add_child(bulb)

		# Soft additive billboard lamp glow halo + downward lamplight bloom cone (ref_01/02 chiaroscuro!)
		var halo := MeshInstance3D.new()
		halo.name = "LampHalo"
		var hq := QuadMesh.new()
		hq.size = Vector2(2.25, 2.25)
		halo.mesh = hq
		halo.material_override = materials.make_lamp_halo_material(light_col, 0.54)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position = light_pos + Vector3(0.0, -0.04, 0.10)
		visual.add_child(halo)

		var pool := MeshInstance3D.new()
		pool.name = "LampBloomPool"
		var pq := QuadMesh.new()
		pq.size = Vector2(2.85, 2.35)
		pool.mesh = pq
		pool.material_override = materials.make_light_beam_material(light_col, 0.22 if not is_night else 0.26)
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pool.position = Vector3(light_pos.x, light_pos.y - 0.92, ShelterConstants.ROOM_Z_BACK + 0.14)
		visual.add_child(pool)

		var omni := OmniLight3D.new()
		omni.name = "RoomWarmLight"
		omni.position = light_pos + Vector3(0.0, -0.26, 0.04)
		omni.light_color = light_col
		var energy_scale := 0.54 if bay.get("has_window", false) else 0.74
		omni.light_energy = float(bay["light_energy"]) * (0.97 if is_night else energy_scale)
		omni.omni_range = float(bay["light_range"]) * 0.82
		omni.omni_attenuation = 1.28
		# The window bays get diffuse fill. Reserve cubemap shadows for
		# enclosed rooms where the overhead fixture is the key light.
		omni.shadow_enabled = not bay.get("has_window", false) and float(bay["light_energy"]) >= 1.0
		omni.shadow_bias = 0.04
		omni.shadow_normal_bias = 1.0
		room_node.add_child(omni)

	# Ceiling cable and vertical corner utility pipe
	var wire_y := ceil_y - 0.18
	var wire_z := ShelterConstants.ROOM_Z_BACK + 0.22
	_hang_cable(visual, Vector3(x_min + 0.18, wire_y, wire_z), Vector3(x_max - 0.18, wire_y, wire_z), 0.31)

	if floor_idx == 0 or (abs(String(bay["id"]).hash()) % 2 == 0):
		var pipe_x: float = x_min + 0.26 if (floor_idx % 2 == 0) else x_max - 0.26
		_add_cylinder(visual, "CornerPipe", 0.036, ShelterConstants.FLOOR_HEIGHT - 0.1, Vector3(pipe_x, floor_y + ShelterConstants.FLOOR_HEIGHT * 0.5, ShelterConstants.ROOM_Z_BACK + 0.12), materials.wood_dark, false)


func _build_floor_with_cutout(
	visual: Node3D,
	x_min: float,
	x_max: float,
	floor_y: float,
	slab_t: float,
	cut_x0: float,
	cut_x1: float,
	cut_z0: float,
	cut_z1: float,
	mat: Material
) -> void:
	var y_mid: float = floor_y - slab_t * 0.5
	var z_back: float = ShelterConstants.ROOM_Z_BACK
	var z_front: float = ShelterConstants.ROOM_Z_FRONT

	if cut_x0 > x_min + 0.02:
		_add_box(visual, "Floor_Left", Vector3(cut_x0 - x_min, slab_t, ShelterConstants.ROOM_DEPTH), Vector3((x_min + cut_x0) * 0.5, y_mid, 0.0), mat)
	if x_max > cut_x1 + 0.02:
		_add_box(visual, "Floor_Right", Vector3(x_max - cut_x1, slab_t, ShelterConstants.ROOM_DEPTH), Vector3((cut_x1 + x_max) * 0.5, y_mid, 0.0), mat)
	if cut_z0 > z_back + 0.02:
		_add_box(visual, "Floor_BackStrip", Vector3(cut_x1 - cut_x0, slab_t, cut_z0 - z_back), Vector3((cut_x0 + cut_x1) * 0.5, y_mid, (z_back + cut_z0) * 0.5), mat)
	if z_front > cut_z1 + 0.02:
		_add_box(visual, "Floor_FrontStrip", Vector3(cut_x1 - cut_x0, slab_t, z_front - cut_z1), Vector3((cut_x0 + cut_x1) * 0.5, y_mid, (cut_z1 + z_front) * 0.5), mat)


func _build_outer_shell_and_roof(parent: Node3D) -> void:
	var visual := Node3D.new()
	visual.name = "OuterShellVisual"
	parent.add_child(visual)

	var x_min: float = ShelterLayoutConfig.HOUSE_X_MIN
	var x_max: float = ShelterLayoutConfig.HOUSE_X_MAX
	var t_out: float = ShelterConstants.OUTER_WALL_THICKNESS
	var total_h: float = ShelterConstants.FLOOR_HEIGHT * 2.0 + ShelterConstants.SLAB_THICKNESS * 2.0
	var depth_total: float = ShelterConstants.ROOM_DEPTH + ShelterConstants.BACK_WALL_THICKNESS
	var z_mid: float = -ShelterConstants.BACK_WALL_THICKNESS * 0.5

	_add_box(visual, "OuterWall_Left", Vector3(t_out, total_h, depth_total), Vector3(x_min - t_out * 0.5, total_h * 0.5 - ShelterConstants.SLAB_THICKNESS, z_mid), materials.exterior_wall)
	_add_box(visual, "OuterWall_Right", Vector3(t_out, total_h, depth_total), Vector3(x_max + t_out * 0.5, total_h * 0.5 - ShelterConstants.SLAB_THICKNESS, z_mid), materials.exterior_wall)

	var roof_base_y: float = ShelterConstants.FLOOR_HEIGHT * 2.0 + ShelterConstants.SLAB_THICKNESS
	var attic_inst: Node3D = ModelLibrary.instantiate_model(
		GLB_ATTIC_ROOF,
		false,
		{"Window_Glass": Color(0.66, 0.72, 0.78, 0.55)},
		true,
		0.55
	)
	if attic_inst != null:
		attic_inst.name = "ShelterAtticRoofModel"
		attic_inst.position = Vector3(0.0, roof_base_y, 0.0)
		visual.add_child(attic_inst)
		_detail_attic(attic_inst)

		# Restrict the fill to the rafters. With shadows off, an unrestricted
		# light would also shine through the ceiling into both storeys.
		var attic_light := OmniLight3D.new()
		attic_light.name = "AtticAtmosphereLight"
		attic_light.position = Vector3(-1.5, roof_base_y + 1.15, 3.7)
		attic_light.light_color = Color(0.86, 0.90, 0.94)
		attic_light.light_cull_mask = 2
		attic_light.light_energy = 5.8
		attic_light.omni_range = 13.5
		attic_light.omni_attenuation = 1.30
		attic_light.shadow_enabled = false
		visual.add_child(attic_light)
	else:
		var roof_h: float = 2.65
		var roof_w: float = (x_max - x_min) + t_out * 2.0 + 1.9
		var prism := PrismMesh.new()
		prism.size = Vector3(roof_w, roof_h, depth_total + 0.5)
		var roof_mesh := MeshInstance3D.new()
		roof_mesh.name = "PitchedRoof"
		roof_mesh.mesh = prism
		roof_mesh.material_override = materials.roof_dark
		roof_mesh.position = Vector3(0.0, roof_base_y + roof_h * 0.5, z_mid)
		visual.add_child(roof_mesh)
		_add_box(visual, "Chimney", Vector3(0.95, 2.2, 0.95), Vector3(-5.2, roof_base_y + 1.85, -0.8), materials.roof_dark)


func _detail_attic(attic: Node3D) -> void:
	var repairs := ModelLibrary.instantiate_model(GLB_ATTIC_REPAIRS, false, {}, false)
	if repairs:
		attic.add_child(repairs)
	for part in attic.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).layers = 2


func _build_partition_walls(parent: Node3D) -> void:
	_build_partition_walls_from_list(parent, ShelterLayoutConfig.get_partition_walls(), ShelterLayoutConfig.FLOOR_LEVELS)


func _build_partition_walls_from_list(parent: Node3D, walls: Array, floor_levels: Array) -> void:
	var visual := Node3D.new()
	visual.name = "PartitionsVisual"
	parent.add_child(visual)

	var t_part: float = ShelterConstants.PARTITION_WALL_THICKNESS
	var door_h: float = ShelterConstants.DOORWAY_HEIGHT
	var door_z_half: float = ShelterConstants.DOORWAY_Z_HALF
	var room_h: float = ShelterConstants.FLOOR_HEIGHT

	for p in walls:
		var px: float = p["x"]
		var fy: float = float(floor_levels[p["floor"]])
		var wall_mat: Material = materials.make_room_wall_material(Color(0.32, 0.30, 0.28))

		var back_d: float = (-door_z_half) - ShelterConstants.ROOM_Z_BACK
		_add_box(visual, "%s_Back" % p["id"], Vector3(t_part, room_h, back_d), Vector3(px, fy + room_h * 0.5, ShelterConstants.ROOM_Z_BACK + back_d * 0.5), wall_mat)

		var front_d: float = ShelterConstants.ROOM_Z_FRONT - door_z_half
		_add_box(visual, "%s_Front" % p["id"], Vector3(t_part, room_h, front_d), Vector3(px, fy + room_h * 0.5, door_z_half + front_d * 0.5), wall_mat)

		var lintel_h: float = room_h - door_h
		_add_box(visual, "%s_Header" % p["id"], Vector3(t_part, lintel_h, door_z_half * 2.0), Vector3(px, fy + door_h + lintel_h * 0.5, 0.0), wall_mat)

		var df_inst: Node3D = ModelLibrary.instantiate_model(GLB_DOOR_FRAME)
		if df_inst != null:
			df_inst.name = "%s_DoorFrame" % p["id"]
			df_inst.position = Vector3(px, fy, 0.0)
			visual.add_child(df_inst)
		else:
			_add_box(visual, "%s_JambB" % p["id"], Vector3(t_part + 0.04, door_h, 0.07), Vector3(px, fy + door_h * 0.5, -door_z_half + 0.035), materials.wood_dark)
			_add_box(visual, "%s_JambF" % p["id"], Vector3(t_part + 0.04, door_h, 0.07), Vector3(px, fy + door_h * 0.5, door_z_half - 0.035), materials.wood_dark)
			_add_box(visual, "%s_JambT" % p["id"], Vector3(t_part + 0.04, 0.07, door_z_half * 2.0), Vector3(px, fy + door_h - 0.035, 0.0), materials.wood_dark)

		_add_box(
			visual,
			"%s_CutBlack" % p["id"],
			Vector3(t_part + 0.05, room_h + 0.04, 0.06),
			Vector3(px, fy + room_h * 0.5, ShelterConstants.ROOM_Z_FRONT + 0.02),
			materials.cut_black,
			false
		)


func _build_open_archways(parent: Node3D) -> void:
	_build_open_archways_from_list(parent, ShelterLayoutConfig.get_open_archways(), ShelterLayoutConfig.FLOOR_LEVELS)


func _build_open_archways_from_list(parent: Node3D, archways: Array, floor_levels: Array) -> void:
	var visual := Node3D.new()
	visual.name = "ArchwaysVisual"
	parent.add_child(visual)

	var room_h: float = ShelterConstants.FLOOR_HEIGHT
	for arch in archways:
		var ax: float = arch["x"]
		var fy: float = float(floor_levels[arch["floor"]])
		_add_box(visual, "%s_PostBack" % arch["id"], Vector3(0.22, room_h, 0.28), Vector3(ax, fy + room_h * 0.5, ShelterConstants.ROOM_Z_BACK + 0.14), materials.wood_dark)
		_add_box(visual, "%s_PostFront" % arch["id"], Vector3(0.22, room_h, 0.28), Vector3(ax, fy + room_h * 0.5, ShelterConstants.ROOM_Z_FRONT - 0.14), materials.wood_dark)
		_add_box(visual, "%s_Beam" % arch["id"], Vector3(0.24, 0.28, ShelterConstants.ROOM_DEPTH), Vector3(ax, fy + room_h - 0.14, 0.0), materials.wood_dark)
		_add_box(visual, "%s_CutBlack" % arch["id"], Vector3(0.26, room_h + 0.04, 0.06), Vector3(ax, fy + room_h * 0.5, ShelterConstants.ROOM_Z_FRONT + 0.02), materials.cut_black, false)


func _build_staircase(parent: Node3D) -> void:
	_build_staircase_parametric(
		parent,
		ShelterLayoutConfig.STAIR_BOTTOM_X,
		ShelterLayoutConfig.STAIR_TOP_X,
		ShelterLayoutConfig.STAIR_BOTTOM_Y,
		ShelterLayoutConfig.STAIR_TOP_Y
	)


func _build_staircase_parametric(parent: Node3D, x0: float, x1: float, y0: float, y1: float) -> void:
	var stair_root := Node3D.new()
	stair_root.name = "Staircase"
	parent.add_child(stair_root)

	var visual := Node3D.new()
	visual.name = "Visual"
	stair_root.add_child(visual)

	var z_center: float = -0.86
	var dx: float = x1 - x0
	var dy: float = y1 - y0

	var stair_inst: Node3D = ModelLibrary.instantiate_model(GLB_STAIRCASE)
	if stair_inst != null:
		stair_inst.name = "StaircaseModel"
		stair_inst.position = Vector3((x0 + x1) * 0.5, y0, z_center)
		stair_inst.scale = Vector3(dx / 3.2, dy / 3.2, 1.0)
		visual.add_child(stair_inst)
		return

	# Safe procedural fallback
	var stair_depth: float = 1.12
	var slope_len: float = sqrt(dx * dx + dy * dy)
	var slope_angle: float = atan2(dy, dx)
	var step_count: int = 14
	var tread_w: float = dx / float(step_count)
	var step_h: float = dy / float(step_count)
	for i in range(step_count):
		var sx: float = x0 + (float(i) + 0.5) * tread_w
		var sy: float = y0 + (float(i) + 1.0) * step_h
		_add_box(visual, "Tread_%d" % i, Vector3(absf(tread_w) + 0.05, 0.07, stair_depth), Vector3(sx, sy - 0.035, z_center), materials.wood_stairs)
	for side_z in [z_center - stair_depth * 0.48, z_center + stair_depth * 0.48]:
		var stringer := _add_box(visual, "Stringer", Vector3(slope_len + 0.12, 0.24, 0.08), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5 - 0.08, side_z), materials.wood_dark)
		stringer.rotation.z = slope_angle


func _build_ladder(parent: Node3D) -> void:
	_build_ladder_parametric(
		parent,
		ShelterLayoutConfig.LADDER_X,
		ShelterLayoutConfig.LADDER_BOTTOM_Y,
		ShelterLayoutConfig.LADDER_TOP_Y
	)


func _build_ladder_parametric(parent: Node3D, lx: float, y0: float, y1: float) -> void:
	var ladder_root := Node3D.new()
	ladder_root.name = "Ladder"
	parent.add_child(ladder_root)

	var visual := Node3D.new()
	visual.name = "Visual"
	ladder_root.add_child(visual)

	var lz: float = -0.34
	var ladder_inst: Node3D = ModelLibrary.instantiate_model(GLB_LADDER)
	if ladder_inst != null:
		ladder_inst.name = "LadderModel"
		ladder_inst.position = Vector3(lx, y0, lz)
		ladder_inst.scale = Vector3(1.0, (y1 - y0) / 3.2, 1.0)
		visual.add_child(ladder_inst)
		return

	var total_h: float = (y1 - y0) + 0.48
	var half_w: float = 0.25
	_add_box(visual, "Rail_L", Vector3(0.055, total_h, 0.06), Vector3(lx - half_w, y0 + total_h * 0.5, lz), materials.metal_ladder)
	_add_box(visual, "Rail_R", Vector3(0.055, total_h, 0.06), Vector3(lx + half_w, y0 + total_h * 0.5, lz), materials.metal_ladder)


## Pure visual lived-in wartime interior props for Daytime Shelter (strictly against back wall, never blocks pathing or build slots!).
func _build_shelter_interior_decor(parent: Node3D) -> void:
	var visual := Node3D.new()
	visual.name = "InteriorDecorVisual"
	parent.add_child(visual)

	_hang_cable(visual, Vector3(-2.84, 2.87, 1.64), Vector3(2.85, 2.78, 1.63), 0.39)
	_hang_cable(visual, Vector3(3.03, 2.77, 1.23), Vector3(8.5, 2.96, 1.23), 0.25)
	_hang_cable(visual, Vector3(0.94, 6.18, 1.76), Vector3(8.6, 6.11, 1.76), 0.46)
	var decor_items: Array[Dictionary] = [
		# Floor 0
		{"path": GLB_PANTRY, "pos": Vector3(-4.31, 1.52, -1.98)},
		{"path": GLB_NOTICES, "pos": Vector3(1.91, 1.85, -1.88), "scale": Vector3(0.92, 0.86, 1.0)},
		{"path": GLB_PANTRY, "pos": Vector3(4.30, 1.56, -1.98)},
		{"path": GLB_PROP_RADIATOR, "pos": Vector3(-6.30, 0.0, -1.86), "rot_y": 0.0, "scale": Vector3.ONE},
		{"path": GLB_PROP_CLUTTER, "pos": Vector3(-3.65, 0.0, -1.62), "rot_y": 0.4, "scale": Vector3.ONE},
		{"path": GLB_PROP_CRATES, "pos": Vector3(-2.35, 0.0, -1.58), "rot_y": 0.15, "scale": Vector3(0.88, 0.88, 0.88)},
		{"path": GLB_PROP_CLUTTER, "pos": Vector3(0.35, 0.0, -1.58), "rot_y": -0.6, "scale": Vector3.ONE},
		{"path": GLB_PROP_RADIATOR, "pos": Vector3(7.00, 0.0, -1.86), "rot_y": 0.0, "scale": Vector3.ONE},
		{"path": GLB_PROP_CLUTTER, "pos": Vector3(3.55, 0.0, -1.65), "rot_y": 1.1, "scale": Vector3.ONE},
		# Floor 1
		{"path": GLB_LINE, "pos": Vector3(5.80, 6.04, -1.72)},
		{"path": GLB_PROP_RADIATOR, "pos": Vector3(-5.60, 3.2, -1.86), "rot_y": 0.0, "scale": Vector3.ONE},
		{"path": GLB_PORTRAIT, "pos": Vector3(-3.85, 5.12, -1.96), "rot_y": 0.0, "scale": Vector3.ONE},
		{"path": GLB_PROP_SOFA, "pos": Vector3(-2.18, 3.2, -1.52), "rot_y": 0.04, "scale": Vector3(0.84, 0.88, 0.86)},
		{"path": GLB_TOWN, "pos": Vector3(1.55, 5.08, -1.96), "rot_y": 0.0, "scale": Vector3(1.24, 1.12, 1.0)},
		{"path": GLB_PROP_CRATES, "pos": Vector3(3.45, 3.2, -1.64), "rot_y": -0.25, "scale": Vector3(0.82, 0.82, 0.82)},
		{"path": GLB_PROP_TABLE_CHAIR, "pos": Vector3(7.65, 3.2, -1.54), "rot_y": -0.06, "scale": Vector3(0.86, 0.90, 0.86)},
		{"path": GLB_PROP_FRAME, "pos": Vector3(7.47, 4.83, -1.96), "rot_y": 0.0, "scale": Vector3(0.76, 0.80, 1.0)},
	]
	for i in range(decor_items.size()):
		var d: Dictionary = decor_items[i]
		var inst: Node3D = ModelLibrary.instantiate_model(String(d["path"]))
		if inst != null:
			inst.name = "Decor_%d" % i
			inst.position = d["pos"]
			inst.rotation.y = float(d.get("rot_y", 0.0))
			inst.scale = d.get("scale", Vector3.ONE)
			visual.add_child(inst)


## Automatically populates Night Scavenging room bays with non-blocking lived-in wartime decor
## tucked neatly along back walls (radiators under windows, crooked frames, crates, sofas, tables, clutter).
func _build_night_interior_decor(parent: Node3D, loc: Dictionary, floor_levels: Array) -> void:
	var visual := Node3D.new()
	visual.name = "InteriorDecorVisual"
	parent.add_child(visual)

	var props_list: Array = loc.get("props", [])
	var idx: int = 0
	for bay in loc.get("room_bays", []):
		var fidx: int = int(bay["floor"])
		var fy: float = float(floor_levels[fidx])
		var x0: float = float(bay["x_min"])
		var x1: float = float(bay["x_max"])

		# 1. Radiator directly beneath any back-wall window
		if bay.get("has_window", false):
			var wx: float = float(bay["window_x"])
			var rad: Node3D = ModelLibrary.instantiate_model(GLB_PROP_RADIATOR)
			if rad != null:
				rad.name = "NightRad_%d" % idx
				rad.position = Vector3(wx, fy, -1.86)
				visual.add_child(rad)
				idx += 1

		# 2. Crooked framed picture on wall where not intersecting window
		var frame_x: float = lerpf(x0 + 1.15, x1 - 1.15, 0.25 if (idx % 2 == 0) else 0.75)
		if not bay.get("has_window", false) or absf(frame_x - float(bay["window_x"])) > 1.35:
			var furnishings := [GLB_TOWN, GLB_NOTICES, GLB_PROP_FRAME, GLB_PANTRY, GLB_PORTRAIT]
			var choice := String(bay["id"]).hash() % furnishings.size()
			var frm := ModelLibrary.instantiate_model(furnishings[choice], false, {}, false)
			if frm != null:
				frm.name = "NightFrame_%d" % idx
				frm.position = Vector3(frame_x, fy + (1.54 if furnishings[choice] == GLB_PANTRY else 1.92), -1.96)
				visual.add_child(frm)
				idx += 1

		# 3. One non-overlapping floor/wall furniture piece per room bay away from stairs, ladders & interactables
		if bay.has("stair_cutout") or bay.has("ladder_cutout"):
			continue
		var cand_x: float = (x0 + x1) * 0.5
		var blocked: bool = false
		for pr in props_list:
			if int(pr["floor"]) == fidx and absf(float(pr["x"]) - cand_x) < 1.55:
				blocked = true
				break
		if blocked:
			cand_x = x0 + 1.35
			blocked = false
			for pr in props_list:
				if int(pr["floor"]) == fidx and absf(float(pr["x"]) - cand_x) < 1.35:
					blocked = true
					break
		if blocked:
			continue

		var pool: Array[String] = [GLB_PROP_SOFA, GLB_PROP_TABLE_CHAIR, GLB_PROP_CRATES, GLB_PROP_CLUTTER]
		var chosen_path: String = pool[abs(String(bay["id"]).hash()) % pool.size()]
		var prop_inst: Node3D = ModelLibrary.instantiate_model(chosen_path)
		if prop_inst != null:
			prop_inst.name = "NightDecor_%d" % idx
			prop_inst.position = Vector3(cand_x, fy, -1.56)
			prop_inst.scale = Vector3(0.86, 0.88, 0.86)
			visual.add_child(prop_inst)
			idx += 1


func _build_cutaway_black_frame(parent: Node3D) -> void:
	var visual := Node3D.new()
	visual.name = "CutawayBlackFrame"
	parent.add_child(visual)

	var x_min: float = ShelterLayoutConfig.HOUSE_X_MIN
	var x_max: float = ShelterLayoutConfig.HOUSE_X_MAX
	var t_out: float = ShelterConstants.OUTER_WALL_THICKNESS
	var slab_t: float = ShelterConstants.SLAB_THICKNESS
	var z_cut: float = ShelterConstants.ROOM_Z_FRONT + 0.025
	var full_w: float = (x_max - x_min) + t_out * 2.0
	var total_h: float = ShelterConstants.FLOOR_HEIGHT * 2.0 + slab_t * 2.0

	# Pitch-black earth/foundation cutaway skirt spanning bottom of screen (ref_01 & ref_02)
	_add_box(visual, "GroundEarthCut", Vector3(72.0, 14.0, 0.16), Vector3(0.0, -7.0, z_cut), materials.cut_black, false)
	# Organic slightly sloped charcoal earth contour ridges outside the house footprint (ref_01!)
	var earth_ridges: Array[Array] = [
		[-18.5, 8.2, 0.14, 0.02], [-12.2, 5.4, 0.11, -0.025],
		[12.4, 5.8, 0.12, 0.022], [18.8, 8.6, 0.16, -0.018],
	]
	for idx in range(earth_ridges.size()):
		var er: Array = earth_ridges[idx]
		var emi := _add_box(visual, "GroundEdge_%d" % idx, Vector3(float(er[1]), float(er[2]), 0.18), Vector3(float(er[0]), float(er[2]) * 0.25, z_cut), materials.cut_black, false)
		emi.rotation.z = float(er[3])

	_add_box(visual, "Floor1SlabCut", Vector3(full_w + 0.06, slab_t + 0.04, 0.08), Vector3(0.0, ShelterLayoutConfig.FLOOR_LEVELS[1] - slab_t * 0.5, z_cut), materials.cut_black, false)
	var top_y: float = ShelterConstants.FLOOR_HEIGHT * 2.0
	_add_box(visual, "TopSlabCut", Vector3(full_w + 0.10, slab_t + 0.06, 0.08), Vector3(0.0, top_y + slab_t * 0.5, z_cut), materials.cut_black, false)
	_add_box(visual, "OuterLeftCut", Vector3(t_out + 0.06, total_h + 0.06, 0.08), Vector3(x_min - t_out * 0.5, total_h * 0.5 - slab_t, z_cut), materials.cut_black, false)
	_add_box(visual, "OuterRightCut", Vector3(t_out + 0.06, total_h + 0.06, 0.08), Vector3(x_max + t_out * 0.5, total_h * 0.5 - slab_t, z_cut), materials.cut_black, false)


func _hang_cable(parent: Node3D, a: Vector3, b: Vector3, sag: float) -> void:
	var wire := ImmediateMesh.new()
	wire.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, materials.cut_black)
	for i in range(17):
		var t := i / 16.0
		var point := a.lerp(b, t) + Vector3.DOWN * (4.0 * sag * t * (1.0 - t))
		wire.surface_add_vertex(point + Vector3.DOWN * 0.014)
		wire.surface_add_vertex(point + Vector3.UP * 0.014)
	wire.surface_end()
	var strand := MeshInstance3D.new()
	strand.name = "SuspendedCable"
	strand.mesh = wire
	strand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(strand)


func _build_district(parent: Node3D, night: bool) -> void:
	var city := MeshInstance3D.new()
	city.name = "WinterDistrict"
	var quad := QuadMesh.new()
	quad.size = Vector2(96.0, 28.0)
	city.mesh = quad
	city.position = Vector3(0, 13.1, -11.5)
	city.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/district.gdshader")
	mat.set_shader_parameter("district", preload("res://assets/textures/winter_district.png"))
	mat.set_shader_parameter("night", night)
	city.material_override = mat
	parent.add_child(city)
	for side in [-1.0, 1.0]:
		var garden := ModelLibrary.instantiate_model(GLB_WALL, false, {}, false)
		if garden:
			garden.position = Vector3(side * 14.9, 0.0, -4.65)
			garden.rotation.y = side * 0.21
			garden.scale.x = side * 1.42
			if not night:
				for surface in ModelLibrary.collect_materials_by_prefixes(garden, ["Brick_", "Concrete_", "Metal_"]):
					ProceduralMaterials.set_material_emission(surface, Color(0.32, 0.36, 0.43), 0.68)
			parent.add_child(garden)


func _build_exterior_backdrop(parent: Node3D) -> void:
	var visual := Node3D.new()
	visual.name = "ExteriorBackdropVisual"
	parent.add_child(visual)

	_add_box(visual, "ExteriorGround", Vector3(80.0, 0.4, 42.0), Vector3(0.0, -0.22, -19.0), materials.exterior_ground, false)
	_add_box(visual, "FrontPorchPad", Vector3(3.0, 0.28, 3.8), Vector3(-10.1, -0.14, 0.0), materials.exterior_ground, false)
	_add_box(visual, "FrontDoorStep", Vector3(0.72, 0.12, 1.50), Vector3(-9.05, 0.04, 0.0), materials.wood_dark, false)
	var awning := _add_box(visual, "FrontPorchAwning", Vector3(1.15, 0.09, 1.85), Vector3(-9.35, 2.48, 0.0), materials.roof_dark, false)
	awning.rotation.z = 0.20

	_build_district(visual, false)

	# Iconic ref_01 crooked utility pole in left foreground yard + sagging power lines to house eaves!
	var pole_inst: Node3D = ModelLibrary.instantiate_model(GLB_UTILITY_POLE, false, {}, false, 0.55)
	if pole_inst != null:
		pole_inst.name = "UtilityPoleModel"
		pole_inst.position = Vector3(-12.4, 0.0, -3.4)
		visual.add_child(pole_inst)
	else:
		_add_cylinder(visual, "UtilityPole", 0.11, 7.4, Vector3(-11.4, 3.7, -3.4), materials.roof_dark, false)

	# Cable runs away to the next pole beyond the yard, and back to the eaves.
	for high in [6.90, 6.24]:
		_hang_cable(visual, Vector3(-20.0, high - 0.2, -4.0), Vector3(-12.21, high, -3.4), 0.84)
	# Sagging exterior power lines running from utility pole crossarm into house eaves
	for line_y in [6.85, 6.20]:
		var p_a := Vector3(-12.2, line_y, -3.4)
		var p_b := Vector3(-8.8, line_y - 0.25, -1.8)
		_hang_cable(visual, p_a, p_b, 0.43)

	# Crooked war-torn wooden yard fences on both flanks (ref_01 foreground atmosphere!)
	for f_spec in [
		{"pos": Vector3(-12.9, 0.0, -2.0), "rot_y": 0.52, "scale": Vector3(1.0, 0.96, 1.0)},
		{"pos": Vector3(13.6, 0.0, -2.2), "rot_y": -0.38, "scale": Vector3(0.95, 0.92, 1.0)},
	]:
		var f_inst: Node3D = ModelLibrary.instantiate_model(GLB_YARD_FENCE, false, {}, false, 0.65)
		if f_inst != null:
			for plank in ModelLibrary.collect_materials_by_prefixes(f_inst, ["Wood_"]):
				ProceduralMaterials.set_material_emission(plank, Color(0.18, 0.20, 0.24), 0.70)
			f_inst.name = "YardFence"
			f_inst.position = f_spec["pos"]
			f_inst.rotation.y = float(f_spec["rot_y"])
			f_inst.scale = f_spec["scale"]
			visual.add_child(f_inst)

	# Iconic ref_01 tall ghostly winter conifer / pine trees framing the right flank against bright misty sky!
	var pine_specs: Array[Dictionary] = [
		{"pos": Vector3(14.7, 0.0, -5.8), "scale": Vector3(0.96, 0.85, 0.96), "rot_y": 0.2},
		{"pos": Vector3(18.2, 0.0, -8.8), "scale": Vector3(1.05, 0.98, 1.05), "rot_y": -0.6},
		{"pos": Vector3(15.5, 0.0, -9.5), "scale": Vector3(0.77, 0.68, 0.77), "rot_y": 1.1},
		{"pos": Vector3(-15.2, 0.0, -10.5), "scale": Vector3(0.77, 0.52, 0.77), "rot_y": -0.4},
	]
	for pi in range(pine_specs.size()):
		var ps: Dictionary = pine_specs[pi]
		var pine_inst: Node3D = ModelLibrary.instantiate_model(GLB_PINE_TREE, false, {}, false, 0.45)
		if pine_inst != null:
			# The farther branches pick up more sky haze.
			var haze := clampf((-float(ps["pos"].z) - 3.0) * 0.115, 0.18, 0.75)
			for bark in ModelLibrary.collect_materials_by_prefixes(pine_inst, ["Wood_"]):
				ProceduralMaterials.set_material_emission(bark, Color(0.52, 0.59, 0.73), haze)
			for spray in ModelLibrary.collect_materials_by_prefixes(pine_inst, ["Pine_"]):
				if spray is ShaderMaterial:
					spray.shader = preload("res://shaders/spruce.gdshader")
					spray.set_shader_parameter("haze", haze)
			pine_inst.name = "WinterPine_%d" % pi
			pine_inst.position = ps["pos"]
			pine_inst.scale = ps["scale"]
			pine_inst.rotation.y = float(ps["rot_y"])
			visual.add_child(pine_inst)

	# Gnarled bare winter dead tree silhouettes adding jagged sky texture
	var tree_specs: Array[Dictionary] = [
		{"pos": Vector3(20.2, 0.0, -7.2), "scale": Vector3(1.05, 1.10, 1.05), "rot_y": 0.3},
		{"pos": Vector3(-17.6, 0.0, -6.4), "scale": Vector3(0.79, 0.81, 0.79), "rot_y": 0.8},
	]
	for ti in range(tree_specs.size()):
		var t_info: Dictionary = tree_specs[ti]
		var tree_inst: Node3D = ModelLibrary.instantiate_model(GLB_DEAD_TREE, false, {}, false, 0.50)
		if tree_inst != null:
			tree_inst.name = "DeadTree_%d" % ti
			tree_inst.position = t_info["pos"]
			tree_inst.scale = t_info["scale"]
			tree_inst.rotation.y = float(t_info["rot_y"])
			visual.add_child(tree_inst)


func _build_night_outer_shell_and_roof(parent: Node3D, loc: Dictionary) -> void:
	var visual := Node3D.new()
	visual.name = "OuterShellVisual"
	parent.add_child(visual)

	var x_min: float = float(loc["house_x_min"])
	var x_max: float = float(loc["house_x_max"])
	var floors: int = (loc.get("floor_levels", [0.0, 3.2]) as Array).size()
	var t_out: float = ShelterConstants.OUTER_WALL_THICKNESS
	var room_h: float = ShelterConstants.FLOOR_HEIGHT
	var door_h: float = ShelterConstants.DOORWAY_HEIGHT
	var door_z_half: float = ShelterConstants.DOORWAY_Z_HALF
	var depth_total: float = ShelterConstants.ROOM_DEPTH + ShelterConstants.BACK_WALL_THICKNESS
	var z_mid: float = -ShelterConstants.BACK_WALL_THICKNESS * 0.5

	for side_x in [x_min - t_out * 0.5, x_max + t_out * 0.5]:
		var back_d: float = (-door_z_half) - (ShelterConstants.ROOM_Z_BACK - ShelterConstants.BACK_WALL_THICKNESS)
		_add_box(visual, "OuterF0_Back", Vector3(t_out, room_h, back_d), Vector3(side_x, room_h * 0.5, (ShelterConstants.ROOM_Z_BACK - ShelterConstants.BACK_WALL_THICKNESS) + back_d * 0.5), materials.exterior_wall)
		var front_d: float = ShelterConstants.ROOM_Z_FRONT - door_z_half
		_add_box(visual, "OuterF0_Front", Vector3(t_out, room_h, front_d), Vector3(side_x, room_h * 0.5, door_z_half + front_d * 0.5), materials.exterior_wall)
		var lintel_h: float = room_h - door_h
		_add_box(visual, "OuterF0_Header", Vector3(t_out, lintel_h, door_z_half * 2.0), Vector3(side_x, door_h + lintel_h * 0.5, 0.0), materials.exterior_wall)

	if floors > 1:
		var upper_h: float = room_h * float(floors - 1) + ShelterConstants.SLAB_THICKNESS
		var upper_y_center: float = room_h + upper_h * 0.5
		_add_box(visual, "OuterUpper_L", Vector3(t_out, upper_h, depth_total), Vector3(x_min - t_out * 0.5, upper_y_center, z_mid), materials.exterior_wall)
		_add_box(visual, "OuterUpper_R", Vector3(t_out, upper_h, depth_total), Vector3(x_max + t_out * 0.5, upper_y_center, z_mid), materials.exterior_wall)

	var roof_base_y: float = room_h * float(floors) + ShelterConstants.SLAB_THICKNESS
	var roof_w: float = (x_max - x_min) + t_out * 2.0 + 1.6
	if loc.get("roof_style", &"pitched") == &"flat":
		_add_box(visual, "FlatParapetL", Vector3(0.45, 0.95, depth_total + 0.3), Vector3(x_min - 0.1, roof_base_y + 0.45, z_mid), materials.roof_dark)
		_add_box(visual, "FlatParapetR", Vector3(0.45, 0.95, depth_total + 0.3), Vector3(x_max + 0.1, roof_base_y + 0.45, z_mid), materials.roof_dark)
		_add_box(visual, "FlatParapetBack", Vector3(roof_w, 0.72, 0.42), Vector3(0.0, roof_base_y + 0.36, ShelterConstants.ROOM_Z_BACK - 0.1), materials.roof_dark)
		_add_box(visual, "RoofSignboard", Vector3(4.6, 1.05, 0.24), Vector3(-3.8, roof_base_y + 1.25, -0.35), materials.roof_dark)
		_add_box(visual, "RoofWaterTank", Vector3(1.6, 1.9, 1.6), Vector3(5.2, roof_base_y + 0.95, -0.8), materials.roof_dark)
	else:
		var night_attic: Node3D = ModelLibrary.instantiate_model(
			GLB_ATTIC_ROOF,
			false,
			{"Window_Glass": Color(0.24, 0.34, 0.42, 0.52), "Snow_Dust": Color(0.24, 0.29, 0.34)},
			true,
			0.55
		)
		if night_attic != null:
			night_attic.name = "NightAtticRoofModel"
			night_attic.position = Vector3((x_min + x_max) * 0.5, roof_base_y, 0.0)
			night_attic.scale = Vector3(roof_w / 19.8, 0.92, 1.0)
			visual.add_child(night_attic)
			_detail_attic(night_attic)
		else:
			var roof_h: float = 2.55
			var prism := PrismMesh.new()
			prism.size = Vector3(roof_w, roof_h, depth_total + 0.5)
			var roof_mesh := MeshInstance3D.new()
			roof_mesh.name = "PitchedRoof"
			roof_mesh.mesh = prism
			roof_mesh.material_override = materials.roof_dark
			roof_mesh.position = Vector3(0.0, roof_base_y + roof_h * 0.5, z_mid)
			visual.add_child(roof_mesh)
			_add_box(visual, "Chimney", Vector3(0.95, 2.1, 0.95), Vector3(4.8, roof_base_y + 1.75, -0.8), materials.roof_dark)


func _build_night_cutaway_black_frame(parent: Node3D, loc: Dictionary) -> void:
	var visual := Node3D.new()
	visual.name = "CutawayBlackFrame"
	parent.add_child(visual)

	var x_min: float = float(loc["house_x_min"])
	var x_max: float = float(loc["house_x_max"])
	var floor_levels: Array = loc.get("floor_levels", [0.0, 3.2])
	var floors: int = floor_levels.size()
	var t_out: float = ShelterConstants.OUTER_WALL_THICKNESS
	var slab_t: float = ShelterConstants.SLAB_THICKNESS
	var z_cut: float = ShelterConstants.ROOM_Z_FRONT + 0.025
	var full_w: float = (x_max - x_min) + t_out * 2.0
	var total_h: float = ShelterConstants.FLOOR_HEIGHT * float(floors) + slab_t * 2.0

	_add_box(visual, "GroundEarthCut", Vector3(76.0, 14.0, 0.16), Vector3(0.0, -7.0, z_cut), materials.cut_black, false)
	for f in range(1, floors):
		var fy: float = float(floor_levels[f])
		_add_box(visual, "Floor%dSlabCut" % f, Vector3(full_w + 0.06, slab_t + 0.04, 0.08), Vector3(0.0, fy - slab_t * 0.5, z_cut), materials.cut_black, false)
	var top_y: float = ShelterConstants.FLOOR_HEIGHT * float(floors)
	_add_box(visual, "TopSlabCut", Vector3(full_w + 0.10, slab_t + 0.06, 0.08), Vector3(0.0, top_y + slab_t * 0.5, z_cut), materials.cut_black, false)
	_add_box(visual, "OuterLeftCut", Vector3(t_out + 0.06, total_h + 0.06, 0.08), Vector3(x_min - t_out * 0.5, total_h * 0.5 - slab_t, z_cut), materials.cut_black, false)
	_add_box(visual, "OuterRightCut", Vector3(t_out + 0.06, total_h + 0.06, 0.08), Vector3(x_max + t_out * 0.5, total_h * 0.5 - slab_t, z_cut), materials.cut_black, false)


func _build_night_exterior_and_lamps(parent: Node3D, loc: Dictionary) -> void:
	var visual := Node3D.new()
	visual.name = "ExteriorBackdropVisual"
	parent.add_child(visual)

	_add_box(visual, "ExteriorStreet", Vector3(84.0, 0.4, 42.0), Vector3(0.0, -0.22, -19.0), materials.exterior_ground, false)
	var x_min: float = float(loc["house_x_min"])
	var x_max: float = float(loc["house_x_max"])
	var ext_min: float = float(loc.get("exterior_x_min", -11.6))
	var ext_max: float = float(loc.get("exterior_x_max", 11.6))
	_add_box(visual, "YardLeft", Vector3(x_min - ext_min + 2.0, 0.28, 4.0), Vector3((ext_min + x_min) * 0.5 - 1.0, -0.14, 0.0), materials.exterior_ground, false)
	_add_box(visual, "YardRight", Vector3(ext_max - x_max + 2.0, 0.28, 4.0), Vector3((x_max + ext_max) * 0.5 + 1.0, -0.14, 0.0), materials.exterior_ground, false)

	_build_district(visual, true)
	_hang_cable(visual, Vector3(-21.6, 7.0, -7.0), Vector3(-13.6, 6.89, -6.2), 0.93)
	_hang_cable(visual, Vector3(-13.6, 6.2, -6.2), Vector3(-8.6, 5.7, -2.0), 0.86)

	# Flanking skeletal dead trees & utility pole on night street edges
	var pole_n: Node3D = ModelLibrary.instantiate_model(GLB_UTILITY_POLE, false, {}, false, 0.55)
	if pole_n != null:
		pole_n.name = "NightUtilityPole"
		pole_n.position = Vector3(-13.8, 0.0, -6.2)
		visual.add_child(pole_n)
	var tree_n: Node3D = ModelLibrary.instantiate_model(GLB_DEAD_TREE, false, {}, false, 0.50)
	if tree_n != null:
		tree_n.name = "NightDeadTree"
		tree_n.position = Vector3(14.2, 0.0, -8.5)
		visual.add_child(tree_n)

	# Iconic ref_04 eerie streetlamps flanking the exterior exit zones (.glb + halo)
	var lamp_col := Color(0.76, 0.92, 0.86)
	for ext in loc.get("exterior_zones", []):
		var lx: float = float(ext.get("lamp_x", -10.5))
		var sl_inst: Node3D = ModelLibrary.instantiate_model(
			GLB_STREETLAMP,
			false,
			{"Bulb_Glow": Color(0.84, 0.94, 0.90, 1.0)},
			false
		)
		if sl_inst != null:
			sl_inst.name = "StreetLampModel_%s" % ext["id"]
			sl_inst.position = Vector3(lx, 0.0, -1.55)
			visual.add_child(sl_inst)
		else:
			_add_cylinder(visual, "StreetLampPole_%s" % ext["id"], 0.075, 4.6, Vector3(lx, 2.3, -1.55), materials.roof_dark, false)

		var halo := MeshInstance3D.new()
		halo.name = "StreetLampHalo_%s" % ext["id"]
		var hq := QuadMesh.new()
		hq.size = Vector2(3.45, 3.45)
		halo.mesh = hq
		halo.material_override = materials.make_lamp_halo_material(lamp_col, 0.57)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position = Vector3(lx, 4.56, -1.45)
		visual.add_child(halo)

		var lamp_light := OmniLight3D.new()
		lamp_light.name = "StreetLampLight_%s" % ext["id"]
		lamp_light.position = Vector3(lx, 3.3, -0.45)
		lamp_light.light_color = lamp_col
		lamp_light.light_energy = 3.65
		lamp_light.omni_range = 7.2
		lamp_light.omni_attenuation = 1.25
		lamp_light.shadow_enabled = false
		parent.add_child(lamp_light)


static func _add_box(
	parent: Node3D,
	node_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	cast_shadows: bool = true
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _add_cylinder(
	parent: Node3D,
	node_name: String,
	radius: float,
	height: float,
	pos: Vector3,
	mat: Material,
	cast_shadows: bool = true,
	rot: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 10
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
