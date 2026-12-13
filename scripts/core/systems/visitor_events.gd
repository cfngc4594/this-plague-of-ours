class_name VisitorEvents
extends RefCounted

## Visit schedule, negotiations, recruitment, donations and away-help returns.
var session: GameSession
var run_state: RunState:
	get:
		return session.run_state


func _init(runtime: GameSession) -> void:
	session = runtime


func advance_daytime() -> void:
	if not run_state:
		return
	CountyCallers.try_schedule(run_state)
	_tick_daily_visitor_schedule()
	if not run_state.away_helper.is_empty():
		var return_at := float(run_state.away_helper.get("return_minutes", ShelterConstants.AWAY_HELPER_RETURN_MINUTES))
		if run_state.day_minutes >= return_at:
			complete_away_helper_return(false)


func _tick_daily_visitor_schedule() -> void:
	if run_state and run_state.outbreak and run_state.outbreak.active:
		return
	if run_state == null or run_state.visitor_state.is_empty():
		return
	var vs: Dictionary = run_state.visitor_state
	var eid: String = String(vs.get("event_id", ""))
	if eid.is_empty():
		return
	var status: String = String(vs.get("status", "none"))
	var arrive_m: float = float(vs.get("arrive_minutes", ShelterConstants.VISITOR_ARRIVE_MINUTES))
	var leave_m: float = float(vs.get("leave_minutes", ShelterConstants.VISITOR_LEAVE_MINUTES))

	if status == "scheduled" and run_state.day_minutes >= arrive_m:
		vs["status"] = "waiting"
		session.visitor_state_changed.emit(vs)
		var v_label: String = get_active_visitor_display_name()
		session.emit_toast(
			session.get_front_door_position() + Vector3(0.5, 1.85, 0.0),
			"咚咚咚！前门外有访客敲门：%s（点击前门气泡接待）" % v_label,
			true
		)
	elif status in ["waiting", "answered"] and run_state.day_minutes >= leave_m:
		vs["status"] = "left"
		session.visitor_state_changed.emit(vs)
		session.emit_toast(
			session.get_front_door_position() + Vector3(0.5, 1.85, 0.0),
			"天色渐晚，前门外的访客转身离去了。",
			false
		)


## Forces today's scheduled visitor to knock immediately (or spawns a specific visitor for tests).
func force_trigger_daily_visitor(override_event_id: String = "") -> bool:
	if run_state == null:
		return false
	if not override_event_id.is_empty():
		var stock: Dictionary = DayEventDatabase.generate_trader_stock(run_state.day, run_state.market_event_id) if override_event_id == "trader_franko" else {}
		run_state.visitor_state = {
			"day": run_state.day,
			"event_id": override_event_id,
			"status": "waiting",
			"arrive_minutes": run_state.day_minutes,
			"leave_minutes": ShelterConstants.VISITOR_LEAVE_MINUTES,
			"answered_by": "",
			"trader_stock": stock,
			"gift_payload": {},
		}
		session.visitor_state_changed.emit(run_state.visitor_state)
		return true
	if run_state.visitor_state.is_empty() or String(run_state.visitor_state.get("event_id", "")).is_empty():
		return false
	var st_str: String = String(run_state.visitor_state.get("status", "none"))
	if st_str == "scheduled" or st_str == "waiting":
		run_state.visitor_state["status"] = "waiting"
		session.visitor_state_changed.emit(run_state.visitor_state)
		return true
	return false


func has_active_front_door_visitor() -> bool:
	if run_state and run_state.outbreak and run_state.outbreak.active:
		return false
	if run_state == null or run_state.visitor_state.is_empty():
		return false
	var eid: String = String(run_state.visitor_state.get("event_id", ""))
	if eid.is_empty():
		return false
	var status: String = String(run_state.visitor_state.get("status", "none"))
	# Dismissing a conversation with Escape still leaves a chance to answer.
	return status in ["waiting", "answered"]


