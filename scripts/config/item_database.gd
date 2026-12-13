class_name ItemDatabase
extends RefCounted

## Catalog shared by the apartments, trade and night expeditions.
## Pure configuration — zero runtime state or scene dependencies.
## Every item defines `max_stack` for finite-slot night backpack packing and `trade_value`
## for currency-free bartering.

const CATEGORY_ORDER: Array[StringName] = [
	&"material",
	&"fuel",
	&"food",
	&"medical",
	&"tool",
]

const CATEGORY_LABELS: Dictionary = {
	&"material": "建筑材料",
	&"fuel": "燃料耗材",
	&"food": "食物与净水",
	&"medical": "医疗物资",
	&"tool": "实用工具",
}

const ITEM_ORDER: Array[StringName] = [
	&"wood",
	&"parts",
	&"book",
	&"seed",
	&"cloth",
	&"scrap",
	&"wire",
	&"fuel",
	&"filter",
	&"raw_food",
	&"vegetables",
	&"water",
	&"cooked_food",
	&"flour",
	&"millet",
	&"tea",
	&"kraut",
	&"tin",
	&"bread",
	&"porridge",
	&"noodles",
	&"dumplings",
	&"stew",
	&"hot_tea",
	&"bandage",
	&"meds",
	&"blocker",
	&"shovel",
	&"curtain",
	&"quilt",
	&"satchel",
	&"lamp",
	&"lockpick",
	&"crowbar",
	&"knife",
]

