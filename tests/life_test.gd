extends Node

## No user saves, wall-clock waits or global scene transitions. Step the actual
## resident controllers, then let Godot evaluate their post-animation poses.
const Life := preload("res://scripts/life/shelter_life.gd")
const SHELTER := preload("res://scenes/world/shelter.tscn")
var _life := Life.new()
var _area: ShelterArea
var _a: SurvivorAgent
var _b: SurvivorAgent
var _speeches: Array[StringName] = []
var _thoughts: Array[String] = []
var _passed := 0
var _failed := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error("[FAIL] " + detail)


func _run() -> void:
	GameState.reset_runtime(true)
	_area = SHELTER.instantiate()
	add_child(_area)
	_area.populate()
	_a = GameState.get_survivor(&"pavle")
	_b = GameState.get_survivor(&"katia")
	_a.set_process(false)
	_b.set_process(false)
	_life.speak.connect(_on_speak)
	_journal()
	await _passive()
	await _conversation()
	await _consumables()
	await _places()
	_night()
	_life.reset()
	GameState.reset_scene_registries()
	_area.queue_free()
	await get_tree().process_frame
	print("=== Shelter life: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _on_speak(actor: Node3D, line: String, kind: StringName) -> void:
	if kind == &"speech":
		_speeches.append(actor.survivor_id)
	else:
		_thoughts.append(line)


func _advance(seconds: float) -> void:
	for step in roundi(seconds * 30.0):
		if GameState.is_clock_running():
			_a.step_simulation(GameState.time_scale / 30.0)
			_b.step_simulation(GameState.time_scale / 30.0)
		_life.tick(1.0 / 30.0, _area)


func _journal() -> void:
	var st := _a.get_survival_state()
	_check(st.journal.size() == 1 and st.journal_unread, "arrival written")
	_check(st.get_background() != _b.get_survival_state().get_background(), "individual background")
	st.journal_unread = false
	GameState.record_survivor_stat(_a.survivor_id, "rubble_cleared")
	_check(st.journal.size() == 2 and st.journal_unread, "work added a diary entry")
	st.journal_unread = false
	GameState.record_survivor_stat(_a.survivor_id, "rubble_cleared")
	_check(st.journal.size() == 2 and not st.journal_unread and st.get_stat("rubble_cleared") == 2, "repeat work does not spam")
	var restored := RunState.new()
	_check(restored.from_json(GameState.run_state.to_json()), "run round trip")
	var other := restored.get_survivor_state(_a.survivor_id)
	_check(st.journal == other.journal and not other.journal_unread, "entries and read flag persisted")
	other.from_dict({"survivor_id": "pavle", "history": {"joined_day": 2}})
	_check(other.journal.is_empty() and not other.journal_unread, "legacy save has no invented entries")
	for day in 50:
		other.add_journal_entry(day + 1, "简记")
	_check(other.journal.size() == SurvivorSurvivalState.JOURNAL_LIMIT and other.journal.back().contains("50"), "bounded oldest-first log")


func _passive() -> void:
	var initial := _a.position
	GameState.push_modal_pause()
	_advance(35)
	_check(_thoughts.is_empty() and _b.status_label == "空闲", "modal pauses life")
	GameState.pop_modal_pause()
	_advance(8)
	_check(_thoughts.size() == 1 and _a.position == initial, "thought without moving selected resident")
	_advance(7)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_thoughts.size() == 1, "global thought cooldown")
	_check(_b.status_label == "看窗外" and _b.head_position().z < -0.65, "visible window pose")
	_check(_b.position.z == ShelterConstants.PLAY_Z and not _b.is_busy(), "window leaves agent available")
	GameState.select_survivor(_b.survivor_id)
	_advance(0.2)
	_check(_b.status_label == "空闲", "selection cancels outing")
	GameState.select_survivor(_a.survivor_id)


