@tool
extends CutawaySection

## Outer shell, roof, internal partitions, vertical connectors and cut faces.
const Passage := preload("res://scripts/visual/traversal_geometry.gd")
var _porch_height := 0.0


func build(loc: Dictionary) -> void:
	if loc.is_empty():
		var occupied := not Engine.is_editor_hint() and GameState.run_state != null and GameState.run_state.outbreak != null
		_porch_height = ShelterConstants.DOORWAY_HEIGHT if occupied else 0.0
		_build_outer_shell_and_roof(self)
		_build_partition_walls(self)
		_build_open_archways(self)
		_build_staircase(self)
		_build_ladder(self)
		_build_cutaway_black_frame(self)
		return

	var floor_levels: Array = loc["floor_levels"]
	_build_night_outer_shell_and_roof(self, loc)
	var facade := preload("res://scripts/world/building/county_facade.gd").new()
	add_child(facade)
	facade.begin(materials)
	facade.build(loc)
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
	var total_h: float = ShelterLayoutConfig.ROOF_Y + ShelterConstants.SLAB_THICKNESS
	var depth_total: float = ShelterConstants.ROOM_DEPTH + ShelterConstants.BACK_WALL_THICKNESS
	var z_mid: float = -ShelterConstants.BACK_WALL_THICKNESS * 0.5

	# Cut both the wall and its foreground edge so a walker stays visible
	# all the way from the pavement to the first room.
	var west := x_min - t_out * 0.5
	var gap := _porch_height + ShelterConstants.SLAB_THICKNESS if _porch_height > 0 else 0.0
	_add_box(visual, "OuterWall_Left", Vector3(t_out, total_h - gap, depth_total),
			Vector3(west, (total_h + gap) * 0.5 - ShelterConstants.SLAB_THICKNESS, z_mid), materials.exterior_wall)
	if _porch_height > 0:
		var depth := -ShelterConstants.DOORWAY_Z_HALF - ShelterConstants.ROOM_Z_BACK + ShelterConstants.BACK_WALL_THICKNESS
		_add_box(visual, "PorchReveal", Vector3(t_out, _porch_height, depth),
				Vector3(west, _porch_height * 0.5, -ShelterConstants.DOORWAY_Z_HALF - depth * 0.5), materials.exterior_wall)
		_add_box(visual, "PorchLintel", Vector3(t_out + 0.18, 0.14, depth_total),
				Vector3(west, _porch_height + 0.046, z_mid), materials.wood_dark)
		_add_box(visual, "Threshold", Vector3(t_out + 0.34, 0.10, 2.04),
				Vector3(west, -0.016, 0.23), materials.metal_ladder)
	_add_box(visual, "OuterWall_Right", Vector3(t_out, total_h, depth_total), Vector3(x_max + t_out * 0.5, total_h * 0.5 - ShelterConstants.SLAB_THICKNESS, z_mid), materials.exterior_wall)

	# Precast roof, snow lip, vent stacks and a short stairwell head.
	var roof := ShelterLayoutConfig.ROOF_Y
	var width := x_max - x_min + t_out * 2.0
	_add_box(visual, "Parapet", Vector3(width, 0.32, depth_total), Vector3(0.0, roof + 0.15, z_mid), materials.exterior_wall)
	_add_box(visual, "Coping", Vector3(width + 0.31, 0.10, depth_total + 0.20), Vector3(0, roof + 0.36, z_mid), materials.roof_dark)
	_add_box(visual, "StairHead", Vector3(2.28, 0.91, 1.95), Vector3(-0.32, roof + 0.65, 0.42), materials.exterior_wall)
	_add_box(visual, "StairCap", Vector3(2.55, 0.14, 2.28), Vector3(-0.34, roof + 1.13, 0.42), materials.roof_dark)
	for x: float in [-7.36, -4.38, 3.59, 7.78]:
		_add_box(visual, "Vent", Vector3(0.61, 0.78, 0.69), Vector3(x, roof + 0.66, 1.02), materials.exterior_wall)
		_add_box(visual, "Hood", Vector3(0.79, 0.09, 0.88), Vector3(x, roof + 1.03, 1.02), materials.roof_dark)
		_add_box(visual, "VentSlit", Vector3(0.48, 0.125, 0.04), Vector3(x, roof + 0.84, 1.39), materials.cut_black, false)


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
	_build_staircase_parametric(parent, ShelterLayoutConfig.STAIR_TOP_X,
		ShelterLayoutConfig.STAIR_BOTTOM_X, ShelterLayoutConfig.FLOOR_LEVELS[1],
		ShelterLayoutConfig.FLOOR_LEVELS[2])


