@tool
class_name ChalkIcons
extends RefCounted

## Shared paper stock, ink, pictograms and Chinese UI type styles.

# Charcoal surfaces use light inks. Reserve dark ink for light paper.
const PAPER := Color("f4edde")
const TEXT := Color("dfd9ce")
const MUTED := Color("c9c2b5")
const INK := Color("231f1b")
const ACCENT := Color("f1ac67")
const GOOD := Color("a8cca3")
const DANGER := Color("ff907e")
const COLD := Color("a8d4ec")

const BUNDLED_FONT_PATH: String = "res://assets/fonts/NotoSansSC-Regular-Subset.otf"

const SC_FONT_FAMILIES: Array[String] = [
	"PingFang SC",
	"Hiragino Sans GB",
	"Heiti SC",
	"STHeiti",
	"Microsoft YaHei",
	"Noto Sans CJK SC",
	"Source Han Sans SC",
	"Songti SC",
	"Arial Unicode MS",
	"Helvetica Neue",
	"Arial",
	"sans-serif",
]

## Probe Simplified Chinese glyphs (庇/杂/远/稳/撬/棍/寒/停/炉) known to be missing in non-SC or partial TTC faces
const _SC_PROBE_CHARS: Array[int] = [0x5E87, 0x6742, 0x8FDC, 0x7A33, 0x64AC, 0x68CD, 0x5BD2, 0x505C, 0x7089]

static var _cached_bundled_font: FontFile = null
static var _cached_ui_font: Font = null
static var _ui_theme: Theme = preload("res://scenes/ui/chalk_theme.tres")
static var _frame: StyleBoxTexture
static var _styles_ready := false


## Returns the bundled open-source Simplified Chinese FontFile (Noto Sans SC subset, SIL OFL 1.1).
static func get_bundled_font() -> FontFile:
	if _cached_bundled_font != null:
		return _cached_bundled_font
	if ResourceLoader.exists(BUNDLED_FONT_PATH):
		var res: Resource = ResourceLoader.load(BUNDLED_FONT_PATH)
		if res is FontFile:
			_cached_bundled_font = res as FontFile
			return _cached_bundled_font
	return null


## Builds and caches a unified Simplified-Chinese-first Font prioritizing the bundled FontFile
## (ensuring identical crisp rendering on Desktop & Web sandboxes with zero missing-glyph tofu boxes)
## while retaining SystemFont as a tail fallback.
static func get_ui_font() -> Font:
	if _cached_ui_font != null:
		return _cached_ui_font

	var ordered: Array[Font] = []

	# 1. Primary: bundled OFL 1.1 Simplified Chinese FontFile (identical on Desktop & Web!)
	var bundled: FontFile = get_bundled_font()
	if bundled != null:
		var primary_var := FontVariation.new()
		primary_var.base_font = bundled
		ordered.append(primary_var)

	# 2. Desktop tail fallbacks (skipped gracefully on Web sandbox where system fonts are unavailable)
	if not OS.has_feature("web"):
		var complete_sc: Array[Font] = []
		var partial_or_latin: Array[Font] = []

		for fam in SC_FONT_FAMILIES:
			var path: String = OS.get_system_font_path(fam)
			if path.is_empty():
				continue
			var sf := SystemFont.new()
			sf.font_names = PackedStringArray([fam])
			sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
			sf.multichannel_signed_distance_field = false
			var covers_all_sc: bool = true
			for cp in _SC_PROBE_CHARS:
				if not sf.has_char(cp):
					covers_all_sc = false
					break
			if covers_all_sc:
				complete_sc.append(sf)
			else:
				partial_or_latin.append(sf)

		ordered.append_array(complete_sc)
		ordered.append_array(partial_or_latin)

	# Tail cross-platform fallback carrying the full family chain
	var tail_fallback := SystemFont.new()
	tail_fallback.font_names = PackedStringArray(SC_FONT_FAMILIES)
	tail_fallback.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	tail_fallback.multichannel_signed_distance_field = false
	ordered.append(tail_fallback)

	var primary: Font = ordered[0]
	var fallbacks: Array[Font] = []
	for i in range(1, ordered.size()):
		fallbacks.append(ordered[i])
	primary.fallbacks = fallbacks

	_cached_ui_font = primary
	return _cached_ui_font


static func play_ui_click() -> void:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var am: Node = (loop as SceneTree).root.get_node_or_null("AudioManager")
		if am != null and am.has_method("play_sfx"):
			am.play_sfx(&"ui_click", -4.0, 0.04, 0.04)


static func get_ui_theme() -> Theme:
	# The editor uses the bundled font. Add platform fallbacks only in game.
	if not Engine.is_editor_hint() and not _styles_ready:
		_ui_theme.default_font = get_ui_font()
		for style in [&"Headline", &"Numerals"]:
			var font := _ui_theme.get_font(&"font", style) as FontVariation
			font.base_font = _ui_theme.default_font
		_button_stock(&"PaperButton", Color("e5dfcf"), PAPER, Color("d7c4ae"))
		_button_stock(&"AccentButton", ACCENT, Color("ffc486"), Color("e59855"))
		_button_stock(&"UtilityButton", Color("302e2a"), Color("49382a"), Color("191715"))
		_button_stock(&"DarkButton", Color("161617"), Color("48382b"), ACCENT, Vector2(8, 4))
		var stamp := _paper_style(Color("252324"), Vector2(3, 0), Stock.INK)
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			_ui_theme.set_stylebox(state, &"CurrentSpeed", stamp)
		_ui_theme.set_stylebox(&"panel", &"TooltipPanel", _paper_style(Color("242220"), Vector2(13, 6)))
		_ui_theme.set_stylebox(&"normal", &"MarginNote", _paper_style(Color("242325ec"), Vector2(16, 4), Stock.INK))
		for type in [&"VScrollBar", &"HScrollBar"]:
			_ui_theme.set_stylebox(&"grabber", type, _paper_style(Color("a79c8a"), Vector2(5, 5)))
			_ui_theme.set_stylebox(&"grabber_highlight", type, _paper_style(PAPER, Vector2(5, 5)))
			_ui_theme.set_stylebox(&"grabber_pressed", type, _paper_style(ACCENT, Vector2(5, 5)))
		_styles_ready = true
	return _ui_theme


static func _button_stock(style: StringName, idle: Color, hover: Color, pressed: Color, padding := Vector2(15, 6)) -> void:
	var down := _paper_style(pressed, padding)
	_ui_theme.set_stylebox(&"normal", style, _paper_style(idle, padding))
	_ui_theme.set_stylebox(&"hover", style, _paper_style(hover, padding))
	_ui_theme.set_stylebox(&"pressed", style, down)
	_ui_theme.set_stylebox(&"hover_pressed", style, down)
	_ui_theme.set_stylebox(&"disabled", style, _paper_style(Color("393735"), padding))


