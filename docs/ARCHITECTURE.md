# 围城余生 · 北岭县的架构与场景制作

本工程使用 Godot 4.7。用编辑器打开根目录的 `project.godot`，按 F5 从 [outbreak.tscn](../scenes/outbreak.tscn) 启动「失序」。这个场景继承 [main.tscn](../scenes/main.tscn)，只打开 `outbreak_campaign`。要运行无感染者的版本，打开 `main.tscn` 后按 F6。子场景可以单独打开检查和调节。完整游戏需要主场景提供玩家进度、区域配置和信号连接。新建角色、交互物或面板时应实例化对应的 `PackedScene`。直接对根脚本调用 `.new()` 会缺少场景中绑定的子节点。

## 从哪里开始改

| 想做的事 | 首先打开 | 调整对象 |
| --- | --- | --- |
| 检查全景、镜头和后处理 | [main.tscn](../scenes/main.tscn) | `CameraRig`、`Environment`、`PostProcessing` |
| 移动工作台、前门、招募和回家位置 | [shelter.tscn](../scenes/world/shelter.tscn) | `Interactables` 下的固定设施，`ArrivalPoints` 下的两个标记 |
| 布置住宅陈设 | [shelter_decor.tscn](../scenes/world/shelter_decor.tscn) | 逐个调整模型挂点的变换 |
| 预览不同探索地点 | [exploration_area.tscn](../scenes/world/exploration_area.tscn) | 选中 `ShelterWorld`，在检查器切换 `Preview Location` |
| 调整楼层、墙体、楼梯和默认物资 | [住宅布局](../scripts/config/shelter_layout_config.gd)、[探索地点](../scripts/config/locations/) | 同时检查对应的导航、房间边界和出生点 |
| 调整角色与交互点 | [characters](../scenes/characters/)、[interactables](../scenes/interactables/) | `Visual`、`InteractionPoint`、`BubbleAnchor` |
| 调整白天、夜间 HUD 或某个弹窗 | [hud.tscn](../scenes/ui/hud.tscn)、[ui](../scenes/ui/) | 打开相应的子场景编辑布局，动态文字和数量在运行时填入 |
| 调整序章、清晨和通车演出 | [story_interlude.tscn](../scenes/ui/story_interlude.tscn)、[story_interlude.gd](../scripts/ui/story_interlude.gd) | 调整手记、人物照片、镜头轨迹和各段时长，结局显影在 [epilogue_panel.gd](../scripts/ui/epilogue_panel.gd) |
| 修改过夜规则、访客或设施 | [core/systems](../scripts/core/systems/) | 规则与结算结果，界面只发出选择并显示结果 |
| 修改持久化字段 | [RunState](../scripts/core/run_state.gd)、[RunStateCodec](../scripts/core/run_state_codec.gd) | 默认值、编码、旧档恢复和回归测试 |

## 北岭县的内容配置

| 要改的内容 | 入口和检查点 |
| --- | --- |
| 三号楼 | [住宅布局](../scripts/config/shelter_layout_config.gd) 定义三层楼、两段折返楼梯和 12 个槽位。[家属院外立面](../scripts/world/building/factory_housing.gd) 放置封阳台、单元门、管线和电动车。后墙、门洞和人物站位共用层高 3.2 米。 |
| 物品与设施 | [物品表](../scripts/config/item_database.gd) 和 [配方表](../scripts/config/recipe_database.gd) 包含 34 种物品和 33 个配方，其中 10 个配方建造设施。新增物品时一并更新分类、顺序、叠放上限、交易和 [图标](../scripts/ui/county_icons.gd)。新增工作站应验证批量制作、材料预留和取消退款。 |
| 九处外景 | [地点表](../scripts/config/scavenge_location_database.gd) 给出固定顺序。每个地点有独立的入口、房间、楼层连接、物资和出口。[外景招牌](../scripts/world/building/county_facade.gd) 和 [室内陈设](../scripts/world/building/rooms.gd) 使用同一份布局。 |
| 留言与回访 | [CountyStories](../scripts/config/county_stories.gd) 定义九封留言的位置和 18 种选择。需要后续来访时设置 `caller`，在 [CountyCallers](../scripts/config/county_callers.gd) 定义街坊和交换条件。 |
| 美术与汉字 | [美术管线](../assets/models/ART_PIPELINE.md) 记录模型、材质与肖像。增加汉字后，使用完整的 Noto Sans SC 2.004 运行 `python3 tools/subset_font.py /path/to/NotoSansSC-Regular.otf`。脚本保留旧档用字，更新后重新导入资源。 |

## 常驻节点和区域生命周期

```text
ShelterMain                       scenes/main.tscn
├── WorldRoot
│   └── Shelter 或 ExplorationArea
├── CameraRig                     Camera3D
├── Environment                   environment.tscn
│   ├── WorldEnvironment
│   ├── ExteriorDirectionalLight
│   └── WeatherAtmosphere         weather.tscn
├── GameFlow
│   └── Commands
├── PostProcessing                CanvasLayer 5
│   └── CharcoalPostRect
└── UI                            CanvasLayer 10，hud.tscn
    ├── HudRoot                   游戏操作与弹窗
    └── StoryInterlude            新局开场、清晨和结局前的短过场
```

[ShelterMain](../scripts/main/shelter_main.gd) 装配常驻节点，保留 `enter_night_scavenge`、`complete_night_evacuation`、`reload_from_save` 等接口。`nav_graph`、`build_slot_manager`、`room_fog_manager` 等属性从当前区域读取。跨区域保留角色或物品的稳定 ID，换区后再查节点。建造槽只在住宅有效，迷雾管理器只在探索时有效。

