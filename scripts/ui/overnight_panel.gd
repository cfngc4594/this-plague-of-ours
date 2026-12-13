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
	%Assignment.treat_requested.connect(_treat_before_dusk)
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

	%DateStamp.text = "第 %d 天" % day_num
	_title_lbl.text = "清晨记录"
	_sub_lbl.text = "漫长的夜晚过去了。清点昨晚的收获和损失，看看大家的状况。"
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
	%DateStamp.text = "第 %d 天" % maxi(day_num - 1, 1)
	_title_lbl.text = "留下的名字"
	_sub_lbl.text = "三号楼最后一盏灯也熄了。你可以重新开始。"
	_back_btn.visible = false
	_confirm_btn.text = "重新开始新档案"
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
	%DateStamp.text = "第 %d 天" % day_num
	_title_lbl.text = "通车以后"
	_sub_lbl.text = "第一辆接驳车到了厂门口。你们可以搭车离开，也可以留下来。"
	_back_btn.visible = false
	_confirm_btn.text = "开启新的一局"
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


func is_assigning() -> bool:
	return _is_open and _stage == Stage.ASSIGN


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
		if _assignments[sid] == &"guard" and not GameState.infection.due_by_dawn(sid):
			return true
	return false


func _get_survivor_backpack_capacity(survivor_id: StringName) -> int:
	return GameState.run_state.get_backpack_capacity(survivor_id)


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


func _treat_before_dusk(sid: StringName) -> void:
	if not is_assigning() or not _assignments.has(sid):
		return
	GameState.infection.treat(sid)
	_render_assignment_stage()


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

	%DateStamp.text = "第 %d 夜" % cur_day
	_title_lbl.text = "过夜安排"
	_sub_lbl.text = "今晚最多派 1 人外出拾荒。    已分配床位  %d / %d" % [used_beds, bed_cap]
	var outbreak := GameState.run_state.outbreak
	if outbreak and not outbreak.bites.is_empty():
		_sub_lbl.text = "咬伤会在天亮前发作。仓库里还剩 %d 支阻断剂。" % GameState.infection.doses()
	_back_btn.visible = not _forced_by_clock
	_back_btn.text = "返回白天"
	_confirm_btn.disabled = false
	_confirm_btn.text = "选择拾荒地点 →" if scav_id != &"" else "确认过夜"

	_show_page(%Assignment)
	%Assignment.refresh(_assignments, used_beds >= bed_cap, _has_any_guard())


# ---- STAGE 1: City Map Location Select ----

func _render_city_map_stage() -> void:
	var scav_id: StringName = get_selected_scavenger_id()
	var scav_name: String = _get_survivor_name(scav_id)

	_title_lbl.text = "北岭县  ·  夜行图"
	_sub_lbl.text = "%s  ·  背包 %d 格　　点选地点查看物资与记录。绿圈低危，橙圈中危，红圈高危。" % [scav_name, _get_survivor_backpack_capacity(scav_id)]
	_back_btn.visible = true
	_back_btn.text = "← 返回安排"
	_confirm_btn.text = "整备背包 →"
	_confirm_btn.disabled = false

	_show_page(%CityMap)
	%CityMap.refresh(_selected_location_id)


# ---- STAGE 2: Pre-Departure Backpack Packing ----

func _enter_packing_stage() -> void:
	_return_all_packed_items_to_warehouse()
	%Packing.reset_scroll()
	var scav_id: StringName = get_selected_scavenger_id()
	_packing_backpack.reset(_get_survivor_backpack_capacity(scav_id))
	var bonus := "挎包已挂好，多了 2 格。 " if GameState.run_state.has_tool(&"satchel") else ""
	_packing_feedback = bonus + "提灯能加快搜寻。物资放不下，可以下次再拿。"
	if CountyErrands.result(GameState.run_state, _selected_location_id).is_empty():
		_packing_feedback = bonus + "找橙色信封读留言。缺的物资也能到现场找。"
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
	_title_lbl.text = "整备背包"
	var outcome := CountyErrands.result(GameState.run_state, _selected_location_id)
	var supplies := CountyStories.supplies(_selected_location_id, outcome)
	var note := "从仓库装入物品，点背包物品放回。"
	for item in supplies:
		var n := _packing_backpack.get_item_count(item)
		note = "留言可带%s（已装 %d）。点背包物品放回。" % [CountyStories.quantities(supplies), n]
	_sub_lbl.text = "%s 前往「%s」　%s" % [_get_survivor_name(scav_id), loc_cfg.name, note]
	_back_btn.visible = true
	_back_btn.text = "← 返回选点"
	_confirm_btn.text = "出发拾荒"
	_confirm_btn.disabled = false

	_show_page(%Packing)
	%Packing.refresh(GameState.run_state, _packing_backpack, _packing_feedback, supplies)


func _pack_item(item_id: StringName) -> void:
	if ItemDatabase.get_item(item_id).get("home_equipment", false):
		return
	if GameState.run_state.remove_item(item_id, 1):
		if _packing_backpack.add_item(item_id, 1) <= 0:
			GameState.run_state.add_item(item_id, 1)
			_packing_feedback = "背包已满！请先移出其他物品。"
		else:
			_packing_feedback = "已装入  %s ×1" % ItemDatabase.get_item_name(item_id)
			GameState.inventory_changed.emit()
	_render_packing_stage()


func _unpack_item(slot_index: int) -> void:
	var result := _packing_backpack.remove_from_slot(slot_index, 1)
	var removed := int(result.get("removed", 0))
	var item_id: StringName = result.get("item_id", &"")
	if removed > 0 and item_id != &"":
		GameState.run_state.add_item(item_id, removed)
		GameState.inventory_changed.emit()
		_packing_feedback = "已放回仓库  %s ×1" % ItemDatabase.get_item_name(item_id)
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
