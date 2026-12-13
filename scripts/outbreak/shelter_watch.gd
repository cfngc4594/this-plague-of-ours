class_name ShelterWatch
extends Node3D

## GameFlow advances the watch with the same clock as the residents.
## The approach, gate and retreat are in world space, outside NavGraph.
enum Stage { QUIET, WARNING, APPROACH, BATTER, ENTER, SEARCH, RETREAT, CLEAR }

signal resident_caught(actor: SurvivorAgent, amount: float)
signal warning
signal passed

const CURB := -13.5
const STOOP := -9.91
const INSIDE := ShelterLayoutConfig.WALKABLE_X_MIN
const MIN_SWEEP := 23.0
const MAX_QUIET := 40.0
const ENTRY_WARNING := 7.0
# A patrol that has gone down the street can circle back after a few
# in-game hours, but never start an unfinishable chain at dusk.
const RETURN_GAP := 210.0
const LAST_RETURN := ShelterConstants.DAY_END_MINUTES - 150.0

var stage := Stage.QUIET
var residents := TurnedResidents.new()
var hunter: InfectedAgent
var front: FrontDoorVisitor
var seconds := 0.0
var hits := 0
var quiet := 0.0
var alarmed := false
var returned := false
var _circle_at := 0.0
var _floorplan: NavGraph
var _day: int
var _state: OutbreakState
var _kind := &"listener"


func setup(gate: FrontDoorVisitor, graph: NavGraph) -> void:
	front = gate
	_floorplan = graph
	_state = GameState.run_state.outbreak
	add_child(residents)
	residents.floorplan = graph
	residents.gate = gate
	residents.curb = CURB
	residents.caught.connect(resident_caught.emit)
	begin_day()


func begin_day() -> void:
	_remove_hunter()
	_day = GameState.run_state.day
	residents.sync()
	front.refresh_integrity()
	stage = Stage.QUIET
	hits = 0
	seconds = 0
	quiet = 0
	alarmed = false
	returned = false
	_circle_at = 0.0
	_set_flags()


func resident_turned() -> void:
	residents.sync()
	_set_flags()
	_slow_down()


func _set_flags(only_if_changed := false) -> void:
	var danger := stage not in [Stage.QUIET, Stage.CLEAR] or residents.alarm()
	var blocked := (stage >= Stage.BATTER and stage <= Stage.RETREAT) or residents.at_gate()
	if only_if_changed and danger == _state.active and blocked == _state.entry_busy:
		return
	if blocked and not _state.entry_busy:
		front.suspend_work()
	if danger and not _state.active:
		_slow_down()
	_state.active = danger
	_state.entry_busy = blocked
	GameState.visitor_state_changed.emit(GameState.run_state.visitor_state)


func _remove_hunter() -> void:
	if is_instance_valid(hunter):
		GameState.unregister_npc(hunter.npc_id)
		remove_child(hunter)
		hunter.queue_free()
	hunter = null


func _spawn() -> void:
	# Don't preload the full NPC scene in every classic shelter (including
	# editor previews). The scene itself references the character registry.
	hunter = load("res://scenes/characters/infected.tscn").instantiate() as InfectedAgent
	add_child(hunter)
	hunter.set_process(false)
	var spec := OutbreakSites.profile(&"street", _kind, 0, CURB)
	hunter.configure(spec, _floorplan, ShelterLayoutConfig.get_room_bays())
	hunter.mind.check_landings = true
	hunter.position.x = CURB
	hunter.outside = true
	hunter.caught.connect(resident_caught.emit)


func _warn() -> void:
	returned = stage == Stage.CLEAR
	stage = Stage.WARNING
	quiet = 0.0
	hits = 0
	seconds = ENTRY_WARNING
	alarmed = _state.street.level >= StreetNoise.NOTICE
	_kind = OutbreakSites.street_kind(_day)
	_set_flags()
	# A visitor ducks away at the warning. Residents already fixing the
	# gate still have until the searcher actually reaches the doorstep.
	if not DoorIntegrity.is_upkeep(front.active_action_id):
		front.suspend_work()
	_slow_down()
	AudioManager.play_sfx(&"street_warning", -1.0, 0.04, 0.5, Vector3(CURB, 0, 0))
	warning.emit()
	var text := "动静太大，把它引回来了！" if returned else "街口有人往这栋楼来了！"
	GameState.emit_toast(front.get_bubble_world_pos(), text, true)