[GameFlow](../scripts/flow/game_flow.gd) 负责启动、时钟推进和场景切换。[WorldRoot](../scripts/world/world_root.gd) 管理可玩区域的实例。`main.tscn` 内已放入一份住宅，首次启动复用它，后续切换由 `WorldRoot` 的两个 `PackedScene` 属性实例化。要长期改变住宅内容，请编辑 `shelter.tscn`。只覆盖主场景中首份住宅的属性，重建后会丢失这些覆盖。

| 时机 | 调用和先后顺序 |
| --- | --- |
| 启动 | `GameFlow.start` 读取选定存档或初始化新局，连接常驻 UI、输入和状态信号。有有效的 `night_resume` 时直接恢复探索区，其余情况由 `_enter_shelter` 填充住宅。 |
| 确认出发 | `enter_night_scavenge` 检查地点和背包，记录全队在住宅中的位置，`_leave_area` 卸下旧区，`begin_night_scavenge_session` 接收分工和背包，`enter_exploration` 建立夜间区域。 |
| 夜间续玩 | 进入探索后的第一帧、之后每 5 秒以及收到关窗或应用暂停通知时，`GameFlow.save_night_progress` 将探索状态与本局数据写入同一个存档。Web 版还会在失去焦点时保存。 |
| 主动撤离、强制天亮、外出者死亡 | `finish_exploration` 在旧导航图仍有效时取得死亡楼层与横坐标。卸下旧区，调用对应结算，再统一进入住宅并显示清晨报告或结局。 |
| 全员留守 | `confirm_overnight` 中断正在执行的任务，结算后刷新天气、设施和清晨报告，复用当前住宅。 |
| 读档或重新开始 | 有效的 `RunState` 交给 `rebuild_world_from_run_state`，退出当前区域后按启动时的规则恢复探索区或住宅。读档失败会保留当前世界。 |

**退出的顺序很重要。** `_leave_area` 先中断任务，关闭弹窗、归还未确认的物资，取消建造，清掉投影气泡、人物卡、声波、提示和镜头拖动。`WorldRoot.leave_area` 同步移出旧子树，再调用 `queue_free()` 延迟释放。区域在 `_exit_tree` 解除全局信号订阅。`GameState.reset_scene_registries(false)` 清空现场注册表，同时暂留夜间背包、分工和计数以供结算。切换期间 `_transitioning` 阻止重入。

### 失序战役

[OutbreakState](../scripts/outbreak/outbreak_state.gd) 只在新战役中创建。常驻的 `GameFlow` 根据战役类型连接警报、人物受伤和 [顶部按钮](../scripts/ui/outbreak_strip.gd)。`PlayerCommands` 让键盘和触屏调用同一组指令。住宅和外出区域各自持有 [OutbreakResponse](../scripts/outbreak/outbreak_response.gd)，负责闹钟的位置、响铃次数以及推开后的恢复时间。

| 机制 | 实现与可调参数 |
| --- | --- |
| 街上听见的动静 | [StreetNoise](../scripts/outbreak/street_noise.gd) 只累计强度，随安静时间衰减。第一天 08:15 前留给住户准备，安静时到 10:50 也会有人上门。 |
| 住宅巡查 | [ShelterWatch](../scripts/outbreak/shelter_watch.gd) 管理七秒预警、靠近、撞门、进楼、搜索和撤离。门外用街道坐标，进楼后交给房间导航。第三天起，离去后至少隔 210 游戏分钟才能再被街上的大动静引回。还在门口听见新线索时可以立即回头。两种折返共用一次机会。 |
| 搜寻与记忆 | [InfectedMemory](../scripts/outbreak/infected_memory.gd) 比较声源的强度、楼层、距离、隔门和新旧程度。视线跟丢后只保留最后看见的位置。若途中被别处响声引开，仍可返回未过期的目击点。无目标时按步行距离选未查房间，白天优先补齐楼层。 |
| 行动与视线 | [InfectedAgent](../scripts/outbreak/infected_agent.gd) 复用楼梯、竖梯、缺口和门的布局。每段移动重新检查门，能被中途关门拦住。听见同伴叫声时只知道发声位置。白天由巡查节点推进，夜间由各自的场景帧推进。 |
| 夜间地点 | [OutbreakSites](../scripts/outbreak/outbreak_sites.gd) 配置三类感染者的听力、步速、撞门间隔和九个地点的初始分布。地图预览只读取记录。[OutbreakLocal](../scripts/outbreak/outbreak_local.gd) 让其他留守人也能发出响动、逃离和受伤。 |
| 破损与值守 | [DoorIntegrity](../scripts/outbreak/door_integrity.gd) 以地点和门的组合为键。修门在完工时扣材料。提前结束当天也会由 [HomeDefense](../scripts/core/systems/home_defense.gd) 结算值守、门损和留守人员的遭遇。 |

警报期间住宅的日历按每秒 1.5 游戏分钟推进。移动、撞门和闹钟仍按模拟秒计时，暂停时一同冻结。夜间的敌人标签、镜头目标和门的碎屑遵守房间可见性。声音提示独立于画面，关闭音响不会改变判断。

### 咬伤、潜伏和尸变