func get_active_visitor_display_name() -> String:
	if run_state == null or run_state.visitor_state.is_empty():
		return ""
	var eid: String = String(run_state.visitor_state.get("event_id", ""))
	if eid == "trader_franko":
		return "赶集商贩「老邱」"
	if eid == "delayed_gift":
		var gp: Dictionary = run_state.visitor_state.get("gift_payload", {})
		return String(gp.get("source_title", "邻居送来谢礼"))
	var ev: Dictionary = DayEventDatabase.get_event(eid)
	return String(ev.get("visitor_name", "陌生访客"))


func answer_front_door(survivor_id: StringName) -> String:
	if not has_active_front_door_visitor() or run_state == null:
		return ""
	var vs: Dictionary = run_state.visitor_state
	var eid: String = String(vs.get("event_id", ""))
	vs["status"] = "answered"
	vs["answered_by"] = String(survivor_id)
	session.visitor_state_changed.emit(vs)
	if eid == "trader_franko":
		session.trade_panel_requested.emit()
	else:
		session.visitor_event_panel_requested.emit(eid)
	return eid


func dismiss_trader() -> void:
	if run_state == null or run_state.visitor_state.is_empty():
		return
	if String(run_state.visitor_state.get("event_id", "")) == "trader_franko":
		run_state.visitor_state["status"] = "resolved"
		session.visitor_state_changed.emit(run_state.visitor_state)
		session.emit_toast(session.get_front_door_position() + Vector3(0.5, 1.85, 0.0), "老邱背起行囊告辞，约定改日再来。", false)


func get_active_trade_negotiation_bonus(negotiator_id: StringName = &"") -> float:
	var nid: StringName = negotiator_id
	if nid == &"" and run_state != null and not run_state.visitor_state.is_empty():
		nid = StringName(String(run_state.visitor_state.get("answered_by", "")))
	if nid == &"":
		nid = session.selected_survivor_id
	# Katia's signature trait ("善于交涉") gives +12% bargaining value!
	if nid == &"katia":
		return 1.12
	return 1.0


## Executes a validated pure-barter trade with Wandering Trader Franko.
## Rejects if value ratio is below acceptable threshold or stock is insufficient.
func execute_barter_trade(
	player_offer: Dictionary,
	trader_offer: Dictionary,
	negotiator_id: StringName = &""
) -> Dictionary:
	if run_state == null or run_state.visitor_state.is_empty():
		return {"ok": false, "summary": "当前没有商人在门口。"}
	var vs: Dictionary = run_state.visitor_state
	if String(vs.get("event_id", "")) != "trader_franko":
		return {"ok": false, "summary": "当前访客并非商人。"}
	var trader_stock: Dictionary = vs.get("trader_stock", {})

	# Validate player inventory & trader stock
	for k in player_offer.keys():
		var q: int = int(player_offer[k])
		if q > 0 and run_state.get_item_count(StringName(k)) < q:
			return {"ok": false, "summary": "我方仓库「%s」库存不足。" % ItemDatabase.get_item_name(StringName(k))}
	for k in trader_offer.keys():
		var q: int = int(trader_offer[k])
		if q > 0 and int(trader_stock.get(String(k), 0)) < q:
			return {"ok": false, "summary": "商人处「%s」存货不足。" % ItemDatabase.get_item_name(StringName(k))}

	var neg_bonus: float = get_active_trade_negotiation_bonus(negotiator_id)
	var eval: Dictionary = DayEventDatabase.evaluate_barter_offer(
		player_offer, trader_offer, run_state.market_event_id, neg_bonus
	)
	if not bool(eval.get("acceptable", false)):
		return {"ok": false, "summary": String(eval.get("verdict", "报价不足，无法成交。")), "eval": eval}

	# Commit barter swap cleanly
	for k in player_offer.keys():
		var q: int = int(player_offer[k])
		if q > 0:
			run_state.remove_item(StringName(k), q)
			trader_stock[String(k)] = int(trader_stock.get(String(k), 0)) + q
	for k in trader_offer.keys():
		var q: int = int(trader_offer[k])
		if q > 0:
			run_state.add_item(StringName(k), q)
			var rem: int = int(trader_stock.get(String(k), 0)) - q
			if rem <= 0:
				trader_stock.erase(String(k))
			else:
				trader_stock[String(k)] = rem

	var actor: StringName = negotiator_id if negotiator_id != &"" else StringName(String(vs.get("answered_by", "")))
	if actor == &"":
		actor = session.selected_survivor_id
	session.record_survivor_stat(actor, "trades_done", 1)
	AudioManager.play_sfx(&"barter_deal", -1.5, 0.04, 0.15)
	session.inventory_changed.emit()
	session.visitor_state_changed.emit(vs)
	return {"ok": true, "summary": "以物易物成交！物资已更新至公共仓库。", "eval": eval}