func _build_staircase_parametric(parent: Node3D, x0: float, x1: float, y0: float, y1: float) -> void:
	var stair_root := Node3D.new()
	stair_root.name = "Staircase"
	parent.add_child(stair_root)

	var visual := Node3D.new()
	visual.name = "Visual"
	stair_root.add_child(visual)

	var z_center: float = Passage.STAIR_Z
	var dx: float = x1 - x0
	var dy: float = y1 - y0

	var stair_inst: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_STAIRCASE)
	if stair_inst != null:
		stair_inst.name = "StaircaseModel"
		stair_inst.position = Vector3((x0 + x1) * 0.5, y0, z_center)
		# Keep the rail on the far side of the tread so the legs remain visible.
		stair_inst.scale = Vector3(dx / 3.2, dy / 3.2, -1.0)
		visual.add_child(stair_inst)
		if not Engine.is_editor_hint() and GameState.run_state and GameState.run_state.outbreak:
			var cutaway := preload("res://scripts/outbreak/stair_cutaway.gd").new()
			stair_root.add_child(cutaway)
			cutaway.setup(stair_inst, x0, x1, y0)
		return

	# Safe procedural fallback
	var stair_depth: float = 1.12
	var slope_len: float = sqrt(dx * dx + dy * dy)
	var slope_angle: float = atan2(dy, dx)
	var step_count: int = Passage.TREAD_COUNT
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

	# Turn the ladder into profile. The runner can move out beside it at
	# either landing without passing through the rungs or the deck.
	var reach := Vector3.BACK.rotated(Vector3.UP, Passage.LADDER_YAW) * Passage.LADDER_REACH
	visual.position = Vector3(lx, y0, Passage.LADDER_Z) + reach
	visual.rotation.y = Passage.LADDER_YAW - PI
	visual.scale.y = (y1 - y0) / ShelterConstants.FLOOR_HEIGHT
	var ladder_inst: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_LADDER)
	if ladder_inst != null:
		ladder_inst.name = "LadderModel"
		# The original mesh's timber collar encloses a different, closed hatch.
		# Only remove that surface from ModelLibrary's per-instance mesh copy.
		for child in ladder_inst.find_children("*", "MeshInstance3D", true, false):
			var mesh := (child as MeshInstance3D).mesh as ArrayMesh
			if mesh == null:
				continue
			for i in range(mesh.get_surface_count() - 1, -1, -1):
				var mat := mesh.surface_get_material(i)
				if mat and mat.resource_name == "Wood_Dark":
					mesh.surface_remove(i)
		visual.add_child(ladder_inst)
		return

	var total_h: float = Passage.RAIL_TOP
	for sign_x in [-1.0, 1.0]:
		_add_box(visual, "Rail", Vector3(0.055, total_h, 0.06), Vector3(sign_x * 0.25, total_h * 0.5, 0.0), materials.metal_ladder)
	for index in Passage.RUNG_COUNT:
		_add_box(visual, "Rung", Vector3(0.50, 0.04, 0.04), Vector3(0.0, Passage.FIRST_RUNG + index * Passage.RUNG_HEIGHT, 0.0), materials.metal_ladder)


## Use the very same opening intervals as the rooms. A continuous foreground
## beam here used to visually cut every climbing character in two.
func _build_floor_cut(visual: Node3D, bays: Array, level: int, fy: float, left: float, right: float) -> void:
	var openings: Array[Vector2] = []
	for bay in bays:
		if int(bay["floor"]) == level and (bay.has("stair_cutout") or bay.has("ladder_cutout")):
			openings.append(bay.get("stair_cutout", bay.get("ladder_cutout")))
	openings.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	openings.append(Vector2(right, right))
	var slab_t := ShelterConstants.SLAB_THICKNESS
	for gap in openings:
		if gap.x > left:
			_add_box(visual, "Floor%dSlabCut" % level,
				Vector3(gap.x - left, slab_t + 0.04, 0.08),
				Vector3((left + gap.x) * 0.5, fy - slab_t * 0.5, ShelterConstants.ROOM_Z_FRONT + 0.025),
				materials.cut_black, false)
		left = maxf(left, gap.y)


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
	var total_h: float = ShelterLayoutConfig.ROOF_Y + slab_t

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

	for floor_idx in range(1, ShelterLayoutConfig.FLOOR_LEVELS.size()):
		_build_floor_cut(visual, ShelterLayoutConfig.get_room_bays(), floor_idx,
			ShelterLayoutConfig.FLOOR_LEVELS[floor_idx], x_min - t_out - 0.03, x_max + t_out + 0.03)
	var top_y := ShelterLayoutConfig.ROOF_Y - slab_t
	_add_box(visual, "TopSlabCut", Vector3(full_w + 0.10, slab_t + 0.06, 0.08), Vector3(0.0, top_y + slab_t * 0.5, z_cut), materials.cut_black, false)
	var gap := _porch_height + slab_t if _porch_height > 0 else 0.0
	_add_box(visual, "OuterLeftCut", Vector3(t_out + 0.06, total_h - gap + 0.06, 0.08),
			Vector3(x_min - t_out * 0.5, (total_h + gap) * 0.5 - slab_t, z_cut), materials.cut_black, false)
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
	elif loc.get("roof_style", &"pitched") == &"pitched":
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
		_build_floor_cut(visual, loc["room_bays"], f, fy, x_min - t_out - 0.03, x_max + t_out + 0.03)
	var top_y: float = ShelterConstants.FLOOR_HEIGHT * float(floors)
	_add_box(visual, "TopSlabCut", Vector3(full_w + 0.10, slab_t + 0.06, 0.08), Vector3(0.0, top_y + slab_t * 0.5, z_cut), materials.cut_black, false)
	_add_box(visual, "OuterLeftCut", Vector3(t_out + 0.06, total_h + 0.06, 0.08), Vector3(x_min - t_out * 0.5, total_h * 0.5 - slab_t, z_cut), materials.cut_black, false)
	_add_box(visual, "OuterRightCut", Vector3(t_out + 0.06, total_h + 0.06, 0.08), Vector3(x_max + t_out * 0.5, total_h * 0.5 - slab_t, z_cut), materials.cut_black, false)
