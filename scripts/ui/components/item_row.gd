class_name ItemRow
extends PanelContainer

## One aligned ledger row shared by the shelter, barter, packing and night loot.
func configure(item: StringName, count: int, callback: Callable, label := "", enabled := true, trend := "") -> void:
	%Icon.set_icon(item)
	%ItemName.text = ItemDatabase.get_item_name(item) + trend
	%Count.text = "×%d" % count
	if not label.is_empty():
		%Add.text = label
	%Add.disabled = not enabled
	%Add.pressed.connect(callback)
	if count == 0:
		$Line.modulate.a = 0.65


func show_stack(item: StringName, count: int, callback: Callable, available: bool, full_label: String) -> void:
	%Stack.text = "每格 %d 件" % ItemDatabase.get_max_stack(item)
	%Stack.show()
	configure(item, count, callback, "" if available else full_label, available)
