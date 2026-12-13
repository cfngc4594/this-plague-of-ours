class_name SurvivorSurvivalState
extends RefCounted

const Voice := preload("res://scripts/life/resident_voice.gd")
const JOURNAL_LIMIT := 18

## Pure-data 4-axis survival state for a single survivor:
## - Hunger (0 = Well Fed .. 100 = Starving)
## - Fatigue (0 = Rested .. 100 = Exhausted)
## - Health (Injury 0..100, Illness 0..100)
## - Mood (0 = Depressed .. 100 = Content)
## Plus last known world position for seamless save/load restoration.

var survivor_id: String = ""
var hunger: float = 35.0
var fatigue: float = 30.0
var injury: float = 0.0
var illness: float = 0.0
var mood: float = 60.0
var is_alive: bool = true
var death_note: String = ""

## Spatial persistence (so save/load puts survivors back right where they stood)
var saved_floor: int = 0
var saved_x: float = 0.0
var saved_facing: float = 1.0

## Phase 4: Per-survivor biography & deed statistics for the Postwar Epilogue Polaroid wall
var history: Dictionary = {}
## Oldest to newest. Keep the recent entries even in an endless campaign.
var journal: Array[String] = []
var journal_unread := false


func get_background() -> String:
	return Voice.background(survivor_id)


func add_journal_entry(day: int, text: String) -> void:
	var note := text.strip_edges()
	if note.is_empty():
		return
	var entry := "第 %d 天 · %s" % [maxi(day, 1), note]
	if journal.has(entry):
		return
	journal.append(entry)
	if journal.size() > JOURNAL_LIMIT:
		journal.pop_front()
	journal_unread = true


static func _default_history(join_day: int = 1) -> Dictionary:
	return {
		"joined_day": join_day,
		"died_day": 0,
		"rubble_cleared": 0,
		"night_scavenges": 0,
		"items_looted": 0,
		"hostiles_downed": 0,
		"innocents_harmed": 0,
		"innocents_killed": 0,
		"neighbors_helped": 0,
		"neighbors_refused": 0,
		"trades_done": 0,
		"breaches_patched": 0,
		"facilities_built": 0,
		"radio_listens": 0,
	}


func init_from_config(cfg: Dictionary, join_day: int = 1) -> void:
	survivor_id = String(cfg["id"])
	saved_floor = int(cfg.get("floor", 0))
	saved_x = float(cfg.get("x", 0.0))
	saved_facing = float(cfg.get("facing", 1.0))
	var stats: Dictionary = cfg.get("initial_stats", {})
	hunger = float(stats.get("hunger", 35.0))
	fatigue = float(stats.get("fatigue", 30.0))
	injury = float(stats.get("injury", 0.0))
	illness = float(stats.get("illness", 0.0))
	mood = float(stats.get("mood", 60.0))
	is_alive = true
	death_note = ""
	history = _default_history(join_day)
	journal.clear()
	add_journal_entry(join_day, Voice.arrival(survivor_id))
	_clamp_all()


func record_stat(stat_key: String, delta: int = 1, day: int = 0) -> void:
	if history.is_empty():
		history = _default_history(1)
	history[stat_key] = int(history.get(stat_key, 0)) + delta
	if day > 0 and delta > 0:
		add_journal_entry(day, Voice.event_note(survivor_id, stat_key))


func get_stat(stat_key: String) -> int:
	return int(history.get(stat_key, 0))


## Independent of the rolling journal, so pruning or reloading can't award a
## second mood change. Only the listener who needed comfort benefits.
func receive_comfort(day: int) -> void:
	if is_alive and mood < 45.0 and get_stat("last_comfort_day") < day:
		mood += 3.0
		history["last_comfort_day"] = day


## Keep the first page for each distinct outcome after the journal rolls over.
## The saved history contains only day numbers, as in earlier versions.
func remember_visit(day: int, event_id: String, outcome: String) -> void:
	var key := event_id + "_" + outcome
	if not is_alive or history.has(key):
		return
	var note := Voice.visit_note(survivor_id, key)
	if not note.is_empty():
		history[key] = day
		add_journal_entry(day, note)