const ITEMS: Dictionary = {
	&"wood": {
		"id": &"wood",
		"name": "木头",
		"category": &"material",
		"stackable": true,
		"max_stack": 2,
		"trade_value": 2.0,
		"consumable": false,
		"description": "常见的废木料与木板，建造设施、封堵破损墙洞或劈成燃料的基础材料。（背包堆叠：2/格）",
		"use_verb": "",
	},
	&"parts": {
		"id": &"parts",
		"name": "零件",
		"category": &"material",
		"stackable": true,
		"max_stack": 4,
		"trade_value": 3.0,
		"consumable": false,
		"description": "钉子、铁片、齿轮与管件，制作炉灶、暖炉、收音机、滤网与工具的必需组件。（背包堆叠：4/格）",
		"use_verb": "",
	},
	&"book": {
		"id": &"book", "name": "旧书刊", "category": &"material",
		"stackable": true, "max_stack": 4, "trade_value": 3.0,
		"consumable": false, "use_verb": "",
		"description": "有厂报、连环画，还有人用铅笔画满了页边。攒两本建阅报角，缺柴时也能做纸燃料。（4/格）",
	},
	&"seed": {
		"id": &"seed", "name": "菜籽包", "category": &"material",
		"stackable": true, "max_stack": 5, "trade_value": 4.0,
		"consumable": false, "use_verb": "",
		"description": "供窗台菜架使用。一包能收三份菜，记得给菜架留两份水。（5/格）",
	},
	&"cloth": {
		"id": &"cloth", "name": "旧棉布", "category": &"material",
		"stackable": true, "max_stack": 5, "trade_value": 3.0,
		"consumable": false, "use_verb": "",
		"description": "裁开的工装和床单，缝纫机能用它做棉被、门帘和挎包。（5/格）",
	},
	&"scrap": {
		"id": &"scrap", "name": "废铁", "category": &"material",
		"stackable": true, "max_stack": 5, "trade_value": 2.0,
		"consumable": false, "use_verb": "",
		"description": "拆下的旧铁件，攒够两块就能在拆件台换出三份零件。（5/格）",
	},
	&"wire": {
		"id": &"wire", "name": "电线", "category": &"material",
		"stackable": true, "max_stack": 5, "trade_value": 3.0,
		"consumable": false, "use_verb": "",
		"description": "有色塑皮包着的线圈。装机器、做提灯或在拆件台编滤网。（5/格）",
	},
	&"fuel": {
		"id": &"fuel",
		"name": "木材燃料",
		"category": &"fuel",
		"stackable": true,
		"max_stack": 4,
		"trade_value": 2.5,
		"consumable": false,
		"description": "干燥的碎木柴，可用于简易炉灶烹制熟食，或在寒潮天为简易暖炉加柴取暖。（背包堆叠：4/格）",
		"use_verb": "",
	},
	&"filter": {
		"id": &"filter",
		"name": "滤网",
		"category": &"fuel",
		"stackable": true,
		"max_stack": 4,
		"trade_value": 4.5,
		"consumable": false,
		"description": "装入雨水收集器的简易净水滤芯。装上后随白昼游戏时间缓慢蓄水，完成后可收取 4 份净水。（背包堆叠：4/格）",
		"use_verb": "",
	},
	&"raw_food": {
		"id": &"raw_food",
		"name": "生肉",
		"category": &"food",
		"stackable": true,
		"max_stack": 2,
		"trade_value": 7.0,
		"consumable": true,
		"description": "未经烹制的生肉。可直接充饥（恢复少量饥饿，略降心情），建议在炉灶烹成热食。（背包堆叠：2/格）",
		"use_verb": "生吃",
		"effects": {"hunger": -18.0, "mood": -6.0},
	},
	&"vegetables": {
		"id": &"vegetables",
		"name": "蔬菜",
		"category": &"food",
		"stackable": true,
		"max_stack": 2,
		"trade_value": 6.0,
		"consumable": true,
		"description": "耐储存的块茎与蔬菜。可直接食用，或与生肉、净水同煮出双份熟食。（背包堆叠：2/格）",
		"use_verb": "食用",
		"effects": {"hunger": -16.0, "mood": 0.0},
	},
	&"water": {
		"id": &"water",
		"name": "净水",
		"category": &"food",
		"stackable": true,
		"max_stack": 4,
		"trade_value": 3.5,
		"consumable": false,
		"description": "宝贵的洁净饮用水，可通过雨水收集器配合滤网持续产出，是烹饪熟食不可或缺的耗材。（背包堆叠：4/格）",
		"use_verb": "",
	},
	&"cooked_food": {
		"id": &"cooked_food",
		"name": "熟食",
		"category": &"food",
		"stackable": true,
		"max_stack": 2,
		"trade_value": 10.0,
		"consumable": true,
		"description": "热腾腾的熟食。大幅缓解饥饿并显著提振幸存者的心情。（背包堆叠：2/格）",
		"use_verb": "进食",
		"effects": {"hunger": -46.0, "mood": 14.0, "fatigue": -4.0},
	},
	&"flour": {
		"id": &"flour", "name": "面粉", "category": &"food",
		"stackable": true, "max_stack": 4, "trade_value": 4.0,
		"consumable": false, "use_verb": "",
		"description": "粮店的标准粉，能做烙饼、面片汤和饺子。（4/格）",
	},
	&"millet": {
		"id": &"millet", "name": "小米", "category": &"food",
		"stackable": true, "max_stack": 4, "trade_value": 4.0,
		"consumable": false, "use_verb": "",
		"description": "搪瓷盆里淘一把，能熬出两碗粥。（4/格）",
	},
	&"tea": {
		"id": &"tea", "name": "茶叶", "category": &"food",
		"stackable": true, "max_stack": 6, "trade_value": 3.0,
		"consumable": false, "use_verb": "",
		"description": "大叶花茶。用炉灶沏一壶，值夜的人最惦记这一口。（6/格）",
	},
	&"kraut": {
		"id": &"kraut", "name": "酸菜", "category": &"food",
		"stackable": true, "max_stack": 3, "trade_value": 5.0,
		"consumable": true, "use_verb": "吃",
		"effects": {"hunger": -12.0, "mood": 2.0},
		"description": "楼道里大缸腌的酸菜。可直接吃，入馅或炖肉更顶饿。（3/格）",
	},
	&"tin": {
		"id": &"tin", "name": "鱼罐头", "category": &"food",
		"stackable": true, "max_stack": 3, "trade_value": 8.0,
		"consumable": true, "use_verb": "吃",
		"effects": {"hunger": -30.0, "mood": 4.0},
		"description": "豆豉鱼罐头，开盖就能吃。（3/格）",
	},
	&"bread": {
		"id": &"bread", "name": "烙饼", "category": &"food",
		"stackable": true, "max_stack": 3, "trade_value": 5.0,
		"consumable": true, "use_verb": "吃",
		"effects": {"hunger": -26.0, "mood": 3.0},
		"description": "一张烙饼，外皮还有焦香。缓解饥饿。（3/格）",
	},
	&"porridge": {
		"id": &"porridge", "name": "小米粥", "category": &"food",
		"stackable": true, "max_stack": 2, "trade_value": 6.0,
		"consumable": true, "use_verb": "喝",
		"effects": {"hunger": -23.0, "mood": 5.0, "fatigue": -6.0},
		"description": "稠得能立住勺子。缓解饥饿，稍解疲乏。（2/格）",
	},
	&"noodles": {
		"id": &"noodles", "name": "面片汤", "category": &"food",
		"stackable": true, "max_stack": 2, "trade_value": 8.0,
		"consumable": true, "use_verb": "吃",
		"effects": {"hunger": -38.0, "mood": 8.0, "fatigue": -7.0},
		"description": "卧着青菜的手扯面片。明显缓解饥饿和疲乏。（2/格）",
	},
	&"dumplings": {
		"id": &"dumplings", "name": "酸菜饺子", "category": &"food",
		"stackable": true, "max_stack": 2, "trade_value": 10.0,
		"consumable": true, "use_verb": "吃",
		"effects": {"hunger": -42.0, "mood": 17.0, "fatigue": -3.0},
		"description": "酸菜馅饺子。饱腹，能让想家的人心里热乎些。（2/格）",
	},
	&"stew": {
		"id": &"stew", "name": "酸菜炖肉", "category": &"food",
		"stackable": true, "max_stack": 2, "trade_value": 9.0,
		"consumable": true, "use_verb": "吃",
		"effects": {"hunger": -40.0, "mood": 9.0, "fatigue": -4.0},
		"description": "大铝锅里盛出来的酸菜白肉。饱腹，提振心情。（2/格）",
	},
	&"hot_tea": {
		"id": &"hot_tea", "name": "热花茶", "category": &"food",
		"stackable": true, "max_stack": 2, "trade_value": 5.0,
		"consumable": true, "use_verb": "喝",
		"effects": {"fatigue": -17.0, "mood": 8.0},
		"description": "用印着厂名的搪瓷缸喝。消除部分疲劳，提振心情。（2/格）",
	},
	&"blocker": {
		"id": &"blocker", "name": "阻断剂", "category": &"medical",
		"stackable": false, "max_stack": 1, "trade_value": 30.0,
		"consumable": true, "use_verb": "阻断感染", "outbreak_only": true,
		"description": "厂职工医院的试制品。尸变前用一支，解除当前咬伤感染。外伤仍要包扎，再被咬还会感染。",
	},
	&"bandage": {
		"id": &"bandage",
		"name": "绷带",
		"category": &"medical",
		"stackable": true,
		"max_stack": 4,
		"trade_value": 14.0,
		"consumable": true,
		"description": "洁净纱布绷带。为受伤的幸存者包扎伤口，大幅缓解伤势。（背包堆叠：4/格）",
		"use_verb": "包扎",
		"effects": {"injury": -42.0, "mood": 4.0},
	},
	&"meds": {
		"id": &"meds",
		"name": "药片",
		"category": &"medical",
		"stackable": true,
		"max_stack": 4,
		"trade_value": 16.0,
		"consumable": true,
		"description": "基础抗生素与退烧药片。有效缓解幸存者的疾病状态。（背包堆叠：4/格）",
		"use_verb": "服药",
		"effects": {"illness": -42.0, "mood": 4.0},
	},
	&"shovel": {
		"id": &"shovel",
		"name": "铁铲",
		"category": &"tool",
		"stackable": true,
		"max_stack": 1,
		"trade_value": 14.0,
		"consumable": false,
		"is_tool": true,
		"is_weapon": true,
		"damage": 24.0,
		"backstab_mult": 2.4,
		"attack_cooldown": 1.25,
		"attack_range": 1.25,
		"description": "结实的挖掘工具。白天存放在仓库可加速清理废墟；夜晚随身携带既能快速清废墟，也能在战斗模式下作为重型近战武器防身。（背包堆叠：1/格）",
		"use_verb": "",
	},
	&"curtain": {
		"id": &"curtain", "name": "棉门帘", "home_equipment": true, "category": &"tool",
		"stackable": false, "max_stack": 1, "trade_value": 11.0,
		"consumable": false, "use_verb": "",
		"description": "留在公共仓库即可挡风，每幅提高 2°C 室温，最多两幅，室温上限 24°C。（1/格）",
	},
	&"quilt": {
		"id": &"quilt", "name": "厚棉被", "home_equipment": true, "category": &"tool",
		"stackable": false, "max_stack": 1, "trade_value": 12.0,
		"consumable": false, "use_verb": "",
		"description": "每床棉被让一人打地铺时多恢复 16 点疲劳，免去地板带来的心情和病情惩罚。留在仓库可反复用。（1/格）",
	},
	&"satchel": {
		"id": &"satchel", "name": "帆布挎包", "home_equipment": true, "category": &"tool",
		"stackable": false, "max_stack": 1, "trade_value": 15.0,
		"consumable": false, "use_verb": "",
		"description": "放在仓库，出发时自动背上。外出容量增加两格，多只不叠加。（1/格）",
	},
	&"lamp": {
		"id": &"lamp", "name": "手摇提灯", "is_tool": true, "category": &"tool",
		"stackable": false, "max_stack": 1, "trade_value": 16.0,
		"consumable": false, "use_verb": "",
		"description": "装进夜间背包，点亮身旁一圈暖光。搜查柜子的用时缩短四成。（1/格）",
	},
	&"lockpick": {
		"id": &"lockpick",
		"name": "撬锁器",
		"category": &"tool",
		"stackable": true,
		"max_stack": 1,
		"trade_value": 6.5,
		"consumable": false,
		"is_tool": true,
		"description": "一次性夜行开锁工具。夜晚拾荒携带时，可极小动静地撬开上锁的门与柜子（每次使用消耗 1 个）。（背包堆叠：1/格）",
		"use_verb": "",
	},
	&"crowbar": {
		"id": &"crowbar",
		"name": "撬棍",
		"category": &"tool",
		"stackable": true,
		"max_stack": 1,
		"trade_value": 16.0,
		"consumable": false,
		"is_tool": true,
		"is_weapon": true,
		"damage": 28.0,
		"backstab_mult": 2.5,
		"attack_cooldown": 1.15,
		"attack_range": 1.22,
		"description": "结实耐用的重型撬棍。可反复撬开上锁的门与柜子（噪音较大），在战斗模式下也是可靠的近战武器。（背包堆叠：1/格）",
		"use_verb": "",
	},
	&"knife": {
		"id": &"knife",
		"name": "匕首",
		"category": &"tool",
		"stackable": true,
		"max_stack": 1,
		"trade_value": 20.0,
		"consumable": false,
		"is_tool": true,
		"is_weapon": true,
		"damage": 40.0,
		"backstab_mult": 3.0,
		"attack_cooldown": 0.90,
		"attack_range": 1.18,
		"description": "锋利的近战匕首。在工作台制作或夜晚拾荒获取，战斗模式下伤害高、出手快，从阴影或背后伏击可一击放倒绝大多数敌人。（背包堆叠：1/格）",
		"use_verb": "",
	},
}