- [BiteClock](../scripts/outbreak/bite_clock.gd) 以第一天零点为起点记录游戏分钟。夜间时刻可以大于 1440，凌晨五点与次日六点连续。首次咬伤后 360 分钟到期，剩余 120 和 30 分钟分别进入发热与临界阶段。重复咬伤最多提前 60 分钟，最后半小时不再缩短，也不会延长。暂停、打开对话框和退出游戏都不会偷偷推进时钟。
- [InfectionSystem](../scripts/core/systems/infection_system.gd) 处理实际扑咬、阶段变化、用药与尸变。挥空、推开和普通外伤不会传染。致命咬伤或带感染倒下会立即尸变。日间使用仓库物资，外出只能使用随身背包里的药。过夜前可在分工页救人。[回家前的决定](../scripts/ui/return_care_panel.gd) 只预留药品，确认后先把背包归库，再依次用药和处理截止次日六点的感染。清晨五点强制撤离也会保留分配机会。
- [TurnedResident](../scripts/outbreak/turned_resident.gd) 记录原住户、地点、位置、朝向、离开状态和现场进度。[TurnedResidents](../scripts/outbreak/turned_residents.gd) 在住宅里独立于街道巡查推进搜寻。队友尸变后先播放 3.2 秒的起身动作，再按房间、听觉和视线行动。多人可以同时留在楼内。闹钟放到楼外后，他们能从里面撞门离开，到院外才会停止追踪。
- 拾荒期间不会在屏外模拟追捕。留守的人在过夜结算时按到期时间尸变，清晨从原来的位置开始搜楼。若是外出者在途中尸变，背包和人都留在该地点，重访时能再次遇到。末夜仍未到期的感染会带到结局照片和无尽模式。
- [尸变演练](../scripts/outbreak/turning_drill.gd) 在内存中暂存原局和镜头，复用日间流程、真实时间倍率及搜楼逻辑。重试只重建演练。手动返回、全部尸变或到达二十点都会恢复原局。演练期的自动保存和直接写档均被禁用。

### 过场和个人手记

- 新局从周远的手记《最后一单》开场。19 秒内镜头从街道移到住宅，结束后才显示搭床提示。点击「跳过」或按空格、回车、Esc 可以立即进入游戏。读取存档时直接恢复现场，已结束的战役直接显示照片墙。
- [StoryInterlude](../scripts/ui/story_interlude.gd) 和 `HudRoot` 轮流显示。过场通过 `ModalPanel` 持有一次暂停，按实际时间播放。只有开场会暂时接管镜头。播放完成或跳过时发出 `finished`，换区、读档、卸载时仅执行 `close_panel()` 归还镜头和暂停，避免触发上一局的提示或结局。
- 一般清晨先读报告，继续后显示日期和室温。外出者身亡时先播放个人追忆，同一天遇到寒潮会接着提示供暖。北桥通车或全员遇难时先播短过场，再进入照片墙，过夜暂停一直保留到选择新局或无尽模式。照片显影过程也可跳过。
- [VisitorEvents](../scripts/core/systems/visitor_events.gd) 在选择成功后把具体经历写给当事人。外出帮忙由实际返回者记录。回礼记录中的 `source_event_id` 和 `helped_by` 对应原请求和捐赠者。旧档没有来源时仍能领取物资。人物 `history` 按事件和结果记下首次发生的日期，手记超过 18 条后结局仍能引用这些经历。不同人物的文字见 [resident_voice.gd](../scripts/life/resident_voice.gd)。

## 世界、角色和交互物体

[GameplayArea](../scripts/world/gameplay_area.gd) 为每个区域持有独立的 `NavGraph`，共享幸存者、门、容器、瓦砾、藏身处和掉落物的生成与恢复。

- [ShelterArea](../scripts/world/shelter_area.gd) 创建住宅导航，初始化工作台与前门，恢复墙洞、设施、在世成员和外出帮忙状态。`BuildSlotManager` 管理槽位、摆放、工地和建成后的设施实例。
- [ExplorationArea](../scripts/world/exploration_area.gd) 先应用地点楼层与实际门锁状态，再建立导航和可交互物，恢复掉落背包和撤离点。外出者就位后初始化 `RoomFogManager`，最后按地点记录生成 NPC。门解锁后更新对应导航边。
- [cutaway.tscn](../scenes/world/cutaway.tscn) 由 `ShelterBuilder` 协调。[building](../scripts/world/building/) 中的 `rooms.gd`、`structure.gd`、`exterior.gd` 分别构建房间、结构连接和室外部分。`WinterDistrict` 保留远景。室内灯、窗光和路灯各有可编辑场景，实例的颜色和位置取自布局。`environment.tscn` 保存昼夜环境，寒潮使用白天环境的副本。炭笔后处理位于 HUD 之下。灯光晕纹理 `lamp_halo.png` 保留原有无损导入且不生成 mipmap，关闭了编辑器首次用于 3D 时的自动压缩转换。
- [NavGraph](../scripts/navigation/nav_graph.gd) 为同层点连边，按楼梯、竖梯和门锁信息连接或切断路径。房间几何、行走边界和视野判定共享地点坐标。移动楼梯或门后要同时验证玩家和 NPC 的通行。

### 人物、日常与地形

