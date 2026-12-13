class_name DayEventDatabase
extends RefCounted

## Data-driven daytime front-door visitor catalog, deterministic daily visitor scheduler,
## Wandering Trader Franko dynamic inventory builder, and pure currency-free Barter Scale evaluator.

## Evaluates a pure barter offer (no currency!) between player & Wandering Trader Franko.
## Returns:
##   {
##     "player_value": float,
##     "trader_value": float,
##     "ratio": float,          # player_value / required_trader_value
##     "acceptable": bool,
##     "tier": String,          # "empty" | "gift_only" | "far" | "close" | "fair" | "great"
##     "verdict": String,
##     "tilt": float,           # -1.0 (heavily short) .. 0.0 (fair) .. +1.0 (very generous)
##   }
static func evaluate_barter_offer(
	player_offer: Dictionary,
	trader_offer: Dictionary,
	market_event_id: String = "normal",
	negotiation_bonus: float = 1.0
) -> Dictionary:
	var p_val: float = 0.0
	for k in player_offer.keys():
		var qty: int = int(player_offer[k])
		if qty > 0:
			var iid := StringName(k)
			var unit_v: float = ItemDatabase.get_trade_value(iid) * WeatherSystem.get_market_price_multiplier(market_event_id, iid)
			p_val += float(qty) * unit_v

	var t_raw: float = 0.0
	for k in trader_offer.keys():
		var qty: int = int(trader_offer[k])
		if qty > 0:
			var iid := StringName(k)
			var unit_v: float = ItemDatabase.get_trade_value(iid) * WeatherSystem.get_market_price_multiplier(market_event_id, iid)
			t_raw += float(qty) * unit_v

	# Trader Franko expects a modest 14% bartering margin (offset by Katia's negotiation_bonus!)
	var t_required: float = t_raw * 1.14
	var p_effective: float = p_val * maxf(negotiation_bonus, 0.5)

	if p_val <= 0.01 and t_raw <= 0.01:
		return {
			"player_value": 0.0,
			"trader_value": 0.0,
			"ratio": 0.0,
			"acceptable": false,
			"tier": "empty",
			"verdict": "请从双方的物资中挑选交易品",
			"tilt": 0.0,
		}

	if t_raw <= 0.01 and p_val > 0.01:
		return {
			"player_value": snappedf(p_effective, 0.1),
			"trader_value": 0.0,
			"ratio": 0.0,
			"acceptable": false,
			"tier": "gift_only",
			"verdict": "还未挑选商人的货物，不能白白送出物资",
			"tilt": 0.85,
		}

	if p_val <= 0.01 and t_raw > 0.01:
		return {
			"player_value": 0.0,
			"trader_value": snappedf(t_required, 0.1),
			"ratio": 0.0,
			"acceptable": false,
			"tier": "far",
			"verdict": "差得太远——老邱拒绝空手拿货",
			"tilt": -1.0,
		}

	var ratio: float = p_effective / maxf(t_required, 0.01)
	var tilt: float = clampf((ratio - 1.0) * 1.8, -1.0, 1.0)

	if ratio < 0.75:
		return {
			"player_value": snappedf(p_effective, 0.1),
			"trader_value": snappedf(t_required, 0.1),
			"ratio": snappedf(ratio, 0.01),
			"acceptable": false,
			"tier": "far",
			"verdict": "差得太远——老邱皱眉摇了摇头",
			"tilt": tilt,
		}
	if ratio < 0.98:
		return {
			"player_value": snappedf(p_effective, 0.1),
			"trader_value": snappedf(t_required, 0.1),
			"ratio": snappedf(ratio, 0.01),
			"acceptable": false,
			"tier": "close",
			"verdict": "接近成交——再添一点物资老邱就会点头",
			"tilt": tilt,
		}
	if ratio < 1.18:
		return {
			"player_value": snappedf(p_effective, 0.1),
			"trader_value": snappedf(t_required, 0.1),
			"ratio": snappedf(ratio, 0.01),
			"acceptable": true,
			"tier": "fair",
			"verdict": "公平交易——老邱点头同意换物",
			"tilt": tilt,
		}
	return {
		"player_value": snappedf(p_effective, 0.1),
		"trader_value": snappedf(t_required, 0.1),
		"ratio": snappedf(ratio, 0.01),
		"acceptable": true,
		"tier": "great",
		"verdict": "对方很满意——老邱爽快答应成交",
		"tilt": tilt,
	}


