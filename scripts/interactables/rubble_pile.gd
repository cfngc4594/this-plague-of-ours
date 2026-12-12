class_name RubblePile
extends InteractableBase

## Clearable & destructible rubble heap.
## - Automatically acquires a free Shovel from OUR THINGS (day) or Night Backpack (night),
##   strictly capping concurrent shovel users to the owned shovel count!
## - Completion releases the shovel, destroys the rubble pile, records it in RunState,
##   and emits cleared_with_loot so salvage becomes an inspectable LootBundle.

signal cleared_with_loot(container_id: StringName, label: String, floor_idx: int, world_pos: Vector3)

var _dust: CPUParticles3D
var _debris_group: Node3D
var _used_shovel: bool = false
var _shovel_holder_id: StringName = &""
var _work_noise_timer: float = 0.0
var _work_sfx_timer: float = 0.0


func build_rubble(p_id: StringName, p_label: String, p_floor: int, pos: Vector3, mats: ProceduralMaterials) -> void:
	setup_base(p_id, p_label, &"rubble", p_floor, ShelterConstants.RUBBLE_CLEAR_DURATION)
	position = pos

	_debris_group = $Visual/DebrisCluster
	var glb_inst: Node3D = $Visual/DebrisCluster/ModelMount.instantiate_model()
	if glb_inst != null:
		glb_inst.name = "RubbleModel"
		# Deterministic subtle yaw variation per rubble ID so adjacent piles look uniquely organic
		PropLayout.orient_rubble(glb_inst, p_id)
	else:
		var blocks: Array[Dictionary] = [
			{"size": Vector3(1.15, 0.42, 0.92), "pos": Vector3(0.0, 0.21, 0.0), "rot": Vector3(0.0, 0.15, 0.06), "mat": mats.rubble_mat},
			{"size": Vector3(0.76, 0.38, 0.68), "pos": Vector3(-0.24, 0.48, -0.06), "rot": Vector3(0.12, -0.3, -0.18), "mat": mats.rubble_mat},
			{"size": Vector3(0.68, 0.34, 0.62), "pos": Vector3(0.28, 0.42, 0.08), "rot": Vector3(-0.1, 0.42, 0.24), "mat": mats.rubble_mat},
			{"size": Vector3(0.45, 0.28, 0.42), "pos": Vector3(0.04, 0.68, -0.02), "rot": Vector3(0.18, 0.6, -0.22), "mat": mats.rubble_mat},
			{"size": Vector3(1.32, 0.10, 0.16), "pos": Vector3(0.08, 0.54, 0.18), "rot": Vector3(0.14, 0.32, -0.34), "mat": mats.wood_stairs},
			{"size": Vector3(0.95, 0.09, 0.14), "pos": Vector3(-0.18, 0.62, -0.12), "rot": Vector3(-0.15, -0.45, 0.28), "mat": mats.wood_dark},
		]
		for i in range(blocks.size()):
			var b: Dictionary = blocks[i]
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d" % i
			var box := BoxMesh.new()
			box.size = b["size"]
			mi.mesh = box
			mi.material_override = b["mat"]
			mi.position = b["pos"]
			mi.rotation = b["rot"]
			_debris_group.add_child(mi)

	_dust = CPUParticles3D.new()
	_dust.name = "MortarDust"
	_dust.amount = 16
	_dust.lifetime = 0.54
	_dust.explosiveness = 0.65
	_dust.direction = Vector3.UP
	_dust.spread = 74
	_dust.initial_velocity_min = 0.54
	_dust.initial_velocity_max = 1.35
	_dust.gravity = Vector3(0.0, -3.65, 0.0)
	_dust.scale_amount_min = 0.35
	_dust.scale_amount_max = 1.64
	var flake := QuadMesh.new()
	flake.size = Vector2(0.036, 0.041)
	var grit := StandardMaterial3D.new()
	grit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grit.albedo_color = Color(0.64, 0.60, 0.55, 0.68)
	grit.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grit.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	flake.material = grit
	_dust.mesh = flake
	_dust.emitting = false
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_dust)
	register_to_state()


func _exit_tree() -> void:
	_release_shovel_if_held()


func is_using_shovel() -> bool:
	return _used_shovel


func _has_available_shovel() -> bool:
	if is_working():
		return _used_shovel
	return GameState.is_tool_available_for(&"shovel")


func _release_shovel_if_held() -> void:
	if _used_shovel and _shovel_holder_id != &"":
		GameState.release_tool(&"shovel", _shovel_holder_id)
	_used_shovel = false
	_shovel_holder_id = &""