- 白天点击人物选中，点另一人头旁的「…」邀请交谈。两人空闲时发起者会沿可走路径靠近，转身对话。若一方心情低于 45，完整交谈可让状态较差的一方恢复 3 点心情，每人每天一次。中断交谈不加分。点人物卡片的「手记」查看背景和最近 18 条记录，阅读后未读标志清除。
- [ShelterLife](../scripts/life/shelter_life.gd) 在白天时钟推进时安排空闲活动。玩家指令优先，活动只取消自己发起的行走。进入探索、结算过夜和卸载场景前会结束活动。手记、未读状态和最近一次获得安慰的日期随存档恢复。
- [ActorOverlay](../scripts/ui/actor_overlay.gd) 将头部投影成想法、对白和交谈入口。位置来自骨骼修改完成后的头部坐标。角色选择和交谈都由镜头的点击释放事件转发。操作结果显示在左下角，暂停弹窗期间隐藏对白。
- 夜间单击地面低姿移动，双击奔跑。选择「西货场宿舍」后，点击西侧卸货台尽头的柜子，角色会翻上高台、跳过缺口。点街口返回时会反向跨越并跳下。途中改点目的地会先完成当前翻越或跳跃。
- 卸货台由地点数据中的 `walkway` 定义，第一层各段的端点按横坐标递增。外景据此放置台板，导航据此将平路分成普通路面、断口和高差。点击缺口时会取最近的落点。旧档恢复会为已到访且未搜索新柜子的玩家补齐其中的物资。
- [TraversalGeometry](../scripts/visual/traversal_geometry.gd) 定义踏步、横档、通道深度和楼板开口。[TraversalPose](../scripts/visual/traversal_pose.gd) 按当前路段、层高和移动方向求出骨骼位置。现有角色按 3.2 米层高标定。新骨架或不同规格的梯子需要复查腕部支撑点、膝盖和落脚高度。
- `C` 或 `F2` 开关炭笔效果。纸上长线条跟随场景，短笔触分区以每秒 6 至 7 次变化。窗光与地面投影由窗户坐标控制。[住宅细节](../scripts/world/building/shelter_details.gd) 管理窗上凝露、漏水、衣物和日期刻痕。低温呼气以头部为起点。

### 编辑器预览与正式数据

`ShelterWorld` 的 `@tool` 预览与运行时共用建筑生成代码。从 `Preview Location` 选择 `shelter` 或 `LOCATION_ORDER` 注册的九个夜间地点之一后，点击检查器里的「刷新建筑预览」可重新读取布局。单独打开 `cutaway.tscn` 适合看建筑。区域场景额外通过 `preview_built` 让 [PropLayout](../scripts/world/prop_layout.gd) 生成门、容器、留言板和出口等预览，`Interactables` 的导出属性可替换这些场景。

预览显示初始布局，不启动 AI、读取玩家进度或写入存档。临时网格、`LayoutPreview` 和挂点生成的 GLB 没有场景 `owner`，保存时不会写回 `.tscn`。刷新只移除生成的内容。要保存手工制作的内容，可在原场景里添加有归属的节点，或编辑对应的子场景。运行时地点始终取自本次出发选择。

### 模型和动作

- 平地行走和奔跑按实际位移推进动画，左右脚在每个循环的起点和中点触地。若改变 [Blender 步幅](../tools/blender/generate_characters.py)，请同步调整 [角色适配器](../scripts/visual/character_rig_adapter.gd) 的 `WALK_CYCLE` 与 `RUN_CYCLE` 并重新导出模型。低姿行走和翻越使用 [骨骼接触求解](../scripts/visual/traversal_pose.gd)。脚步声跟随落脚，夜间 NPC 听到的移动噪音由游戏逻辑单独计算。
- [survivor.tscn](../scenes/characters/survivor.tscn) 与 [night_npc.tscn](../scenes/characters/night_npc.tscn) 将行为脚本留在根节点，`Visual/RigRoot/RigAdapter` 挂载角色模型。`CharacterRigAdapter` 从导入资源中识别骨架、`AnimationPlayer` 和现有动画。角色朝向、选择圈、补光与降级显示由视觉子树负责。
- [ModelMount](../scripts/visual/model_mount.gd) 通过 `model_path` 软引用 GLB。`ModelLibrary` 复用模型和材质处理。替换模型只卸下挂点自己加载的实例，手工放置的标记保留。角色、门和设施继续采用各自已有的缺失资源处理。固定陈设可使用 `load_on_ready`，依赖人物或物品配置的模型留在初始化阶段加载。
- [InteractableBase](../scripts/interactables/interactable_base.gd) 用 `InteractionPoint` 的世界 X 坐标确定站位，限制在物体所在楼层的可走范围，并投影到 `PLAY_Z`。`BubbleAnchor` 决定交互提示位置。内门另有 `RightInteractionPoint` 和 `Visual/DoorHingePivot`，分别调整另一侧站位和门轴。将工作台、前门或到达点移到另一层时，楼层由最近地面确定。

## 输入、运行状态与存档

```text
相机地面点击 / 键盘 / HUD 指令
    → PlayerCommands → SurvivorAgent、交互物或 BuildSlotManager
    → GameState 和对应的规则模块 → RunState
    → 状态信号 → 当前世界、HUD、环境与音频

过夜界面的确认信号 → GameFlow → GameState → OvernightSettlement
    → 清晨状态与报告 → SaveManager → JSON
```

[PlayerCommands](../scripts/flow/player_commands.gd) 处理地面移动、气泡操作、制作、撤离和快捷键。`ShelterMain._unhandled_key_input` 将 UI 尚未消费的按键交给命令脚本。

[ShelterCamera](../scripts/camera/shelter_camera.gd) 负责投影、平移、缩放及跟随。将指针放在运行中的游戏画面上操作。

- **平移**　触控板双指左右滑动可以横向查看房间。按住拖动、WASD 和方向键仍可自由平移。主动平移会解除角色跟随，按 `F` 或空格可恢复。
- **缩放**　触控板双指上下滚动、张开或合拢，鼠标滚轮或按住 `=` / `-` 都可以缩放。`Z` 在远景和近景之间切换。缩放保留跟随目标。
- **界面交互**　背包等暂停弹窗会拦截镜头输入。音频设置、角色详情和门的动作菜单在各自区域内接收手势，画面其他区域仍可操作。点击前门访客提示时，镜头按场景中实际门的位置取景，保留当前缩放距离。

Godot 4.7 在 macOS 上将捏合和滚动分别作为 `InputEventMagnifyGesture` 与 `InputEventPanGesture` 传入。滚动起始的少量位移先累积，达到阈值后按主方向锁定为平移或缩放。横向位移沿用鼠标拖动的屏幕坐标换算和场景边界。收到零位移、停顿 0.15 秒、开始捏合、打开暂停弹窗或切换区域时解除方向锁定。编辑器嵌入运行时相同事件可能重复送达，镜头在同帧内合并连续相同的增量，下一帧继续响应。

