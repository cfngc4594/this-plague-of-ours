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
