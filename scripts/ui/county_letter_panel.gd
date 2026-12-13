class_name CountyLetterPanel
extends ModalPanel

var _letter_id: StringName
var _keys: Array = []


func _ready() -> void:
	hide()
	%Later.pressed.connect(close_panel)
	%Seal.draw.connect(_draw_seal)
	get_viewport().size_changed.connect(_fit, CONNECT_DEFERRED)
	_fit()
	for row in %Rows.get_children():
		row.get_node("%Select").pressed.connect(_decide.bind(row.get_index()))


func _fit() -> void:
	var compact := get_viewport_rect().size.y < 510.0
	%Content.add_theme_constant_override("separation", 6 if compact else 9)
	%Body.add_theme_constant_override("line_spacing", 2 if compact else 5)
	%Body.add_theme_font_size_override("font_size", 16 if compact else 18)
	%Title.add_theme_font_size_override("font_size", 23 if compact else 26)


func _draw_seal() -> void:
	ChalkIcons.draw_icon(%Seal, &"letter", %Seal.size * 0.5, 14.0, ChalkIcons.ACCENT)


func open_for_notice(letter_id: StringName) -> void:
	var notice := GameState.get_interactable(letter_id) as CountyLetter
	if not notice or not notice.reader_present():
		return
	_letter_id = letter_id
	var letter := CountyStories.get_letter(notice.site)
	var location := ScavengeLocationDatabase.get_location(notice.site)
	%Place.text = "%s    /    %s" % [location.name, letter.where]
	%Day.text = "第 %d 夜    ·    街坊留言" % GameState.run_state.day
	%Title.text = letter.title
	%Body.text = letter.body
	_keys = letter.choices.keys()
	for row in %Rows.get_children():
		var action: Dictionary = letter.choices[_keys[row.get_index()]]
		var reason := String(CountyErrands.preview(GameState.night_backpack, action).reason)
		var allowed := reason.is_empty()
		var button := row.get_node("%Select") as Button
		button.disabled = not allowed
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND if allowed else CURSOR_ARROW
		row.get_node("%Label").text = action.label
		row.get_node("%Effect").text = CountyStories.effects(action)
		var status := row.get_node("%Status") as Label
		status.text = "选择  ›" if allowed else reason
		status.add_theme_color_override("font_color", ChalkIcons.ACCENT if allowed else ChalkIcons.DANGER)
	%Scroll.scroll_vertical = 0
	_open_modal()


func _decide(index: int) -> void:
	if not is_panel_open() or index >= _keys.size():
		return
	var notice := GameState.get_interactable(_letter_id) as CountyLetter
	if not notice or not notice.reader_present():
		close_panel()
		return
	if notice.decide(_keys[index]):
		close_panel()
	else:
		open_for_notice(_letter_id)