**全局只有两个 Autoload。** [GameState](../scripts/core/game_state.gd) 的脚本类型是 `GameSession`。它持有一份 `RunState`，管理时钟、模式、暂停计数、选中角色、现场对象注册表、夜间临时数据与信号。[AudioManager](../scripts/core/audio_manager.gd) 控制音频、总线及独立设置文件。下列模块位于 [scripts/core/systems](../scripts/core/systems/)，使用当前会话，读档时随会话访问新进度。

| 模块 | 职责 |
| --- | --- |
| `SurvivalSystem` | 白天生存量变化、物品使用、过夜休息和温度影响 |
| `FacilitySystem` | 暖炉燃料、集水、收音机和过夜设施消耗 |
| `CommunityProjects` | 菜架和酸菜缸的进度、收获和阅报效果。用存档中的绝对游戏分钟 `ready_at` 计时，跨夜继续。若夜间成熟，收取提示显示次日 06:00。 |
| `CountyErrands` | 在背包副本里先演算消耗和收获，确认成功后才更新格位、手记和心情。供暖持续生效，回礼在次日防卫结算后入库。 |
| `VisitorEvents` | 访客时间表、开门响应、交易、招募、赠予和外出帮忙 |
| `ExpeditionInventory` | 夜间背包与容器之间的转移、装备选择和同步 |
| `HomeDefense` | 根据留守分工和住宅防护情况结算袭击 |
| `OvernightSettlement` | 分别处理全员留守、回家和外出死亡，统一完成留守人员、温度、设施、防卫、次日安排及报告 |

过夜规则对结算顺序敏感。`OvernightSettlement._settle_home` 汇总结果后，`GameSession._start_dawn` 检查结局、清理夜间数据并按调用参数自动存档。清晨界面继续后才由 `finish_morning_transition` 恢复日间流程。

### 从夜行图到街坊回访

1. [夜行图](../scripts/ui/overnight/map_canvas.gd) 同时显示九处标记和家属院。标记使用 `map_pos`、`map_icon` 和窄屏短名 `map_label`。选中地点时卡片移到列表首位，未处理留言所需的物资排到整备页前面。物资由玩家自行装入背包。
2. [CountyLetter](../scripts/interactables/county_letter.gd) 按地点生成橙色信封，须走到交互点才能读。选择「稍后再说」保留信封。确认选择后撤掉场景中的信封，发出 `letter_resolved` 并立即保存夜间进度。
3. `visited_locations[地点 ID].letter` 仅保存 `choice`、`day` 和 `reported`。读档时从配置重新获取奖励，已发回礼不会重复结算。清晨回礼不占访客名额。
4. 食堂、锅炉房、文化宫和菜市场的特定选择可引出回访。当日常规来客离开或处理完之后，14:30 至 19:50 之间最多再安排一位街坊。按留言日期从早到晚处理，未应门的请求可顺延。菜架增产与传阅旧书的长期效果从人物经历恢复。
5. 结局按夜晚顺序回顾留言。食堂的 `deliver` 和 `share` 分别影响周远通车后的去向。旧存档沿用原有角色和地点 ID，`ceasefire_target_day` 继续表示需要度过的夜数。

### 数据边界

1. [config](../scripts/config/) 放置物品、配方、人物初值、天气相关常量、访客事件及地图定义。每次 `get_location` 都从对应的 `definition()` 取得新字典，避免跨周目污染。
2. [RunState](../scripts/core/run_state.gd) 保存日期、队伍、库存、日间住宅、设施、事件、天气、战役结果及地点进度。门、容器与瓦砾操作按地点 ID 选择住宅或探索记录。住宅使用空 ID。`visited_locations` 指向本局 [LocationProgress](../scripts/core/location_progress.gd) 的快照，按地点和物体 ID 保存锁、门、搜刮结果、剩余库存、NPC 状态及掉落物。选图仅查询摘要，预览地图不会创建探访记录。
3. [RunStateCodec](../scripts/core/run_state_codec.gd) 负责字典编码与旧字段缺失时的恢复。维持 v4 格式及早期档案默认值。缺少 `shelter_floors` 的旧档按两层住宅处理，只补新楼层的默认门与未搜物资。旧人名、地名在读入手记和报告时转换。存档保存数据，不保存场景节点、摄像机引用、弹窗或实时寻路对象。
4. [SaveManager](../scripts/core/save_manager.gd) 读写 JSON，无感染者版使用 `user://this_plague_of_ours_save.json`，尸变版使用 `user://beiling_turning_save.json`。新版存档不存在时，从旧版「失序」的 `user://beiling_outbreak_save.json` 单向导入，原文件保持不变。先写临时文件，再替换旧记录。显式指定的测试路径继续独立工作。在 Web 版中由 Godot 的 `user://` 存储与浏览器持久化机制配合。`ShelterMain.active_save_path` 同时影响引导读档、HUD 存档按钮以及流程自动保存。`AudioManager.settings_path` 用于音量与静音设置的自动保存。

「失序」在住宅内也约每五秒保存一次。关窗、应用暂停及网页失焦会请求保存。实际被咬和用药也会触发保存。住宅快照包含警报阶段、折返机会、已查房间、声源、门损、藏身处、闹钟、每位队友的感染期限、尸变动作和扑咬进度。制作中预付的材料只退回用于存盘的副本，当前场景继续工作。读档会取消未完成的动作，材料可重新使用。常规版仍读写原有 v4 数据。