func may_return(later := false) -> bool:
	var now := GameState.run_state.day_minutes
	if stage != Stage.CLEAR or returned or _day < 3 or _circle_at > LAST_RETURN:
		return false
	return now <= LAST_RETURN and (later or now >= _circle_at)


func _slow_down() -> void:
	if GameState.time_scale > 1.0:
		GameState.set_time_scale(1.0)


func tick(delta: float) -> void:
	var rs := GameState.run_state
	if not rs or not GameState.is_clock_running() or GameState.is_night_scavenge_active():
		return
	if _day != rs.day:
		begin_day()
	if not rs.has_any_alive_survivor():
		return
	if not residents.agents.is_empty():
		residents.tick(delta)
		if not GameState.is_clock_running():
			return
		_set_flags(true)
	if stage == Stage.CLEAR:
		if may_return() and _state.street.level >= StreetNoise.ALARM:
			_warn()
		return
	if stage == Stage.QUIET:
		if _state.street.patrol_due(rs.day, rs.day_minutes):
			_warn()
		return
	# Keep a caller's chance to trade if they had to take cover.
	if rs.visitor_state.has("leave_minutes"):
		rs.visitor_state.leave_minutes = minf(ShelterConstants.DAY_END_MINUTES,
				float(rs.visitor_state.leave_minutes) + delta * GameState.daytime_rate())
	alarmed = alarmed or _state.street.level >= StreetNoise.NOTICE
	match stage:
		Stage.WARNING:
			seconds -= delta
			if seconds <= 0.0:
				stage = Stage.APPROACH
				_spawn()
		Stage.APPROACH:
			hunter.street_step(delta, STOOP, false)
			if is_equal_approx(hunter.position.x, STOOP):
				stage = Stage.BATTER if front.integrity.remaining > 0 else Stage.ENTER
				seconds = hunter.hit_interval
				_set_flags()
				_slow_down()
		Stage.BATTER:
			_batter(delta)
		Stage.ENTER:
			hunter.street_step(delta, INSIDE, false)
			if is_equal_approx(hunter.position.x, INSIDE):
				stage = Stage.SEARCH
				hunter.outside = false
				_state.intrusions += 1
				_slow_down()
				GameState.emit_toast(front.get_bubble_world_pos(), "它进楼了！", true)
		Stage.SEARCH:
			_search(delta)
		Stage.RETREAT:
			# Still within earshot. A new, local sound can turn it back
			# without despawning it or teleporting another actor to the door.
			if not returned and hunter.mind.lead != InfectedMemory.Lead.NONE and hunter.mind.strength >= 0.40:
				returned = true
				alarmed = true
				quiet = 0.0
				hunter.leaving = false
				stage = Stage.ENTER if hunter.position.x > STOOP and front.integrity.remaining <= 0 else Stage.APPROACH
				_set_flags()
				_slow_down()
				GameState.emit_toast(front.get_bubble_world_pos(), "它听见了，又回头了！", true)
				return
			hunter.street_step(delta, CURB, false)
			if is_equal_approx(hunter.position.x, CURB):
				_finish()


func _batter(delta: float) -> void:
	hunter.street_step(delta, STOOP, true)
	if hunter.mind.lead != InfectedMemory.Lead.NONE and hunter.mind.strength > 0.36:
		alarmed = true
	if seconds > InfectedAgent.DOOR_LEAD and seconds - delta <= InfectedAgent.DOOR_LEAD:
		hunter.get_visual_node().trigger_attack_swing(true)
	seconds -= delta
	if seconds > 0:
		return
	seconds = hunter.hit_interval
	front.take_impact()
	hunter.sound_impact(hunter.position.lerp(front.position, 0.5), front.integrity.remaining <= 0)
	hits += 1
	if front.integrity.remaining <= 0:
		stage = Stage.ENTER
	elif hits >= DoorIntegrity.ENTRY and not alarmed:
		stage = Stage.RETREAT
		GameState.emit_toast(front.get_bubble_world_pos(), "门撑住了，它走了。", true)
	else:
		GameState.emit_toast(front.get_bubble_world_pos(), "楼门还剩 %d 格" % front.integrity.remaining, true)


