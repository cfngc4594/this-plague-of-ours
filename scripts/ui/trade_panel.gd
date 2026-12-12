class_name TradePanel
extends ModalPanel

const ROW := preload("res://scenes/ui/components/trade_stock_row.tscn")

const BarterScale = preload("res://scripts/ui/components/barter_scale.gd")

## Pure currency-free Barter Trade Panel for Wandering Trader "Franko" (ref_03 chalkboard aesthetic).
## - 3-column responsive flow (Left: Franko's stock | Center: Offer scale & verdict | Right: OUR THINGS)
## - Live market fluctuation banner & Katia negotiation bonus display
## - Trade button stays strictly locked until pure barter valuation reaches acceptable fairness.

var _player_offer: Dictionary = {} # String(item_id) -> int
var _trader_offer: Dictionary = {} # String(item_id) -> int
var _feedback_text: String = ""

@onready var _market_lbl: Label = %MarketLabel
@onready var _trader_list: VBoxContainer = %TraderList
@onready var _warehouse_list: VBoxContainer = %WarehouseList
@onready var _player_offer_list: VBoxContainer = %PlayerOfferList
@onready var _trader_offer_list: VBoxContainer = %TraderOfferList
@onready var _scale_viz: BarterScale = %Scale
@onready var _verdict_lbl: Label = %VerdictLabel
@onready var _feedback_lbl: Label = %FeedbackLabel
@onready var _trade_btn: Button = %TradeButton
@onready var _clear_btn: Button = %ClearButton


func _ready() -> void:
	hide()
	%PauseButton.pressed.connect(close_panel)
	%LeaveButton.pressed.connect(_on_dismiss_trader_pressed)
	_clear_btn.pressed.connect(func() -> void:
		_player_offer.clear()
		_trader_offer.clear()
		_feedback_text = ""
		_refresh_all()
	)
	_trade_btn.pressed.connect(_on_confirm_trade_pressed)


func open_panel() -> void:
	_player_offer.clear()
	_trader_offer.clear()
	_feedback_text = ""
	_open_modal()
	_refresh_all()


func close_panel() -> void:
	if not _is_open:
		return
	_player_offer.clear()
	_trader_offer.clear()
	super.close_panel()


func _refresh_all() -> void:
	if GameState.run_state == null:
		return
	var rs: RunState = GameState.run_state
	var mev: Dictionary = WeatherSystem.get_market_event(rs.market_event_id)
	var neg: float = GameState.get_active_trade_negotiation_bonus()
	var neg_tag: String = "  |  卡蒂娅交涉加成 +12%" if neg > 1.01 else ""
	_market_lbl.text = "今日行情：%s%s" % [String(mev["title"]), neg_tag]

	_rebuild_stock(_trader_list, rs.visitor_state.get("trader_stock", {}), _trader_offer, "换 +1", "弗兰科今天已无剩余货物。")
	_rebuild_stock(_warehouse_list, rs.inventory, _player_offer, "出 +1", "公共仓库暂时空空如也。")
	_rebuild_offer_column(_trader_offer_list, _trader_offer, true)
	_rebuild_offer_column(_player_offer_list, _player_offer, false)

	var eval: Dictionary = DayEventDatabase.evaluate_barter_offer(
		_player_offer, _trader_offer, rs.market_event_id, neg
	)
	_scale_viz.set_state(float(eval["tilt"]), String(eval["tier"]))
	_verdict_lbl.text = String(eval["verdict"])
	match String(eval["tier"]):
		"great":
			_verdict_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_GOOD_GREEN)
		"fair":
			_verdict_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.84))
		"close":
			_verdict_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_ACCENT_ORANGE)
		"far":
			_verdict_lbl.add_theme_color_override("font_color", ShelterConstants.COLOR_DANGER_RED)
		_:
			_verdict_lbl.add_theme_color_override("font_color", Color(0.76, 0.75, 0.72))

	_trade_btn.disabled = not bool(eval["acceptable"])
	_clear_btn.disabled = _player_offer.is_empty() and _trader_offer.is_empty()
	_feedback_lbl.text = _feedback_text


func _rebuild_stock(list: VBoxContainer, stock: Dictionary, offer: Dictionary, action: String, empty_text: String) -> void:
	DynamicControls.clear(list)
	var market := GameState.run_state.market_event_id
	for iid in ItemDatabase.ITEM_ORDER:
		var key := String(iid)
		var total := int(stock.get(key, 0))
		if total <= 0:
			continue
		var remaining := total - int(offer.get(key, 0))
		var mult := WeatherSystem.get_market_price_multiplier(market, iid)
		var tag := " ↑" if mult > 1.05 else (" ↓" if mult < 0.95 else "")
		var caption := "%s%s  x%d" % [ItemDatabase.get_item_name(iid), tag, remaining]
		var row := ROW.instantiate() as ItemRow
		row.configure(iid, caption, _offer_one.bind(offer, key), action, remaining > 0)
		if remaining <= 0:
			row.get_node("%Count").add_theme_color_override("font_color", Color(0.50, 0.50, 0.48))
		list.add_child(row)
	if list.get_child_count() == 0:
		var empty := Label.new()
		empty.text = empty_text
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", Color(0.62, 0.62, 0.60))
		list.add_child(empty)


func _offer_one(offer: Dictionary, key: String) -> void:
	offer[key] = int(offer.get(key, 0)) + 1
	_feedback_text = ""
	_refresh_all()


func _rebuild_offer_column(list_v: VBoxContainer, offer_dict: Dictionary, is_trader_side: bool) -> void:
	DynamicControls.clear(list_v)
	var any_item: bool = false
	for iid in ItemDatabase.ITEM_ORDER:
		var k: String = String(iid)
		var q: int = int(offer_dict.get(k, 0))
		if q <= 0:
			continue
		any_item = true
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		list_v.add_child(hb)

		var lbl := Label.new()
		lbl.text = "%s x%d" % [ItemDatabase.get_item_name(iid), q]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.95, 0.94, 0.90))
		hb.add_child(lbl)

		var rm_btn: Button = ChalkIcons.make_dark_button("-1", Vector2(32.0, 22.0))
		rm_btn.pressed.connect(func() -> void:
			var next_q: int = int(offer_dict.get(k, 0)) - 1
			if next_q <= 0:
				offer_dict.erase(k)
			else:
				offer_dict[k] = next_q
			_feedback_text = ""
			_refresh_all()
		)
		hb.add_child(rm_btn)

	if not any_item:
		var ph := Label.new()
		ph.text = "（待选货物）" if is_trader_side else "（待添筹码）"
		ph.add_theme_font_size_override("font_size", 11)
		ph.add_theme_color_override("font_color", Color(0.52, 0.52, 0.50))
		list_v.add_child(ph)


func _on_confirm_trade_pressed() -> void:
	var res: Dictionary = GameState.execute_barter_trade(_player_offer, _trader_offer)
	_feedback_text = String(res.get("summary", ""))
	if bool(res.get("ok", false)):
		_player_offer.clear()
		_trader_offer.clear()
	_refresh_all()


func _on_dismiss_trader_pressed() -> void:
	close_panel()
	GameState.dismiss_trader()
