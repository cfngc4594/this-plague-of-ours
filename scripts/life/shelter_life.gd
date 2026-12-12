extends RefCounted

## Daytime gestures and short visits. Only a walk uses gameplay movement.
## A person reading or talking stays IDLE and is immediately available for orders.
signal speak(actor: Node3D, text: String, kind: StringName)
signal chat_ended

const TURN_SECONDS := 3.2
const Voice := preload("res://scripts/life/resident_voice.gd")
const Pose := preload("res://scripts/life/resident_pose.gd")
const LABELS := {
	&"window": "看窗外", &"read": "读书", &"warm": "烤火",
	&"talk": "交谈", &"listen": "倾听", &"bandage": "包扎",
	&"meds": "服药", &"eat": "吃东西",
}

class Resident:
	var actor: SurvivorAgent
	var pose: Pose
	var idle := 0.0
	var next_outing := 0.0
	var next_thought := 0.0
	var last_topic := &""
	var last_outing := &""
	var activity := &""
	var remaining := 0.0
	var approaching := false
	var destination: Vector3
	var anchor: Vector3
	var heater: SimpleHeater

	# Check that this is still our walk before cancelling it. A player command
	# may already have claimed the same actor between two ticks.
	func owns_walk() -> bool:
		if not approaching or actor.state != SurvivorAgent.State.MOVING:
			return false
		if actor.is_running or actor.get_pending_interactable() != null:
			return false
		var points := actor.get_remaining_path_points()
		return not points.is_empty() and points[-1].is_equal_approx(destination)

	func perform(kind: StringName, duration: float, target := Vector3.ZERO) -> void:
		activity = kind
		remaining = duration
		anchor = target
		if not actor.is_busy() and LABELS.has(kind):
			actor.status_label = LABELS[kind]
			GameState.survivor_state_changed.emit(actor.survivor_id, actor.status_label, false)

	func finish() -> void:
		if is_instance_valid(actor):
			if owns_walk() and actor.current_edge_type == NavGraph.EdgeType.WALK:
				actor.interrupt_current_task()
			elif not actor.is_busy() and actor.status_label == LABELS.get(activity, ""):
				actor.status_label = "空闲"
				GameState.survivor_state_changed.emit(actor.survivor_id, actor.status_label, false)
		activity = &""
		approaching = false
		heater = null
		idle = 0.0


var _residents: Dictionary[StringName, Resident] = {}
var _clock := 0.0
var _next_voice := 5.5
var _next_chat := 25.0
var _speaker: Resident
var _partner: Resident
var _lines: Array
var _comforted: Resident
var _completed_chats := 0
var _turn := 0
var _next_line := 0.0


func reset() -> void:
	for resident in _residents.values():
		resident.finish()
		if is_instance_valid(resident.pose):
			resident.pose.stop()
	_residents.clear()
	_speaker = null
	_partner = null
	_comforted = null
	_completed_chats = 0
	_clock = 0.0
	_next_voice = 5.5
	_next_chat = 25.0


func _resident(actor: SurvivorAgent) -> Resident:
	var resident: Resident = _residents.get(actor.survivor_id)
	if resident == null:
		resident = Resident.new()
		resident.actor = actor
		resident.pose = Pose.attach(actor)
		resident.next_outing = _clock + 10.0 + 2.0 * _residents.size()
		_residents[actor.survivor_id] = resident
	return resident


func _present(actor: SurvivorAgent) -> bool:
	if not is_instance_valid(actor) or not actor.is_visible_in_tree():
		return false
	var st := actor.get_survival_state()
	return st != null and st.is_alive and not GameState.run_state.is_survivor_away_helping(actor.survivor_id)


func tick(delta: float, area: GameplayArea) -> void:
	if GameState.is_night_scavenge_active() or not area is ShelterArea or GameState.run_state == null:
		if not _residents.is_empty():
			reset()
		return
	if not GameState.is_clock_running() or delta <= 0.0:
		return
	var dt := delta * GameState.time_scale
	_clock += dt
	for actor in GameState.get_all_survivors():
		if actor is SurvivorAgent:
			var resident := _resident(actor)
			if not _present(actor):
				resident.finish()
				if is_instance_valid(resident.pose):
					resident.pose.stop()
				continue
			_update_activity(resident, dt)
	if _speaker != null:
		_update_chat()
	if not GameState.is_placement_mode:
		_schedule(area)
	for resident in _residents.values():
		if _present(resident.actor) and is_instance_valid(resident.pose):
			resident.pose.advance(dt, resident.activity, resident.anchor, resident.remaining)


