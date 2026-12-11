class_name SurvivorSwitcherPanel
extends Control

## Bottom-right anchored container holding the two slightly tilted monochrome survivor cards
## (modeled directly on ref_01 & ref_02's iconic angled photo-stack switcher).

var _cards: Dictionary = {} # StringName -> SurvivorCard
var _card_order: Array[StringName] = []


func setup() -> void:
	name = "SurvivorSwitcherPanel"
	anchor_left = 1.0
	anchor_top = 1.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = -786.0
	offset_top = -160.0
	offset_right = -18.0
	offset_bottom = -12.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	GameState.survivor_registered.connect(_on_survivor_registered)
	GameState.selected_survivor_changed.connect(_on_selected_changed)
	GameState.survivor_state_changed.connect(_on_survivor_state_changed)
	GameState.survival_stats_changed.connect(_on_survival_stats_changed)
	GameState.away_helper_changed.connect(_on_away_helper_changed)

	for s in GameState.get_all_survivors():
		_on_survivor_registered(s)
	_on_selected_changed(GameState.selected_survivor_id)


func clear_cards() -> void:
	for k in _cards.keys():
		var c: Node = _cards[k]
		if is_instance_valid(c):
			if c.get_parent() != null:
				c.get_parent().remove_child(c)
			c.queue_free()
	_cards.clear()
	_card_order.clear()


func rebuild_from_state() -> void:
	clear_cards()
	for s in GameState.get_all_survivors():
		_on_survivor_registered(s)
	_on_selected_changed(GameState.selected_survivor_id)


func _on_survivor_registered(survivor: Node) -> void:
	if not (survivor is SurvivorAgent):
		return
	var agent := survivor as SurvivorAgent
	if _cards.has(agent.survivor_id):
		return

	var idx: int = _card_order.size()
	var card := SurvivorCard.new()
	card.setup(agent, idx + 1)
	card.card_clicked.connect(_on_card_clicked)
	card.card_double_clicked.connect(_on_card_double_clicked)
	card.bio_toggled.connect(_on_bio_toggled)
	add_child(card)

	_cards[agent.survivor_id] = card
	_card_order.append(agent.survivor_id)
	_layout_cards()


func _layout_cards() -> void:
	# Right-aligned layouts cleanly supporting 1 (night), 2 (initial day), and 3 (recruited Bruno!) cards
	if _card_order.size() == 1:
		var sid: StringName = _card_order[0]
		var card: SurvivorCard = _cards[sid]
		card.position = Vector2(506.0, 6.0)
		card.rotation_degrees = -1.6
		card.scale = Vector2(1.03, 1.03)
		card.set_selected_state(true)
		return

	var base_positions: Array[Vector2]
	var base_rotations: Array[float]
	if _card_order.size() == 2:
		base_positions = [
			Vector2(252.0, 6.0),
			Vector2(506.0, 10.0),
		]
		base_rotations = [-2.2, 1.6]
	else:
		base_positions = [
			Vector2(8.0, 10.0),
			Vector2(258.0, 5.0),
			Vector2(508.0, 10.0),
		]
		base_rotations = [-2.2, 1.4, -1.6]

	for i in range(_card_order.size()):
		var sid: StringName = _card_order[i]
		var card: SurvivorCard = _cards[sid]
		var slot: int = mini(i, base_positions.size() - 1)
		var is_sel: bool = (sid == GameState.selected_survivor_id)
		var is_away: bool = GameState.run_state != null and GameState.run_state.is_survivor_away_helping(sid)
		card.position = base_positions[slot] + (Vector2(0.0, -7.0) if is_sel else Vector2.ZERO)
		card.rotation_degrees = base_rotations[slot]
		card.scale = Vector2(1.04, 1.04) if is_sel else Vector2(0.96, 0.96)
		card.modulate = Color(0.65, 0.72, 0.68, 0.85) if is_away else Color.WHITE
		card.set_selected_state(is_sel)


func _on_away_helper_changed(_ah: Dictionary) -> void:
	for sid in _cards.keys():
		var card: SurvivorCard = _cards[sid]
		if is_instance_valid(card):
			card.refresh_survival_tags()
			if GameState.run_state != null and GameState.run_state.is_survivor_away_helping(sid):
				card.update_status("外出助人 · 傍晚归来", true)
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


func close_all_bio_popovers() -> void:
	for sid in _cards.keys():
		var card: SurvivorCard = _cards[sid] as SurvivorCard
		if is_instance_valid(card):
			card.close_bio_popover()


func _on_card_clicked(survivor_id: StringName) -> void:
	# Single click selects a different survivor; keep follow untouched on same card so double-click toggles cleanly!
	if GameState.selected_survivor_id != survivor_id:
		GameState.select_survivor(survivor_id)


func _on_card_double_clicked(survivor_id: StringName) -> void:
	if GameState.selected_survivor_id != survivor_id:
		GameState.select_survivor(survivor_id)
	GameState.request_focus_survivor(survivor_id)
