@tool
class_name SurvivorCard
extends Control

## A survivor portrait opens into a live, scrollable journal. The most urgent
## health changes stay visible even if several needs cross a threshold at once.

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
var _last_journal: Array[String] = []
var _last_tags: Array[Dictionary] = []
var _away := false
var _hover_tween: Tween
var _bio_values: Array = []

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
	%JournalTitle.text = "%s的手记" % display_name
	tooltip_text = "%s [%d]   双击跟随" % [display_name, hotkey_index]
	_refresh_text_colors()
	refresh_survival_tags()
	queue_redraw()


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_bio_btn.pressed.connect(toggle_bio_popover)
	%Close.pressed.connect(close_bio_popover)
	_bio_popover.gui_input.connect(_on_journal_input)
	mouse_entered.connect(_hover.bind(true))
	mouse_exited.connect(_hover.bind(false))


func fit_layout(viewport_size: Vector2) -> void:
	# Keep ground-floor interactions clear without shrinking the status text.
	var short := viewport_size.y < 570
	size.y = 112 if short else 136
	_sub_label.visible = not short
	pivot_offset = size * 0.5
	# The journal above the leftmost card can run off either edge on phones.
	# Detach its transform so it stays readable even in a three-person row.
	var compact := viewport_size.x < 880.0 or viewport_size.y < 620.0
	_sub_label.text = subtitle.get_slice(" · ", 0) if compact and not is_selected else subtitle
	_bio_btn.offset_bottom = 42.0 if compact else 24.0
	%Close.custom_minimum_size = Vector2(76, 44) if compact else Vector2.ZERO
	if compact:
		_bio_popover.top_level = true
		_bio_popover.position = ((viewport_size - _bio_popover.size) * 0.5).round()
	elif _bio_popover.top_level:
		_bio_popover.top_level = false
		_bio_popover.position = Vector2(size.x - 8.0, -15.0) - _bio_popover.size


func _on_journal_input(event: InputEvent) -> void:
	if event is InputEventGesture:
		_bio_popover.accept_event()


func _hover(active: bool) -> void:
	if not is_inside_tree():
		return
	_is_hovered = active
	if _hover_tween:
		_hover_tween.kill()
	_hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hover_tween.tween_property(self, "scale", Vector2.ONE * (1.025 if active else 1.0), 0.12)
	queue_redraw()


func toggle_bio_popover() -> void:
	_bio_open = not _bio_open
	_bio_popover.visible = _bio_open
	if _bio_open:
		_refresh_bio_content()
		%JournalScroll.scroll_vertical = 0
		bio_toggled.emit(survivor_id)


func close_bio_popover() -> bool:
	var was_open := _bio_open
	_bio_open = false
	if _bio_popover != null:
		_bio_popover.visible = false
	return was_open


func refresh_survival_tags() -> void:
	if _tags_box == null or GameState.run_state == null:
		return
	var st := GameState.run_state.get_survivor_state(survivor_id)
	if st == null:
		return
	var tags := st.get_warning_tags()
	var clock := GameState.infection.clock_for(survivor_id)
	if clock:
		var now := GameState.campaign_minutes()
		tags.push_front({"text": clock.label(now) + " " + clock.countdown(now), "critical": true, "severe": true})
	var away := GameState.run_state.is_survivor_away_helping(survivor_id)
	if _last_tags != tags or _away != away:
		_away = away
		_last_tags = tags.duplicate()
		DynamicControls.clear(_tags_box)
		# Preserve the game's ordering within each priority level. Always
		# show critical health first, even when hunger and fatigue are severe.
		var ordered: Array[Dictionary] = []
		for priority in [2, 1, 0]:
			for tag in tags:
				var rank := 2 if tag.get("critical", false) else int(tag.severe)
				if rank == priority:
					ordered.append(tag)
		if away:
			_add_tag("外出助人中", ChalkIcons.GOOD)
		var shown := mini(ordered.size(), 2 if away else 3)
		for i in shown:
			var t := ordered[i]
			var more := "  +%d" % (ordered.size() - shown) if i == shown - 1 and shown < ordered.size() else ""
			_add_tag(t.text + more, ChalkIcons.DANGER if t.severe else ChalkIcons.ACCENT)

	if _bio_open:
		_refresh_bio_content()
	else:
		_mark_journal(st.journal_unread)


