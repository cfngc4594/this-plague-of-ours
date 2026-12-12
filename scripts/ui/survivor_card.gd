@tool
class_name SurvivorCard
extends Control

## Reference-inspired weathered monochrome tilted survivor card (ref_01 & ref_02 bottom-right).
## - Single click selects the survivor (or exits focus lock if already focused on this survivor)
## - Double click toggles smooth camera focus onto this survivor
## - Displays ref_02-style burnt-orange warning status tags (饥饿 / 疲惫 / 轻伤 / 生病)
## - "详情" (Bio) button toggles a crisp 4-axis survival status popover above the card

signal card_clicked(survivor_id: StringName)
signal card_double_clicked(survivor_id: StringName)
signal bio_toggled(survivor_id: StringName)

const BORDER_PAD: float = 6.0

var survivor_id: StringName = &""
var display_name: String = ""
var subtitle: String = ""
var status_text: String = "空闲"
var is_busy: bool = false
var is_selected: bool = false
var portrait_style: int = 0
var hotkey_index: int = 1
var _portrait_tex: Texture2D = null

var _is_hovered: bool = false
var _last_click_sec: float = -10.0
var _bio_open: bool = false

@onready var _inner_clip: Control = %InnerClip
@onready var _vbox: VBoxContainer = %Details
@onready var _name_label: Label = %NameLabel
@onready var _sub_label: Label = %SubtitleLabel
@onready var _tags_box: VBoxContainer = %TagsBox
@onready var _status_label: Label = %StatusLabel
@onready var _bio_btn: Button = %BioButton
@onready var _bio_popover: PanelContainer = %BioPopover
@onready var _bio_content: VBoxContainer = %BioContent


func setup(survivor: SurvivorAgent, p_hotkey_index: int) -> void:
	survivor_id = survivor.survivor_id
	display_name = survivor.display_name
	subtitle = survivor.subtitle
	status_text = survivor.status_label
	is_busy = survivor.is_busy()
	portrait_style = survivor.portrait_style
	hotkey_index = p_hotkey_index
	_portrait_tex = ModelLibrary.get_portrait_texture(survivor_id)
	if _portrait_tex == null:
		_portrait_tex = ModelLibrary.get_portrait_by_style(portrait_style)

	name = "Card_%s" % String(survivor_id)
	_name_label.text = display_name
	_sub_label.text = subtitle
	_bio_btn.text = "详情 [%d]" % hotkey_index
	_refresh_text_colors()
	refresh_survival_tags()
	queue_redraw()


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_bio_btn.pressed.connect(toggle_bio_popover)
	mouse_entered.connect(func() -> void: _is_hovered = true; queue_redraw())
	mouse_exited.connect(func() -> void: _is_hovered = false; queue_redraw())


func toggle_bio_popover() -> void:
	_bio_open = not _bio_open
	_bio_popover.visible = _bio_open
	if _bio_open:
		_refresh_bio_content()
		bio_toggled.emit(survivor_id)


func close_bio_popover() -> void:
	_bio_open = false
	if _bio_popover != null:
		_bio_popover.visible = false


func refresh_survival_tags() -> void:
	if _tags_box == null or GameState.run_state == null:
		return
	DynamicControls.clear(_tags_box)

	var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(survivor_id)
	if st == null:
		return

	var tags: Array[Dictionary] = st.get_warning_tags()
	if GameState.run_state.is_survivor_away_helping(survivor_id):
		var away_lbl := Label.new()
		away_lbl.text = "外出助人中"
		away_lbl.clip_text = true
		away_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		away_lbl.add_theme_font_size_override("font_size", 10)
		away_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_GOOD_GREEN)
		_tags_box.add_child(away_lbl)
	# Show up to 3 most urgent tags right on the card (fits cleanly inside 120px inner frame with zero overflow!)
	var shown: int = mini(tags.size(), 2 if GameState.run_state.is_survivor_away_helping(survivor_id) else 3)
	for i in range(shown):
		var tag: Dictionary = tags[i]
		var lbl := Label.new()
		lbl.text = String(tag["text"])
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override("font_size", 10)
		var col: Color = ShelterConstants.COLOR_DANGER_RED if tag["severe"] else ShelterConstants.COLOR_ACCENT_ORANGE
		lbl.add_theme_color_override("font_color", col)
		_tags_box.add_child(lbl)

	if _bio_open:
		_refresh_bio_content()


