# 3D 美术资产与骨骼动画替换管线指南 (`ART_PIPELINE.md`)

本项目采用 **Visual 子树解耦 + 语义材质自动炭笔化 + Mixamo 零代码热替换** 架构。
所有运行期 `.glb` 模型位于 `assets/models/`，Blender 无头批量生成脚本位于 `tools/blender/`（已在 `export_presets.cfg` 中自动排除，不打入 Web 包）。

---

## 一、全局物理尺度与坐标系规范（1:1 写实比例）

导出 `.glb`（glTF 2.0 Binary，勾选 **+Y Up**）时请严格遵守以下规范：

| 项目 | 规范值 | 说明 |
|---|---|---|
| **角色身高** | `1.75 m` | 脚底严格归零于 `Y = 0`，头顶位于 `Y = 1.75 m` |
| **层高 / 房间进深** | `3.2 m` / `4.0 m` | 室内地板 `Y = 0.0 / 3.2 / 6.4`，后墙 `Z = -2.0`，剖面前缘 `Z = +2.0` |
| **模型原点（Anchor）** | 底部居中 `(0, 0, 0)` | 例外：门叶 `interior_door.glb` 原点在后侧铰链轴底端；武器原点在右手握柄中心；挂灯在灯泡中心 |
| **正面朝向** | Godot `+Z`（Blender `-Y`） | 设施正面、角色面部朝向 Godot `+Z`（面朝镜头/向右走旋转 `+90°`） |
| **变换与法线** | Apply Scale + 法线朝外 | 所有网格需应用缩放、法线统一朝外并包含有效 UV |
| **WebGL2 面数预算** | 道具/建筑 `< 800` 三角面；角色 `< 2,500` 三角面 | 保证 `GL Compatibility` 渲染器在浏览器中 60fps 流畅运行 |

---

## 二、标准 `.glb` 资产目录清单

### 1. 核心可建/内置设施 (`assets/models/facilities/`)
- `simple_workshop.glb` — 简易工作台（台面、台钳、工具背板、抽屉）
- `bed_facility.glb` — 简易木床（木架、床垫、枕头、褶皱被褥）
- `crude_stove.glb` — 简易炉灶（炉体、铁锅、烟囱管；炉膛使用 `Ember_Glow` 材质槽支持动态发光）
- `simple_heater.glb` — 铸铁暖炉（散热肋片、炉门、排烟管；炉膛使用 `Ember_Glow` 材质槽）
- `rainwater_collector.glb` — 雨水收集器（木支架、集水漏斗、箍桶）
- `radio_facility.glb` — 老式收音机与边桌，表盘使用 `Dial_Glow` 槽
- `sewing.glb` 与 `salvage.glb` — 脚踏缝纫机与拆件台，共用工作站的制作面板
- `planter.glb` 与 `leaves.glb` — 两层菜架与独立菜苗。由 `CommunityFacility` 按生长进度调整菜苗高度
- `crock.glb` 与 `reading.glb` — 酸菜缸与阅报角

### 2. 交互物、武器与室内装饰 (`assets/models/props/`)
- `scavenge_cabinet.glb` / `medicine_cabinet.glb` — 破旧木柜与诊所药柜（含可动子节点 `DoorL`、`DoorR` 及锁具 `LockVisual`）
- `rubble_pile.glb` — 碎砖断木废墟堆
- `interior_door.glb` / `padlock_bar.glb` — 内室木门叶与铁锁扣
- `wall_breach_hole.glb` / `wall_breach_boards.glb` — 外墙破损砖洞与钉板封堵木板
- `hiding_alcove.glb` — 暗影潜行壁龛框
- `loot_bundle.glb` — 地面拾荒补给包
- `exit_signpost.glb` — 夜间撤离路标与沙袋
- `weapon_shovel.glb` / `weapon_crowbar.glb` / `weapon_knife.glb` — 近战武器（自动挂载至右手 `BoneAttachment3D`）
- `prop_radiator.glb` / `prop_broken_sofa.glb` / `prop_wood_table_chair.glb` / `prop_empty_crates.glb` / `prop_tilted_frame.glb` / `prop_floor_clutter.glb` — 室内纯装饰低模摆设

