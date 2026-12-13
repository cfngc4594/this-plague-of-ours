class_name SurvivorSwitcherPanel
extends Control

## Keep roster order stable as the selected photograph opens into a full card.

var _cards: Dictionary = {} # StringName -> SurvivorCard
var _card_order: Array[StringName] = []


func setup() -> void:
	get_viewport().size_changed.connect(_layout_cards, CONNECT_DEFERRED)
	GameState.survivor_registered.connect(_on_survivor_registered)
	GameState.survivor_removed.connect(rebuild_from_state)
	GameState.selected_survivor_changed.connect(_on_selected_changed)
	GameState.survivor_state_changed.connect(_on_survivor_state_changed)
	GameState.survival_stats_changed.connect(_on_survival_stats_changed)
	GameState.away_helper_changed.connect(_on_away_helper_changed)

	rebuild_from_state()


func clear_cards() -> void:
	for card in _cards.values():
		DynamicControls.discard(card)
	_cards.clear()
	_card_order.clear()


func rebuild_from_state() -> void:
	clear_cards()
	for survivor in GameState.get_all_survivors():
		_on_survivor_registered(survivor)
	_on_selected_changed(GameState.selected_survivor_id)


func _on_survivor_registered(survivor: Node) -> void:
	if not (survivor is SurvivorAgent):
		return
	var agent := survivor as SurvivorAgent
	if _cards.has(agent.survivor_id):
		return

	var idx: int = _card_order.size()
	var card := preload("res://scenes/ui/survivor_card.tscn").instantiate() as SurvivorCard
	card.card_clicked.connect(_on_card_clicked)
	card.card_double_clicked.connect(_on_card_double_clicked)
	card.bio_toggled.connect(_on_bio_toggled)
	add_child(card)
	card.setup(agent, idx + 1)

	_cards[agent.survivor_id] = card
	_card_order.append(agent.survivor_id)
	_layout_cards()


func _layout_cards() -> void:
	# Anchor the stack to the lower right and keep a generous click target on
	# every photograph. Only the unprinted margins overlap.
	var viewport_size := get_viewport_rect().size
	var right := size.x - 5.0
	for i in range(_card_order.size() - 1, -1, -1):
		var sid: StringName = _card_order[i]
		var card: SurvivorCard = _cards[sid]
		var active := sid == GameState.selected_survivor_id or _card_order.size() == 1
		var away := GameState.run_state != null and GameState.run_state.is_survivor_away_helping(sid)
		card.set_selected_state(active)
		card.fit_layout(viewport_size)
		card.position = Vector2(right - card.size.x, size.y - card.size.y - (13.0 if active else 1.0))
		card.rotation_degrees = -1.25 if active else (1.4 if i % 2 else -1.75)
		card.modulate = Color(0.65, 0.72, 0.68, 0.85) if away else Color.WHITE
		right -= card.size.x - 6.0

	# Scale the entire row only when the actual roster needs it. Individual
	# cards keep their own hover animation and the same inset on either side.
	var row_width := size.x - right + 6.0
	pivot_offset = size
	scale = Vector2.ONE * clampf((viewport_size.x + 2.0 * offset_right) / row_width, 0.1, 1.0)


func _on_away_helper_changed(_ah: Dictionary) -> void:
	for sid in _cards.keys():
		var card: SurvivorCard = _cards[sid]
		if is_instance_valid(card):
			card.refresh_survival_tags()
			if GameState.run_state != null and GameState.run_state.is_survivor_away_helping(sid):
				card.update_status("傍晚归来", true)
	_layout_cards()


func _on_selected_changed(_selected_id: StringName) -> void:
	_layout_cards()


func _on_survivor_state_changed(survivor_id: StringName, state_label: String, is_busy: bool) -> void:
	var card: SurvivorCard = _cards.get(survivor_id, null)
	if card != null:
		card.update_status(state_label, is_busy)


func _on_survival_stats_changed(survivor_id: StringName) -> void:
	var card: SurvivorCard = _cards.get(survivor_id, null)
	if card != null:
		card.refresh_survival_tags()


func _on_bio_toggled(opened_id: StringName) -> void:
	for sid in _cards.keys():
		if sid != opened_id:
			(_cards[sid] as SurvivorCard).close_bio_popover()


func close_all_bio_popovers() -> bool:
	var closed := false
	for sid in _cards.keys():
		var card: SurvivorCard = _cards[sid] as SurvivorCard
		if is_instance_valid(card):
			closed = card.close_bio_popover() or closed
	return closed


func _on_card_clicked(survivor_id: StringName) -> void:
	# Single click selects a different survivor; keep follow untouched on same card so double-click toggles cleanly!
	if GameState.selected_survivor_id != survivor_id:
		GameState.select_survivor(survivor_id)


func _on_card_double_clicked(survivor_id: StringName) -> void:
	if GameState.selected_survivor_id != survivor_id:
		GameState.select_survivor(survivor_id)
	GameState.request_focus_survivor(survivor_id)
