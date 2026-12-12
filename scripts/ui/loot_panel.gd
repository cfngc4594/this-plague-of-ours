class_name LootPanel
extends ModalPanel

const ROW := preload("res://scenes/ui/components/item_row.tscn")

## Chalkboard-styled daytime scavenge/loot container modal.
## Uses responsive container flow so items and buttons never clip or misalign.

var _container_id: StringName = &""
var _title_text: String = ""

@onready var _title_lbl: Label = %Title
@onready var _rows_vbox: VBoxContainer = %RowsList
@onready var _empty_lbl: Label = %EmptyLabel
@onready var _take_all_btn: Button = %TakeAllButton


func _ready() -> void:
	hide()
	%ExitButton.pressed.connect(close_panel)
	_take_all_btn.pressed.connect(_on_take_all)


func open_for_container(container_id: StringName, title: String) -> void:
	_container_id = container_id
	_title_text = title
	_open_modal()
	_rebuild_rows()


func close_panel() -> void:
	if not _is_open:
		return
	_container_id = &""
	super.close_panel()


func _rebuild_rows() -> void:
	_title_lbl.text = "搜刮物资 · %s" % _title_text
	DynamicControls.clear(_rows_vbox)

	if GameState.run_state == null:
		return
	var loot: Dictionary = GameState.run_state.get_container_loot(_container_id)
	var has_any: bool = false

	for iid in ItemDatabase.ITEM_ORDER:
		var k: String = String(iid)
		var amt: int = int(loot.get(k, 0))
		if amt <= 0:
			continue
		has_any = true
		var row := ROW.instantiate() as ItemRow
		row.configure(iid, "%s   x%d" % [ItemDatabase.get_item_name(iid), amt], _take_one.bind(iid))
		_rows_vbox.add_child(row)

	_empty_lbl.visible = not has_any
	_take_all_btn.disabled = not has_any


func _take_one(item_id: StringName) -> void:
	GameState.take_item_from_container(_container_id, item_id, 1)
	_rebuild_rows()
	if GameState.run_state == null or not GameState.run_state.has_container_loot(_container_id):
		close_panel()


func _on_take_all() -> void:
	GameState.take_all_from_container(_container_id)
	close_panel()