### 3. 建筑结构与室外剪影 (`assets/models/architecture/`)
- `staircase_wood.glb` — `3.2m × 3.2m` 斜向木楼梯与扶手护栏
- `ladder_wood_metal.glb` — `3.2m` 层高金属竖梯与井口框
- `window_frame.glb` — 带窗棂与斜钉木板的旧窗户（玻璃槽 `Window_Glass`）
- `door_frame.glb` — 隔断木门框与门套
- `hanging_lamp.glb` — 垂吊电线与铁罩吊灯（灯泡槽 `Bulb_Glow`）
- `shelter_attic_roof.glb` — 双坡阁楼屋顶，供有坡顶的街区建筑使用
- `unit_entrance.glb`、`walkup.glb` 和 `balcony.glb` — 三号楼凹进的单元门、旧窗和封阳台。楼层和积雪平屋顶由 [建筑脚本](../../scripts/world/building/factory_housing.gd) 与结构脚本拼接
- `scooter.glb` 与 `heat_main.glb` — 单元门前的外卖电动车、院外架空供暖管
- `exterior_ruin_building.glb` / `exterior_ruin_tall.glb` — 远景战火废墟楼体剪影
- `exterior_utility_pole.glb` / `exterior_dead_tree.glb` / `exterior_pine_tree.glb` / `exterior_yard_fence.glb` / `exterior_streetlamp.glb` — 歪斜电线杆、枯树、冬日松柏、残破院墙栅栏、夜街路灯

### 4. 骨骼角色模型 (`assets/models/characters/`)
- `survivor_pavle.glb` — 周远，黄色头盔和带反光条的骑手外套，夜间背上保温箱
- `survivor_katia.glb` — 林岚，扎起的头发和深色棉衣
- `survivor_bruno.glb` — 马师傅，穿着食堂围裙的第三位可招募住户
- `npc_squatter.glb` — 夜晚警惕占屋者
- `npc_raider.glb` — 夜晚武装掠夺者
- `visitor_trader.glb` — 庇护所前门流浪商人/访客
- `infected_listener.glb`、`infected_runner.glb`、`infected_heavy.glb` — 探听者、疾行者和撞门者。分别穿着旧棉衣、红夹克和工装。共用住户的骨架接口，另有侧耳听、蓄力和失衡动作。

- `turned_pavle.glb`、`turned_katia.glb`、`turned_bruno.glb` 分别沿用周远、林岚和马师傅的面貌与衣服。尸变动作 `Turn` 从捂住伤处、屈膝到站起转头，共 3.2 秒。六个感染者模型都有 `Bite` 动作。游戏用模拟时间采样，扑咬命中前推开可打断，存档包含剩余动作时间。

从项目根目录运行以下命令可以单独重建「失序」的六个模型和配套音效。模型生成使用 Blender，音效脚本依赖 NumPy 和 SciPy。脚步、撞门、倒门和闹钟的触发点在游戏脚本中，音频文件只负责声音。

```sh
blender --background --factory-startup --python tools/blender/generate_infected.py
blender --background --factory-startup --python tools/blender/generate_turned.py
python3 tools/generate_outbreak_audio.py
python3 tools/generate_turning_audio.py
```

---

### 5. 县城外景与可动物件 (`assets/models/county/`)

- [地点配置](../../scripts/config/locations/) 中的 `fixtures` 放置锅炉、布卷、长途车、放映机、长椅、菜摊与公平秤等陈设。`signs` 配置文字和底色，中文招牌在运行时绘制。
- 可搜物品用 `props` 注册。`locker.glb` 的柜门保留 `DoorL` 和 `DoorR`，`market_crate.glb` 与 `cases.glb` 的活动盖保留 `Lid`。转轴在模型内设置，重访时按存档恢复开合。
- `letternote.glb` 是九封街坊留言共用的实物。摆放坐标随 [留言表](../../scripts/config/county_stories.gd) 调整，读信图标和迷雾遮挡由场景控制。

## 三、语义材质槽约定（自动接入 3D 世界空间炭笔排线）

`ModelLibrary` 在实例化任何 `.glb` 时会自动按材质名前缀升级为 `shaders/charcoal_surface.gdshader`：

- `Wood_*` → 木纹做旧 + 三阶炭笔排线
- `Metal_*` / `Brick_*` / `Concrete_*` / `Ruin_*` → 砖石金属斑驳 + 三阶炭笔排线
- `Plaster_*` / `Fabric_*` / `Char_*` → 墙皮织物纹理 + 三阶炭笔排线（角色自动启用对象空间排线防滑移）
- `Char_Coat` / `Char_Accent` / `Char_Pants` / `Char_Skin` → 支持代码动态配色与夜战受击闪红
- `Ember_Glow` / `Dial_Glow` / `Bulb_Glow` / `Sign_Accent` → 保持 Unshaded 自发光槽
- `Window_Glass` → 半透明冷色窗玻璃槽
- `Shadow_Black` / `Cut_Black` → 保持纯炭黑 Unshaded

