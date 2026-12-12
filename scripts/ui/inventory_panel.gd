class_name InventoryPanel
extends ModalPanel

const TILE := preload("res://scenes/ui/components/item_tile.tscn")
const ItemIcon = preload("res://scripts/ui/components/item_icon.gd")

## Browse the shared stock and choose the resident to receive an item.
## Uses responsive container flow so all 12 items & consumable details fit cleanly at 1280x720+.

var _selected_item_id: StringName = &""
var _target_survivor_id: StringName = &""

@onready var _grid_vbox: VBoxContainer = %StockGroups
@onready var _detail_title: Label = %DetailTitle
@onready var _detail_count: Label = %DetailCount
@onready var _detail_desc: Label = %DetailDescription
@onready var _detail_icon: ItemIcon = %DetailIcon
@onready var _survivor_btn_row: HFlowContainer = %SurvivorButtonRow
@onready var _survivor_stat_lbl: Label = %SurvivorStatusLabel
@onready var _feedback_lbl: Label = %FeedbackLabel
@onready var _use_btn: Button = %UseButton


func _ready() -> void:
	hide()
	%ExitButton.pressed.connect(close_panel)
	_use_btn.pressed.connect(_on_use_pressed)


func open_panel() -> void:
	_open_modal()
	_target_survivor_id = GameState.selected_survivor_id
	_feedback_lbl.text = ""
	_select_first_available_if_needed()
	_refresh_all()


func _select_first_available_if_needed() -> void:
	if GameState.run_state == null:
		return
	if _selected_item_id != &"" and GameState.run_state.get_item_count(_selected_item_id) > 0:
		return
	for iid in ItemDatabase.ITEM_ORDER:
		if GameState.run_state.get_item_count(iid) > 0:
			_selected_item_id = iid
			return
	_selected_item_id = ItemDatabase.ITEM_ORDER[0]


func _refresh_all() -> void:
	_rebuild_grid()
	_rebuild_survivor_row()
	_refresh_detail()


func _rebuild_grid() -> void:
	DynamicControls.clear(_grid_vbox)
	if GameState.run_state == null:
		return

	for cat in ItemDatabase.CATEGORY_ORDER:
		var cat_items: Array[StringName] = []
		for iid in ItemDatabase.ITEM_ORDER:
			var d: Dictionary = ItemDatabase.get_item(iid)
			if d.get("category", &"") == cat:
				cat_items.append(iid)
		if cat_items.is_empty():
			continue

		var cat_lbl := Label.new()
		cat_lbl.text = ItemDatabase.get_category_label(cat)
		cat_lbl.add_theme_font_size_override("font_size", 12)
		cat_lbl.add_theme_color_override("font_color", Color(0.75, 0.74, 0.71))
		_grid_vbox.add_child(cat_lbl)

		var row := HFlowContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 8)
		_grid_vbox.add_child(row)

		for iid in cat_items:
			var cnt: int = GameState.run_state.get_item_count(iid)
			var tile := TILE.instantiate() as ItemTile
			row.add_child(tile)
			tile.configure(iid, iid, "%s x%d" % [ItemDatabase.get_item_name(iid), cnt], iid == _selected_item_id, cnt > 0)
			tile.clicked.connect(_select_item)


func _select_item(id: StringName) -> void:
	_selected_item_id = id
	_feedback_lbl.text = ""
	_refresh_all()


func _rebuild_survivor_row() -> void:
	DynamicControls.clear(_survivor_btn_row)
	for s in GameState.get_all_survivors():
		if not (s is SurvivorAgent):
			continue
		var agent := s as SurvivorAgent
		var btn: Button = ChalkIcons.make_dark_button(agent.display_name, Vector2(100.0, 44.0))
		btn.icon = ModelLibrary.get_portrait_texture(agent.survivor_id)
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 34)
		btn.add_theme_constant_override("h_separation", 7)
		if agent.survivor_id == _target_survivor_id:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.24, 0.16, 0.08, 0.96)
			sb.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
			sb.set_border_width_all(2)
			btn.add_theme_stylebox_override("normal", sb)
			btn.add_theme_stylebox_override("hover", sb)
		btn.pressed.connect(func() -> void:
			_target_survivor_id = agent.survivor_id
			GameState.select_survivor(agent.survivor_id)
			_feedback_lbl.text = ""
			_rebuild_survivor_row()
			_refresh_detail()
		)
		_survivor_btn_row.add_child(btn)


func _refresh_detail() -> void:
	if GameState.run_state == null:
		return
	var data: Dictionary = ItemDatabase.get_item(_selected_item_id)
	var cnt: int = GameState.run_state.get_item_count(_selected_item_id)
	_detail_title.text = data.get("name", "未选择")
	_detail_count.text = "公共仓库库存: %d" % cnt
	_detail_desc.text = data.get("description", "")
	_detail_icon.set_icon(_selected_item_id)

	var st: SurvivorSurvivalState = GameState.run_state.get_survivor_state(_target_survivor_id)
	var snode: Node = GameState.get_survivor(_target_survivor_id)
	var sname: String = snode.display_name if is_instance_valid(snode) else ""
	if st != null:
		_survivor_stat_lbl.text = "%s  ·  %s  ·  %s  ·  %s" % [
			st.get_hunger_tier(), st.get_fatigue_tier(), st.get_health_tier(), st.get_mood_tier()
		]
	else:
		_survivor_stat_lbl.text = ""

	var consumable: bool = ItemDatabase.is_consumable(_selected_item_id)
	if consumable and cnt > 0:
		_use_btn.disabled = false
		_use_btn.text = "%s (%s)" % [data.get("use_verb", "使用"), sname]
	elif consumable:
		_use_btn.disabled = true
		_use_btn.text = "库存不足"
	else:
		_use_btn.disabled = true
		_use_btn.text = "非直接消耗品"


func _on_use_pressed() -> void:
	var res: Dictionary = GameState.use_item_on_survivor(_selected_item_id, _target_survivor_id)
	_feedback_lbl.text = res.get("summary", "")
	_refresh_all()