夜间快照将出发时带入的物资与背包当前格位分开记录，读档不会再次扣除库存。角色在住宅中的位置仍归各自的生存状态管理。探索区单独恢复拾荒者、已探索房间、巡逻人物及躲藏状态。读档会结束旧指令，在楼梯、竖梯或跨越缺口的途中退出时，角色落在最近的可站立位置。次日结算调用 `prepare_for_new_day` 清除夜间快照。旧档缺少该字段时继续从住宅开始。

## UI 组织与输入拦截

`UI/HudRoot` 中，世界投影、动作选单、建造徽标、人物对白和系统通知位于日夜栏、角色切换和右上角控件下方，`ModalsRoot` 管理弹窗。日间 [day_hud.tscn](../scenes/ui/day_hud.tscn) 与夜间 [night_hud.tscn](../scenes/ui/night_hud.tscn) 共用 `time_strip.tscn`，各自保留操作按钮。独立打开弹窗场景便于编辑默认隐藏的内容。

- [chalk_theme.tres](../scenes/ui/chalk_theme.tres) 保存随项目发布的中文字体、文字层级和控件状态。场景与动态创建的控件通过 `theme_type_variation` 选择样式。自绘文字用 `get_theme_font_size("font_size", "Caption")` 等方式取相应字号。由场景主题加载字体，可避免首次导入前读取不存在的字体缓存。
- 全平台使用横屏。原生移动端在 [project.godot](../project.godot) 中使用 `SCREEN_SENSOR_LANDSCAPE`，支持左右两个横屏方向。桌面默认逻辑尺寸为 1280×720。[ShelterMain](../scripts/main/shelter_main.gd) 配合 `canvas_items` 和 `keep_height` 让宽屏显示更多左右场景，较窄窗口扩展高度至 4:3，再窄时上下留黑边。相机投影、HUD 和输入共用视口坐标。
- 小屏以 860×480 为逻辑尺寸下限。Web 端按浏览器 CSS 像素计算，原生移动端按屏幕缩放系数换算。高度不足 620 时，日夜操作按钮并排，菜单分行，手记居中。高度不足 570 时，人物卡收起副标题，给一楼交互图标留出空间。
- [Web 模板](../web/index_shell.html) 在触屏设备竖屏时显示旋转提示并阻断画布输入。资源可以继续加载，启动错误优先显示。`ShelterMain` 监听浏览器窗口变化并读取 `window.gameRequiresRotation`，让过场和游戏一起暂停。转回横屏只释放转屏产生的暂停，保留原有倍速、手动暂停和弹窗。仅改变黑边高度时，Godot 的视口尺寸可能不变，因此 Web 端直接监听浏览器的 `resize`。
- 正文 `Body`、短标题 `Headline` 和常规按钮使用 16，注释 `Caption` 和小按钮使用 14。分区、紧凑弹窗、大面板和过场标题依次使用 `SectionTitle` 18、`CompactTitle` 22、`PanelTitle` 26、`StoryTitle` 44。时间、频率和库存数量用 `Numerals` 系列，日期中的「天」「夜」保留汉字原宽。
- [ChalkIcons](../scripts/ui/chalk_icons.gd) 处理字体回退、图标、纸纹和颜色。确认、返回、菜单和行内操作分别用 `AccentButton`、`PaperButton`、`UtilityButton`、`DarkButton`。用 `make_note` 标注晨报和访客结果，用 [DateStamp](../scenes/ui/components/date_stamp.tscn) 显示广播与过夜日期。灰蓝提示寒冷，红色提示危险，灰绿提示好转，橙色标记选择与主要操作。
- [ModalShell](../scripts/ui/components/modal_shell.gd) 结合视口、边距和尺寸上下限调整布局。仓库、制作和交易等双栏面板保持左右排列，长列表在容器内滚动，主要操作留在滚动区域外。整备背包时保留仓库滚动位置，重新进入整备页时复位。
- [ModalPanel](../scripts/ui/components/modal_panel.gd) 让普通弹窗只申请和释放一次暂停。可在检查器的 `Transient Lists` 指定弹窗关闭时应清空的列表，手工放置的子节点会保留。音频设置沿用 `pause_world = false`。过夜与结局使用流程暂停标记。增加弹窗时在 `ModalsRoot` 中实例化，同时检查 `ShelterHud.close_non_overnight_modals`、快捷键返回和背景输入拦截。
- [overnight_panel.tscn](../scenes/ui/overnight_panel.tscn) 负责阶段和确认、返回操作。[overnight](../scenes/ui/overnight/) 下的 `assignment`、`city_map`、`packing`、`morning_report` 分别管理分工、地图、装包和报告。备选物品会暂时从仓库扣除。返回或取消时归还，确认出发时先复制背包并清空临时包，再发出出发信号，防止关闭界面时重复归还。
- [components](../scenes/ui/components/) 中的物品行、物品格和背包格提供可继承的布局。门的动作选项、结局照片和每人的经历卡片也可单独编辑。按库存、人数和阶段决定实例数量。[DynamicControls](../scripts/ui/components/dynamic_controls.gd) 在同帧刷新时先移除旧控件，再排队释放，避免重复命中。[projected_bubble.gd](../scripts/ui/components/projected_bubble.gd) 负责将世界锚点投影到屏幕，图标、轮廓、音波和进度等按当前状态绘制。

## 扩展时的落点

### 增加探索地点或住宅楼层

