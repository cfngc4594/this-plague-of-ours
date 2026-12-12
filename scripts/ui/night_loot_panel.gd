class_name NightLootPanel
extends ModalPanel

const SLOT := preload("res://scenes/ui/components/backpack_slot.tscn")
const ROW := preload("res://scenes/ui/components/night_loot_row.tscn")

## Two-column chalkboard Night Scavenging Loot & Finite-Slot Backpack modal.
## Uses fully responsive container flow so 1280x720 and HiDPI screens never clip slots or buttons.

var _backpack_only: bool = false
var _container_id: StringName = &""
var _container_title: String = ""
var _selected_inspect_item: StringName = &""

@onready var _header_lbl: Label = %HeaderLabel
@onready var _left_title_lbl: Label = %LeftTitleLabel
@onready var _left_sub_lbl: Label = %LeftSubtitleLabel
@onready var _left_content_vbox: VBoxContainer = %LeftContentList
@onready var _right_title_lbl: Label = %RightTitleLabel
@onready var _right_sub_lbl: Label = %RightSubtitleLabel
@onready var _right_flow: HFlowContainer = %RightFlow
@onready var _feedback_lbl: Label = %FeedbackLabel
@onready var _take_all_btn: Button = %TakeAllButton
@onready var _exit_btn: Button = %ExitButton


func _ready() -> void:
	hide()
	_exit_btn.pressed.connect(close_panel)
	_take_all_btn.pressed.connect(_on_take_all)


func open_for_container(container_id: StringName, title: String) -> void:
	_backpack_only = false
	_container_id = container_id
	_container_title = title
	_feedback_lbl.text = ""
	GameState.inspected_container_id = container_id
	_open_modal()
	_refresh_all()


func open_backpack_only() -> void:
	_backpack_only = true
	_container_id = &""
	_container_title = ""
	_feedback_lbl.text = ""
	GameState.inspected_container_id = &""
	_open_modal()
	_refresh_all()


func close_panel() -> void:
	if not _is_open:
		return
	var closed_cid: StringName = _container_id
	_container_id = &""
	GameState.inspected_container_id = &""
	super.close_panel()

	if closed_cid != &"":
		var bundle: Node = GameState.get_interactable(StringName("loot_%s" % String(closed_cid)))
		if bundle is LootBundle:
			(bundle as LootBundle).check_empty_cleanup()


func _refresh_all() -> void:
	var bp: BackpackInventory = GameState.night_backpack
	var used: int = bp.get_used_slots() if bp != null else 0
	var cap: int = bp.capacity if bp != null else ShelterConstants.DEFAULT_BACKPACK_SLOTS

	if _backpack_only:
		_header_lbl.text = "BACKPACK  ·  随身背包"
		_left_title_lbl.text = "物品详情"
		_left_sub_lbl.text = "点击右侧背包格查看物品说明与堆叠上限。"
		_right_title_lbl.text = "随身背包  （已用 %d / %d 格）" % [used, cap]
		_right_sub_lbl.text = "撤离回家后，背包内所有物资与工具将自动汇入庇护所公共仓库。"
		_take_all_btn.visible = false
	else:
		_header_lbl.text = "SCAVENGE  ·  夜间搜刮"
		_left_title_lbl.text = "容器物资 · %s" % _container_title
		_left_sub_lbl.text = "点击装入背包；留在这里的物资会持久保留，下次夜晚仍可来取。"
		_right_title_lbl.text = "随身背包  （已用 %d / %d 格）" % [used, cap]
		_right_sub_lbl.text = "点击任意背包格可将 1 件物品放回容器，腾出格子做取舍。"
		_take_all_btn.visible = true

	_rebuild_left_column()
	_rebuild_backpack_grid()


