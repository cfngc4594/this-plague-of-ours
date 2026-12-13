@tool
extends CutawaySection

## Room bays, slab cutouts, windows, lamps and location-dependent furniture.
const Passage := preload("res://scripts/visual/traversal_geometry.gd")
const ROOM_LAMP := preload("res://scenes/world/room_lamp.tscn")
const WINDOW_LIGHT := preload("res://scenes/world/window_light.tscn")


func build(loc: Dictionary) -> void:
	var night := not loc.is_empty()
	var floors: Array = loc["floor_levels"] if night else ShelterLayoutConfig.FLOOR_LEVELS
	var bays: Array = loc["room_bays"] if night else ShelterLayoutConfig.get_room_bays()
	for bay in bays:
		_build_room_bay(self, bay, floors, night)
	if night:
		_build_night_interior_decor(self, loc, floors)
	else:
		_hang_cable(self, Vector3(-2.84, 2.87, -0.55), Vector3(2.85, 2.78, -0.55), 0.39)
		_hang_cable(self, Vector3(3.03, 2.77, -0.47), Vector3(8.5, 2.96, -0.47), 0.25)
		_hang_cable(self, Vector3(0.94, 6.18, 1.76), Vector3(8.6, 6.11, 1.76), 0.46)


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
	if bay.has("stair_cutout") or bay.has("ladder_cutout"):
		var cut: Vector2 = bay.get("stair_cutout", bay.get("ladder_cutout"))
		# The camera looks through the open side. Keep the cross-room walk behind it.
		_build_floor_with_cutout(visual, x_min, x_max, floor_y, slab_t, cut.x, cut.y, Passage.LANDING_EDGE, floor_mat)
	else:
		_add_box(
			visual,
			"Floor",
			Vector3(width, slab_t, ShelterConstants.ROOM_DEPTH),
			Vector3(x_center, floor_y - slab_t * 0.5, 0.0),
			floor_mat
		)

	# Keep broken planks off the openings. They are solid foreground meshes.
	if not bay.has("stair_cutout") and not bay.has("ladder_cutout"):
		var fragments := ModelLibrary.instantiate_model(ShelterBuilder.GLB_FRAGMENT, false, {}, false)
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
			ShelterBuilder.GLB_WINDOW,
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
			var window := WINDOW_LIGHT.instantiate() as Node3D
			window.position = Vector3(wx, floor_y, 0)
			var bounce: OmniLight3D = window.get_node("WindowBounce")
			if floor_idx > 0:
				bounce.light_energy += 0.12
			var shaft: MeshInstance3D = window.get_node("WindowLightShaft")
			(shaft.material_override as ShaderMaterial).set_shader_parameter("offset", wx)
			visual.add_child(window)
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
		if not bay.get("fixed_light", false):
			light_pos.x += (float(variation) - 2.0) * 0.37
			light_pos.y -= 0.075 * variation
		if not is_night and variation <= 1:
			light_col = Color(0.76, 0.87, 1.0)
		var lamp := ROOM_LAMP.instantiate() as Node3D
		lamp.position = light_pos
		var fixture: ModelMount = lamp.get_node("Fixture")
		var lamp_inst := fixture.instantiate_model("", {"Bulb_Glow": light_col.lightened(0.28)})
		if lamp_inst != null:
			lamp_inst.name = "HangingLampModel"
			var extra_cord := ceil_y - light_pos.y - 0.44
			if extra_cord > 0.0:
				_add_cylinder(visual, "Flex", 0.009, extra_cord, light_pos + Vector3.UP * (0.44 + extra_cord * 0.5), materials.cut_black, false)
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

		var halo: MeshInstance3D = lamp.get_node("LampHalo")
		halo.material_override = materials.make_lamp_halo_material(light_col, 0.54)
		halo.visible = true
		var pool: MeshInstance3D = lamp.get_node("LampBloomPool")
		pool.material_override = materials.make_light_beam_material(light_col, 0.26 if is_night else 0.22)
		pool.position.z += ShelterConstants.ROOM_Z_BACK - light_pos.z
		pool.visible = true
		var omni: OmniLight3D = lamp.get_node("RoomWarmLight")
		omni.light_color = light_col
		var energy_scale := 0.54 if bay.get("has_window", false) else 0.74
		omni.light_energy = float(bay["light_energy"]) * (0.97 if is_night else energy_scale)
		omni.omni_range = float(bay["light_range"]) * 0.82
		# The window bays get diffuse fill. Reserve cubemap shadows for
		# enclosed rooms where the overhead fixture is the key light.
		omni.shadow_enabled = not bay.get("has_window", false) and float(bay["light_energy"]) >= 1.0
		visual.add_child(lamp)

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
	mat: Material
) -> void:
	var y_mid: float = floor_y - slab_t * 0.5
	var z_back: float = ShelterConstants.ROOM_Z_BACK

	if cut_x0 > x_min + 0.02:
		_add_box(visual, "Floor_Left", Vector3(cut_x0 - x_min, slab_t, ShelterConstants.ROOM_DEPTH), Vector3((x_min + cut_x0) * 0.5, y_mid, 0.0), mat)
	if x_max > cut_x1 + 0.02:
		_add_box(visual, "Floor_Right", Vector3(x_max - cut_x1, slab_t, ShelterConstants.ROOM_DEPTH), Vector3((cut_x1 + x_max) * 0.5, y_mid, 0.0), mat)
	if cut_z0 > z_back + 0.02:
		_add_box(visual, "Floor_BackStrip", Vector3(cut_x1 - cut_x0, slab_t, cut_z0 - z_back), Vector3((cut_x0 + cut_x1) * 0.5, y_mid, (z_back + cut_z0) * 0.5), mat)


