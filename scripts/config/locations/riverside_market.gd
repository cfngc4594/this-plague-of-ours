@tool
extends RefCounted

const Plan := preload("res://scripts/config/locations/site_plan.gd")


static func definition() -> Dictionary:
	var p := Plan.new({
		"id": &"riverside_market", "name": "河滩菜市场", "map_label": "菜市场",
		"map_pos": Vector2(0.478, 0.872), "map_icon": &"vegetables", "roof_style": &"market",
		"arrival_hint": "穿过菜摊往西走。卸货台断了两截，尽头还有几筐菜。",
		"subtitle": "沿河大棚 · 西侧卸货台有两处断口",
		"danger_tier": 1, "danger_label": "中危 · 摊主守夜",
		"loot_bias": "蔬菜、菜籽包、小米、腌菜和饮用水",
		"description": "河面结了冰，菜摊子全挤在一个长棚里。守夜人时不时巡到中间的干货摊。西边卸货台塌了两段，那头的菜还冻得好好的。",
	}, "rm", 10.5, 1, true)
	p.west_yard(-20.4, "河堤出口")
	var west: Dictionary = p.data.exterior_zones[0]
	west.exit_x = -12.36
	west.lamp_x = -11.66
	p.data.walkway = [
		{"a": Vector2(-20.4, 1.05), "b": Vector2(-18.53, 1.05), "kind": &"deck"},
		{"a": Vector2(-18.53, 1.05), "b": Vector2(-17.32, 1.05), "kind": &"gap"},
		{"a": Vector2(-17.32, 1.05), "b": Vector2(-16.21, 1.05), "kind": &"deck"},
		{"a": Vector2(-16.21, 1.05), "b": Vector2(-14.91, 1.05), "kind": &"gap"},
		{"a": Vector2(-14.91, 1.05), "b": Vector2(-13.96, 1.05), "kind": &"deck"},
		{"a": Vector2(-13.96, 1.05), "b": Vector2(-13.06, 0.0), "kind": &"ledge"},
	]
	p.room(0, -6.18, "收货间", &"arch", &"cold", -8.16)
	p.room(0, -0.54, "菜摊", &"door", &"amber")
	p.room(0, 4.68, "干货摊", &"arch", &"tube")
	p.room(0, 10.5, "东门早市", &"arch", &"cold")
	p.locker("stall", "摊主的菜筐", 0, 9.43, {"vegetables": 3, "water": 2, "seed": 1}, false, "market_crate")
	p.pile("barrel", "散架的木桶", 0, 5.61, {"wood": 3, "parts": 2, "fuel": 2})
	p.locker("grain", "干货铺柜台", 0, 3.34, {"millet": 4, "flour": 3, "tea": 1}, false, "market_crate")
	p.locker("pickles", "咸菜摊的存货", 0, -1.63, {"kraut": 4, "vegetables": 2, "water": 2}, false, "market_crate")
	p.alcove("shed", "帆布棚后", 0, -5.37)
	p.locker("till", "收货员小柜", 0, -9.52, {"seed": 4, "tin": 2, "cloth": 2}, true)
	p.locker("dock", "雪下的菜筐", 0, -19.52, {"vegetables": 6, "seed": 3, "raw_food": 2}, false, "market_crate")
	p.data.props.back().height = 1.05
	p.resident("vendor", "留守摊主", 0, [-3.72, -1.27, 2.68, -2.22], Color("7c4937"))
	p.fixture("produce", 0, 7.36)
	p.fixture("scales", 0, 0.72)
	p.fixture("flour_sacks", 0, 1.94)
	p.fixture("produce", 0, -3.64)
	p.fixture("crock", 0, -7.17)
	p.signboard("白菜  ·  土豆  ·  萝卜", 0, 7.41, Color("245546"))
	p.signboard("公平秤", 0, 0.72, Color("80362c"))
	p.signboard("自家腌菜", 0, -3.16)
	return p.finish()
