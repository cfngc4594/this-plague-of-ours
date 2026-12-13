class_name CountyStories
extends RefCounted

## A letter has a physical address and stable choice IDs. Only the chosen ID
## and its date go into a save, never a pending parcel's user-editable contents.
const LETTERS := {
	"abandoned_house": {
		"title": "床板背面的工号", "where": "一楼西屋", "floor": 0, "x": -7.61,
		"body": "铁床底下压着一块平整的松木板。背面密密麻麻刻着装卸班的工号，最后一行是铅笔字。\n「小付，搬家别忘了带走。老伙计们等着照张相。」",
		"choices": {
			"roster": {"label": "把工号描给家属院", "mood": 6,
				"note": "我照着工号抄了一页。楼下有人认出了自己父亲的号码。"},
			"boards": {"label": "带走那块松木板", "pack": {"wood": 4},
				"note": "带走了宿舍的床板。翻过来才发现，最早的工号是五九年的。"},
		},
	},
	"ruined_grocery": {
		"title": "柜台下的赊账本", "where": "一楼临街铺面", "floor": 0, "x": -4.22,
		"body": "账本里夹着半张送水收据，有人拿红笔画了个圈。\n「六号楼停水。捎来两瓶水的，留个门牌号，明早给送烙饼。急着吃饭就先拿罐头，记个账。」",
		"choices": {
			"credit": {"label": "签字领罐头", "pack": {"tin": 2},
				"note": "在赊账本上签了名。两听罐头，等通车了得回来结清。"},
			"water": {"label": "留下水和门牌号", "cost": {"water": 2}, "delivery": {"bread": 3},
				"reply": "六号楼送来了烙饼，外面还包着一张旧挂历。",
				"note": "我把水放在柜台下。那纸收据上还有好几行不同的笔迹。"},
		},
	},
	"occupied_clinic": {
		"title": "夜班的搪瓷盘", "where": "一楼挂号厅", "floor": 0, "x": -7.98,
		"body": "挂号窗前有只白底蓝边的盘子，里面还剩最后一份值班物资。\n「楼上还在收人，急缺绷带。能替我们补上的，药房会把谢礼送到家。」",
		"choices": {
			"nurse": {"label": "给夜班留一卷绷带", "cost": {"bandage": 1}, "delivery": {"meds": 1}, "mood": 3,
				"reply": "护士下班时捎来一包药，盘子已经有人接着往里放东西了。",
				"note": "走出挂号厅的时候，看见一双手把绷带拿进了窗里。"},
			"tray": {"label": "带上值班物资", "pack": {"bandage": 2},
				"note": "把值班用的绷带揣进了怀里。回头时那只白盘子空了。"},
		},
	},
	"boiler_house": {
		"title": "三号楼这一路", "where": "二楼东检修廊", "floor": 1, "x": 4.06,
		"body": "值班簿摊开在一张暖气管线图上，三号楼这一路用蓝铅笔描了好几遍。\n「凑一卷电线就能给家属院送热。底下那几截短线，谁要谁拿。」",
		"choices": {
			"heating": {"caller": "visit_heat", "label": "把整卷电线交给值班工", "cost": {"wire": 1}, "heat": 2,
				"reply": "三号楼的暖气管响了两声。摸上去，铁管子终于有点温乎了。",
				"note": "值班工划掉了三号楼边上的问号。他手上全是洗不掉的蓝铅笔印。"},
			"offcuts": {"label": "收起几截余线", "pack": {"wire": 3},
				"note": "旧电线缠了三小卷。明天又能在拆件台边忙活一阵。"},
		},
	},
	"canteen": {
		"title": "没送出去的第 47 单", "where": "一楼用餐大厅", "floor": 0, "x": -3.48,
		"body": "食堂重做了两份饺子。小票上写着「补送 47 号，机修厂三号楼」。下面还是那行字。\n「别敲门，老人睡了。挂门把上就好。」",
		"choices": {
			"deliver": {"caller": "visit_order", "label": "托值班车把饺子送到门口", "mood": 8,
				"reply": "三号楼的老爷子吃上了饺子，托人带话说下回少放点醋。",
				"note": "小票背面添了两个字，送达。今天总算有一单到了地方。"},
			"share": {"label": "跟同伴分掉饺子", "pack": {"dumplings": 2},
				"note": "收好了两份饺子。小票揉了又展平，最后还是留在了兜里。"},
		},
	},
	"textile_depot": {
		"title": "下夜班的棉手套", "where": "一楼装卸间", "floor": 0, "x": -1.42,
		"body": "脚踏机旁贴了张手画的纸样，旁边挂着一个样品挎包。\n「替扫雪班凑两块棉布做手套，天亮给你们捎床被子。跑腿缺包的，样品也能拿去。」",
		"choices": {
			"sample": {"label": "带走样品挎包", "pack": {"satchel": 1},
				"note": "挎包的缝线很密。试着往里装了点东西，背带没往下滑。"},
			"mittens": {"label": "给扫雪班留布", "cost": {"cloth": 2}, "delivery": {"quilt": 1},
				"reply": "扫雪车经过时放下一床新棉被，还留着熨斗烫出的折痕。",
				"note": "我往筐里塞了两块棉布。扫雪的人握铁锹，手套总磨破在虎口。"},
		},
	},
	"bus_station": {
		"title": "最后一班的寄存条", "where": "一楼候车室", "floor": 0, "x": 2.21,
		"body": "末班车已经停了。一个红皮箱上别着车票，背面写着两个人的名字。\n「闺女先跟姥姥走了。捡着箱子的请到调度室登记，里头的毯子留给没赶上车的人。」",
		"choices": {
			"dispatch": {"label": "把箱子交回调度室", "delivery": {"tea": 2, "bread": 1}, "mood": 4,
				"reply": "调度员把茶叶和烙饼放在门口。纸袋上写着，娘俩已经报了平安。",
				"note": "红箱子交给了调度员。他从抽屉里拿出来一摞同样的寄存条。"},
			"blanket": {"label": "取出毯子带回楼里", "pack": {"quilt": 1},
				"note": "红箱子里是一床厚毯，四个角各缝着一朵小小的梅花。"},
		},
	},
	"workers_hall": {
		"title": "八毫米的北岭", "where": "二楼西侧通道", "floor": 1, "x": -6.29,
		"body": "铁盒里躺着一卷厂庆时拍的电影。放映员写道，给他找一段电线，今晚就能往家属院白墙上放一场。要是屋里漏风，旧幕布也能裁下来做门帘。",
		"choices": {
			"film": {"caller": "visit_library", "label": "请放映员开一场电影", "cost": {"wire": 1}, "mood": 12,
				"reply": "白墙上出现了三十年前的厂门。有人从散班的人群里认出了年轻的自己。",
				"note": "露天电影开场时，家属院里一扇扇窗都推开了。"},
			"screen": {"label": "裁下旧幕布", "pack": {"curtain": 1},
				"note": "把银幕折成门帘，摸上去有些扎手。最下头还有几排座位号。"},
		},
	},
	"riverside_market": {
		"title": "开春再拆", "where": "西头收货间", "floor": 0, "x": -8.23,
		"body": "木匣里放着一捆菜和三包种子，外头裹着旧报纸。\n「各户自己挑一样，给后面的人留些。籽是咱们河滩上收的，有暖和窗台的，现在就能种。」",
		"choices": {
			"seed": {"caller": "visit_seed", "label": "拿窗台能种的菜籽", "pack": {"seed": 3},
				"note": "报纸上的字已经洇开，只有菜籽包上那句开春再拆还看得清。"},
			"stock": {"label": "拿一捆现成的菜", "pack": {"vegetables": 4},
				"note": "挑了菜，把种子留给下一户。今晚锅里总算有点绿色。"},
		},
	},
}