## Resolves a non-trader front-door visitor event (recruit, moral donate, away-help, delayed gift).
func resolve_visitor_event(
	accept: bool,
	actor_id: StringName = &"",
	chosen_helper_id: StringName = &""
) -> Dictionary:
	if run_state == null or run_state.visitor_state.is_empty():
		return {"ok": false, "summary": "当前没有可处理的来访事件。"}
	var vs: Dictionary = run_state.visitor_state
	var eid: String = String(vs.get("event_id", ""))
	if eid.is_empty() or eid == "trader_franko":
		return {"ok": false, "summary": "当前事件不适用此操作。"}
	if vs.get("status") not in ["waiting", "answered"]:
		return {"ok": false, "summary": "这次来访已结束。"}

	var actor: StringName = actor_id
	if actor == &"":
		actor = StringName(String(vs.get("answered_by", "")))
	if actor == &"":
		actor = session.selected_survivor_id

	if eid == "delayed_gift":
		return _deliver_gift(vs, actor)

	var ev: Dictionary = DayEventDatabase.get_event(eid)
	if ev.is_empty():
		vs["status"] = "resolved"
		session.visitor_state_changed.emit(vs)
		return {"ok": false, "summary": "未知事件。"}

	var kind: String = String(ev.get("kind", ""))
	match kind:
		"recruit":
			return _recruit(ev, vs, actor, accept)
		"donate":
			return _donate(ev, vs, actor, accept)
		"away_help":
			return _send_helper(ev, vs, actor, accept, chosen_helper_id)
	vs["status"] = "resolved"
	session.visitor_state_changed.emit(vs)
	return {"ok": true, "summary": "事件已处理。"}


func _deliver_gift(vs: Dictionary, actor: StringName) -> Dictionary:
	vs["status"] = "resolved"
	var gp: Dictionary = vs.get("gift_payload", {})
	var donor := StringName(gp.get("helped_by", ""))
	var source := String(gp.get("source_event_id", ""))
	var items: Dictionary = gp.get("items", {})
	var gain_parts: Array[String] = []
	for ik in items.keys():
		var amt: int = int(items[ik])
		if amt > 0:
			run_state.add_item(StringName(ik), amt)
			gain_parts.append("%s +%d" % [ItemDatabase.get_item_name(StringName(ik)), amt])
	# Remove delivered entry from pending_gifts
	for i in range(run_state.pending_gifts.size()):
		var pg: Dictionary = run_state.pending_gifts[i]
		if String(pg.get("source_title", "")) == String(gp.get("source_title", "")) and int(pg.get("deliver_day", 999)) <= run_state.day:
			run_state.pending_gifts.remove_at(i)
			break
	for sid in run_state.get_alive_survivor_ids():
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st != null:
			if not source.is_empty() and (sid == actor or sid == donor):
				st.remember_visit(run_state.day, source, "returned")
			st.mood = clampf(st.mood + 6.0, 0.0, 100.0)
			session.survival_stats_changed.emit(sid)
	session.inventory_changed.emit()
	session.visitor_state_changed.emit(vs)
	var msg: String = "收下了邻居的回礼：%s（全队心情回升）。" % "、".join(gain_parts)
	session.emit_toast(session.get_front_door_position() + Vector3(0.6, 1.9, 0.0), msg, true)
	return {"ok": true, "summary": msg}


