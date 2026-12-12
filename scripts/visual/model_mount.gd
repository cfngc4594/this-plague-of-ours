@tool
class_name ModelMount
extends Node3D

## Soft reference so a missing GLB can still use its procedural fallback.
## The editor preview has no owner and is never serialized into the scene.
@export_file("*.glb") var model_path: String:
	set(value):
		model_path = value
		if Engine.is_editor_hint() and is_node_ready():
			instantiate_model()

## Fixed decorative props need no gameplay setup.
@export var load_on_ready := false
@export var cast_shadows := true

var _model_root: Node3D


func _ready() -> void:
	# A generated lamp can be configured before it enters the scene tree.
	# Other authored children (anchors, animation tracks) can coexist here.
	if (Engine.is_editor_hint() or load_on_ready) and not is_instance_valid(_model_root):
		instantiate_model()


func get_model() -> Node3D:
	return _model_root


func instantiate_model(variant_path: String = "", colors: Dictionary = {}) -> Node3D:
	var path := model_path if variant_path.is_empty() else variant_path
	var model: Node3D
	if not path.is_empty():
		model = ModelLibrary.instantiate_model(path, false, colors, cast_shadows)
	_set_model(model)
	return _model_root


## Replace only the model installed by this mount, keeping authored children.
func _set_model(model: Node3D) -> void:
	if is_instance_valid(_model_root):
		remove_child(_model_root)
		_model_root.queue_free()
	_model_root = model
	if _model_root != null:
		add_child(_model_root)