func record_visitor_choice(day: int, event_id: String, accepted: bool) -> void:
	if not is_alive:
		return
	# The concrete memory replaces the generic help/refusal diary line.
	record_stat("neighbors_helped" if accepted else "neighbors_refused")
	remember_visit(day, event_id, "accepted" if accepted else "refused")


func _remembered_visit(final_day: int) -> String:
	# Follow the child's story through to the reply, even if other visitors
	# came later. Otherwise recall the most recent personal encounter.
	var latest := ""
	var mother := ""
	for key: String in Voice.VISIT_NOTES:
		var day := get_stat(key)
		if day <= 0 or day > final_day:
			continue
		if day >= get_stat(latest):
			latest = key
		if key.begins_with("neighbor_mother_meds_") and day >= get_stat(mother):
			mother = key
	var chosen := latest if mother.is_empty() else mother
	if chosen.is_empty():
		return ""
	return "第 %d 天 · %s" % [get_stat(chosen), Voice.visit_note(survivor_id, chosen)]


func build_epilogue_fate_text(
	display_name: String, final_day: int, is_victory: bool, order := "", remaining := ""
) -> String:
	var memory := _remembered_visit(final_day)
	if not is_alive:
		var cause := death_note if not death_note.is_empty() else "没能活着离开这座城。"
		if memory.is_empty() and not journal.is_empty():
			memory = journal.back()
		if history.has("turned_day"):
			return cause + _excerpt(memory)
		return display_name + cause + _excerpt(memory)
	if not is_victory:
		return "%s的下落无人知晓。" % display_name

	if not remaining.is_empty():
		return "%s%s感染还在，距尸变 %s。" % [display_name, Voice.event_note(survivor_id, "still_infected"), remaining]
	return display_name + _after_ceasefire(order) + _excerpt(memory)


func _excerpt(memory: String) -> String:
	return "" if memory.is_empty() else "\n「%s」" % memory


func _after_ceasefire(order: String) -> String:
	if get_stat("innocents_killed") > 0 or get_stat("innocents_harmed") > 0:
		return "再也不必半夜出门了。那些受过伤害的无辜者，却总在梦里出现。"
	if survivor_id == "pavle":
		if order == "deliver":
			return "过桥时手机响了。第 47 单收到一条语音，老爷子说饭盒洗好了，下回路过，进来坐坐。"
		if order == "share":
			return "通车后头一趟又去了三号楼。这回的两份饺子是他自己买的，轻轻挂在门把手上。"
	var helped := get_stat("neighbors_helped")
	if helped >= 2 or (helped > 0 and mood >= 55.0):
		return Voice.after_ceasefire(survivor_id, true)
	if mood < 32.0:
		return "在窗边听了很久的欢呼声。眼下，只想找个安静的地方好好睡一觉。"
	if get_stat("hostiles_downed") > 0:
		return "再也不用守夜了。可每次听到脚步声，还是会下意识地往窗外看。"
	return Voice.after_ceasefire(survivor_id)


func _clamp_all() -> void:
	hunger = clampf(hunger, 0.0, 100.0)
	fatigue = clampf(fatigue, 0.0, 100.0)
	injury = clampf(injury, 0.0, 100.0)
	illness = clampf(illness, 0.0, 100.0)
	mood = clampf(mood, 0.0, 100.0)


func get_combat_hp() -> float:
	if not is_alive:
		return 0.0
	return clampf(100.0 - injury, 0.0, 100.0)


## Applies real combat damage during Night Scavenging directly into `injury` (0..100).
## Returns true if this blow is fatal (HP hits 0 / injury reaches 100).
func apply_combat_damage(dmg: float) -> bool:
	if not is_alive or dmg <= 0.0:
		return not is_alive
	injury = clampf(injury + dmg, 0.0, 100.0)
	mood = clampf(mood - dmg * 0.18, 0.0, 100.0)
	if injury >= 100.0:
		is_alive = false
		return true
	return false


## Applies moral guilt mood penalty when attacking/killing a non-hostile civilian/squatter.
func apply_moral_guilt(killed: bool) -> void:
	if not is_alive:
		return
	mood = clampf(mood - (24.0 if killed else 14.0), 0.0, 100.0)


