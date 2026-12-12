extends SceneTree

## Run with godot --headless --script res://tests/viewport_resize_test.gd
## Check layout timing separately from the native display driver's final blit.
const ModalShell := preload("res://scripts/ui/components/modal_shell.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var shell := ModalShell.new()
	viewport.add_child(shell)
	var initial := shell.custom_minimum_size
	# Several editor resize events can arrive before the next draw.
	viewport.size = Vector2i(880, 540)
	viewport.size = Vector2i(960, 600)
	if initial != shell.max_extent or shell.custom_minimum_size != initial:
		push_error("Modal must fit on entry and avoid relayout inside the resize signal")
		quit(1)
		return
	await process_frame
	if shell.custom_minimum_size != Vector2(viewport.size) - shell.margins:
		push_error("Modal did not fit the last viewport size")
		quit(1)
		return
	print("Viewport resize: deferred layout matches the last size")
	quit()
