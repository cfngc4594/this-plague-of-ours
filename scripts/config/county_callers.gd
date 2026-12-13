class_name CountyCallers
extends RefCounted

## A second knock can follow a particular night decision. The regular caller
## keeps their full time slot. If nobody answers, the neighbor can try again.
const EARLIEST := 14 * 60 + 30
const LEAVE := 19 * 60 + 50
const EVENTS := {
	"visit_order": {
		"id": "visit_order", "kind": "donate",
		"visitor_name": "三号楼的于大娘", "visitor_coat": Color("4a4941"), "visitor_accent": Color("845444"),
		"title": "第 47 单 · 空饭盒",
		"body": "于大娘把洗得锃亮的饭盒还了回来。\n\n「那天的饺子，老头子一口气吃了十五个。今儿楼上剁了白菜馅儿，差两把面。你们要是匀得开，我就连你们那份一块儿包了。」",
		"cost": {"flour": 2}, "reward": {"dumplings": 2},
		"accept_label": "拿两把面，搭伙包饺子", "decline_label": "留着面过冬",
		"accept_mood_delta": 5.0, "decline_mood_delta": 0.0,
		"accept_result": "饭盒又装满了，收到两盘饺子。",
		"decline_result": "于大娘没再劝，把饭盒搁在窗台上。",
	},
	"visit_heat": {
		"id": "visit_heat", "kind": "donate",
		"visitor_name": "机修班的老梁", "visitor_coat": Color("454956"), "visitor_accent": Color("dbac48"),
		"title": "暖气管又响了 · 轮到四号楼",
		"body": "老梁摘下棉帽，听了听墙里的水声。\n\n「三号楼这头有热乎气了。四号楼还冻着，手头缺俩零件。我带来了锅炉房分的煤和滤芯，正好给你们换上。」",
		"cost": {"parts": 2}, "reward": {"fuel": 3, "filter": 1},
		"accept_label": "给四号楼找两个零件", "decline_label": "还要修自家的窗",
		"accept_mood_delta": 4.0, "decline_mood_delta": 0.0,
		"accept_result": "老梁放下三份燃料和一个过滤器，往四号楼去了。",
		"decline_result": "老梁拍掉帽子上的雪，说他再往仓库跑一趟。",
	},
	"visit_library": {
		"id": "visit_library", "kind": "donate",
		"visitor_name": "隔壁的年轻父亲", "visitor_coat": Color("5c493f"), "visitor_accent": Color("697b86"),
		"title": "电影散场后 · 楼道借阅箱",
		"body": "那位领孩子看电影的父亲，臂弯里夹着一只木箱。\n\n「小的问起电影里的老街，我也说不清。要不每家凑一本旧书，我挨户送。看完了，往下一家传。」",
		"cost": {"book": 1}, "perk": "阅报角每次阅读的心情恢复从 8 提高到 12",
		"accept_label": "拿一本书参加传阅", "decline_label": "书还没读完",
		"accept_mood_delta": 3.0, "decline_mood_delta": 0.0,
		"accept_result": "楼道传阅开始了。以后读报能多恢复 4 点心情。",
		"decline_result": "他把箱子挪到另一条胳膊底下，去敲下一家门了。",
	},
	"visit_seed": {
		"id": "visit_seed", "kind": "donate",
		"visitor_name": "巷口独居老人", "visitor_coat": Color("4b4758"), "visitor_accent": Color("a2836a"),
		"title": "河滩来的种子 · 分苗",
		"body": "老人抱着一只裂了口的搪瓷盆，湿土里冒出两片小叶子。\n\n「听说你们从河滩带了籽回来？匀我一包，我教你们间苗。这么点儿窗台，挪挪窝还能多收一把菜。」",
		"cost": {"seed": 1}, "perk": "窗台菜架每次采收的蔬菜从 3 份增加到 4 份",
		"accept_label": "分一包菜籽，学着间苗", "decline_label": "留给自家菜架",
		"accept_mood_delta": 3.0, "decline_mood_delta": 0.0,
		"accept_result": "学会了间苗，今后每次收菜多一份。",
		"decline_result": "老人把盆抱回去，说他还有半包葱籽。",
	},
}


## Actors retain their dated memories, including after death. A gift to the
## whole building survives the original reader of the letter.
static func helped(run: RunState, event: String) -> bool:
	for st in run.survivors.values():
		if st.get_stat(event + "_accepted") > 0:
			return true
	return false


static func next_caller(run: RunState) -> String:
	var earliest := run.day
	var pending := ""
	for site in run.visited_locations:
		var entry: Dictionary = run.visited_locations[site].get("letter", {})
		if entry.is_empty() or int(entry.day) >= earliest:
			continue
		var action := CountyStories.get_choice(site, entry.choice)
		var visitor := String(action.get("caller", ""))
		if EVENTS.has(visitor) and not run.completed_event_ids.has(visitor):
			earliest = int(entry.day)
			pending = visitor
	return pending


static func try_schedule(run: RunState) -> void:
	if run.day_minutes < EARLIEST or run.day_minutes >= LEAVE:
		return
	var today := run.visitor_state
	if today.get("status", "none") not in ["none", "resolved", "left"] or EVENTS.has(today.get("event_id", "")):
		return
	var caller := next_caller(run)
	if caller.is_empty():
		return
	run.visitor_state = {
		"day": run.day, "event_id": caller, "status": "scheduled", "arrive_minutes": EARLIEST,
		"leave_minutes": LEAVE, "answered_by": "", "trader_stock": {}, "gift_payload": {},
	}
