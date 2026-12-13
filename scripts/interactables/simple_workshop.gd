class_name SimpleWorkshop
extends InteractableBase

## Built-in workbench and buildable specialized workstations.
## - Item recipes (e.g. Shovel, Fuel) deduct materials up front, run the orange progress bar
##   when the survivor arrives, and refund materials if interrupted before completion.

var active_recipe_id: StringName = &""
var active_batch_count: int = 1
var _paid_ingredients: Dictionary = {}
var _reserved_worker_id: StringName = &""
var _work_sfx_timer: float = 0.0
var station_type: StringName = &"workshop"


func build_workshop(p_id: StringName, p_floor: int, pos: Vector3, mats: ProceduralMaterials, kind := &"workshop") -> void:
	station_type = kind
	setup_base(p_id, RecipeDatabase.STATION_NAMES[kind], &"workshop", p_floor, 2.5)
	position = pos

	var path := "" if kind == &"workshop" else "res://assets/models/facilities/%s.glb" % kind
	var glb_inst: Node3D = $Visual/ModelMount.instantiate_model(path)
	if glb_inst != null:
		glb_inst.name = "WorkshopModel"
	else:
		_add_box("TableTop", Vector3(1.42, 0.09, 0.72), Vector3(0.0, 0.88, 0.0), mats.wood_stairs)
		_add_box("LowerShelf", Vector3(1.26, 0.05, 0.56), Vector3(0.0, 0.28, 0.0), mats.wood_dark)
		for lx in [-0.62, 0.62]:
			for lz in [-0.28, 0.28]:
				_add_box("Leg", Vector3(0.08, 0.86, 0.08), Vector3(lx, 0.43, lz), mats.wood_dark)
		_add_box("BackBoard", Vector3(1.36, 0.62, 0.05), Vector3(0.0, 1.24, -0.34), mats.wood_dark)
		_add_box("ViseBase", Vector3(0.22, 0.16, 0.22), Vector3(-0.46, 0.99, 0.22), mats.metal_ladder)
		_add_box("ToolProp", Vector3(0.46, 0.06, 0.08), Vector3(0.22, 0.95, 0.06), mats.metal_ladder, Vector3(0.0, 0.3, 0.0))

	register_to_state()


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


func opens_modal_directly() -> bool:
	return not is_working() and _reserved_worker_id == &""


func open_modal() -> void:
	if opens_modal_directly():
		GameState.workshop_panel_requested.emit(interactable_id)


func is_busy_by_other(survivor_id: StringName) -> bool:
	if super.is_busy_by_other(survivor_id):
		return true
	return _reserved_worker_id != &"" and _reserved_worker_id != survivor_id


func prepare_item_recipe(recipe_id: StringName, survivor_id: StringName, quantity: int = 1) -> bool:
	if is_working() or _reserved_worker_id != &"":
		return false
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	if recipe.is_empty() or recipe.get("station", &"") != station_type or recipe.get("result_type", &"") != &"item":
		return false
	var qty: int = maxi(quantity, 1)
	var cost: Dictionary = RecipeDatabase.scale_item_dict(recipe.get("ingredients", {}), qty)
	if GameState.run_state == null or not GameState.run_state.consume_items(cost):
		return false

	active_recipe_id = recipe_id
	active_batch_count = qty
	_paid_ingredients = cost.duplicate(true)
	_reserved_worker_id = survivor_id
	duration = float(recipe.get("duration_sec", 2.4)) * float(qty)
	GameState.inventory_changed.emit()
	GameState.interactable_state_changed.emit(interactable_id)
	return true


func get_effective_duration() -> float:
	if active_recipe_id != &"":
		var recipe: Dictionary = RecipeDatabase.get_recipe(active_recipe_id)
		return float(recipe.get("duration_sec", duration)) * float(maxi(active_batch_count, 1))
	return duration


func get_work_status_text() -> String:
	if active_recipe_id != &"":
		var recipe: Dictionary = RecipeDatabase.get_recipe(active_recipe_id)
		var suffix: String = " x%d" % active_batch_count if active_batch_count > 1 else ""
		return "制作%s%s" % [recipe.get("name", "物品"), suffix]
	return "工作台制作"


func get_action_tooltip() -> String:
	if is_working() and active_recipe_id != &"":
		var recipe: Dictionary = RecipeDatabase.get_recipe(active_recipe_id)
		var suffix: String = " x%d" % active_batch_count if active_batch_count > 1 else ""
		return "正在制作 %s%s..." % [recipe.get("name", ""), suffix]
	return "使用 " + display_label


func get_icon_variant() -> StringName:
	return station_type


func _emit_work_noise(survivor_id: StringName) -> void:
	match station_type:
		&"stove": GameState.emit_noise(global_position, 2.4, &"player", survivor_id, 0.2)
		&"sewing": GameState.emit_noise(global_position, 4.8, &"player", survivor_id, 0.55)
		_: GameState.emit_noise(global_position, 8.8, &"player", survivor_id, 0.86)


func begin_work(survivor_id: StringName) -> bool:
	var ok: bool = super.begin_work(survivor_id)
	if ok:
		_work_sfx_timer = 0.0
		_emit_work_noise(survivor_id)
		AudioManager.play_sfx(&"build_hammer", -3.5, 0.06, 0.20)
	return ok


func update_work(delta: float, survivor_id: StringName, speed_mult: float = 1.0) -> bool:
	_work_sfx_timer += delta
	if _work_sfx_timer >= 0.82:
		_work_sfx_timer = 0.0
		_emit_work_noise(survivor_id)
		AudioManager.play_sfx(&"build_hammer", -3.5, 0.07, 0.22)
	return super.update_work(delta, survivor_id, speed_mult)


func cancel_pending_reservation(survivor_id: StringName) -> void:
	if _reserved_worker_id == survivor_id and not is_working():
		_refund_and_reset()


func cancel_work(survivor_id: StringName) -> void:
	var was_active: bool = (active_worker_id == survivor_id)
	super.cancel_work(survivor_id)
	if was_active or _reserved_worker_id == survivor_id:
		_refund_and_reset()


func _refund_and_reset() -> void:
	if not _paid_ingredients.is_empty() and GameState.run_state != null:
		GameState.run_state.refund_items(_paid_ingredients)
		GameState.inventory_changed.emit()
	_paid_ingredients.clear()
	active_recipe_id = &""
	active_batch_count = 1
	_reserved_worker_id = &""
	GameState.interactable_state_changed.emit(interactable_id)


func complete_work(_survivor_id: StringName) -> void:
	var recipe: Dictionary = RecipeDatabase.get_recipe(active_recipe_id)
	var outputs: Dictionary = recipe.get("output", {})
	var qty: int = maxi(active_batch_count, 1)
	var added_parts: Array[String] = []
	if GameState.run_state != null:
		for item_key in outputs.keys():
			var amt: int = int(outputs[item_key]) * qty
			GameState.run_state.add_item(StringName(item_key), amt)
			added_parts.append("%s +%d" % [ItemDatabase.get_item_name(StringName(item_key)), amt])

	_paid_ingredients.clear()
	active_recipe_id = &""
	active_batch_count = 1
	_reserved_worker_id = &""
	work_progress = 0.0

	GameState.inventory_changed.emit()
	AudioManager.play_sfx(&"build_hammer", -2.0, 0.04, 0.15)
	GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "制作完成：%s" % ", ".join(added_parts), true)
	GameState.interactable_state_changed.emit(interactable_id)


func reserved_items() -> Dictionary:
	return _paid_ingredients