func _conversation() -> void:
	_life.reset()
	var st := _b.get_survival_state()
	var old_size := st.journal.size()
	var friend_mood := _a.get_survival_state().mood
	st.mood = 17.0
	_check(_life.invite_talk(_a, _b), "cross-floor invitation")
	_check(not _life.invite_talk(_a, _b), "one conversation at a time")
	# Cross-floor travel includes acceleration and turns. Wait for completion
	# within a bounded interval rather than assuming constant walking speed.
	for step in 240:
		_advance(0.1)
		if _life._speaker == null:
			break
	_check(_speeches == [&"pavle", &"katia", &"pavle"], "three alternating lines")
	_check(absf(_a.position.x - _b.position.x) > 0.75 and _a.facing_x == -_b.facing_x, "face each other without overlapping")
	_check(st.journal.size() == old_size + 1 and st.journal.back().contains(_a.display_name), "comfort recorded")
	_check(st.mood == 20.0 and _a.get_survival_state().mood == friend_mood, "only distressed listener gains three mood")
	var restored := SurvivorSurvivalState.new()
	restored.from_dict(st.to_dict())
	restored.receive_comfort(GameState.run_state.day)
	_check(restored.mood == 20.0, "reload does not bypass comfort limit")
	restored.receive_comfort(GameState.run_state.day + 1)
	_check(restored.mood == 23.0, "comfort is available again tomorrow")
	_check(_life.invite_talk(_a, _b), "second invitation")
	_advance(1.5)
	await get_tree().process_frame
	await get_tree().process_frame
	var pose := _life._resident(_a).pose
	var elbow := pose.BONES.find("LeftLowerArm" if _a.facing_x < 0.0 else "RightLowerArm")
	var raised := pose._last[elbow].basis.get_rotation_quaternion()
	var gesture_time := pose._time
	GameState.push_modal_pause()
	_advance(3.2)
	GameState.pop_modal_pause()
	_check(pose._time == gesture_time and _speeches.size() == 4, "pause holds the gesture and line")
	_advance(1.54)
	await get_tree().process_frame
	await get_tree().process_frame
	var lowered := pose._last[elbow].basis.get_rotation_quaternion()
	_check(raised.angle_to(lowered) > 0.45 and _a.status_label == "交谈", "arm lowers before the other person replies")
	_b.command_move_to(Vector3(-7.0, 3.2, 0), true)
	_advance(5.0)
	_check(_speeches.size() == 4 and st.journal.size() == old_size + 1, "interrupt before response")
	_check(is_equal_approx(_b.position.x, -7.0), "player movement retained")
	_life.reset()
	_a.position = Vector3(-5.85, 3.2, 0)
	_advance(50.0)
	_check(_speeches.size() >= 6, "nearby people can start a conversation")
	_check(st.mood == 20.0, "no repeated comfort bonus")
	_life.reset()
	st.mood = 60.0
	_check(_life.invite_talk(_a, _b), "normal chat")
	_advance(14)
	_check(st.mood == 60.0 and _a.get_survival_state().mood == friend_mood, "normal chat leaves mood alone")
	_a.get_survival_state().mood = 24.0
	_check(_life.invite_talk(_a, _b), "a distressed resident can ask for support")
	_advance(1.2)
	_a.command_move_to(Vector3(-7.4, 3.2, 0))
	_advance(12)
	_check(_a.get_survival_state().mood == 24.0, "interrupted conversation awards nothing")
	_check(_life.invite_talk(_a, _b), "retry after interruption")
	_advance(14)
	_check(_a.get_survival_state().mood == 27.0 and st.mood == 60.0, "support the inviter when appropriate")
	_life.reset()
	await get_tree().process_frame