static func get_letter(location: StringName) -> Dictionary:
	return LETTERS.get(String(location), {})


static func get_choice(location: StringName, key: String) -> Dictionary:
	return get_letter(location).get("choices", {}).get(key, {})


static func quantities(items: Dictionary) -> String:
	var list: PackedStringArray = []
	for item in items:
		list.append("%s×%d" % [ItemDatabase.get_item_name(item), items[item]])
	return "、".join(list)


static func effects(choice: Dictionary) -> String:
	var parts: PackedStringArray = []
	if choice.has("cost"):
		parts.append("交出" + quantities(choice.cost))
	if choice.has("pack"):
		parts.append("装入背包  " + quantities(choice.pack))
	if choice.has("delivery"):
		parts.append("清晨送到家  " + quantities(choice.delivery))
	if choice.has("heat"):
		parts.append("家属楼持续 +%d°C" % choice.heat)
	if choice.has("mood"):
		parts.append("全员心情 +%d" % choice.mood)
	return "   ·   ".join(parts)


static func supplies(location: StringName, picked: String) -> Dictionary:
	if picked.is_empty():
		for action in get_letter(location).get("choices", {}).values():
			if action.has("cost"):
				return action.cost
	return {}


static func hint(location: StringName, picked: String) -> String:
	var letter := get_letter(location)
	if letter.is_empty():
		return ""
	var action := get_choice(location, picked)
	if not action.is_empty():
		return "已办  ·  " + action.label
	var line := "留言  ·  %s  ·  %s" % [letter.where, letter.title]
	var needed := supplies(location, picked)
	if not needed.is_empty():
		line += "（可带%s）" % quantities(needed)
	return line
