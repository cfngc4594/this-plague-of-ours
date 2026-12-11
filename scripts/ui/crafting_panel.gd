class_name CraftingPanel
extends Control

## Chalkboard crafting & cooking modal modeled on ref_03_workshop_ui.jpg.
## - Fully responsive container flow (zero overflow/clipping across 1280x720 and HiDPI)
## - Supports `- / 数量 / +` batch quantity selection for non-facility recipes
##   (tools, fuel, cooking), automatically clamped by current stock limits;
##   placeable facilities (Bed / Crude Stove) remain single-build (x1).

signal craft_requested(station_id: StringName, recipe_id: StringName, quantity: int)

var _is_open: bool = false
var _station_type: StringName = &"workshop"
var _station_id: StringName = &""
var _selected_recipe_id: StringName = &""
var _selected_quantity: int = 1
var _max_craftable: int = 0
var _has_free_build_slot: bool = true

var _modal_shell: VBoxContainer
var _header_lbl: Label
var _prompt_lbl: Label
var _cat_vbox: VBoxContainer
var _recipe_title_lbl: Label
var _owned_lbl: Label
var _large_icon: _LargeRecipeIcon
var _desc_lbl: Label
var _ingredients_row: HFlowContainer
var _batch_row: HBoxContainer
var _qty_minus_btn: Button
var _qty_value_lbl: Label
var _qty_plus_btn: Button
var _qty_max_lbl: Label
var _result_note_lbl: Label
var _duration_lbl: Label
var _make_btn: Button
var _portrait_tag: _PeekingPortrait


