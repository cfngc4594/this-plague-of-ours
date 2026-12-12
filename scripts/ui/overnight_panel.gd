class_name OvernightPanel
extends Control

## Four-stage End-of-Day Overnight Prep, City Map, Backpack Packing & Morning Summary modal.
## Uses fully responsive container flow layouts (zero hardcoded card/button pixel offsets)
## so 1280x720 and HiDPI screens never clip cards or misalign bottom action buttons.

signal overnight_confirmed(assignments: Dictionary)
signal night_scavenge_started(scavenger_id: StringName, location_id: StringName, assignments: Dictionary, packed_backpack: BackpackInventory)
signal morning_continued()
signal restart_game_requested()

enum Stage {
	ASSIGN = 0,
	CITY_MAP = 1,
	PACKING = 2,
	MORNING = 3,
	GAME_OVER = 4,
	VICTORY = 5,
}

var epilogue_panel: EpiloguePanel = null

var _is_open: bool = false
var _stage: Stage = Stage.ASSIGN
var _forced_by_clock: bool = false
var _assignments: Dictionary = {} # StringName -> StringName (&"sleep_bed", &"sleep_floor", &"guard", &"scavenge")
var _selected_location_id: StringName = &"abandoned_house"
var _packing_backpack: BackpackInventory = BackpackInventory.new()
var _packing_feedback: String = ""

@onready var _title_lbl: Label = %Title
@onready var _sub_lbl: Label = %SubtitleLabel
@onready var _content_root: VBoxContainer = %ContentRoot
@onready var _back_btn: Button = %BackButton
@onready var _confirm_btn: Button = %ConfirmButton


func _ready() -> void:
	hide()
	_back_btn.pressed.connect(_on_back_pressed)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	%Assignment.role_picked.connect(_on_role_picked)
	%CityMap.location_picked.connect(_on_location_picked)
	%Packing.pack_requested.connect(_pack_item)
	%Packing.unpack_requested.connect(_unpack_item)


func open_assignment(forced_by_clock: bool) -> void:
	_return_all_packed_items_to_warehouse()
	_forced_by_clock = forced_by_clock
	_stage = Stage.ASSIGN
	_is_open = true
	visible = true

	# Smart default assignment: allocate available beds to most fatigued survivors first
	_assignments.clear()
	var beds_left: int = GameState.run_state.count_facilities(&"bed") if GameState.run_state != null else 0
	var survivors: Array[Node] = GameState.get_all_survivors()
	survivors.sort_custom(func(a: Node, b: Node) -> bool:
		var sa: SurvivorSurvivalState = GameState.run_state.get_survivor_state(a.survivor_id)
		var sb: SurvivorSurvivalState = GameState.run_state.get_survivor_state(b.survivor_id)
		var fa: float = sa.fatigue if sa != null else 0.0
		var fb: float = sb.fatigue if sb != null else 0.0
		return fa > fb
	)
	for s in survivors:
		if beds_left > 0:
			_assignments[s.survivor_id] = &"sleep_bed"
			beds_left -= 1
		else:
			_assignments[s.survivor_id] = &"sleep_floor"

	_render_current_stage()


func show_morning_report(day_num: int, report_lines: Array[String]) -> void:
	if GameState.run_state != null and not GameState.run_state.has_any_alive_survivor():
		show_game_over_memorial(day_num, report_lines)
		return
	if GameState.run_state != null and GameState.run_state.is_victory_reached():
		show_victory_epilogue(day_num, report_lines)
		return

	if epilogue_panel != null:
		epilogue_panel.close_panel()
	_stage = Stage.MORNING
	_is_open = true
	visible = true

	_title_lbl.text = "DAY %d 黎明  ·  清晨摘要" % day_num
	_sub_lbl.text = "漫长的夜晚过去了。庇护所设施、气温状态、新带回物资与拾荒地点进度均已持久保存并自动存档。"
	_back_btn.visible = false
	_confirm_btn.text = "开始第 %d 天" % day_num
	_confirm_btn.disabled = false

	_show_page(%MorningReport)
	%MorningReport.refresh(GameState.run_state, report_lines)


## Somber monochrome Polaroid Epilogue shown when all shelter survivors have perished (ref_06 motif).
func show_game_over_memorial(day_num: int, report_lines: Array[String]) -> void:
	_stage = Stage.GAME_OVER
	_show_page()
	_is_open = true
	if epilogue_panel != null and GameState.run_state != null:
		visible = false
		epilogue_panel.show_epilogue(false, GameState.run_state, report_lines)
		return

	visible = true
	_title_lbl.text = "结局摘要  ·  全员阵亡（坚守至第 %d 天）" % maxi(day_num - 1, 1)
	_sub_lbl.text = "在残酷的围城之夜中，庇护所的所有幸存者均已离世。你可以点击下方按钮重新开始一段新的求生历程。"
	_back_btn.visible = false
	_confirm_btn.text = "重新开始新档案  NEW RUN"
	_confirm_btn.disabled = false