## Automatically populates Night Scavenging room bays with non-blocking lived-in wartime decor
## tucked neatly along back walls (radiators under windows, crooked frames, crates, sofas, tables, clutter).
func _build_night_interior_decor(parent: Node3D, loc: Dictionary, floor_levels: Array) -> void:
	var visual := Node3D.new()
	visual.name = "InteriorDecorVisual"
	parent.add_child(visual)
	for prop in loc.get("fixtures", []):
		var folder := "county"
		if prop.asset == "heat_main":
			folder = "architecture"
		elif prop.asset in ["sewing", "reading", "planter", "crock"]:
			folder = "facilities"
		var path := "res://assets/models/%s/%s.glb" % [folder, prop.asset]
		var piece := ModelLibrary.instantiate_model(path, false, {}, false, 0.82)
		if piece:
			piece.position = prop.pos
			piece.rotation.y = prop.yaw
			visual.add_child(piece)
	for sign_data in loc.get("signs", []):
		var label := String(sign_data.text)
		_plate(label, sign_data.pos, sign_data.width, 0.48, sign_data.color)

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
			var rad: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_PROP_RADIATOR)
			if rad != null:
				rad.name = "NightRad_%d" % idx
				rad.position = Vector3(wx, fy, -1.86)
				visual.add_child(rad)
				idx += 1

		# 2. Crooked framed picture on wall where not intersecting window
		if loc.has("fixtures"):
			continue # Authored workspaces already have furnishings and painted signs.
		var frame_x: float = lerpf(x0 + 1.15, x1 - 1.15, 0.25 if (idx % 2 == 0) else 0.75)
		if not bay.get("has_window", false) or absf(frame_x - float(bay["window_x"])) > 1.35:
			var furnishings := [ShelterBuilder.GLB_TOWN, ShelterBuilder.GLB_NOTICES, ShelterBuilder.GLB_PROP_FRAME, ShelterBuilder.GLB_PANTRY, ShelterBuilder.GLB_PORTRAIT]
			var choice := String(bay["id"]).hash() % furnishings.size()
			var frm := ModelLibrary.instantiate_model(furnishings[choice], false, {}, false)
			if frm != null:
				frm.name = "NightFrame_%d" % idx
				frm.position = Vector3(frame_x, fy + (1.54 if furnishings[choice] == ShelterBuilder.GLB_PANTRY else 1.92), -1.96)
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

		var pool: Array[String] = [ShelterBuilder.GLB_PROP_SOFA, ShelterBuilder.GLB_PROP_TABLE_CHAIR, ShelterBuilder.GLB_PROP_CRATES, ShelterBuilder.GLB_PROP_CLUTTER]
		var chosen_path: String = pool[abs(String(bay["id"]).hash()) % pool.size()]
		var prop_inst: Node3D = ModelLibrary.instantiate_model(chosen_path)
		if prop_inst != null:
			prop_inst.name = "NightDecor_%d" % idx
			prop_inst.position = Vector3(cand_x, fy, -1.56)
			prop_inst.scale = Vector3(0.86, 0.88, 0.86)
			visual.add_child(prop_inst)
			idx += 1
