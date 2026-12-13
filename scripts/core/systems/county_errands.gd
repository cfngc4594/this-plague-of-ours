class_name CountyErrands
extends RefCounted

## Night choices are attached to the location. Previewing a destination cannot
## create a snapshot or unlock any of its containers.
static func result(run: RunState, site: StringName) -> String:
	var snapshot: Dictionary = run.visited_locations.get(String(site), {})
	return snapshot.get("letter", {}).get("choice", "")


static func restore(site: StringName, raw: Variant, today: int) -> Dictionary:
	if not raw is Dictionary or not raw.get("choice") is String:
		return {}
	var picked: String = raw.choice
	if CountyStories.get_choice(site, picked).is_empty():
		return {}
	var date: Variant = raw.get("day", 0)
	if not (date is float or date is int) or date < 1 or date > today:
		return {}
	# A previous day's reply has already been delivered, even in a save
	# without a receipt. Never restore a user-supplied reward payload.
	return {"choice": picked, "day": int(date), "reported": date < today or raw.get("reported", false) == true}


static func district_heat(run: RunState) -> float:
	var picked := result(run, &"boiler_house")
	return float(CountyStories.get_choice(&"boiler_house", picked).get("heat", 0.0))


## Stage the whole exchange, preserving slot order, before writing anything.
static func preview(pack: BackpackInventory, choice: Dictionary) -> Dictionary:
	if pack == null or choice.is_empty():
		return {"reason": "这件事已经过去了"}
	var trial := BackpackInventory.new(pack.capacity)
	trial.slots = pack.get_slots_copy()
	for id in choice.get("cost", {}):
		var n := int(choice.cost[id])
		if trial.remove_item(id, n) != n:
			return {"reason": "背包里缺%s" % CountyStories.quantities({id: n - pack.get_item_count(id)})}
	for id in choice.get("pack", {}):
		var n := int(choice.pack[id])
		if trial.add_item(id, n) != n:
			return {"reason": "背包放不下，先腾些位置"}
	return {"reason": "", "slots": trial.slots}


static func choose(run: RunState, site: StringName, who: StringName, pack: BackpackInventory, key: String) -> bool:
	if not run.has_visited_location(site) or result(run, site) != "":
		return false
	var person := run.get_survivor_state(who)
	if not person or not person.is_alive:
		return false
	var action := CountyStories.get_choice(site, key)
	var staged := preview(pack, action)
	if not staged.reason.is_empty():
		return false
	run.visited_locations[String(site)].letter = {"choice": key, "day": run.day, "reported": false}
	pack.slots = staged.slots
	person.add_journal_entry(run.day, action.note)
	if action.has("mood"):
		for id in run.get_alive_survivor_ids():
			var st := run.get_survivor_state(id)
			st.mood = clampf(st.mood + float(action.mood), 0.0, 100.0)
	return true


## Parcels reach the entrance at dawn, after the night has been resolved.
## This does not consume the day's visitor slot or occupy a backpack slot.
static func dawn_report(run: RunState, report: Array[String]) -> void:
	for id in run.visited_locations:
		var entry: Dictionary = run.visited_locations[id].get("letter", {})
		if entry.is_empty() or entry.reported or entry.day != run.day:
			continue
		var action := CountyStories.get_choice(id, entry.choice)
		if action.is_empty():
			continue
		entry.reported = true
		var text := "【%s】%s" % [CountyStories.get_letter(id).title, action.get("reply", action.note)]
		if action.has("delivery"):
			for item in action.delivery:
				run.add_item(item, action.delivery[item])
			text += "  收到" + CountyStories.quantities(action.delivery)
		elif action.has("heat"):
			text += "  楼内 +%d°C" % action.heat
		report.append(text)
