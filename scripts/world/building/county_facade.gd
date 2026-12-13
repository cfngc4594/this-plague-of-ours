@tool
extends CutawaySection

## Signs are painted at world scale. One projects over the point of entry,
## so each place is identifiable even with all interior fog curtains closed.
const SNOW := Color("596979")
const RED := Color("753228")
const BLUE := Color("215069")


func build(loc: Dictionary) -> void:
	name = "CountyFrontage"
	var top: float = loc.floor_levels.size() * ShelterConstants.FLOOR_HEIGHT + ShelterConstants.SLAB_THICKNESS
	var half := float(loc.house_x_max)
	var style := StringName(loc.roof_style)
	var from_east: bool = loc.spawn_facing < 0
	var entry := (half + 0.62) * (1.0 if from_east else -1.0)
	var tint: Color = loc.get("sign_color", RED if style in [&"industrial", &"canteen", &"cinema"] else BLUE)
	var plaque_width := String(loc.name).length() * 0.38 + 0.4
	_add_box(self, "Cantilever", Vector3(2.35, 0.083, 0.116), Vector3(entry, 3.19, 1.36), materials.metal_ladder)
	for side in [-1, 1]:
		_add_box(self, "Bracket", Vector3(0.043, 0.65, 0.067), Vector3(entry + side * 0.79, 3.19, 1.73), materials.metal_ladder)
	_plate(loc.name, Vector3(entry, 2.84, 2.04), plaque_width, 0.61, tint)
	_add_box(self, "SignSnow", Vector3(plaque_width + 0.027, 0.041, 0.16), Vector3(entry, 3.163, 2.04), _paint(SNOW), false)
	if style == &"pitched":
		return
	if style == &"flat":
		_plate(loc.name, Vector3(-3.8, top + 1.25, -0.19), 4.5, 0.98, tint)
		return
	var span := 2.0 * (half + 0.67)
	_add_box(self, "Fascia", Vector3(span, 0.34, 4.37), Vector3(0, top + 0.16, 0), materials.exterior_wall)
	_add_box(self, "Snow", Vector3(span + 0.06, 0.073, 4.42), Vector3(0, top + 0.36, 0), _paint(SNOW))
	match style:
		&"industrial":
			_sawtooth(half, top)
		&"depot":
			for x in [-7.2, -3.7, -0.15, 3.42, 7.11]:
				_add_box(self, "Vent", Vector3(2.14, 0.79, 1.58), Vector3(x, top + 0.73, -0.45), materials.roof_dark)
				_add_box(self, "Slit", Vector3(1.45, 0.32, 0.06), Vector3(x, top + 0.86, 0.395), _paint(BLUE))
				_add_box(self, "SnowCap", Vector3(2.34, 0.11, 1.92), Vector3(x, top + 1.17, -0.45), _paint(SNOW))
			_plate("纺  织  二  厂", Vector3(-4.9, top + 1.04, 1.64), 4.58, 1.16, tint)
		&"cinema":
			for i in 3:
				var w := 11.2 - i * 3.06
				var y := top + 0.56 + i * 0.39
				_add_box(self, "Pediment", Vector3(w, 0.42, 1.43), Vector3(0, y, 1.35), materials.exterior_wall)
				_add_box(self, "Cornice", Vector3(w + 0.28, 0.087, 1.5), Vector3(0, y + 0.22, 1.35), _paint(SNOW))
			_plate("北 岭 工 人 文 化 宫", Vector3(0, top + 0.89, 2.125), 6.83, 1.04, tint)
		&"market":
			var stripes := 31
			var colors := [_paint(Color("27604b")), _paint(Color("aa9a72"))]
			for i in stripes:
				var x := span * ((i + 0.5) / stripes - 0.5)
				var roof := _add_box(self, "Canvas", Vector3(span / stripes + 0.01, 0.09, 2.14),
					Vector3(x, top + 0.17, 1.74), colors[i % 2], false)
				roof.rotation.x = 0.26
				_add_box(self, "Valance", Vector3(span / stripes + 0.01, 0.26, 0.08),
					Vector3(x, top - 0.185, 2.75), colors[i % 2], false)
			_plate("河 滩 农 贸 市 场", Vector3(0, top + 0.79, 1.75), 6.06, 1.16, Color("205143"))
		&"terminal":
			_add_box(self, "Awning", Vector3(span + 1.62, 0.275, 5.1), Vector3(0, top + 0.36, 0.3), _paint(BLUE))
			_add_box(self, "AwningSnow", Vector3(span + 1.65, 0.087, 5.18), Vector3(0, top + 0.54, 0.3), _paint(SNOW))
			_plate("北 岭 汽 车 客 运 站", Vector3(0.35, top + 1.21, 1.86), 8.21, 1.31, tint)
			_plate("2 站台", Vector3(-15.68, 2.65, -1.65), 1.49, 0.48, tint)
		&"canteen":
			for x in [-6.2, -4.68, 2.52, 4.16, 6.32]:
				_add_cylinder(self, "Extractor", 0.31, 1.28, Vector3(x, top + 0.925, -0.42), materials.metal_ladder)
				_add_cylinder(self, "RainCap", 0.55, 0.135, Vector3(x, top + 1.59, -0.42), materials.roof_dark)
			_plate("职 工 食 堂", Vector3(-0.9, top + 0.93, 1.25), 4.3, 0.98, tint)


func _sawtooth(half: float, top: float) -> void:
	var pitch := 2.0 * half / 5.0
	var glass := _paint(Color("253b40"))
	for i in 5:
		var x := -half + pitch * (i + 0.5)
		_add_box(self, "Clerestory", Vector3(pitch - 0.07, 1.19, 3.15), Vector3(x, top + 0.78, -0.11), materials.roof_dark)
		for j in 6:
			var window_x := x + (j - 2.5) * pitch / 6.0
			_add_box(self, "Glass", Vector3(pitch / 6.0 - 0.08, 0.36 + j * 0.125, 0.12),
				Vector3(window_x, top + 0.80 + j * 0.064, 1.49), glass, false)
		var angle := atan2(0.9, pitch)
		var roof := _add_box(self, "Rib", Vector3(pitch + 0.27, 0.14, 3.71), Vector3(x, top + 1.56, 0), materials.roof_dark)
		roof.rotation.z = angle
		var snow := _add_box(self, "Drift", Vector3(pitch + 0.16, 0.064, 3.68), Vector3(x, top + 1.66, 0), _paint(SNOW))
		snow.rotation.z = angle
	for x in [-half * 0.72, -half * 0.45]:
		_add_cylinder(self, "Stack", 0.48, 4.36, Vector3(x, top + 2.24, -1.25), materials.wood_dark)
		for y in [3.51,4.19]:
			_add_cylinder(self, "Stripe", 0.498, 0.29, Vector3(x, top + y, -1.25), _paint(SNOW))
