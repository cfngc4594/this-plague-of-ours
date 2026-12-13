class_name ScavengeCabinet
extends InteractableBase

## Scavengeable cabinet supporting both Daytime Shelter and Night Scavenging:
## - Can spawn LOCKED in night scavenging maps (shows metallic strap + padlock under Visual)
## - Locked cabinets offer Lockpick (consumes 1, faster) or Crowbar (reusable) actions;
##   unlocking persists to visited_locations, opens the doors, and immediately opens the Loot Panel.
## - Unlocked cabinets search normally and open Daytime LootPanel or Night Dual-Column LootPanel.

@export_file("*.glb") var medicine_model := "res://assets/models/props/medicine_cabinet.glb"

var is_searched: bool = false
var is_locked: bool = false

var _lid: Node3D
var _left_door_pivot: Node3D
var _right_door_pivot: Node3D
var _lock_visual: Node3D
var _body_meshes: Array[MeshInstance3D] = []
var _glb_tint_mats: Array[Material] = []
var _searched_mat: Material
var _open_anim: float = 0.0
var _work_noise_timer: float = 0.0
var _work_sfx_timer: float = 0.0


func get_interaction_stand_point(from_pos: Vector3) -> Vector3:
	var stand := super.get_interaction_stand_point(from_pos)
	stand.y = global_position.y
	return stand


func build_cabinet(
	p_id: StringName,
	p_label: String,
	p_floor: int,
	pos: Vector3,
	mats: ProceduralMaterials,
	starts_searched: bool = false,
	starts_locked: bool = false,
	model: String = ""
) -> void:
	setup_base(p_id, p_label, &"cabinet", p_floor, ShelterConstants.CABINET_SEARCH_DURATION)
	position = pos
	_searched_mat = mats.cabinet_searched_mat
	is_locked = starts_locked
	is_searched = false if is_locked else starts_searched
	_open_anim = 1.0 if is_searched else 0.0

	var is_med := PropLayout.is_medicine_cabinet(p_id, p_label)
	var path := medicine_model if is_med else ""
	if not model.is_empty():
		path = PropLayout.county_container_path(model)
	var glb_inst: Node3D = $Visual/ModelMount.instantiate_model(path)
	if glb_inst != null:
		glb_inst.name = "CabinetModel"
		PropLayout.orient_cabinet(glb_inst, p_id, is_locked)
		_lid = glb_inst.find_child("Lid", true, false) as Node3D
		if _lid:
			_bubble_anchor.position.y = 0.81
		_left_door_pivot = glb_inst.find_child("DoorL", true, false) as Node3D
		_right_door_pivot = glb_inst.find_child("DoorR", true, false) as Node3D
		_lock_visual = glb_inst.find_child("LockVisual", true, false) as Node3D
		_glb_tint_mats = ModelLibrary.collect_materials_by_prefixes(glb_inst, ["Wood_", "Metal_MedWhite"])
		if is_searched:
			for gm in _glb_tint_mats:
				ProceduralMaterials.set_material_albedo(gm, ProceduralMaterials.get_material_albedo(gm).darkened(0.28))
	else:
		var body_mat: Material = _searched_mat if is_searched else mats.cabinet_mat
		var dark_inside: Material = mats.cut_black

		_add_part("BackPanel", Vector3(1.06, 1.72, 0.06), Vector3(0.0, 0.86, -0.25), body_mat)
		_add_part("SideL", Vector3(0.07, 1.72, 0.56), Vector3(-0.495, 0.86, 0.0), body_mat)
		_add_part("SideR", Vector3(0.07, 1.72, 0.56), Vector3(0.495, 0.86, 0.0), body_mat)
		_add_part("Top", Vector3(1.12, 0.08, 0.60), Vector3(0.0, 1.72, 0.01), body_mat)
		_add_part("Bottom", Vector3(1.06, 0.08, 0.56), Vector3(0.0, 0.04, 0.0), body_mat)
		_add_part("ShelfMid", Vector3(0.92, 0.05, 0.46), Vector3(0.0, 0.88, -0.02), body_mat)
		_add_part("InteriorDark", Vector3(0.90, 1.56, 0.03), Vector3(0.0, 0.86, -0.20), dark_inside, false)

		_left_door_pivot = Node3D.new()
		_left_door_pivot.name = "LeftDoorPivot"
		_left_door_pivot.position = Vector3(-0.46, 0.86, 0.26)
		_visual_root.add_child(_left_door_pivot)
		_add_door_leaf(_left_door_pivot, "LeftLeaf", Vector3(0.45, 1.56, 0.05), Vector3(0.225, 0.0, 0.0), body_mat, mats.metal_ladder, 0.36)

		_right_door_pivot = Node3D.new()
		_right_door_pivot.name = "RightDoorPivot"
		_right_door_pivot.position = Vector3(0.46, 0.86, 0.26)
		_visual_root.add_child(_right_door_pivot)
		_add_door_leaf(_right_door_pivot, "RightLeaf", Vector3(0.45, 1.56, 0.05), Vector3(-0.225, 0.0, 0.0), body_mat, mats.metal_ladder, -0.36)

		_lock_visual = Node3D.new()
		_lock_visual.name = "LockVisual"
		_visual_root.add_child(_lock_visual)

		var lock_mat := StandardMaterial3D.new()
		lock_mat.albedo_color = Color(0.76, 0.46, 0.18)
		lock_mat.metallic = 0.55
		lock_mat.roughness = 0.45

		_add_lock_box("LockStrap", Vector3(0.96, 0.09, 0.06), Vector3(0.0, 0.92, 0.31), mats.metal_ladder)
		_add_lock_box("Padlock", Vector3(0.18, 0.22, 0.10), Vector3(0.0, 0.84, 0.34), lock_mat)
		_lock_visual.visible = is_locked

	if is_searched:
		_pose_container()

	register_to_state()