1. 参照 [boiler_house.gd](../scripts/config/locations/boiler_house.gd)，用 [site_plan.gd](../scripts/config/locations/site_plan.gd) 从西到东逐层添加房间和楼梯。也可参考 [abandoned_house.gd](../scripts/config/locations/abandoned_house.gd) 直接给出布局字典。在 [ScavengeLocationDatabase](../scripts/config/scavenge_location_database.gd) 的 `_MAPS` 和 `LOCATION_ORDER` 注册同一个 ID。保留 `@tool` 与 `static func definition()`，以便预览和正式运行共享数据。
2. 先确定 `floor_levels`、`floor_x_bounds`、`room_bays`、`partition_walls`、`stairs` 和 `ladders`。再设置外部区域、入口、灯光、交互物、NPC、镜头边界和地图坐标。旧存档依赖稳定 ID，修改已有 ID 时需提供迁移。
3. 在区域场景预览建筑，再从主场景实测楼层连接、门锁与迷雾、往返撤离、再次进入和读档。地图选择要能展示新地点，未访问时不能写入探访记录。
4. 日间居民楼从 `ShelterLayoutConfig`、`shelter.tscn` 和 `BuildSlotManager` 开始。当前住宅外壳、屋顶、切面、部分线缆与陈设仍按现有住宅制作。改变层数或跨度时一并调整 `building/structure.gd`、`rooms.gd`、`exterior.gd`、固定陈设、日间导航与相机范围。
5. 在 [CountyStories](../scripts/config/county_stories.gd) 配置留言与选项。地点、交互物、留言选项和回访都要使用跨版本稳定的 ID。用三种横屏尺寸复查标记命中范围和文字间距。

### 新角色、规则和演出

- **同伴与新 NPC** 可从角色子场景和 [entities](../scripts/entities/) 的行为代码开始，保持决策、行走和视觉表现分离。由区域决定生成时机，玩家指令仍经 `PlayerCommands` 转发。
- **新的个人生存指标** 先在 `SurvivorSurvivalState` 补初始值、读写和旧档默认值，再接入 `SurvivalSystem` 的白天推进和过夜结算。需要跨天保存的公共设施或事件状态放入 `RunState` 与对应编码逻辑。
- **固定改造和交互动画** 可在交互物或住宅子场景内添加有归属的标记、可动部件与 `AnimationPlayer`，把轨道绑定到固定节点。模型会被替换，避免让持久轨道依赖临时导入子节点。
- **连续事件和实时过场** 可从 `DayEventDatabase`、`VisitorEvents`、区域节点和 `GameFlow` 的进入、退出时机接入。若演出占用镜头、输入或暂停，退出区域和中断时都要归还。日夜 HUD 可以独立调整。

## 运行验证

在仓库根目录运行 `./tools/check_godot.sh` 可以一次完成资源导入、编辑器预览、冒烟测试、镜头输入测试、两种战役各 100 轮换区的生命周期测试，以及动作、居民日常、县城玩法、六日和十二日生存、存档恢复与三种横屏布局检查。脚本同时检查退出状态、错误日志和汇总，防止脚本异常被成功退出码掩盖。可用环境变量 `GODOT` 指定可执行文件。

也可逐项运行。下例是 macOS 安装路径，其他环境可将 `GODOT` 指向对应的 Godot 4.7 可执行文件。干净检出先导入资源。

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . res://tests/smoke_test.tscn
for test in county_life_test county_routes_test county_letters_test county_campaign_test; do
  "$GODOT" --headless --path . --fixed-fps 60 "res://tests/$test.tscn"
done
"$GODOT" --headless --path . --fixed-fps 60 res://tests/county_campaign_test.tscn -- --standard
"$GODOT" --headless --path . --fixed-fps 60 res://tests/camera_input_test.tscn
"$GODOT" --headless --path . --fixed-fps 30 res://tests/visual_check.tscn -- 844 390
"$GODOT" --headless --path . --fixed-fps 60 res://tests/night_resume_test.tscn
"$GODOT" --headless --path . res://tests/scene_lifecycle_test.tscn -- --stress
"$GODOT" --headless --path . --editor --quit-after 900 \
  res://tests/editor_preview_test.tscn -- --check-previews
```

- [冒烟测试](../tests/smoke_test.gd) 保留原有功能断言，覆盖主要玩法、结算、存读档、资源和音频。运行时测试使用独立的进度和设置写入路径。添加测试时，在主场景入树前指定 `active_save_path`，按需设置 `ShelterMain.skip_autoload_on_boot`。直接调用保存接口时显式传入测试路径。
- [镜头输入测试](../tests/camera_input_test.gd) 通过输入系统和视口注入按键、滚轮和触控板手势，检查日夜往返、平移边界、方向锁定、跟随、弹窗拦截、缩放范围和画面实际位移。
- [生命周期测试](../tests/scene_lifecycle_test.gd) 检查连续替换、同帧 UI 更新、物资守恒、场景销毁、信号计数、旧节点弱引用、模型降级、前门取景和可编辑标记。
- [编辑器预览测试](../tests/editor_preview_test.gd) 在无窗口编辑器中依次实例化正式场景，切换全部地点并检查 GLB 挂点、房间、交互物与手工节点。需要看到 `Editor previews` 汇总且失败数为零，防止把超时退出当作成功。

- [人物动作测试](../tests/traversal_pose_test.gd) 检查承重脚的滑动、步频、暂停与转身，并逐帧检查竖梯出口、上下台阶、翻越和落地时的关节与重心变化。
- [物资与设施](../tests/county_life_test.gd) 检查配方、取消退款、保温、收成与可领取时刻。[夜路](../tests/county_routes_test.gd) 在九个地点逐一验证双向路径、搜刮、存档、回家、重访与信封交互。原生渲染时可在 `--` 后传入空目录的绝对路径保存地点截图。
- [留言测试](../tests/county_letters_test.gd) 覆盖背包空间不足、消耗、次日回礼和重复读取。[完整战役测试](../tests/county_campaign_test.gd) 从初始库存出发，逐步推进昼夜并逐日读档，验证两人度过寒潮后进入通车结局。默认走六日短局，传入 `--standard` 改走十二日标准局，覆盖全部九个地点和三次回访。
- [居民日常测试](../tests/life_test.gd) 覆盖自主活动、交谈和安慰次数、打断、进食、手记与读档。
- [过场测试](../tests/story_interlude_test.gd) 检查新局、跳过、暂停归还、连续事件、旧进度恢复和无尽模式。[个人故事测试](../tests/personal_story_test.gd) 检查选择归属、换人收礼、旧档、手记滚动和结局。测试也可以调用 `main.shelter_hud.story.skip()` 跳过一段演出。
- [场景联动检查](../tests/field_check.gd) 验证点击人物、跨楼层交谈、床与炉灶反馈、改道和柜子迁移。在有图形环境时执行 `"$GODOT" --fixed-fps 30 res://tests/field_check.tscn -- "$(mktemp -d)"` 可同时生成近景截图。

