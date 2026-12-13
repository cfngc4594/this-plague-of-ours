class_name OvernightSettlement
extends RefCounted

## Settlement changes RunState only through the active session. No scene transitions or I/O.
var session: GameSession
var run_state: RunState:
	get:
		return session.run_state


func _init(runtime: GameSession) -> void:
	session = runtime


func settle_return(forced_late_return: bool, patients: Array[StringName] = []) -> Array[String]:
	var loc_cfg: Dictionary = ScavengeLocationDatabase.get_location(session.active_location_id)
	var loc_name: String = loc_cfg.get("name", String(session.active_location_id))
	var carried: Dictionary = session.night_backpack.to_item_counts()

	# 1. Deposit ALL carried items (loot + brought tools) into public shelter warehouse
	for k in carried.keys():
		run_state.add_item(StringName(k), int(carried[k]))

	# 2. Compute net newly acquired loot vs brought-in items
	var gained_parts: Array[String] = []
	var gained_total: int = 0
	var returned_tools: Array[String] = []
	for iid in ItemDatabase.ITEM_ORDER:
		var k: String = String(iid)
		var back_amt: int = int(carried.get(k, 0))
		var out_amt: int = int(session.night_brought_in_items.get(k, 0))
		var net_gain: int = back_amt - out_amt
		if net_gain > 0:
			gained_parts.append("%s +%d" % [ItemDatabase.get_item_name(iid), net_gain])
			gained_total += net_gain
		elif back_amt > 0 and ItemDatabase.is_tool_item(iid):
			returned_tools.append("%s x%d" % [ItemDatabase.get_item_name(iid), back_amt])

	var report: Array[String] = []
	var away_line: String = session.complete_away_helper_return(true)
	if not away_line.is_empty():
		report.append(away_line)

	# 3. Scavenger diary line & survival update
	var scav_name: String = ShelterLayoutConfig.get_survivor_display_name(session.night_scavenger_id)
	var scav_st: SurvivorSurvivalState = run_state.get_survivor_state(session.night_scavenger_id)
	if scav_st != null:
		report.append(scav_st.apply_night_scavenge(scav_name, loc_name, forced_late_return, gained_total))
		scav_st.record_stat("night_scavenges", 1)
		scav_st.record_stat("items_looted", gained_total)
		if scav_st.injury >= 25.0:
			report.append("【伤情记录】%s回来时仍有伤在身（%s）。可以用绷带，也可以安排卧床休息。" % [scav_name, scav_st.get_health_tier()])
		session.survival_stats_changed.emit(session.night_scavenger_id)

	if session.night_killed_innocents > 0:
		report.append("【良心谴责】%s在「%s」杀害了无辜的占屋求生者，强烈的负罪感令其心情大幅下滑。" % [scav_name, loc_name])
	elif session.night_harmed_innocents > 0:
		report.append("【良心谴责】%s在「%s」主动伤及并非掠夺者的占屋者，内心深感不安与愧疚。" % [scav_name, loc_name])
	elif session.night_killed_hostiles > 0:
		var foe := "追击者" if run_state.outbreak else "敌对武装人员"
		report.append("【夜间交锋】%s在「%s」放倒了 %d 名%s，惊险全身而退。" % [scav_name, loc_name, session.night_killed_hostiles, foe])

	if not gained_parts.is_empty():
		var loot_line: String = "【拾荒收获】带回并存入仓库：%s。" % "、".join(gained_parts)
		if not returned_tools.is_empty():
			loot_line += "（随身工具已归库：%s）" % "、".join(returned_tools)
		report.append(loot_line)
	elif not returned_tools.is_empty():
		report.append("【拾荒收获】本次未带回额外新物资，随身工具已归库：%s。" % "、".join(returned_tools))
	else:
		report.append("【拾荒收获】本次空手而归。")

	session.infection.treat_on_arrival(patients, report)
	return _settle_home(report, session.night_assignments, true, session.night_scavenger_id)


