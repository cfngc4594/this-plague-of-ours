class_name EpiloguePanel
extends Control

## The overnight flow already owns the pause. The short reveal only changes
## the print and its ink, so all of the actions remain live throughout.
signal new_run_requested(target_days: int)
signal endless_mode_requested()

const PHOTO := preload("res://scenes/ui/components/epilogue_photo.tscn")
const ENTRY := preload("res://scenes/ui/components/epilogue_entry.tscn")
const PHOTO_STAGGER := 0.28
const DEVELOP_SECONDS := 1.05
const TILTS := [-4.2, 3.0, -2.8, 3.5]

var _is_open := false
var _is_victory := false
var _reveal: Tween

@onready var _polaroid_row: HBoxContainer = %PolaroidRow
@onready var _headline_lbl: Label = %HeadlineLabel
@onready var _story_box: VBoxContainer = %StoryBox
@onready var _stats_lbl: Label = %StatsLabel
@onready var _endless_btn: Button = %EndlessButton
@onready var _new_12_btn: Button = %StandardRun
@onready var _new_6_btn: Button = %QuickRun


func _ready() -> void:
	hide()
	if DisplayServer.is_touchscreen_available():
		%SkipReveal.text = "跳过"
	%SkipReveal.pressed.connect(skip_reveal)
	# Containers reset child rotation each time the window is resized.
	_polaroid_row.sort_children.connect(_tilt_prints)
	get_viewport().size_changed.connect(_fit_prints, CONNECT_DEFERRED)
	_fit_prints()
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
	if run_state == null:
		return
	_clear_pages()
	_is_victory = is_victory
	_is_open = true
	show()
	AudioManager.set_epilogue_theme_active(true)

	var summary := run_state.get_run_summary_stats()
	var days_survived := int(summary["days_survived"])
	_endless_btn.visible = is_victory
	%District.self_modulate = Color("e0c7a9") if is_victory else Color("757989")
	_headline_lbl.text = "通车以后" if is_victory else "留下的名字"
	_headline_lbl.add_theme_color_override("font_color", Color("ffcb90") if is_victory else Color("eda599"))

	var intro := Label.new()
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.theme_type_variation = &"Body"
	intro.add_theme_color_override("font_color", ChalkIcons.PAPER)
	if is_victory:
		intro.text = "第 %d 天黎明，班车又停在了机修厂门口。沿街的窗子一扇接一扇打开了。" % run_state.day
	else:
		intro.text = "第 %d 天黎明，屋里没有人醒来。墙上的粉笔印停在了昨天。" % run_state.day
	if run_state.outbreak:
		_headline_lbl.text = "北桥以北" if is_victory else "三号楼的最后一页"
		if is_victory:
			intro.text = "第 %d 天，接驳车开过了北桥。隔着一层白霜，能看见厂区的烟囱慢慢矮下去。" % run_state.day
		else:
			intro.text = "第 %d 天，三号楼里只剩下挂钟的声音。再没有人给它上弦了。" % run_state.day
		intro.text += "\n白天被闯入 %d 次    ·    推开感染者脱身 %d 次" % [
			run_state.outbreak.intrusions, run_state.outbreak.escapes]
	_story_box.add_child(intro)

	for sid in run_state.get_roster_ids():
		var cfg := ShelterLayoutConfig.get_survivor_config(sid)
		var st := run_state.get_survivor_state(sid)
		var dname := String(cfg.get("display_name", String(sid)))
		var status := "已失联"
		var remaining := ""
		if st != null and not st.is_alive:
			var day := st.get_stat("died_day")
			status = "阵亡于第 %d 天" % (day if day > 0 else days_survived)
			if st.history.has("turned_day"):
				status = "第 %d 天尸变" % st.get_stat("turned_day")
		elif st != null and is_victory:
			status = "等到了通车"
			if run_state.outbreak and run_state.outbreak.bites.has(sid):
				var now := BiteClock.at(run_state.day, run_state.day_minutes)
				remaining = run_state.outbreak.bites[sid].countdown(now)
				status = "带着咬伤等到通车"
		var polaroid := PHOTO.instantiate()
		polaroid.configure(sid, dname, status, int(cfg.get("portrait_style", 0)),
				st != null and st.is_alive, not remaining.is_empty())
		_polaroid_row.add_child(polaroid)
		if st != null:
			_add_story(st, dname, days_survived, CountyErrands.result(run_state, &"canteen"), remaining)
	_add_letters(run_state)

	if not extra_report.is_empty():
		var report := Label.new()
		report.text = ("最后的记录\n" if run_state.outbreak else "最后一夜\n") + "\n".join(extra_report)
		report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		report.theme_type_variation = &"Caption"
		_story_box.add_child(report)

	_stats_lbl.text = "坚守 %d 天    ·    幸存 %d / %d 人    ·    设施 %d 座    ·    补墙 %d / %d 处    ·    拾荒 %d 次    ·    交易 %d 次    ·    助邻 %d 次" % [
		days_survived, summary["alive_count"], summary["total_roster"], summary["facilities_built"],
		summary["breaches_patched"], ShelterLayoutConfig.get_wall_breaches().size(),
		summary["night_scavenges"], summary["trades_done"], summary["neighbors_helped"],
	]
	%Scroll.scroll_vertical = 0
	%SkipReveal.show()
	var duration := DEVELOP_SECONDS + PHOTO_STAGGER * maxi(_polaroid_row.get_child_count() - 1, 0)
	_develop(0.0)
	_reveal = create_tween()
	_reveal.tween_method(_develop, 0.0, duration, duration)
	_reveal.finished.connect(_finish_reveal)


