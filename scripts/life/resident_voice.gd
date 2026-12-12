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
	"我在本子上画了这里的窗子。等能回市场了，就拿给大家看。",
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
