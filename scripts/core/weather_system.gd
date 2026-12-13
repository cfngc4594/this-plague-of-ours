class_name WeatherSystem
extends RefCounted

## Pure-logic climate, cold-wave forecast, market fluctuation, and county radio broadcast module.
## Zero scene dependencies — safely shared by RunState, DayTopBar, RadioPanel, WeatherAtmosphere,
## Overnight settlement, and headless automated tests.

const MARKET_EVENTS: Dictionary = {
	"normal": {
		"id": "normal",
		"title": "铁道口集市开张",
		"summary": "今日城内物价整体稳定，各类物资按基准比率以物易物。",
		"multipliers": {},
		"raid_risk_bonus": 0.0,
	},
	"food_shortage": {
		"id": "food_shortage",
		"title": "城内粮荒 · 食物溢价",
		"summary": "运菜车过不了桥，粮食、肉菜和熟食涨了四成半，净水涨了三成半。",
		"multipliers": {
			"raw_food": 1.45,
			"vegetables": 1.45,
			"cooked_food": 1.45,
			"flour": 1.45, "millet": 1.45, "kraut": 1.45, "tin": 1.45,
			"bread": 1.45, "porridge": 1.45, "noodles": 1.45,
			"dumplings": 1.45, "stew": 1.45,
			"water": 1.35,
		},
		"raid_risk_bonus": 0.08,
	},
	"medical_crisis": {
		"id": "medical_crisis",
		"title": "疫病蔓延 · 药品紧俏",
		"summary": "厂医院排起了长队。药片涨了五成，绷带涨了四成半。",
		"multipliers": {
			"meds": 1.50,
			"bandage": 1.45,
		},
		"raid_risk_bonus": 0.04,
	},
	"cold_fuel_surge": {
		"id": "cold_fuel_surge",
		"title": "寒潮燃料紧缺",
		"summary": "木材燃料涨四成半，木头、厚棉被和门帘涨三成半，滤网涨三成。",
		"multipliers": {
			"fuel": 1.45,
			"wood": 1.35,
			"filter": 1.30,
			"curtain": 1.35, "quilt": 1.35, "cloth": 1.15,
		},
		"raid_risk_bonus": 0.06,
	},
	"military_surplus": {
		"id": "military_surplus",
		"title": "机修厂清库 · 治安吃紧",
		"summary": "旧车间清出一批零件，便宜了两成。最近厂区常丢东西，夜里记得留人。",
		"multipliers": {
			"parts": 0.80,
			"scrap": 0.80, "wire": 0.85,
			"lockpick": 0.82,
			"crowbar": 0.85,
		},
		"raid_risk_bonus": 0.14,
	},
}


## Configures the primary cold-wave window cleanly for either 6-day quick or 12-day standard runs.
static func get_default_cold_wave_window(ceasefire_days: int) -> Vector2i:
	if ceasefire_days <= 6:
		return Vector2i(3, 5)
	return Vector2i(5, 9)


## Returns true if `day` falls inside a cold-wave freezing window (supports endless mode cycles).
static func is_cold_wave_day(day: int, start_day: int, end_day: int, endless_mode: bool = false) -> bool:
	if day >= start_day and day <= end_day:
		return true
	if endless_mode and day > end_day + 3:
		var cycle_offset: int = (day - (end_day + 4)) % 7
		return cycle_offset <= 2
	return false


## Computes deterministic outdoor ambient temperature (°C) for the given day.
static func get_outside_temp_c(day: int, start_day: int, end_day: int, endless_mode: bool = false) -> float:
	if is_cold_wave_day(day, start_day, end_day, endless_mode):
		var span: int = maxi(end_day - start_day, 1)
		var pos_in_wave: float = clampf(float(day - start_day) / float(span), 0.0, 1.0)
		# Peaks coldest right in the middle of the cold wave (-4°C -> -9°C -> -5°C)
		var peak_depth: float = sin(pos_in_wave * PI)
		return snappedf(-4.0 - peak_depth * 5.0, 0.5)

	# One day immediately before cold wave starts: crisp chilly warning front
	if day == start_day - 1:
		return 6.0
	# One day immediately after cold wave ends: slow thaw
	if day == end_day + 1:
		return 7.5
	# Mild county autumn baseline (Days 1-2 stay comfortably warm >= 12°C)
	if day <= 2:
		return 14.0
	return 11.0 + float((day * 3) % 4)