func _add_tag(caption: String, ink: Color) -> void:
	var tag := Label.new()
	tag.text = caption
	tag.clip_text = true
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.theme_type_variation = &"Caption"
	tag.add_theme_color_override("font_color", ink)
	tag.add_theme_color_override("font_shadow_color", Color.BLACK)
	tag.add_theme_constant_override("shadow_offset_y", 1)
	_tags_box.add_child(tag)


func _mark_journal(unread: bool) -> void:
	var caption := "新手记" if unread else "手记"
	if _bio_btn.text == caption:
		return
	_bio_btn.text = caption
	_bio_btn.add_theme_color_override("font_color", ChalkIcons.ACCENT if unread else ChalkIcons.PAPER)


func _append_record(text: String, color: Color, date := "") -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 3)
	%Entries.add_child(page)
	if not date.is_empty():
		var heading := Label.new()
		heading.theme_type_variation = &"Headline"
		heading.text = date
		heading.add_theme_color_override("font_color", color)
		page.add_child(heading)
	var entry := Label.new()
	entry.text = text
	entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	entry.add_theme_color_override("font_color", color if date.is_empty() else ChalkIcons.TEXT)
	entry.theme_type_variation = &"Body"
	page.add_child(entry)


func _refresh_bio_content() -> void:
	if _bio_content == null or GameState.run_state == null:
		return
	var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(survivor_id)
	if st == null:
		return

	if st.journal_unread or _last_journal != st.journal or %Entries.get_child_count() == 0:
		DynamicControls.clear(%Entries)
		_append_record(st.get_background(), ChalkIcons.MUTED)
		for i in range(st.journal.size() - 1, -1, -1):
			# Older slots can contain undated notes. Keep their complete text.
			var line := st.journal[i]
			var parts := line.split(" · ", true, 1)
			if parts.size() == 2 and parts[0].begins_with("第 ") and parts[0].ends_with(" 天"):
				var ink := ChalkIcons.ACCENT if i == st.journal.size() - 1 else ChalkIcons.PAPER
				_append_record(parts[1], ink, parts[0])
			else:
				_append_record(line, ChalkIcons.TEXT)
		_last_journal = st.journal.duplicate()
		%JournalScroll.scroll_vertical = 0
	st.journal_unread = false
	_mark_journal(false)

	# Survival ticks can be much faster than visible changes in a percentage.
	var rows := st.get_detailed_rows()
	for row in rows:
		row.ratio = roundi(row.ratio * 100.0)
	var speed := roundi(st.get_move_speed_multiplier() * 100.0)
	var work := roundi(st.get_work_speed_multiplier() * 100.0)
	var values := [rows, speed, work]
	if _bio_values == values:
		return
	_bio_values = values
	DynamicControls.clear(_bio_content)
	for row in rows:
		var hbox := HBoxContainer.new()
		_bio_content.add_child(hbox)
		var ax := Label.new()
		# The state API reports reserves (1 - hunger, 1 - fatigue).
		ax.text = {"饥饿": "饱腹", "疲劳": "体力"}.get(row["axis"], row["axis"])
		ax.custom_minimum_size = Vector2(44.0, 0.0)
		ax.theme_type_variation = &"Caption"
		hbox.add_child(ax)

		var val := Label.new()
		val.text = row["tier"]
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val.theme_type_variation = &"Caption"
		val.add_theme_color_override("font_color", ChalkIcons.ACCENT if row["warn"] else ChalkIcons.TEXT)
		hbox.add_child(val)
		var meter := ProgressBar.new()
		meter.show_percentage = false
		meter.custom_minimum_size = Vector2(96.0, 5.0)
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meter.value = row.ratio
		var track := StyleBoxFlat.new()
		track.bg_color = Color("3d3e40")
		meter.add_theme_stylebox_override("background", track)
		var fill := StyleBoxFlat.new()
		fill.bg_color = ChalkIcons.ACCENT if row.warn else ChalkIcons.MUTED
		meter.add_theme_stylebox_override("fill", fill)
		hbox.add_child(meter)
		var count := Label.new()
		count.custom_minimum_size.x = 42.0
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.theme_type_variation = &"SmallNumerals"
		count.text = "%d%%" % int(meter.value)
		hbox.add_child(count)

	var eff := Label.new()
	eff.text = "移速 %d%%  |  工作效率 %d%%" % [speed, work]
	eff.theme_type_variation = &"Caption"
	_bio_content.add_child(eff)