func _resolve_choice(ev: Dictionary, vs: Dictionary, actor: StringName, accepted: bool) -> void:
	vs["status"] = "resolved"
	var eid := String(ev["id"])
	if not run_state.completed_event_ids.has(eid):
		run_state.completed_event_ids.append(eid)
	# The actual helper earns the entry and the credit on returning home.
	if accepted and ev["kind"] == "away_help":
		return
	var st := run_state.get_survivor_state(actor)
	if st != null:
		st.record_visitor_choice(run_state.day, eid, accepted)
	_apply_team_mood_delta(float(ev["accept_mood_delta" if accepted else "decline_mood_delta"]))


func _recruit(ev: Dictionary, vs: Dictionary, actor: StringName, accept: bool) -> Dictionary:
	var rec_id := StringName(String(ev.get("recruit_survivor_id", "bruno")))
	if accept:
		run_state.add_survivor_to_roster(rec_id)
		_resolve_choice(ev, vs, actor, true)
		session.visitor_state_changed.emit(vs)
		session.survivor_recruited.emit(rec_id)
		var msg: String = String(ev.get("accept_result", "新成员已加入庇护所！"))
		session.emit_toast(session.get_front_door_position() + Vector3(0.8, 1.95, 0.0), msg, true)
		return {"ok": true, "summary": msg, "recruited_id": rec_id}
	else:
		_resolve_choice(ev, vs, actor, false)
		session.visitor_state_changed.emit(vs)
		var msg: String = String(ev.get("decline_result", "你婉言拒绝了对方。"))
		session.emit_toast(session.get_front_door_position() + Vector3(0.8, 1.95, 0.0), msg, false)
		return {"ok": true, "summary": msg}


func _donate(ev: Dictionary, vs: Dictionary, actor: StringName, accept: bool) -> Dictionary:
	if accept:
		var cost: Dictionary = DayEventDatabase.resolve_affordable_cost(ev, run_state)
		if cost.is_empty() or not run_state.consume_items(cost):
			return {"ok": false, "summary": "公共仓库所需物资不足，无法答应请求。"}
		for item in ev.get("reward", {}):
			run_state.add_item(item, ev.reward[item])
		if ev.has("delayed_gift"):
			var dg: Dictionary = ev["delayed_gift"]
			run_state.pending_gifts.append({
				"deliver_day": run_state.day + int(dg.get("delay_days", 1)),
				"source_event_id": String(ev["id"]),
				"helped_by": String(actor),
				"source_title": String(dg.get("source_title", "邻居谢礼")),
				"message": String(dg.get("message", "邻居送来谢礼。")),
				"items": (dg.get("items", {}) as Dictionary).duplicate(true),
			})
		_resolve_choice(ev, vs, actor, true)
		session.inventory_changed.emit()
		session.visitor_state_changed.emit(vs)
		var msg: String = String(ev.get("accept_result", "你帮助了邻居。"))
		session.emit_toast(session.get_front_door_position() + Vector3(0.8, 1.95, 0.0), msg, true)
		return {"ok": true, "summary": msg}
	else:
		_resolve_choice(ev, vs, actor, false)
		session.visitor_state_changed.emit(vs)
		var msg: String = String(ev.get("decline_result", "你拒绝了请求。"))
		session.emit_toast(session.get_front_door_position() + Vector3(0.8, 1.95, 0.0), msg, false)
		return {"ok": true, "summary": msg}