func setup() -> void:
	name = "CraftingPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.03, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_modal_shell = VBoxContainer.new()
	_modal_shell.custom_minimum_size = Vector2(960.0, 560.0)
	_modal_shell.add_theme_constant_override("separation", 10)
	_modal_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_modal_shell)

	# Top header row with survivor portrait tag & station title
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 14)
	header_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_modal_shell.add_child(header_row)

	_portrait_tag = _PeekingPortrait.new()
	_portrait_tag.custom_minimum_size = Vector2(92.0, 44.0)
	header_row.add_child(_portrait_tag)

	_header_lbl = Label.new()
	_header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_header_lbl.add_theme_font_size_override("font_size", 26)
	_header_lbl.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	header_row.add_child(_header_lbl)

	# Main two-card responsive split
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 18)
	_modal_shell.add_child(split)

	# Left chalkboard card (Scrollable Recipe Categories)
	var left_card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.5, 22, 16)
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.size_flags_stretch_ratio = 1.0
	left_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(left_card)

	var lvbox := VBoxContainer.new()
	lvbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lvbox.add_theme_constant_override("separation", 10)
	left_card.add_child(lvbox)

	_prompt_lbl = Label.new()
	_prompt_lbl.add_theme_font_size_override("font_size", 19)
	_prompt_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	lvbox.add_child(_prompt_lbl)

	var lscroll := ScrollContainer.new()
	lscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvbox.add_child(lscroll)

	_cat_vbox = VBoxContainer.new()
	_cat_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cat_vbox.add_theme_constant_override("separation", 12)
	lscroll.add_child(_cat_vbox)

	# Right Column: Recipe Details Card + Natural Action Buttons Footer
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.08
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 12)
	split.add_child(right_col)

	var right_card: PanelContainer = ChalkIcons.make_chalk_board_panel(6.5, 22, 16)
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_child(right_card)

	var rscroll := ScrollContainer.new()
	rscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_card.add_child(rscroll)

	var rvbox := VBoxContainer.new()
	rvbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvbox.add_theme_constant_override("separation", 8)
	rscroll.add_child(rvbox)

	_recipe_title_lbl = Label.new()
	_recipe_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_recipe_title_lbl.add_theme_font_size_override("font_size", 21)
	_recipe_title_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	rvbox.add_child(_recipe_title_lbl)

	_owned_lbl = Label.new()
	_owned_lbl.add_theme_font_size_override("font_size", 11)
	_owned_lbl.add_theme_color_override("font_color", Color(0.70, 0.69, 0.67))
	rvbox.add_child(_owned_lbl)

	var desc_row := HBoxContainer.new()
	desc_row.add_theme_constant_override("separation", 14)
	rvbox.add_child(desc_row)

	_large_icon = _LargeRecipeIcon.new()
	_large_icon.custom_minimum_size = Vector2(78.0, 74.0)
	desc_row.add_child(_large_icon)

	_desc_lbl = Label.new()
	_desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_lbl.add_theme_font_size_override("font_size", 13)
	_desc_lbl.add_theme_color_override("font_color", Color(0.90, 0.89, 0.86))
	desc_row.add_child(_desc_lbl)

	# Batch quantity selector row (visible ONLY for non-facility recipes!)
	_batch_row = HBoxContainer.new()
	_batch_row.add_theme_constant_override("separation", 8)
	_batch_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	rvbox.add_child(_batch_row)

	var batch_lbl := Label.new()
	batch_lbl.text = "制作份数："
	batch_lbl.add_theme_font_size_override("font_size", 13)
	batch_lbl.add_theme_color_override("font_color", Color(0.90, 0.89, 0.86))
	_batch_row.add_child(batch_lbl)

	_qty_minus_btn = ChalkIcons.make_dark_button("-", Vector2(32.0, 26.0))
	_qty_minus_btn.pressed.connect(func() -> void: set_batch_quantity(_selected_quantity - 1))
	_batch_row.add_child(_qty_minus_btn)

	_qty_value_lbl = Label.new()
	_qty_value_lbl.custom_minimum_size = Vector2(44.0, 26.0)
	_qty_value_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_qty_value_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_qty_value_lbl.add_theme_font_size_override("font_size", 15)
	_qty_value_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	_batch_row.add_child(_qty_value_lbl)

	_qty_plus_btn = ChalkIcons.make_dark_button("+", Vector2(32.0, 26.0))
	_qty_plus_btn.pressed.connect(func() -> void: set_batch_quantity(_selected_quantity + 1))
	_batch_row.add_child(_qty_plus_btn)

	_qty_max_lbl = Label.new()
	_qty_max_lbl.add_theme_font_size_override("font_size", 11)
	_qty_max_lbl.add_theme_color_override("font_color", Color(0.72, 0.71, 0.68))
	_batch_row.add_child(_qty_max_lbl)

	var need_hdr := Label.new()
	need_hdr.text = "所需材料  COMPONENTS WE NEED"
	need_hdr.add_theme_font_size_override("font_size", 12)
	need_hdr.add_theme_color_override("font_color", Color(0.86, 0.85, 0.82))
	rvbox.add_child(need_hdr)

	_ingredients_row = HFlowContainer.new()
	_ingredients_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ingredients_row.add_theme_constant_override("h_separation", 14)
	_ingredients_row.add_theme_constant_override("v_separation", 6)
	_ingredients_row.custom_minimum_size = Vector2(0.0, 60.0)
	rvbox.add_child(_ingredients_row)

	var dotted := _DottedDivider.new()
	dotted.custom_minimum_size = Vector2(0.0, 10.0)
	rvbox.add_child(dotted)

	_result_note_lbl = Label.new()
	_result_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_note_lbl.add_theme_font_size_override("font_size", 13)
	_result_note_lbl.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88))
	rvbox.add_child(_result_note_lbl)

	var time_row := HBoxContainer.new()
	rvbox.add_child(time_row)
	var time_key := Label.new()
	time_key.text = "预计耗时  HOW LONG"
	time_key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_key.add_theme_font_size_override("font_size", 14)
	time_key.add_theme_color_override("font_color", Color(0.88, 0.87, 0.84))
	time_row.add_child(time_key)

	_duration_lbl = Label.new()
	_duration_lbl.add_theme_font_size_override("font_size", 15)
	_duration_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
	time_row.add_child(_duration_lbl)

	# Bottom weathered paper buttons naturally in vertical flow
	var btn_row := HBoxContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 22)
	right_col.add_child(btn_row)

	var exit_btn: Button = ChalkIcons.make_paper_button("离开  EXIT", false, Vector2(146.0, 38.0))
	exit_btn.pressed.connect(close_panel)
	btn_row.add_child(exit_btn)

	_make_btn = ChalkIcons.make_paper_button("制作  MAKE", true, Vector2(188.0, 38.0))
	_make_btn.pressed.connect(_on_make_pressed)
	btn_row.add_child(_make_btn)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_responsive_size()


