class_name ChalkIcons
extends RefCounted

## Pure-code chalk-white vector icon renderer, shared Simplified-Chinese-first UI font/theme,
## and shared chalkboard / torn-paper UI styling matching This War of Mine (ref_01..ref_05).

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
static var _cached_ui_theme: Theme = null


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


static func _play_ui_click() -> void:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var am: Node = (loop as SceneTree).root.get_node_or_null("AudioManager")
		if am != null and am.has_method("play_sfx"):
			am.play_sfx(&"ui_click", -4.0, 0.04, 0.04)


static func get_ui_theme() -> Theme:
	if _cached_ui_theme != null:
		return _cached_ui_theme
	var t := Theme.new()
	t.default_font = get_ui_font()
	_cached_ui_theme = t
	return _cached_ui_theme


## Creates a responsive PanelContainer that dynamically draws the weathered off-white torn-paper
## chalkboard frame around its layout-driven content (never clips or overflows!).
static func make_chalk_board_panel(border_w: float = 6.0, pad_h: int = 20, pad_v: int = 16) -> PanelContainer:
	var panel := _ResponsiveChalkPanel.new()
	panel.border_width = border_w
	panel.clip_contents = true
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	panel.add_theme_stylebox_override("panel", sb)
	return panel


class _ResponsiveChalkPanel extends PanelContainer:
	var border_width: float = 6.0

	func _draw() -> void:
		ChalkIcons.draw_chalk_card(self, Rect2(Vector2.ZERO, size), border_width)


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


## Draws a distressed off-white torn-paper border around a dark slate chalkboard panel (ref_03).
static func draw_chalk_card(ci: CanvasItem, rect: Rect2, border_w: float = 6.0) -> void:
	# Drop shadow
	ci.draw_rect(Rect2(rect.position + Vector2(5.0, 7.0), rect.size), Color(0.0, 0.0, 0.0, 0.62), true)
	# Weathered off-white paper border
	ci.draw_rect(rect, ShelterConstants.COLOR_PAPER_WHITE, true)
	# Subtle charcoal distress flecks along paper border edges
	var smudge := Color(0.24, 0.23, 0.22, 0.32)
	ci.draw_rect(Rect2(rect.position + Vector2(14.0, 0.0), Vector2(rect.size.x * 0.24, 2.5)), smudge, true)
	ci.draw_rect(Rect2(Vector2(rect.end.x - rect.size.x * 0.30, rect.end.y - 3.0), Vector2(rect.size.x * 0.25, 3.0)), smudge, true)
	ci.draw_rect(Rect2(rect.position + Vector2(0.0, rect.size.y * 0.35), Vector2(2.5, rect.size.y * 0.22)), smudge, true)
	# Dark charcoal chalkboard interior
	var inner: Rect2 = rect.grow(-border_w)
	ci.draw_rect(inner, ShelterConstants.COLOR_CHALK_BG, true)
	# Subtle diagonal chalk dust scratches across the slate
	var dust := Color(0.95, 0.94, 0.90, 0.045)
	for i in range(6):
		var t: float = float(i + 1) / 7.0
		var x0: float = lerpf(inner.position.x + 12.0, inner.end.x - 12.0, t)
		ci.draw_line(Vector2(x0, inner.position.y + 8.0), Vector2(x0 - 46.0, inner.end.y - 8.0), dust, 1.2, true)


## Draws the signature 4-corner chalk bracket frame around a recipe/inventory tile (ref_03).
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


## Builds a ref_03 style weathered off-white paper button ("EXIT" / "MAKE" style).
static func make_paper_button(text: String, accent_text: bool = false, min_size := Vector2(124.0, 38.0)) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 15)

	var text_col := Color(0.08, 0.08, 0.09) if not accent_text else Color(0.55, 0.22, 0.04)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color(0.02, 0.02, 0.03))
	btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.44, 0.42, 0.72))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.89, 0.88, 0.84, 0.98)
	normal.border_color = Color(0.18, 0.17, 0.16, 0.65)
	normal.set_border_width_all(2)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.98, 0.97, 0.93, 1.0)
	hover.border_color = ShelterConstants.COLOR_ACCENT_ORANGE

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.32, 0.32, 0.31, 0.72)
	disabled.border_color = Color(0.22, 0.22, 0.22, 0.65)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.pressed.connect(_play_ui_click)
	return btn


## Builds a sleek dark charcoal inline action button (used inside modal rows & top-right tools).
static func make_dark_button(text: String, min_size := Vector2(78.0, 28.0)) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.92))
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.50, 0.49, 0.65))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.10, 0.105, 0.115, 0.90)
	normal.border_color = Color(0.76, 0.75, 0.72, 0.42)
	normal.set_border_width_all(1)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.205, 0.22, 0.96)
	hover.border_color = ShelterConstants.COLOR_ACCENT_ORANGE

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.08, 0.08, 0.09, 0.55)
	disabled.border_color = Color(0.35, 0.35, 0.35, 0.25)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.pressed.connect(_play_ui_click)
	return btn


## Draws any item, station, or world icon cleanly scaled by `radius`.
static func draw_icon(ci: CanvasItem, icon_id: StringName, c: Vector2, r: float, col: Color) -> void:
	var s: float = r / 12.0 # Normalized around radius=12 baseline
	var dark := Color(0.07, 0.075, 0.085, 0.92)
	match icon_id:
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
			# Classic TWoM bed icon (ref_03 top-left furniture icon!)
			ci.draw_rect(Rect2(c + Vector2(-9.5, -5.5) * s, Vector2(2.2, 12.5) * s), col, true) # headboard
			ci.draw_rect(Rect2(c + Vector2(7.3, -1.0) * s, Vector2(2.2, 8.0) * s), col, true) # footboard
			ci.draw_rect(Rect2(c + Vector2(-9.5, 1.2) * s, Vector2(19.0, 3.2) * s), col, true) # mattress deck
			ci.draw_rect(Rect2(c + Vector2(-6.6, -2.4) * s, Vector2(4.8, 2.8) * s), col, true) # pillow

		&"stove":
			# Crude stove with stovepipe & warm firebox arch (ref_03 stove motif!)
			ci.draw_rect(Rect2(c + Vector2(-6.5, -1.0) * s, Vector2(13.0, 8.8) * s), col, true)
			ci.draw_rect(Rect2(c + Vector2(-5.2, -9.2) * s, Vector2(2.8, 8.5) * s), col, true) # chimney
			ci.draw_rect(Rect2(c + Vector2(-2.6, 1.5) * s, Vector2(5.2, 4.4) * s), dark, true) # firebox
			ci.draw_rect(Rect2(c + Vector2(0.8, -5.2) * s, Vector2(5.2, 3.8) * s), col, true) # pot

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
			# Cast-iron drum heater with chimney & hearth glow (ref_03 Household Items heater icon!)
			ci.draw_rect(Rect2(c + Vector2(-6.2, -3.5) * s, Vector2(12.4, 11.4) * s), col, true)
			ci.draw_rect(Rect2(c + Vector2(-2.2, -9.8) * s, Vector2(4.4, 6.8) * s), col, true)
			var grate_col: Color = ShelterConstants.COLOR_ACCENT_ORANGE if icon_id == &"heater_lit" else dark
			ci.draw_rect(Rect2(c + Vector2(-3.4, 0.2) * s, Vector2(6.8, 4.8) * s), grate_col, true)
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