## Advances survival needs naturally during daytime in-game hours (also responds to indoor freezing cold).
func advance_daytime(game_hours: float, is_sleeping: bool, is_working: bool, indoor_temp_c: float = 15.0) -> void:
	if not is_alive or game_hours <= 0.0:
		return

	# Hunger climbs steadily across the day (slightly slower while resting)
	hunger += (1.15 if is_sleeping else 1.75) * game_hours

	if is_sleeping:
		# Sleeping in a bed during daytime noticeably restores fatigue and eases strain
		fatigue -= 24.0 * game_hours
		mood += 1.8 * game_hours
		if injury > 0.0:
			injury -= 1.2 * game_hours
		if illness > 0.0 and indoor_temp_c >= ShelterConstants.COLD_DANGER_TEMP_C:
			illness -= 1.0 * game_hours
	else:
		fatigue += (2.8 if is_working else 1.85) * game_hours

	# Freezing shelter interior (< 10°C) chills survivors and slowly aggravates illness
	if indoor_temp_c < ShelterConstants.COLD_DANGER_TEMP_C:
		var chill: float = (ShelterConstants.COLD_DANGER_TEMP_C - indoor_temp_c) / 8.0
		mood -= (0.45 + chill * 0.55) * game_hours
		if indoor_temp_c < 7.0:
			illness += (0.40 + chill * 0.50) * game_hours

	# Severe untreated needs gradually weigh down mood
	var mood_drain: float = 0.0
	if hunger >= 70.0:
		mood_drain += 1.6
	if fatigue >= 70.0:
		mood_drain += 1.2
	if injury >= 45.0 or illness >= 45.0:
		mood_drain += 1.4
	if mood_drain > 0.0:
		mood -= mood_drain * game_hours
	elif hunger < 25.0 and fatigue < 35.0 and injury < 15.0 and illness < 15.0 and indoor_temp_c >= ShelterConstants.COLD_DANGER_TEMP_C:
		mood += 0.8 * game_hours

	_clamp_all()


## Applies a consumable item (food / bandage / meds) to this survivor.
func apply_consumable(item_id: StringName) -> Dictionary:
	var item: Dictionary = ItemDatabase.get_item(item_id)
	if item.is_empty() or not item.get("consumable", false):
		return {"ok": false, "summary": "该物品无法直接使用。"}

	var effects: Dictionary = item.get("effects", {})
	# Avoid wasting medical items when already healthy
	if item_id == &"bandage" and injury <= 1.0:
		return {"ok": false, "summary": "目前没有外伤，无需使用绷带。"}
	if item_id == &"meds" and illness <= 1.0:
		return {"ok": false, "summary": "目前并未生病，无需服用药片。"}

	hunger += float(effects.get("hunger", 0.0))
	fatigue += float(effects.get("fatigue", 0.0))
	injury += float(effects.get("injury", 0.0))
	illness += float(effects.get("illness", 0.0))
	mood += float(effects.get("mood", 0.0))
	_clamp_all()

	var verb: String = item.get("use_verb", "使用了")
	var item_name: String = item.get("name", String(item_id))
	return {"ok": true, "summary": "%s了%s。" % [verb, item_name]}


## Settles one night under assignment (&"sleep_bed", &"sleep_floor", &"guard")
## and returns a concise morning diary sentence.
func apply_overnight(assignment: StringName, display_name: String, has_quilt := false) -> String:
	var note: String = ""
	match assignment:
		&"sleep_bed":
			fatigue -= 58.0
			hunger += 16.0
			mood += 9.0
			if injury > 0.0:
				injury -= 10.0
			if illness > 0.0:
				illness -= 8.0
			note = "%s在床上睡了个安稳觉，疲惫明显缓解。" % display_name
		&"sleep_floor":
			hunger += 18.0
			if has_quilt:
				fatigue -= 40.0
				note = "%s裹着厚棉被打了地铺，踏踏实实睡了一觉。" % display_name
			else:
				fatigue -= 24.0
				mood -= 5.0
				if illness > 0.0:
					illness += 5.0
				note = "%s睡在冰冷地板上，勉强休息了一阵，仍有些乏力。" % display_name
		&"guard":
			fatigue += 18.0
			hunger += 20.0
			mood -= 3.0
			note = "%s彻夜留守庇护所，天亮时显得十分疲惫。" % display_name
		_:
			fatigue -= 20.0
			hunger += 18.0
			note = "%s度过了漫长的一夜。" % display_name

	# Severe starvation overnight worsens health slightly
	if hunger >= 85.0:
		mood -= 8.0
		illness += 6.0
		note += " 饥饿感已十分严重。"

	_clamp_all()
	return note