---

## 四、Mixamo / Blender 零代码角色热替换步骤

无需修改任何 GDScript 代码，按以下 4 步即可用 Mixamo 写实低模角色一键替换：

1. **下载角色与动画**：在 Mixamo 选择人形角色（T-Pose / Skin）导出 FBX，并下载所需动画（不带 Skin 即可）。
2. **Blender 合并 NLA 轨道**：
   - 将角色缩放到 **身高 `1.75 m`，脚底贴合 `Z = 0`，面朝 `-Y`**，执行 `Apply All Transforms`。
   - 将各动画 Action 推入独立 NLA Track，并命名为标准轨道名（不区分大小写，适配器亦兼容 `Walking / Running / Climbing / Crouching / Sleeping / Dying` 等常见别名）：
     - `Idle`、`Walk`、`Run`、`Climb`、`Work`、`Hide`、`Sleep`、`Attack`、`Downed`
   - 右手骨骼名支持 `RightHand`、`mixamorig:RightHand`、`mixamorig_RightHand`、`Hand.R`、`Hand_R`（`CharacterRigAdapter` 自动绑定 `BoneAttachment3D` 并挂载武器）。
3. **导出 `.glb`**：选择 `File -> Export -> glTF 2.0 (.glb)`，勾选 `+Y Up`、开启 `Animation -> Group by NLA Track`，覆盖写入 `assets/models/characters/` 对应同名文件（如 `survivor_pavle.glb`）。
4. **重新导入与验证**：运行无头导入与测试脚本即可生效；若某角色 `.glb` 缺失，游戏会自动安全回退至内置骨架不崩溃。

---

## 五、炭笔肖像纹理 (`assets/textures/portraits/`)

[北岭群像](../textures/portraits/beiling.png) 由内置 imagegen 生成。游戏在 `ModelLibrary.get_portrait_texture` 中把三行三列的原图切成九个 AtlasTexture，四边各留 4 像素。按从左到右、从上到下的顺序分别是周远、林岚、马师傅、老邱、借药的母亲、退休水暖工、老梁、年轻父亲、退休女工。角色和事件 ID 沿用旧档的值。

<details>
<summary>北岭群像的最终提示词</summary>

Use case: illustration-story. Design one square 3 by 3 sprite atlas for an original narrative survival game set in a declining northern Chinese factory town in winter. The canvas consists of EXACTLY nine EQUAL SQUARE tiles with edges touching, evenly spaced at 1/3 and 2/3 width and height. NO gutters, lines, captions, frames, panels, text, lettering, logos, icons, watermarks. Each tile contains ONE individual centered Chinese adult, separate head-and-shoulders portrait from crown to upper chest on the same dark rough graphite background. Keep all heads completely inside their own square with space above. Faces should fill about 65% of tile height. Hand-drawn realist charcoal and white chalk on black paper, visible crosshatching with smudged grain and striking highlights from upper left, dimensional whites on faces, tired yet dignified expressions, vivid individual character, readable small. No glossy retouching. Monochrome warm silver with one very subtle muted mustard yellow accent on rider helmet ONLY.
Top row left: main character, lean young Chinese man 26, wary determined dark eyes, wind-chapped cheeks, short black bangs under a battered open-face yellow electric scooter delivery helmet with chin strap, winter courier jacket with reflective tape over shoulders. Top row middle: woman 34, thoughtful and exhausted, black hair tied in a low messy ponytail with loose wisps framing a slightly angular face, quilted jacket, knitted scarf. Top row right: stocky 53 year old factory canteen cook, wire-rim glasses over round face, sparse greying hair and short moustache, dark padded work coat.
Middle row left: wiry male 45 market peddler in a wool cap and sheepskin collar, sideways knowing gaze, stubble. Middle row middle: young worried mother 31, center-parted straight bob, patterned thick shawl. Middle row right: 76 year old retired male plumber, lined long face, thin white hair, faded work cap, cotton jacket.
Bottom row left: broad square jawed male 48 maintenance foreman, buzz cut and soot on face, mechanic's coveralls. Bottom row middle: anxious young father 29, round glasses, unruly wavy hair, hooded puffer. Bottom row right: warm but resolute retired woman 61 with silver hair neatly pinned back, buttoned floral padded coat. Make each person a distinct original individual. Match scale and contrast between all nine.