static func _paper_style(tint: Color, padding: Vector2, stock := Stock.HEADER) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = paper_texture(Vector2(156, 42), stock)
	box.modulate_color = tint
	box.set_texture_margin_all(5.0)
	box.set_content_margin(SIDE_LEFT, padding.x)
	box.set_content_margin(SIDE_RIGHT, padding.x)
	box.set_content_margin(SIDE_TOP, padding.y)
	box.set_content_margin(SIDE_BOTTOM, padding.y)
	return box


# Fixed-size HUD stocks. Bake fibres, torn edges and dust once, so ticking the
# clock or hovering a ribbon only resubmits a tinted quad.
enum Stock { HEADER, INK, BORDER, PRINT }
const _PAPER_GRAIN: Texture2D = preload("res://assets/textures/paper_grain.png")
static var _paper_cache: Dictionary[Vector3i, ImageTexture] = {}


static func paper_texture(extent: Vector2, stock: Stock, variant: int = 0) -> Texture2D:
	var w := int(extent.x)
	var h := int(extent.y)
	var key := Vector3i(w, h, int(stock) + variant * 4)
	if _paper_cache.has(key):
		return _paper_cache[key]
	var grain := _PAPER_GRAIN.get_image()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 74291 + key.z * 179 + w
	var shift := Vector2i(rng.randi_range(0, 255), rng.randi_range(0, 255))
	var ink := stock == Stock.INK
	var photo := stock == Stock.PRINT
	for y in range(h):
		var vy := mini(y, h - 1 - y)
		var row := (y + shift.y) % grain.get_height()
		var tear := 0.0
		if ink or stock == Stock.HEADER:
			# A frayed brush tip with longer individual bristles.
			tear = rng.randf_range(0.0, 5.0) + 2.0 * sin(0.6 * y)
		for x in range(w):
			var dx := mini(x, w - 1 - x)
			if stock == Stock.BORDER and mini(dx, vy) > 7:
				continue
			var column := (x + shift.x) % grain.get_width()
			var fibre := grain.get_pixel(column, row).r - 0.76
			var grit := rng.randf() - 0.5
			var edge := minf(float(dx), float(vy))
			if photo:
				# A faint silver bloom on the name panel and an abraded emulsion rim.
				var fog := 0.03 + 0.052 * smoothstep(0.0, 115.0, x)
				fog *= 1.0 - smoothstep(116.0, 171.0, x)
				var scuff := (1.0 - smoothstep(0.0, 4.5, edge)) * maxf(0.0, grit + fibre)
				var dust := 0.38 if grit > 0.498 else 0.0
				var alpha := clampf(fog + fibre * 0.22 + grit * 0.039 + scuff + dust, 0.0, 0.65)
				img.set_pixel(x, y, Color(0.89, 0.86, 0.81, alpha))
				continue
			edge = minf(edge, w - 1 - x - tear)
			var rip := fibre * 6.0 + grit * (2.6 if ink else 1.7)
			var coverage := smoothstep(-0.65, 0.9, edge + rip - 0.4)
			var wear := 1.0 - smoothstep(0.0, 5.0, edge + rip)
			var stain := maxf(0.0, -fibre * 2.3 + grit * 0.45)
			var value := 0.97 + 0.41 * fibre + 0.046 * grit - wear * (0.11 + stain)
			if ink:
				value = 0.60 + fibre + grit * 0.08 + wear * stain
				coverage *= 1.0 - wear * stain * 0.67
			img.set_pixel(x, y, Color(value, value, value, coverage))
	# Broken streaks from handling. Keep the long scratches away from faces.
	for i in range(10 if photo else 27):
		var x0 := rng.randi_range(0, w - 1)
		var y0 := rng.randi_range(0, 4)
		if i % 2 == 0:
			y0 = h - 1 - y0
		if photo:
			x0 = rng.randi_range(1, w - 8) if i < 4 else rng.randi_range(0, 117)
			y0 = rng.randi_range(0, h - 1)
		var slope := rng.randf_range(-0.1, 0.1)
		for j in range(rng.randi_range(4, 42)):
			var px := x0 + (roundi(j * slope) if photo else j)
			var py := y0 + (j if photo else roundi(j * slope))
			if px < 0 or px >= w or py < 0 or py >= h or rng.randf() < 0.35:
				continue
			var c := img.get_pixel(px, py)
			if photo:
				c = Color(0.93, 0.91, 0.85, rng.randf_range(0.04, 0.21))
			elif ink:
				c.a *= rng.randf_range(0.30, 0.80)
			else:
				c = c.darkened(rng.randf_range(0.06, 0.36))
			img.set_pixel(px, py, c)
	_paper_cache[key] = ImageTexture.create_from_image(img)
	return _paper_cache[key]


static func draw_ink_strip(ci: CanvasItem, extent: Vector2, tint: Color) -> void:
	var tex := paper_texture(extent, Stock.INK)
	ci.draw_texture(tex, Vector2(0.5, 2.5), Color(0.02, 0.018, 0.015, 0.4))
	ci.draw_texture(tex, Vector2.ZERO, Color(tint.r * 1.52, tint.g * 1.52, tint.b * 1.52, tint.a))


## Reuse a nine-slice torn edge. Resizing a dialog only changes draw geometry.
static func draw_chalk_card(ci: CanvasItem, rect: Rect2, border_w: float = 6.0) -> void:
	if minf(rect.size.x, rect.size.y) < 32.0:
		return
	if _frame == null:
		_frame = StyleBoxTexture.new()
		_frame.texture = paper_texture(Vector2(148, 106), Stock.BORDER, 2)
		_frame.set_texture_margin_all(10.0)
		_frame.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		_frame.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		_frame.draw_center = false
		_frame.modulate_color = Color("d3cbbb")
	ci.draw_rect(Rect2(rect.position + Vector2(4.0, 6.0), rect.size), Color(0, 0, 0, 0.53))
	ci.draw_style_box(_frame, rect)
	var inner := rect.grow(-minf(border_w, 7.0))
	ci.draw_rect(inner, Color("131416"))
	ci.draw_texture_rect(_PAPER_GRAIN, inner, true, Color(0.34, 0.32, 0.28, 0.17))
	var top := Vector2(inner.size.x, 0.0)
	var side := Vector2(0.0, inner.size.y)
	var highlight := Color(0.84, 0.78, 0.68, 0.052)
	var fade := Color(0.0, 0.0, 0.0, 0.22)
	ci.draw_polygon(PackedVector2Array([inner.position, inner.position + top, inner.end, inner.position + side]),
		PackedColorArray([highlight, Color.TRANSPARENT, fade, Color(0, 0, 0, 0.11)]))
	# Printed registration marks and a short binding stitch along the spine.
	var x := inner.position.x + 4.0
	var y := inner.position.y + 12.0
	ci.draw_line(Vector2(x, y), Vector2(x, y + 25.0), Color("c47a43"), 2.6)
	for i in range(3):
		var start := Vector2(inner.end.x - 26.0 + i * 5.0, inner.end.y - 6.0)
		ci.draw_line(start, start + Vector2(2.0, -4.0), Color(0.94, 0.87, 0.72, 0.42), 1.2, true)


