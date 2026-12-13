class_name CommunityFacility
extends InteractableBase

## Slot state belongs to the run. This scene only displays it and sends the
## chosen action once the worker actually finishes, so interruption is free.
var slot_id: StringName
var _job: Dictionary
var _leaves: Array[Node3D] = []
var _last_progress := -1.0


func build(slot: StringName, kind: StringName, level: int, pos: Vector3) -> void:
	slot_id = slot
	_job = CommunityProjects.JOBS.get(kind, {})
	setup_base(StringName("%s_%s" % [kind, slot]), RecipeDatabase.get_recipe(kind).name, kind, level,
			5.6 if kind == &"reading" else 1.7)
	position = pos
	$Visual/ModelMount.instantiate_model("res://assets/models/facilities/%s.glb" % kind)
	if kind == &"planter":
		for height in [0.59, 1.24]:
			var sprouts := ModelLibrary.instantiate_model("res://assets/models/facilities/leaves.glb", false, {}, false)
			if sprouts:
				_visual_root.add_child(sprouts)
				sprouts.position.y = height
				_leaves.append(sprouts)
	_sync(true)
	if not _job.is_empty():
		GameState.time_updated.connect(_time_changed)
	register_to_state()


func _exit_tree() -> void:
	if GameState.time_updated.is_connected(_time_changed):
		GameState.time_updated.disconnect(_time_changed)


func _time_changed(_day: int, _minutes: float, _speed: float, _paused: bool) -> void:
	_sync(false)


func _sync(initial: bool) -> void:
	if _job.is_empty() or not is_node_ready() or not is_inside_tree():
		return
	var progress := CommunityProjects.progress(GameState.run_state, slot_id)
	if not initial and progress == _last_progress:
		return
	for sprout in _leaves:
		sprout.visible = progress >= 0
		sprout.scale.y = lerpf(0.08, 1.0, maxf(0, progress))
	if not initial and progress >= 1.0 and _last_progress < 1.0:
		_message("%s可以%s了" % [display_label, _job.collect], true)
	_last_progress = progress
	if not initial:
		GameState.interactable_state_changed.emit(interactable_id)


func has_urgent_alert() -> bool:
	return _last_progress >= 1.0


func get_passive_progress() -> float:
	return clampf(_last_progress, 0.03, 0.99) if _last_progress >= 0 and not has_urgent_alert() else -1.0


func get_icon_variant() -> StringName:
	return _job.output if has_urgent_alert() else interactable_type


func get_context_actions() -> Array[Dictionary]:
	var actions: Array[Dictionary] = []
	if _job.is_empty() or has_urgent_alert():
		return actions
	if _last_progress >= 0:
		actions.append({"id": &"wait", "icon": interactable_type, "label": get_action_tooltip(),
			"enabled": false, "disabled_reason": "到时候再来收吧。"})
	else:
		actions.append({"id": &"start", "icon": _job.output,
			"label": "%s  ·  %s" % [_job.plant, _job.label],
			"enabled": GameState.run_state.has_items(_job.cost), "disabled_reason": "需要" + String(_job.label)})
	return actions


func get_work_status_text() -> String:
	if _job.is_empty():
		return "翻阅旧报"
	return _job.collect if has_urgent_alert() else _job.plant


func get_action_tooltip() -> String:
	if _job.is_empty():
		return "坐下读报，每人每天一次，心情 +%d，疲劳 -4" % CommunityProjects.reading_bonus(GameState.run_state)
	if has_urgent_alert():
		return "收取%s ×%d" % [ItemDatabase.get_item_name(_job.output), CommunityProjects.harvest(GameState.run_state, interactable_type)]
	if _last_progress >= 0:
		var hours := (1.0 - _last_progress) * float(_job.duration) / 60.0
		return "%s  ·  还需 %.1f 小时" % [_job.waiting, maxf(hours, 0.1)]
	return "%s  ·  需要%s" % [display_label, _job.label]


func begin_work(survivor_id: StringName) -> bool:
	var run := GameState.run_state
	if _job.is_empty():
		var reader := run.get_survivor_state(survivor_id)
		if not reader or reader.get_stat("read_day") == run.day:
			_message("今天读过了，明天再来吧。", false)
			return false
	else:
		_sync(false)
		if has_urgent_alert() and active_action_id == &"default":
			active_action_id = &"collect"
		elif active_action_id != &"start" or _last_progress >= 0 or not run.has_items(_job.cost):
			_message(get_action_tooltip(), false)
			return false
	return super.begin_work(survivor_id)


func complete_work(survivor_id: StringName) -> void:
	work_progress = 0.0
	var run := GameState.run_state
	if _job.is_empty():
		if CommunityProjects.read(run, survivor_id):
			GameState.survival_stats_changed.emit(survivor_id)
			AudioManager.play_sfx(&"ui_paper", -4.0)
			_message("心情 +%d   疲劳 -4" % CommunityProjects.reading_bonus(run), true)
	elif CommunityProjects.operate(run, slot_id, active_action_id):
		var took := active_action_id == &"collect"
		_sync(true)
		GameState.inventory_changed.emit()
		AudioManager.play_sfx(&"water_collect", -4.5)
		if took:
			_message("%s +%d" % [ItemDatabase.get_item_name(_job.output), CommunityProjects.harvest(run, interactable_type)], true)
		else:
			_message("%s，%d 小时后可收" % [_job.waiting, int(_job.duration) / 60], true)
	else:
		_message("材料或进度有变，请重新选择。", false)
	GameState.interactable_state_changed.emit(interactable_id)


func _message(text: String, positive: bool) -> void:
	GameState.emit_toast(get_bubble_world_pos() + Vector3.UP * 0.42, text, positive)
