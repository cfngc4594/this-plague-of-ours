extends Node

## Exercise the real visitor scheduler and JSON codec without touching a save slot.
const MOTHER := "neighbor_mother_meds"
var _passed := 0
var _failed := 0


func _ready() -> void:
	_follow_up()
	_same_recipient()
	_refusal()
	_fallen_donor()
	_other_choices()
	_legacy()
	_county()
	_street_callers()
	_missed_visit()
	_street_radio()
	print("=== Personal stories: %d passed, %d failed ===" % [_passed, _failed])
	get_tree().quit(1 if _failed else 0)


func _check(ok: bool, message: String) -> void:
	if ok:
		_passed += 1
	else:
		push_error("[FAIL] " + message)
		_failed += 1


func _county() -> void:
	GameState.reset_runtime(true)
	var run := GameState.run_state
	var rider := run.get_survivor_state(&"pavle")
	_check(rider.get_background().contains("外卖") and rider.journal[0].contains("三号楼"), "Rider's first order")
	rider.journal.append("第 3 天 · 我让布鲁诺进来了。")
	run.last_radio_broadcast = {"war_title": "国际频道 · 旧消息"}
	run = _reload()
	_check(run.get_survivor_state(&"pavle").journal.back() == "第 3 天 · 我让马师傅进来了。", "Local names in previous diaries")
	_check(run.last_radio_broadcast.war_title.contains("北岭"), "Restore county radio without a second reward")
	run.day = run.ceasefire_target_day
	_check(WeatherSystem.generate_radio_broadcast(run).war_title.contains("明早发车"), "Last night before transport")


func _reload() -> RunState:
	var run := RunState.new()
	_check(run.from_json(GameState.run_state.to_json()), "Story data reloads")
	GameState.load_run_state(run)
	return run


func _ask() -> void:
	GameState.reset_runtime(true)
	GameState.run_state.day = 4
	GameState.force_trigger_daily_visitor(MOTHER)
	GameState.answer_front_door(&"pavle")


func _follow_up() -> void:
	_ask()
	var run := GameState.run_state
	var p := run.get_survivor_state(&"pavle")
	p.journal_unread = false
	run.inventory.erase("meds")
	_check(not GameState.resolve_visitor_event(true).ok, "Cannot give missing medicine")
	_check(not p.journal_unread and not run.completed_event_ids.has(MOTHER), "Failed choice creates no history")
	run.add_item(&"meds", 2)
	_check(GameState.resolve_visitor_event(true).ok, "Can retry with supplies")
	_check(p.journal.size() == 2 and p.journal_unread and p.journal.back().contains("急件"), "One courier note")
	_check(not GameState.resolve_visitor_event(true).ok and run.get_item_count(&"meds") == 1, "No duplicate donation")
	run = _reload()
	run.day = 6
	run.prepare_for_new_day()
	_check(run.visitor_state.event_id == "delayed_gift", "Return scheduled after load")
	run = _reload()
	p = run.get_survivor_state(&"pavle")
	var k := run.get_survivor_state(&"katia")
	p.journal_unread = false
	k.journal_unread = false
	_check(not p.build_epilogue_fate_text("周远", 6, true).contains("退烧"), "An unanswered knock reveals nothing")
	GameState.force_trigger_daily_visitor()
	GameState.answer_front_door(&"katia")
	_check(GameState.resolve_visitor_event(true).ok, "Another resident can receive the gift")
	_check(p.journal_unread and p.journal.back().contains("回信"), "Donor learns the outcome")
	_check(k.journal_unread and k.journal.size() == 2 and k.journal.back().contains("退烧") and k.journal.back().contains("窗子"), "Door opener keeps her own note")
	_check(p.get_stat("neighbors_helped") == 1 and k.get_stat("neighbors_helped") == 0, "Gift grants no extra help credit")
	p.mood = 82.0
	k.mood = 82.0
	_check(p.build_epilogue_fate_text("周远", 6, true).contains("热茶") and k.build_epilogue_fate_text("林岚", 6, true).contains("笔迹"), "Only the helper gets the neighbors' ending")
	_check(not GameState.resolve_visitor_event(true).ok and run.pending_gifts.is_empty(), "Gift can only be claimed once")
	for i in SurvivorSurvivalState.JOURNAL_LIMIT:
		p.add_journal_entry(i + 7, "一页手记")
	p = _reload().get_survivor_state(&"pavle")
	_check(p.build_epilogue_fate_text("周远", 25, true).contains("孩子退烧了"), "Reply survives journal rollover and reload")


func _same_recipient() -> void:
	_ask()
	var run := GameState.run_state
	run.add_item(&"meds", 1)
	GameState.resolve_visitor_event(true)
	run.day = 6
	run.prepare_for_new_day()
	GameState.force_trigger_daily_visitor()
	GameState.resolve_visitor_event(true, &"pavle")
	_check(run.get_survivor_state(&"pavle").journal.size() == 3, "Donor who opens the door records one reply")
	_check(run.get_survivor_state(&"katia").journal.size() == 1, "Uninvolved companion gains no memory")