## Qiu takes a different supply route each visit.
static func generate_trader_stock(day: int, market_event_id: String) -> Dictionary:
	var stock: Dictionary = {
		"wood": 8 + (day % 4),
		"parts": 8 + ((day * 2) % 5),
		"fuel": 5 + (day % 3),
		"filter": 2 + (day % 2),
		"water": 6 + (day % 3),
		"raw_food": 3 + (day % 2),
		"vegetables": 3 + ((day + 1) % 2),
		"cooked_food": 1 + (1 if day >= 5 else 0),
		"bandage": 2,
		"meds": 2,
		"lockpick": 2,
		"cloth": 4,
		"scrap": 4,
		"wire": 2,
		"seed": 2,
		"book": 2,
	}
	if day % 2 == 0:
		stock.merge({"flour": 4, "tea": 2, "kraut": 2})
	else:
		stock.merge({"millet": 4, "tin": 2, "bread": 2})
	match market_event_id:
		"food_shortage":
			stock["raw_food"] = 1
			stock["vegetables"] = 2
			stock["cooked_food"] = 1
			stock["parts"] = int(stock["parts"]) + 4
		"medical_crisis":
			stock["meds"] = 1
			stock["bandage"] = 2
			stock["water"] = int(stock["water"]) + 3
		"cold_fuel_surge":
			stock["fuel"] = 7
			stock["wood"] = 10
			stock["filter"] = 3
		"military_surplus":
			stock["parts"] = 14
			stock["lockpick"] = 3
			stock["crowbar"] = 1
			stock["knife"] = 1
	return stock