func _add_letters(run: RunState) -> void:
	var entries: Array[Dictionary] = []
	for site in run.visited_locations:
		var receipt: Dictionary = run.visited_locations[site].get("letter", {})
		if receipt.is_empty():
			continue
		var action := CountyStories.get_choice(site, receipt.choice)
		if not action.is_empty():
			entries.append({"day": receipt.day, "place": ScavengeLocationDatabase.get_location(site).name,
				"action": action.label})
	if entries.is_empty():
		return
	entries.sort_custom(func(a, b): return a.day < b.day)
	var logbook := Label.new()
	logbook.theme_type_variation = &"Body"
	logbook.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	logbook.text = "街坊留言    ·    %d / %d 处" % [entries.size(), CountyStories.LETTERS.size()]
	logbook.add_theme_color_override("font_color", ChalkIcons.ACCENT)
	_story_box.add_child(logbook)
	var log_lines := PackedStringArray()
	for line in entries:
		log_lines.append("第 %d 夜    %s    ·    %s" % [line.day, line.place, line.action])
	var log_text := Label.new()
	log_text.theme_type_variation = &"Body"
	log_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_text.text = "\n".join(log_lines)
	_story_box.add_child(log_text)


func _add_story(st: SurvivorSurvivalState, dname: String, days_survived: int, order: String, remaining: String) -> void:
	var entry := ENTRY.instantiate() as PanelContainer
	if not st.is_alive:
		var style := entry.get_theme_stylebox("panel") as StyleBoxFlat
		style.bg_color = Color(0.31, 0.12, 0.10, 0.2)
		style.border_color = ShelterConstants.COLOR_DANGER_RED
	entry.get_node("%Fate").text = st.build_epilogue_fate_text(dname, days_survived, _is_victory, order, remaining)
	var deeds := PackedStringArray()
	for pair in [
		["night_scavenges", "拾荒 %d 次"], ["items_looted", "带回物资 %d 件"],
		["rubble_cleared", "清理废墟 %d 处"], ["facilities_built", "建造设施 %d 座"],
		["breaches_patched", "修补墙洞 %d 处"], ["neighbors_helped", "助邻 %d 次"],
		["trades_done", "交易 %d 次"], ["bites", "被咬 %d 次"],
		["infections_stopped", "阻断感染 %d 次"],
	]:
		var count := st.get_stat(pair[0])
		if count > 0:
			deeds.append(pair[1] % count)
	var label: Label = entry.get_node("%Deeds")
	label.visible = not deeds.is_empty()
	label.text = dname + "     " + "   ·   ".join(deeds)
	_story_box.add_child(entry)


func _fit_prints() -> void:
	# Let the edges overlap a little so all three photographs fit a phone.
	var gap := -18 if get_viewport_rect().size.x < 540 else 14
	_polaroid_row.add_theme_constant_override("separation", gap)


func _tilt_prints() -> void:
	for printout in _polaroid_row.get_children():
		printout.pivot_offset = printout.size * 0.5
		printout.rotation_degrees = TILTS[printout.get_index() % TILTS.size()]


func _develop(seconds: float) -> void:
	for printout in _polaroid_row.get_children():
		var local_time := seconds - printout.get_index() * PHOTO_STAGGER
		printout.develop(clampf(local_time / DEVELOP_SECONDS, 0.0, 1.0))
	_story_box.modulate.a = lerpf(0.15, 1.0, smoothstep(0.1, DEVELOP_SECONDS, seconds))


func _unhandled_key_input(event: InputEvent) -> void:
	if _reveal == null or not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_SPACE, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
		skip_reveal()
		get_viewport().set_input_as_handled()


func skip_reveal() -> void:
	if _reveal != null:
		_reveal.kill()
		_develop(DEVELOP_SECONDS + PHOTO_STAGGER * _polaroid_row.get_child_count())
		_finish_reveal()


func _finish_reveal() -> void:
	_reveal = null
	%SkipReveal.hide()


func _clear_pages() -> void:
	if _reveal != null:
		_reveal.kill()
		_finish_reveal()
	DynamicControls.clear(_polaroid_row)
	DynamicControls.clear(_story_box)


func close_panel() -> void:
	_is_open = false
	hide()
	_clear_pages()
	if AudioManager != null:
		AudioManager.set_epilogue_theme_active(false)


func is_panel_open() -> bool:
	return _is_open


func is_victory_shown() -> bool:
	return _is_open and _is_victory
