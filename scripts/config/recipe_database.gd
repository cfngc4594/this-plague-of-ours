class_name RecipeDatabase
extends RefCounted

## All stations share batch selection, inventory and work orders.

const STATION_NAMES := {
	&"workshop": "简易工作台", &"stove": "简易炉灶",
	&"sewing": "脚踏缝纫机", &"salvage": "拆件台",
}

const SEWING_CATEGORIES: Array[Dictionary] = [{"id": &"textile", "label": "棉被、门帘和挎包"}]
const SALVAGE_CATEGORIES: Array[Dictionary] = [{"id": &"reclaim", "label": "回收与加工"}]

const WORKSHOP_CATEGORIES: Array[Dictionary] = [
	{"id": &"furniture", "label": "生活设施"},
	{"id": &"station", "label": "功能工坊"},
	{"id": &"tool", "label": "工具与燃料"},
]

const STOVE_CATEGORIES: Array[Dictionary] = [
	{"id": &"cooking", "label": "热菜"},
	{"id": &"grain", "label": "北方主食"},
	{"id": &"drink", "label": "热饮"},
]

const RECIPES: Dictionary = {
	# ---- Simple Workshop Recipes ----
	&"bed": {
		"id": &"bed",
		"station": &"workshop",
		"category": &"furniture",
		"name": "简易木床",
		"result_type": &"facility",
		"facility_type": &"bed",
		"icon": &"bed",
		"description": "用木板与零件搭成的简易床铺。白天可派幸存者卧床快速回复疲劳，过夜时提供远优于地板的休息效果。",
		"result_note": "选择庇护所地板空槽建造 1 张简易木床",
		"ingredients": {&"wood": 6, &"parts": 2},
		"duration_sec": 3.4,
		"display_hours": "1.0 h",
	},
	&"simple_heater": {
		"id": &"simple_heater",
		"station": &"workshop",
		"category": &"furniture",
		"name": "简易暖炉",
		"result_type": &"facility",
		"facility_type": &"heater",
		"icon": &"heater",
		"description": "用铁皮与耐火零件搭成的取暖暖炉。建好后可添加木材燃料持续燃烧，显著提升室内温度，抵御寒潮导致的夜间受寒生病。",
		"result_note": "选择庇护所地板空槽建造 1 座简易暖炉",
		"ingredients": {&"wood": 3, &"parts": 5},
		"duration_sec": 3.4,
		"display_hours": "1.0 h",
	},
	&"radio": {
		"id": &"radio",
		"station": &"workshop",
		"category": &"furniture",
		"name": "收音机",
		"result_type": &"facility",
		"facility_type": &"radio",
		"icon": &"radio",
		"description": "可接收城内短波的简易收音机。每天白天可派人收听县台广播，提前获知寒潮预警、物价波动与北桥抢修进展，并小幅缓和全队心情。",
		"result_note": "选择庇护所地板空槽建造 1 台收音机",
		"ingredients": {&"wood": 2, &"parts": 5},
		"duration_sec": 2.8,
		"display_hours": "0.8 h",
	},
	&"crude_stove": {
		"id": &"crude_stove",
		"station": &"workshop",
		"category": &"station",
		"name": "简易炉灶",
		"result_type": &"facility",
		"facility_type": &"stove",
		"icon": &"stove",
		"description": "用铁皮与零件拼装的生火炉灶。建好后可将生肉、蔬菜配合净水与木材燃料烹制成热食。",
		"result_note": "选择庇护所地板空槽建造 1 座简易炉灶",
		"ingredients": {&"wood": 4, &"parts": 6},
		"duration_sec": 3.8,
		"display_hours": "1.2 h",
	},
	&"rainwater_collector": {
		"id": &"rainwater_collector",
		"station": &"workshop",
		"category": &"station",
		"name": "雨水收集器",
		"result_type": &"facility",
		"facility_type": &"rainwater_collector",
		"icon": &"rainwater_collector",
		"description": "用木桶与漏斗搭建的雨水过滤装置。建好后装入「滤网」即可随白昼游戏时间缓慢蓄水，完成后一次收取 4 份洁净饮用水。",
		"result_note": "选择庇护所地板空槽建造 1 座雨水收集器",
		"ingredients": {&"wood": 4, &"parts": 4},
		"duration_sec": 3.6,
		"display_hours": "1.0 h",
	},
	&"sewing": {
		"id": &"sewing", "name": "脚踏缝纫机", "station": &"workshop", "category": &"station",
		"result_type": &"facility", "facility_type": &"sewing", "icon": &"sewing",
		"description": "在旧机架上安好踏板，不用电也能干活。用旧棉布缝门帘、棉被和外出挎包。",
		"result_note": "摆放一台缝纫机，解锁三种布活",
		"ingredients": {&"wood": 3, &"parts": 3, &"scrap": 2},
		"duration_sec": 3.2, "display_hours": "0.9 h",
	},
	&"salvage": {
		"id": &"salvage", "name": "拆件台", "station": &"workshop", "category": &"station",
		"result_type": &"facility", "facility_type": &"salvage", "icon": &"salvage",
		"description": "把废铁里的好料挑出来。能拆出零件、电线，还能做滤网和夜里用的手摇提灯。",
		"result_note": "摆放一张拆件台，解锁四种加工",
		"ingredients": {&"wood": 3, &"parts": 2, &"wire": 1},
		"duration_sec": 3.2, "display_hours": "0.9 h",
	},
	&"reading": {
		"id": &"reading", "name": "阅报角", "station": &"workshop", "category": &"furniture",
		"result_type": &"facility", "facility_type": &"reading", "icon": &"reading",
		"description": "几块木板、一张小板凳和两本书。每人每天能坐下来读一回，心情 +8，疲劳 −4。参加楼道传阅后，心情改为 +12。",
		"result_note": "摆放一处阅报角，书刊可反复翻阅",
		"ingredients": {&"wood": 3, &"book": 2},
		"duration_sec": 2.6, "display_hours": "0.7 h",
	},
	&"planter": {
		"id": &"planter", "name": "窗台菜架", "station": &"workshop", "category": &"station",
		"result_type": &"facility", "facility_type": &"planter", "icon": &"planter",
		"description": "放进菜籽包和两份净水，18 个游戏小时后收三份蔬菜，过夜照常生长。跟巷口老人学会间苗后，每次收四份。",
		"result_note": "可在任意空位搭建，成熟后点菜架采收",
		"ingredients": {&"wood": 4, &"parts": 2, &"wire": 1},
		"duration_sec": 3.6, "display_hours": "1.0 h",
	},
	&"crock": {
		"id": &"crock", "name": "酸菜缸", "station": &"workshop", "category": &"station",
		"result_type": &"facility", "facility_type": &"crock", "icon": &"crock",
		"description": "旧陶缸和压缸石。放入两份菜和一份净水，10 个游戏小时后能取三份酸菜。傍晚装好，次日就能吃上。",
		"result_note": "摆好酸菜缸，出缸后可重新装菜",
		"ingredients": {&"wood": 2, &"scrap": 2, &"parts": 1},
		"duration_sec": 2.5, "display_hours": "0.7 h",
	},
	&"filter": {
		"id": &"filter",
		"station": &"workshop",
		"category": &"tool",
		"name": "滤网",
		"result_type": &"item",
		"output": {&"filter": 1},
		"icon": &"filter",
		"description": "雨水收集器专用净水滤芯。装入收集器后随时间过滤产出 4 份净水。",
		"result_note": "制作 1 枚滤网并存入公共仓库",
		"ingredients": {&"wood": 1, &"parts": 2},
		"duration_sec": 1.5,
		"display_hours": "0.4 h",
	},
	&"shovel": {
		"id": &"shovel",
		"station": &"workshop",
		"category": &"tool",
		"name": "铁铲",
		"result_type": &"item",
		"output": {&"shovel": 1},
		"icon": &"shovel",
		"description": "耐用的清理工具。制成存入仓库后，所有幸存者清理废墟堆时都会自动使用铁铲，耗时缩短一半以上。",
		"result_note": "制作 1 把铁铲并存入公共仓库",
		"ingredients": {&"wood": 3, &"parts": 4},
		"duration_sec": 2.4,
		"display_hours": "0.8 h",
	},
	&"chop_fuel": {
		"id": &"chop_fuel",
		"station": &"workshop",
		"category": &"tool",
		"name": "木材燃料",
		"result_type": &"item",
		"output": {&"fuel": 2},
		"icon": &"fuel",
		"description": "将粗木料劈成易于引燃的碎木柴，用于炉灶烹饪。",
		"result_note": "将木头加工为 2 份木材燃料入库",
		"ingredients": {&"wood": 2},
		"duration_sec": 1.6,
		"display_hours": "0.5 h",
	},
	&"press_paper": {
		"id": &"press_paper", "name": "纸燃料 ×2", "station": &"workshop", "category": &"tool",
		"result_type": &"item", "output": {&"fuel": 2}, "icon": &"fuel",
		"description": "拿旧书刊换两份燃料。纸烧了就没了，想搭阅报角记得先留下两本。",
		"result_note": "加工出 2 份燃料",
		"ingredients": {&"book": 3},
		"duration_sec": 1.6, "display_hours": "0.4 h",
	},
	&"lockpick": {
		"id": &"lockpick",
		"station": &"workshop",
		"category": &"tool",
		"name": "撬锁器",
		"result_type": &"item",
		"output": {&"lockpick": 1},
		"icon": &"lockpick",
		"description": "用铁丝与薄片打磨出的简易开锁器。夜晚外出拾荒时可快速打开锁门与锁柜（一次性消耗）。",
		"result_note": "制作 1 个撬锁器并存入公共仓库",
		"ingredients": {&"parts": 2},
		"duration_sec": 1.5,
		"display_hours": "0.4 h",
	},
	&"crowbar": {
		"id": &"crowbar",
		"station": &"workshop",
		"category": &"tool",
		"name": "撬棍",
		"result_type": &"item",
		"output": {&"crowbar": 1},
		"icon": &"crowbar",
		"description": "结实的铁质撬棍，可反复撬开夜晚拾荒地点的上锁门与上锁柜子，永不消耗；战斗模式下也可作为近战武器。",
		"result_note": "制作 1 把撬棍并存入公共仓库",
		"ingredients": {&"wood": 1, &"parts": 5},
		"duration_sec": 2.6,
		"display_hours": "0.8 h",
	},
	&"knife": {
		"id": &"knife",
		"station": &"workshop",
		"category": &"tool",
		"name": "匕首",
		"result_type": &"item",
		"output": {&"knife": 1},
		"icon": &"knife",
		"description": "用废金属打磨出的防身匕首。夜晚携带并在战斗模式下使用可造成高额近战伤害，暗影/背刺伏击伤害高达 3 倍。",
		"result_note": "制作 1 把匕首并存入公共仓库",
		"ingredients": {&"wood": 2, &"parts": 5},
		"duration_sec": 2.6,
		"display_hours": "0.8 h",
	},

	# ---- Crude Stove Recipes ----
	&"cook_meat": {
		"id": &"cook_meat",
		"station": &"stove",
		"category": &"cooking",
		"name": "烹制炖肉",
		"result_type": &"item",
		"output": {&"cooked_food": 1},
		"icon": &"cooked_food",
		"description": "用生肉、净水与燃料煮出一份热乎乎的熟食，能有效缓解饥饿并提振心情。",
		"result_note": "烹制 1 份熟食并存入公共仓库",
		"ingredients": {&"raw_food": 1, &"water": 2, &"fuel": 1},
		"duration_sec": 2.4,
		"display_hours": "0.6 h",
	},
	&"cook_hearty_meal": {
		"id": &"cook_hearty_meal",
		"station": &"stove",
		"category": &"cooking",
		"name": "营养炖菜 (x2)",
		"result_type": &"item",
		"output": {&"cooked_food": 2},
		"icon": &"cooked_food",
		"description": "将生肉与蔬菜同锅炖煮，以同样一份燃料和净水产出双份热腾腾的熟食，极为划算。",
		"result_note": "一次烹制 2 份熟食并存入公共仓库",
		"ingredients": {&"raw_food": 1, &"vegetables": 1, &"water": 2, &"fuel": 1},
		"duration_sec": 2.9,
		"display_hours": "0.8 h",
	},
	&"cook_veg_soup": {
		"id": &"cook_veg_soup",
		"station": &"stove",
		"category": &"cooking",
		"name": "热蔬菜汤",
		"result_type": &"item",
		"output": {&"cooked_food": 1},
		"icon": &"cooked_food",
		"description": "简单温暖的蔬菜热汤，在缺少肉类时提供稳妥的饱腹与慰藉。",
		"result_note": "烹制 1 份熟食并存入公共仓库",
		"ingredients": {&"vegetables": 1, &"water": 2, &"fuel": 1},
		"duration_sec": 2.1,
		"display_hours": "0.5 h",
	},
	&"bake_bread": {
		"id": &"bake_bread", "name": "烙饼 ×2", "station": &"stove", "category": &"grain",
		"result_type": &"item", "output": {&"bread": 2}, "icon": &"bread",
		"description": "只剩一碗水也能和面。贴着锅沿烙，一锅出两张。",
		"result_note": "两张烙饼，各能缓解 26 点饥饿",
		"ingredients": {&"flour": 1, &"water": 1, &"fuel": 1},
		"duration_sec": 2.3, "display_hours": "0.6 h",
	},
	&"boil_millet": {
		"id": &"boil_millet", "name": "小米粥 ×2", "station": &"stove", "category": &"grain",
		"result_type": &"item", "output": {&"porridge": 2}, "icon": &"porridge",
		"description": "火小一点，等米油浮起来。刚值完夜的人喝了能缓缓乏。",
		"result_note": "两碗粥，每碗缓解 23 点饥饿和 6 点疲劳",
		"ingredients": {&"millet": 1, &"water": 2, &"fuel": 1},
		"duration_sec": 2.1, "display_hours": "0.5 h",
	},
	&"tear_noodles": {
		"id": &"tear_noodles", "name": "面片汤 ×2", "station": &"stove", "category": &"grain",
		"result_type": &"item", "output": {&"noodles": 2}, "icon": &"noodles",
		"description": "揉一块面，边煮青菜边往锅里揪面片。两个人能吃上一顿饱的。",
		"result_note": "两碗面片，每碗缓解 38 点饥饿和 7 点疲劳",
		"ingredients": {&"flour": 1, &"vegetables": 1, &"water": 2, &"fuel": 1},
		"duration_sec": 2.8, "display_hours": "0.7 h",
	},
	&"fold_dumplings": {
		"id": &"fold_dumplings", "name": "酸菜饺子 ×2", "station": &"stove", "category": &"grain",
		"result_type": &"item", "output": {&"dumplings": 2}, "icon": &"dumplings",
		"description": "和面、挤干酸菜、包两盘素馅饺子。周远送的最后一单也是这个。",
		"result_note": "两盘饺子，每盘缓解 42 点饥饿，心情 +17",
		"ingredients": {&"flour": 2, &"kraut": 1, &"water": 2, &"fuel": 1},
		"duration_sec": 3.5, "display_hours": "0.9 h",
	},
	&"cook_stew": {
		"id": &"cook_stew", "name": "酸菜炖肉 ×3", "station": &"stove", "category": &"cooking",
		"result_type": &"item", "output": {&"stew": 3}, "icon": &"stew",
		"description": "酸菜切细，和肉片一起炖。一大锅够楼里三个人分。",
		"result_note": "三碗热菜，每碗缓解 40 点饥饿，心情 +9",
		"ingredients": {&"raw_food": 1, &"kraut": 2, &"water": 2, &"fuel": 1},
		"duration_sec": 3.3, "display_hours": "0.9 h",
	},
	&"brew_tea": {
		"id": &"brew_tea", "name": "热花茶 ×2", "station": &"stove", "category": &"drink",
		"result_type": &"item", "output": {&"hot_tea": 2}, "icon": &"hot_tea",
		"description": "一把茉莉花茶，冲开了分两缸。能提神，填不饱肚子。",
		"result_note": "两缸茶，每缸缓解 17 点疲劳，心情 +8",
		"ingredients": {&"tea": 1, &"water": 2, &"fuel": 1},
		"duration_sec": 1.6, "display_hours": "0.4 h",
	},
	&"sew_curtain": {
		"id": &"sew_curtain", "name": "棉门帘", "station": &"sewing", "category": &"textile",
		"result_type": &"item", "output": {&"curtain": 1}, "icon": &"curtain",
		"description": "给楼道口钉幅厚帘子。留在仓库，每幅使全屋升温 2°C。",
		"result_note": "两幅封顶，最高室温 24°C",
		"ingredients": {&"cloth": 3, &"wood": 1},
		"duration_sec": 2.6, "display_hours": "0.7 h",
	},
	&"sew_quilt": {
		"id": &"sew_quilt", "name": "厚棉被", "station": &"sewing", "category": &"textile",
		"result_type": &"item", "output": {&"quilt": 1}, "icon": &"quilt",
		"description": "一床棉被供一个打地铺的人用。少受地板的凉气，每晚多恢复 16 点疲劳，心情和病情不再受地板影响。",
		"result_note": "自动分给打地铺的人，次日可再用",
		"ingredients": {&"cloth": 4},
		"duration_sec": 2.7, "display_hours": "0.8 h",
	},
	&"sew_satchel": {
		"id": &"sew_satchel", "name": "帆布挎包", "station": &"sewing", "category": &"textile",
		"result_type": &"item", "output": {&"satchel": 1}, "icon": &"satchel",
		"description": "把两层旧帆布压在一起，缝上宽肩带。整备背包时自动多两格。",
		"result_note": "所有人轮用一只，容量加成不叠加",
		"ingredients": {&"cloth": 4, &"parts": 2},
		"duration_sec": 3.2, "display_hours": "0.9 h",
	},
	&"sort_scrap": {
		"id": &"sort_scrap", "name": "拆出零件 ×3", "station": &"salvage", "category": &"reclaim",
		"result_type": &"item", "output": {&"parts": 3}, "icon": &"parts",
		"description": "挑出还能用的支架和螺母。背包里一格废铁能拆出比直接带回更多的零件。",
		"result_note": "废铁 2 份换零件 3 份",
		"ingredients": {&"scrap": 2},
		"duration_sec": 2.4, "display_hours": "0.6 h",
	},
	&"sort_wire": {
		"id": &"sort_wire", "name": "回收电线 ×2", "station": &"salvage", "category": &"reclaim",
		"result_type": &"item", "output": {&"wire": 2}, "icon": &"wire",
		"description": "把废旧机件里的线圈整理好，攒起来做提灯或织滤网。",
		"result_note": "回收电线 2 份",
		"ingredients": {&"scrap": 1, &"parts": 1},
		"duration_sec": 2.1, "display_hours": "0.5 h",
	},
	&"mesh_filter": {
		"id": &"mesh_filter", "name": "织滤网 ×2", "station": &"salvage", "category": &"reclaim",
		"result_type": &"item", "output": {&"filter": 2}, "icon": &"filter",
		"description": "将棉纱夹在两道金属网中，给雨水收集器备用。",
		"result_note": "滤网 2 枚，可分两轮集水",
		"ingredients": {&"wire": 1, &"cloth": 1},
		"duration_sec": 2.4, "display_hours": "0.6 h",
	},
	&"make_lamp": {
		"id": &"make_lamp", "name": "手摇提灯", "station": &"salvage", "category": &"reclaim",
		"result_type": &"item", "output": {&"lamp": 1}, "icon": &"lamp",
		"description": "装进背包后，夜里能看清身边的物件，搜柜用时缩短四成。",
		"result_note": "夜间整备时带上，占一格，可重复使用",
		"ingredients": {&"scrap": 2, &"parts": 3, &"wire": 2},
		"duration_sec": 3.1, "display_hours": "0.9 h",
	},
}


