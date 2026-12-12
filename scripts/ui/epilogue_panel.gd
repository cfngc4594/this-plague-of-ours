class_name EpiloguePanel
extends Control

## Postwar Epilogue & Polaroid Photo Wall Memoir modeled directly on ref_06_epilogue_cards.jpg.
## - Displays 2 or 3 tilted high-contrast B&W Polaroid character cards across the upper stage
## - Dark charcoal narrative plate with dynamically generated per-survivor postwar destinies
##   & full-run summary metrics
## - Victory offers BOTH "进入无尽生存模式" and "开启新的一局 (12天/6天)";
##   Defeat offers "开启新的一局 (12天/6天)".

signal new_run_requested(target_days: int)
signal endless_mode_requested()

const PHOTO := preload("res://scenes/ui/components/epilogue_photo.tscn")
const ENTRY := preload("res://scenes/ui/components/epilogue_entry.tscn")

var _is_open: bool = false
var _is_victory: bool = false

@onready var _polaroid_row: HBoxContainer = %PolaroidRow
@onready var _headline_lbl: Label = %HeadlineLabel
@onready var _story_box: VBoxContainer = %StoryBox
@onready var _stats_lbl: Label = %StatsLabel
@onready var _endless_btn: Button = %EndlessButton
@onready var _new_12_btn: Button = %StandardRun
@onready var _new_6_btn: Button = %QuickRun


func _ready() -> void:
	hide()
	_endless_btn.pressed.connect(func() -> void:
		close_panel()
		endless_mode_requested.emit()
	)
	_new_12_btn.pressed.connect(func() -> void:
		close_panel()
		new_run_requested.emit(ShelterConstants.DEFAULT_CEASEFIRE_DAYS)
	)
	_new_6_btn.pressed.connect(func() -> void:
		close_panel()
		new_run_requested.emit(ShelterConstants.QUICK_CEASEFIRE_DAYS)
	)


func show_epilogue(is_victory: bool, run_state: RunState, extra_report: Array[String] = []) -> void:
	_is_victory = is_victory
	_is_open = true
	visible = true
	AudioManager.set_epilogue_theme_active(true)

	DynamicControls.clear(_polaroid_row)
	DynamicControls.clear(_story_box)

	if run_state == null:
		return

	var summary: Dictionary = run_state.get_run_summary_stats()
	var days_survived: int = int(summary["days_survived"])

	if _is_victory:
		_headline_lbl.text = "战争停火 · 活过围城（坚守 %d 天）" % days_survived
		_headline_lbl.add_theme_color_override("font_color", Color(0.96, 0.88, 0.68))
		_endless_btn.visible = true
	else:
		_headline_lbl.text = "庇护所覆灭 · 漫长黑夜的终结（坚守 %d 天）" % days_survived
		_headline_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_DANGER_RED)
		_endless_btn.visible = false

	# 1. Build tilted B&W Polaroid character cards (ref_06 alternating tilt angles!)
	var roster: Array[StringName] = run_state.get_roster_ids()
	var tilts: Array[float] = [-5.0, 3.2, -3.6, 4.0]
	for i in range(roster.size()):
		var sid: StringName = roster[i]
		var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(sid)
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		var polaroid := PHOTO.instantiate()
		var dname: String = String(cfg.get("display_name", String(sid)))
		var pstyle: int = int(cfg.get("portrait_style", i % 3))
		var alive: bool = st != null and st.is_alive
		var status_tag: String = "幸存至停火" if (alive and _is_victory) else ("阵亡于第 %d 天" % int(st.history.get("died_day", days_survived)) if st != null else "已失联")
		polaroid.configure(sid, dname, status_tag, pstyle, alive, tilts[i % tilts.size()])
		_polaroid_row.add_child(polaroid)

	# 2. Opening war epilogue prose
	var intro := Label.new()
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 14)
	intro.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88))
	if _is_victory:
		intro.text = "第 %d 天黎明，连绵不断的炮火终于停歇，广播里传来了正式停火的消息。在断水断粮、严寒袭城与夜间劫掠的夹缝中，你们用双手撑起了一座温暖的庇护所，活着见到了和平的晨光。" % run_state.day
	else:
		intro.text = "第 %d 天黎明，庇护所里再也没有人醒来。风雪穿过寂静的房间，只剩下未燃尽的炭灰与残缺的日记，铭记着他们曾为活下去拼尽全力。" % run_state.day
	_story_box.add_child(intro)

	# 3. Dynamic per-survivor destiny paragraphs + personal deed counts
	for sid in roster:
		var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(sid)
		var st: SurvivorSurvivalState = run_state.get_survivor_state(sid)
		if st == null:
			continue
		var dname: String = String(cfg.get("display_name", String(sid)))

		var entry := ENTRY.instantiate() as PanelContainer
		if not st.is_alive:
			var style := entry.get_theme_stylebox("panel") as StyleBoxFlat
			style.bg_color = Color(0.15, 0.09, 0.09, 0.86)
			style.border_color = ShelterConstants.COLOR_DANGER_RED
		entry.get_node("%Fate").text = st.build_epilogue_fate_text(dname, days_survived, _is_victory)
		var deed_lbl: Label = entry.get_node("%Deeds")
		deed_lbl.text = "经历记录：拾荒 %d 次（带回 %d 件） · 清废墟 %d 处 · 建设施 %d 项 · 封墙洞 %d 处 · 助邻 %d 次 · 交易 %d 次" % [
			st.get_stat("night_scavenges"),
			st.get_stat("items_looted"),
			st.get_stat("rubble_cleared"),
			st.get_stat("facilities_built"),
			st.get_stat("breaches_patched"),
			st.get_stat("neighbors_helped"),
			st.get_stat("trades_done"),
		]
		_story_box.add_child(entry)

	if not extra_report.is_empty():
		var last_l := Label.new()
		last_l.text = "终夜摘要：" + "  |  ".join(extra_report)
		last_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		last_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		last_l.add_theme_font_size_override("font_size", 11)
		last_l.add_theme_color_override("font_color", Color(0.68, 0.67, 0.65))
		_story_box.add_child(last_l)

	# 4. Run Totals Bar
	_stats_lbl.text = "全战局总览：坚守 %d 天  |  幸存 %d / %d 人  |  建成设施 %d 座  |  封堵墙洞 %d / %d  |  累计拾荒 %d 次  |  商贸成交 %d 次  |  助邻 %d 次" % [
		days_survived,
		int(summary["alive_count"]),
		int(summary["total_roster"]),
		int(summary["facilities_built"]),
		int(summary["breaches_patched"]),
		ShelterLayoutConfig.get_wall_breaches().size(),
		int(summary["night_scavenges"]),
		int(summary["trades_done"]),
		int(summary["neighbors_helped"]),
	]


func close_panel() -> void:
	_is_open = false
	visible = false
	DynamicControls.clear(_polaroid_row)
	DynamicControls.clear(_story_box)
	if AudioManager != null:
		AudioManager.set_epilogue_theme_active(false)


func is_panel_open() -> bool:
	return _is_open


func is_victory_shown() -> bool:
	return _is_open and _is_victory
