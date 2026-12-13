@tool
extends RefCounted

const Plan := preload("res://scripts/config/locations/site_plan.gd")


static func definition() -> Dictionary:
	var p := Plan.new({
		"id": &"textile_depot", "name": "纺织厂劳保库", "map_label": "劳保库",
		"map_pos": Vector2(0.245, 0.272), "map_icon": &"cloth", "roof_style": &"depot",
		"sign_color": Color("31516b"), "subtitle": "三层仓库 · 两道竖梯在楼的两头",
		"danger_tier": 2, "danger_label": "高危 · 楼上有人巡查",
		"loot_bias": "旧棉布、棉被、电线和帆布挎包",
		"description": "厂子停了好几年，门卫室还贴着领棉衣的名单。西头爬到二楼，再穿过布卷架才到三楼的梯子。上头有人来回走动，听见脚步就会追过来。",
	}, "td", 9.6, 3)
	p.room(0, -2.58, "领料处", &"arch", &"tube")
	p.room(0, 3.1, "装卸间", &"arch", &"amber", 0.3)
	p.room(0, 9.6, "劳保库", &"locked", &"off", 6.2)
	p.room(1, -4.25, "西侧井口", &"arch", &"cold", -6.02)
	p.room(1, 3.48, "布匹库", &"door", &"tube")
	p.room(1, 9.6, "打包间", &"arch", &"amber")
	p.room(2, -3.8, "留样室", &"arch", &"cold")
	p.room(2, 3.6, "裁剪室", &"locked", &"amber", -0.3)
	p.room(2, 9.6, "缝纫间", &"door", &"tube")
	p.ladder(0, -8.37)
	p.ladder(1, 8.18)
	p.locker("clerk", "领用登记柜", 0, -3.72, {"cloth": 4, "book": 1, "water": 2}, false, "locker")
	p.pile("loading", "散架的木托盘", 0, 1.86, {"wood": 4, "scrap": 3, "parts": 2})
	p.locker("uniforms", "成套工装", 0, 8.53, {"cloth": 6, "quilt": 1, "wire": 2}, false, "locker")
	p.alcove("hatch", "木箱后的空隙", 1, -5.3)
	p.locker("spindles", "机修匣", 1, -3.12, {"parts": 4, "wire": 3, "scrap": 2})
	p.locker("canvas", "帆布包裹", 1, 4.69, {"cloth": 4, "satchel": 1, "bandage": 2}, true)
	p.alcove("press", "打包机后面", 1, 6.46)
	p.locker("patterns", "纸样柜", 2, -8.46, {"cloth": 7, "book": 3, "curtain": 1}, false, "locker")
	p.locker("notions", "裁缝的抽屉", 2, -2.64, {"cloth": 3, "meds": 1, "tea": 1})
	p.pile("frames", "坏机架", 2, 5.22, {"scrap": 5, "wire": 2, "parts": 3})
	p.resident("watch", "占库人", 1, [-0.31, 3.0, 8.35, 0.29, -2.36], Color("604133"), &"hostile")
	p.fixture("rolls", 0, -5.96)
	p.fixture("bales", 0, -0.21)
	p.fixture("bales", 0, 5.36)
	p.fixture("rolls", 1, -0.98)
	p.fixture("rolls", 1, 1.32)
	p.fixture("rolls", 2, -5.92)
	p.fixture("sewing", 2, 1.08)
	p.fixture("sewing", 2, 2.59)
	p.fixture("sewing", 2, 6.84)
	p.signboard("劳保用品领用处", 0, -5.75)
	p.signboard("乙库  ·  棉布", 1, -1.83, Color("804331"))
	p.signboard("裁剪班", 2, 2.14)
	return p.finish()
