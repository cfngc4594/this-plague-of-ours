class_name InfectionSystem
extends RefCounted

## Infection belongs to the outbreak run, independent of injury and cold.
## A landed bite is explicit. Generic damage must never infect a survivor.
signal resident_turned(id: StringName)
## Emitted for live bites and treatment only. Settlement owns its own save.
signal exposure_changed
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
	_tell(id, "%s · 距尸变 %s" % [msg, clock.countdown(now)], &"bite")
	session.survival_stats_changed.emit(id)
	exposure_changed.emit()


func _tell(id: StringName, event: String, cue := &"bite_pulse") -> void:
	var actor := session.get_survivor(id) as Node3D
	if actor and actor.visible:
		var who := ShelterLayoutConfig.get_survivor_display_name(id)
		session.emit_toast(actor.position + Vector3.UP * 2.0, who + event, true)
		# Feedback for the player only. A warning pulse cannot reveal a
		# resident in hiding or draw a hunter across the building.
		AudioManager.play_sfx(cue, -1.5, 0.035, 0.16, actor.global_position)


func due(id: StringName, at: float) -> bool:
	return run != null and run.outbreak != null and run.outbreak.bites.has(id) and \
			run.outbreak.bites[id].remaining(at) == 0


func advance(before: float) -> void:
	if not run or not run.outbreak or run.outbreak.bites.is_empty():
		return
	var now := session.campaign_minutes()
	for id: StringName in run.outbreak.bites.keys():
		# Off-screen residents are resolved by settlement with their last
		# shelter positions. Only the scavenger can turn at a night site.
		if session.is_night_scavenge_active() and id != session.night_scavenger_id:
			continue
		var clock := run.outbreak.bites[id]
		if clock.stage(now) == BiteClock.Stage.TURNED:
			if not session.is_night_scavenge_active():
				turn_at_home(id)
			continue
		if clock.stage(before) == clock.stage(now):
			if session.is_night_scavenge_active() and clock.remaining(before) != clock.remaining(now):
				session.survival_stats_changed.emit(id)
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


func turn_at_home(id: StringName, fatal_bite := false) -> void:
	if turn(id, &"", fatal_bite):
		resident_turned.emit(id)


## Record the loss before publishing it to the world. The same roster ID
## cannot turn a second time, even on a fatal hit on the deadline.
func turn(id: StringName, site: StringName = &"", fatal_bite := false) -> bool:
	if not run or not run.outbreak or run.outbreak.turned.has(id):
		return false
	var st := run.get_survivor_state(id)
	if not st or (not fatal_bite and not run.outbreak.bites.has(id)):
		return false
	var pos := Vector3(st.saved_x, st.saved_floor * ShelterConstants.FLOOR_HEIGHT, 0)
	var facing := st.saved_facing
	var actor := session.get_survivor(id) as Node3D
	if actor and (site != &"" or not session.is_night_scavenge_active()):
		pos = actor.position
		facing = actor.facing_x
	if fatal_bite:
		st.record_stat("bites")
	run.outbreak.bites.erase(id)
	run.outbreak.turned[id] = TurnedResident.new(site, pos, facing)
	st.is_alive = false
	st.injury = 100.0
	st.history["died_day"] = run.day
	st.history["turned_day"] = run.day
	var who := ShelterLayoutConfig.get_survivor_display_name(id)
	var where := "家属楼" if site == &"" else String(ScavengeLocationDatabase.get_location(site).name)
	st.death_note = "第 %d 天，%s在%s尸变。" % [run.day, who, where]
	for other in run.get_alive_survivor_ids():
		var friend := run.get_survivor_state(other)
		var memory := "再听见熟悉的脚步，我还会下意识地回头。" if site == &"" else "那只饭碗还摆在桌上，谁都没去收。"
		friend.add_journal_entry(run.day, "%s在%s尸变了。%s" % [who, where, memory])
		friend.mood = maxf(friend.mood - 9, 0)
		session.survival_stats_changed.emit(other)
	session.survival_stats_changed.emit(id)
	return true


