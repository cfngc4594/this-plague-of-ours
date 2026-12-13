class_name HomeDefense
extends RefCounted

## Resolve a single raid against living residents. Keep roll order and inventory
## priority stable so both real runs and deterministic simulations agree.
static func resolve(
	session: GameSession, assignments: Dictionary, exclude_scavenger_id: StringName = &""
) -> String:
	var run_state := session.run_state
	if run_state == null:
		return ""

	var guard_names: Array[String] = []
	var stay_ids: Array[StringName] = []
	for sid in run_state.get_roster_ids():
		var st_check: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st_check == null or not st_check.is_alive:
			continue
		if sid == exclude_scavenger_id:
			continue
		var assign: StringName = StringName(assignments.get(sid, &"sleep_floor"))
		if assign == &"scavenge":
			continue
		stay_ids.append(sid)
		if assign == &"guard":
			guard_names.append(ShelterLayoutConfig.get_survivor_display_name(sid))

	var patched_n: int = run_state.get_patched_breach_count()
	var total_breaches: int = ShelterLayoutConfig.get_wall_breaches().size()
	var mev: Dictionary = WeatherSystem.get_market_event(run_state.market_event_id)
	var crime_bonus: float = float(mev.get("raid_risk_bonus", 0.0))
	var breach_reduction: float = float(patched_n) * 0.18
	var roll: float = session.night_raid_roll_override if session.night_raid_roll_override >= 0.0 else randf()

	if run_state.outbreak:
		return _night_watch(session, stay_ids, guard_names, roll)

	if not guard_names.is_empty():
		var repel_chance: float = clampf(0.25 - breach_reduction * 0.45 + crime_bonus * 0.3, 0.08, 0.35)
		if roll < repel_chance:
			var seal_note: String = "（外墙破洞已封堵，窃贼无从潜入）" if patched_n >= total_breaches else ""
			return "【庇护所防卫】深夜有小偷试图撬门闯入，被守夜的%s及时喝退，所有物资安然无恙。%s" % ["、".join(guard_names), seal_note]
		return "【庇护所防卫】%s整夜保持警惕，庇护所度过了一个平安无事的夜晚。" % "、".join(guard_names)

	# Nobody guarded the shelter -> burglary risk mitigated strongly by sealed wall breaches!
	var raid_threshold: float = clampf(0.55 - breach_reduction + crime_bonus, 0.12, 0.72)
	if roll < raid_threshold:
		var stolen_parts: Array[String] = []
		var steal_pool: Array[StringName] = [&"wood", &"parts", &"fuel", &"water", &"raw_food", &"vegetables", &"cooked_food"]
		steal_pool.append_array([&"flour", &"millet", &"tin", &"bread", &"kraut", &"stew", &"dumplings"])
		var max_types: int = 1 if patched_n >= total_breaches else 2
		var stolen_types: int = 0
		for iid in steal_pool:
			if stolen_types >= max_types:
				break
			var cur: int = run_state.get_item_count(iid)
			if cur >= 2:
				var take: int = 1 if patched_n >= total_breaches else mini(2, maxi(1, cur / 3))
				run_state.remove_item(iid, take)
				stolen_parts.append("%s x%d" % [ItemDatabase.get_item_name(iid), take])
				stolen_types += 1
			elif cur == 1 and stolen_types == 0:
				run_state.remove_item(iid, 1)
				stolen_parts.append("%s x1" % ItemDatabase.get_item_name(iid))
				stolen_types += 1

		var injury_note: String = ""
		if not stay_ids.is_empty() and patched_n < total_breaches:
			var victim_id: StringName = stay_ids[0]
			var vst: SurvivorSurvivalState = run_state.get_survivor_state(victim_id)
			if vst != null:
				vst.injury = clampf(vst.injury + 14.0, 0.0, 100.0)
				vst.mood = clampf(vst.mood - 8.0, 0.0, 100.0)
				session.survival_stats_changed.emit(victim_id)
				var vname: String = ShelterLayoutConfig.get_survivor_display_name(victim_id)
				injury_note = "%s在慌乱中受了点轻伤。" % vname

		if stolen_parts.is_empty():
			return "【夜间遭窃】因无人守夜，盗贼摸进了庇护所，好在仓库里几乎空无一物，对方扫兴离开。%s" % injury_note
		session.inventory_changed.emit()
		return "【夜间遭窃】因无人守夜，庇护所夜间遭到窃贼光顾，损失了 %s。%s" % ["、".join(stolen_parts), injury_note]

	if patched_n > 0:
		return "【庇护所防卫】昨晚虽然无人守夜，但封堵好的外墙木板挡住了不怀好意的目光，一夜平安。"
	return "【庇护所防卫】昨晚虽然无人守夜，但侥幸没有遭到窃贼侵扰。"


## Skipping a morning or being caught in the house at dusk leaves the
## search unresolved. A resident on watch can wake the others in time.
static func _night_watch(session: GameSession, present: Array[StringName],
		guards: Array[String], roll: float) -> String:
	var run := session.run_state
	var day := run.outbreak.home
	var door := run.entrance()
	var guarded := not guards.is_empty()
	for id in run.outbreak.turned:
		if run.outbreak.turned[id].is_home():
			var who := ShelterLayoutConfig.get_survivor_display_name(id)
			if guarded:
				return "【守楼】%s已经在楼里。%s守了一夜，大家都没敢出声。" % [who, "、".join(guards)]
			if present.is_empty():
				return "【守楼】%s还在楼里，进门时小心。" % who
			for sid in present:
				var st := run.get_survivor_state(sid)
				st.fatigue = minf(100.0, st.fatigue + 18.0)
				session.survival_stats_changed.emit(sid)
			return "【守楼】%s的脚步声在楼里来回响。没人守夜，大家都没睡好。" % who
	var risk := 0.64 - run.get_defense_score(guarded) * 0.005
	if run.outbreak.street.peak >= StreetNoise.ALARM:
		risk += 0.15
	if day.get("cleared", false) and roll >= risk:
		return "【守楼】门外一夜没有动静。单元门还剩 %d 格。" % door.remaining
	var inside := bool(day.get("in_house", false))
	var wear := 1 if guarded else 2
	if run.outbreak.street.peak >= StreetNoise.ALARM:
		wear += 1
	if not inside and door.remaining > 0:
		door.remaining -= wear
		if door.remaining > 0:
			return "【守楼】楼道传来几声闷响。门撑住了，还剩 %d 格。" % door.remaining
	var scene := "天黑时它还在楼里。" if inside else "感染者从破损的单元门进了楼。"
	if present.is_empty():
		return "【守楼】%s屋里没人。回来后得修门了。" % scene
	if guarded:
		return "【守楼】%s%s听见脚步，带着大家躲开了。" % [scene, "、".join(guards)]
	var id := present[0]
	var st := run.get_survivor_state(id)
	var who := ShelterLayoutConfig.get_survivor_display_name(id)
	st.injury = minf(99.0, st.injury + 12.0)
	st.mood = maxf(0, st.mood - 5.0)
	session.survival_stats_changed.emit(id)
	return "【守楼】%s没人放哨，%s逃离时受了伤。" % [scene, who]