const WEAPON_PRIORITY: Array[StringName] = [
	&"knife",
	&"crowbar",
	&"shovel",
	&"fists",
]

const FISTS_WEAPON: Dictionary = {
	"id": &"fists",
	"name": "拳头",
	"damage": 14.0,
	"backstab_mult": 2.2,
	"attack_cooldown": 1.05,
	"attack_range": 1.08,
}


static func get_item(item_id: StringName) -> Dictionary:
	return ITEMS.get(item_id, {})


static func has_item(item_id: StringName) -> bool:
	return ITEMS.has(item_id)


static func get_item_name(item_id: StringName) -> String:
	var data: Dictionary = ITEMS.get(item_id, {})
	return data.get("name", String(item_id))


static func get_max_stack(item_id: StringName) -> int:
	var data: Dictionary = ITEMS.get(item_id, {})
	return maxi(int(data.get("max_stack", 1)), 1)


static func get_trade_value(item_id: StringName) -> float:
	var data: Dictionary = ITEMS.get(item_id, {})
	return maxf(float(data.get("trade_value", 2.0)), 0.5)


static func is_consumable(item_id: StringName) -> bool:
	var data: Dictionary = ITEMS.get(item_id, {})
	return data.get("consumable", false)


static func is_tool_item(item_id: StringName) -> bool:
	var data: Dictionary = ITEMS.get(item_id, {})
	return data.get("is_tool", false)


