class_name ConstructionSite
extends InteractableBase

## Temporary in-progress build site placed on a floor build slot.
## - Runs orange progress ring as the assigned survivor builds the Bed or Crude Stove.
## - Completion writes the facility to RunState, emits GameState.facility_built, and frees itself.
## - Interruption mid-build or en-route cleanly refunds all prepaid materials and frees the site.

var slot_id: StringName = &""
var recipe_id: StringName = &""
var facility_type: StringName = &""
var _paid_ingredients: Dictionary = {}
var _reserved_worker_id: StringName = &""
var _work_sfx_timer: float = 0.0


func build_site(
	p_slot_id: StringName,
	p_recipe_id: StringName,
	p_floor: int,
	pos: Vector3,
	p_paid_ingredients: Dictionary,
	p_worker_id: StringName
) -> void:
	var recipe: Dictionary = RecipeDatabase.get_recipe(p_recipe_id)
	slot_id = p_slot_id
	recipe_id = p_recipe_id
	facility_type = StringName(recipe.get("facility_type", &"bed"))
	_paid_ingredients = p_paid_ingredients.duplicate(true)
	_reserved_worker_id = p_worker_id

	var site_id := StringName("build_%s" % String(p_slot_id))
	var label: String = "建造 %s" % recipe.get("name", "设施")
	setup_base(site_id, label, &"construction", p_floor, float(recipe.get("duration_sec", 3.5)))
	position = pos
	bubble_offset = Vector3(0.0, 1.35, 0.55)

	# Translucent blueprint chalk frame under Visual
	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(0.92, 0.62, 0.25, 0.38)

	var sz := Vector3(1.52, 0.62, 0.78)
	match facility_type:
		&"bed":
			sz = Vector3(1.52, 0.62, 0.78)
		&"stove":
			sz = Vector3(0.92, 1.10, 0.68)
		&"heater":
			sz = Vector3(0.76, 1.16, 0.66)
		&"rainwater_collector":
			sz = Vector3(0.84, 1.24, 0.84)
		&"radio":
			sz = Vector3(0.74, 0.96, 0.48)
		_:
			sz = Vector3(0.92, 1.00, 0.68)
	var mi := MeshInstance3D.new()
	mi.name = "BlueprintGhost"
	var box := BoxMesh.new()
	box.size = sz
	mi.mesh = box
	mi.material_override = ghost_mat
	mi.position = Vector3(0.0, sz.y * 0.5, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(mi)

	register_to_state()


func get_work_status_text() -> String:
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	return "建造%s" % recipe.get("name", "设施")


func get_action_tooltip() -> String:
	return display_label


func get_icon_variant() -> StringName:
	return facility_type


func begin_work(survivor_id: StringName) -> bool:
	var ok: bool = super.begin_work(survivor_id)
	if ok:
		_work_sfx_timer = 0.0
		AudioManager.play_sfx(&"build_hammer", -3.0, 0.06, 0.20)
	return ok


func update_work(delta: float, survivor_id: StringName, speed_mult: float = 1.0) -> bool:
	_work_sfx_timer += delta
	if _work_sfx_timer >= 0.78:
		_work_sfx_timer = 0.0
		AudioManager.play_sfx(&"build_hammer", -3.0, 0.07, 0.22)
	return super.update_work(delta, survivor_id, speed_mult)


func cancel_pending_reservation(survivor_id: StringName) -> void:
	if _reserved_worker_id == survivor_id and not is_working():
		_abort_and_refund()


func cancel_work(survivor_id: StringName) -> void:
	var was_active: bool = (active_worker_id == survivor_id)
	super.cancel_work(survivor_id)
	if was_active or _reserved_worker_id == survivor_id:
		_abort_and_refund()


func _abort_and_refund() -> void:
	if is_destroyed:
		return
	is_destroyed = true
	if not _paid_ingredients.is_empty() and GameState.run_state != null:
		GameState.run_state.refund_items(_paid_ingredients)
		GameState.inventory_changed.emit()
	_paid_ingredients.clear()
	GameState.unregister_interactable(interactable_id)
	queue_free()


func complete_work(_survivor_id: StringName) -> void:
	is_destroyed = true
	_paid_ingredients.clear()
	work_progress = 0.0
	if GameState.run_state != null:
		GameState.run_state.set_slot_facility(slot_id, facility_type)
		GameState.record_survivor_stat(_survivor_id, "facilities_built", 1)
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	GameState.emit_toast(global_position + Vector3(0.0, 1.55, 0.0), "%s建造完成！" % recipe.get("name", "设施"), true)
	GameState.unregister_interactable(interactable_id)
	GameState.facility_built.emit(slot_id, facility_type)
	queue_free()