func _update_activity(r: Resident, dt: float) -> void:
	var actor := r.actor
	var selected := actor.survivor_id == GameState.selected_survivor_id
	if actor.has_meta(SurvivalSystem.CONSUMPTION_POSE):
		var item: StringName = actor.get_meta(SurvivalSystem.CONSUMPTION_POSE)
		actor.remove_meta(SurvivalSystem.CONSUMPTION_POSE)
		if not actor.is_busy():
			if r == _speaker or r == _partner:
				_end_chat(false)
			r.finish()
			r.perform(item if item in [&"bandage", &"meds"] else &"eat", 2.6)
	if selected and r.activity in [&"warm", &"window", &"read"]:
		r.finish()
	if actor.is_busy():
		r.idle = 0.0
		if not r.owns_walk() and r.activity != &"":
			r.finish()
		return
	r.idle += dt
	if r.approaching:
		if actor.global_position.distance_to(r.destination) > 0.26:
			r.finish()
			return
		r.approaching = false
		r.perform(r.activity, r.remaining, r.anchor)
	if r.activity == &"warm" and (not is_instance_valid(r.heater) or not r.heater.is_burning() or r.heater.is_working()):
		r.finish()
	if r.activity != &"" and r != _speaker and r != _partner:
		r.remaining -= dt
		if r.remaining <= 0.0:
			r.finish()


func _schedule(area: ShelterArea) -> void:
	for r in _residents.values():
		if not _present(r.actor) or r.actor.is_busy() or r == _speaker or r == _partner:
			continue
		if r.activity == &"" and r.idle > 5.0 and r.actor.survivor_id != GameState.selected_survivor_id:
			if _clock >= _next_chat and _clock >= _next_voice and _speaker == null:
				_next_chat = _clock + 2.0
				for other in _residents.values():
					if other == r or other.idle < 5.0 or other.activity != &"" or not _present(other.actor):
						continue
					if _nearby(r.actor.global_position, other.actor.global_position, 4.0) and invite_talk(r.actor, other.actor):
						return
			if _clock >= r.next_outing:
				r.next_outing = _clock + 32.0
				_choose_place(r, area)
		if _speaker == null and _clock >= _next_voice and _clock >= r.next_thought and r.idle > 2.0 and not r.approaching:
			_think(r)


func _think(r: Resident) -> void:
	var st := r.actor.get_survival_state()
	var topics: Array[StringName] = []
	if r.activity in [&"window", &"read", &"warm"]:
		topics.append(r.activity)
	elif r.activity != &"":
		return
	if GameState.run_state.get_indoor_temperature() < ShelterConstants.COLD_DANGER_TEMP_C:
		topics.append(&"cold")
	if st.mood < 45.0:
		topics.append(&"sad")
	if st.illness >= 25.0:
		topics.append(&"illness")
	if st.injury >= 25.0:
		topics.append(&"injury")
	if st.hunger >= 50.0:
		topics.append(&"hungry")
	if st.fatigue >= 45.0:
		topics.append(&"tired")
	topics.append(&"idle")
	topics.erase(r.last_topic)
	r.next_thought = _clock + 36.0
	if topics.is_empty():
		return
	r.last_topic = topics.front()
	_next_voice = _clock + 15.0
	speak.emit(r.actor, Voice.thought(st.survivor_id, r.last_topic), &"thought")


## Don't cross a closed door or change floors just to pass the time.
func _nearby(a: Vector3, b: Vector3, radius: float) -> bool:
	if absf(a.y - b.y) > 0.12 or absf(a.x - b.x) > radius:
		return false
	for door in GameState.get_all_interactables():
		if door is InteriorDoor and not door.is_open and absf(door.global_position.y - a.y) < 0.2:
			if (door.global_position.x - a.x) * (door.global_position.x - b.x) <= 0.0:
				return false
	return true


func _choose_place(r: Resident, area: ShelterArea) -> void:
	var here := r.actor.global_position
	if r.last_outing != &"warm":
		for heater in GameState.get_all_interactables():
			if heater is SimpleHeater and heater.is_burning() and not heater.is_working():
				if _visit(r, &"warm", heater.global_position):
					r.heater = heater
					return
	var sofa := area.get_node_or_null("InteriorDecorVisual/UpperFloor/Sofa13") as Node3D
	if sofa != null and r.last_outing != &"read" and _visit(r, &"read", sofa.to_global(Vector3(-0.12, 0, 0.15))):
		return
	for bay in ShelterLayoutConfig.get_room_bays():
		if not bay.get("has_window", false) or bay.has("stair_cutout"):
			continue
		var target := Vector3(bay.window_x, GameState.get_floor_y(bay.floor), -1.2)
		if not _nearby(here, target, 4.0):
			continue
		# A facility placed under this window takes precedence.
		var free := true
		for slot in ShelterLayoutConfig.get_build_slots():
			if slot.floor == bay.floor and absf(slot.x - target.x) < 0.95 and GameState.run_state.is_slot_occupied(slot.id):
				free = false
				break
		if free and _visit(r, &"window", target):
			return


