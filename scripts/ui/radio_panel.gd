class_name RadioPanel
extends ModalPanel


## Wartime Shortwave Radio modal (ref_03 chalkboard aesthetic) displaying 3 practical channels:
## 1. Weather & Cold Wave Early Warning
## 2. City Crime & Black Market Price Fluctuation
## 3. Ceasefire Negotiation Progress / Endless Reconstruction Feed

@onready var _title_lbl: Label = %Title
@onready var _channels_box: VBoxContainer = %ChannelsBox


func _ready() -> void:
	hide()
	%CloseButton.pressed.connect(close_panel)


func open_with_broadcast(broadcast: Dictionary) -> void:
	_open_modal()

	_title_lbl.text = "DAY %d 战时短波广播  ·  情报总览" % int(broadcast.get("day", 1))
	DynamicControls.clear(_channels_box)

	var weather_col: Color = ShelterConstants.COLOR_COLD_BLUE if bool(broadcast.get("weather_alert", false)) else Color(0.76, 0.80, 0.82)
	_add_channel_card("FM 88.4", String(broadcast.get("weather_title", "")), String(broadcast.get("weather_body", "")), weather_col)
	_add_channel_card("AM 640", String(broadcast.get("market_title", "")), String(broadcast.get("market_body", "")), ShelterConstants.COLOR_ACCENT_ORANGE)
	_add_channel_card("SW 11.8", String(broadcast.get("war_title", "")), String(broadcast.get("war_body", "")), ShelterConstants.COLOR_GOOD_GREEN)


func _add_channel_card(freq: String, title_txt: String, body_txt: String, accent: Color) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.096, 0.106, 0.90)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)

	var h := Label.new()
	h.text = "[%s]  %s" % [freq, title_txt]
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_theme_font_size_override("font_size", 15)
	h.add_theme_color_override("font_color", accent)
	v.add_child(h)

	var b := Label.new()
	b.text = body_txt
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(0.92, 0.91, 0.88))
	v.add_child(b)

	_channels_box.add_child(card)