func get_effective_duration() -> float:
	if _has_available_shovel():
		return ShelterConstants.RUBBLE_SHOVEL_DURATION
	return ShelterConstants.RUBBLE_CLEAR_DURATION


func begin_work(survivor_id: StringName) -> bool:
	var ok: bool = super.begin_work(survivor_id)
	if ok:
		_work_noise_timer = 0.0
		_work_sfx_timer = 0.0
		if GameState.acquire_tool(&"shovel", survivor_id):
			_used_shovel = true
			_shovel_holder_id = survivor_id
		else:
			_used_shovel = false
			_shovel_holder_id = &""
			if GameState.has_active_tool(&"shovel"):
				GameState.emit_toast(global_position + Vector3(0.0, 1.55, 0.0), "铁铲正被同伴使用，改为徒手清理。", false)
		AudioManager.play_sfx(&"rubble_shovel" if _used_shovel else &"rubble_hand", -2.5 if _used_shovel else -3.5, 0.07, 0.18)
		if GameState.is_night_scavenge_active():
			GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_RUBBLE, &"player", survivor_id, 0.78)
	return ok


func update_work(delta: float, survivor_id: StringName, speed_mult: float = 1.0) -> bool:
	_work_sfx_timer += delta
	var sfx_interval: float = 0.72 if _used_shovel else 0.84
	if _work_sfx_timer >= sfx_interval:
		_work_sfx_timer = 0.0
		AudioManager.play_sfx(&"rubble_shovel" if _used_shovel else &"rubble_hand", -2.5 if _used_shovel else -3.5, 0.08, 0.20)
	if GameState.is_night_scavenge_active():
		_work_noise_timer += delta
		if _work_noise_timer >= 0.75:
			_work_noise_timer = 0.0
			GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_RUBBLE, &"player", survivor_id, 0.78)
	return super.update_work(delta, survivor_id, speed_mult)


func cancel_work(survivor_id: StringName) -> void:
	if active_worker_id == survivor_id:
		_release_shovel_if_held()
	super.cancel_work(survivor_id)


func get_work_status_text() -> String:
	return "铁铲清废墟" if _used_shovel else "徒手清废墟"


func get_action_tooltip() -> String:
	if is_working():
		return "正在%s %s..." % ["用铁铲清理" if _used_shovel else "徒手清理", display_label]
	if GameState.is_tool_available_for(&"shovel"):
		return "清理 %s（可用铁铲 · 加速）" % display_label
	if GameState.has_active_tool(&"shovel"):
		return "徒手清理 %s（铁铲正被同伴占用）" % display_label
	return "徒手清理 %s" % display_label


func _on_work_progress_visual(progress: float) -> void:
	if _debris_group == null:
		return
	var scale_y := lerpf(1.0, 0.24, progress)
	_debris_group.scale = Vector3(1.0 - progress * 0.22, scale_y, 1.0 - progress * 0.15)
	_dust.position = Vector3(-0.16, 0.62 * scale_y, 0.53)
	_dust.emitting = progress > 0.0 and progress < 1.0


func complete_work(_survivor_id: StringName) -> void:
	var used_shovel_now: bool = _used_shovel
	_release_shovel_if_held()
	is_destroyed = true
	work_progress = 0.0
	var toast_pos: Vector3 = global_position + Vector3(0.0, 1.4, 0.0)
	var msg: String = "用铁铲快速清理了%s！" % display_label if used_shovel_now else "%s已清理完毕。" % display_label
	AudioManager.play_sfx(&"rubble_shovel" if used_shovel_now else &"rubble_hand", -1.5 if used_shovel_now else -2.5, 0.06, 0.12)
	GameState.emit_toast(toast_pos, msg, true)
	GameState.emit_noise(global_position, ShelterConstants.NOISE_RADIUS_RUBBLE, &"player", _survivor_id, 0.85)

	var loc_id: StringName = GameState.get_active_location_id()
	if GameState.run_state != null:
		GameState.record_survivor_stat(_survivor_id, "rubble_cleared", 1)
		GameState.run_state.mark_world_rubble_cleared(interactable_id, loc_id)
		if GameState.run_state.has_world_container_loot(interactable_id, loc_id):
			cleared_with_loot.emit(interactable_id, display_label + "碎料", floor_index, position)

	GameState.unregister_interactable(interactable_id)
	queue_free()
