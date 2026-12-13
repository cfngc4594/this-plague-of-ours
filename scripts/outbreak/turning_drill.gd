class_name TurningDrill
extends RefCounted

## The campaign stays in memory, including unsaved changes and the current
## watch. Restarting practice replaces only the temporary run.
var campaign: RunState
var speed: float
var view: Vector3
var following: StringName


func _init(home: ShelterArea, camera: ShelterCamera) -> void:
	GameState.sync_survivor_positions_to_run_state()
	home.capture_outbreak()
	campaign = GameState.run_state
	speed = GameState.time_scale
	view = camera.position
	var actor := camera.get_focused_node() as SurvivorAgent
	if actor:
		following = actor.survivor_id


func resume_view(camera: ShelterCamera) -> void:
	GameState.set_time_scale(speed)
	camera.frame_position(view)
	if following != &"":
		camera.focus_on_node(GameState.get_survivor(following))


static func scenario() -> RunState:
	var run := RunState.create_new_run(ShelterConstants.QUICK_CEASEFIRE_DAYS, true)
	run.day_minutes = 15 * 60
	run.outbreak.drill = true
	# The street patrol has passed. Leave one closed door between the two
	# residents and let the normal AI decide where to search after rising.
	run.outbreak.home = {
		"day": run.day, "stage": ShelterWatch.Stage.CLEAR, "cleared": true, "selected": "pavle",
	}
	var rider := run.get_survivor_state(&"pavle")
	rider.saved_floor = 1
	rider.saved_x = -5.68
	rider.saved_facing = 1
	rider.injury = 14
	rider.record_stat("bites")
	rider.add_journal_entry(run.day, "十点半挨了一口。林岚隔着门说，家里还有最后一支阻断剂。")
	var neighbor := run.get_survivor_state(&"katia")
	neighbor.saved_floor = 1
	neighbor.saved_x = -1.82
	neighbor.saved_facing = -1
	run.outbreak.add_bite(&"pavle", BiteClock.at(run.day, run.day_minutes) - BiteClock.DURATION + 90)
	return run