func _add_lock_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	_lock_visual.add_child(mi)


func _add_part(node_name: String, size: Vector3, pos: Vector3, mat: Material, tintable: bool = true) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	_visual_root.add_child(mi)
	if tintable:
		_body_meshes.append(mi)


func _add_door_leaf(pivot: Node3D, leaf_name: String, size: Vector3, offset: Vector3, mat: Material, handle_mat: Material, handle_x: float) -> void:
	var leaf := MeshInstance3D.new()
	leaf.name = leaf_name
	var box := BoxMesh.new()
	box.size = size
	leaf.mesh = box
	leaf.material_override = mat
	leaf.position = offset
	pivot.add_child(leaf)
	_body_meshes.append(leaf)

	var handle := MeshInstance3D.new()
	handle.name = "Handle"
	var hbox := BoxMesh.new()
	hbox.size = Vector3(0.03, 0.16, 0.05)
	handle.mesh = hbox
	handle.material_override = handle_mat
	handle.position = Vector3(handle_x, 0.05, 0.04)
	pivot.add_child(handle)


func has_remaining_loot() -> bool:
	return GameState.run_state != null and GameState.run_state.has_world_container_loot(interactable_id, GameState.get_active_location_id())


func can_interact() -> bool:
	if is_destroyed:
		return false
	if is_locked or not is_searched:
		return true
	# In Night Scavenging, even an emptied cabinet remains openable so player can stash/drop backpack items!
	if GameState.is_night_scavenge_active():
		return true
	return has_remaining_loot()


func opens_modal_directly() -> bool:
	if is_locked:
		return false
	if GameState.is_night_scavenge_active():
		return is_searched
	return is_searched and has_remaining_loot()


func open_modal() -> void:
	if not opens_modal_directly():
		return
	if GameState.is_night_scavenge_active():
		GameState.night_loot_panel_requested.emit(interactable_id, display_label)
	else:
		GameState.loot_panel_requested.emit(interactable_id, display_label)


