extends "res://tests/outbreak_replay.gd"

## Follow two residents from first contact to the end of incubation.
## Only the prologue and hours before the first patrol are skipped.
const RIDER := &"pavle"
const NEIGHBOR := &"katia"
const ROOM := Vector3(-5.68, 3.2, 0.0)
var bitten_at := 0.0
var door: InteriorDoor
var start := 0.0
var former: InfectedAgent
var fever := false
var critical := false
var followed := false
var breaking := false
var met := false


func _ready() -> void:
	title = "Turning replay"
	super._ready()
	door = GameState.get_interactable(&"door_u_west")
	_check(rider.command_move_to(Vector3(-3.8, 0, 0), false), "Wait at the end of the hall")
	_check(neighbor.command_interact_with(GameState.get_interactable(&"shadow_u")), "Take cover upstairs")


func _next() -> void:
	step += 1
	start = elapsed
	if trace:
		print("step=%d at %.2f minute %.2f" % [step, elapsed, GameState.run_state.day_minutes])


func _process(delta: float) -> void:
	if over:
		return
	var previous := elapsed
	elapsed += delta
	var system := GameState.infection
	var clock := system.clock_for(RIDER)
	var actor := former if is_instance_valid(former) else watch.hunter
	if trace and int(previous) != int(elapsed):
		var action := "%s %s -> %s" % [actor.get_state_label(), actor.position, actor.mind.point] if actor else "-"
		var pos := str(rider.position) if is_instance_valid(rider) else "gone"
		print("t=%d %s %s %s %s" % [elapsed, Stage.keys()[watch.stage], neighbor.position if is_instance_valid(neighbor) else Vector3.ZERO, pos, action])
	if GameState.is_overnight_active or elapsed > 225.0:
		_check(false, "Replay stopped at step %d" % step)
		_finish()
		return
	match step:
		0:
			if clock:
				bitten_at = GameState.campaign_minutes()
				_check(watch.stage == Stage.SEARCH and watch.hunter != null, "Patrol reaches the rider")
				_check(clock.remaining(GameState.campaign_minutes()) == 360, "Full six hours at first contact")
				_check(neighbor.is_hiding_undetected(), "The person upstairs wasn't seen")
				_press(KEY_X)
				_check(watch.hunter.stagger > 0, "Shove interrupts pursuit")
				_press(KEY_G)
				_next()
		1:
			if watch.stage == Stage.CLEAR:
				_check(rider.is_hiding_undetected() and neighbor.is_hiding_undetected(), "Wait in cover until the street clears")
				_check(clock and clock.count == 1, "A single bite during the search")
				_check(not door.is_broken(), "An intact room upstairs")
				_check(rider.command_move_to(ROOM), "Walk upstairs")
				_next()
		2:
			if not rider.is_busy():
				_check(rider.position.distance_to(ROOM) < 0.2 and door.is_open, "Cross the second floor")
				_check(rider.command_interact_with(door), "Close the door after going in")
				_next()
		3:
			if not rider.is_busy():
				_check(not door.is_open and rider.position.x < door.position.x, "Separate the two residents")
				_check(rider.command_move_to(ROOM), "Go back to the window")
				game.game_flow.voices.announce("只剩一支阻断剂", "周远把药留给了林岚", RIDER)
				_next()
		4:
			if clock:
				fever = fever or clock.stage(GameState.campaign_minutes()) == BiteClock.Stage.FEVER
				critical = critical or clock.stage(GameState.campaign_minutes()) == BiteClock.Stage.CRITICAL
			else:
				former = GameState.get_npc(&"turned_pavle")
				_check(former and former.rising > 0 and former.position.distance_to(ROOM) < 0.2, "Turn in place")
				_check(fever and critical, "Both warning windows visible")
				var passed_minutes := GameState.campaign_minutes() - bitten_at
				_check(absf(passed_minutes - BiteClock.DURATION) < 0.34, "No shortcut through incubation")
				_check(GameState.get_selected_survivor() == neighbor, "Control passes to the survivor")
				_next()
		5:
			if former.rising <= 0:
				_check(not former.can_detect_player(neighbor), "No sight through the partition")
				_check(neighbor.command_move_to(Vector3(1.3, 3.2, 0), true), "Rush down the hall")
				_next()
		6:
			followed = followed or former.mind.lead == InfectedMemory.Lead.SOUND
			breaking = breaking or former.activity == InfectedAgent.Activity.BREAK
			met = met or former.activity == InfectedAgent.Activity.HUNT
			if system.clock_for(NEIGHBOR):
				_check(followed and breaking and door.is_broken(), "Hear the footsteps and force the door")
				_check(met and watch.stage == Stage.CLEAR, "The former teammate alone can pass on a bite")
				_press(KEY_X)
				_check(former.stagger > 0, "Shove the former teammate")
				_press(KEY_G)
				_next()
		7:
			if elapsed - start >= 1.5:
				_press(KEY_T)
				_check(not system.clock_for(NEIGHBOR) and system.doses() == 0, "Use the last dose")
				_next()
		8:
			if elapsed - start > 8.0:
				_check(neighbor.is_hiding_undetected() and not system.clock_for(NEIGHBOR), "Back in cover")
				_check(former.position.y < 3.1 and former.activity == InfectedAgent.Activity.SWEEP, "The search continues downstairs")
				_finish()
				return
	_frame()


func _frame() -> void:
	# The camera is the only part of this run controlled by a timeline.
	# A few seconds before the new deadline, hold the rider in close-up.
	var point := overview.lerp(Vector3(-9.62, 2.14, 12.8), smoothstep(3.0, 8.3, elapsed))
	point = point.lerp(Vector3(-7.7, 1.64, 11.8), smoothstep(11.0, 18.0, elapsed))
	point = point.lerp(Vector3(-4.56, 1.28, 9.55), smoothstep(17.8, 20.6, elapsed))
	point = point.lerp(Vector3(-1.68, 1.52, 11.2), smoothstep(21.6, 24.85, elapsed))
	point = point.lerp(Vector3(0, 3.55, 16.4), smoothstep(28.0, 35.9, elapsed))
	point = point.lerp(Vector3(0, 6.65, 13.8), smoothstep(40.3, 48.3, elapsed))
	point = point.lerp(Vector3(-2.48, 3.66, 19.6), smoothstep(51.0, 62.5, elapsed))
	point = point.lerp(Vector3(-8.42, 1.86, 14.2), smoothstep(63.0, 68.8, elapsed))
	point = point.lerp(Vector3(-0.7, 3.13, 16.2), smoothstep(70.1, 75.68, elapsed))
	point = point.lerp(Vector3(-3.64, 4.49, 11.87), smoothstep(78.35, 83.52, elapsed))
	point = point.lerp(Vector3(-5.6, 4.38, 8.95), smoothstep(85.3, 93.48, elapsed))
	point = point.lerp(Vector3(-5.65, 4.33, 7.7), smoothstep(97.0, 113.3, elapsed))
	point = point.lerp(Vector3(-1.65, 4.47, 11.38), smoothstep(115.21, 117.65, elapsed))
	point = point.lerp(Vector3(-0.46, 4.42, 9.15), smoothstep(120.25, 123.63, elapsed))
	point = point.lerp(Vector3(0, 5.8, 14.53), smoothstep(124.1, 127.65, elapsed))
	point = point.lerp(Vector3(0, 4.73, 19.9), smoothstep(129.6, 133.0, elapsed))
	game.shelter_camera.position = point
