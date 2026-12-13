extends BoxContainer

signal pack_requested(item_id: StringName)
signal unpack_requested(slot_index: int)

const SLOT := preload("res://scenes/ui/components/backpack_slot.tscn")
const ROW: PackedScene = preload("res://scenes/ui/overnight/warehouse_row.tscn")


func clear_rows() -> void:
	DynamicControls.clear(%Items)
	DynamicControls.clear(%Slots)


# A larger type scale puts more supplies below the fold. Only reset on
# entry, so repeated transfers don't send the player back to the first row.
func reset_scroll() -> void:
	$Warehouse/Scroll.scroll_vertical = 0
	$Backpack/Scroll.scroll_vertical = 0


func refresh(run: RunState, backpack: BackpackInventory, feedback: String) -> void:
	var cap := backpack.capacity
	%BackpackTitle.text = "随身背包    %d / %d 格" % [backpack.get_used_slots(), cap]
	%Feedback.text = feedback
	var has_stock: bool = false
	if run != null:
		var ordered: Array[StringName] = []
		for iid in ItemDatabase.ITEM_ORDER:
			if ItemDatabase.is_tool_item(iid):
				ordered.append(iid)
		for iid in ItemDatabase.ITEM_ORDER:
			if not ItemDatabase.is_tool_item(iid):
				ordered.append(iid)

		for iid in ordered:
			if ItemDatabase.get_item(iid).get("home_equipment", false):
				continue
			var cnt: int = run.get_item_count(iid)
			if cnt <= 0:
				continue
			has_stock = true
			var row := ROW.instantiate() as ItemRow
			%Items.add_child(row)
			if ItemDatabase.is_tool_item(iid):
				row.get_node("%Icon").ink = ChalkIcons.ACCENT
			row.show_stack(iid, cnt, pack_requested.emit.bind(iid), backpack.get_max_addable(iid) > 0, "已满")

	if not has_stock:
		var empty_w := Label.new()
		empty_w.text = "仓库中已无剩余可带物资。"
		empty_w.theme_type_variation = &"Body"
		%Items.add_child(empty_w)

	for i in range(cap):
		var slot := SLOT.instantiate() as BackpackSlot
		if i < backpack.slots.size():
			slot.configure(i, backpack.slots[i])
			slot.clicked.connect(unpack_requested.emit)
		%Slots.add_child(slot)
