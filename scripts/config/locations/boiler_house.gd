@tool
extends RefCounted

const Plan := preload("res://scripts/config/locations/site_plan.gd")


static func definition() -> Dictionary:
	var p := Plan.new({
		"id": &"boiler_house", "name": "红星锅炉房", "map_label": "锅炉房",
		"map_pos": Vector2(0.832, 0.266), "map_icon": &"heater", "roof_style": &"industrial",
		"subtitle": "从东门进厂 · 楼上检修廊能绕过铁门",
		"danger_tier": 0, "danger_label": "低危 · 已停炉",
		"loot_bias": "燃料、废铁、电线和大批零件",
		"description": "供热管一直通到家属院。值班室里还挂着交接班的蓝大褂。有人把一楼的铁门锁了，墙上却留着一块指向竖梯的牌子。",
	}, "bh", 10.2, 2, true)
	p.room(0, -4.4, "煤场", &"arch", &"cold", -6.6)
	p.room(0, 2.5, "锅炉间", &"arch", &"red")
	p.room(0, 10.2, "值班室", &"locked", &"tube", 6.9)
	p.room(1, -3.9, "西检修台", &"arch", &"amber")
	p.room(1, 3.0, "仪表间", &"door", &"cold", 0.8)
	p.room(1, 10.2, "东检修廊", &"arch", &"tube", 7.2)
	p.stairs(0, -8.84, -5.64)
	p.ladder(0, 8.84)
	p.locker("coats", "交班更衣柜", 0, 4.06, {"cloth": 2, "tea": 1, "wire": 2, "fuel": 3}, false, "locker")
	p.pile("coal", "推车旁的煤堆", 0, -5.12, {"fuel": 8, "scrap": 3, "wood": 2})
	p.locker("spares", "炉前备件柜", 0, 1.29, {"parts": 5, "wire": 3, "scrap": 4}, false, "locker")
	p.locker("meters", "旧仪表箱", 1, -2.56, {"parts": 6, "wire": 4, "filter": 2}, true, "locker")
	p.pile("ducts", "废风管", 1, 5.13, {"scrap": 5, "parts": 3, "wire": 1})
	p.locker("crew", "夜班饭盒架", 1, -9.34, {"bread": 2, "tin": 1, "water": 3, "bandage": 1})
	p.fixture("boiler", 0, -2.8)
	p.fixture("boiler", 0, -0.86)
	p.fixture("clock", 0, 5.99)
	p.fixture("parts_wall", 1, -0.97)
	p.fixture("parts_wall", 1, -5.36)
	p.fixture("heat_main", 0, 14.55, -3.4)
	p.signboard("交 接 班", 0, 5.03)
	p.signboard("检修廊 ↑", 0, 8.99)
	p.signboard("一号炉", 1, -6.8, Color("853c25"))
	p.signboard("检修班", 1, 4.6)
	return p.finish()