static func is_weapon_item(item_id: StringName) -> bool:
	if item_id == &"fists":
		return true
	var data: Dictionary = ITEMS.get(item_id, {})
	return data.get("is_weapon", false)


static func get_weapon_stats(weapon_id: StringName) -> Dictionary:
	if weapon_id == &"fists" or not ITEMS.has(weapon_id) or not is_weapon_item(weapon_id):
		return FISTS_WEAPON.duplicate(true)
	var data: Dictionary = ITEMS[weapon_id]
	return {
		"id": weapon_id,
		"name": String(data.get("name", String(weapon_id))),
		"damage": float(data.get("damage", 14.0)),
		"backstab_mult": float(data.get("backstab_mult", 2.2)),
		"attack_cooldown": float(data.get("attack_cooldown", 1.05)),
		"attack_range": float(data.get("attack_range", 1.15)),
	}


static func get_category_label(cat: StringName) -> String:
	return CATEGORY_LABELS.get(cat, String(cat))


## Normalize inventory, loot and gift quantities at data boundaries.
static func clean_counts(raw: Variant) -> Dictionary:
	var cleaned: Dictionary = {}
	if not raw is Dictionary:
		return cleaned
	for ik in raw.keys():
		var amt: int = int(raw[ik])
		if amt > 0:
			cleaned[String(ik)] = amt
	return cleaned