## Victory Polaroid Photo Wall Memoir shown upon surviving past the ceasefire target day (ref_06 motif).
func show_victory_epilogue(day_num: int, report_lines: Array[String]) -> void:
	_stage = Stage.VICTORY
	_show_page()
	_is_open = true
	if epilogue_panel != null and GameState.run_state != null:
		visible = false
		epilogue_panel.show_epilogue(true, GameState.run_state, report_lines)
		return

	visible = true
	_title_lbl.text = "战争停火 · 胜利结局（第 %d 天黎明）" % day_num
	_sub_lbl.text = "你们熬过了漫长的围城岁月，迎来了停火的曙光。"
	_back_btn.visible = false
	_confirm_btn.text = "开启新的一局  NEW RUN"
	_confirm_btn.disabled = false


func close_panel() -> void:
	_show_page()
	_return_all_packed_items_to_warehouse()
	_is_open = false
	visible = false
	if epilogue_panel != null:
		epilogue_panel.close_panel()


func is_panel_open() -> bool:
	return _is_open


func get_selected_scavenger_id() -> StringName:
	for sid in _assignments.keys():
		if _assignments[sid] == &"scavenge":
			return sid
	return &""


func _count_assigned_beds() -> int:
	var n: int = 0
	for sid in _assignments.keys():
		if _assignments[sid] == &"sleep_bed":
			n += 1
	return n


func _has_any_guard() -> bool:
	for sid in _assignments.keys():
		if _assignments[sid] == &"guard":
			return true
	return false


func _get_survivor_backpack_capacity(survivor_id: StringName) -> int:
	var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(survivor_id)
	if not cfg.is_empty():
		return int(cfg.get("backpack_slots", ShelterConstants.DEFAULT_BACKPACK_SLOTS))
	return ShelterConstants.DEFAULT_BACKPACK_SLOTS


func _get_survivor_name(survivor_id: StringName) -> String:
	var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(survivor_id)
	if not cfg.is_empty():
		return String(cfg["display_name"])
	return String(survivor_id)


func _show_page(page: Control = null) -> void:
	# Keep the authored layout. Detach old rows even when the same page
	# refreshes several times in a single frame.
	for child in _content_root.get_children():
		if child.visible:
			child.clear_rows()
		child.visible = child == page


func _on_role_picked(sid: StringName, role: StringName) -> void:
	if role == &"scavenge":
		for other in _assignments:
			if other != sid and _assignments[other] == &"scavenge":
				_assignments[other] = &"sleep_floor"
	_assignments[sid] = role
	_render_assignment_stage()


func _on_location_picked(location_id: StringName) -> void:
	_selected_location_id = location_id
	_render_city_map_stage()


func _render_current_stage() -> void:
	match _stage:
		Stage.ASSIGN:
			_render_assignment_stage()
		Stage.CITY_MAP:
			_render_city_map_stage()
		Stage.PACKING:
			_render_packing_stage()


# ---- STAGE 0: Overnight Survivor Assignment ----

func _render_assignment_stage() -> void:
	var cur_day: int = GameState.run_state.day if GameState.run_state != null else 1
	var bed_cap: int = GameState.run_state.count_facilities(&"bed") if GameState.run_state != null else 0
	var used_beds: int = _count_assigned_beds()
	var scav_id: StringName = get_selected_scavenger_id()

	_title_lbl.text = "DAY %d 夜幕降临  ·  过夜安排" % cur_day
	_sub_lbl.text = "为每位幸存者安排今晚去向（每晚最多派 1 人外出拾荒 · 可用床位：%d / %d）。" % [used_beds, bed_cap]
	_back_btn.visible = not _forced_by_clock
	_back_btn.text = "返回白天"
	_confirm_btn.disabled = false
	_confirm_btn.text = "选择拾荒地点 →" if scav_id != &"" else "确认过夜结算"

	_show_page(%Assignment)
	%Assignment.refresh(_assignments, used_beds >= bed_cap, _has_any_guard())


# ---- STAGE 1: City Map Location Select ----

func _render_city_map_stage() -> void:
	var scav_id: StringName = get_selected_scavenger_id()
	var scav_name: String = _get_survivor_name(scav_id)

	_title_lbl.text = "NIGHT %d  ·  城市地图 — 选择拾荒地点" % (GameState.run_state.day if GameState.run_state != null else 1)
	_sub_lbl.text = "外出幸存者：%s（背包 %d 格）。点击地图标记或右侧地点卡片查看物资偏向与历史探索进度。" % [scav_name, _get_survivor_backpack_capacity(scav_id)]
	_back_btn.visible = true
	_back_btn.text = "← 返回安排"
	_confirm_btn.text = "整备背包 →"
	_confirm_btn.disabled = false

	_show_page(%CityMap)
	%CityMap.refresh(_selected_location_id)