func _refusal() -> void:
	_ask()
	var run := GameState.run_state
	var p := run.get_survivor_state(&"pavle")
	GameState.resolve_visitor_event(false)
	var ending := p.build_epilogue_fate_text("周远", 6, true)
	_check(p.get_stat("neighbors_refused") == 1 and run.pending_gifts.is_empty(), "Refusal schedules no reply")
	_check(ending.contains("近路") and not ending.contains("退烧"), "Refusal does not predict the child's fate")
	p.journal_unread = false
	GameState.force_trigger_daily_visitor(MOTHER)
	GameState.resolve_visitor_event(false, &"pavle")
	_check(not p.journal_unread and p.get_stat("neighbors_refused") == 2, "Recurring encounter counts without duplicate prose")


func _fallen_donor() -> void:
	_ask()
	var run := GameState.run_state
	run.add_item(&"meds", 1)
	GameState.resolve_visitor_event(true)
	var p := run.get_survivor_state(&"pavle")
	p.is_alive = false
	p.death_note = "在老宅失去了生命。"
	run.day = 6
	run.prepare_for_new_day()
	GameState.force_trigger_daily_visitor()
	GameState.resolve_visitor_event(true, &"katia")
	var ending := p.build_epilogue_fate_text("周远", 6, true)
	_check(p.journal.size() == 2 and ending.contains("急件") and ending.count(p.death_note) == 1, "Memorial keeps the note and one cause of death")
	_check(not ending.contains("退烧"), "No messages to the dead")


func _other_choices() -> void:
	GameState.reset_runtime(true)
	var run := GameState.run_state
	var p := run.get_survivor_state(&"pavle")
	var k := run.get_survivor_state(&"katia")
	GameState.force_trigger_daily_visitor("recruit_bruno")
	GameState.resolve_visitor_event(true, &"katia")
	_check(k.journal.back().contains("马师傅") and run.has_survivor_in_roster(&"bruno"), "Recruitment belongs to the host")
	GameState.force_trigger_daily_visitor("neighbor_haul_help")
	GameState.resolve_visitor_event(true, &"katia", &"pavle")
	_check(p.journal.size() == 1, "No return narrative at departure")
	GameState.complete_away_helper_return(true)
	_check(p.journal.back().contains("地窖") and k.journal.size() == 2, "Actual helper remembers the trip")


func _legacy() -> void:
	GameState.reset_runtime(true)
	GameState.run_state.pending_gifts.append({"deliver_day": 2, "source_title": "邻居", "items": {"water": 1}})
	var run := _reload()
	run.day = 2
	run.prepare_for_new_day()
	var water := run.get_item_count(&"water")
	GameState.force_trigger_daily_visitor()
	GameState.resolve_visitor_event(true, &"katia")
	_check(run.get_item_count(&"water") == water + 1, "Legacy gifts still pay out")
	_check(run.get_survivor_state(&"katia").journal.size() == 1, "No guessing the source of legacy gifts")


func _street_callers() -> void:
	var seen := {}
	for site in CountyStories.LETTERS:
		for key in CountyStories.LETTERS[site].choices:
			var action := CountyStories.get_choice(site, key)
			if not action.has("caller"):
				continue
			var event := String(action.caller)
			_check(not seen.has(event) and CountyCallers.EVENTS.has(event), "Unique next-day event " + event)
			seen[event] = true
			for accept in [false, true]:
				_one_caller(site, key, event, accept)
	_check(seen.size() == 4, "Four scheduled visits")


func _one_caller(site: StringName, key: String, event: String, accept: bool) -> void:
	GameState.reset_runtime(true)
	var run := GameState.run_state
	run.get_or_init_location_state(site)
	var pack := BackpackInventory.new(12)
	pack.add_item(&"wire", 2)
	_check(CountyErrands.choose(run, site, &"pavle", pack, key), "Preceding night " + event)
	var report: Array[String] = []
	CountyErrands.dawn_report(run, report)
	run.day += 1
	run.prepare_for_new_day()
	run.day_minutes = 600
	GameState.visitors.advance_daytime()
	run.day_minutes = CountyCallers.EARLIEST
	GameState.visitors.advance_daytime()
	_check(GameState.answer_front_door(&"katia") == "trader_franko", "Never replace scheduled trader " + event)
	GameState.visitors.advance_daytime()
	_check(run.visitor_state.event_id == "trader_franko", "Keep active trade " + event)
	GameState.dismiss_trader()
	GameState.visitors.advance_daytime()
	_check(run.visitor_state.event_id == event and GameState.has_active_front_door_visitor(), "Second knock " + event)
	run = _reload()
	_check(GameState.answer_front_door(&"katia") == event, "Restored visitor " + event)
	var config := DayEventDatabase.get_event(event)
	for item in config.cost:
		run.inventory.erase(item)
	_check(not GameState.resolve_visitor_event(true).ok and GameState.has_active_front_door_visitor(),
			"Allow missing supply retry " + event)
	for item in config.cost:
		run.add_item(item, config.cost[item])
	var counts := run.inventory.duplicate()
	_check(GameState.resolve_visitor_event(accept).ok, "Resolve " + event)
	_check(not GameState.resolve_visitor_event(accept).ok, "No duplicate reward " + event)
	if accept:
		for item in config.cost:
			counts.erase(item)
		for item in config.get("reward", {}):
			counts[item] = int(counts.get(item, 0)) + int(config.reward[item])
	_check(counts == run.inventory, "Exact receipt " + event)
	run = _reload()
	_check(CountyCallers.helped(run, event) == accept and CountyCallers.next_caller(run).is_empty(),
			"One-time visit " + event)
	var memory := event + ("_accepted" if accept else "_refused")
	_check(run.get_survivor_state(&"katia").get_stat(memory) == run.day, "Real visitor memory " + event)
	if event == "visit_library":
		var reader := run.get_survivor_state(&"pavle")
		reader.mood = 20
		_check(CommunityProjects.read(run, &"pavle") and is_equal_approx(reader.mood, 32.0 if accept else 28.0),
				"The other resident can read the circulating books")
	if event == "visit_seed":
		var slot := &"slot_t_window"
		run.set_slot_facility(slot, &"planter")
		run.set_facility_state(slot, {"ready_at": CommunityProjects.now(run)})
		var before := run.get_item_count(&"vegetables")
		_check(CommunityProjects.operate(run, slot, &"collect") and run.get_item_count(&"vegetables") == before + (4 if accept else 3),
				"Advice affects a real harvest")


