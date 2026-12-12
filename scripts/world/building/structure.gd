@tool
extends CutawaySection

## Outer shell, roof, internal partitions, vertical connectors and cut faces.


func build(loc: Dictionary) -> void:
	if loc.is_empty():
		_build_outer_shell_and_roof(self)
		_build_partition_walls(self)
		_build_open_archways(self)
		_build_staircase(self)
		_build_ladder(self)
		_build_cutaway_black_frame(self)
		return

	var floor_levels: Array = loc["floor_levels"]
	_build_night_outer_shell_and_roof(self, loc)
	_build_partition_walls_from_list(self, loc.get("partition_walls", []), floor_levels)
	_build_open_archways_from_list(self, loc.get("open_archways", []), floor_levels)
	for st in loc.get("stairs", []):
		var y0: float = float(floor_levels[int(st["from_floor"])])
		var y1: float = float(floor_levels[int(st["to_floor"])])
		_build_staircase_parametric(self, float(st["x_bottom"]), float(st["x_top"]), y0, y1)
	for ld in loc.get("ladders", []):
		var y0: float = float(floor_levels[int(ld["from_floor"])])
		var y1: float = float(floor_levels[int(ld["to_floor"])])
		_build_ladder_parametric(self, float(ld["x"]), y0, y1)
	_build_night_cutaway_black_frame(self, loc)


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
		ShelterBuilder.GLB_ATTIC_ROOF,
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
	var repairs := ModelLibrary.instantiate_model(ShelterBuilder.GLB_ATTIC_REPAIRS, false, {}, false)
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

		var df_inst: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_DOOR_FRAME)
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

	var stair_inst: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_STAIRCASE)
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
	var ladder_inst: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_LADDER)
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


func _build_night_outer_shell_and_roof(parent: Node3D, loc: Dictionary) -> void:
	var visual := Node3D.new()
	visual.name = "OuterShellVisual"
	parent.add_child(visual)

	var x_min: float = float(loc["house_x_min"])
	var x_max: float = float(loc["house_x_max"])
	var floors: int = (loc.get("floor_levels", ShelterLayoutConfig.FLOOR_LEVELS) as Array).size()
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
			ShelterBuilder.GLB_ATTIC_ROOF,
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
	var floor_levels: Array = loc.get("floor_levels", ShelterLayoutConfig.FLOOR_LEVELS)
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