## Settles survival needs after returning from a Night Scavenging run.
## Late return (missed 05:00 am curfew) incurs heavy extra fatigue and mood penalty.
func apply_night_scavenge(display_name: String, location_name: String, forced_late_return: bool, gained_total_items: int) -> String:
	fatigue += 24.0
	hunger += 18.0
	var note: String = ""
	if forced_late_return:
		fatigue += 24.0
		mood -= 14.0
		note = "天亮前未能及时撤离，%s在黎明前一路狂奔才勉强逃回庇护所（%s），筋疲力尽且心神不宁。" % [display_name, location_name]
	else:
		if gained_total_items > 0:
			mood += 4.0
			note = "%s趁夜前往「%s」拾荒并安全撤离，带回了 %d 件新物资。" % [display_name, location_name, gained_total_items]
		else:
			mood -= 2.0
			note = "%s前往「%s」侦察后安全撤回庇护所，未额外带回新物资。" % [display_name, location_name]

	if hunger >= 85.0:
		mood -= 6.0
		note += " 饥饿感已十分严重。"

	_clamp_all()
	return note


## Gameplay link: fatigue, severe hunger, and moderate/severe injury or illness slow movement speed.
func get_move_speed_multiplier() -> float:
	var mult: float = 1.0
	if fatigue >= 85.0:
		mult *= 0.56
	elif fatigue >= 70.0:
		mult *= 0.70
	elif fatigue >= 45.0:
		mult *= 0.84

	if hunger >= 85.0:
		mult *= 0.72
	elif hunger >= 70.0:
		mult *= 0.84

	if injury >= 55.0:
		mult *= 0.78
	if illness >= 55.0:
		mult *= 0.82

	return clampf(mult, 0.42, 1.05)


## Gameplay link: fatigue, hunger, health, and mood directly affect crafting/clearing speed.
func get_work_speed_multiplier() -> float:
	var mult: float = 1.0
	if fatigue >= 85.0:
		mult *= 0.55
	elif fatigue >= 70.0:
		mult *= 0.70
	elif fatigue >= 45.0:
		mult *= 0.84

	if hunger >= 85.0:
		mult *= 0.65
	elif hunger >= 70.0:
		mult *= 0.78
	elif hunger >= 50.0:
		mult *= 0.90

	if injury >= 55.0 or illness >= 55.0:
		mult *= 0.75
	elif injury >= 25.0 or illness >= 25.0:
		mult *= 0.92

	if mood >= 75.0:
		mult *= 1.08
	elif mood < 25.0:
		mult *= 0.78
	elif mood < 45.0:
		mult *= 0.90

	return clampf(mult, 0.40, 1.12)


func get_hunger_tier() -> String:
	if hunger >= 85.0:
		return "极度饥饿"
	if hunger >= 70.0:
		return "非常饥饿"
	if hunger >= 50.0:
		return "饥饿"
	if hunger < 25.0:
		return "饱足"
	return "正常"


func get_fatigue_tier() -> String:
	if fatigue >= 85.0:
		return "精疲力竭"
	if fatigue >= 70.0:
		return "非常疲惫"
	if fatigue >= 45.0:
		return "疲惫"
	return "精神良好"


func get_health_tier() -> String:
	if not is_alive:
		return "已阵亡"
	var parts: Array[String] = []
	if injury >= 80.0:
		parts.append("重伤")
	elif injury >= 55.0:
		parts.append("受伤")
	elif injury >= 25.0:
		parts.append("轻伤")

	if illness >= 80.0:
		parts.append("重病")
	elif illness >= 55.0:
		parts.append("生病")
	elif illness >= 25.0:
		parts.append("轻微生病")

	if parts.is_empty():
		return "健康"
	return " / ".join(parts)


func get_mood_tier() -> String:
	if mood >= 75.0:
		return "安心"
	if mood >= 45.0:
		return "平静"
	if mood >= 25.0:
		return "低落"
	return "沮丧"


