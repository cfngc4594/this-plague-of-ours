class_name LootBundle
extends InteractableBase

## Lightweight salvage bundle left on the floor when a rubble pile is cleared and still
## contains uncollected loot. Works cleanly in both Daytime Shelter and Night Locations.

var source_container_id: StringName = &""


func build_bundle(p_source_id: StringName, p_label: String, p_floor: int, pos: Vector3, mats: ProceduralMaterials) -> void:
	source_container_id = p_source_id
	var bundle_id := StringName("loot_%s" % String(p_source_id))
	setup_base(bundle_id, p_label, &"loot_bundle", p_floor, 0.1)
	position = pos

	var glb_inst: Node3D = $Visual/ModelMount.instantiate_model()
	if glb_inst != null:
		glb_inst.name = "LootBundleModel"
	else:
		_add_box("SalvageCrate", Vector3(0.58, 0.28, 0.46), Vector3(-0.08, 0.14, 0.0), mats.wood_stairs)
		_add_box("ClothPack", Vector3(0.38, 0.22, 0.36), Vector3(0.24, 0.11, 0.06), mats.cabinet_mat, Vector3(0.0, 0.35, 0.0))

	GameState.container_loot_changed.connect(_on_container_loot_changed)
	register_to_state()


func _exit_tree() -> void:
	if GameState.container_loot_changed.is_connected(_on_container_loot_changed):
		GameState.container_loot_changed.disconnect(_on_container_loot_changed)


func _add_box(node_name: String, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	_visual_root.add_child(mi)


func can_interact() -> bool:
	if is_destroyed or GameState.run_state == null:
		return false
	return GameState.run_state.has_world_container_loot(source_container_id, GameState.get_active_location_id())


func opens_modal_directly() -> bool:
	return true


func open_modal() -> void:
	if can_interact():
		if GameState.is_night_scavenge_active():
			GameState.night_loot_panel_requested.emit(source_container_id, display_label)
		else:
			GameState.loot_panel_requested.emit(source_container_id, display_label)


func get_action_tooltip() -> String:
	return "拾取 %s" % display_label


func get_icon_variant() -> StringName:
	return &"cabinet_loot"


func _on_container_loot_changed(changed_id: StringName) -> void:
	if is_destroyed or changed_id != source_container_id:
		return
	# Keep bundle alive while player is actively swapping items inside NightLootPanel
	if GameState.is_night_scavenge_active() and GameState.inspected_container_id == source_container_id:
		return
	check_empty_cleanup()


func check_empty_cleanup() -> void:
	if is_destroyed:
		return
	if GameState.run_state == null or not GameState.run_state.has_world_container_loot(source_container_id, GameState.get_active_location_id()):
		if GameState.run_state != null and GameState.is_night_scavenge_active():
			GameState.run_state.cleanup_empty_dynamic_bundle(GameState.get_active_location_id(), source_container_id)
		is_destroyed = true
		GameState.unregister_interactable(interactable_id)
		queue_free()