func _consumables() -> void:
	GameState.run_state.add_item(&"meds", 1)
	GameState.push_modal_pause()
	var result := GameState.use_item_on_survivor(&"meds", _b.survivor_id)
	_advance(4)
	_check(result.ok and _b.status_label == "空闲", "medicine cue waits for inventory to close")
	GameState.pop_modal_pause()
	_advance(1.2)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_b.status_label == "服药" and _b.find_child("Handheld", true, false).visible, "medicine has a visible cup")
	_b.command_move_to(Vector3(-6.2, 3.2, 0))
	_advance(0.1)
	_check(not _b.find_child("Handheld", true, false).visible and _b.is_busy(), "moving immediately removes prop")
	_advance(1.0)
	GameState.run_state.add_item(&"bandage", 1)
	GameState.use_item_on_survivor(&"bandage", _a.survivor_id)
	_advance(0.5)
	_check(_a.status_label == "包扎", "bandage gesture")
	_advance(3.0)
	GameState.use_item_on_survivor(&"cooked_food", _a.survivor_id)
	_advance(1.0)
	_check(_a.status_label == "吃东西", "food gesture")
	_life.reset()


func _places() -> void:
	_a.position = Vector3(-5.5, 0, 0)
	_b.position = Vector3(-2.3, 3.2, 0)
	_advance(14.5)
	await get_tree().process_frame
	await get_tree().process_frame
	var book := _b.find_child("Notebook", true, false) as Node3D
	_check(book != null and book.visible and _b.status_label == "读书", "reading prop visible")
	_check(_b.head_position().y < 4.7 and _b.head_position().z < -1.0, "seated at the actual sofa")
	_b.command_move_to(_b.position + Vector3(0.9, 0.0, 0.0))
	# Simulate input between the last life tick and a rendered frame.
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not book.visible and _b.head_position().y < 4.7, "a late order starts from sitting without a standing flash")
	_advance(0.14)
	await get_tree().process_frame
	await get_tree().process_frame
	var pose := _life._resident(_b).pose
	_check(not book.visible and _b.is_busy(), "walking immediately closes the book")
	_check(pose._last[0].origin.y > 0.72, "hips return to the walking clip before the arms finish blending")
	_advance(0.35)
	_check(not pose.active and not _b.has_meta(&"life_head"), "walking fully releases the seated pose")
	_b.interrupt_current_task()
	_life.reset()
	for pair in [[&"slot_g_left", &"heater"], [&"slot_g_right", &"bed"]]:
		GameState.run_state.set_slot_facility(pair[0], pair[1])
		GameState.facility_built.emit(pair[0], pair[1])
	GameState.run_state.set_facility_state(&"slot_g_left", {"fuel": 1.5})
	GameState.select_survivor(_b.survivor_id)
	_advance(14)
	_check(_a.status_label == "烤火" and not _a.is_busy(), "warm by an active heater")
	GameState.run_state.set_facility_state(&"slot_g_left", {"fuel": 0.0})
	_advance(0.1)
	_check(_a.status_label == "空闲", "stop warming at an extinguished heater")
	var bed := GameState.get_interactable(&"bed_slot_g_right") as BedFacility
	_a.position = bed.get_interaction_stand_point(_a.position)
	_a.facing_x = -1
	_check(_a.command_interact_with(bed), "use the bed")
	_advance(1.2)
	await get_tree().process_frame
	await get_tree().process_frame
	var head := _a.head_position() - bed.global_position
	_check(head.x < -0.40 and head.y < 1.0 and absf(head.z) < 0.32, "head over pillow regardless of approach")
	var hinge: Node3D = GameState.get_interactable(&"door_g_east").get_node("Visual/DoorHingePivot")
	var tip := hinge.to_global(Vector3(0, 0, 1.22))
	_check(tip.z < -1.6 and tip.x < bed.global_position.x - 0.8, "open panel clears the bed")
	_check(_a.is_sleeping() and not _life.invite_talk(_b, _a), "cannot interrupt sleep to chat")
	_a.interrupt_current_task()


func _night() -> void:
	_life.reset()
	GameState.game_mode = GameSession.GameMode.NIGHT_SCAVENGE
	var count := _speeches.size() + _thoughts.size()
	var pos := _a.position
	_advance(60)
	_check(_a.position == pos and count == _speeches.size() + _thoughts.size(), "no night actions")
	_check(not _life.invite_talk(_a, _b), "night blocks invitations")
	_check(not _a.has_meta(&"life_head"), "pose cleanup")
