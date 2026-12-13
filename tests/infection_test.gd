extends Node

const RIDER := &"pavle"
const NEIGHBOR := &"katia"
const Stage := BiteClock.Stage
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("[FAIL] " + label)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_clocks()
	print("=== Infection: %d passed, %d failed ===" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _clocks() -> void:
	var run := RunState.create_new_run(12, true)
	var now := BiteClock.at(2, 1500.0)
	var clock := run.outbreak.add_bite(RIDER, now)
	check(now == BiteClock.at(3, 60.0), "Night timestamps use the same calendar")
	check(clock.stage(now) == Stage.LATENT and clock.countdown(now) == "6:00", "Six hours of play time")
	check(clock.stage(now + 239.9) == Stage.LATENT and clock.stage(now + 240) == Stage.FEVER, "Fever threshold")
	check(clock.stage(now + 330) == Stage.CRITICAL and clock.countdown(now + 359.9) == "0:01", "Last warning")
	check(clock.stage(now + 360) == Stage.TURNED, "Expiry")
	run.outbreak.add_bite(NEIGHBOR, now + 10)
	run.outbreak.add_bite(RIDER, now + 19)
	check(clock.due == now + 300 and clock.count == 2, "A new bite advances the deadline")
	clock.bitten_again(now + 260)
	check(clock.due == now + 290, "Preserve a short final window")
	clock.bitten_again(now + 287)
	check(clock.due == now + 290, "Repeated hits never give time back")
	run.prepare_for_new_day()
	check(run.outbreak.bites.size() == 2, "Dawn does not clear infection")
	var copy := RunState.new()
	check(copy.from_json(run.to_json()), "Read campaign from JSON")
	var restored := copy.outbreak.bites[RIDER]
	check(restored.snapshot() == clock.snapshot() and restored != clock, "Exact deadline after saving")
	check(copy.outbreak.bites[NEIGHBOR].remaining(now + 70) == 300, "Independent timers")
	var data := run.to_dict()
	data.outbreak.bites["unknown"] = clock.snapshot()
	data.outbreak.bites[String(RIDER)] = {"due": false}
	check(copy.from_dict(data) and copy.outbreak.bites.keys() == [NEIGHBOR], "Ignore broken and orphan entries")
	data.outbreak.erase("bites")
	check(copy.from_dict(data) and copy.outbreak.bites.is_empty(), "Pre-bite outbreak save")
	check(not RunState.create_new_run().to_dict().has("outbreak"), "No changes in the classic campaign")
