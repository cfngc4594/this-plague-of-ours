@tool
extends RefCounted

const Plan := preload("res://scripts/config/locations/site_plan.gd")


static func definition() -> Dictionary:
	var p := Plan.new({
		"id": &"workers_hall", "name": "工人文化宫", "map_label": "文化宫",
		"map_pos": Vector2(0.178, 0.855), "map_icon": &"book", "roof_style": &"cinema",
		"subtitle": "两段楼梯 · 绕过放映厅到三楼阅览室",
		"danger_tier": 0, "danger_label": "低危 · 散场以后",
		"loot_bias": "旧书刊、电线、布料、热水和茶叶",
		"description": "售票口贴着褪色的电影海报。通往阅览室的楼梯在放映厅另一头，三楼后台还收着演出用的旧幕布。",
	}, "wh", 8.8, 3)
	p.room(0, -3.09, "售票口", &"arch", &"tube")
	p.room(0, 2.74, "门厅", &"arch", &"red")
	p.room(0, 8.8, "东楼道", &"door", &"cold", 6.19)
	p.room(1, -1.24, "西侧通道", &"arch", &"amber", -6.48)
	p.room(1, 5.83, "放映厅", &"arch", &"red")
	p.room(1, 8.8, "放映室", &"locked", &"off")
	p.room(2, -1.24, "阅览室", &"arch", &"tube")
	p.room(2, 3.92, "排练室", &"arch", &"cold", 2.66)
	p.room(2, 8.8, "后台", &"door", &"amber")
	p.stairs(0, 5.41, 2.21)
	p.stairs(1, -2.16, -5.36)
	p.locker("tickets", "售票员的抽屉", 0, -4.16, {"water": 2, "tea": 2, "book": 1})
	p.pile("foyer", "旧木座椅", 0, 1.72, {"wood": 4, "parts": 2, "cloth": 2})
	p.locker("projection", "放映机备件箱", 1, 7.82, {"wire": 5, "parts": 4, "lamp": 1}, false, "locker")
	p.pile("stage", "拆下的舞台地板", 1, -7.92, {"wood": 4, "fuel": 3, "scrap": 3})
	p.locker("books", "流动图书箱", 2, -7.88, {"book": 5, "tea": 4, "bread": 1}, false, "market_crate")
	p.locker("costumes", "戏服柜", 2, 6.54, {"cloth": 5, "curtain": 1, "bandage": 2})
	p.fixture("ticket", 0, -6.43)
	p.fixture("bench", 0, -0.98)
	p.fixture("clock", 0, 7.74)
	p.fixture("screen", 1, 0.82, -1.53)
	p.fixture("cinema_seats", 1, 3.94, -1.35)
	p.fixture("cinema_seats", 1, -4.5, -1.35)
	p.fixture("projector", 1, 6.68)
	p.fixture("reading", 2, -3.24)
	p.fixture("bench", 2, 0.64)
	p.fixture("rolls", 2, 5.1)
	p.signboard("工人文化宫  欢迎您", 0, -0.47, Color("792d29"))
	p.signboard("内部放映", 1, 4.05, Color("792d29"))
	p.signboard("报刊阅览室", 2, -5.77)
	p.signboard("演出服装", 2, 7.35)
	return p.finish()
