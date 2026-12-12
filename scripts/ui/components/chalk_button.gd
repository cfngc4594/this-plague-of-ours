extends Button

## Shared by scene buttons and item rows created on demand.
func _init() -> void:
	pressed.connect(ChalkIcons.play_ui_click)