</details>

## 六、重新批量生成默认资产命令

```bash
# 1. 重新生成设施、道具与武器 .glb
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/generate_facilities_and_props.py

# 2. 重新生成建筑与外景剪影 .glb
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/generate_architecture.py

# 3. 重新生成骨骼动画角色 .glb
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/generate_characters.py

# 4. 北岭县家属院、生产设施和外出场景
for script in generate_beiling generate_community generate_county_places; do
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python "tools/blender/$script.py"
done

# 5. 重新生成无缝三阶炭笔排线与做旧表面贴图
python3 tools/generate_textures.py
```

## 七、城区远景和室内墙面

下列两张 PNG 使用内置 imagegen 工具独立生成。项目直接引用原图，运行 `tools/generate_textures.py` 不会重绘它们。需要保持画面一致时，保留这两张原图及各自的 Godot 导入设置。以下为两张贴图的最终提示词。

### [冬日城区](../textures/winter_district.png)

`assets/textures/winter_district.png` 作为北岭县的远景，保留了雪地、铁道、厂房烟囱和灰色天际线。昼夜明暗与色调由 `shaders/district.gdshader` 控制。三号楼、人物和外出建筑均在它前面独立渲染。

> A panoramic, very wide 2.4:1 landscape background plate for an original survival game, at eye level looking straight across a desolate snow-dusted Eastern European industrial suburb, a faded blue-gray graphite winter illustration with almost photographic detail. A long continuous vista from edge to edge. Top half is a luminous silver overcast sky with smoky streaks, fog diffusing the light. At the lower half a distant receding skyline of old masonry apartment blocks, broken sawtooth roofs, chimneys, cranes, bare winter trees, a few dark slender conifers on the right, a few sagging electrical wires on the left. Patches of rubble, empty rail siding, concrete fence, low abandoned shed roofs and dirty snow on the ground along the very bottom 12%. Atmospheric perspective, soft and pale with a few delicately etched slightly darker silhouettes along the flanks. Melancholy, grounded, painterly matte painting with fine charcoal scumbling and paper texture. Strong horizontal composition with level horizon, distant elevations parallel to the viewer like a theater backdrop. No nearest house, no central subject, no foreground objects, no people, no vehicles, no typography, no border, no UI. Fill entire canvas with art.

### [剥落墙皮](../textures/scarred_plaster.png)

`assets/textures/scarred_plaster.png` 提供墙皮裂缝、裸砖和水渍，室内墙面通过材质变化区分房间。

> A single wide, 2:1 rectangular photograph of a badly weathered, FLAT interior plaster wall surface for a realistic 3D game environmental texture, orthographic front view. Wall fills the entire image from edge to edge. Pale warm grey, heavily distressed, uneven flaking limewash, layers of mottled old paint, original pale gray plaster broken away in a few irregular medium-sized areas to reveal dark reddish umber common bricks and mortar (each brick about 1/18th of the width of the canvas). Fine branching cracks, rough scratches, speckled soot, dripping water stains below ceiling, severe damp salt and dirt around the bottom edge. Old worn out abandoned tenement building. Mostly pale rough chipped plaster, only 15 percent exposed brick distributed in asymmetric patches near corners. Charcoal gritty black and white film quality with subtle muted color. Rich physical tactile detail with strong local contrast and even flat light, diffuse albedo map. No lighting gradients, no shadows, no floor, ceiling, doors, windows, baseboard, furniture, props, cables, text, handwriting, tags, plants, picture frame, UI or borders.

## 八、重新生成环境声、配乐与动作音效

在装有 NumPy 和 SciPy 的 Python 环境中，从项目根目录运行 `python3 tools/generate_audio.py`。脚本使用固定随机种子离线合成 WAV 文件。游戏运行时直接读取音频资源，无需安装 Python 依赖。

`scripts/core/audio_manager.gd` 负责环境声混音和动作音效选取。步行、奔跑、楼梯和爬梯各有四个版本，连续两次使用同一类动作时会切换版本。检查声像时可让角色从庇护所左侧走到右侧，检查风声时可比较修补破洞前后的室内环境声。
