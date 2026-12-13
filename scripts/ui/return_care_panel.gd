class_name ReturnCarePanel
extends ModalPanel

## The exit is a pause, not a second inventory. These reservations are
## tentative and are only spent after the party has arrived at home.
signal confirmed(forced: bool, patients: Array[StringName])

var forced := false
var _stock := 0
var _choices: Dictionary[StringName, Button] = {}
var _patients: Array[StringName] = []


func _ready() -> void:
	hide()
	%GoBack.pressed.connect(cancel)
	%Return.pressed.connect(_confirm)
	transient_lists = [%People]


func open_panel(risks: Array[StringName], forced_by_dawn: bool) -> void:
	if is_panel_open():
		return
	forced = forced_by_dawn
	%GoBack.visible = not forced
	%Title.text = "天亮了，必须撤离" if forced else "回家前的决定"
	_patients.clear()
	_choices.clear()
	var pack := GameState.infection.doses()
	var home := GameState.run_state.get_item_count(&"blocker")
	_stock = pack + home
	%Supply.text = "阻断剂    背包 %d 支    ·    仓库 %d 支" % [pack, home]
	for id in risks:
		_add_patient(id)
	_refresh()
	_open_modal()


func _add_patient(id: StringName) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	%People.add_child(row)
	var face := TextureRect.new()
	face.texture = ModelLibrary.get_portrait_texture(id)
	face.custom_minimum_size = Vector2(60, 60)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(face)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(details)
	var who := Label.new()
	who.theme_type_variation = &"SectionTitle"
	var where := "在外拾荒" if id == GameState.night_scavenger_id else "家属楼"
	who.text = "%s    ·    %s" % [ShelterLayoutConfig.get_survivor_display_name(id), where]
	details.add_child(who)
	var clock := GameState.infection.clock_for(id)
	var now := GameState.campaign_minutes()
	var expired := clock.remaining(now) == 0
	var warning := Label.new()
	warning.theme_type_variation = &"Body"
	warning.add_theme_color_override("font_color", ChalkIcons.DANGER)
	warning.text = "已在楼内尸变" if expired else "距尸变  " + clock.countdown(now)
	details.add_child(warning)
	if expired:
		return
	var choice := ChalkIcons.make_dark_button("到家后用药", Vector2(155, 48))
	choice.toggle_mode = true
	choice.size_flags_vertical = SIZE_SHRINK_CENTER
	choice.pressed.connect(_choose.bind(id))
	row.add_child(choice)
	_choices[id] = choice


func _choose(id: StringName) -> void:
	if _patients.has(id):
		_patients.erase(id)
	elif _patients.size() < _stock:
		_patients.append(id)
	_refresh()


func _refresh() -> void:
	for id in _choices:
		var button := _choices[id]
		var chosen := _patients.has(id)
		button.disabled = not chosen and _patients.size() >= _stock
		button.set_pressed_no_signal(chosen)
		button.text = "已选  ·  取消" if chosen else ("没有余药" if button.disabled else "到家后用药")
	%Balance.text = "还可分配  %d 支" % (_stock - _patients.size())
	var untreated: Array[String] = []
	for id in _choices:
		if not _patients.has(id):
			untreated.append(ShelterLayoutConfig.get_survivor_display_name(id))
	%Consequence.add_theme_color_override("font_color", ChalkIcons.PAPER if untreated.is_empty() else ChalkIcons.DANGER)
	if not untreated.is_empty():
		%Consequence.text = "天亮前，%s会在楼里尸变。醒来后当心搜楼。" % "、".join(untreated)
		%Return.text = "仍然回家" if _patients.is_empty() else "确认回家"
	else:
		%Consequence.text = "到家后用药，外伤仍需处理。" if not _patients.is_empty() else "回家后当心，楼里已经有感染者了。"
		%Return.text = "确认回家"


func cancel() -> void:
	if not forced:
		close_panel()


func _confirm() -> void:
	if not is_panel_open():
		return
	var patients := _patients.duplicate()
	close_panel()
	confirmed.emit(forced, patients)


func close_panel() -> void:
	super.close_panel()
	_choices.clear()
	_patients.clear()