func set_selected_state(selected: bool) -> void:
	is_selected = selected
	size.x = 268.0 if selected else 156.0
	_vbox.offset_right = _vbox.offset_left + (116.0 if selected else 91.0)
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
		var exposed := status_text == HidingAlcove.EXPOSED
		_status_label.add_theme_color_override("font_color", ChalkIcons.DANGER if exposed else ChalkIcons.PAPER)
	else:
		_status_label.text = status_text
		_status_label.add_theme_color_override("font_color", ChalkIcons.MUTED)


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

	# Let the portrait run under the lettering on compact cards.
	draw_rect(inner, Color(0.075, 0.08, 0.09, 1.0), true)
	var portrait_x_off := 116.0 if is_selected else 20.0
	var portrait_bg := Rect2(Vector2(inner.position.x + portrait_x_off, inner.position.y), Vector2(inner.size.x - portrait_x_off, inner.size.y))
	if _portrait_tex != null:
		var tint: Color = Color(0.96, 0.95, 0.92, 1.0) if is_selected else Color(0.70, 0.70, 0.69, 0.94)
		# Preserve square aspect cleanly by cropping top-biased head-and-shoulders framing
		var tex_sz: Vector2 = _portrait_tex.get_size()
		var dst_aspect: float = portrait_bg.size.x / maxf(portrait_bg.size.y, 1.0)
		var src_w := minf(tex_sz.x, tex_sz.y * dst_aspect) * (0.92 if is_selected else 0.88)
		var src_h := src_w / dst_aspect
		var src_rect := Rect2(Vector2((tex_sz.x - src_w) * 0.5, 0.0), Vector2(src_w, src_h))
		draw_texture_rect_region(_portrait_tex, portrait_bg, src_rect, tint)
	else:
		draw_rect(portrait_bg, Color(0.26, 0.265, 0.27, 1.0), true)
		_draw_monochrome_portrait(portrait_bg)

	# A continuous feather blends the photograph into the dark name panel.
	var start := portrait_bg.position
	var down := Vector2(0.0, inner.size.y)
	var across := Vector2(42.0 if is_selected else 100.0, 0.0)
	var shade := Color(0.075, 0.08, 0.09)
	var clear := Color(shade, 0.0)
	if not is_selected:
		draw_rect(Rect2(start, Vector2(25.0, inner.size.y)), shade)
		start.x += 25.0
		across.x -= 25.0
	draw_polygon(PackedVector2Array([start, start + across, start + across + down, start + down]),
			PackedColorArray([shade, clear, clear, shade]))
	var emulsion := ChalkIcons.paper_texture(inner.size, ChalkIcons.Stock.PRINT, portrait_style)
	draw_texture(emulsion, inner.position)

	if is_selected:
		draw_rect(Rect2(inner.position, Vector2(3.0, 44.0)), Color("de8844"))
	draw_string(get_theme_font("font", "SmallNumerals"), inner.end - Vector2(21, 7), str(hotkey_index),
		HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size", "SmallNumerals"), ChalkIcons.PAPER)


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
