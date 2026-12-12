extends RefCounted

## Personal memories recur in short remarks, conversations and longer diary notes.
## The fallback column also works for newly configured residents.
const VOICES := {"pavle": 0, "katia": 1, "bruno": 2}
const BACKGROUNDS := [
	"我给邮局送过七年急件。哪条巷子能抄近路，哪家院里有条爱叫的狗，闭上眼都知道。现在走过那些门口，我还是会下意识地看一眼门牌。",
	"以前我在旧货市场替人翻译。碰上谈不拢的买卖，就让两边先坐下喝口茶。分开时我把摊主们的名字抄进了本子，背面还留着几页空白。",
	"我在车站的小餐馆掌勺。夜班车常常晚点，最后一锅汤得一直温着。我舍不得扔掉那只磕了口的长柄勺，搬了几趟还随身带着。",
	"逃出来时只带走了身上这件衣服。现在总算有了个能睡一觉的地方。",
]
const ARRIVALS := [
	"我把这栋房子的门牌擦干净了。万一还有人来送信呢。",
	"门从里面锁上了，帕夫洛才肯把我的包放下。他的腿还伤着呢。我在本子上画了这里的窗子。等能回市场了，就拿给大家看。",
	"新住处的厨房有股潮气。我把带来的勺子挂了起来。",
	"今天有人给我开了门。",
]
const EVENTS := {
	"rubble_cleared": ["清出一条路来，来回又能少绕几步。", "碎砖底下还压着半张旧报纸。", "干完活，袖口里全是细沙。"],
	"facilities_built": ["新做的东西总算立稳了，试着推了推，没晃。", "本子上那张草图，今天成了屋里的一件东西。", "做完活还剩几颗钉子，收进了铁盒。"],
	"breaches_patched": ["风总算不再从墙缝里往里钻了。", "钉好木板才发现，屋里原来能这么静。", "堵完洞，屋里总算能留住一点热气了。"],
	"radio_listens": ["把收音机调了好半天，终于听清了。", "我记下了广播里的几句话。", "守着收音机听完了一整段播报。"],
	"trades_done": ["做成一笔买卖。想起了过去挨家敲门的日子。", "好久没这样讨价还价了。手指还记得怎么算。", "换到了些东西，得重新理一理柜子。"],
	"neighbors_helped": ["今天搭了把手。街坊之间还认得彼此。", "邻居走时跟我道了谢。我记得那双手有多凉。", "街坊有了难处。能帮上点忙，我心里也踏实些。"],
	"neighbors_refused": ["关了门，脚步声在楼道里响了很久。", "今天我没能答应邻居的请求。", "拒绝了街坊，晚上怎么都静不下心。"],
}
## The courier, the interpreter and the cook remember the same visit differently.
## A reply can reach the donor through someone else who opened the door.
const VISIT_NOTES := {
	"neighbor_mother_meds_accepted": [
		"把药交给了邻街那位母亲。我送过那么多急件，今天这件最轻。",
		"她说女儿烧了一夜。递药时，我又想起自己发烧那天，连包都背不动。",
		"孩子发着烧。我把药递给她妈妈，差点顺口问一句，孩子爱喝什么汤？",
	],
	"neighbor_mother_meds_refused": [
		"没能给那位母亲药。看着她往邻街跑，我才想起，那边有条近路。",
		"她说女儿在发烧。我找了好几个说法，最后只说了句，对不起，我们匀不出药。",
		"我跟孩子的妈妈说，药给不了。她走以后，我在门口站了好一会儿。",
	],
	"neighbor_mother_meds_returned": [
		"孩子退烧了。跑了七年邮路，再没有比这几个字更好的回信了。",
		"那位母亲说孩子退烧了。我把这句话写在窗子的画旁边，字写得特别大。",
		"孩子退烧了。她妈妈送来的炖菜还有点烫。我头一回忘了尝尝咸淡。",
	],
	"recruit_bruno_accepted": [
		"我让布鲁诺进来了。以前送信时，最怕听见有人说，这个人已经搬走了。",
		"在本子上添了一个名字，布鲁诺。写到一半，他就进屋了。",
	],
	"recruit_bruno_refused": [
		"没让布鲁诺进来。我认得街角那条路，再往前就没有几家亮灯了。",
		"布鲁诺。我记下了他的名字，却没能给他留个过夜的地方。",
	],
	"neighbor_elder_food_accepted": [
		"分了一份吃的给巷口的老人。下回走到那里，记得往地下室看看。",
		"老人说他两天没吃了。我把吃的递过去，没等他把回礼的事讲完。",
		"给巷口的老人分了点吃的。他说起老伴的时候，我想到一张只摆着一副碗筷的桌子。",
	],
	"neighbor_elder_food_refused": [
		"没给巷口那位老人吃的。从前跑这段路很快，今天看他走了好久。",
		"老人说他可以拿零件换。我还是摇了头。他已经两天没吃东西了。",
		"我做了这么多年饭，今天却让一位饿着肚子的老人空手回去。",
	],
	"neighbor_elder_food_returned": [
		"巷口的老人送来一袋工具。这回换他跑了一趟。",
		"老人把答应过的零件送来了。我在账上写了个平字，又把它划掉了。",
		"老人送来的袋子里都是工具。多想请他坐下来，正经吃一顿饭。",
	],
	"neighbor_wood_fuel_accepted": [
		"帮隔壁那位父亲凑了点柴火。希望他走到家时，炉子里还有火星。",
		"隔壁的孩子冷得发抖。分出去的那点柴火，够他们暖和多久呢？",
		"分了点柴火给隔壁的爸爸。盼着他家的炉子能再暖起来。",
	],
	"neighbor_wood_fuel_refused": [
		"隔壁的爸爸空手回去了。两家离得这么近，连点柴火也没能分给他。",
		"我把过冬要用的柴火算了一遍。又算了一遍。还是没敢答应隔壁那位父亲。",
		"没能分给隔壁柴火。我知道守着一座冷炉子是什么滋味。",
	],
	"neighbor_wood_fuel_returned": [
		"隔壁的父亲来还人情了。去的时候是柴火，回来是绷带和药片。",
		"那位借柴火的父亲带来了药片和滤网，和他说好的一样。",
		"隔壁的爸爸送来了绷带和药片，说那晚的柴火帮了大忙。",
	],
	"neighbor_haul_help_accepted": [
		"帮邻居抬走了地窖口的横梁。两个人一起走，得把步子放慢才行。",
		"搬地窖的横梁时，谁也腾不出手来比画。只好一遍遍喊，一、二、抬！",
		"今天和邻居一起搬开了地窖口的横梁。回来的路上，我都在想分到的菜怎么做。",
	],
	"neighbor_haul_help_refused": [
		"没能去帮邻居搬横梁。地窖口那么窄，一个人怎么过得去？",
		"我说我们抽不出人手，没法去地窖帮忙。他说懂了。我倒希望他多问一句。",
		"邻居来找人搬地窖里的东西。我没答应，心里一直惦记着那根横梁。",
	],
}
const AFTER_CEASEFIRE := [
	"沿着以前送信的路走了一趟。回来的时候，口袋里多了几张请他代交的纸条。",
	"把那张窗子的画带回了旧货市场。摊子还没摆好，已经有人认出了她的笔迹。",
	"回了车站的小餐馆。夜班车恢复的头一天，他又给晚到的客人留了一锅汤。",
	"等到街上能走了，才动身回家。",
]
const AFTER_HELPING_NEIGHBORS := [
	"又背起了邮包。送过信的那几条巷子里，总有人拉他坐下喝杯热茶。",
	"回到旧货市场那天，街坊们已经替她支好了摊子。她把那张窗子的画挂在了最显眼的地方。",
	"重开了车站的小餐馆。第一桌客人是街坊，连菜都是他们自己带来的。",
	"回到了老屋。换窗那天，街坊们也来搭了把手。",
]
const THOUGHTS := {
	&"cold": ["手指头都僵了。", "想念摊位边那壶热茶。", "得把手搓热了。"],
	&"injury": ["迈步得慢一点。", "碰一下还是疼。", "这伤一扯就疼。"],
	&"illness": ["嗓子有点发紧。", "说两句话就想咳嗽。", "这鼻子都闻不出味了。"],
	&"tired": ["腿像灌了铅。", "这行字我看了三遍。", "站着都快睡着了。"],
	&"hungry": ["肚子又叫了。", "还有吃的吗？", "真想喝一口热汤。"],
	&"sad": ["有几条路再也走不通了。", "不知道大家搬去了哪儿。", "今晚车站还有人吗？"],
	&"read": ["这上头还有旧街名。", "这页纸上有人留了字。", "这张纸能记下几道菜。"],
	&"warm": ["袖口快烘干了。", "凑近些就暖和了。", "有火就好。"],
	&"window": ["从这儿还能看见邮局吗？", "对面那家窗帘动了。", "这天，像是又要下雪。"],
	&"idle": ["我得记住回来的路。", "今天的事，晚上记下来。", "等有了面粉，我来烙饼。"],
}