## Computes real-time indoor shelter temperature (°C) combining outdoor weather,
## shelter insulation, wall-breach draft leaks, and active Simple Heater warmth.
static func compute_indoor_temp_c(
	outside_c: float,
	unpatched_breaches: int,
	lit_heaters_fuel: Array[float]
) -> float:
	# Intact walls hold +5°C above outdoor air; each unpatched breach leaks -1.5°C
	var shelter_bonus: float = 5.0 - float(maxi(unpatched_breaches, 0)) * 1.5
	# Mild cold floor: outdoor cold penetrates strongly once below freezing
	var base_indoor: float = outside_c + shelter_bonus
	if outside_c < 0.0:
		# Even inside an unheated house in a blizzard, indoor air stabilizes around +3°C..+7°C
		base_indoor = clampf(8.5 + outside_c * 0.55 - float(maxi(unpatched_breaches, 0)) * 1.2, 2.0, 9.0)

	var heater_boost: float = 0.0
	for f in lit_heaters_fuel:
		if f > 0.05:
			heater_boost += 12.0 if f >= 2.0 else 9.0

	return snappedf(clampf(base_indoor + heater_boost, 1.0, 24.0), 0.5)


## Picks a deterministic daily market fluctuation event so radio forecasts match Franko's prices!
static func pick_market_event_for_day(day: int, is_cold_wave: bool, approaching_cold: bool) -> String:
	if day <= 1:
		return "normal"
	if is_cold_wave:
		return "cold_fuel_surge" if (day % 2 == 1) else "medical_crisis"
	if approaching_cold:
		return "cold_fuel_surge"
	match day % 4:
		2:
			return "food_shortage"
		3:
			return "military_surplus"
		0:
			return "medical_crisis"
		_:
			return "normal"


static func get_market_event(event_id: String) -> Dictionary:
	return MARKET_EVENTS.get(event_id, MARKET_EVENTS["normal"])


static func get_market_price_multiplier(event_id: String, item_id: StringName) -> float:
	var ev: Dictionary = get_market_event(event_id)
	var mults: Dictionary = ev.get("multipliers", {})
	return float(mults.get(String(item_id), 1.0))


## An unanswered address rotates daily. Listening must never initialise loot,
## reveal a room, promise a second caller for today or replay a resolved event.
static func _neighborhood(run: RunState) -> Dictionary:
	var waiting := CountyCallers.next_caller(run)
	var current := String(run.visitor_state.get("event_id", ""))
	if not waiting.is_empty() and (not CountyCallers.EVENTS.has(current) or current == waiting):
		var event: Dictionary = CountyCallers.EVENTS[waiting]
		var here: bool = current == waiting and run.visitor_state.get("status", "") in ["waiting", "answered"]
		var when := "就在门外" if here else "打算下午两点半后上门，有客就等一等"
		return {"title": event.visitor_name + "捎话",
			"body": "机修厂三号楼请留意，%s%s。要是愿意搭把手，先备好%s。" % [
				event.visitor_name, when, CountyStories.quantities(event.cost)]}
	var sites := CountyStories.LETTERS.keys()
	for i in sites.size():
		var site := StringName(sites[(run.day - 1 + i) % sites.size()])
		if CountyErrands.result(run, site) != "":
			continue
		var letter := CountyStories.get_letter(site)
		var tip := CountyStories.supplies(site, "")
		var name := String(ScavengeLocationDatabase.get_location(site).name)
		var body := "去%s的街坊，记得到%s看看橙色信封。" % [name, letter.where]
		if not tip.is_empty():
			body += "捎上%s或许用得着。" % CountyStories.quantities(tip)
		else:
			body += "没拿定主意也能下次再去。"
		return {"title": letter.title, "body": body}
	return {"title": "九处留言都有了回音", "body": "今天没收到新条子。谁要找先前的消息，翻翻夜行图，上面记着每一站办过的事。"}