## Crop marks around a tile or its pictogram.
static func draw_corner_brackets(ci: CanvasItem, rect: Rect2, color: Color, arm: float = 9.0, width: float = 1.8) -> void:
	var p0: Vector2 = rect.position
	var p1: Vector2 = rect.end
	# Top-left
	ci.draw_line(p0, p0 + Vector2(arm, 0.0), color, width, true)
	ci.draw_line(p0, p0 + Vector2(0.0, arm), color, width, true)
	# Top-right
	ci.draw_line(Vector2(p1.x, p0.y), Vector2(p1.x - arm, p0.y), color, width, true)
	ci.draw_line(Vector2(p1.x, p0.y), Vector2(p1.x, p0.y + arm), color, width, true)
	# Bottom-left
	ci.draw_line(Vector2(p0.x, p1.y), Vector2(p0.x + arm, p1.y), color, width, true)
	ci.draw_line(Vector2(p0.x, p1.y), Vector2(p0.x, p1.y - arm), color, width, true)
	# Bottom-right
	ci.draw_line(p1, p1 + Vector2(-arm, 0.0), color, width, true)
	ci.draw_line(p1, p1 + Vector2(0.0, -arm), color, width, true)


## Share the same paper stock on authored and runtime buttons.
static func make_paper_button(text: String, accent_text: bool = false, min_size := Vector2(124.0, 38.0)) -> Button:
	return _button(text, &"AccentButton" if accent_text else &"PaperButton", min_size)


static func make_dark_button(text: String, min_size := Vector2(78.0, 28.0)) -> Button:
	return _button(text, &"DarkButton", min_size)


## A margin mark indicates what the message means, without framing it as an action.
static func make_note(text: String, mark: Color, role: StringName = &"Body") -> Label:
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color(mark, 0.045)
	strip.border_width_left = 3
	strip.border_color = mark
	strip.set_content_margin_all(6)
	strip.content_margin_left = 14
	var note := Label.new()
	note.theme_type_variation = role
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.add_theme_stylebox_override("normal", strip)
	note.text = text
	return note


static func _button(text: String, variation: StringName, min_size: Vector2) -> Button:
	var button := preload("res://scripts/ui/components/chalk_button.gd").new()
	button.theme_type_variation = variation
	button.text = text
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


