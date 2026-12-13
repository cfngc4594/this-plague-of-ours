class_name RadioPanel
extends ModalPanel


func _ready() -> void:
	hide()
	%RadioIcon.set_icon(&"radio")
	%CloseButton.pressed.connect(close_panel)


func open_with_broadcast(broadcast: Dictionary) -> void:
	_open_modal()
	%DateStamp.text = "第 %d 天" % int(broadcast.get("day", 1))
	%Scroll.scroll_vertical = 0
	_set_channel(%Weather, "FM 88.4", broadcast, "weather")
	%Community.visible = broadcast.has("community_title")
	%CommunityDivider.visible = %Community.visible
	if %Community.visible:
		_set_channel(%Community, "FM 96.6", broadcast, "community")
		%Community.get_node("%Subject").add_theme_color_override("font_color", ChalkIcons.ACCENT)
	_set_channel(%Market, "AM 640", broadcast, "market")
	_set_channel(%News, "SW 11.8", broadcast, "war")
	var subject: Label = %Weather.get_node("%Subject")
	if broadcast.get("weather_alert", false):
		subject.add_theme_color_override("font_color", ChalkIcons.COLD)
	else:
		subject.remove_theme_color_override("font_color")


func _set_channel(row: HBoxContainer, frequency: String, broadcast: Dictionary, key: String) -> void:
	# The saved broadcast stores the station and headline together.
	var title := String(broadcast.get(key + "_title", "")).split(" · ", true, 1)
	row.get_node("%Frequency").text = frequency
	row.get_node("%Channel").text = title[0] if title.size() > 1 else ""
	row.get_node("%Subject").text = title[-1]
	row.get_node("%Body").text = broadcast.get(key + "_body", "")
