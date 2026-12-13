class_name InteriorDoor
extends InteractableBase

## Interior partition door supporting both Daytime Shelter and Night Scavenging:
## - Daytime: direct single-click toggle (open/close) + auto-open on survivor passthrough
## - Night Scavenging:
##   - Closed unlocked doors offer multi-action choice: Open OR Peek (revealing adjacent room fog!)
##   - Locked doors block navigation and offer: Peek + Lockpick (consumes 1, faster) / Crowbar (reusable)
##     or clear "需要撬锁器或撬棍" disabled hint if neither tool is carried
##   - Unlocking permanently persists into RunState.visited_locations

var integrity: DoorIntegrity
var is_open: bool = false
var is_locked: bool = false
var left_room_id: String = ""
var right_room_id: String = ""

var _hinge_pivot: Node3D
var _closed_hinge: Transform3D
var _lock_visual: ModelMount
var _open_anim: float = 0.0
var _peeking_room_id: String = ""
var _work_noise_timer: float = 0.0
var _work_sfx_timer: float = 0.0


func build_door(
	p_id: StringName,
	p_label: String,
	p_floor: int,
	wall_x: float,
	starts_open: bool,
	mats: ProceduralMaterials,
	starts_locked: bool = false,
	p_left_room: String = "",
	p_right_room: String = ""
) -> void:
	setup_base(p_id, p_label, &"door", p_floor, ShelterConstants.DOOR_TOGGLE_DURATION)
	var fy: float = GameState.get_floor_y(p_floor)
	position = Vector3(wall_x, fy, 0.0)

	is_locked = starts_locked
	if GameState.run_state and GameState.run_state.outbreak:
		integrity = DoorIntegrity.new(GameState.run_state.outbreak, GameState.get_active_location_id(),
				p_id, DoorIntegrity.LOCKED if starts_locked else DoorIntegrity.INTERIOR)
		if is_broken():
			is_locked = false
	is_open = false if is_locked else (starts_open or is_broken())
	left_room_id = p_left_room
	right_room_id = p_right_room
	_open_anim = 1.0 if is_open else 0.0

	var door_w: float = ShelterConstants.DOORWAY_Z_HALF * 2.0 - 0.14
	var door_h: float = ShelterConstants.DOORWAY_HEIGHT - 0.08

	_hinge_pivot = $Visual/DoorHingePivot
	_closed_hinge = _hinge_pivot.transform
	var door_glb: Node3D = $Visual/DoorHingePivot/DoorLeaf.instantiate_model()
	if door_glb != null:
		door_glb.name = "DoorLeafModel"
	else:
		var panel := MeshInstance3D.new()
		panel.name = "DoorLeaf"
		var box := BoxMesh.new()
		box.size = Vector3(0.075, door_h, door_w)
		panel.mesh = box
		panel.material_override = mats.door_mat
		panel.position = Vector3(0.0, door_h * 0.5, door_w * 0.5)
		_hinge_pivot.add_child(panel)

		var handle := MeshInstance3D.new()
		handle.name = "DoorHandle"
		var hbox := BoxMesh.new()
		hbox.size = Vector3(0.16, 0.045, 0.12)
		handle.mesh = hbox
		handle.material_override = mats.metal_ladder
		handle.position = Vector3(0.0, 1.02, door_w - 0.16)
		_hinge_pivot.add_child(handle)

	# Heavy steel padlock + cross latch (visible only while locked, strictly under Visual)
	_lock_visual = $Visual/DoorHingePivot/LockVisual
	var lock_glb: Node3D = _lock_visual.instantiate_model()
	if lock_glb != null:
		lock_glb.name = "PadlockModel"
	else:
		var lock_mat := StandardMaterial3D.new()
		lock_mat.albedo_color = Color(0.74, 0.44, 0.18)
		lock_mat.metallic = 0.55
		lock_mat.roughness = 0.45

		var latch := MeshInstance3D.new()
		latch.name = "LockLatch"
		var lbox := BoxMesh.new()
		lbox.size = Vector3(0.18, 0.16, 0.30)
		latch.mesh = lbox
		latch.material_override = mats.metal_ladder
		latch.position = Vector3(0.0, 1.16, door_w - 0.18)
		_lock_visual.add_child(latch)

		var padlock := MeshInstance3D.new()
		padlock.name = "PadlockBody"
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.20, 0.22, 0.16)
		padlock.mesh = pbox
		padlock.material_override = lock_mat
		padlock.position = Vector3(0.0, 1.04, door_w - 0.10)
		_lock_visual.add_child(padlock)

	_lock_visual.visible = is_locked
	_apply_hinge_angle()
	register_to_state()