static func get_recipe(recipe_id: StringName) -> Dictionary:
	return RECIPES.get(recipe_id, {})


static func get_recipes_for_station(station: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for rid in RECIPES.keys():
		var r: Dictionary = RECIPES[rid]
		if r["station"] == station:
			result.append(r)
	return result


static func get_categories_for_station(station: StringName) -> Array[Dictionary]:
	if station == &"sewing":
		return SEWING_CATEGORIES
	if station == &"salvage":
		return SALVAGE_CATEGORIES
	if station == &"stove":
		return STOVE_CATEGORIES
	return WORKSHOP_CATEGORIES


## Returns the maximum craftable batch count given current RunState inventory.
## Placeable facilities (Bed / Crude Stove) are always capped at 1 per build.
static func get_max_craftable_batches(recipe_id: StringName, run_state: RunState) -> int:
	if run_state == null:
		return 0
	var recipe: Dictionary = get_recipe(recipe_id)
	if recipe.is_empty():
		return 0
	var ingredients: Dictionary = recipe.get("ingredients", {})
	if recipe.get("result_type", &"") == &"facility":
		return 1 if run_state.has_items(ingredients) else 0
	if ingredients.is_empty():
		return 1
	var max_n: int = 99
	for k in ingredients.keys():
		var need: int = int(ingredients[k])
		if need <= 0:
			continue
		var have: int = run_state.get_item_count(StringName(k))
		max_n = mini(max_n, have / need)
	return maxi(max_n, 0)


static func scale_item_dict(base: Dictionary, quantity: int) -> Dictionary:
	var q: int = maxi(quantity, 1)
	var out: Dictionary = {}
	for k in base.keys():
		out[k] = int(base[k]) * q
	return out
