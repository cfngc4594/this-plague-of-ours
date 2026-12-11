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

const CARD_W: float = 248.0
const CARD_H: float = 136.0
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
var _inner_clip: Control
var _vbox: VBoxContainer
var _name_label: Label
var _sub_label: Label
var _tags_box: VBoxContainer
var _status_label: Label
var _bio_btn: Button
var _bio_popover: PanelContainer
var _bio_content: VBoxContainer
var _bio_open: bool = false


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
	custom_minimum_size = Vector2(CARD_W, CARD_H)
	size = Vector2(CARD_W, CARD_H)
	pivot_offset = Vector2(CARD_W * 0.5, CARD_H * 0.5)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	_build_labels()
	_build_bio_popover()
	refresh_survival_tags()

	mouse_entered.connect(func() -> void: _is_hovered = true; queue_redraw())
	mouse_exited.connect(func() -> void: _is_hovered = false; queue_redraw())


func _build_labels() -> void:
	# Strictly clipped inner photographic frame so text can NEVER overflow onto the white Polaroid border
	_inner_clip = Control.new()
	_inner_clip.name = "InnerClip"
	_inner_clip.position = Vector2(BORDER_PAD, BORDER_PAD)
	_inner_clip.size = Vector2(CARD_W - BORDER_PAD * 2.0, CARD_H - BORDER_PAD * 2.0)
	_inner_clip.clip_contents = true
	_inner_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_inner_clip)

	_vbox = VBoxContainer.new()
	_vbox.position = Vector2(9.0, 4.0)
	_vbox.size = Vector2(116.0, _inner_clip.size.y - 8.0)
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_theme_constant_override("separation", -1)
	_inner_clip.add_child(_vbox)

	_name_label = Label.new()
	_name_label.text = display_name
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.add_theme_font_size_override("font_size", 15)
	_name_label.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	_name_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_name_label.add_theme_constant_override("shadow_offset_x", 1)
	_name_label.add_theme_constant_override("shadow_offset_y", 1)
	_vbox.add_child(_name_label)

	_sub_label = Label.new()
	_sub_label.text = subtitle
	_sub_label.clip_text = true
	_sub_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_label.add_theme_font_size_override("font_size", 10)
	_sub_label.add_theme_color_override("font_color", Color(0.76, 0.75, 0.72))
	_vbox.add_child(_sub_label)

	# ref_02 style stacked burnt-orange survival warning tags (compact separation -> zero overflow!)
	_tags_box = VBoxContainer.new()
	_tags_box.add_theme_constant_override("separation", -3)
	_tags_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(_tags_box)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(spacer)

	_status_label = Label.new()
	_status_label.text = status_text
	_status_label.clip_text = true
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.add_theme_font_size_override("font_size", 10)
	_vbox.add_child(_status_label)

	# Clean borderless top-right "详情 [N]" text button (authentic ref_01 / ref_02 "Bio" look, no dark box over forehead!)
	_bio_btn = Button.new()
	_bio_btn.text = "详情 [%d]" % hotkey_index
	_bio_btn.position = Vector2(_inner_clip.size.x - 68.0, 3.0)
	_bio_btn.size = Vector2(64.0, 18.0)
	_bio_btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bio_btn.focus_mode = Control.FOCUS_NONE
	_bio_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bio_btn.add_theme_font_size_override("font_size", 10)
	_bio_btn.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88, 0.86))
	_bio_btn.add_theme_color_override("font_hover_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	_bio_btn.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	var empty_sb := StyleBoxEmpty.new()
	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = Color(0.04, 0.04, 0.05, 0.45)
	hover_sb.content_margin_left = 3
	hover_sb.content_margin_right = 3
	_bio_btn.add_theme_stylebox_override("normal", empty_sb)
	_bio_btn.add_theme_stylebox_override("hover", hover_sb)
	_bio_btn.add_theme_stylebox_override("pressed", hover_sb)
	_bio_btn.pressed.connect(func() -> void: toggle_bio_popover())
	_inner_clip.add_child(_bio_btn)

	_refresh_text_colors()


func _build_bio_popover() -> void:
	_bio_popover = PanelContainer.new()
	_bio_popover.visible = false
	_bio_popover.position = Vector2(6.0, -168.0)
	_bio_popover.custom_minimum_size = Vector2(236.0, 156.0)
	_bio_popover.z_index = 20
	_bio_popover.mouse_filter = Control.MOUSE_FILTER_STOP

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.065, 0.075, 0.94)
	sb.border_color = Color(0.86, 0.85, 0.81, 0.80)
	sb.set_border_width_all(2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_bio_popover.add_theme_stylebox_override("panel", sb)
	add_child(_bio_popover)

	_bio_content = VBoxContainer.new()
	_bio_content.add_theme_constant_override("separation", 4)
	_bio_popover.add_child(_bio_content)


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
	for c in _tags_box.get_children():
		_tags_box.remove_child(c)
		c.queue_free()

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
	for c in _bio_content.get_children():
		_bio_content.remove_child(c)
		c.queue_free()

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
	if event is InputEventMouseButton:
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

	# Heavy dark card drop shadow
	draw_rect(Rect2(Vector2(3.0, 5.0), size), Color(0.0, 0.0, 0.0, 0.72))

	# Weathered distressed off-white Polaroid paper border (ref_01 & ref_02 ragged edge feel!)
	var paper_col: Color = Color(0.91, 0.90, 0.86, 1.0) if is_selected else Color(0.58, 0.58, 0.56, 0.94)
	if _is_hovered and not is_selected:
		paper_col = Color(0.78, 0.77, 0.74, 0.98)
	var paper_poly := PackedVector2Array([
		Vector2(0.0, 1.0),
		Vector2(size.x * 0.32, 0.0),
		Vector2(size.x * 0.68, 1.2),
		Vector2(size.x, 0.0),
		Vector2(size.x - 0.8, size.y * 0.54),
		Vector2(size.x, size.y - 0.6),
		Vector2(size.x * 0.62, size.y),
		Vector2(size.x * 0.24, size.y - 1.2),
		Vector2(0.4, size.y),
		Vector2(0.0, size.y * 0.45),
	])
	draw_colored_polygon(paper_poly, paper_col)

	# Subtle torn-paper grime notches on outer white margin
	draw_rect(Rect2(Vector2(12.0, 0.0), Vector2(46.0, 1.8)), Color(0.18, 0.18, 0.18, 0.38), true)
	draw_rect(Rect2(Vector2(22.0, size.y - 2.8), Vector2(44.0, 2.8)), Color(0.26, 0.25, 0.24, 0.24), true)
	draw_rect(Rect2(Vector2(size.x - 62.0, 0.0), Vector2(30.0, 2.5)), Color(0.24, 0.23, 0.23, 0.26), true)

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
		# Smooth dark left gradient feather so white name & warning tags stay razor legible with zero hard edge
		for i in range(14):
			var t: float = float(i) / 13.0
			var gx: float = inner.position.x + 92.0 + t * 44.0
			var a: float = pow(1.0 - t, 1.65) * 0.96
			draw_rect(Rect2(Vector2(gx, inner.position.y), Vector2(4.2, inner.size.y)), Color(0.075, 0.08, 0.09, a), true)
	else:
		draw_rect(portrait_bg, Color(0.26, 0.265, 0.27, 1.0), true)
		for i in range(8):
			var t: float = float(i) / 7.0
			var gx: float = inner.position.x + 78.0 + t * 46.0
			draw_rect(Rect2(Vector2(gx, inner.position.y), Vector2(6.5, inner.size.y)), Color(0.075, 0.08, 0.09, (1.0 - t) * 0.88), true)
		_draw_monochrome_portrait(portrait_bg)

	# Subtle photographic aging scratches
	var scratch_col := Color(0.04, 0.04, 0.05, 0.16)
	for s in range(5):
		var sx: float = inner.position.x + 118.0 + float(s) * 22.0
		draw_line(Vector2(sx, inner.position.y + 4.0), Vector2(sx - 12.0, inner.end.y - 4.0), scratch_col, 1.0, true)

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
