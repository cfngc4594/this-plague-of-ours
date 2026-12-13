class_name NewRunDialog
extends ModalPanel

## Compact chalkboard campaign duration selector when starting a new run:
## - Standard Campaign (12 Days to Ceasefire, default)
## - Quick Experience (6 Days to Ceasefire)

signal new_run_mode_selected(target_days: int)


func _ready() -> void:
	hide()
	%CancelButton.pressed.connect(close_panel)
	%StartStandard.pressed.connect(_start.bind(ShelterConstants.DEFAULT_CEASEFIRE_DAYS))
	%StartQuick.pressed.connect(_start.bind(ShelterConstants.QUICK_CEASEFIRE_DAYS))


func _start(days: int) -> void:
	close_panel()
	new_run_mode_selected.emit(days)


func open_panel() -> void:
	if GameState.run_state and GameState.run_state.outbreak:
		var page := $Center/ModalShell/Card/Content
		page.get_node("Title").text = "北岭县 · 失序"
		page.get_node("Description").text = "守住三号楼，等北桥通车。白天也有感染者搜楼，奔跑和施工会把它们引来。"
		page.get_node("Standard/Description/Details").text = "寒潮在第 5 到第 9 天。白天加固单元门，入夜安排人放哨，再去老厂区找吃的。"
		page.get_node("Quick/Description/Details").text = "第 3 天就有邻居来敲门。别把访客和撞门的感染者弄混了。"
	_open_modal()
