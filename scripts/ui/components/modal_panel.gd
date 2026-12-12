class_name ModalPanel
extends Control

## Day and exploration dialogs own one pause each. Audio stays live.
## The overnight/epilogue flow owns its own pause state and is separate.
@export var pause_world := true
## These lists are repopulated on open. Keep scene-owned children and remove
## generated hit targets together with their callbacks when the panel closes.
@export var transient_lists: Array[Container] = []
var _is_open := false


func _open_modal() -> void:
	if _is_open:
		return
	_is_open = true
	show()
	if pause_world:
		GameState.push_modal_pause()


func close_panel() -> void:
	if not _is_open:
		return
	_is_open = false
	hide()
	for container in transient_lists:
		DynamicControls.clear(container)
	if pause_world:
		GameState.pop_modal_pause()


func is_panel_open() -> bool:
	return _is_open


func _exit_tree() -> void:
	if _is_open and pause_world:
		_is_open = false
		GameState.pop_modal_pause()