static func background(id: String) -> String:
	return BACKGROUNDS[VOICES.get(id, 3)]


static func arrival(id: String) -> String:
	return ARRIVALS[VOICES.get(id, 3)]


static func event_note(id: String, event: String) -> String:
	if not EVENTS.has(event):
		return ""
	return EVENTS[event][VOICES.get(id, 0)]


static func visit_note(id: String, outcome: String) -> String:
	var lines: Array = VISIT_NOTES.get(outcome, [])
	var index: int = VOICES.get(id, 0)
	return lines[index] if index < lines.size() else ""


static func after_ceasefire(id: String, helped_neighbors := false) -> String:
	var endings := AFTER_HELPING_NEIGHBORS if helped_neighbors else AFTER_CEASEFIRE
	return endings[VOICES.get(id, 3)]


static func thought(id: String, topic: StringName) -> String:
	return THOUGHTS.get(topic, THOUGHTS[&"idle"])[VOICES.get(id, 0)]


static func exchange(id: String, comfort: bool, variation: int) -> Array:
	if variation % 2 == 0:
		if comfort:
			return [
				["陪你慢慢走一圈？", "今天不太想动。", "那我陪你待在这儿。"],
				["昨晚又没睡好？", "闭上眼都是老房子。", "想跟我说说那儿吗？"],
				["怎么了？心里有事？", "就是觉得心里空落落的。", "来，咱们一起歇一会儿。"],
			][VOICES.get(id, 1)]
		return [
			["还记得你家的门牌吗？", "十七号。怎么了？", "我以前天天路过。"],
			["教你一句问好的话吧？", "用哪儿的话？", "我外婆家乡的。"],
			["汤里放胡椒吗？", "只要一点。你呢？", "我得多撒两圈。"],
		][VOICES.get(id, 1)]
	if comfort:
		return [
			["我在这儿。陪你一会儿？", "我怕耽误你的事。", "没关系，路又不会跑。"],
			["有什么想说的吗？", "我也不知道从哪儿说起。", "没事，我听着呢。"],
			["今天歇一歇吧。", "可我还没做什么。", "再忙的厨房也得歇火。"],
		][VOICES.get(id, 1)]
	return [
		["等街上通了，想去哪儿？", "去河边走走吧。", "那条路我熟，我带你去。"],
		["你还记得市场的钟吗？", "记得。它总慢五分钟。", "原来你也发现了。"],
		["你喜欢汤里放点什么？", "要是有洋葱就好了。", "嗯，先把它煎得焦一点。"],
	][VOICES.get(id, 1)]