## Draws any item, station, or world icon cleanly scaled by `radius`.
static func draw_icon(ci: CanvasItem, icon_id: StringName, c: Vector2, r: float, col: Color) -> void:
	var s: float = r / 12.0 # Normalized around radius=12 baseline
	var dark := Color(0.07, 0.075, 0.085, 0.92)
	match icon_id:
		&"seed", &"book", &"reading", &"planter", &"crock", &"bus", &"letter":
			preload("res://scripts/ui/county_icons.gd").new(ci, c, s, col).draw(icon_id)
		&"sewing", &"salvage", &"cloth", &"scrap", &"wire", &"curtain", &"quilt", &"satchel", &"lamp":
			preload("res://scripts/ui/county_icons.gd").new(ci, c, s, col).draw(icon_id)
		&"flour", &"millet", &"tea", &"kraut", &"tin", &"porridge", &"bread", &"hot_tea", &"dumplings", &"noodles", &"stew":
			preload("res://scripts/ui/county_icons.gd").new(ci, c, s, col).draw(icon_id)
		&"wood":
			# Stacked wooden boards (diagonal planks)
			var p1 := PackedVector2Array([
				c + Vector2(-9.5, 2.5) * s, c + Vector2(6.5, -7.5) * s,
				c + Vector2(9.5, -3.5) * s, c + Vector2(-6.5, 6.5) * s,
			])
			ci.draw_colored_polygon(p1, col)
			var p2 := PackedVector2Array([
				c + Vector2(-9.0, 6.0) * s, c + Vector2(7.0, -1.5) * s,
				c + Vector2(9.2, 2.8) * s, c + Vector2(-6.8, 10.0) * s,
			])
			ci.draw_colored_polygon(p2, col * Color(0.84, 0.84, 0.84, 1.0))
			ci.draw_line(c + Vector2(-6.0, 2.5) * s, c + Vector2(6.0, -4.5) * s, dark, 1.2 * s, true)

		&"parts":
			# Gear wheel + small cog
			ci.draw_arc(c + Vector2(-1.5, 1.0) * s, 5.2 * s, 0.0, TAU, 20, col, 2.6 * s, true)
			for i in range(6):
				var ang: float = float(i) * TAU / 6.0
				var dir := Vector2(cos(ang), sin(ang))
				ci.draw_line(c + Vector2(-1.5, 1.0) * s + dir * 5.0 * s, c + Vector2(-1.5, 1.0) * s + dir * 8.0 * s, col, 2.4 * s, true)
			ci.draw_circle(c + Vector2(-1.5, 1.0) * s, 2.4 * s, dark)
			ci.draw_arc(c + Vector2(6.2, -5.8) * s, 2.6 * s, 0.0, TAU, 14, col, 1.8 * s, true)

		&"fuel":
			# Crossed firewood logs + flame tongue (ref_03 bottom row motif!)
			ci.draw_line(c + Vector2(-8.0, 7.5) * s, c + Vector2(8.0, -2.0) * s, col, 2.8 * s, true)
			ci.draw_line(c + Vector2(-8.0, -2.0) * s, c + Vector2(8.0, 7.5) * s, col, 2.8 * s, true)
			var flame := PackedVector2Array([
				c + Vector2(0.0, -9.8) * s, c + Vector2(3.6, -2.5) * s,
				c + Vector2(0.0, 1.5) * s, c + Vector2(-3.6, -2.5) * s,
			])
			ci.draw_colored_polygon(flame, col)

		&"raw_food":
			# Raw steak/meat cut with bone circle
			var meat := PackedVector2Array([
				c + Vector2(-8.5, 3.0) * s, c + Vector2(-6.5, -5.5) * s,
				c + Vector2(2.5, -7.8) * s, c + Vector2(9.2, -2.0) * s,
				c + Vector2(7.5, 6.2) * s, c + Vector2(-2.0, 7.8) * s,
			])
			ci.draw_colored_polygon(meat, col)
			ci.draw_circle(c + Vector2(-2.2, -0.5) * s, 2.6 * s, dark)
			ci.draw_circle(c + Vector2(-2.2, -0.5) * s, 1.2 * s, col)

		&"vegetables":
			# Root vegetable / carrot with leafy crown
			var root := PackedVector2Array([
				c + Vector2(-5.5, 8.5) * s, c + Vector2(-1.5, -3.5) * s,
				c + Vector2(4.5, -5.5) * s, c + Vector2(6.5, 0.5) * s,
			])
			ci.draw_colored_polygon(root, col)
			ci.draw_line(c + Vector2(3.0, -4.0) * s, c + Vector2(7.5, -9.5) * s, col, 1.8 * s, true)
			ci.draw_line(c + Vector2(3.0, -4.0) * s, c + Vector2(1.5, -10.2) * s, col, 1.8 * s, true)
			ci.draw_line(c + Vector2(3.0, -4.0) * s, c + Vector2(9.5, -5.5) * s, col, 1.8 * s, true)

		&"water":
			# Clean teardrop silhouette
			var drop := PackedVector2Array([
				c + Vector2(0.0, -9.5) * s,
				c + Vector2(6.0, 0.5) * s,
				c + Vector2(5.2, 6.2) * s,
				c + Vector2(0.0, 9.0) * s,
				c + Vector2(-5.2, 6.2) * s,
				c + Vector2(-6.0, 0.5) * s,
			])
			ci.draw_colored_polygon(drop, col)
			ci.draw_line(c + Vector2(-2.2, 2.0) * s, c + Vector2(-1.4, 5.2) * s, dark, 1.5 * s, true)

		&"cooked_food":
			# Hot steaming bowl
			var bowl := PackedVector2Array([
				c + Vector2(-9.0, 0.0) * s, c + Vector2(9.0, 0.0) * s,
				c + Vector2(6.5, 7.2) * s, c + Vector2(-6.5, 7.2) * s,
			])
			ci.draw_colored_polygon(bowl, col)
			ci.draw_rect(Rect2(c + Vector2(-4.5, 7.2) * s, Vector2(9.0, 1.8) * s), col, true)
			# Three steam curls
			for sx in [-4.2, 0.0, 4.2]:
				ci.draw_line(c + Vector2(sx, -2.5) * s, c + Vector2(sx - 1.2, -6.2) * s, col, 1.6 * s, true)
				ci.draw_line(c + Vector2(sx - 1.2, -6.2) * s, c + Vector2(sx + 0.8, -9.2) * s, col, 1.6 * s, true)

		&"blocker":
			# Stoppered vial with a stark slash across the label.
			ci.draw_rect(Rect2(c + Vector2(-4, -11) * s, Vector2(8, 3) * s), col)
			ci.draw_rect(Rect2(c + Vector2(-2.5, -7) * s, Vector2(5, 4) * s), col)
			ci.draw_rect(Rect2(c + Vector2(-6, -4) * s, Vector2(12, 14) * s), col)
			ci.draw_circle(c + Vector2(0, 3) * s, 4.3 * s, dark)
			ci.draw_line(c + Vector2(-3, 6) * s, c + Vector2(3, 0) * s, col, 1.6 * s, true)

		&"bandage":
			# Bandage roll + medical cross
			ci.draw_rect(Rect2(c + Vector2(-8.2, -5.6) * s, Vector2(16.4, 11.2) * s), col, true)
			ci.draw_rect(Rect2(c + Vector2(-1.6, -4.0) * s, Vector2(3.2, 8.0) * s), dark, true)
			ci.draw_rect(Rect2(c + Vector2(-4.0, -1.6) * s, Vector2(8.0, 3.2) * s), dark, true)

		&"meds":
			# Angled two-tone capsule pill + round tablet
			ci.draw_line(c + Vector2(-6.5, 4.5) * s, c + Vector2(3.5, -5.5) * s, col, 6.2 * s, true)
			ci.draw_circle(c + Vector2(-6.5, 4.5) * s, 3.1 * s, col)
			ci.draw_circle(c + Vector2(3.5, -5.5) * s, 3.1 * s, col)
			ci.draw_line(c + Vector2(-3.8, -1.8) * s, c + Vector2(0.8, 2.8) * s, dark, 1.8 * s, true)
			ci.draw_circle(c + Vector2(6.4, 5.6) * s, 3.0 * s, col)
			ci.draw_line(c + Vector2(4.2, 5.6) * s, c + Vector2(8.6, 5.6) * s, dark, 1.2 * s, true)

		&"shovel":
			# Diagonal shovel handle + triangular digging spade
			ci.draw_line(c + Vector2(-7.8, -7.8) * s, c + Vector2(2.6, 2.6) * s, col, 2.4 * s, true)
			ci.draw_line(c + Vector2(-9.4, -5.6) * s, c + Vector2(-5.6, -9.4) * s, col, 2.4 * s, true)
			var blade := PackedVector2Array([
				c + Vector2(1.0, 4.4) * s, c + Vector2(4.4, 1.0) * s,
				c + Vector2(9.4, 6.0) * s, c + Vector2(9.4, 9.4) * s,
				c + Vector2(6.0, 9.4) * s,
			])
			ci.draw_colored_polygon(blade, col)

		&"bed":
			# An oblique view of a patched blanket and a pillow, with the
			# front corners of the frame visible below the mattress.
			var board := PackedVector2Array([
				c + Vector2(-10.0, -4.5) * s, c + Vector2(-4.0, -7.6) * s,
				c + Vector2(-4.0, -2.0) * s, c + Vector2(-10.0, 1.2) * s])
			ci.draw_colored_polygon(board, col)
			for x in [-9.0, 4.0, 10.0]:
				var y := 4.0 if x < 0.0 else (8.0 if x == 4.0 else 5.0)
				ci.draw_line(c + Vector2(x, y - 4.5) * s, c + Vector2(x, y) * s, col, 1.8 * s, true)
			var duvet := PackedVector2Array([
				c + Vector2(-9.5, -1.0) * s, c + Vector2(-3.0, -4.8) * s,
				c + Vector2(10.0, -1.2) * s, c + Vector2(10.0, 2.1) * s,
				c + Vector2(4.0, 5.0) * s, c + Vector2(-9.5, 1.4) * s])
			ci.draw_colored_polygon(duvet, col)
			ci.draw_line(c + Vector2(-9.0, -1.2) * s, c + Vector2(-3.2, -4.4) * s, dark, 0.8 * s, true)
			ci.draw_line(c + Vector2(-5.2, 0.3) * s, c + Vector2(0.3, -3.0) * s, dark, 1.15 * s, true)
			ci.draw_line(c + Vector2(4.0, 2.0) * s, c + Vector2(10.0, -0.8) * s, dark, 0.75 * s, true)
			if r >= 16.0:
				for i in 3:
					var pos := c + Vector2(-1.8 + 2.5 * i, 0.4 + 0.65 * i) * s
					ci.draw_line(pos, pos + Vector2(4.0, -2.7) * s, Color(dark, 0.55), 0.45 * s, true)

		&"stove":
			# Two-handled saucepan on a grate.
			ci.draw_line(c + Vector2(-10, -3) * s, c + Vector2(10, -3) * s, col, 1.7 * s, true)
			ci.draw_rect(Rect2(c + Vector2(-6.4, -3.0) * s, Vector2(12.8, 6.8) * s), col)
			ci.draw_line(c + Vector2(-6, -5.2) * s, c + Vector2(6, -5.2) * s, col, 1.2 * s, true)
			ci.draw_arc(c + Vector2(0, -5.4) * s, 1.9 * s, PI, TAU, 10, col, 1.3 * s, true)
			ci.draw_line(c + Vector2(-8, 5.5) * s, c + Vector2(8, 5.5) * s, col, 1.5 * s, true)
			for sign_x in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(sign_x * 6, 5.5) * s, c + Vector2(sign_x * 7, 9.2) * s, col, 1.65 * s, true)
				ci.draw_line(c + Vector2(sign_x * 2.2, 8.8) * s, c + Vector2(sign_x * 1.5, 6.4) * s, col, 1.3 * s, true)
			ci.draw_line(c + Vector2(-4.0, -1.4) * s, c + Vector2(-4.0, 1.8) * s, dark, 0.9 * s, true)

		&"workshop":
			# Workshop hammer + wrench crossed icon
			ci.draw_line(c + Vector2(-7.5, 7.5) * s, c + Vector2(5.5, -5.5) * s, col, 2.5 * s, true)
			ci.draw_rect(Rect2(c + Vector2(2.2, -9.2) * s, Vector2(7.2, 3.6) * s), col, true)
			ci.draw_line(c + Vector2(-7.5, -5.5) * s, c + Vector2(6.5, 7.2) * s, col, 2.2 * s, true)
			ci.draw_arc(c + Vector2(-7.2, -6.2) * s, 3.2 * s, 0.6, TAU - 0.6, 14, col, 2.0 * s, true)

		&"box":
			# Open storage box for OUR THINGS (ref_01)
			var box_body := PackedVector2Array([
				c + Vector2(-7.2, -1.5) * s, c + Vector2(7.2, -1.5) * s,
				c + Vector2(6.2, 7.5) * s, c + Vector2(-6.2, 7.5) * s,
			])
			ci.draw_colored_polygon(box_body, col)
			ci.draw_line(c + Vector2(-7.2, -1.5) * s, c + Vector2(-9.5, -6.5) * s, col, 2.2 * s, true)
			ci.draw_line(c + Vector2(7.2, -1.5) * s, c + Vector2(9.5, -6.5) * s, col, 2.2 * s, true)
			ci.draw_line(c + Vector2(-7.2, -1.5) * s, c + Vector2(0.0, 2.2) * s, dark, 1.5 * s, true)
			ci.draw_line(c + Vector2(7.2, -1.5) * s, c + Vector2(0.0, 2.2) * s, dark, 1.5 * s, true)

		&"end_day":
			# Skip-to-end play + vertical bar icon (ref_01 END DAY)
			var tri := PackedVector2Array([
				c + Vector2(-6.5, -6.5) * s, c + Vector2(2.5, 0.0) * s, c + Vector2(-6.5, 6.5) * s,
			])
			ci.draw_colored_polygon(tri, col)
			ci.draw_rect(Rect2(c + Vector2(4.2, -6.5) * s, Vector2(2.8, 13.0) * s), col, true)

		&"rubble":
			var pts := PackedVector2Array([
				c + Vector2(-11.0, 7.0) * s, c + Vector2(-7.5, -0.5) * s,
				c + Vector2(-3.0, -3.5) * s, c + Vector2(1.0, -6.5) * s,
				c + Vector2(5.5, -2.0) * s, c + Vector2(8.5, 1.5) * s,
				c + Vector2(11.0, 7.0) * s,
			])
			ci.draw_colored_polygon(pts, col)
			ci.draw_line(c + Vector2(-4.0, 6.0) * s, c + Vector2(-1.0, 0.5) * s, dark, 1.5 * s, true)
			ci.draw_line(c + Vector2(2.0, 6.0) * s, c + Vector2(4.5, 1.0) * s, dark, 1.4 * s, true)
			ci.draw_rect(Rect2(c + Vector2(-6.5, -8.5) * s, Vector2(2.6, 2.2) * s), col)
			ci.draw_rect(Rect2(c + Vector2(4.5, -7.8) * s, Vector2(2.4, 2.0) * s), col)

		&"cabinet", &"cabinet_loot", &"cabinet_searched":
			var palm := PackedVector2Array([
				c + Vector2(-4.8, 9.5) * s, c + Vector2(-6.2, 2.0) * s,
				c + Vector2(-5.2, -2.0) * s, c + Vector2(5.2, -2.0) * s,
				c + Vector2(6.0, 3.0) * s, c + Vector2(4.2, 9.5) * s,
			])
			ci.draw_colored_polygon(palm, col)
			var fingers: Array[Array] = [
				[Vector2(-4.5, -1.5), Vector2(-5.4, -8.6), 2.3],
				[Vector2(-1.6, -2.0), Vector2(-1.8, -10.5), 2.4],
				[Vector2(1.5, -2.0), Vector2(1.9, -10.0), 2.4],
				[Vector2(4.4, -1.2), Vector2(5.4, -7.8), 2.2],
				[Vector2(-5.2, 4.5), Vector2(-9.6, 0.4), 2.4],
			]
			for f in fingers:
				ci.draw_line(c + f[0] * s, c + f[1] * s, col, f[2] * s, true)
				ci.draw_circle(c + f[1] * s, f[2] * 0.48 * s, col)
			if icon_id == &"cabinet_searched":
				ci.draw_line(c + Vector2(-10.0, 9.0) * s, c + Vector2(10.0, -9.0) * s, dark, 3.0 * s, true)
				ci.draw_line(c + Vector2(-10.0, 9.0) * s, c + Vector2(10.0, -9.0) * s, Color(0.75, 0.75, 0.75, 0.8), 1.4 * s, true)
			elif icon_id == &"cabinet_loot":
				# Subtle warm orange indicator dot showing uncollected loot remains inside
				ci.draw_circle(c + Vector2(8.5, -8.2) * s, 3.0 * s, ShelterConstants.COLOR_ACCENT_ORANGE)

		&"door_closed", &"door_open":
			var frame := Rect2(c + Vector2(-6.8, -9.8) * s, Vector2(13.6, 19.6) * s)
			ci.draw_rect(frame, col, false, 1.7 * s)
			if icon_id == &"door_open":
				var leaf := PackedVector2Array([
					c + Vector2(-6.2, -9.2) * s, c + Vector2(2.2, -6.4) * s,
					c + Vector2(2.2, 6.8) * s, c + Vector2(-6.2, 9.2) * s,
				])
				ci.draw_colored_polygon(leaf, col)
				ci.draw_circle(c + Vector2(0.4, 0.6) * s, 1.3 * s, dark)
			else:
				var leaf_rect := Rect2(c + Vector2(-4.8, -7.8) * s, Vector2(9.6, 15.6) * s)
				ci.draw_rect(leaf_rect, col, true)
				ci.draw_circle(c + Vector2(2.6, 0.8) * s, 1.4 * s, dark)

		&"lockpick":
			# Fine angled lockpick + tension wrench silhouette
			ci.draw_line(c + Vector2(-8.0, 8.2) * s, c + Vector2(5.2, -5.0) * s, col, 2.2 * s, true)
			ci.draw_line(c + Vector2(5.2, -5.0) * s, c + Vector2(8.8, -3.5) * s, col, 2.0 * s, true)
			ci.draw_line(c + Vector2(8.8, -3.5) * s, c + Vector2(6.5, -8.5) * s, col, 1.8 * s, true)
			ci.draw_line(c + Vector2(-3.0, 8.5) * s, c + Vector2(-3.0, -3.5) * s, col * Color(0.86, 0.86, 0.86, 1.0), 1.8 * s, true)
			ci.draw_line(c + Vector2(-3.0, -3.5) * s, c + Vector2(-8.2, -3.5) * s, col * Color(0.86, 0.86, 0.86, 1.0), 1.8 * s, true)

		&"crowbar":
			# Iconic curved heavy prybar with hooked claw & flat chisel tip
			ci.draw_line(c + Vector2(-7.8, 7.6) * s, c + Vector2(4.2, -4.4) * s, col, 3.0 * s, true)
			ci.draw_arc(c + Vector2(6.0, -2.4) * s, 3.6 * s, -PI * 0.9, 0.4, 14, col, 2.6 * s, true)
			ci.draw_line(c + Vector2(-7.8, 7.6) * s, c + Vector2(-10.0, 5.2) * s, col, 2.6 * s, true)

		&"lock", &"locked_door", &"locked_cabinet":
			# Classic chalk padlock with keyhole
			ci.draw_arc(c + Vector2(0.0, -3.5) * s, 4.4 * s, PI, TAU, 16, col, 2.2 * s, true)
			ci.draw_line(c + Vector2(-4.4, -3.5) * s, c + Vector2(-4.4, 0.2) * s, col, 2.2 * s, true)
			ci.draw_line(c + Vector2(4.4, -3.5) * s, c + Vector2(4.4, 0.2) * s, col, 2.2 * s, true)
			ci.draw_rect(Rect2(c + Vector2(-6.6, -0.2) * s, Vector2(13.2, 9.6) * s), col, true)
			ci.draw_circle(c + Vector2(0.0, 3.4) * s, 1.6 * s, dark)
			ci.draw_line(c + Vector2(0.0, 4.2) * s, c + Vector2(0.0, 7.2) * s, dark, 1.6 * s, true)

		&"peek":
			# Stylized watchful eye silhouette for door peeking
			var upper := PackedVector2Array([
				c + Vector2(-9.5, 0.0) * s, c + Vector2(-4.5, -5.2) * s,
				c + Vector2(0.0, -6.4) * s, c + Vector2(4.5, -5.2) * s,
				c + Vector2(9.5, 0.0) * s,
			])
			var lower := PackedVector2Array([
				c + Vector2(-9.5, 0.0) * s, c + Vector2(-4.5, 5.2) * s,
				c + Vector2(0.0, 6.4) * s, c + Vector2(4.5, 5.2) * s,
				c + Vector2(9.5, 0.0) * s,
			])
			ci.draw_polyline(upper, col, 2.0 * s, true)
			ci.draw_polyline(lower, col, 2.0 * s, true)
			ci.draw_circle(c, 3.4 * s, col)
			ci.draw_circle(c, 1.5 * s, dark)

		&"backpack", &"scavenge":
			# Rugged rucksack matching ref_04 BACKPACK icon!
			var pack := PackedVector2Array([
				c + Vector2(-6.8, -4.5) * s, c + Vector2(6.8, -4.5) * s,
				c + Vector2(8.0, 8.2) * s, c + Vector2(-8.0, 8.2) * s,
			])
			ci.draw_colored_polygon(pack, col)
			ci.draw_arc(c + Vector2(0.0, -4.8) * s, 3.6 * s, PI, TAU, 12, col, 2.0 * s, true)
			ci.draw_rect(Rect2(c + Vector2(-5.2, 1.5) * s, Vector2(10.4, 4.5) * s), dark, false, 1.5 * s)
			ci.draw_line(c + Vector2(-3.2, -4.2) * s, c + Vector2(-3.2, 0.8) * s, dark, 1.5 * s, true)
			ci.draw_line(c + Vector2(3.2, -4.2) * s, c + Vector2(3.2, 0.8) * s, dark, 1.5 * s, true)

		&"run_exit", &"exit_zone":
			# Open doorway + bold evacuation arrow (matches ref_04 RUN TO EXIT!)
			var tri := PackedVector2Array([
				c + Vector2(-7.8, -6.2) * s, c + Vector2(2.6, 0.0) * s, c + Vector2(-7.8, 6.2) * s,
			])
			ci.draw_colored_polygon(tri, col)
			ci.draw_rect(Rect2(c + Vector2(4.4, -7.2) * s, Vector2(3.0, 14.4) * s), col, true)

		&"knife":
			# Diagonal combat knife blade + crossguard + handle
			var blade := PackedVector2Array([
				c + Vector2(-1.5, 1.5) * s,
				c + Vector2(8.8, -8.8) * s,
				c + Vector2(8.5, -3.6) * s,
				c + Vector2(1.5, 3.6) * s,
			])
			ci.draw_colored_polygon(blade, col)
			ci.draw_line(c + Vector2(-4.4, -1.6) * s, c + Vector2(1.6, 4.4) * s, col, 2.4 * s, true)
			ci.draw_line(c + Vector2(-1.8, 1.8) * s, c + Vector2(-8.2, 8.2) * s, col, 3.2 * s, true)

		&"fists":
			# Clenched fist silhouette matching ref_04 Fists weapon badge
			ci.draw_rect(Rect2(c + Vector2(-6.6, -4.5) * s, Vector2(13.2, 10.2) * s), col, true)
			ci.draw_line(c + Vector2(-3.2, -4.5) * s, c + Vector2(-3.2, 1.2) * s, dark, 1.3 * s, true)
			ci.draw_line(c + Vector2(0.2, -4.5) * s, c + Vector2(0.2, 1.2) * s, dark, 1.3 * s, true)
			ci.draw_line(c + Vector2(3.4, -4.5) * s, c + Vector2(3.4, 1.2) * s, dark, 1.3 * s, true)
			ci.draw_rect(Rect2(c + Vector2(-7.5, 1.4) * s, Vector2(9.2, 4.2) * s), col, true)
			ci.draw_line(c + Vector2(-6.5, 1.4) * s, c + Vector2(2.0, 1.4) * s, dark, 1.3 * s, true)
			ci.draw_rect(Rect2(c + Vector2(-4.5, 5.5) * s, Vector2(9.0, 3.5) * s), col, true)

		&"hide":
			# Shadow archway + crouched hooded figure silhouette for HidingAlcove
			ci.draw_arc(c + Vector2(0.0, -1.5) * s, 8.2 * s, PI, TAU, 18, col, 1.9 * s, true)
			ci.draw_line(c + Vector2(-8.2, -1.5) * s, c + Vector2(-8.2, 8.8) * s, col, 1.9 * s, true)
			ci.draw_line(c + Vector2(8.2, -1.5) * s, c + Vector2(8.2, 8.8) * s, col, 1.9 * s, true)
			ci.draw_circle(c + Vector2(0.0, -1.2) * s, 3.0 * s, col)
			var crouch := PackedVector2Array([
				c + Vector2(-5.2, 8.6) * s,
				c + Vector2(-4.2, 2.2) * s,
				c + Vector2(4.2, 2.2) * s,
				c + Vector2(5.2, 8.6) * s,
			])
			ci.draw_colored_polygon(crouch, col)

		&"combat":
			# Crossed melee strike emblem
			ci.draw_line(c + Vector2(-7.8, 7.8) * s, c + Vector2(7.8, -7.8) * s, col, 2.6 * s, true)
			ci.draw_line(c + Vector2(-7.8, -7.8) * s, c + Vector2(7.8, 7.8) * s, col, 2.6 * s, true)
			ci.draw_circle(c, 3.2 * s, col)
			ci.draw_circle(c, 1.4 * s, dark)

		&"backstab":
			# Stealth ambush downward-striking dagger + sharp impact arc
			var dagger := PackedVector2Array([
				c + Vector2(-1.8, -9.2) * s,
				c + Vector2(2.6, -9.2) * s,
				c + Vector2(0.4, 6.2) * s,
			])
			ci.draw_colored_polygon(dagger, col)
			ci.draw_line(c + Vector2(-5.4, -4.5) * s, c + Vector2(5.4, -4.5) * s, col, 2.4 * s, true)
			ci.draw_arc(c + Vector2(0.4, 5.2) * s, 5.8 * s, 0.2, PI - 0.2, 16, col, 2.0 * s, true)

		&"filter":
			# Layered mesh filter cartridge with downward filtration arrows (ref_03 bottom-left consumable motif!)
			ci.draw_rect(Rect2(c + Vector2(-8.6, -2.4) * s, Vector2(17.2, 5.0) * s), col, true)
			for fx in [-5.4, -1.8, 1.8, 5.4]:
				ci.draw_line(c + Vector2(fx, -2.0) * s, c + Vector2(fx, 2.2) * s, dark, 1.2 * s, true)
			for ax in [-5.0, 0.0, 5.0]:
				ci.draw_line(c + Vector2(ax, -8.8) * s, c + Vector2(ax, -4.2) * s, col, 1.7 * s, true)
			ci.draw_line(c + Vector2(0.0, 4.2) * s, c + Vector2(0.0, 9.2) * s, col, 1.9 * s, true)
			var arr := PackedVector2Array([
				c + Vector2(-3.2, 6.2) * s, c + Vector2(3.2, 6.2) * s, c + Vector2(0.0, 9.8) * s,
			])
			ci.draw_colored_polygon(arr, col)

		&"heater", &"heater_lit":
			# Weathered drum, feet, flue lip and a grate.
			ci.draw_rect(Rect2(c + Vector2(-6.2, -3.5) * s, Vector2(12.4, 11.4) * s), col, true)
			ci.draw_rect(Rect2(c + Vector2(-2.2, -9.8) * s, Vector2(4.4, 6.8) * s), col, true)
			ci.draw_line(c + Vector2(-7.0, -3.7) * s, c + Vector2(7.0, -3.7) * s, col, 1.5 * s, true)
			ci.draw_line(c + Vector2(-3.0, -9.8) * s, c + Vector2(3.0, -9.8) * s, col, 1.35 * s, true)
			for x in [-4.8, 4.8]:
				ci.draw_line(c + Vector2(x, 7.8) * s, c + Vector2(x, 10.0) * s, col, 1.7 * s, true)
			var grate_col: Color = ShelterConstants.COLOR_ACCENT_ORANGE if icon_id == &"heater_lit" else dark
			ci.draw_rect(Rect2(c + Vector2(-3.4, 0.2) * s, Vector2(6.8, 4.8) * s), grate_col, true)
			if r >= 16.0 and icon_id != &"heater_lit":
				for x in [-1.1, 1.1]:
					ci.draw_line(c + Vector2(x, 0) * s, c + Vector2(x, 5.0) * s, col, 0.65 * s, true)
			if icon_id == &"heater_lit":
				var hflame := PackedVector2Array([
					c + Vector2(0.0, 0.4) * s, c + Vector2(2.2, 4.5) * s, c + Vector2(-2.2, 4.5) * s,
				])
				ci.draw_colored_polygon(hflame, Color(1.0, 0.92, 0.72))

		&"rainwater_collector":
			# Cloud + 3 raindrops + funnel & cup (directly modeled on ref_03 Rainwater Collector icon!)
			ci.draw_circle(c + Vector2(-3.4, -6.2) * s, 3.0 * s, col)
			ci.draw_circle(c + Vector2(0.6, -7.2) * s, 3.4 * s, col)
			ci.draw_circle(c + Vector2(4.2, -5.8) * s, 2.6 * s, col)
			ci.draw_rect(Rect2(c + Vector2(-4.4, -6.0) * s, Vector2(9.2, 2.8) * s), col, true)
			for rx in [-3.4, 0.2, 3.8]:
				ci.draw_circle(c + Vector2(rx, -1.2) * s, 1.3 * s, col)
			var funnel := PackedVector2Array([
				c + Vector2(-6.8, 1.8) * s, c + Vector2(6.8, 1.8) * s,
				c + Vector2(2.0, 7.8) * s, c + Vector2(-2.0, 7.8) * s,
			])
			ci.draw_colored_polygon(funnel, col)
			ci.draw_rect(Rect2(c + Vector2(-1.4, 7.6) * s, Vector2(2.8, 2.6) * s), col, true)

		&"radio":
			# Vintage radio rectangle + angled antenna + speaker + tuning dial (ref_03 top-right radio icon!)
			ci.draw_line(c + Vector2(-5.5, -3.5) * s, c + Vector2(6.8, -9.8) * s, col, 1.8 * s, true)
			ci.draw_rect(Rect2(c + Vector2(-8.8, -3.5) * s, Vector2(17.6, 12.0) * s), col, true)
			ci.draw_rect(Rect2(c + Vector2(-6.6, -1.4) * s, Vector2(7.0, 7.6) * s), dark, true)
			ci.draw_line(c + Vector2(-6.0, 0.8) * s, c + Vector2(-0.2, 0.8) * s, col, 1.1 * s, true)
			ci.draw_line(c + Vector2(-6.0, 3.6) * s, c + Vector2(-0.2, 3.6) * s, col, 1.1 * s, true)
			ci.draw_rect(Rect2(c + Vector2(1.8, -1.4) * s, Vector2(5.4, 3.0) * s), dark, true)
			ci.draw_circle(c + Vector2(3.2, 4.4) * s, 1.6 * s, dark)
			ci.draw_circle(c + Vector2(6.4, 4.4) * s, 1.6 * s, dark)

		&"wall_breach":
			# Criss-cross wooden repair boards + nail dots
			var b1 := PackedVector2Array([
				c + Vector2(-9.2, -5.8) * s, c + Vector2(9.2, -3.2) * s,
				c + Vector2(8.8, 0.6) * s, c + Vector2(-9.6, -2.0) * s,
			])
			var b2 := PackedVector2Array([
				c + Vector2(-9.4, 3.0) * s, c + Vector2(9.0, 0.4) * s,
				c + Vector2(9.4, 4.2) * s, c + Vector2(-9.0, 6.8) * s,
			])
			ci.draw_colored_polygon(b1, col)
			ci.draw_colored_polygon(b2, col)
			for np in [Vector2(-6.4, -3.4), Vector2(6.2, -1.6), Vector2(-6.2, 4.4), Vector2(6.4, 2.6)]:
				ci.draw_circle(c + np * s, 1.3 * s, dark)

		&"visitor_knock":
			# Knocking visitor silhouette + sound arcs
			ci.draw_circle(c + Vector2(-2.2, -5.2) * s, 3.6 * s, col)
			var body := PackedVector2Array([
				c + Vector2(-8.2, 8.6) * s, c + Vector2(-6.6, 0.4) * s,
				c + Vector2(2.2, 0.4) * s, c + Vector2(3.8, 8.6) * s,
			])
			ci.draw_colored_polygon(body, col)
			ci.draw_arc(c + Vector2(4.2, -2.4) * s, 3.4 * s, -0.9, 0.9, 10, col, 1.8 * s, true)
			ci.draw_arc(c + Vector2(4.6, -2.4) * s, 6.2 * s, -0.8, 0.8, 12, col, 1.6 * s, true)

		&"trade":
			# Barter balance scale emblem for Trader Franko
			ci.draw_line(c + Vector2(0.0, -8.0) * s, c + Vector2(0.0, 7.6) * s, col, 2.0 * s, true)
			ci.draw_line(c + Vector2(-4.8, 7.8) * s, c + Vector2(4.8, 7.8) * s, col, 2.2 * s, true)
			ci.draw_line(c + Vector2(-8.4, -4.6) * s, c + Vector2(8.4, -4.6) * s, col, 2.0 * s, true)
			ci.draw_line(c + Vector2(-7.8, -4.4) * s, c + Vector2(-9.6, 1.2) * s, col, 1.3 * s, true)
			ci.draw_line(c + Vector2(-7.8, -4.4) * s, c + Vector2(-5.4, 1.2) * s, col, 1.3 * s, true)
			ci.draw_arc(c + Vector2(-7.5, 1.2) * s, 2.8 * s, 0.0, PI, 10, col, 2.0 * s, true)
			ci.draw_line(c + Vector2(7.8, -4.4) * s, c + Vector2(5.4, 1.2) * s, col, 1.3 * s, true)
			ci.draw_line(c + Vector2(7.8, -4.4) * s, c + Vector2(9.6, 1.2) * s, col, 1.3 * s, true)
			ci.draw_arc(c + Vector2(7.5, 1.2) * s, 2.8 * s, 0.0, PI, 10, col, 2.0 * s, true)

		&"thermometer":
			# Classic vertical thermometer (ref_01 top bar icon!)
			ci.draw_line(c + Vector2(0.0, -8.5) * s, c + Vector2(0.0, 4.5) * s, col, 4.2 * s, true)
			ci.draw_circle(c + Vector2(0.0, -8.5) * s, 2.1 * s, col)
			ci.draw_circle(c + Vector2(0.0, 5.8) * s, 4.4 * s, col)
			for ty in [-6.5, -3.5, -0.5]:
				ci.draw_line(c + Vector2(3.0, ty) * s, c + Vector2(5.4, ty) * s, col, 1.2 * s, true)

		_:
			ci.draw_circle(c, 5.0 * s, col)