## Stand slightly to the left or right of the doorway depending on approach side
func get_interaction_stand_point(from_pos: Vector3) -> Vector3:
	var marker: Marker3D = _stand_point if from_pos.x <= global_position.x else $RightInteractionPoint
	return _project_stand_point(marker)


func is_continuous_action() -> bool:
	return active_action_id == &"peek"


func is_broken() -> bool:
	return integrity != null and integrity.remaining == 0


func can_interact() -> bool:
	return super.can_interact() and (not is_broken() or not GameState.is_night_scavenge_active())


func should_show_bubble() -> bool:
	return can_interact()


func get_passive_progress() -> float:
	if integrity and not is_open and integrity.remaining < integrity.capacity:
		return float(integrity.remaining) / integrity.capacity
	return -1.0


func take_impact(from_left: bool) -> bool:
	if not integrity or is_open or not integrity.strike(from_left):
		return false
	if is_broken():
		# End any peek or unfinished unlock before mutating lock and fog.
		var worker := GameState.get_survivor(active_worker_id) as SurvivorAgent
		if worker and worker.get_active_interactable() == self:
			worker.interrupt_current_task()
		elif is_working():
			cancel_work(active_worker_id)
		var was_locked := is_locked
		is_locked = false
		is_open = true
		_lock_visual.visible = false
		var loc := GameState.get_active_location_id()
		if was_locked:
			GameState.run_state.mark_world_door_unlocked(interactable_id, loc)
			GameState.door_unlocked.emit(interactable_id)
		GameState.run_state.set_world_door_open(interactable_id, true, loc)
		GameState.door_state_changed.emit(interactable_id, true)
	var fog := GameState.active_fog_manager as RoomFogManager
	if not fog or fog.is_interactable_visible(self):
		var chips := preload("res://scripts/outbreak/door_splinters.gd").new()
		_visual_root.add_child(chips)
		chips.scatter(Vector3(0, 0, 0.82), integrity)
		var message := "门被撞开了！" if is_broken() else "撞门 · 还剩 %d 格" % integrity.remaining
		GameState.emit_toast(global_position + Vector3(0, 1.78, 0), message, true)
	GameState.interactable_state_changed.emit(interactable_id)
	return true


func get_context_actions() -> Array[Dictionary]:
	if is_broken():
		if GameState.is_night_scavenge_active():
			return []
		return [integrity.action(false)]
	# Daytime shelter keeps clean instant single-click door toggling
	if not GameState.is_night_scavenge_active():
		return []
	# Open night doors close cleanly in one click
	if is_open and not is_locked:
		return []

	var actions: Array[Dictionary] = []
	if is_locked:
		actions.append({
			"id": &"peek",
			"label": "门缝偷窥",
			"icon": &"peek",
			"enabled": true,
			"disabled_reason": "",
			"accent": false,
		})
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
				"disabled_reason": "这扇门上锁了，需要携带撬锁器或撬棍才能打开。",
				"accent": false,
			})
		return actions

	# Closed unlocked night door: Open OR Peek
	actions.append({
		"id": &"toggle",
		"label": "打开门",
		"icon": &"door_open",
		"enabled": true,
		"disabled_reason": "",
		"accent": true,
	})
	actions.append({
		"id": &"peek",
		"label": "门缝偷窥",
		"icon": &"peek",
		"enabled": true,
		"disabled_reason": "",
		"accent": false,
	})
	return actions


func get_effective_duration() -> float:
	if active_action_id == &"mend":
		return 1.8
	match active_action_id:
		&"unlock_lockpick":
			return ShelterConstants.LOCKPICK_DURATION
		&"unlock_crowbar":
			return ShelterConstants.CROWBAR_DURATION
		&"peek":
			return 9999.0
		_:
			return ShelterConstants.DOOR_TOGGLE_DURATION


func get_work_anim_mode() -> StringName:
	if active_action_id == &"peek":
		return &"peek"
	return &"work"


