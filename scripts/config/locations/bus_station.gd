@tool
extends RefCounted

const Plan := preload("res://scripts/config/locations/site_plan.gd")


static func definition() -> Dictionary:
	var p := Plan.new({
		"id": &"bus_station", "name": "北岭客运站", "map_label": "客运站",
		"map_pos": Vector2(0.795, 0.855), "map_icon": &"bus", "roof_style": &"terminal",
		"subtitle": "从站前广场进 · 向西穿过候车室到发车坪",
		"danger_tier": 0, "danger_label": "低危 · 末班停发",
		"loot_bias": "旅行口粮、绷带、电线、提灯和遗留行李",
		"description": "去市里的车全停了。有人把最后一班的行李卸在西边发车坪，候车室的长椅上只剩空纸杯。楼上的失物招领处还锁着。",
	}, "bs", 9.2, 2, true)
	p.west_yard(-18.2, "发车坪出口")
	p.room(0, -4.21, "检票口", &"arch", &"cold", -7.1)
	p.room(0, 3.07, "候车室", &"arch", &"amber")
	p.room(0, 9.2, "售票厅", &"arch", &"tube")
	p.room(1, -3.62, "站务办公室", &"arch", &"tube")
	p.room(1, 0.77, "失物招领处", &"locked", &"off", -1.9)
	p.room(1, 9.2, "司乘休息室", &"door", &"amber", 5.74)
	p.stairs(0, -5.17, -8.37)
	p.ladder(0, 7.95)
	p.locker("window", "售票窗下的小柜", 0, 4.04, {"tea": 2, "tin": 1, "water": 2, "book": 1})
	p.pile("seats", "拆散的候车椅", 0, -2.92, {"scrap": 4, "parts": 3, "cloth": 1})
	p.locker("repair", "站务工具箱", 1, -4.74, {"wire": 4, "parts": 3, "lamp": 1}, false, "locker")
	p.locker("lost", "无人认领的行李", 1, -2.35, {"cloth": 3, "quilt": 1, "tin": 2, "meds": 1}, false, "cases")
	p.locker("driver", "司机休息室立柜", 1, 2.12, {"bandage": 2, "water": 2, "bread": 2})
	p.locker("cases", "行李托运架", 0, -15.86, {"flour": 2, "tea": 3, "cloth": 3, "tin": 1}, false, "cases")
	p.pile("tyres", "调度室旧轮胎", 0, -10.31, {"parts": 3, "scrap": 4, "wire": 1})
	p.fixture("bus", 0, -14.02, -2.68, -0.035)
	p.fixture("bench", 0, -0.94)
	p.fixture("bench", 0, 1.29)
	p.fixture("clock", 0, -8.29)
	p.fixture("ticket", 0, 6.14)
	p.fixture("parts_wall", 1, -6.36)
	p.fixture("bench", 1, 5.29)
	p.signboard("北岭至市区  今日停发", 0, -0.8, Color("70312d"))
	p.signboard("售 票", 0, 6.01)
	p.signboard("失物招领", 1, -0.096)
	return p.finish()