func _send_helper(ev: Dictionary, vs: Dictionary, actor: StringName, accept: bool, chosen_helper_id: StringName) -> Dictionary:
	if accept:
		var helper_id: StringName = chosen_helper_id if chosen_helper_id != &"" else actor
		var h_st: SurvivorSurvivalState = run_state.get_survivor_state(helper_id)
		if h_st == null or not h_st.is_alive:
			return {"ok": false, "summary": "选定的幸存者不可派遣。"}
		if run_state.outbreak and run_state.outbreak.bites.has(helper_id):
			return {"ok": false, "summary": "有咬伤，不能跟邻居出门。"}
		var h_node: Node = session.get_survivor(helper_id)
		if is_instance_valid(h_node) and h_node.has_method("interrupt_current_task"):
			h_node.interrupt_current_task(false)
		run_state.away_helper = {
			"survivor_id": String(helper_id),
			"return_minutes": ShelterConstants.AWAY_HELPER_RETURN_MINUTES,
			"event_title": String(ev.get("title", "邻里互助")),
			"reward": (ev.get("reward", {}) as Dictionary).duplicate(true),
			"helper_fatigue_cost": float(ev.get("helper_fatigue_cost", 24.0)),
			"helper_hunger_cost": float(ev.get("helper_hunger_cost", 14.0)),
			"helper_mood_gain": float(ev.get("helper_mood_gain", 16.0)),
			"team_mood_gain": float(ev.get("team_mood_gain", 6.0)),
		}
		_resolve_choice(ev, vs, actor, true)
		session.visitor_state_changed.emit(vs)
		session.away_helper_changed.emit(run_state.away_helper)
		if session.selected_survivor_id == helper_id:
			session.cycle_selected_survivor()
		var msg: String = "%s随邻居出门帮忙搬运物资，将于傍晚 18:30 归来。" % ShelterLayoutConfig.get_survivor_display_name(helper_id)
		session.emit_toast(session.get_front_door_position() + Vector3(0.8, 1.95, 0.0), msg, true)
		return {"ok": true, "summary": msg}
	else:
		_resolve_choice(ev, vs, actor, false)
		session.visitor_state_changed.emit(vs)
		var msg: String = String(ev.get("decline_result", "你推辞了帮忙请求。"))
		session.emit_toast(session.get_front_door_position() + Vector3(0.8, 1.95, 0.0), msg, false)
		return {"ok": true, "summary": msg}


## Completes an active daytime neighbor-help mission, returning the helper with reward loot & mood boost.
func complete_away_helper_return(silent: bool = false) -> String:
	if run_state == null or run_state.away_helper.is_empty():
		return ""
	var ah: Dictionary = run_state.away_helper.duplicate(true)
	run_state.away_helper = {}

	var hid := StringName(String(ah.get("survivor_id", "")))
	var hname: String = ShelterLayoutConfig.get_survivor_display_name(hid)
	var reward: Dictionary = ah.get("reward", {})
	var gain_parts: Array[String] = []
	for ik in reward.keys():
		var amt: int = int(reward[ik])
		if amt > 0:
			run_state.add_item(StringName(ik), amt)
			gain_parts.append("%s +%d" % [ItemDatabase.get_item_name(StringName(ik)), amt])

	var hst: SurvivorSurvivalState = run_state.get_survivor_state(hid)
	if hst != null and hst.is_alive:
		hst.fatigue = clampf(hst.fatigue + float(ah.get("helper_fatigue_cost", 24.0)), 0.0, 100.0)
		hst.hunger = clampf(hst.hunger + float(ah.get("helper_hunger_cost", 14.0)), 0.0, 100.0)
		hst.mood = clampf(hst.mood + float(ah.get("helper_mood_gain", 16.0)), 0.0, 100.0)
		hst.record_visitor_choice(run_state.day, "neighbor_haul_help", true)
		session.survival_stats_changed.emit(hid)

	var team_gain: float = float(ah.get("team_mood_gain", 6.0))
	for sid in run_state.get_alive_survivor_ids():
		if sid == hid:
			continue
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st != null:
			st.mood = clampf(st.mood + team_gain, 0.0, 100.0)
			session.survival_stats_changed.emit(sid)

	session.inventory_changed.emit()
	session.away_helper_changed.emit({})
	var line: String = "【助人归来】%s帮邻居搬运完物资平安返回，带回谢礼：%s（全队心情大好）。" % [hname, "、".join(gain_parts)]
	if not silent:
		session.emit_toast(session.get_front_door_position() + Vector3(0.8, 2.0, 0.0), line, true)
	return line


func _apply_team_mood_delta(delta: float) -> void:
	if run_state == null or absf(delta) < 0.01:
		return
	for sid in run_state.get_alive_survivor_ids():
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st != null:
			st.mood = clampf(st.mood + delta, 0.0, 100.0)
			session.survival_stats_changed.emit(sid)
