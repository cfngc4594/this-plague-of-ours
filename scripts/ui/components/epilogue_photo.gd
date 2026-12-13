@tool
extends Control

## One card per roster member. Keep the original drawn portrait as a fallback.
var _style := 0
var _alive := true
var _portrait_tex: Texture2D
var _exposure := 1.0


func _ready() -> void:
	if Engine.is_editor_hint():
		_portrait_tex = ModelLibrary.get_portrait_by_style(_style)


func configure(
	id: StringName, character_name: String, status: String, style: int, alive: bool, infected := false
) -> void:
	_alive = alive
	_style = style
	_portrait_tex = ModelLibrary.get_portrait_texture(id)
	if _portrait_tex == null:
		_portrait_tex = ModelLibrary.get_portrait_by_style(style)
	$CharacterName.text = character_name
	$Status.text = status
	if not alive:
		$Status.add_theme_color_override("font_color", Color(0.62, 0.18, 0.16))
	elif infected:
		$Status.add_theme_color_override("font_color", Color("994716"))
	queue_redraw()


func develop(progress: float) -> void:
	_exposure = progress
	modulate.a = lerpf(0.24, 1.0, smoothstep(0.0, 0.35, progress))
	$CharacterName.modulate.a = smoothstep(0.35, 0.82, progress)
	$Status.modulate.a = smoothstep(0.58, 1.0, progress)
	queue_redraw()


func _draw() -> void:
	var paper := ChalkIcons.paper_texture(size, ChalkIcons.Stock.HEADER, _style)
	draw_texture(paper, Vector2(4, 6), Color(0, 0, 0, 0.68))
	draw_texture(paper, Vector2.ZERO, Color("f4ebd9") if _alive else Color("c9c4ba"))
	var photo := Rect2(9, 9, size.x - 18, 121)
	draw_rect(photo, Color("171718"))
	if _portrait_tex != null:
		var tint := Color("faf4ea") if _alive else Color("aaa7a6")
		var tex_size := _portrait_tex.get_size()
		var height := tex_size.x * photo.size.y / photo.size.x
		draw_texture_rect_region(_portrait_tex, photo, Rect2(0, 0, tex_size.x, height), tint)
	else:
		_draw_silhouette(photo)
	# A warm, uneven veil gradually clears across the emulsion. Only the
	# exposed part of the print is affected, leaving the paper edges intact.
	if _exposure < 1.0:
		var corners := PackedVector2Array([photo.position, Vector2(photo.end.x, photo.position.y),
			photo.end, Vector2(photo.position.x, photo.end.y)])
		var fog := Color("d6ccba")
		var light := Color(fog, 1.0 - smoothstep(0.0, 0.67, _exposure))
		var shade := Color(fog, 1.0 - smoothstep(0.22, 1.0, _exposure))
		draw_polygon(corners, PackedColorArray([light, light, shade, light]))
	var emulsion := ChalkIcons.paper_texture(photo.size, ChalkIcons.Stock.PRINT, _style)
	draw_texture(emulsion, photo.position)
	var tape := ChalkIcons.paper_texture(Vector2(94, 26), ChalkIcons.Stock.HEADER, 3)
	draw_texture_rect(tape, Rect2(46, -7, 66, 18), false, Color("d3bf95c7"))
	if not _alive:
		# A mourning ribbon sits across the paper corner, clear of the face.
		var ribbon := PackedVector2Array([Vector2(0, 25), Vector2(25, 0), Vector2(40, 0), Vector2(0, 40)])
		draw_colored_polygon(ribbon, Color("171517"))
		draw_line(Vector2(0, 37), Vector2(37, 0), Color("494444"), 1.0, true)


func _draw_silhouette(photo: Rect2) -> void:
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