## Weather, street messages, market prices and the bridge crew.
static func generate_radio_broadcast(run_state: RunState) -> Dictionary:
	var day: int = run_state.day
	var start_d: int = run_state.cold_wave_start_day
	var end_d: int = run_state.cold_wave_end_day
	var endless: bool = run_state.endless_mode
	var target: int = maxi(run_state.ceasefire_target_day, 1)

	var out_today: float = run_state.get_outside_temperature()
	var out_tomorrow: float = get_outside_temp_c(day + 1, start_d, end_d, endless)
	var in_today: float = run_state.get_indoor_temperature()
	var cold_today: bool = run_state.is_cold_wave_day()
	var cold_tomorrow: bool = is_cold_wave_day(day + 1, start_d, end_d, endless)

	# Channel 1: Weather & Cold Wave Early Warning
	var weather_title: String
	var weather_body: String
	var weather_alert: bool = false
	if cold_today:
		weather_alert = true
		var rem: int = maxi(end_d - day, 0)
		weather_title = "气象频道 · 寒潮肆虐（室外 %+d°C）" % int(round(out_today))
		if cold_tomorrow:
			weather_body = "强冷空气正笼罩全城，当前庇护所室内约 %+d°C，明日仍将维持严寒（室外预计 %+d°C，距回暖约 %d 天）。若室内低于 10°C 极易受寒生病，请务必保持暖炉燃烧并封堵外墙破洞！" % [
				int(round(in_today)), int(round(out_tomorrow)), maxi(rem, 1)
			]
		else:
			weather_body = "本轮寒潮已接近尾声，今日室外约 %+d°C，明日气温将回升至 %+d°C 左右。再熬过今晚的低温即可迎来喘息。" % [
				int(round(out_today)), int(round(out_tomorrow))
			]
	elif cold_tomorrow or (not endless and day == start_d - 2):
		weather_alert = true
		weather_title = "气象频道 · 寒潮红色预警！"
		weather_body = "强寒潮预计%s到北岭。今天室外 %+d°C，趁早修补墙洞，备好简易暖炉和燃料。" % [
			"明天" if cold_tomorrow else "2 天后",
			int(round(out_today)),
		]
	else:
		weather_title = "气象频道 · 天气平缓（室外 %+d°C）" % int(round(out_today))
		weather_body = "今日阴云密布但气温尚稳，庇护所室内约 %+d°C，明日室外预计 %+d°C。趁着天气温和，适合清理废墟、蓄水并准备越冬物资。" % [
			int(round(in_today)), int(round(out_tomorrow))
		]

	# Channel 2: City Crime & Market Fluctuation
	var mev: Dictionary = get_market_event(run_state.market_event_id)
	var unpatched: int = run_state.get_unpatched_breach_count()
	var raid_bonus: float = float(mev.get("raid_risk_bonus", 0.0))
	var sec_note: String = ""
	if unpatched > 0:
		sec_note = "庇护所外墙仍有 %d 处未封堵的破洞，%s建议尽快钉板加固并在夜间安排守夜。" % [
			unpatched,
			"且近期城内劫掠活动频发，" if raid_bonus >= 0.08 else ""
		]
	else:
		sec_note = "庇护所外墙破洞已全部封堵，防卫条件明显改善，但夜间仍有零星盗贼出没。"

	if run_state.outbreak:
		sec_note = OutbreakSites.street_report(day)
		if run_state.entrance().remaining == 0:
			sec_note += " 守夜的人记得叫醒同伴。"
	var market_title: String = "集市快报 · %s" % String(mev["title"])
	var market_body: String = "%s %s" % [String(mev["summary"]), sec_note]

	# Channel 3: Bridge repairs / Endless Mode
	var war_title: String
	var war_body: String
	if endless:
		war_title = "北岭交通台 · 通车后的第 %d 天" % maxi(day - target, 1)
		war_body = "便桥只通小车，煤车还得绕路。三号楼的街坊说，铁道口又有人摆摊了。"
	else:
		var ratio: float = float(day) / float(target)
		var days_left: int = maxi(target - day + 1, 1)
		if days_left <= 1:
			war_title = "北岭交通台 · 明早发车"
			war_body = "北桥便道已通过验收。明早六点，接驳车停在机修厂正门。司机说，车上有暖风。"
		elif days_left <= 2:
			war_title = "北岭交通台 · 桥面合龙"
			war_body = "最后一段桥面已经吊装完毕。接下来要试车，预计再过两夜就能接人。"
		elif ratio >= 0.55:
			war_title = "北岭交通台 · 南北两岸同时施工"
			war_body = "两岸工人已经能隔着河面喊话了。抢修队说，再等 %d 夜，第一辆车就能过来。" % days_left
		elif ratio >= 0.28:
			war_title = "北岭交通台 · 起重机到了"
			war_body = "机修厂的老吊车开到了北岸。架桥用的钢梁还在路上，沿河便道暂时封闭。"
		else:
			war_title = "北岭交通台 · 北桥中断"
			war_body = "河冰撞塌了北桥。老厂区供水吃紧，手机时通时断。抢修队正在南岸搭便桥。"

	if run_state.outbreak:
		if endless:
			war_body = "便桥限时放行。接驳车上一次经过老厂区，还看见感染者在路两边的楼里徘徊。"
		elif day == target:
			war_body = "桥面已清空。明早六点，接驳车停靠机修厂正门。司机不会鸣笛，请在窗口留意车灯。"
		else:
			war_body += " 感染者还会循声搜楼，请留意楼道里的脚步。"

	if CountyErrands.district_heat(run_state) > 0:
		weather_body += " 三号楼已接回暖气，室温最多提高 2°C。"
	var local := _neighborhood(run_state)
	return {
		"day": day,
		"community_title": "街坊热线 · " + String(local.title),
		"community_body": local.body,
		"weather_title": weather_title,
		"weather_body": weather_body,
		"weather_alert": weather_alert,
		"market_title": market_title,
		"market_body": market_body,
		"war_title": war_title,
		"war_body": war_body,
	}
