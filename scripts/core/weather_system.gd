class_name WeatherSystem
extends RefCounted

## Pure-logic climate, cold-wave forecast, market fluctuation, and wartime radio broadcast module.
## Zero scene dependencies — safely shared by RunState, DayTopBar, RadioPanel, WeatherAtmosphere,
## Overnight settlement, and headless automated tests.

const MARKET_EVENTS: Dictionary = {
	"normal": {
		"id": "normal",
		"title": "城内黑市平稳",
		"summary": "今日城内物价整体稳定，各类物资按基准比率以物易物。",
		"multipliers": {},
		"raid_risk_bonus": 0.0,
	},
	"food_shortage": {
		"id": "food_shortage",
		"title": "城内粮荒 · 食物溢价",
		"summary": "封锁线收紧导致食物短缺，生肉、蔬菜、熟食与净水的交易估值上涨 45%。",
		"multipliers": {
			"raw_food": 1.45,
			"vegetables": 1.45,
			"cooked_food": 1.45,
			"water": 1.35,
		},
		"raid_risk_bonus": 0.08,
	},
	"medical_crisis": {
		"id": "medical_crisis",
		"title": "疫病蔓延 · 药品紧俏",
		"summary": "避难区流感肆虐，药片与绷带的换物估值飙升 50%，商人手中药品尤为抢手。",
		"multipliers": {
			"meds": 1.50,
			"bandage": 1.45,
		},
		"raid_risk_bonus": 0.04,
	},
	"cold_fuel_surge": {
		"id": "cold_fuel_surge",
		"title": "寒潮燃料紧缺",
		"summary": "气温骤降令全城争抢柴火，木材燃料、木头与滤网的交易估值上涨 45%。",
		"multipliers": {
			"fuel": 1.45,
			"wood": 1.35,
			"filter": 1.30,
		},
		"raid_risk_bonus": 0.06,
	},
	"military_surplus": {
		"id": "military_surplus",
		"title": "前线零件流出 · 治安吃紧",
		"summary": "废墟战区流出大量零件与工具（估值回落 20%），但城内劫掠者活动随之抬头，夜间请格外注意防卫。",
		"multipliers": {
			"parts": 0.80,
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
	# Mild wartime autumn baseline (Days 1-2 stay comfortably warm >= 12°C)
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


## Generates the 3-channel wartime radio broadcast for the active RunState day.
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
		weather_body = "气象站截获锋面急报：强寒潮预计在 %s 抵达本城，届时室外将骤降至零下！请趁气温尚可（今日室外 %+d°C），尽早建造「简易暖炉」、储备「木材燃料」并修补外墙破洞。" % [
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

	var market_title: String = "城市频道 · %s" % String(mev["title"])
	var market_body: String = "%s %s" % [String(mev["summary"]), sec_note]

	# Channel 3: Ceasefire Progress / Endless Mode
	var war_title: String
	var war_body: String
	if endless:
		war_title = "战后重建短波 · 无尽生存第 %d 天" % day
		war_body = "虽然停火协议已经签署，但城内供应链仍未完全恢复。电台将持续播报天气与黑市行情，祝你们在漫长的重建岁月里平安度日。"
	else:
		var ratio: float = float(day) / float(target)
		var days_left: int = maxi(target - day + 1, 1)
		if days_left <= 1:
			war_title = "国际频道 · 停火协议即将生效！"
			war_body = "重大快讯！各方代表已在日内瓦签字，停火令将在明天黎明正式生效！熬过今晚，这场漫长的围城之战就结束了！"
		elif days_left <= 2:
			war_title = "国际频道 · 停火草案达成（曙光在望）"
			war_body = "战区外围炮火已明显稀疏，维和车队正在边境集结。据说只需再坚持约 %d 天，停火就会全面落实。千万不要在黎明前倒下！" % days_left
		elif ratio >= 0.55:
			war_title = "国际频道 · 和谈出现实质进展"
			war_body = "国际调停团宣布停火谈判进入最终磋商阶段，城外围困虽未解除，但已能看到结束的希望。预计战局还会持续约 %d 天。" % days_left
		elif ratio >= 0.28:
			war_title = "国际频道 · 人道停火呼声高涨"
			war_body = "前线僵持不下，国际组织正施压各方开放人道走廊。街区补给依旧匮乏，请稳妥规划食物、净水与医疗储备。"
		else:
			war_title = "国际频道 · 围城战事胶着"
			war_body = "炮击声从清晨响到黄昏，城市交通与供水全部中断。短期内看不到停战迹象，活下去是眼下唯一的目标。"

	return {
		"day": day,
		"weather_title": weather_title,
		"weather_body": weather_body,
		"weather_alert": weather_alert,
		"market_title": market_title,
		"market_body": market_body,
		"war_title": war_title,
		"war_body": war_body,
	}
