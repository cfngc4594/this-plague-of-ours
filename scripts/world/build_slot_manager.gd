class_name BuildSlotManager
extends Node3D

## Manages 3D translucent floor-slot ghost previews during facility Placement Mode.
## Supports both direct 3D click picking and projected slot indicators in ShelterHud.

var _ghost_nodes: Dictionary = {} # StringName(slot_id) -> Node3D
var _facilities: Dictionary[StringName, InteractableBase] = {}
var _slot_configs: Dictionary = {} # StringName(slot_id) -> Dictionary
var _active_facility_type: StringName = &""
var _pulse_time: float = 0.0
var _ghost_mat: StandardMaterial3D
var _pad_mat: StandardMaterial3D


var _interactables_root: Node3D
var _materials: ProceduralMaterials


func setup(interactables: Node3D, materials: ProceduralMaterials) -> void:
	_interactables_root = interactables
	_materials = materials
	_slot_configs.clear()
	for s in ShelterLayoutConfig.get_build_slots():
		_slot_configs[StringName(s["id"])] = s

	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(0.95, 0.62, 0.24, 0.42)

	_pad_mat = StandardMaterial3D.new()
	_pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pad_mat.albedo_color = Color(0.96, 0.94, 0.88, 0.72)

	GameState.placement_mode_started.connect(_on_placement_started)
	GameState.placement_mode_ended.connect(_on_placement_ended)
	GameState.facility_built.connect(_spawn_facility_on_slot)
	var facilities := GameState.run_state.built_facilities
	for key in facilities:
		_spawn_facility_on_slot(StringName(key), StringName(facilities[key]))


func _exit_tree() -> void:
	if GameState.placement_mode_started.is_connected(_on_placement_started):
		GameState.placement_mode_started.disconnect(_on_placement_started)
		GameState.placement_mode_ended.disconnect(_on_placement_ended)
		GameState.facility_built.disconnect(_spawn_facility_on_slot)


func get_available_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for sid in _slot_configs.keys():
		if is_slot_available(sid):
			result.append(_slot_configs[sid])
	return result


func is_slot_available(slot_id: StringName) -> bool:
	if not _slot_configs.has(slot_id):
		return false
	if GameState.run_state != null and GameState.run_state.is_slot_occupied(slot_id):
		return false
	# Also ensure no ConstructionSite is already pending on this slot
	var site_id := StringName("build_%s" % String(slot_id))
	if GameState.get_interactable(site_id) != null:
		return false
	return true


func get_slot_world_pos(slot_id: StringName) -> Vector3:
	var cfg: Dictionary = _slot_configs.get(slot_id, {})
	if cfg.is_empty():
		return Vector3.ZERO
	var fy: float = ShelterLayoutConfig.FLOOR_LEVELS[int(cfg["floor"])]
	return Vector3(float(cfg["x"]), fy, float(cfg["z"]))


## Picks an available build slot from a Z = 0 click point during placement mode.
func pick_slot_at_play_point(z0_hit: Vector3) -> StringName:
	var best_id: StringName = &""
	var best_dx: float = 1.15
	for cfg in get_available_slots():
		var fy: float = ShelterLayoutConfig.FLOOR_LEVELS[int(cfg["floor"])]
		if z0_hit.y < fy - 0.25 or z0_hit.y > fy + 2.6:
			continue
		var dx: float = absf(z0_hit.x - float(cfg["x"]))
		if dx < best_dx:
			best_dx = dx
			best_id = StringName(cfg["id"])
	return best_id


func _on_placement_started(_recipe_id: StringName, facility_type: StringName) -> void:
	_active_facility_type = facility_type
	_rebuild_ghosts()


func _on_placement_ended() -> void:
	_active_facility_type = &""
	_clear_ghosts()


func _clear_ghosts() -> void:
	for k in _ghost_nodes.keys():
		var n: Node = _ghost_nodes[k]
		if is_instance_valid(n):
			n.queue_free()
	_ghost_nodes.clear()


func _rebuild_ghosts() -> void:
	_clear_ghosts()
	for cfg in get_available_slots():
		var sid := StringName(cfg["id"])
		var holder := Node3D.new()
		holder.name = "Ghost_%s" % String(sid)
		holder.position = get_slot_world_pos(sid)
		add_child(holder)

		var visual := Node3D.new()
		visual.name = "Visual"
		holder.add_child(visual)

		# Glowing floor outline pad
		_add_ghost_box(visual, "FloorPad", Vector3(1.66, 0.04, 0.92), Vector3(0.0, 0.03, 0.0), _pad_mat)

		match _active_facility_type:
			&"planter", &"reading":
				_add_ghost_box(visual, "Frame", Vector3(1.32, 1.60, 0.49), Vector3(0, 0.80, 0.0), _ghost_mat)
			&"crock":
				_add_ghost_box(visual, "Vat", Vector3(0.86, 1.02, 0.86), Vector3(0, 0.51, 0.0), _ghost_mat)
			&"sewing", &"salvage":
				_add_ghost_box(visual, "Table", Vector3(1.38, 0.81, 0.67), Vector3(0, 0.41, 0), _ghost_mat)
				_add_ghost_box(visual, "Tools", Vector3(0.96, 0.52, 0.35), Vector3(0, 1.08, -0.08), _ghost_mat)
			&"bed":
				_add_ghost_box(visual, "BedGhostBody", Vector3(1.52, 0.44, 0.76), Vector3(0.0, 0.28, 0.0), _ghost_mat)
				_add_ghost_box(visual, "BedGhostHead", Vector3(0.10, 0.74, 0.78), Vector3(-0.72, 0.37, 0.0), _ghost_mat)
			&"heater":
				_add_ghost_box(visual, "HeaterGhostDrum", Vector3(0.70, 0.94, 0.66), Vector3(0.0, 0.52, 0.0), _ghost_mat)
				_add_ghost_box(visual, "HeaterGhostPipe", Vector3(0.16, 1.40, 0.16), Vector3(0.0, 1.72, -0.12), _ghost_mat)
			&"rainwater_collector":
				_add_ghost_box(visual, "RainGhostBarrel", Vector3(0.74, 0.84, 0.74), Vector3(0.0, 0.42, 0.0), _ghost_mat)
				_add_ghost_box(visual, "RainGhostFunnel", Vector3(0.88, 0.36, 0.88), Vector3(0.0, 1.04, 0.0), _ghost_mat)
			&"radio":
				_add_ghost_box(visual, "RadioGhostStand", Vector3(0.74, 0.64, 0.44), Vector3(0.0, 0.32, 0.0), _ghost_mat)
				_add_ghost_box(visual, "RadioGhostBody", Vector3(0.54, 0.34, 0.28), Vector3(0.0, 0.82, 0.0), _ghost_mat)
			_:
				_add_ghost_box(visual, "StoveGhostBody", Vector3(0.88, 0.80, 0.62), Vector3(0.0, 0.40, 0.0), _ghost_mat)
				_add_ghost_box(visual, "StoveGhostPipe", Vector3(0.16, 1.45, 0.16), Vector3(-0.24, 1.50, -0.18), _ghost_mat)

		_ghost_nodes[sid] = holder


