@tool
extends Control

## One card per roster member. Keep the original drawn portrait as a fallback.
var _style := 0
var _alive := true
var _portrait_tex: Texture2D


func _ready() -> void:
	if Engine.is_editor_hint():
		_portrait_tex = ModelLibrary.get_portrait_by_style(_style)


func configure(id: StringName, character_name: String, status: String, style: int, alive: bool, tilt: float) -> void:
	_alive = alive
	_style = style
	_portrait_tex = ModelLibrary.get_portrait_texture(id)
	if _portrait_tex == null:
		_portrait_tex = ModelLibrary.get_portrait_by_style(style)
	pivot_offset = size * 0.5
	rotation_degrees = tilt
	$CharacterName.text = character_name
	$Status.text = status
	if not alive:
		$Status.add_theme_color_override("font_color", Color(0.62, 0.18, 0.16))
	queue_redraw()


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	# Drop shadow
	draw_rect(Rect2(Vector2(4.0, 6.0), size), Color(0.0, 0.0, 0.0, 0.65), true)
	# Polaroid weathered off-white paper border (extra bottom chin for caption!)
	draw_rect(full, ShelterConstants.COLOR_PAPER_WHITE, true)
	var photo := Rect2(Vector2(8.0, 8.0), Vector2(size.x - 16.0, 122.0))
	draw_rect(photo, Color(0.14, 0.145, 0.155, 1.0), true)

	if _portrait_tex != null:
		var tint: Color = Color(0.96, 0.95, 0.92, 1.0) if _alive else Color(0.62, 0.60, 0.60, 0.92)
		var tsz: Vector2 = _portrait_tex.get_size()
		var aspect: float = photo.size.x / maxf(photo.size.y, 1.0)
		var src_w: float = tsz.x
		var src_h: float = minf(tsz.y, src_w / maxf(aspect, 0.1))
		draw_texture_rect_region(_portrait_tex, photo, Rect2(Vector2.ZERO, Vector2(src_w, src_h)), tint)
		for s in range(4):
			var sx: float = photo.position.x + 22.0 + float(s) * 30.0
			draw_line(Vector2(sx, photo.position.y + 4.0), Vector2(sx - 12.0, photo.end.y - 4.0), Color(0.05, 0.05, 0.06, 0.16), 1.0, true)
		if not _alive:
			draw_rect(photo, Color(0.05, 0.02, 0.02, 0.34), true)
			draw_line(photo.position + Vector2(8.0, 8.0), photo.end - Vector2(8.0, 8.0), Color(0.72, 0.20, 0.18, 0.72), 2.4, true)
		return

	# High-contrast B&W portrait silhouette fallback (0=Pavle, 1=Katia, 2=Bruno)
	var cx: float = photo.position.x + photo.size.x * 0.5
	var cy: float = photo.position.y + photo.size.y * 0.54
	var light := Color(0.82, 0.82, 0.80) if _alive else Color(0.56, 0.56, 0.56)
	var mid := Color(0.48, 0.48, 0.47) if _alive else Color(0.32, 0.32, 0.32)
	var dark := Color(0.10, 0.10, 0.11)

	var sh := PackedVector2Array([
		Vector2(cx - 52.0, photo.end.y),
		Vector2(cx - 38.0, cy + 26.0),
		Vector2(cx - 12.0, cy + 18.0),
		Vector2(cx + 12.0, cy + 18.0),
		Vector2(cx + 38.0, cy + 26.0),
		Vector2(cx + 52.0, photo.end.y),
	])
	draw_colored_polygon(sh, dark)
	draw_rect(Rect2(Vector2(cx - 10.0, cy + 8.0), Vector2(20.0, 18.0)), mid)

	if _style == 1:
		# Katia: long hair silhouette
		draw_rect(Rect2(Vector2(cx - 34.0, cy - 34.0), Vector2(68.0, 84.0)), dark)
		var face := PackedVector2Array([
			Vector2(cx - 20.0, cy - 28.0), Vector2(cx + 20.0, cy - 28.0),
			Vector2(cx + 22.0, cy - 2.0), Vector2(cx + 13.0, cy + 17.0),
			Vector2(cx, cy + 22.0), Vector2(cx - 13.0, cy + 17.0), Vector2(cx - 22.0, cy - 2.0),
		])
		draw_colored_polygon(face, light)
		var bangs := PackedVector2Array([
			Vector2(cx - 28.0, cy - 36.0), Vector2(cx + 26.0, cy - 36.0),
			Vector2(cx + 22.0, cy - 16.0), Vector2(cx + 2.0, cy - 24.0), Vector2(cx - 22.0, cy - 12.0),
		])
		draw_colored_polygon(bangs, dark)
	elif _style == 2:
		# Bruno (ref_06 middle portrait!): glasses + full beard!
		var face := PackedVector2Array([
			Vector2(cx - 23.0, cy - 30.0), Vector2(cx + 23.0, cy - 30.0),
			Vector2(cx + 25.0, cy - 2.0), Vector2(cx + 18.0, cy + 18.0),
			Vector2(cx, cy + 25.0), Vector2(cx - 18.0, cy + 18.0), Vector2(cx - 25.0, cy - 2.0),
		])
		draw_colored_polygon(face, light)
		var hair := PackedVector2Array([
			Vector2(cx - 25.0, cy - 14.0), Vector2(cx - 23.0, cy - 38.0),
			Vector2(cx + 22.0, cy - 38.0), Vector2(cx + 25.0, cy - 16.0),
			Vector2(cx + 16.0, cy - 24.0), Vector2(cx - 16.0, cy - 24.0),
		])
		draw_colored_polygon(hair, dark)
		# Full beard
		var beard := PackedVector2Array([
			Vector2(cx - 23.0, cy + 2.0), Vector2(cx - 12.0, cy + 10.0),
			Vector2(cx + 12.0, cy + 10.0), Vector2(cx + 23.0, cy + 2.0),
			Vector2(cx + 18.0, cy + 22.0), Vector2(cx, cy + 28.0), Vector2(cx - 18.0, cy + 22.0),
		])
		draw_colored_polygon(beard, dark)
		# Glasses frames
		draw_rect(Rect2(Vector2(cx - 19.0, cy - 11.0), Vector2(15.0, 9.0)), dark, false, 1.8)
		draw_rect(Rect2(Vector2(cx + 4.0, cy - 11.0), Vector2(15.0, 9.0)), dark, false, 1.8)
		draw_line(Vector2(cx - 4.0, cy - 7.0), Vector2(cx + 4.0, cy - 7.0), dark, 1.6)
	else:
		# Pavle: short buzz/angular jawline
		var face := PackedVector2Array([
			Vector2(cx - 22.0, cy - 30.0), Vector2(cx + 22.0, cy - 30.0),
			Vector2(cx + 24.0, cy - 4.0), Vector2(cx + 17.0, cy + 16.0),
			Vector2(cx, cy + 22.0), Vector2(cx - 17.0, cy + 16.0), Vector2(cx - 24.0, cy - 4.0),
		])
		draw_colored_polygon(face, light)
		var hair := PackedVector2Array([
			Vector2(cx - 24.0, cy - 16.0), Vector2(cx - 21.0, cy - 38.0),
			Vector2(cx + 19.0, cy - 38.0), Vector2(cx + 24.0, cy - 18.0),
			Vector2(cx + 16.0, cy - 25.0), Vector2(cx - 15.0, cy - 25.0),
		])
		draw_colored_polygon(hair, dark)

	# Eyes & brow
	draw_rect(Rect2(Vector2(cx - 13.0, cy - 8.0), Vector2(7.0, 3.0)), dark)
	draw_rect(Rect2(Vector2(cx + 6.0, cy - 8.0), Vector2(7.0, 3.0)), dark)
	draw_line(Vector2(cx, cy - 4.0), Vector2(cx - 1.5, cy + 5.0), mid, 1.6, true)

	# Subtle film grain scratches & fallen cross overlay if deceased
	for s in range(5):
		var sx: float = photo.position.x + 18.0 + float(s) * 26.0
		draw_line(Vector2(sx, photo.position.y + 4.0), Vector2(sx - 18.0, photo.end.y - 4.0), Color(0.05, 0.05, 0.06, 0.22), 1.0, true)
	if not _alive:
		draw_rect(photo, Color(0.04, 0.02, 0.02, 0.36), true)
		draw_line(photo.position + Vector2(8.0, 8.0), photo.end - Vector2(8.0, 8.0), Color(0.72, 0.20, 0.18, 0.72), 2.4, true)