func _sync_responsive_size() -> void:
	if _modal_shell == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 10.0 or vp.y <= 10.0:
		return
	_modal_shell.custom_minimum_size = Vector2(
		clampf(vp.x - 72.0, 720.0, 980.0),
		clampf(vp.y - 56.0, 460.0, 600.0)
	)


func open_for_station(station_type: StringName, station_id: StringName, has_free_slot: bool) -> void:
	_station_type = station_type
	_station_id = station_id
	_has_free_build_slot = has_free_slot
	_selected_quantity = 1
	_sync_responsive_size()

	if not _is_open:
		_is_open = true
		visible = true
		GameState.push_modal_pause()

	if _station_type == &"stove":
		_header_lbl.text = "CRUDE STOVE  ·  简易炉灶"
		_prompt_lbl.text = "今天烹制点什么？"
	else:
		_header_lbl.text = "SIMPLE WORKSHOP  ·  简易工作台"
		_prompt_lbl.text = "我该做些什么？"

	var sel: Node = GameState.get_selected_survivor()
	if sel is SurvivorAgent:
		_portrait_tag.set_survivor((sel as SurvivorAgent).display_name, (sel as SurvivorAgent).portrait_style)

	var recipes: Array[Dictionary] = RecipeDatabase.get_recipes_for_station(_station_type)
	if not recipes.is_empty():
		_selected_recipe_id = recipes[0]["id"]
	_refresh_all()


func close_panel() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	GameState.pop_modal_pause()


func is_panel_open() -> bool:
	return _is_open


func get_selected_quantity() -> int:
	return _selected_quantity


func set_batch_quantity(new_qty: int) -> void:
	var r: Dictionary = RecipeDatabase.get_recipe(_selected_recipe_id)
	if r.is_empty() or r.get("result_type", &"") == &"facility":
		_selected_quantity = 1
	else:
		var upper: int = maxi(_max_craftable, 1)
		_selected_quantity = clampi(new_qty, 1, upper)
	_refresh_detail()


func _refresh_all() -> void:
	_rebuild_recipe_grid()
	_refresh_detail()


func _rebuild_recipe_grid() -> void:
	for c in _cat_vbox.get_children():
		c.queue_free()

	var categories: Array[Dictionary] = RecipeDatabase.get_categories_for_station(_station_type)
	var recipes: Array[Dictionary] = RecipeDatabase.get_recipes_for_station(_station_type)

	for cat in categories:
		var cat_id: StringName = cat["id"]
		var cat_recipes: Array[Dictionary] = []
		for r in recipes:
			if r["category"] == cat_id:
				cat_recipes.append(r)
		if cat_recipes.is_empty():
			continue

		var cat_lbl := Label.new()
		cat_lbl.text = cat["label"]
		cat_lbl.add_theme_font_size_override("font_size", 14)
		cat_lbl.add_theme_color_override("font_color", Color(0.84, 0.83, 0.80))
		_cat_vbox.add_child(cat_lbl)

		var row := HFlowContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 8)
		_cat_vbox.add_child(row)

		for r in cat_recipes:
			var rid: StringName = r["id"]
			var affordable: bool = GameState.run_state != null and GameState.run_state.has_items(r["ingredients"])
			var tile := _RecipeTile.new()
			tile.setup(rid, r["icon"], r["name"], rid == _selected_recipe_id, affordable)
			tile.clicked.connect(func(clicked_id: StringName) -> void:
				_selected_recipe_id = clicked_id
				_selected_quantity = 1
				_refresh_all()
			)
			row.add_child(tile)


