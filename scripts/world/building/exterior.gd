@tool
extends CutawaySection

## Skyline surroundings, garden, utility lines, trees and night street lighting.
const STREET_LAMP := preload("res://scenes/world/street_lamp.tscn")


func build(loc: Dictionary) -> void:
	if loc.is_empty():
		_build_exterior_backdrop(self)
	else:
		_build_night_exterior_and_lamps(self, loc)


func _build_district(parent: Node3D, night: bool) -> void:
	for side in [-1.0, 1.0]:
		var garden := ModelLibrary.instantiate_model(ShelterBuilder.GLB_WALL, false, {}, false)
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
	var pole_inst: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_UTILITY_POLE, false, {}, false, 0.55)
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
		var f_inst: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_YARD_FENCE, false, {}, false, 0.65)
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
		var pine_inst: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_PINE_TREE, false, {}, false, 0.45)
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
		var tree_inst: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_DEAD_TREE, false, {}, false, 0.50)
		if tree_inst != null:
			tree_inst.name = "DeadTree_%d" % ti
			tree_inst.position = t_info["pos"]
			tree_inst.scale = t_info["scale"]
			tree_inst.rotation.y = float(t_info["rot_y"])
			visual.add_child(tree_inst)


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
	var pole_n: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_UTILITY_POLE, false, {}, false, 0.55)
	if pole_n != null:
		pole_n.name = "NightUtilityPole"
		pole_n.position = Vector3(-13.8, 0.0, -6.2)
		visual.add_child(pole_n)
	var tree_n: Node3D = ModelLibrary.instantiate_model(ShelterBuilder.GLB_DEAD_TREE, false, {}, false, 0.50)
	if tree_n != null:
		tree_n.name = "NightDeadTree"
		tree_n.position = Vector3(14.2, 0.0, -8.5)
		visual.add_child(tree_n)

	for ext in loc.get("exterior_zones", []):
		var lamp := STREET_LAMP.instantiate() as Node3D
		lamp.position.x = float(ext.get("lamp_x", -10.5))
		lamp.name = "StreetLamp_%s" % ext["id"]
		var fixture: ModelMount = lamp.get_node("Fixture")
		var model := fixture.instantiate_model("", {"Bulb_Glow": Color(0.84, 0.94, 0.90)})
		if model == null:
			_add_cylinder(fixture, "StreetLampPole", 0.075, 4.6, Vector3(0, 2.3, 0), materials.roof_dark, false)
		var halo: MeshInstance3D = lamp.get_node("Halo")
		var light: OmniLight3D = lamp.get_node("Light")
		halo.material_override = materials.make_lamp_halo_material(light.light_color, 0.57)
		halo.visible = true
		visual.add_child(lamp)