失序版的换区压力测试会在巡查者尚未离开时销毁住宅，核对下一场景的信号订阅与节点数量，并通过弱引用检查旧的巡查者、尸变队友、记忆、闹钟及房间对象是否释放。

[感染测试](../tests/infection_test.gd) 覆盖跨日潜伏、夜间拾荒、沉默搜楼、连续咬伤、临界读档、诱离、药物分配、旧存档迁移和演练隔离。[界面测试](../tests/infection_view_test.gd) 覆盖鼠标、快捷键、触屏、照片墙与无尽模式。[尸变回放](../tests/turning_replay.gd) 用日常指令连续播放第一次受伤、潜伏、二楼尸变、听声撞门和第二次咬伤。

[听觉、视线与寻路](../tests/infected_test.gd)、[白天搜楼](../tests/shelter_watch_test.gd)、[存档及外出](../tests/outbreak_test.gd)、[触屏和镜头](../tests/outbreak_view_test.gd)、[生存全程](../tests/outbreak_campaign_test.gd) 都随检查脚本运行。[第一天的连续回放](../tests/outbreak_replay.gd) 跳过开场，把日历置于 10:44。接着用正常帧循环、按键和移动指令验证住户躲藏、楼门倒下、到二楼检查闹钟、继续上三楼和退出单元。加上 `-- --trace` 可逐秒打印坐标和搜寻目标。有图形环境时可直接录制带游戏原声的 AVI。

```sh
replay="$(mktemp -d)"
"$GODOT" --path . --resolution 1280x720 --fixed-fps 24 --disable-vsync --write-movie "$replay/day.avi" res://tests/outbreak_replay.tscn
"$GODOT" --path . --resolution 1280x720 --fixed-fps 24 --disable-vsync --write-movie "$replay/turning.avi" res://tests/turning_replay.tscn
```

有图形环境时用[画面检查](../tests/visual_check.gd)生成截图。输出目录须为空，建议重复检查 1280×720、1024×768、1536×720 和 960×540。脚本检查可见性、弹窗边界、文字最小字号、日夜按钮布局、地图点选，以及厂职工医院观察门缝前后的 NPC 可见性。画面细节还需与基线截图对照。

```sh
screens="$(mktemp -d)"
"$GODOT" --path . --resolution 1280x720 --audio-driver Dummy --fixed-fps 30 \
  res://tests/visual_check.tscn -- "$screens"
```

安装匹配的 Web 导出模板后，可沿用现有 `Web` 预设。用独立浏览器配置或测试端口验证鼠标、键盘、触屏、装包、撤离和刷新后的进度恢复。模拟触屏时，从 390×844 竖屏启动，转至 844×390 检查开场。分别在两倍速和仓库打开时往返转屏，确认提示期间时钟停止，转回后倍速或弹窗保持原状。桌面窄窗口应保持横向画面，无旋转提示。测试场景与文档由预设排除。

```sh
web_dir="$(mktemp -d)"
"$GODOT" --headless --path . --export-release Web "$web_dir/index.html"
python3 -m http.server 8080 --bind 127.0.0.1 --directory "$web_dir"
```

### 单独打包 Mac 试玩版

在 macOS 安装匹配的 Godot 模板后，运行 [`./tools/build_outbreak_macos.sh`](../tools/build_outbreak_macos.sh)。脚本取当前提交的游戏文件，未提交的工作区修改不参与打包。它在临时副本里指定独立名称和应用标识，每次在 `build/turning` 下新建输出目录，保留之前的包。目录中有通用架构应用、压缩包、提交号和导出日志。本机签名仅用于试玩，未做 Apple 公证。

## 自动发布

推送到 `main` 后，[Publish game](../.github/workflows/publish.yml) 使用 Godot 4.7.2 运行测试并导出网页和 APK。构建完成时，只有仍指向 `main` 最新提交的构建才会部署到 GitHub Pages 并发布 Android 版本。也可以在 [Actions](https://github.com/cfngc4594/this-plague-of-ours/actions/workflows/publish.yml) 中选择 `main` 手动构建。

「失序」使用独立 Android 包名 `io.github.cfngc4594.thisplagueofours.outbreak`，可以与无感染者版并存。Android 导出预设生成未签名的 APK。独立的签名任务从仅允许 `main` 部署的 `android-release` 环境读取 `ANDROID_KEYSTORE_BASE64`（Base64 编码的 PKCS#12 密钥库，别名 `release`）和 `ANDROID_KEYSTORE_PASSWORD`。请单独备份密钥库和密码，勿提交到仓库。

工作流用运行编号作为 Android 版本号，发布标签为 `android-<编号>`。为保证覆盖安装，请沿用原包名和签名密钥，并在更换工作流时确保版本号继续递增。
