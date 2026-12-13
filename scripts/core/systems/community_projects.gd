class_name CommunityProjects
extends RefCounted

## Work started in a particular slot continues through short days, travel
## and save/load. Use the shelter calendar, never the wall clock.
const JOBS := {
	&"planter": {
		"cost": {&"seed": 1, &"water": 2}, "duration": 18 * 60,
		"output": &"vegetables", "amount": 3, "plant": "播种", "collect": "收菜",
		"label": "菜籽包 ×1、净水 ×2", "waiting": "菜苗生长中",
	},
	&"crock": {
		"cost": {&"vegetables": 2, &"water": 1}, "duration": 10 * 60,
		"output": &"kraut", "amount": 3, "plant": "装缸", "collect": "出缸",
		"label": "蔬菜 ×2、净水 ×1", "waiting": "酸菜还没到火候",
	},
}
const PAGES := [
	"厂报上的劳模合影，第一排有个小孩正冲镜头扮鬼脸。",
	"一张两毛钱的电影票夹在书里，背面写着「散场后等我」。",
	"旧报纸预告今晚恢复供暖。再一看，是八年前的今天。",
	"有人用红笔圈出了招工启事，又在旁边算了一遍往返车费。",
	"翻到那页桥梁竣工的照片，当年过桥的头一辆车是辆自行车。",
	"有张借书卡一直没还，最后一行的字跟楼道里的寻物启事一模一样。",
]


static func now(run: RunState) -> float:
	return (run.day - 1) * 1440.0 + run.day_minutes


static func progress(run: RunState, slot: StringName, at: float = -1.0) -> float:
	var state := run.get_facility_state(slot)
	if not state.has("ready_at"):
		return -1.0
	var job: Dictionary = JOBS.get(StringName(run.built_facilities.get(String(slot), "")), {})
	if job.is_empty():
		return -1.0
	var time := now(run) if at < 0.0 else at
	return clampf(1.0 - (float(state.ready_at) - time) / float(job.duration), 0.0, 1.0)


## A job can finish in the middle of an expedition. Show the first daytime
## minute the residents can use it, rounding up to match the HUD clock.
static func collection_time(run: RunState, slot: StringName) -> String:
	var state := run.get_facility_state(slot)
	if not state.has("ready_at"):
		return ""
	var ready := ceili(float(state.ready_at))
	var day := floori(ready / 1440.0) + 1
	var minute := ready % 1440
	if minute >= ShelterConstants.DAY_END_MINUTES:
		day += 1
		minute = 0
	minute = maxi(minute, int(ShelterConstants.DAY_START_MINUTES))
	return "第 %d 天 %02d:%02d" % [day, minute / 60, minute % 60]


static func harvest(run: RunState, kind: StringName) -> int:
	var bonus := 1 if kind == &"planter" and CountyCallers.helped(run, "visit_seed") else 0
	return int(JOBS[kind].amount) + bonus


static func reading_bonus(run: RunState) -> int:
	return 12 if CountyCallers.helped(run, "visit_library") else 8


static func dawn_report(run: RunState, report: Array[String]) -> void:
	var tomorrow := run.day * 1440.0 + ShelterConstants.DAY_START_MINUTES
	for key in run.built_facilities:
		var kind := StringName(run.built_facilities[key])
		if not JOBS.has(kind):
			continue
		var slot := StringName(key)
		var current := progress(run, slot)
		if current < 0 or current >= 1.0:
			continue
		var job: Dictionary = JOBS[kind]
		if progress(run, slot, tomorrow) >= 1.0:
			report.append("【%s】天亮可以%s了，有%s ×%d 等着收。" % [
				RecipeDatabase.get_recipe(kind).name, job.collect, ItemDatabase.get_item_name(job.output), harvest(run, kind)])
		else:
			report.append("【%s】%s 可以%s。" % [
				RecipeDatabase.get_recipe(kind).name, collection_time(run, slot), job.collect])


static func read(run: RunState, reader: StringName) -> bool:
	var person := run.get_survivor_state(reader)
	if person == null or person.get_stat("read_day") == run.day:
		return false
	person.history["read_day"] = run.day
	person.mood = minf(100, person.mood + reading_bonus(run))
	person.fatigue = maxf(0, person.fatigue - 4.0)
	var offset := maxi(0, run.get_roster_ids().find(reader))
	person.add_journal_entry(run.day, PAGES[(run.day - 1 + offset) % PAGES.size()])
	return true


static func operate(run: RunState, slot: StringName, action: StringName) -> bool:
	var kind := StringName(run.built_facilities.get(String(slot), ""))
	if not JOBS.has(kind):
		return false
	var job: Dictionary = JOBS[kind]
	var state := run.get_facility_state(slot)
	if action == &"collect" and progress(run, slot) >= 1.0:
		state.erase("ready_at")
		run.add_item(job.output, harvest(run, kind))
		return true
	if action == &"start" and not state.has("ready_at") and run.consume_items(job.cost):
		state.ready_at = now(run) + job.duration
		return true
	return false
