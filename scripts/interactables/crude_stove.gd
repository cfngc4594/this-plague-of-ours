class_name CrudeStove
extends InteractableBase

## Built greybox Crude Stove facility.
## - Clicking opens the Stove Cooking Panel (ref_03 chalkboard style).
## - Selecting a cooking recipe deducts ingredients, runs the orange progress ring with glowing
##   embers, and deposits cooked_food into OUR THINGS on completion (refunds on interrupt).

var slot_id: StringName = &""
var active_recipe_id: StringName = &""
var active_batch_count: int = 1
var _paid_ingredients: Dictionary = {}
var _reserved_worker_id: StringName = &""
var _steam: MeshInstance3D
var _ember_mat: StandardMaterial3D
var _work_sfx_timer: float = 0.0
var _cooking_audio_active: bool = false


func build_stove(p_slot_id: StringName, p_floor: int, pos: Vector3, mats: ProceduralMaterials) -> void:
	slot_id = p_slot_id
	var stove_id := StringName("stove_%s" % String(p_slot_id))
	setup_base(stove_id, "简易炉灶", &"stove", p_floor, 2.5)
	position = pos

	# Stage 6 low-poly .glb Crude Stove (bind dynamic glowing Ember_Glow material slot)
	var glb_inst: Node3D = $Visual/ModelMount.instantiate_model()
	if glb_inst != null:
		glb_inst.name = "CrudeStoveModel"
		var em_mat: Material = ModelLibrary.find_material_by_prefix(glb_inst, "Ember_Glow")
		if em_mat is StandardMaterial3D:
			_ember_mat = em_mat as StandardMaterial3D
			_ember_mat.albedo_color = Color(0.28, 0.14, 0.08, 1.0)
	else:
		_ember_mat = StandardMaterial3D.new()
		_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ember_mat.albedo_color = Color(0.28, 0.14, 0.08, 1.0)
		_add_box("StoveBase", Vector3(0.88, 0.78, 0.62), Vector3(0.0, 0.39, 0.0), mats.exterior_wall)
		_add_box("TopPlate", Vector3(0.94, 0.06, 0.68), Vector3(0.0, 0.81, 0.0), mats.metal_ladder)
		_add_box("FireboxEmbers", Vector3(0.42, 0.24, 0.06), Vector3(0.0, 0.34, 0.30), _ember_mat, false)

		var pipe := MeshInstance3D.new()
		pipe.name = "StovePipe"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.085
		cyl.bottom_radius = 0.085
		cyl.height = 1.65
		cyl.radial_segments = 10
		pipe.mesh = cyl
		pipe.material_override = mats.metal_ladder
		pipe.position = Vector3(-0.26, 1.62, -0.18)
		_visual_root.add_child(pipe)

		var pot := MeshInstance3D.new()
		pot.name = "CookingPot"
		var pcyl := CylinderMesh.new()
		pcyl.top_radius = 0.18
		pcyl.bottom_radius = 0.16
		pcyl.height = 0.24
		pcyl.radial_segments = 12
		pot.mesh = pcyl
		pot.material_override = mats.roof_dark
		pot.position = Vector3(0.14, 0.96, 0.04)
		_visual_root.add_child(pot)

	_steam = MeshInstance3D.new()
	_steam.name = "Steam"
	_steam.position = Vector3(0.14, 1.6, 0.12)
	var vapor := QuadMesh.new()
	vapor.size = Vector2(0.86, 1.16)
	_steam.mesh = vapor
	_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/stove_steam.gdshader")
	mat.set_shader_parameter("smoke", preload("res://assets/textures/scarred_plaster.png"))
	_steam.material_override = mat
	_steam.visible = false
	_visual_root.add_child(_steam)
	register_to_state()


func _add_box(node_name: String, size: Vector3, pos: Vector3, mat: Material, cast_shadows: bool = true) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(mi)


func opens_modal_directly() -> bool:
	return not is_working() and _reserved_worker_id == &""