func _missed_visit() -> void:
	GameState.reset_runtime(true)
	var run := GameState.run_state
	for pair in [[&"canteen", "deliver"], [&"riverside_market", "seed"]]:
		run.get_or_init_location_state(pair[0])
		_check(CountyErrands.choose(run, pair[0], &"pavle", BackpackInventory.new(12), pair[1]), "Build reply queue")
		run.day += 1
		run.prepare_for_new_day()
	run.day_minutes = CountyCallers.EARLIEST - 10
	GameState.visitors.advance_daytime()
	_check(GameState.answer_front_door(&"pavle") == "recruit_bruno", "Recruit still available with two pending visits")
	_check(GameState.resolve_visitor_event(true).ok, "Invite the cook before afternoon visits")
	GameState.visitors.advance_daytime()
	_check(not GameState.has_active_front_door_visitor(), "No early knock")
	run.day_minutes = CountyCallers.EARLIEST
	GameState.visitors.advance_daytime()
	_check(run.visitor_state.event_id == "visit_order", "Oldest pending visitor gets first turn")
	run.day_minutes = CountyCallers.LEAVE
	GameState.visitors.advance_daytime()
	_check(not GameState.has_active_front_door_visitor() and CountyCallers.next_caller(run) == "visit_order",
			"Unanswered visitor can return tomorrow")
	run = _reload()
	run.day += 1
	run.prepare_for_new_day()
	run.day_minutes = CountyCallers.EARLIEST
	GameState.visitors.advance_daytime()
	_check(GameState.answer_front_door(&"bruno") == MOTHER, "Main story protected on day 4")
	GameState.resolve_visitor_event(false)
	GameState.visitors.advance_daytime()
	_check(GameState.answer_front_door(&"bruno") == "visit_order", "Another resident can answer missed knock")
	GameState.resolve_visitor_event(false)
	GameState.visitors.advance_daytime()
	_check(not GameState.has_active_front_door_visitor() and CountyCallers.next_caller(run) == "visit_seed",
			"No third caller today, preserve queue")


func _street_radio() -> void:
	var run := RunState.create_new_run()
	var stories := {}
	for day in range(1, 10):
		run.day = day
		var data := WeatherSystem.generate_radio_broadcast(run)
		stories[data.community_title] = true
	_check(stories.size() == 9 and run.visited_locations.is_empty(), "Nine leads without discovering a room")
	run.day = 1
	run.get_or_init_location_state(&"boiler_house")
	var pack := BackpackInventory.new(4)
	pack.add_item(&"wire", 1)
	_check(CountyErrands.choose(run, &"boiler_house", &"pavle", pack, "heating"), "Reconnect heating")
	run.day += 1
	run.prepare_for_new_day()
	var bulletin := WeatherSystem.generate_radio_broadcast(run)
	_check(bulletin.weather_body.contains("接回暖气") and not bulletin.war_body.contains("停暖"),
			"Heating and traffic announcements agree")
	_check(bulletin.community_body.contains("老梁") and bulletin.community_body.contains("零件"), "Caller's supply tip")
	run.completed_event_ids.append("visit_heat")
	_check(not WeatherSystem.generate_radio_broadcast(run).community_body.contains("老梁"), "Pending calls only")
	for site in CountyStories.LETTERS:
		var choices: Dictionary = CountyStories.LETTERS[site].choices
		run.get_or_init_location_state(site).letter = {"choice": choices.keys()[0], "day": run.day, "reported": true}
	_check(WeatherSystem.generate_radio_broadcast(run).community_title.contains("回音"), "Last broadcast after all nine choices")