func _refresh_bio_content() -> void:
	if _bio_content == null or GameState.run_state == null:
		return
	DynamicControls.clear(_bio_content)

	var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(survivor_id)
	if st == null:
		return

	var title := Label.new()
	title.text = "%s · 状态详情" % display_name
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	_bio_content.add_child(title)

	for row in st.get_detailed_rows():
		var hbox := HBoxContainer.new()
		_bio_content.add_child(hbox)
		var ax := Label.new()
		ax.text = "%s:" % row["axis"]
		ax.custom_minimum_size = Vector2(44.0, 0.0)
		ax.add_theme_font_size_override("font_size", 12)
		ax.add_theme_color_override("font_color", Color(0.75, 0.74, 0.72))
		hbox.add_child(ax)

		var val := Label.new()
		val.text = "%s (%d%%)" % [row["tier"], int(round(float(row["ratio"]) * 100.0))]
		val.add_theme_font_size_override("font_size", 12)
		val.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE if row["warn"] else Color(0.90, 0.90, 0.88))
		hbox.add_child(val)

	var sep := HSeparator.new()
	_bio_content.add_child(sep)

	var eff := Label.new()
	eff.text = "移速 %d%%  |  工作效率 %d%%" % [
		int(round(st.get_move_speed_multiplier() * 100.0)),
		int(round(st.get_work_speed_multiplier() * 100.0)),
	]
	eff.add_theme_font_size_override("font_size", 11)
	eff.add_theme_color_override("font_color", Color(0.78, 0.78, 0.76))
	_bio_content.add_child(eff)


func set_selected_state(selected: bool) -> void:
	is_selected = selected
	z_index = 4 if selected else 2
	_refresh_text_colors()
	queue_redraw()


func update_status(new_status: String, busy: bool) -> void:
	status_text = new_status
	is_busy = busy
	if _status_label != null:
		_status_label.text = ("● " + status_text) if is_busy else status_text
	_refresh_text_colors()
	queue_redraw()


func _refresh_text_colors() -> void:
	if _status_label == null:
		return
	if is_busy:
		_status_label.text = "● " + status_text
		_status_label.add_theme_color_override("font_color", Color(0.96, 0.85, 0.65))
	else:
		_status_label.text = status_text
		_status_label.add_theme_color_override("font_color", Color(0.64, 0.66, 0.68))


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventGesture and _bio_open:
		accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			accept_event()
			var now_sec: float = float(Time.get_ticks_msec()) * 0.001
			var is_double: bool = (now_sec - _last_click_sec) <= ShelterConstants.DOUBLE_CLICK_MAX_DELAY
			_last_click_sec = now_sec
			if is_double:
				card_double_clicked.emit(survivor_id)
			else:
				card_clicked.emit(survivor_id)


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	var inner := full.grow(-BORDER_PAD)

	var paper := ChalkIcons.paper_texture(size, ChalkIcons.Stock.BORDER, portrait_style)
	var tint_paper := Color(0.995, 0.984, 0.955) if is_selected else Color(0.70, 0.69, 0.66, 0.96)
	if _is_hovered and not is_selected:
		tint_paper = Color(0.88, 0.86, 0.82)
	draw_rect(Rect2(Vector2(3.0, 5.0), size), Color(0.0, 0.0, 0.0, 0.72))
	draw_texture(paper, Vector2.ZERO, tint_paper)

	# Inner dark B&W photographic backdrop + charcoal portrait texture (ref_01 / ref_02)
	draw_rect(inner, Color(0.075, 0.08, 0.09, 1.0), true)
	var portrait_x_off: float = 104.0
	var portrait_bg := Rect2(Vector2(inner.position.x + portrait_x_off, inner.position.y), Vector2(inner.size.x - portrait_x_off, inner.size.y))
	if _portrait_tex != null:
		var tint: Color = Color(0.96, 0.95, 0.92, 1.0) if is_selected else Color(0.70, 0.70, 0.69, 0.94)
		# Preserve square aspect cleanly by cropping top-biased head-and-shoulders framing
		var tex_sz: Vector2 = _portrait_tex.get_size()
		var dst_aspect: float = portrait_bg.size.x / maxf(portrait_bg.size.y, 1.0)
		var src_w: float = tex_sz.x
		var src_h: float = minf(tex_sz.y, src_w / maxf(dst_aspect, 0.1))
		var src_rect := Rect2(Vector2(0.0, 0.0), Vector2(src_w, src_h))
		draw_texture_rect_region(_portrait_tex, portrait_bg, src_rect, tint)
	else:
		draw_rect(portrait_bg, Color(0.26, 0.265, 0.27, 1.0), true)
		_draw_monochrome_portrait(portrait_bg)

	# A continuous feather blends the photograph into the dark name panel.
	var start := portrait_bg.position
	var down := Vector2(0.0, inner.size.y)
	var across := Vector2(47.0, 0.0)
	var shade := Color(0.075, 0.08, 0.09)
	var clear := Color(shade, 0.0)
	draw_polygon(PackedVector2Array([start, start + across, start + across + down, start + down]),
			PackedColorArray([shade, clear, clear, shade]))
	var emulsion := ChalkIcons.paper_texture(inner.size, ChalkIcons.Stock.PRINT, portrait_style)
	draw_texture(emulsion, inner.position)

	if is_selected:
		draw_rect(Rect2(inner.position, Vector2(3.0, inner.size.y)), Color(0.95, 0.94, 0.90, 0.95), true)