func _add_ghost_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _process(delta: float) -> void:
	if _ghost_nodes.is_empty():
		return
	_pulse_time += delta * 3.8
	var pulse: float = 0.34 + 0.16 * sin(_pulse_time)
	_ghost_mat.albedo_color = Color(0.95, 0.60, 0.22, pulse)


func _spawn_facility_on_slot(slot_id: StringName, facility_type: StringName) -> void:
	if is_instance_valid(_facilities.get(slot_id)):
		return
	var slot_cfg: Dictionary = _slot_configs.get(slot_id, {})
	if slot_cfg.is_empty():
		return

	var floor_idx: int = int(slot_cfg["floor"])
	var pos := get_slot_world_pos(slot_id)
	var mats: ProceduralMaterials = _materials

	match facility_type:
		&"planter", &"crock", &"reading":
			var project := preload("res://scenes/interactables/community_facility.tscn").instantiate() as CommunityFacility
			_facilities[slot_id] = project
			_interactables_root.add_child(project)
			project.build(slot_id, facility_type, floor_idx, pos)
		&"sewing", &"salvage":
			var bench := preload("res://scenes/interactables/workshop.tscn").instantiate() as SimpleWorkshop
			_facilities[slot_id] = bench
			_interactables_root.add_child(bench)
			bench.build_workshop(StringName("%s_%s" % [facility_type, slot_id]), floor_idx, pos, mats, facility_type)
		&"bed":
			var bed := preload("res://scenes/interactables/bed.tscn").instantiate() as BedFacility
			_facilities[slot_id] = bed
			_interactables_root.add_child(bed)
			bed.build_bed(slot_id, floor_idx, pos, mats)
		&"stove":
			var stove := preload("res://scenes/interactables/stove.tscn").instantiate() as CrudeStove
			_facilities[slot_id] = stove
			_interactables_root.add_child(stove)
			stove.build_stove(slot_id, floor_idx, pos, mats)
		&"heater":
			var heater := preload("res://scenes/interactables/heater.tscn").instantiate() as SimpleHeater
			_facilities[slot_id] = heater
			_interactables_root.add_child(heater)
			heater.build_heater(slot_id, floor_idx, pos, mats)
			GameState.emit_temperature_update()
		&"rainwater_collector":
			var collector := preload("res://scenes/interactables/rainwater_collector.tscn").instantiate() as RainwaterCollector
			_facilities[slot_id] = collector
			_interactables_root.add_child(collector)
			collector.build_collector(slot_id, floor_idx, pos, mats)
		&"radio":
			var radio := preload("res://scenes/interactables/radio.tscn").instantiate() as RadioFacility
			_facilities[slot_id] = radio
			_interactables_root.add_child(radio)
			radio.build_radio(slot_id, floor_idx, pos, mats)


func place_facility_on_slot(slot_id: StringName, recipe_id: StringName, worker: SurvivorAgent = null) -> ConstructionSite:
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	if recipe.is_empty() or recipe.get("result_type", &"") != &"facility":
		return null
	if not is_slot_available(slot_id):
		return null

	var agent: SurvivorAgent = worker
	if agent == null:
		var sel: Node = GameState.get_selected_survivor()
		if sel is SurvivorAgent:
			agent = sel as SurvivorAgent
	if agent == null:
		return null

	var cost: Dictionary = recipe["ingredients"]
	if not GameState.run_state.consume_items(cost):
		return null
	GameState.inventory_changed.emit()

	var slot_cfg: Dictionary = _slot_configs.get(slot_id, {})
	if slot_cfg.is_empty():
		GameState.run_state.refund_items(cost)
		return null

	var floor_idx: int = int(slot_cfg["floor"])
	var pos := get_slot_world_pos(slot_id)

	var site := preload("res://scenes/interactables/construction_site.tscn").instantiate() as ConstructionSite
	_interactables_root.add_child(site)
	site.build_site(slot_id, recipe_id, floor_idx, pos, cost, agent.survivor_id)

	GameState.cancel_placement_mode()
	agent.command_interact_with(site, false)
	return site