func get_work_status_text() -> String:
	if active_action_id == &"mend":
		return "修门"
	match active_action_id:
		&"peek":
			return "门缝偷窥中"
		&"unlock_lockpick":
			return "撬锁开门"
		&"unlock_crowbar":
			return "撬棍撬门"
		_:
			return "关门" if is_open else "开门"


func get_action_tooltip() -> String:
	if is_broken():
		return "%s · 门扇已坏 · 木头 1 修补" % display_label
	if is_locked:
		if GameState.has_active_tool(&"lockpick") or GameState.has_active_tool(&"crowbar"):
			return "%s（已上锁 · 点击选择撬锁或偷窥）" % display_label
		return "%s（已上锁 · 需要撬锁器或撬棍，可偷窥）" % display_label
	if GameState.is_night_scavenge_active() and not is_open:
		return "%s（点击选择开门或门缝偷窥）" % display_label
	return "关闭 %s" % display_label if is_open else "打开 %s" % display_label


func get_icon_variant() -> StringName:
	if is_broken():
		return &"workshop"
	if is_locked:
		return &"locked_door"
	return &"door_open" if is_open else &"door_closed"


func get_opposite_room_id(from_x: float) -> String:
	if from_x <= global_position.x:
		return right_room_id
	return left_room_id


func begin_work(survivor_id: StringName) -> bool:
	if is_broken() != (active_action_id == &"mend"):
		return false
	if active_action_id == &"unlock_lockpick":
		if not is_locked or not GameState.has_active_tool(&"lockpick"):
			GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "背包中没有撬锁器。", false)
			return false
	elif active_action_id == &"unlock_crowbar":
		if not is_locked or not GameState.has_active_tool(&"crowbar"):
			GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "背包中没有撬棍。", false)
			return false
	elif active_action_id == &"default" or active_action_id == &"toggle":
		if is_locked:
			GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "这扇门上锁了，需要撬锁器或撬棍。", false)
			return false

	var ok: bool = super.begin_work(survivor_id)
	if ok:
		_work_sfx_timer = 0.0
		if active_action_id == &"unlock_lockpick":
			AudioManager.play_sfx(&"lockpick_click", -3.5, 0.07, 0.15)
		elif active_action_id == &"unlock_crowbar":
			AudioManager.play_sfx(&"crowbar_pry", -1.5, 0.06, 0.20)
	if ok and active_action_id == &"peek":
		var worker: Node = GameState.get_survivor(survivor_id)
		var wx: float = (worker as Node3D).global_position.x if (is_instance_valid(worker) and worker is Node3D) else global_position.x - 0.5
		_peeking_room_id = get_opposite_room_id(wx)
		GameState.peek_state_changed.emit(interactable_id, _peeking_room_id, true)
		GameState.emit_toast(global_position + Vector3(0.0, 1.68, 0.0), "正在透过门缝观察隔壁（点击别处结束）", true)
	return ok


func update_work(delta: float, survivor_id: StringName, speed_mult: float = 1.0) -> bool:
	if active_action_id == &"peek":
		# Peeking stays active continuously until the player moves or chooses another action
		work_progress = 0.0
		return false
	if active_action_id == &"unlock_crowbar" or active_action_id == &"unlock_lockpick":
		_work_sfx_timer += delta
		if active_action_id == &"unlock_crowbar" and _work_sfx_timer >= 0.85:
			_work_sfx_timer = 0.0
			AudioManager.play_sfx(&"crowbar_pry", -1.5, 0.06, 0.25)
		elif active_action_id == &"unlock_lockpick" and _work_sfx_timer >= 0.72:
			_work_sfx_timer = 0.0
			AudioManager.play_sfx(&"lockpick_click", -3.5, 0.08, 0.20)
	if GameState.is_night_scavenge_active():
		_work_noise_timer += delta
		if active_action_id == &"unlock_crowbar" and _work_noise_timer >= 0.72:
			_work_noise_timer = 0.0
			GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_CROWBAR, &"player", survivor_id, 0.92)
		elif active_action_id == &"unlock_lockpick" and _work_noise_timer >= 0.85:
			_work_noise_timer = 0.0
			GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_LOCKPICK, &"player", survivor_id, 0.22)
	return super.update_work(delta, survivor_id, speed_mult)


