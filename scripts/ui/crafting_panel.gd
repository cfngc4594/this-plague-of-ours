class_name CraftingPanel
extends ModalPanel

const CraftingPortrait = preload("res://scripts/ui/components/crafting_portrait.gd")
const TILE := preload("res://scenes/ui/components/recipe_tile.tscn")
const INGREDIENT := preload("res://scenes/ui/components/ingredient_badge.tscn")
const ItemIcon = preload("res://scripts/ui/components/item_icon.gd")

## Chalkboard crafting & cooking modal modeled on ref_03_workshop_ui.jpg.
## - Fully responsive container flow (zero overflow/clipping across 1280x720 and HiDPI)
## - Supports `- / 数量 / +` batch quantity selection for non-facility recipes
##   (tools, fuel, cooking), automatically clamped by current stock limits;
##   placeable facilities (Bed / Crude Stove) remain single-build (x1).

signal craft_requested(station_id: StringName, recipe_id: StringName, quantity: int)

var _station_type: StringName = &"workshop"
var _station_id: StringName = &""
var _selected_recipe_id: StringName = &""
var _selected_quantity: int = 1
var _max_craftable: int = 0
var _has_free_build_slot: bool = true

@onready var _header_lbl: Label = %HeaderLabel
@onready var _prompt_lbl: Label = %PromptLabel
@onready var _cat_vbox: VBoxContainer = %Categories
@onready var _recipe_title_lbl: Label = %RecipeTitleLabel
@onready var _owned_lbl: Label = %OwnedLabel
@onready var _large_icon: ItemIcon = %LargeIcon
@onready var _desc_lbl: Label = %DescriptionLabel
@onready var _ingredients_row: HFlowContainer = %IngredientsRow
@onready var _batch_row: HBoxContainer = %BatchRow
@onready var _qty_minus_btn: Button = %QuantityMinusButton
@onready var _qty_value_lbl: Label = %QuantityValueLabel
@onready var _qty_plus_btn: Button = %QuantityPlusButton
@onready var _qty_max_lbl: Label = %QuantityMaxLabel
@onready var _result_note_lbl: Label = %ResultNoteLabel
@onready var _duration_lbl: Label = %DurationLabel
@onready var _make_btn: Button = %MakeButton
@onready var _portrait_tag: CraftingPortrait = %PortraitTag


func _ready() -> void:
	hide()
	_qty_minus_btn.pressed.connect(func() -> void: set_batch_quantity(_selected_quantity - 1))
	_qty_plus_btn.pressed.connect(func() -> void: set_batch_quantity(_selected_quantity + 1))
	%ExitButton.pressed.connect(close_panel)
	_make_btn.pressed.connect(_on_make_pressed)


func open_for_station(station_type: StringName, station_id: StringName, has_free_slot: bool) -> void:
	_station_type = station_type
	_station_id = station_id
	_has_free_build_slot = has_free_slot
	_selected_quantity = 1

	_open_modal()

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
	DynamicControls.clear(_cat_vbox)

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
			var tile := TILE.instantiate() as ItemTile
			row.add_child(tile)
			tile.configure(rid, r["icon"], r["name"], rid == _selected_recipe_id, affordable)
			tile.clicked.connect(_select_recipe)


func _select_recipe(id: StringName) -> void:
	_selected_recipe_id = id
	_selected_quantity = 1
	_refresh_all()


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
	DynamicControls.clear(_ingredients_row)

	var ingredients: Dictionary = RecipeDatabase.scale_item_dict(r["ingredients"], _selected_quantity)
	var can_afford: bool = true
	for k in ingredients.keys():
		var iid := StringName(k)
		var need: int = int(ingredients[k])
		var have: int = GameState.run_state.get_item_count(iid)
		var badge := INGREDIENT.instantiate() as Control
		_ingredients_row.add_child(badge)
		badge.get_node("Icon").set_icon(iid)
		badge.get_node("ItemName").text = ItemDatabase.get_item_name(iid)
		var quantity: Label = badge.get_node("Quantity")
		quantity.text = "%d/%d" % [have, need]
		if have < need:
			can_afford = false
			quantity.add_theme_color_override("font_color", ShelterConstants.COLOR_DANGER_RED)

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