func get_context_actions() -> Array[Dictionary]:
	if not is_locked:
		return []
	var actions: Array[Dictionary] = []
	var has_pick: bool = GameState.has_active_tool(&"lockpick")
	var has_bar: bool = GameState.has_active_tool(&"crowbar")
	if has_pick:
		actions.append({
			"id": &"unlock_lockpick",
			"label": "用撬锁器开锁（消耗 1 个）",
			"icon": &"lockpick",
			"enabled": true,
			"disabled_reason": "",
			"accent": true,
		})
	if has_bar:
		actions.append({
			"id": &"unlock_crowbar",
			"label": "用撬棍撬开",
			"icon": &"crowbar",
			"enabled": true,
			"disabled_reason": "",
			"accent": not has_pick,
		})
	if not has_pick and not has_bar:
		actions.append({
			"id": &"locked_hint",
			"label": "需要撬锁器或撬棍",
			"icon": &"lock",
			"enabled": false,
			"disabled_reason": "这个柜子上锁了，需要撬锁器或撬棍才能打开。",
			"accent": false,
		})
	return actions


func get_effective_duration() -> float:
	match active_action_id:
		&"unlock_lockpick":
			return ShelterConstants.LOCKPICK_DURATION
		&"unlock_crowbar":
			return ShelterConstants.CROWBAR_DURATION
		_:
			if GameState.is_night_scavenge_active() and GameState.has_active_tool(&"lamp"):
				return ShelterConstants.CABINET_SEARCH_DURATION * 0.6
			return ShelterConstants.CABINET_SEARCH_DURATION


func get_work_status_text() -> String:
	match active_action_id:
		&"unlock_lockpick":
			return "撬锁开柜"
		&"unlock_crowbar":
			return "撬棍撬柜"
		_:
			if GameState.is_night_scavenge_active() and GameState.has_active_tool(&"lamp"):
				return "提灯搜寻" if _lid else "提灯搜柜"
			return "翻找物资" if _lid else "搜刮柜子"


func get_action_tooltip() -> String:
	if is_locked:
		if GameState.has_active_tool(&"lockpick") or GameState.has_active_tool(&"crowbar"):
			return "%s（已上锁 · 点击选择工具打开）" % display_label
		return "%s（已上锁 · 需要撬锁器或撬棍）" % display_label
	if is_searched:
		if has_remaining_loot():
			return "打开 %s（仍有剩余物资）" % display_label
		if GameState.is_night_scavenge_active():
			return "打开 %s（已空 · 可放入腾格物品）" % display_label
		return "%s（已搜空）" % display_label
	return "搜刮 %s" % display_label


func get_icon_variant() -> StringName:
	if is_locked:
		return &"locked_cabinet"
	if not is_searched:
		return &"cabinet"
	if has_remaining_loot():
		return &"cabinet_loot"
	return &"cabinet_searched"


func begin_work(survivor_id: StringName) -> bool:
	if is_locked:
		if active_action_id == &"unlock_lockpick":
			if not GameState.has_active_tool(&"lockpick"):
				GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "背包中没有撬锁器。", false)
				return false
		elif active_action_id == &"unlock_crowbar":
			if not GameState.has_active_tool(&"crowbar"):
				GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "背包中没有撬棍。", false)
				return false
		else:
			GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "这个柜子上锁了，需要撬锁器或撬棍。", false)
			return false
	var ok: bool = super.begin_work(survivor_id)
	if ok:
		_work_noise_timer = 0.0
		_work_sfx_timer = 0.0
		if active_action_id == &"unlock_lockpick":
			AudioManager.play_sfx(&"lockpick_click", -3.5, 0.07, 0.15)
		elif active_action_id == &"unlock_crowbar":
			AudioManager.play_sfx(&"crowbar_pry", -1.5, 0.06, 0.20)
		else:
			AudioManager.play_sfx(&"cabinet_search", -3.5, 0.07, 0.20)
		if GameState.is_night_scavenge_active():
			GameState.player_loot_activity_spotted_check.emit(global_position, floor_index)
	return ok