func _refresh_detail() -> void:
	var r: Dictionary = RecipeDatabase.get_recipe(_selected_recipe_id)
	if r.is_empty() or GameState.run_state == null:
		return

	var is_facility: bool = (r["result_type"] == &"facility")
	_max_craftable = RecipeDatabase.get_max_craftable_batches(_selected_recipe_id, GameState.run_state)
	if is_facility:
		_selected_quantity = 1
	else:
		_selected_quantity = clampi(_selected_quantity, 1, maxi(_max_craftable, 1))

	_recipe_title_lbl.text = r["name"]
	if is_facility:
		var built_n: int = GameState.run_state.count_facilities(r["facility_type"])
		_owned_lbl.text = "庇护所已建: %d" % built_n
	else:
		var out: Dictionary = r.get("output", {})
		var first_key: StringName = StringName(out.keys()[0]) if not out.is_empty() else &""
		var owned_n: int = GameState.run_state.get_item_count(first_key) if first_key != &"" else 0
		_owned_lbl.text = "当前库存: %d" % owned_n

	_large_icon.set_icon(r["icon"])
	_desc_lbl.text = r["description"]

	# Toggle & update batch selector strictly for non-facility recipes
	_batch_row.visible = not is_facility
	if not is_facility:
		_qty_value_lbl.text = "x%d" % _selected_quantity
		_qty_minus_btn.disabled = (_selected_quantity <= 1)
		_qty_plus_btn.disabled = (_selected_quantity >= maxi(_max_craftable, 1))
		_qty_max_lbl.text = "（当前材料最多可做 %d 份）" % _max_craftable

	# Result note & duration dynamically scaled by batch quantity
	if is_facility or _selected_quantity <= 1:
		_result_note_lbl.text = r["result_note"]
		_duration_lbl.text = r["display_hours"]
	else:
		var out: Dictionary = r.get("output", {})
		var out_parts: Array[String] = []
		for ok in out.keys():
			out_parts.append("%s x%d" % [ItemDatabase.get_item_name(StringName(ok)), int(out[ok]) * _selected_quantity])
		_result_note_lbl.text = "连续制作 %d 份，完成后一次性入库：%s" % [_selected_quantity, "、".join(out_parts)]
		var base_h_str: String = String(r.get("display_hours", "0.5 h")).replace(" h", "")
		var total_h: float = float(base_h_str) * float(_selected_quantity)
		_duration_lbl.text = "%.1f h  (%s × %d)" % [total_h, r["display_hours"], _selected_quantity]

	# Scaled ingredient comparison tiles ("拥有 / 需求")
	for c in _ingredients_row.get_children():
		c.queue_free()

	var ingredients: Dictionary = RecipeDatabase.scale_item_dict(r["ingredients"], _selected_quantity)
	var can_afford: bool = true
	for k in ingredients.keys():
		var iid := StringName(k)
		var need: int = int(ingredients[k])
		var have: int = GameState.run_state.get_item_count(iid)
		if have < need:
			can_afford = false
		var ing_box := _IngredientBadge.new()
		ing_box.setup(iid, have, need)
		_ingredients_row.add_child(ing_box)

	if not can_afford or _max_craftable <= 0:
		_make_btn.disabled = true
		_make_btn.text = "材料不足"
	elif is_facility and not _has_free_build_slot:
		_make_btn.disabled = true
		_make_btn.text = "无可用地板空槽"
	else:
		_make_btn.disabled = false
		var q_tag: String = " x%d" % _selected_quantity if (not is_facility and _selected_quantity > 1) else ""
		if _station_type == &"stove":
			_make_btn.text = "烹饪%s  COOK" % q_tag
		elif is_facility:
			_make_btn.text = "摆放建造  BUILD"
		else:
			_make_btn.text = "制作%s  MAKE" % q_tag


func _on_make_pressed() -> void:
	var target_station: StringName = _station_id
	var target_recipe: StringName = _selected_recipe_id
	var target_qty: int = _selected_quantity
	close_panel()
	craft_requested.emit(target_station, target_recipe, target_qty)


class _LargeRecipeIcon extends Control:
	var _icon_id: StringName = &""
	func set_icon(p_id: StringName) -> void:
		_icon_id = p_id
		queue_redraw()
	func _draw() -> void:
		if _icon_id != &"":
			ChalkIcons.draw_icon(self, _icon_id, size * 0.5, 26.0, Color(0.96, 0.95, 0.92))