func cancel_work(survivor_id: StringName) -> void:
	var was_peeking: bool = (active_worker_id == survivor_id and active_action_id == &"peek")
	var old_room: String = _peeking_room_id
	_peeking_room_id = ""
	super.cancel_work(survivor_id)
	if was_peeking:
		GameState.peek_state_changed.emit(interactable_id, old_room, false)


func complete_work(_survivor_id: StringName) -> void:
	if is_broken():
		if active_action_id == &"mend" and integrity.mend(self, _survivor_id):
			is_open = false
			GameState.run_state.set_world_door_open(interactable_id, false)
			GameState.door_state_changed.emit(interactable_id, false)
		super.complete_work(_survivor_id)
		return
	var loc_id: StringName = GameState.get_active_location_id()
	if active_action_id == &"unlock_lockpick" or active_action_id == &"unlock_crowbar":
		var used_pick: bool = (active_action_id == &"unlock_lockpick")
		if used_pick:
			if not GameState.consume_active_tool(&"lockpick", 1):
				work_progress = 0.0
				GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), "撬锁器不足，开锁失败。", false)
				return
		is_locked = false
		is_open = true
		if _lock_visual != null:
			_lock_visual.visible = false
		work_progress = 0.0
		if GameState.run_state != null:
			GameState.run_state.mark_world_door_unlocked(interactable_id, loc_id)
			GameState.run_state.set_world_door_open(interactable_id, true, loc_id)
		var msg: String = "用撬锁器打开了%s！（消耗 1 个撬锁器）" % display_label if used_pick else "用撬棍撬开了%s！" % display_label
		AudioManager.play_sfx(&"lockpick_click" if used_pick else &"crowbar_pry", -2.5 if used_pick else -0.5, 0.05, 0.12)
		GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), msg, true)
		var unlock_radius: float = ShelterConstants.NOISE_RADIUS_LOCKPICK if used_pick else ShelterConstants.NOISE_RADIUS_CROWBAR
		GameState.emit_noise(global_position, unlock_radius, &"player", _survivor_id, 0.25 if used_pick else 0.95)
		GameState.door_unlocked.emit(interactable_id)
		GameState.door_state_changed.emit(interactable_id, true)
		GameState.interactable_state_changed.emit(interactable_id)
		return

	is_open = not is_open
	work_progress = 0.0
	if GameState.run_state != null:
		GameState.run_state.set_world_door_open(interactable_id, is_open, loc_id)
	var toggle_msg: String = "%s已打开。" % display_label if is_open else "%s已关闭。" % display_label
	GameState.emit_toast(global_position + Vector3(0.0, 1.65, 0.0), toggle_msg, false)
	GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_DOOR, &"player", _survivor_id, 0.45)
	GameState.door_state_changed.emit(interactable_id, is_open)
	GameState.interactable_state_changed.emit(interactable_id)


## Called automatically when a moving survivor or NPC passes through a closed UNLOCKED interior door
func auto_open_for_passage(by_npc: bool = false, mover_id: StringName = &"") -> void:
	if is_open or is_locked:
		return
	is_open = true
	if GameState.run_state != null:
		GameState.run_state.set_world_door_open(interactable_id, true, GameState.get_active_location_id())
	GameState.emit_noise(
		global_position,
		ShelterConstants.NOISE_RADIUS_DOOR,
		&"npc" if by_npc else &"player",
		mover_id,
		0.72 if by_npc else 0.45
	)
	GameState.door_state_changed.emit(interactable_id, true)
	GameState.interactable_state_changed.emit(interactable_id)


func _process(delta: float) -> void:
	var target: float = 1.0 if is_open else 0.0
	if absf(_open_anim - target) > 0.002 or (integrity and integrity.recoil > 0.0):
		_open_anim = lerpf(_open_anim, target, clampf(delta * 9.5, 0.0, 1.0))
		_apply_hinge_angle()
		if integrity:
			_hinge_pivot.position.x += integrity.update(delta * GameState.time_scale)


func _apply_hinge_angle() -> void:
	if _hinge_pivot != null:
		_hinge_pivot.transform = PropLayout.door_pose(_closed_hinge, position.x, _open_anim)
		if is_broken():
			_hinge_pivot.rotate_z(0.27 * _open_anim)
			_hinge_pivot.position.y -= 0.19 * _open_anim