func _rebuild_left_column() -> void:
	DynamicControls.clear(_left_content_vbox)

	if _backpack_only:
		_render_inspect_details()
		return

	if GameState.run_state == null:
		return
	var loot: Dictionary = GameState.run_state.get_world_container_loot(_container_id, GameState.active_location_id)
	var has_any: bool = false

	for iid in ItemDatabase.ITEM_ORDER:
		var amt: int = int(loot.get(String(iid), 0))
		if amt <= 0:
			continue
		has_any = true
		var row := ROW.instantiate() as ItemRow
		var room := GameState.night_backpack != null and GameState.night_backpack.get_max_addable(iid) > 0
		row.show_stack(iid, amt, _take_one.bind(iid), room, "背包已满")
		_left_content_vbox.add_child(row)

	if not has_any:
		var empty := Label.new()
		empty.text = "容器目前为空（可点击右侧背包格将物品暂存于此）。"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_size_override("font_size", 13)
		empty.add_theme_color_override("font_color", Color(0.62, 0.62, 0.60))
		_left_content_vbox.add_child(empty)

	_take_all_btn.disabled = not has_any


func _render_inspect_details() -> void:
	var bp: BackpackInventory = GameState.night_backpack
	if bp == null or bp.slots.is_empty():
		var empty := Label.new()
		empty.text = "背包目前空空如也。快去搜刮这栋建筑里的柜子与废墟吧！"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_size_override("font_size", 13)
		empty.add_theme_color_override("font_color", Color(0.72, 0.72, 0.70))
		_left_content_vbox.add_child(empty)
		return

	if _selected_inspect_item == &"" or not bp.has_item(_selected_inspect_item):
		_selected_inspect_item = bp.slots[0]["item_id"]

	var info: Dictionary = ItemDatabase.get_item(_selected_inspect_item)
	var title := Label.new()
	title.text = "%s（随身携带 x%d · 每格上限 %d）" % [
		info.get("name", String(_selected_inspect_item)),
		bp.get_item_count(_selected_inspect_item),
		ItemDatabase.get_max_stack(_selected_inspect_item),
	]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.96, 0.95, 0.91))
	_left_content_vbox.add_child(title)

	var desc := Label.new()
	desc.text = String(info.get("description", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.84, 0.83, 0.80))
	_left_content_vbox.add_child(desc)


func _take_one(item_id: StringName) -> void:
	var moved := GameState.transfer_container_to_backpack(_container_id, item_id, 1)
	if moved <= 0:
		_feedback_lbl.text = "背包空间不足！请点击右侧背包格将不需要的物品放回容器。"
	else:
		_feedback_lbl.text = "已将 %s x1 装入背包。" % ItemDatabase.get_item_name(item_id)
	_refresh_all()


func _rebuild_backpack_grid() -> void:
	DynamicControls.clear(_right_flow)

	var bp: BackpackInventory = GameState.night_backpack
	if bp == null:
		return

	for i in range(bp.capacity):
		var tile := SLOT.instantiate() as BackpackSlot
		if i < bp.slots.size():
			tile.configure(i, bp.slots[i], _selected_inspect_item if _backpack_only else &"")
			tile.clicked.connect(_on_slot_clicked)
		_right_flow.add_child(tile)


func _on_slot_clicked(index: int) -> void:
	var item_id: StringName = GameState.night_backpack.slots[index]["item_id"]
	if _backpack_only:
		_selected_inspect_item = item_id
	else:
		var dropped := GameState.transfer_backpack_slot_to_container(_container_id, index, 1)
		if dropped > 0:
			_feedback_lbl.text = "已将 %s x1 放回容器，腾出了空间。" % ItemDatabase.get_item_name(item_id)
	_refresh_all()


func _on_take_all() -> void:
	var moved: int = GameState.transfer_all_container_to_backpack(_container_id)
	var still_left: bool = GameState.run_state != null and GameState.run_state.has_world_container_loot(_container_id, GameState.active_location_id)
	if still_left:
		_feedback_lbl.text = "已尽力装入 %d 件物品，但背包已满！可放回部分物品再做取舍。" % moved
		_refresh_all()
	else:
		close_panel()
