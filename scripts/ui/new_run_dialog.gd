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
	_open_modal()