# ---- STAGE 2: Pre-Departure Backpack Packing ----

func _enter_packing_stage() -> void:
	_return_all_packed_items_to_warehouse()
	var scav_id: StringName = get_selected_scavenger_id()
	_packing_backpack.reset(_get_survivor_backpack_capacity(scav_id))
	_packing_feedback = "提示：撬锁器无声开锁、撬棍耐用但噪音大；前往中/高危地图建议携带匕首、撬棍或绷带。"
	_stage = Stage.PACKING
	_render_packing_stage()


func _return_all_packed_items_to_warehouse() -> void:
	if GameState.run_state == null or _packing_backpack == null:
		return
	var carried: Dictionary = _packing_backpack.to_item_counts()
	if carried.is_empty():
		return
	for k in carried.keys():
		GameState.run_state.add_item(StringName(k), int(carried[k]))
	_packing_backpack.reset()
	GameState.inventory_changed.emit()


func _render_packing_stage() -> void:
	var scav_id: StringName = get_selected_scavenger_id()
	var loc_cfg: Dictionary = ScavengeLocationDatabase.get_location(_selected_location_id)
	var used: int = _packing_backpack.get_used_slots()
	var cap: int = _packing_backpack.capacity

	_title_lbl.text = "出发整备  ·  %s 前往「%s」" % [_get_survivor_name(scav_id), loc_cfg.get("name", "")]
	_sub_lbl.text = "左侧为庇护所公共仓库，右侧为有限格子背包（%d / %d 格）。点击仓库物品装入背包，点击背包格放回仓库。" % [used, cap]
	_back_btn.visible = true
	_back_btn.text = "← 返回选点"
	_confirm_btn.text = "出发拾荒  SCAVENGE →"
	_confirm_btn.disabled = false

	_show_page(%Packing)
	%Packing.refresh(GameState.run_state, _packing_backpack, _packing_feedback)


func _pack_item(item_id: StringName) -> void:
	if GameState.run_state.remove_item(item_id, 1):
		if _packing_backpack.add_item(item_id, 1) <= 0:
			GameState.run_state.add_item(item_id, 1)
			_packing_feedback = "背包已满！请先移出其他物品。"
		else:
			_packing_feedback = "已将 %s x1 装入出发背包。" % ItemDatabase.get_item_name(item_id)
			GameState.inventory_changed.emit()
	_render_packing_stage()


func _unpack_item(slot_index: int) -> void:
	var result := _packing_backpack.remove_from_slot(slot_index, 1)
	var removed := int(result.get("removed", 0))
	var item_id: StringName = result.get("item_id", &"")
	if removed > 0 and item_id != &"":
		GameState.run_state.add_item(item_id, removed)
		GameState.inventory_changed.emit()
		_packing_feedback = "已将 %s x1 放回仓库。" % ItemDatabase.get_item_name(item_id)
	_render_packing_stage()


# ---- Navigation Buttons ----

func _on_back_pressed() -> void:
	match _stage:
		Stage.ASSIGN:
			if not _forced_by_clock:
				close_panel()
				GameState.cancel_end_day_prompt()
		Stage.CITY_MAP:
			_stage = Stage.ASSIGN
			_render_current_stage()
		Stage.PACKING:
			_return_all_packed_items_to_warehouse()
			_stage = Stage.CITY_MAP
			_render_current_stage()


func _on_confirm_pressed() -> void:
	match _stage:
		Stage.ASSIGN:
			var scav_id: StringName = get_selected_scavenger_id()
			if scav_id == &"":
				overnight_confirmed.emit(_assignments.duplicate(true))
			else:
				_stage = Stage.CITY_MAP
				_render_current_stage()
		Stage.CITY_MAP:
			_enter_packing_stage()
		Stage.PACKING:
			var scav_id: StringName = get_selected_scavenger_id()
			var packed := BackpackInventory.new(_packing_backpack.capacity)
			for s in _packing_backpack.slots:
				packed.add_item(s["item_id"], int(s["count"]))
			_packing_backpack.reset()
			_is_open = false
			visible = false
			night_scavenge_started.emit(scav_id, _selected_location_id, _assignments.duplicate(true), packed)
		Stage.MORNING:
			close_panel()
			morning_continued.emit()
		Stage.GAME_OVER, Stage.VICTORY:
			_is_open = false
			visible = false
			if epilogue_panel != null:
				epilogue_panel.close_panel()
			restart_game_requested.emit()
