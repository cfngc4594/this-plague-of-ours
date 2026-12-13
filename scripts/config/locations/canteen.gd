@tool
extends RefCounted

const Plan := preload("res://scripts/config/locations/site_plan.gd")


static func definition() -> Dictionary:
	var p := Plan.new({
		"id": &"canteen", "name": "厂联合食堂", "map_label": "职工食堂",
		"map_pos": Vector2(0.616, 0.535), "map_icon": &"cooked_food", "roof_style": &"canteen",
		"subtitle": "大厅直通后厨 · 东侧楼梯通往粮库",
		"danger_tier": 1, "danger_label": "中危 · 保管员留守",
		"loot_bias": "面粉、小米、酸菜、肉和现成的饭菜",
		"description": "窗口还写着今天的菜价，打饭的长勺在风里敲着铁锅。楼上有人点着灯清点粮袋，关着的库房里能听见算盘声。",
	}, "ct", 8.7, 2)
	p.room(0, -2.45, "用餐大厅", &"arch", &"amber", -6.5)
	p.room(0, 3.18, "售饭口", &"arch", &"tube")
	p.room(0, 8.7, "后厨", &"door", &"amber", 6.14)
	p.room(1, -3.65, "小库房", &"arch", &"off", -5.3)
	p.room(1, 2.87, "面点间", &"locked", &"amber")
	p.room(1, 8.7, "粮库过道", &"open", &"tube")
	p.stairs(0, 7.62, 4.42)
	p.locker("tin", "搪瓷饭盒柜", 0, -7.85, {"bread": 2, "water": 3, "tin": 1})
	p.pile("tiles", "摔碎的瓷砖", 0, 2.03, {"parts": 2, "wood": 3, "fuel": 2})
	p.locker("cold", "厨房储物柜", 0, 4.14, {"raw_food": 3, "vegetables": 2, "kraut": 3}, false, "locker")
	p.locker("flour", "面案下的抽屉", 1, 1.73, {"flour": 5, "millet": 3, "tea": 2}, false, "market_crate")
	p.locker("tickets", "饭票保管箱", 1, -7.64, {"tin": 3, "dumplings": 2, "tea": 3, "book": 1}, true)
	p.alcove("recess", "粮袋后的凹墙", 1, 7.6)
	p.resident("clerk", "粮库保管员", 1, [0.35, -2.51, 3.73, 0.35], Color("355856"))
	p.fixture("canteen_table", 0, -5.16, -1.12)
	p.fixture("serving_window", 0, -0.52)
	p.fixture("canteen_table", 1, -0.89)
	p.fixture("flour_sacks", 1, -5.05)
	p.fixture("flour_sacks", 1, 4.06)
	p.signboard("馒头  ·  烙饼  ·  炖肉", 0, 0.24, Color("293d38"))
	p.signboard("凭票领粮", 1, 5.51, Color("873429"))
	p.signboard("面点间", 1, -1.1)
	return p.finish()