func _visit(r: Resident, kind: StringName, anchor: Vector3) -> bool:
	if not _nearby(r.actor.global_position, anchor, 4.5):
		return false
	var point := Vector3(anchor.x, anchor.y, ShelterConstants.PLAY_Z)
	for other in _residents.values():
		if other == r or not _present(other.actor):
			continue
		if other.actor.global_position.distance_to(point) < 0.72:
			return false
		if other.activity == kind and other.anchor.distance_to(anchor) < 0.7:
			return false
	if not _approach(r, point):
		return false
	r.last_outing = kind
	r.perform(kind, 11.0, anchor)
	return true


func _approach(r: Resident, point: Vector3) -> bool:
	r.destination = point
	if r.actor.global_position.distance_to(point) < 0.15:
		return true
	r.approaching = r.actor.command_move_to(point)
	return r.approaching


## A direct invitation may involve different floors. Only move the inviter.
func invite_talk(actor: SurvivorAgent, other: SurvivorAgent) -> bool:
	if _speaker != null or actor == other or GameState.is_placement_mode:
		return false
	if not GameState.is_clock_running() or GameState.is_night_scavenge_active():
		return false
	if not _present(actor) or not _present(other) or actor.is_busy() or other.is_busy():
		return false
	var a := _resident(actor)
	var b := _resident(other)
	var target := other.global_position
	var direction := -1.0 if actor.global_position.x < target.x else 1.0
	var level := roundi(target.y / ShelterConstants.FLOOR_HEIGHT)
	if absf(target.y - GameState.get_floor_y(level)) > 0.08:
		return false
	var bounds := GameState.get_floor_x_bounds(level)
	if target.x + direction < bounds.x or target.x + direction > bounds.y:
		direction *= -1.0
	var stand := target + Vector3(direction, 0.0, 0.0)
	if not _nearby(target, stand, 1.1):
		stand = target - Vector3(direction, 0.0, 0.0)
		if not _nearby(target, stand, 1.1) or stand.x < bounds.x or stand.x > bounds.y:
			return false
	a.finish()
	b.finish()
	if not _approach(a, stand):
		return false
	_speaker = a
	_partner = b
	var my_mood := actor.get_survival_state().mood
	var their_mood := other.get_survival_state().mood
	if minf(my_mood, their_mood) < 45.0:
		_comforted = a if my_mood < their_mood else b
	var opener := other if _comforted == a else actor
	_lines = Voice.exchange(String(opener.survivor_id), _comforted != null, _completed_chats + GameState.run_state.day)
	_turn = 0
	_next_line = _clock + 0.45
	return true


func _update_chat() -> void:
	var a := _speaker.actor
	var b := _partner.actor
	if not _present(a) or not _present(b) or b.is_busy():
		_end_chat(false)
		return
	if _speaker.owns_walk():
		_next_line = _clock + 0.45
		return
	if a.is_busy() or not _nearby(a.global_position, b.global_position, 1.6):
		_end_chat(false)
		return
	a.facing_x = 1.0 if a.global_position.x < b.global_position.x else -1.0
	b.facing_x = -a.facing_x
	if _clock < _next_line:
		return
	if _turn == _lines.size():
		_end_chat(true)
		return
	var first := _partner if _comforted == _speaker else _speaker
	var talking := first if _turn != 1 else (_speaker if first == _partner else _partner)
	var listening := _speaker if talking == _partner else _partner
	for r in [_speaker, _partner]:
		if is_instance_valid(r.pose):
			r.pose.chat_turn = _turn
			r.pose.discouraged = r == _comforted
	talking.perform(&"talk", TURN_SECONDS)
	listening.perform(&"listen", TURN_SECONDS)
	speak.emit(talking.actor, _lines[_turn], &"speech")
	_turn += 1
	_next_line = _clock + TURN_SECONDS


func _end_chat(completed: bool) -> void:
	chat_ended.emit()
	if completed:
		_completed_chats += 1
		var day := GameState.run_state.day
		if _comforted:
			_comforted.actor.get_survival_state().receive_comfort(day)
		for r in [_speaker, _partner]:
			var companion: Resident = _partner if r == _speaker else _speaker
			var note := "和%s聊了一会儿，屋里总算有点人声了。" % companion.actor.display_name
			if _comforted:
				if r != _comforted:
					note = "我陪%s待了一会儿。能做的只有听着。" % companion.actor.display_name
				else:
					note = "%s肯留下来听我说话。我觉得好过了一些。" % companion.actor.display_name
			r.actor.get_survival_state().add_journal_entry(day, note)
			GameState.survival_stats_changed.emit(r.actor.survivor_id)
	_speaker.finish()
	_partner.finish()
	_speaker = null
	_partner = null
	_comforted = null
	_next_chat = _clock + 44.0
	_next_voice = _clock + 12.0