func _draw_monochrome_portrait(area: Rect2) -> void:
	var cx: float = area.position.x + area.size.x * 0.54
	var cy: float = area.position.y + area.size.y * 0.56

	var light_tone := Color(0.76, 0.76, 0.75, 1.0) if is_selected else Color(0.55, 0.55, 0.54, 1.0)
	var mid_tone := Color(0.46, 0.46, 0.46, 1.0) if is_selected else Color(0.35, 0.35, 0.35, 1.0)
	var shadow_tone := Color(0.14, 0.14, 0.15, 1.0)

	var shoulders := PackedVector2Array([
		Vector2(cx - 44.0, area.end.y),
		Vector2(cx - 32.0, cy + 20.0),
		Vector2(cx - 10.0, cy + 14.0),
		Vector2(cx + 12.0, cy + 14.0),
		Vector2(cx + 34.0, cy + 22.0),
		Vector2(cx + 46.0, area.end.y),
	])
	draw_colored_polygon(shoulders, shadow_tone)
	draw_rect(Rect2(Vector2(cx - 8.0, cy + 4.0), Vector2(16.0, 16.0)), mid_tone)

	if portrait_style == 0:
		var face := PackedVector2Array([
			Vector2(cx - 17.0, cy - 22.0), Vector2(cx + 17.0, cy - 22.0),
			Vector2(cx + 19.0, cy - 4.0), Vector2(cx + 14.0, cy + 12.0),
			Vector2(cx, cy + 17.0), Vector2(cx - 14.0, cy + 12.0), Vector2(cx - 19.0, cy - 4.0),
		])
		draw_colored_polygon(face, light_tone)
		var half_sh := PackedVector2Array([
			Vector2(cx - 17.0, cy - 22.0), Vector2(cx - 2.0, cy - 22.0),
			Vector2(cx - 4.0, cy + 16.0), Vector2(cx - 14.0, cy + 12.0), Vector2(cx - 19.0, cy - 4.0),
		])
		draw_colored_polygon(half_sh, mid_tone)
		var hair := PackedVector2Array([
			Vector2(cx - 20.0, cy - 12.0), Vector2(cx - 18.0, cy - 30.0),
			Vector2(cx + 15.0, cy - 31.0), Vector2(cx + 21.0, cy - 14.0),
			Vector2(cx + 15.0, cy - 18.0), Vector2(cx - 12.0, cy - 19.0),
		])
		draw_colored_polygon(hair, shadow_tone)
	elif portrait_style == 2:
		# Bruno (bearded + glasses monochrome portrait matching ref_06 middle card!)
		var face := PackedVector2Array([
			Vector2(cx - 18.0, cy - 22.0), Vector2(cx + 18.0, cy - 22.0),
			Vector2(cx + 20.0, cy - 3.0), Vector2(cx + 15.0, cy + 12.0),
			Vector2(cx, cy + 18.0), Vector2(cx - 15.0, cy + 12.0), Vector2(cx - 20.0, cy - 3.0),
		])
		draw_colored_polygon(face, light_tone)
		var hair := PackedVector2Array([
			Vector2(cx - 20.0, cy - 12.0), Vector2(cx - 18.0, cy - 30.0),
			Vector2(cx + 17.0, cy - 30.0), Vector2(cx + 20.0, cy - 14.0),
			Vector2(cx + 13.0, cy - 19.0), Vector2(cx - 13.0, cy - 19.0),
		])
		draw_colored_polygon(hair, shadow_tone)
		var beard := PackedVector2Array([
			Vector2(cx - 18.0, cy + 2.0), Vector2(cx - 8.0, cy + 8.0),
			Vector2(cx + 8.0, cy + 8.0), Vector2(cx + 18.0, cy + 2.0),
			Vector2(cx + 14.0, cy + 16.0), Vector2(cx, cy + 21.0), Vector2(cx - 14.0, cy + 16.0),
		])
		draw_colored_polygon(beard, shadow_tone)
		draw_rect(Rect2(Vector2(cx - 14.0, cy - 9.0), Vector2(11.0, 6.5)), shadow_tone, false, 1.5)
		draw_rect(Rect2(Vector2(cx + 3.0, cy - 9.0), Vector2(11.0, 6.5)), shadow_tone, false, 1.5)
		draw_line(Vector2(cx - 3.0, cy - 6.0), Vector2(cx + 3.0, cy - 6.0), shadow_tone, 1.4)
	else:
		var back_hair := PackedVector2Array([
			Vector2(cx - 26.0, cy - 24.0), Vector2(cx + 26.0, cy - 24.0),
			Vector2(cx + 30.0, area.end.y), Vector2(cx - 28.0, area.end.y),
		])
		draw_colored_polygon(back_hair, shadow_tone)
		var face := PackedVector2Array([
			Vector2(cx - 15.0, cy - 22.0), Vector2(cx + 15.0, cy - 22.0),
			Vector2(cx + 16.0, cy - 2.0), Vector2(cx + 10.0, cy + 12.0),
			Vector2(cx, cy + 16.0), Vector2(cx - 10.0, cy + 12.0), Vector2(cx - 16.0, cy - 2.0),
		])
		draw_colored_polygon(face, light_tone)
		var side_sh := PackedVector2Array([
			Vector2(cx - 15.0, cy - 22.0), Vector2(cx - 3.0, cy - 22.0),
			Vector2(cx - 5.0, cy + 15.0), Vector2(cx - 10.0, cy + 12.0), Vector2(cx - 16.0, cy - 2.0),
		])
		draw_colored_polygon(side_sh, mid_tone)
		var bangs := PackedVector2Array([
			Vector2(cx - 22.0, cy - 28.0), Vector2(cx + 20.0, cy - 29.0),
			Vector2(cx + 18.0, cy - 14.0), Vector2(cx + 2.0, cy - 20.0), Vector2(cx - 17.0, cy - 10.0),
		])
		draw_colored_polygon(bangs, shadow_tone)

	draw_rect(Rect2(Vector2(cx - 10.0, cy - 6.0), Vector2(6.0, 2.6)), shadow_tone)
	draw_rect(Rect2(Vector2(cx + 4.0, cy - 6.0), Vector2(6.0, 2.6)), shadow_tone)
	draw_line(Vector2(cx, cy - 4.0), Vector2(cx - 1.5, cy + 3.0), mid_tone, 1.5, true)
	draw_line(Vector2(cx - 5.0, cy + 8.5), Vector2(cx + 5.0, cy + 8.5), shadow_tone, 1.6, true)