## All structured front-door non-trader events (Recruit 3rd survivor + 4 Neighbor Moral/Help dilemmas + Delayed Gift).
const EVENTS: Dictionary = {
	"recruit_bruno": {
		"id": "recruit_bruno",
		"kind": "recruit",
		"visitor_name": "食堂的马师傅",
		"visitor_coat": Color(0.27, 0.30, 0.25),
		"visitor_accent": Color(0.76, 0.68, 0.42),
		"title": "前门敲门 · 一把长柄勺",
		"body": "来人把眼镜上的白气擦了又擦。军大衣口袋里支出一把磕了口的长柄勺。\n\n「我姓马，在厂食堂掌勺。北桥一断，家回不去了。你们这儿能匀块地方让我打个地铺吗？做饭、搬东西、值夜，我都成。」",
		"recruit_survivor_id": "bruno",
		"accept_label": "同意收留（马师傅加入队伍）",
		"decline_label": "婉言拒绝（维持现有队伍）",
		"accept_mood_delta": 8.0,
		"decline_mood_delta": -5.0,
		"accept_result": "你们打开门迎进了马师傅！队伍扩充至 3 人（可按 3 键或右下角卡片切换操控，并发安排更多任务）。",
		"decline_result": "你们为难地摇了摇头。马师傅叹了口气，紧了紧大衣衣领，消失在寒风笼罩的街角。",
	},
	"neighbor_mother_meds": {
		"id": "neighbor_mother_meds",
		"kind": "donate",
		"visitor_name": "邻街的母亲",
		"visitor_coat": Color(0.36, 0.31, 0.30),
		"visitor_accent": Color(0.72, 0.50, 0.38),
		"title": "邻居求助 · 高烧的孩子急需药片",
		"body": "一位神色焦急的母亲裹着破旧披肩敲响前门，声音微微发抖：\n\n「求求你们帮帮忙……我女儿昨晚开始高烧不退，家里连退烧药都没了。如果你们手头有多余的【药片】，能不能借我 1 份？等我丈夫从南城找来吃的，一定加倍还给你们！」",
		"cost": {"meds": 1},
		"accept_label": "给出 药片 x1 救助孩子",
		"decline_label": "抱歉，我们自己也缺药",
		"accept_mood_delta": 14.0,
		"decline_mood_delta": -10.0,
		"delayed_gift": {
			"delay_days": 2,
			"source_title": "邻街母亲的谢礼",
			"message": "前几天借药的邻居母亲带着热乎的炖菜与蔬菜敲门致谢：「多亏了你们的药片，孩子的烧已经退了！这点吃的请一定收下！」",
			"items": {"cooked_food": 2, "vegetables": 2, "water": 2},
		},
		"accept_result": "你把 1 份药片递到母亲手中，她含泪连声道谢。做了件问心无愧的事，庇护所全员心情明显好转。",
		"decline_result": "你们关上了门，保住了紧缺的药片。门外传来的抽泣声让屋里陷入了沉重的沉默。",
	},
	"neighbor_elder_food": {
		"id": "neighbor_elder_food",
		"kind": "donate",
		"visitor_name": "巷口独居老人",
		"visitor_coat": Color(0.30, 0.29, 0.28),
		"visitor_accent": Color(0.62, 0.60, 0.56),
		"title": "邻居求助 · 断粮的老人上门讨食",
		"body": "一位佝偻着背的老人扶着门框轻敲木门，嘴唇干裂发白：\n\n「孩子们，打扰了……我老伴走后一个人守着地下室，已经两天没吃上东西了。能不能分我一点食物（优先熟食 / 蔬菜 / 生肉 1 份）？我屋里还存着些以前修水暖留下的零件和木料，过两天身体缓过来就给你们送来。」",
		"cost_any_of": [
			{"cooked_food": 1},
			{"vegetables": 1},
			{"raw_food": 1},
		],
		"accept_label": "分给老人 1 份食物",
		"decline_label": "狠心拒绝（留给自己吃）",
		"accept_mood_delta": 12.0,
		"decline_mood_delta": -9.0,
		"delayed_gift": {
			"delay_days": 1,
			"source_title": "独居老人的回礼",
			"message": "巷口老人提着一袋工具与木料敲门：「谢谢你们那天救了老头子一命！这些零件、木头和一枚撬锁器我用不上，全送给你们加固屋子！」",
			"items": {"parts": 4, "wood": 4, "lockpick": 1},
		},
		"accept_result": "老人颤抖着双手接过食物，深深鞠了一躬。雪中送炭让众人心中燃起一丝暖意。",
		"decline_result": "你硬着心肠拒绝了老人。看着他蹒跚离去的背影，大家都有些不是滋味。",
	},
	"neighbor_haul_help": {
		"id": "neighbor_haul_help",
		"kind": "away_help",
		"visitor_name": "机修班的老梁",
		"visitor_coat": Color(0.28, 0.30, 0.34),
		"visitor_accent": Color(0.84, 0.56, 0.26),
		"title": "邻里互助 · 白天外出帮忙搬运地窖物资",
		"body": "老梁拍了拍工作服上的雪，额头还带着灰尘：\n\n「昨夜雪把我家地窖口的棚子压塌了，一个人根本搬不动那些横梁！如果你们能派 1 个人白天跟我去搭把手（直到傍晚 18:30 归来），清理出来的木料、零件和藏着的蔬菜净水我分一半给你们！」",
		"reward": {"wood": 5, "parts": 4, "vegetables": 2, "water": 2},
		"helper_fatigue_cost": 24.0,
		"helper_hunger_cost": 14.0,
		"helper_mood_gain": 16.0,
		"team_mood_gain": 6.0,
		"accept_label": "派选定幸存者外出帮忙（傍晚归来）",
		"decline_label": "人手紧张，委婉推辞",
		"decline_mood_delta": -4.0,
		"accept_result": "已派人跟随邻居前往清理地窖，预计今天傍晚 18:30 带着谢礼物资平安归来。",
		"decline_result": "你向老梁解释庇护所同样人手紧张。对方理解地点了点头，自行离去。",
	},
	"neighbor_wood_fuel": {
		"id": "neighbor_wood_fuel",
		"kind": "donate",
		"visitor_name": "隔壁的年轻父亲",
		"visitor_coat": Color(0.25, 0.28, 0.33),
		"visitor_accent": Color(0.54, 0.68, 0.80),
		"title": "邻居求助 · 寒潮将至急借取暖木柴",
		"body": "隔壁抱着柴火袋的年轻父亲焦急地敲门：\n\n「天气冷得吓人，我家炉子快断柴了，孩子冻得直发抖……能借我们 2 份【木材燃料】（或 3 根【木头】）应急吗？我手头有几枚备用的滤网和一点医疗物资，明天一定送过来答谢！」",
		"cost_any_of": [
			{"fuel": 2},
			{"wood": 3},
		],
		"accept_label": "支援 2 份燃料（或 3 根木头）",
		"decline_label": "抱歉，我们也得留着取暖",
		"accept_mood_delta": 12.0,
		"decline_mood_delta": -7.0,
		"delayed_gift": {
			"delay_days": 1,
			"source_title": "年轻父亲的答谢礼",
			"message": "隔壁的年轻父亲准时敲门送来回礼：「昨晚多亏了你们的柴火！这几枚滤网、绷带和药片请收下，祝我们都能挺过寒冬！」",
			"items": {"filter": 2, "bandage": 1, "meds": 1},
		},
		"accept_result": "你分出柴火递给年轻父亲，他激动地握着你的手连声道谢。全队心情随之提振。",
		"decline_result": "为了确保庇护所暖炉不断火，你们只能无奈回绝。寒风呼啸，屋里气氛略显压抑。",
	},
}