func _search(delta: float) -> void:
	hunter.step_simulation(delta)
	if hunter.leaving:
		if hunter.position.distance_to(Vector3(INSIDE, 0, 0)) <= 0.1:
			stage = Stage.RETREAT
			hunter.outside = true
		return
	if hunter.mind.lead != InfectedMemory.Lead.NONE:
		quiet = 0.0
	else:
		quiet += delta
	if quiet < MIN_SWEEP:
		return
	# Give the searcher time to turn around at the last landing. A
	# changed layout can never trap the household in an endless search.
	if quiet >= MAX_QUIET or (hunter.activity != InfectedAgent.Activity.LISTEN and
			hunter.mind.inspected_storeys(_floorplan).size() == _floorplan.floor_levels.size()):
		hunter.head_out()


func _finish() -> void:
	stage = Stage.CLEAR
	_circle_at = GameState.run_state.day_minutes + RETURN_GAP
	_remove_hunter()
	_set_flags()
	passed.emit()
	var danger := not residents.agents.is_empty()
	var message := "街上的走了，楼里还有！" if danger else "脚步声远了。"
	GameState.emit_toast(front.get_bubble_world_pos(), message, danger)


## Issue standard walk orders, never warp to safety. Reserve each alcove
## for only one resident and give same-floor occupants first choice.
func seek_cover() -> int:
	var available: Array[HidingAlcove] = []
	var actors: Array[SurvivorAgent] = []
	for item in GameState.get_all_interactables():
		if item is HidingAlcove and not item.is_working():
			available.append(item)
	for person in GameState.get_all_survivors():
		var actor := person as SurvivorAgent
		if not actor or not actor.visible or not actor.get_survival_state().is_alive:
			continue
		if actor.is_hiding_undetected():
			continue
		if actor.get_pending_interactable() is HidingAlcove:
			available.erase(actor.get_pending_interactable())
		else:
			actors.append(actor)
	var threats: Array = residents.agents.values()
	if hunter and not hunter.outside:
		threats.append(hunter)
	var orders := 0
	while not available.is_empty() and not actors.is_empty():
		var best := INF
		var who: SurvivorAgent
		var spot: HidingAlcove
		for actor in actors:
			for alcove in available:
				var stand := alcove.get_interaction_stand_point(actor.position)
				var path := _floorplan.find_path(actor.position, stand)
				if path.is_empty() and actor.position.distance_to(stand) > 0.22:
					continue
				var score := _floorplan.get_path_length(path) + absf(actor.position.y - stand.y)
				for threat: InfectedAgent in threats:
					for segment in path:
						if absf(threat.position.y - segment.to_pos.y) < 0.45 and \
								(threat.position.x - segment.from_pos.x) * (threat.position.x - segment.to_pos.x) <= 0:
							score += 14.0
							break
				if score < best:
					who = actor
					spot = alcove
					best = score
		if not who:
			break
		actors.erase(who)
		if who.command_interact_with(spot):
			orders += 1
			available.erase(spot)
	return orders


func capture() -> Dictionary:
	var data := {
		"cleared": stage == Stage.CLEAR, "in_house": stage == Stage.SEARCH,
		"day": _day, "stage": int(stage), "timer": seconds, "hits": hits,
		"quiet": quiet, "alarmed": alarmed, "kind": String(_kind),
		"returned": returned, "circle_at": _circle_at,
	}
	residents.capture()
	if hunter:
		data.actor = hunter.capture_presence()
	return data


func resume(data: Dictionary) -> void:
	if data.get("day", -1) != _day:
		return
	stage = clampi(int(data.get("stage", 0)), Stage.QUIET, Stage.CLEAR) as Stage
	seconds = maxf(float(data.get("timer", 0)), 0)
	hits = maxi(0, int(data.get("hits", 0)))
	quiet = maxf(0, float(data.get("quiet", 0)))
	alarmed = bool(data.get("alarmed", false))
	returned = bool(data.get("returned", false))
	_circle_at = maxf(0.0, float(data.get("circle_at", 0)))
	_kind = StringName(data.get("kind", "listener"))
	if not OutbreakSites.TYPES.has(_kind):
		_kind = &"listener"
	if stage in [Stage.APPROACH, Stage.BATTER, Stage.ENTER, Stage.SEARCH, Stage.RETREAT]:
		_spawn()
		if InfectedAgent.can_resume(data.get("actor")):
			hunter.restore_presence(data.actor)
			# The exterior pavement isn't part of the indoor navigation graph.
			if stage != Stage.SEARCH:
				hunter.position.x = clampf(float(data.actor.get("x", CURB)), CURB, INSIDE)
		hunter.outside = stage != Stage.SEARCH
	_set_flags()
