class_name NewRunDialog
extends ModalPanel

## Duration selector plus a non-saving trial in the outbreak campaign.

signal new_run_mode_selected(target_days: int)
signal drill_requested()


func _ready() -> void:
	hide()
	%CancelButton.pressed.connect(close_panel)
	%StartStandard.pressed.connect(_start.bind(ShelterConstants.DEFAULT_CEASEFIRE_DAYS))
	%StartQuick.pressed.connect(_start.bind(ShelterConstants.QUICK_CEASEFIRE_DAYS))
	%StartDrill.pressed.connect(_start_drill)
	if DisplayServer.is_touchscreen_available():
		for button: Button in [%StartStandard, %StartQuick, %StartDrill, %CancelButton]:
			button.custom_minimum_size.y = 48


func _start_drill() -> void:
	close_panel()
	drill_requested.emit()


func _start(days: int) -> void:
	close_panel()
	new_run_mode_selected.emit(days)


func open_panel() -> void:
	if GameState.run_state and GameState.run_state.outbreak:
		var page := $Center/ModalShell/Card/Content
		page.get_node("Drill").show()
		page.get_node("Divider3").show()
		page.get_node("Title").text = "北岭县 · 失序"
		page.get_node("Description").text = "守住三号楼，等北桥通车。白天也有感染者搜楼，奔跑和施工会把它们引来。"
		page.get_node("Standard/Description/Details").text = "第 5 至 9 天有寒潮。白天修门，入夜安排放哨和拾荒。"
		page.get_node("Quick/Description/Details").text = "第 3 天就有邻居来敲门。别把访客和撞门的感染者弄混了。"
	_open_modal()