func due_by_dawn(id: StringName) -> bool:
	return run != null and due(id, BiteClock.at(run.day + 1, ShelterConstants.DAY_START_MINUTES))


func can_depart(id: StringName) -> bool:
	if not run or not run.get_alive_survivor_ids().has(id):
		return false
	return not due(id, BiteClock.at(run.day, ShelterConstants.NIGHT_START_MINUTES))


## Settlement skips a stretch of the clock. Process all deadlines in it
## before counting guards, including for a scavenger already back inside.
func settle_home(report: Array[String]) -> void:
	if not run or not run.outbreak:
		return
	var dawn := BiteClock.at(run.day + 1, ShelterConstants.DAY_START_MINUTES)
	for id: StringName in run.outbreak.bites.keys():
		var who := ShelterLayoutConfig.get_survivor_display_name(id)
		var clock := run.outbreak.bites[id]
		if not due_by_dawn(id):
			report.append("【咬伤】%s仍在感染中，距尸变还剩 %s。" % [who, clock.countdown(dawn)])
			continue
		if turn(id):
			var floor_id := roundi(run.outbreak.turned[id].spot.y / ShelterConstants.FLOOR_HEIGHT) + 1
			report.push_front("【楼内尸变】%s没撑到天亮。%d 楼有脚步声，醒来后赶紧找地方躲！" % [who, floor_id])


func clock_for(id: StringName) -> BiteClock:
	return run.outbreak.bites.get(id) if run and run.outbreak else null


func return_risks() -> Array[StringName]:
	var result: Array[StringName] = []
	if run and run.outbreak:
		for id in run.outbreak.bites:
			if due_by_dawn(id):
				result.append(id)
		result.sort_custom(func(a: StringName, b: StringName) -> bool:
			return clock_for(a).due < clock_for(b).due)
	return result


## Called only after the backpack is deposited and before the clock jumps
## to dawn. A dose found tonight can still save a resident waiting at home.
func treat_on_arrival(patients: Array[StringName], report: Array[String]) -> void:
	for id in patients:
		if not due_by_dawn(id) or due(id, session.campaign_minutes()):
			continue
		if not run.get_alive_survivor_ids().has(id) or not run.remove_item(&"blocker", 1):
			continue
		_stop_infection(id)
		report.push_front("【阻断剂】回家后给%s用了一支，感染已阻断。" % ShelterLayoutConfig.get_survivor_display_name(id))


func doses() -> int:
	if not run or not run.outbreak:
		return 0
	if session.is_night_scavenge_active():
		return session.night_backpack.get_item_count(&"blocker")
	return run.get_item_count(&"blocker")


func treat(id: StringName) -> Dictionary:
	var clock := clock_for(id)
	if not clock or not run.get_alive_survivor_ids().has(id):
		return {"ok": false, "summary": "没有咬伤感染。"}
	if due(id, session.campaign_minutes()):
		return {"ok": false, "summary": "已经来不及了。"}
	var night := session.is_night_scavenge_active()
	if run.is_survivor_away_helping(id) or (night and id != session.night_scavenger_id):
		return {"ok": false, "summary": "人不在这里。"}
	if night:
		if session.night_backpack.remove_item(&"blocker", 1) != 1:
			return {"ok": false, "summary": "背包里没有阻断剂。"}
	elif not run.remove_item(&"blocker", 1):
		return {"ok": false, "summary": "仓库里没有阻断剂。"}
	_stop_infection(id)
	if night:
		session.backpack_changed.emit()
	else:
		session.inventory_changed.emit()
	_tell(id, "的感染已阻断", &"blocker_open")
	exposure_changed.emit()
	return {"ok": true, "summary": "感染已阻断，外伤仍需处理。"}


func _stop_infection(id: StringName) -> void:
	run.outbreak.bites.erase(id)
	var st := run.get_survivor_state(id)
	st.record_stat("infections_stopped")
	st.add_journal_entry(run.day, "我把手背上的时间擦掉了。阻断剂管用了，咬伤还在疼。")
	session.survival_stats_changed.emit(id)