## Returns concise warning tags for the bottom-right survivor card (ref_02 orange tags!).
func get_warning_tags() -> Array[Dictionary]:
	var tags: Array[Dictionary] = []
	if hunger >= 50.0:
		tags.append({"text": get_hunger_tier(), "severe": hunger >= 75.0})
	if fatigue >= 45.0:
		tags.append({"text": get_fatigue_tier(), "severe": fatigue >= 75.0})
	if injury >= 25.0:
		var lbl: String = "重伤" if injury >= 80.0 else ("受伤" if injury >= 55.0 else "轻伤")
		tags.append({"text": lbl, "severe": injury >= 55.0, "critical": injury >= 80.0})
	if illness >= 25.0:
		var lbl: String = "重病" if illness >= 80.0 else ("生病" if illness >= 55.0 else "轻微生病")
		tags.append({"text": lbl, "severe": illness >= 55.0, "critical": illness >= 80.0})
	if mood < 45.0:
		tags.append({"text": get_mood_tier(), "severe": mood < 25.0})
	return tags


## Returns structured 4-axis breakdown for the Bio / Detail popover.
func get_detailed_rows() -> Array[Dictionary]:
	var health_bad: float = maxf(injury, illness)
	return [
		{"axis": "饥饿", "tier": get_hunger_tier(), "ratio": 1.0 - hunger / 100.0, "warn": hunger >= 50.0},
		{"axis": "疲劳", "tier": get_fatigue_tier(), "ratio": 1.0 - fatigue / 100.0, "warn": fatigue >= 45.0},
		{"axis": "健康", "tier": get_health_tier(), "ratio": 1.0 - health_bad / 100.0, "warn": health_bad >= 25.0},
		{"axis": "心情", "tier": get_mood_tier(), "ratio": mood / 100.0, "warn": mood < 45.0},
	]


## Applies overnight cold sickness impact when indoor shelter temperature drops below 10°C.
func apply_overnight_cold(indoor_temp_c: float) -> bool:
	if not is_alive or indoor_temp_c >= ShelterConstants.COLD_DANGER_TEMP_C:
		return false
	var severity: float = clampf((ShelterConstants.COLD_DANGER_TEMP_C - indoor_temp_c) / 6.0, 0.25, 1.5)
	illness += 12.0 + severity * 10.0
	mood -= 4.0 + severity * 4.0
	_clamp_all()
	return true


func to_dict() -> Dictionary:
	return {
		"survivor_id": survivor_id,
		"hunger": snappedf(hunger, 0.01),
		"fatigue": snappedf(fatigue, 0.01),
		"injury": snappedf(injury, 0.01),
		"illness": snappedf(illness, 0.01),
		"mood": snappedf(mood, 0.01),
		"is_alive": is_alive,
		"death_note": death_note,
		"saved_floor": saved_floor,
		"saved_x": snappedf(saved_x, 0.01),
		"saved_facing": saved_facing,
		"history": history.duplicate(true),
		"journal": journal.duplicate(),
		"journal_unread": journal_unread,
	}


func from_dict(d: Dictionary) -> void:
	survivor_id = String(d.get("survivor_id", survivor_id))
	hunger = float(d.get("hunger", 35.0))
	fatigue = float(d.get("fatigue", 30.0))
	injury = float(d.get("injury", 0.0))
	illness = float(d.get("illness", 0.0))
	mood = float(d.get("mood", 60.0))
	is_alive = bool(d.get("is_alive", true))
	death_note = String(d.get("death_note", ""))
	saved_floor = int(d.get("saved_floor", 0))
	saved_x = float(d.get("saved_x", 0.0))
	saved_facing = float(d.get("saved_facing", 1.0))
	history = _default_history(1)
	var h_raw: Variant = d.get("history", {})
	if h_raw is Dictionary:
		for hk in (h_raw as Dictionary).keys():
			history[String(hk)] = int(h_raw[hk])
	journal.clear()
	var entries: Variant = d.get("journal", [])
	if entries is Array:
		for line in entries.slice(-JOURNAL_LIMIT):
			if line is String and not line.strip_edges().is_empty():
				journal.append(line)
	journal_unread = not journal.is_empty() and bool(d.get("journal_unread", false))
	_clamp_all()
