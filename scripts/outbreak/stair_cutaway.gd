extends Node

## Briefly soften only the part of a foreground staircase that would
## obscure a turn or a close pursuit on the level behind it.
const STAIR_SHADER := preload("res://shaders/stair_cutaway.gdshader")
var _materials: Array[ShaderMaterial] = []
var _level: float
var _left: float
var _right: float
var _encounter := Vector4.ZERO


func setup(model: Node3D, x0: float, x1: float, y: float) -> void:
	_level = y
	_left = minf(x0, x1) - 0.8
	_right = maxf(x0, x1) + 0.8
	# Each surface is already local to this flight in ModelLibrary.
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i) as ShaderMaterial
			if material:
				material.shader = STAIR_SHADER
				_materials.append(material)
	process_priority = 1


func _process(delta: float) -> void:
	var target := _find_encounter()
	if target.w == 0 and _encounter.w == 0:
		return
	if target.w > 0:
		_encounter.x = target.x
		_encounter.y = target.y
		_encounter.z = target.z
	_encounter.w = move_toward(_encounter.w, target.w, delta * 5)
	for material in _materials:
		material.set_shader_parameter("u_encounter", _encounter)


func _find_encounter() -> Vector4:
	for npc in GameState.get_all_npcs():
		var hunter := npc as InfectedAgent
		if not hunter or not hunter.is_visible_in_fog or hunter.is_downed() or hunter.outside:
			continue
		var x := hunter.position.x
		if x < _left or x > _right or absf(hunter.position.y - _level) > 0.08:
			continue
		if hunter.rising > 0.0:
			return Vector4(x, _level + 0.91, 0.18, 1)
		if hunter.activity not in [InfectedAgent.Activity.HUNT, InfectedAgent.Activity.STAGGER]:
			continue
		for node in GameState.get_all_survivors():
			var actor := node as SurvivorAgent
			if not actor or not actor.visible or actor.is_hiding_undetected():
				continue
			if absf(actor.position.y - _level) > 0.08 or absf(actor.position.x - x) > 2.3:
				continue
			return Vector4((actor.position.x + x) * 0.5, _level + 0.94, absf(actor.position.x - x) * 0.5, 1)
	return Vector4.ZERO