class _DottedDivider extends Control:
	func _draw() -> void:
		var y: float = size.y * 0.5
		var x: float = 0.0
		while x < size.x - 4.0:
			draw_circle(Vector2(x + 2.0, y), 1.3, Color(0.65, 0.65, 0.63, 0.55))
			x += 9.0


class _RecipeTile extends Control:
	signal clicked(recipe_id: StringName)

	var _recipe_id: StringName = &""
	var _icon_id: StringName = &""
	var _selected: bool = false
	var _affordable: bool = true
	var _hovered: bool = false

	func setup(p_id: StringName, p_icon: StringName, p_name: String, p_sel: bool, p_afford: bool) -> void:
		_recipe_id = p_id
		_icon_id = p_icon
		_selected = p_sel
		_affordable = p_afford
		custom_minimum_size = Vector2(78.0, 74.0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

		var lbl := Label.new()
		lbl.text = p_name
		lbl.position = Vector2(2.0, 54.0)
		lbl.size = Vector2(74.0, 18.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88) if p_afford else Color(0.54, 0.54, 0.52))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lbl)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				accept_event()
				clicked.emit(_recipe_id)

	func _draw() -> void:
		var r := Rect2(Vector2(3, 3), size - Vector2(6, 6))
		var b_col := ShelterConstants.COLOR_ACCENT_ORANGE if _selected else (Color(0.88, 0.87, 0.84, 0.85) if _hovered else Color(0.55, 0.55, 0.54, 0.45))
		ChalkIcons.draw_corner_brackets(self, r, b_col, 10.0, 2.2 if _selected else 1.5)
		var ic_col := Color(0.96, 0.95, 0.92) if _affordable else Color(0.52, 0.52, 0.50, 0.65)
		ChalkIcons.draw_icon(self, _icon_id, Vector2(size.x * 0.5, 29.0), 16.0, ic_col)


class _IngredientBadge extends Control:
	var _item_id: StringName = &""
	func setup(p_id: StringName, have: int, need: int) -> void:
		_item_id = p_id
		custom_minimum_size = Vector2(68.0, 58.0)

		var lbl := Label.new()
		lbl.text = "%d/%d" % [have, need]
		lbl.position = Vector2(0.0, 34.0)
		lbl.size = Vector2(68.0, 16.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.91) if have >= need else ShelterConstants.COLOR_DANGER_RED)
		add_child(lbl)

		var nm := Label.new()
		nm.text = ItemDatabase.get_item_name(p_id)
		nm.position = Vector2(0.0, 48.0)
		nm.size = Vector2(68.0, 14.0)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 10)
		nm.add_theme_color_override("font_color", Color(0.70, 0.69, 0.67))
		add_child(nm)

	func _draw() -> void:
		ChalkIcons.draw_icon(self, _item_id, Vector2(34.0, 17.0), 12.0, Color(0.95, 0.94, 0.91))


class _PeekingPortrait extends Control:
	var _name: String = ""
	var _style: int = 0
	var _lbl: Label

	func _ready() -> void:
		_lbl = Label.new()
		_lbl.position = Vector2(36.0, 12.0)
		_lbl.size = Vector2(54.0, 20.0)
		_lbl.add_theme_font_size_override("font_size", 12)
		_lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.91))
		add_child(_lbl)

	func set_survivor(p_name: String, p_style: int) -> void:
		_name = p_name
		_style = p_style
		if _lbl != null:
			_lbl.text = _name
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), ShelterConstants.COLOR_PAPER_WHITE, true)
		var inner := Rect2(Vector2.ZERO, size).grow(-3.5)
		draw_rect(inner, Color(0.14, 0.145, 0.16, 1.0), true)
		var cx: float = inner.position.x + 16.0
		var cy: float = inner.position.y + inner.size.y * 0.44
		draw_circle(Vector2(cx, cy), 8.5, Color(0.72, 0.72, 0.70))
		draw_rect(Rect2(Vector2(cx - 11.0, cy + 8.0), Vector2(22.0, 12.0)), Color(0.12, 0.12, 0.13))
