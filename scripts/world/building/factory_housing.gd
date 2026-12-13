@tool
extends CutawaySection

## Two façades frame the opened unit. Keep the entrance recessed behind the
## visitor's path. All other wing geometry ends outside the playable cut.
const MODEL_ROOT := "res://assets/models/architecture/"
const IVORY := Color("eee2c5")
const INK := Color("202934")


func build() -> void:
	name = "FactoryHousing"
	for side: int in [-1, 1]:
		var x := side * 10.6
		for floor_idx in 3:
			var entrance := side < 0 and floor_idx == 0
			var closed := (side < 0 and floor_idx == 1) or (side > 0 and floor_idx == 2)
			var module := "unit_entrance" if entrance else ("balcony" if closed else "walkup")
			var bay := _model(module, Vector3(x, ShelterLayoutConfig.FLOOR_LEVELS[floor_idx], -0.95 if entrance else 1.05))
			if bay and side > 0 and floor_idx == 1:
				bay.scale.x = -1
		_add_box(self, "EndSlab", Vector3(3.15, 0.23, 4.05), Vector3(x, 3.16, -0.19), materials.exterior_wall)
		_add_box(self, "EndParapet", Vector3(3.1, 0.61, 3.34), Vector3(x, 9.9, -0.41), materials.exterior_wall)
		_add_box(self, "EndCoping", Vector3(3.35, 0.12, 3.68), Vector3(x, 10.24, -0.34), materials.roof_dark)
		_add_box(self, "EndSnow", Vector3(3.31, 0.064, 3.58), Vector3(x, 10.34, -0.38), _paint(Color("a6b2bf")), false)
		_riser(side * 12.11)
		_model("heat_main", Vector3(side * 16.1, 0.0, -2.53))
		_hang_cable(self, Vector3(side * 17.5, 7.9, -4.2), Vector3(side * 11.96, 6.62, 1.08), 0.76)
		_hang_cable(self, Vector3(side * 17.5, 7.8, -4.2), Vector3(side * 11.96, 6.51, 1.08), 0.99)
		_hang_cable(self, Vector3(x - 1.53, 6.43, 1.53), Vector3(x + 1.53, 6.55, 1.53), 0.23)
	for i in 2:
		var drain := _add_cylinder(self, "Downpipe", 0.077, 9.92, Vector3((-1 if i == 0 else 1) * 9.27, 5.05, 1.81), materials.metal_ladder, false)
		drain.rotation.z = 0.005 if i == 0 else -0.004
	var scooter := _model("scooter", Vector3(-12.47, 0.02, 1.68))
	if scooter:
		scooter.rotation = Vector3(0.05, -0.22, 0)
	# Painted enamel signs and a crooked diamond of red paper.
	_plate("机修厂家属院", Vector3(-10.63, 3.05, 1.83), 2.66, 0.65, Color("165782"))
	_plate("3 号楼", Vector3(10.62, 6.58, 1.84), 1.88, 0.73, Color("225578"))
	_plate("二单元", Vector3(-10.45, 2.46, 0.64), 1.19, 0.36, Color("225578"))
	_sign("1959", Vector3(-0.32, 10.76, 1.41), 0.38, Color("aea48d"))
	var red := _paint(Color("9a3226"))
	var diamond := _add_box(self, "NewYear", Vector3(0.38, 0.38, 0.012), Vector3(-10.87, 1.54, -0.60), red, false)
	diamond.rotation.z = 0.76
	_sign("福", Vector3(-10.87, 1.54, -0.585), 0.26, INK)
	for i in 3:
		_sign(str(i + 1), Vector3(-2.22, 1.69 + i * 3.2, -1.94), 0.49, Color("8e856b"))
	_hang_cable(self, Vector3(-2.84, 9.37, -0.29), Vector3(2.96, 9.15, -0.41), 0.24)


func _model(asset: String, where: Vector3) -> Node3D:
	var instance := ModelLibrary.instantiate_model(MODEL_ROOT + asset + ".glb", false, {}, false, 0.65)
	if instance:
		instance.name = asset.to_pascal_case()
		instance.position = where
		add_child(instance)
		# Bounce from the snow follows the paint colour. Unlit glass stays dark.
		for mat in ModelLibrary.collect_materials_by_prefixes(instance, ["Plaster_", "Concrete_", "Metal_", "Fabric_", "Snow_"]):
			var pigment := ProceduralMaterials.get_material_albedo(mat)
			if mat is ShaderMaterial and mat.resource_name == "Plaster_Lime":
				mat.set_shader_parameter("u_bay", Vector4(where.x - 1.55, where.y, 3.10, 6))
				mat.set_shader_parameter("u_variation", fposmod(where.y * 0.133 + where.x * 0.153, 1.0))
				mat.set_shader_parameter("u_masonry", preload("res://assets/textures/scarred_plaster.png"))
			else:
				ProceduralMaterials.set_material_emission(mat, pigment, 0.23 if asset != "scooter" else 0.52)
	return instance


func _riser(x: float) -> void:
	for i in 2:
		var px := x + signf(x) * i * 0.19
		_add_cylinder(self, "HeatPipe", 0.064, 9.93, Vector3(px, 5.04, 1.27), materials.wood_dark, false)
		for h: float in [1.04, 3.32, 5.85, 7.98]:
			_add_cylinder(self, "PipeJoint", 0.087, 0.18, Vector3(px, h, 1.27), materials.metal_ladder, false)


func _paint(ink: Color) -> Material:
	var m := materials.make_room_wall_material(ink)
	ProceduralMaterials.set_material_emission(m, ink, 0.55)
	return m


func _plate(text: String, pos: Vector3, width: float, height: float, paint: Color) -> void:
	_add_box(self, "SignRim", Vector3(width, height, 0.04), pos, _paint(IVORY), false)
	_add_box(self, "Enamel", Vector3(width - 0.05, height - 0.05, 0.035), pos + Vector3.BACK * 0.03, _paint(paint), false)
	_sign(text, pos + Vector3.BACK * 0.061, minf(height * 0.72, (width - 0.27) / text.length()), IVORY)


func _sign(text: String, pos: Vector3, height: float, ink: Color) -> void:
	var lettering := Label3D.new()
	lettering.text = text
	lettering.font = ChalkIcons.get_bundled_font()
	lettering.font_size = 64
	lettering.pixel_size = height / 64.0
	lettering.outline_size = 1
	lettering.outline_modulate = ink
	lettering.modulate = ink
	lettering.position = pos
	lettering.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lettering)
