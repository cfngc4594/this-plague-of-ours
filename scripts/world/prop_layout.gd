@tool
class_name PropLayout
extends Node3D

## Area-specific PackedScenes. Only the live GameplayArea applies progress,
## registers interactions or subscribes to signals. Previews are unowned.
@export var door_scene: PackedScene
@export var cabinet_scene: PackedScene
@export var rubble_scene: PackedScene
@export var alcove_scene: PackedScene
@export var breach_scene: PackedScene
@export var exit_scene: PackedScene
@export var letter_scene: PackedScene

var _preview: Node3D


func preview_layout(layout: Dictionary) -> void:
	if not Engine.is_editor_hint():
		return
	if is_instance_valid(_preview):
		remove_child(_preview)
		_preview.queue_free()
	_preview = Node3D.new()
	_preview.name = "LayoutPreview"
	add_child(_preview)
	var shelter := layout.is_empty()
	var levels: Array = ShelterLayoutConfig.FLOOR_LEVELS if shelter else layout.floor_levels
	var walls: Array = ShelterLayoutConfig.get_partition_walls() if shelter else layout.partition_walls
	var props: Array = ShelterLayoutConfig.get_prop_interactables() if shelter else layout.props
	for wall in walls:
		if not wall.get("has_door", false):
			continue
		var door := _place(door_scene, Vector3(wall.x, levels[wall.floor], 0))
		var hinge: Node3D = door.get_node("Visual/DoorHingePivot")
		var locked := bool(wall.get("starts_locked", false))
		hinge.get_node("LockVisual").visible = locked
		if not locked and wall.get("starts_open", false):
			hinge.transform = door_pose(hinge.transform, wall.x, 1.0)
	for p in props:
		var pos := prop_position(p, levels)
		match p.type:
			"rubble":
				var rubble := _place(rubble_scene, pos)
				var mount: ModelMount = rubble.get_node("Visual/DebrisCluster/ModelMount")
				var model := mount.get_model()
				if model:
					orient_rubble(model, p.id)
			"cabinet":
				var cabinet := _place(cabinet_scene, pos)
				var mount: ModelMount = cabinet.get_node("Visual/ModelMount")
				if p.get("model", "") != "":
					mount.model_path = county_container_path(p.model)
				elif is_medicine_cabinet(p.id, p.label):
					mount.model_path = cabinet.get("medicine_model")
				var model := mount.get_model()
				if model:
					orient_cabinet(model, p.id, p.get("starts_locked", false))
			"hiding_alcove":
				_place(alcove_scene, pos)
	if shelter and breach_scene:
		for b in ShelterLayoutConfig.get_wall_breaches():
			var pos := Vector3(b.x, levels[b.floor], b.get("z", -0.42))
			var breach := _place(breach_scene, pos)
			if b.get("side", 1.0) < 0.0:
				breach.rotation.y = PI
	if letter_scene and not shelter:
		var letter := CountyStories.get_letter(layout.id)
		if not letter.is_empty():
			_place(letter_scene, letter_position(letter, levels))
	if exit_scene:
		for zone in layout.get("exterior_zones", []):
			var signpost := _place(exit_scene, Vector3(zone.exit_x, 0, 0))
			if zone.exit_x < 0.0:
				signpost.scale.x = -1.0


func _place(scene: PackedScene, pos: Vector3) -> Node3D:
	var node := scene.instantiate() as Node3D
	node.position = pos
	_preview.add_child(node)
	return node


## Keep the initial orientation and deterministic per-ID variation identical
## in both the editor and live areas. No GameState or random number access.
static func letter_position(letter: Dictionary, levels: Array) -> Vector3:
	return Vector3(letter.x, levels[letter.floor], -0.64)


static func prop_position(config: Dictionary, levels: Array) -> Vector3:
	return Vector3(config.x, levels[config.floor] + config.get("height", 0.0), config.z)


## Swing the panel almost flat against the rear partition. The offset hinge
## allows the leaf to clear the jamb and leaves the closed transform intact.
static func door_pose(closed: Transform3D, wall_x: float, fraction: float) -> Transform3D:
	var side := 1.0 if wall_x > 0.0 else -1.0
	var pin := Vector3.RIGHT * side * (ShelterConstants.PARTITION_WALL_THICKNESS * 0.25 + 0.036)
	var turn := Basis(Vector3.UP, side * deg_to_rad(172.0) * fraction)
	return closed * Transform3D(turn, pin - turn * pin)


static func county_container_path(model: String) -> String:
	return "res://assets/models/county/%s.glb" % model


static func is_medicine_cabinet(id: StringName, label: String) -> bool:
	var key := String(id).to_lower()
	return label.contains("药") or key.contains("med") or key.contains("pharm") or key.contains("oc_")


static func orient_cabinet(model: Node3D, id: StringName, locked: bool) -> void:
	var seed_id := String(id).to_lower().hash()
	model.rotation.y = deg_to_rad(float(seed_id % 21) - 10.0)
	model.scale = Vector3(0.88 + 0.045 * (seed_id % 4), 0.88 + 0.05 * (seed_id % 5), 1.0)
	var padlock := model.find_child("LockVisual", true, false) as Node3D
	if padlock:
		padlock.visible = locked


static func orient_rubble(model: Node3D, id: StringName) -> void:
	model.rotation.y = float(absi(String(id).hash()) % 360) * (PI / 180.0)
