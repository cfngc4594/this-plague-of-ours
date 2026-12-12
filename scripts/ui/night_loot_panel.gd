class_name NightLootPanel
extends ModalPanel

const ItemIcon = preload("res://scripts/ui/components/item_icon.gd")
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

	%HeadingIcon.set_icon(&"backpack" if _backpack_only else &"cabinet")
	_right_title_lbl.text = "随身背包  ·  已用 %d / %d 格" % [used, cap]
	if _backpack_only:
		_header_lbl.text = "随身背包"
		_left_title_lbl.text = "物品详情"
		_left_sub_lbl.text = "选择背包里的物品，查看用途和每格上限。"
		_right_sub_lbl.text = "回家后，背包里的物资和工具会自动存入公共仓库。"
		_take_all_btn.visible = false
	else:
		_header_lbl.text = "夜间搜刮"
		_left_title_lbl.text = _container_title
		_left_sub_lbl.text = "没拿完的物资，下次还可以来取。"
		_right_sub_lbl.text = "点击背包格，将一件物品放回容器。"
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
		empty.theme_type_variation = &"Body"
		_left_content_vbox.add_child(empty)

	_take_all_btn.disabled = not has_any


func _render_inspect_details() -> void:
	var bp: BackpackInventory = GameState.night_backpack
	if bp == null or bp.slots.is_empty():
		var empty := Label.new()
		empty.text = "背包目前空空如也。快去搜刮这栋建筑里的柜子与废墟吧！"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.theme_type_variation = &"Body"
		_left_content_vbox.add_child(empty)
		return

	if _selected_inspect_item == &"" or not bp.has_item(_selected_inspect_item):
		_selected_inspect_item = bp.slots[0]["item_id"]

	var info: Dictionary = ItemDatabase.get_item(_selected_inspect_item)
	var title := Label.new()
	title.text = "%s  ×%d" % [info.get("name", String(_selected_inspect_item)), bp.get_item_count(_selected_inspect_item)]
	title.theme_type_variation = &"SectionTitle"
	_left_content_vbox.add_child(title)

	var detail := HBoxContainer.new()
	detail.add_theme_constant_override("separation", 14)
	_left_content_vbox.add_child(detail)
	var icon := ItemIcon.new()
	icon.custom_minimum_size = Vector2(102, 98)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.brackets = true
	icon.radius = 33.0
	icon.set_icon(_selected_inspect_item)
	detail.add_child(icon)

	var desc := Label.new()
	desc.text = String(info.get("description", ""))
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.theme_type_variation = &"Body"
	detail.add_child(desc)


func _take_one(item_id: StringName) -> void:
	var moved := GameState.transfer_container_to_backpack(_container_id, item_id, 1)
	if moved <= 0:
		_show_feedback("背包已满，腾出一格后再试。", ChalkIcons.ACCENT)
	else:
		_show_feedback("已装入 %s ×1。" % ItemDatabase.get_item_name(item_id))
	_refresh_all()


func _show_feedback(message: String, ink := ChalkIcons.GOOD) -> void:
	_feedback_lbl.add_theme_color_override("font_color", ink)
	_feedback_lbl.text = message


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
			_show_feedback("已放回 %s ×1。" % ItemDatabase.get_item_name(item_id))
	_refresh_all()


func _on_take_all() -> void:
	var moved: int = GameState.transfer_all_container_to_backpack(_container_id)
	var still_left: bool = GameState.run_state != null and GameState.run_state.has_world_container_loot(_container_id, GameState.active_location_id)
	if still_left:
		_show_feedback("已装入 %d 件物品，背包已满。" % moved, ChalkIcons.ACCENT)
		_refresh_all()
	else:
		close_panel()