static func get_event(event_id: String) -> Dictionary:
	return EVENTS.get(event_id, CountyCallers.EVENTS.get(event_id, {}))


## Checks which concrete cost dictionary the player can satisfy for a donate event.
## Returns empty Dictionary if unaffordable.
static func resolve_affordable_cost(ev: Dictionary, run_state: RunState) -> Dictionary:
	if run_state == null:
		return {}
	if ev.has("cost"):
		var c: Dictionary = ev["cost"]
		return c if run_state.has_items(c) else {}
	if ev.has("cost_any_of"):
		for opt in ev["cost_any_of"]:
			if run_state.has_items(opt as Dictionary):
				return (opt as Dictionary)
	return {}


## Deterministically chooses today's scheduled front-door visitor for `run_state`.
## Guarantees rich pacing across BOTH 6-day Quick Mode and 12-day Standard Mode:
## - Pending delayed thank-you gifts arriving on/before today always fire promptly!
## - Day 2, 5, 8, 11... -> Wandering Trader Franko (regular barter visits)
## - Day 3 -> Stray Survivor Bruno asks to join (one-time recruit event)
## - Day 4, 6, 7, 9, 10, 12... -> Rotating Neighbor Moral & Away-Help dilemmas
static func build_daily_visitor_state(run_state: RunState) -> Dictionary:
	var day: int = run_state.day
	if day <= 1:
		return {
			"day": day,
			"event_id": "",
			"status": "none",
			"arrive_minutes": ShelterConstants.VISITOR_ARRIVE_MINUTES,
			"leave_minutes": ShelterConstants.VISITOR_LEAVE_MINUTES,
			"answered_by": "",
			"trader_stock": {},
			"gift_payload": {},
		}

	# 1. Matured delayed thank-you gift from a previously helped neighbor takes priority!
	for i in range(run_state.pending_gifts.size()):
		var g: Dictionary = run_state.pending_gifts[i]
		if int(g.get("deliver_day", 999)) <= day:
			return {
				"day": day,
				"event_id": "delayed_gift",
				"status": "scheduled",
				"arrive_minutes": 480.0, # 08:00 am morning knock!
				"leave_minutes": ShelterConstants.VISITOR_LEAVE_MINUTES,
				"answered_by": "",
				"trader_stock": {},
				"gift_payload": g.duplicate(true),
			}

	# 2. Regular Wandering Trader Franko schedule (Day 2, 5, 8, 11, 14...)
	if day % 3 == 2:
		return {
			"day": day,
			"event_id": "trader_franko",
			"status": "scheduled",
			"arrive_minutes": ShelterConstants.VISITOR_ARRIVE_MINUTES,
			"leave_minutes": ShelterConstants.VISITOR_LEAVE_MINUTES,
			"answered_by": "",
			"trader_stock": generate_trader_stock(day, run_state.market_event_id),
			"gift_payload": {},
		}

	# 3. Day 3 (or next non-trader day if missed): Stray Survivor Bruno asks to join!
	if day >= 3 and not run_state.completed_event_ids.has("recruit_bruno") and not run_state.survivors.has("bruno"):
		return {
			"day": day,
			"event_id": "recruit_bruno",
			"status": "scheduled",
			"arrive_minutes": ShelterConstants.VISITOR_ARRIVE_MINUTES,
			"leave_minutes": ShelterConstants.VISITOR_LEAVE_MINUTES,
			"answered_by": "",
			"trader_stock": {},
			"gift_payload": {},
		}

	# 4. Rotating Neighbor Moral Dilemmas & Away-Help Missions
	var neighbor_pool: Array[String] = [
		"neighbor_mother_meds",
		"neighbor_haul_help",
		"neighbor_elder_food",
		"neighbor_wood_fuel",
	]
	# Prefer an event not yet completed
	var chosen_id: String = ""
	for eid in neighbor_pool:
		if not run_state.completed_event_ids.has(eid):
			chosen_id = eid
			break
	if chosen_id.is_empty():
		chosen_id = neighbor_pool[day % neighbor_pool.size()]

	return {
		"day": day,
		"event_id": chosen_id,
		"status": "scheduled",
		"arrive_minutes": ShelterConstants.VISITOR_ARRIVE_MINUTES,
		"leave_minutes": ShelterConstants.VISITOR_LEAVE_MINUTES,
		"answered_by": "",
		"trader_stock": {},
		"gift_payload": {},
	}