func settle_death(dead_survivor_id: StringName, death_floor: int, death_x: float) -> Array[String]:
	var loc_cfg: Dictionary = ScavengeLocationDatabase.get_location(session.active_location_id)
	var loc_name: String = loc_cfg.get("name", String(session.active_location_id))
	var dead_name: String = ShelterLayoutConfig.get_survivor_display_name(dead_survivor_id)
	var dead_st: SurvivorSurvivalState = run_state.get_survivor_state(dead_survivor_id)
	if dead_st != null:
		dead_st.is_alive = false
		dead_st.injury = 100.0
		dead_st.history["died_day"] = run_state.day
		if dead_st.death_note.is_empty():
			dead_st.death_note = "第 %d 晚在「%s」冲突中不幸阵亡。" % [run_state.day, loc_name]

	var carried: Dictionary = session.night_backpack.to_item_counts()
	if not carried.is_empty() and session.active_location_id != &"":
		var drop_cid := StringName("fallen_%s_d%d" % [String(dead_survivor_id), run_state.day])
		run_state.register_dynamic_loot_bundle(
			session.active_location_id,
			drop_cid,
			"%s的遗物背包" % dead_name,
			death_floor,
			death_x,
			-0.42,
			carried
		)

	var report: Array[String] = []
	var away_line: String = session.complete_away_helper_return(true)
	if not away_line.is_empty():
		report.append(away_line)
	var turned := run_state.outbreak != null and run_state.outbreak.turned.has(dead_survivor_id)
	if turned:
		report.append("【尸变】%s留在了「%s」。再去那里，也许还能听见熟悉的脚步声。" % [dead_name, loc_name])
	else:
		report.append("【噩耗 · 阵亡】我们永远失去了%s……他在第 %d 晚前往「%s」拾荒时死于激烈冲突，未能回到庇护所。" % [dead_name, run_state.day, loc_name])
	if not carried.is_empty():
		report.append("【遗物散落】%s随身携带的背包与物资遗落在了「%s」。" % [dead_name, loc_name])

	# A turn has already recorded the loss and its mood cost for every
	# surviving friend. Only ordinary deaths still need the grief event.
	return _settle_home(report, session.night_assignments, true, dead_survivor_id, "" if turned else dead_name)


func settle_at_home(assignments: Dictionary, include_raid_check: bool) -> Array[String]:
	session.sync_survivor_positions_to_run_state()
	var report: Array[String] = []
	var away_line := session.complete_away_helper_return(true)
	if not away_line.is_empty():
		report.append(away_line)
	return _settle_home(report, assignments, include_raid_check)


## Shared tail for stay-at-home, voluntary/forced return and a fallen scavenger.
## The order matters: apply rest and grief, then cold, fuel, raid and finally
## the next day schedule. GameSession owns mode, clock flags and auto-save.
func _settle_home(
	report: Array[String], assignments: Dictionary, include_raid_check: bool,
	away_id: StringName = &"", fallen_name: String = ""
) -> Array[String]:
	session.infection.settle_home(report)
	var stay_ids := session.survival.settle_residents(assignments, report, away_id, fallen_name)
	var all_lost := not run_state.has_any_alive_survivor()
	if all_lost:
		report.append("【全员阵亡】庇护所已空无一人，三号楼的灯全灭了。")
	else:
		session.survival.settle_temperature(report, stay_ids)
		session.facilities.settle_overnight()
		CommunityProjects.dawn_report(run_state, report)
		if include_raid_check:
			var defense_line := HomeDefense.resolve(session, assignments, away_id)
			if not defense_line.is_empty():
				report.append(defense_line)

		CountyErrands.dawn_report(run_state, report)
	run_state.day += 1
	run_state.day_minutes = ShelterConstants.DAY_START_MINUTES
	run_state.prepare_for_new_day()
	if not all_lost:
		_append_dawn_war_and_weather_hints(report)
		var caller := CountyCallers.next_caller(run_state)
		if not caller.is_empty() and not run_state.is_victory_reached():
			report.append("【街坊捎话】%s下午两点半后会来串门。先送走今天的访客，记得听敲门声。" % CountyCallers.EVENTS[caller].visitor_name)
	run_state.last_morning_report = report
	return report


func _append_dawn_war_and_weather_hints(report: Array[String]) -> void:
	if run_state == null:
		return
	if run_state.is_cold_wave_day() and run_state.day == run_state.cold_wave_start_day:
		report.append("【寒潮降临】第 %d 天室外气温骤降至 %+d°C，飘起了冷雪！请密切关注左上角温度计并及时给暖炉加柴。" % [
			run_state.day, int(round(run_state.get_outside_temperature()))
		])
	if not run_state.endless_mode and run_state.has_any_alive_survivor():
		var days_left: int = run_state.ceasefire_target_day - run_state.day + 1
		if days_left == 2:
			report.append("【北桥抢修】起重机吊起了最后一段桥面。广播说，再过两夜就能通车。")
		elif days_left == 1:
			report.append("【通车前夜】便桥架好了。明天一早，接驳车会停在机修厂门口。")