func open_modal() -> void:
	if opens_modal_directly():
		GameState.stove_panel_requested.emit(interactable_id)


func is_busy_by_other(survivor_id: StringName) -> bool:
	if super.is_busy_by_other(survivor_id):
		return true
	return _reserved_worker_id != &"" and _reserved_worker_id != survivor_id


func prepare_cooking_recipe(recipe_id: StringName, survivor_id: StringName, quantity: int = 1) -> bool:
	if is_working() or _reserved_worker_id != &"":
		return false
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	if recipe.is_empty() or recipe.get("station", &"") != &"stove":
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
		return "%s%s" % [recipe.get("name", "烹饪熟食"), suffix]
	return "炉灶烹饪"


func get_action_tooltip() -> String:
	if is_working() and active_recipe_id != &"":
		var recipe: Dictionary = RecipeDatabase.get_recipe(active_recipe_id)
		var suffix: String = " x%d" % active_batch_count if active_batch_count > 1 else ""
		return "正在%s%s..." % [recipe.get("name", "烹饪"), suffix]
	return "使用 简易炉灶（烹制熟食）"


func get_icon_variant() -> StringName:
	return &"stove"


func _exit_tree() -> void:
	_set_cooking_audio(false)


func _set_cooking_audio(active: bool) -> void:
	if _cooking_audio_active == active:
		return
	_cooking_audio_active = active
	if AudioManager != null:
		AudioManager.set_stove_cooking_active(active)


func begin_work(survivor_id: StringName) -> bool:
	var ok: bool = super.begin_work(survivor_id)
	if ok:
		_work_sfx_timer = 0.0
		_set_cooking_audio(true)
		AudioManager.play_sfx(&"fire_ignite", -4.0, 0.05, 0.20)
	return ok


func update_work(delta: float, survivor_id: StringName, speed_mult: float = 1.0) -> bool:
	_work_sfx_timer += delta
	if _work_sfx_timer >= 0.92:
		_work_sfx_timer = 0.0
		AudioManager.play_sfx(&"cook_sizzle", -3.5, 0.06, 0.25)
	return super.update_work(delta, survivor_id, speed_mult)


func _on_work_progress_visual(progress: float) -> void:
	_steam.visible = progress > 0.01
	if _ember_mat != null:
		if progress > 0.01:
			_ember_mat.albedo_color = Color(1.0, 0.56, 0.16, 1.0)
		else:
			_ember_mat.albedo_color = Color(0.28, 0.14, 0.08, 1.0)


func cancel_pending_reservation(survivor_id: StringName) -> void:
	if _reserved_worker_id == survivor_id and not is_working():
		_refund_and_reset()


func cancel_work(survivor_id: StringName) -> void:
	var was_active: bool = (active_worker_id == survivor_id)
	super.cancel_work(survivor_id)
	if was_active or _reserved_worker_id == survivor_id:
		_refund_and_reset()


func _refund_and_reset() -> void:
	_set_cooking_audio(false)
	if not _paid_ingredients.is_empty() and GameState.run_state != null:
		GameState.run_state.refund_items(_paid_ingredients)
		GameState.inventory_changed.emit()
	_paid_ingredients.clear()
	active_recipe_id = &""
	active_batch_count = 1
	_reserved_worker_id = &""
	_on_work_progress_visual(0.0)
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

	_set_cooking_audio(false)
	_paid_ingredients.clear()
	active_recipe_id = &""
	active_batch_count = 1
	_reserved_worker_id = &""
	work_progress = 0.0
	_on_work_progress_visual(0.0)

	GameState.inventory_changed.emit()
	AudioManager.play_sfx(&"cook_sizzle", -2.5, 0.04, 0.15)
	GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "烹饪完成：%s" % ", ".join(added_parts), true)
	GameState.interactable_state_changed.emit(interactable_id)


func reserved_items() -> Dictionary:
	return _paid_ingredients
