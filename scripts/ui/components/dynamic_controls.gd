@tool
class_name DynamicControls
extends RefCounted

## Detach generated controls immediately so a second click or refresh in the
## same frame cannot hit the previous rows. Leave authored children intact.
static func clear(container: Node) -> void:
	for child in container.get_children():
		if child.owner == null:
			discard(child)


static func discard(widget: Node) -> void:
	if not is_instance_valid(widget):
		return
	var parent := widget.get_parent()
	if parent != null:
		parent.remove_child(widget)
	widget.queue_free()
