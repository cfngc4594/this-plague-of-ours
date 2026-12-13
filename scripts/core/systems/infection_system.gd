class_name InfectionSystem
extends RefCounted

## Infection belongs to the outbreak run, independent of injury and cold.
## A landed bite is explicit. Generic damage must never infect a survivor.
var session: GameSession
var run: RunState:
	get:
		return session.run_state


func _init(runtime: GameSession) -> void:
	session = runtime


func bite(id: StringName) -> void:
	if not run or not run.outbreak:
		return
	var st := run.get_survivor_state(id)
	if not st or not st.is_alive:
		return
	var now := session.campaign_minutes()
	var clock := run.outbreak.add_bite(id, now)
	st.record_stat("bites")
	var msg := "被咬伤了" if clock.count == 1 else "再次被咬"
	if clock.count == 1:
		st.add_journal_entry(run.day, "袖口湿了一圈。我把被咬的时间写在手背上，还剩六小时。")
		st.mood = maxf(st.mood - 7, 0)
	else:
		st.add_journal_entry(run.day, "又挨了一口，手背上的时间得改了。")
	_tell(id, "%s · 距尸变 %s" % [msg, clock.countdown(now)])
	session.survival_stats_changed.emit(id)


func _tell(id: StringName, event: String) -> void:
	var actor := session.get_survivor(id) as Node3D
	if actor and actor.visible:
		var who := ShelterLayoutConfig.get_survivor_display_name(id)
		session.emit_toast(actor.position + Vector3.UP * 2.0, who + event, true)


func advance(before: float) -> void:
	if not run or not run.outbreak or run.outbreak.bites.is_empty():
		return
	var now := session.campaign_minutes()
	for id: StringName in run.outbreak.bites.keys():
		var clock := run.outbreak.bites[id]
		if clock.stage(before) == clock.stage(now):
			continue
		var st := run.get_survivor_state(id)
		match clock.stage(now):
			BiteClock.Stage.FEVER:
				st.add_journal_entry(run.day, "明明停了暖气，身上却烫得厉害。还剩两小时。")
				_tell(id, "开始发热 · 距尸变 " + clock.countdown(now))
			BiteClock.Stage.CRITICAL:
				st.add_journal_entry(run.day, "抬手的时候，已经有点认不出那是自己的手。")
				_tell(id, "快撑不住了 · 距尸变 " + clock.countdown(now))
		session.survival_stats_changed.emit(id)
