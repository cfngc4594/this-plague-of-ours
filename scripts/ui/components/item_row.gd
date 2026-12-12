class_name ItemRow
extends PanelContainer

## Shared structure, one action per row. Inherited scenes keep each panel's
## original spacing, button dimensions, typography and icon scale.
func configure(item: StringName, caption: String, callback: Callable, label := "", enabled := true) -> void:
	%Icon.set_icon(item)
	%Count.text = caption
	if not label.is_empty():
		%Add.text = label
	%Add.disabled = not enabled
	%Add.pressed.connect(callback)


func show_stack(item: StringName, count: int, callback: Callable, available: bool, full_label: String) -> void:
	var caption := "%s x%d  (%d/格)" % [ItemDatabase.get_item_name(item), count, ItemDatabase.get_max_stack(item)]
	configure(item, caption, callback, "" if available else full_label, available)