func update_work(delta: float, survivor_id: StringName, speed_mult: float = 1.0) -> bool:
	_work_sfx_timer += delta
	if active_action_id == &"unlock_crowbar" and _work_sfx_timer >= 0.85:
		_work_sfx_timer = 0.0
		AudioManager.play_sfx(&"crowbar_pry", -1.5, 0.06, 0.25)
	elif active_action_id == &"unlock_lockpick" and _work_sfx_timer >= 0.72:
		_work_sfx_timer = 0.0
		AudioManager.play_sfx(&"lockpick_click", -3.5, 0.08, 0.20)
	elif active_action_id != &"unlock_crowbar" and active_action_id != &"unlock_lockpick" and _work_sfx_timer >= 0.88:
		_work_sfx_timer = 0.0
		AudioManager.play_sfx(&"cabinet_search", -3.5, 0.08, 0.25)
	if GameState.is_night_scavenge_active():
		_work_noise_timer += delta
		if active_action_id == &"unlock_crowbar" and _work_noise_timer >= 0.72:
			_work_noise_timer = 0.0
			GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_CROWBAR, &"player", survivor_id, 0.92)
		elif active_action_id == &"unlock_lockpick" and _work_noise_timer >= 0.85:
			_work_noise_timer = 0.0
			GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_LOCKPICK, &"player", survivor_id, 0.22)
		elif _work_noise_timer >= 1.1:
			_work_noise_timer = 0.0
			GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_SEARCH, &"player", survivor_id, 0.28)
	return super.update_work(delta, survivor_id, speed_mult)


func complete_work(_survivor_id: StringName) -> void:
	var loc_id: StringName = GameState.get_active_location_id()
	var unlocked_now: bool = false
	var used_pick: bool = false

	if is_locked:
		used_pick = (active_action_id == &"unlock_lockpick")
		if used_pick:
			if not GameState.consume_active_tool(&"lockpick", 1):
				work_progress = 0.0
				GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "撬锁器不足，开锁失败。", false)
				return
		is_locked = false
		unlocked_now = true
		if _lock_visual != null:
			_lock_visual.visible = false
		if GameState.run_state != null:
			GameState.run_state.mark_world_container_unlocked(interactable_id, loc_id)

	var was_searched: bool = is_searched
	is_searched = true
	work_progress = 0.0
	if not was_searched:
		for gm in _glb_tint_mats:
			ProceduralMaterials.set_material_albedo(gm, ProceduralMaterials.get_material_albedo(gm).darkened(0.28))
		for mi in _body_meshes:
			if is_instance_valid(mi):
				mi.material_override = _searched_mat
	if GameState.run_state != null:
		GameState.run_state.mark_world_container_searched(interactable_id, loc_id)

	if unlocked_now:
		var umsg: String = "用撬锁器打开了%s！" % display_label if used_pick else "用撬棍撬开了%s！" % display_label
		AudioManager.play_sfx(&"lockpick_click" if used_pick else &"crowbar_pry", -2.5 if used_pick else -0.5, 0.05, 0.12)
		GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), umsg, true)
		var unlock_radius: float = ShelterConstants.NOISE_RADIUS_LOCKPICK if used_pick else ShelterConstants.NOISE_RADIUS_CROWBAR
		GameState.emit_noise(global_position, unlock_radius, &"player", _survivor_id, 0.25 if used_pick else 0.95)
	elif has_remaining_loot():
		AudioManager.play_sfx(&"ui_paper", -3.5, 0.05, 0.12)
		GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "打开了%s，发现可用物资！" % display_label, true)
		GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_SEARCH, &"player", _survivor_id, 0.30)
	else:
		GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "%s里空空如也。" % display_label, false)

	if GameState.is_night_scavenge_active():
		GameState.player_loot_activity_spotted_check.emit(global_position, floor_index)

	if has_remaining_loot() or GameState.is_night_scavenge_active():
		if GameState.is_night_scavenge_active():
			GameState.night_loot_panel_requested.emit(interactable_id, display_label)
		elif has_remaining_loot():
			GameState.loot_panel_requested.emit(interactable_id, display_label)

	GameState.interactable_state_changed.emit(interactable_id)


func _process(delta: float) -> void:
	var target_open: float = 1.0 if is_searched else (0.22 * work_progress)
	if absf(_open_anim - target_open) > 0.002:
		_open_anim = lerpf(_open_anim, target_open, clampf(delta * 7.5, 0.0, 1.0))
		_pose_container()


func _pose_container() -> void:
	if _left_door_pivot:
		_left_door_pivot.rotation.y = -_open_anim * 1.42
	if _right_door_pivot:
		_right_door_pivot.rotation.y = _open_anim * 1.18
	if _lid:
		_lid.rotation.x = -_open_anim * 1.36
