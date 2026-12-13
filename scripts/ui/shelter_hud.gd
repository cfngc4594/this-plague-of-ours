class_name ShelterHud
extends CanvasLayer

const OutbreakStrip := preload("res://scripts/ui/outbreak_strip.gd")
var outbreak_strip: OutbreakStrip
const StoryInterlude := preload("res://scripts/ui/story_interlude.gd")

## Top-level crisp UI CanvasLayer (layer = 10, cleanly above the CharcoalOverlay at layer = 5).
## Screen-space controls for the daytime shelter and night scavenging.
## - Top-left time ticket and day or night action ribbons
## - Top-right utility menu with visual settings, saves and controls
## - World-projected interaction bubbles, contextual multi-action popup, placement slot badges & toasts
## - Bottom-right survivor portraits and personal journals
## - Modal chalkboard panels: Daytime Loot, Night Dual-Column Loot/Backpack, Inventory, Crafting, Overnight Prep

signal interactable_bubble_activated(interactable: InteractableBase, is_double_click: bool)
signal interactable_action_selected(interactable: InteractableBase, action_id: StringName)
signal npc_attack_activated(npc: NightNpcAgent)
signal build_slot_chosen(slot_id: StringName)
signal craft_confirmed(station_id: StringName, recipe_id: StringName, quantity: int)
signal overnight_confirmed(assignments: Dictionary)
signal night_scavenge_started(scavenger_id: StringName, location_id: StringName, assignments: Dictionary, packed_backpack: BackpackInventory)
signal morning_continued()
signal restart_game_requested()
signal new_run_mode_requested(target_days: int)
signal drill_requested()
signal drill_exit_requested()
signal endless_mode_requested()
signal front_door_alert_pressed()
signal run_to_exit_pressed()
signal load_save_pressed()
signal new_game_pressed()

var _camera: Camera3D
var save_path := SaveManager.DEFAULT_SAVE_PATH:
	set(path):
		save_path = path
		if is_node_ready():
			controls.set_has_save(SaveManager.has_save(path))

var _bubbles: Dictionary = {}
var _npc_bubbles: Dictionary = {}
var _slot_badges: Dictionary = {}
var _build_slot_manager: BuildSlotManager

@onready var sound_wave_layer: SoundWaveLayer = $HudRoot/SoundWaveLayer
@onready var _bubbles_root: Control = $HudRoot/WorldBubbles
@onready var _npc_bubbles_root: Control = $HudRoot/NpcBubbles
@onready var _slot_badges_root: Control = $HudRoot/BuildSlotBadges
@onready var _toast_layer: WorldToastLayer = $HudRoot/WorldToastLayer
@onready var _switcher_panel: SurvivorSwitcherPanel = $HudRoot/SurvivorSwitcher
@onready var _day_top_bar: DayTopBar = $HudRoot/DayHUD
@onready var _night_top_bar: NightTopBar = $HudRoot/NightHUD
@onready var controls: HudControls = $HudRoot/Controls
@onready var action_choice_popup: ActionChoicePopup = $HudRoot/ActionChoicePopup
@onready var _modals_root: Control = $HudRoot/ModalsRoot
@onready var loot_panel: LootPanel = $HudRoot/ModalsRoot/LootPanel
@onready var letter_panel: CountyLetterPanel = $HudRoot/ModalsRoot/CountyLetterPanel
@onready var night_loot_panel: NightLootPanel = $HudRoot/ModalsRoot/NightLootPanel
@onready var inventory_panel: InventoryPanel = $HudRoot/ModalsRoot/InventoryPanel
@onready var crafting_panel: CraftingPanel = $HudRoot/ModalsRoot/CraftingPanel
@onready var overnight_panel: OvernightPanel = $HudRoot/ModalsRoot/OvernightPanel
@onready var trade_panel: TradePanel = $HudRoot/ModalsRoot/TradePanel
@onready var visitor_event_panel: VisitorEventPanel = $HudRoot/ModalsRoot/VisitorEventPanel
@onready var radio_panel: RadioPanel = $HudRoot/ModalsRoot/RadioPanel
@onready var epilogue_panel: EpiloguePanel = $HudRoot/ModalsRoot/EpiloguePanel
@onready var return_care: ReturnCarePanel = $HudRoot/ModalsRoot/ReturnCarePanel
@onready var new_run_dialog: NewRunDialog = $HudRoot/ModalsRoot/NewRunDialog
@onready var audio_settings_panel: AudioSettingsPanel = $HudRoot/ModalsRoot/AudioSettingsPanel
@onready var story: StoryInterlude = $StoryInterlude


func setup(camera: Camera3D, slot_manager: BuildSlotManager) -> void:
	_camera = camera
	_build_slot_manager = slot_manager
	$HudRoot.theme = ChalkIcons.get_ui_theme()
	story.visibility_changed.connect(func() -> void: $HudRoot.visible = not story.visible)
	for panel in _modals_root.get_children():
		if panel.has_node("Backdrop"):
			panel.visibility_changed.connect(_sync_focus)
	sound_wave_layer.setup(camera)
	action_choice_popup.setup(camera)
	action_choice_popup.action_chosen.connect(interactable_action_selected.emit)
	# These menus do not pause the world. Consume trackpad input only over
	# their panels, after sliders and action buttons have had first refusal.
	audio_settings_panel.get_node("PanelBox").gui_input.connect(_on_menu_input)
	action_choice_popup.get_node("%Panel").gui_input.connect(_on_menu_input)
	_toast_layer.setup(camera)
	_day_top_bar.setup()
	_day_top_bar.our_things_pressed.connect(open_inventory_panel)
	_day_top_bar.end_day_pressed.connect(_end_day_or_drill)
	_day_top_bar.front_door_alert_pressed.connect(front_door_alert_pressed.emit)
	_night_top_bar.setup()
	_night_top_bar.backpack_pressed.connect(open_night_backpack_panel)
	_night_top_bar.run_to_exit_pressed.connect(run_to_exit_pressed.emit)
	_switcher_panel.setup()
	controls.setup(camera)
	get_viewport().size_changed.connect(_layout_hud, CONNECT_DEFERRED)
	_layout_hud()
	controls.audio_pressed.connect(audio_settings_panel.toggle_panel)
	controls.load_pressed.connect(load_save_pressed.emit)
	controls.new_run_pressed.connect(_open_new_run_dialog)

	crafting_panel.craft_requested.connect(craft_confirmed.emit)
	overnight_panel.overnight_confirmed.connect(overnight_confirmed.emit)
	overnight_panel.night_scavenge_started.connect(night_scavenge_started.emit)
	overnight_panel.morning_continued.connect(morning_continued.emit)
	overnight_panel.restart_game_requested.connect(restart_game_requested.emit)
	overnight_panel.epilogue_panel = epilogue_panel
	epilogue_panel.new_run_requested.connect(func(days: int) -> void:
		overnight_panel.close_panel()
		new_run_mode_requested.emit(days)
	)
	epilogue_panel.endless_mode_requested.connect(func() -> void:
		overnight_panel.close_panel()
		endless_mode_requested.emit()
	)
	new_run_dialog.new_run_mode_selected.connect(new_run_mode_requested.emit)
	new_run_dialog.drill_requested.connect(drill_requested.emit)

	GameState.interactable_registered.connect(_on_interactable_registered)
	GameState.interactable_removed.connect(_on_interactable_removed)
	GameState.npc_registered.connect(_on_npc_registered)
	GameState.npc_removed.connect(_on_npc_removed)
	GameState.loot_panel_requested.connect(_on_loot_panel_requested)
	GameState.letter_panel_requested.connect(_on_letter_requested)
	GameState.night_loot_panel_requested.connect(_on_night_loot_panel_requested)
	GameState.backpack_panel_requested.connect(open_night_backpack_panel)
	GameState.workshop_panel_requested.connect(_on_workshop_panel_requested)
	GameState.stove_panel_requested.connect(_on_stove_panel_requested)
	GameState.inventory_panel_requested.connect(open_inventory_panel)
	GameState.trade_panel_requested.connect(_on_trade_panel_requested)
	GameState.visitor_event_panel_requested.connect(_on_visitor_event_panel_requested)
	GameState.radio_panel_requested.connect(_on_radio_panel_requested)
	GameState.placement_mode_started.connect(_on_placement_mode_started)
	GameState.placement_mode_ended.connect(_on_placement_mode_ended)
	GameState.day_end_requested.connect(_on_day_end_requested)
	GameState.game_mode_changed.connect(_on_game_mode_changed)

	for item in GameState.get_all_interactables():
		_on_interactable_registered(item)
	for npc in GameState.get_all_npcs():
		_on_npc_registered(npc)


func attach_watch(world: WorldRoot, camera: ShelterCamera) -> void:
	outbreak_strip = OutbreakStrip.new()
	$HudRoot.add_child(outbreak_strip)
	$HudRoot.move_child(outbreak_strip, controls.get_index())
	outbreak_strip.setup(world, camera, controls.get_node("%Actions"))
	controls.bite_alert = outbreak_strip.alert
	outbreak_strip.alert.visibility_changed.connect(controls.place_follow_badge)
	outbreak_strip.alert.item_rect_changed.connect(controls.place_follow_badge)


func _layout_hud() -> void:
	var extent := get_viewport().get_visible_rect().size
	var compact := extent.y < 620
	_day_top_bar.fit_layout(compact)
	_night_top_bar.fit_layout(compact)
	controls.fit_layout(compact)


# Audio and contextual menus keep the underlying room playable and sharp.
func _sync_focus() -> void:
	var soften := false
	for panel in _modals_root.get_children():
		if panel.has_node("Backdrop") and panel.is_visible_in_tree():
			soften = true
			break
	$HudRoot/ModalCopy.visible = soften
	$HudRoot/SoftFocus.visible = soften


func _on_menu_input(event: InputEvent) -> void:
	if event is InputEventGesture:
		get_viewport().set_input_as_handled()


func _open_new_run_dialog() -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	if GameState.is_turning_drill():
		drill_requested.emit()
	else:
		new_run_dialog.open_panel()


func _end_day_or_drill() -> void:
	if GameState.is_turning_drill():
		drill_exit_requested.emit()
	else:
		GameState.request_end_day(false)


func clear_dynamic_world_ui() -> void:
	action_choice_popup.close_popup()
	_clear_widgets(_bubbles)
	_clear_widgets(_npc_bubbles)
	_clear_widgets(_slot_badges)
	sound_wave_layer.clear_waves()
	_toast_layer.clear_feedback()
	_switcher_panel.clear_cards()
	_build_slot_manager = null


# Remove controls from hit testing now, even if a button triggered the
# transition. Godot can finish dispatching the current event before freeing.
func _clear_widgets(widgets: Dictionary) -> void:
	for widget in widgets.values():
		DynamicControls.discard(widget)
	widgets.clear()


func sync_after_world_rebuild(slot_manager: BuildSlotManager) -> void:
	_build_slot_manager = slot_manager
	controls.set_has_save(SaveManager.has_save(save_path))


func open_inventory_panel() -> void:
	if GameState.is_night_scavenge_active():
		open_night_backpack_panel()
		return
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	GameState.cancel_placement_mode()
	inventory_panel.open_panel()


func open_night_backpack_panel() -> void:
	if not GameState.is_night_scavenge_active() or overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	night_loot_panel.open_backpack_only()


func close_action_popup() -> bool:
	if action_choice_popup != null and action_choice_popup.is_popup_open():
		action_choice_popup.close_popup()
		return true
	return false


func close_non_overnight_modals() -> bool:
	var closed_any := _switcher_panel.close_all_bio_popovers()
	closed_any = controls.close_menu() or closed_any
	closed_any = close_action_popup() or closed_any
	for panel in _modals_root.get_children():
		if panel is ModalPanel and panel.is_panel_open():
			panel.close_panel()
			closed_any = true
	return closed_any


func toggle_controls_hint() -> void:
	controls.toggle_hint()


func _on_game_mode_changed(mode: int, location_id: StringName) -> void:
	var night := mode == GameState.GameMode.NIGHT_SCAVENGE
	controls.set_night_mode(night)
	_day_top_bar.visible = not night
	_night_top_bar.visible = night
	if night:
		_night_top_bar.show_location(location_id)


func _on_loot_panel_requested(container_id: StringName, title: String) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	loot_panel.open_for_container(container_id, title)


func _on_letter_requested(letter_id: StringName) -> void:
	if overnight_panel.is_panel_open() or not GameState.is_night_scavenge_active():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	letter_panel.open_for_notice(letter_id)


func _on_night_loot_panel_requested(container_id: StringName, title: String) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	night_loot_panel.open_for_container(container_id, title)


func _on_workshop_panel_requested(station_id: StringName) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	var has_slot: bool = _build_slot_manager != null and not _build_slot_manager.get_available_slots().is_empty()
	var bench := GameState.get_interactable(station_id) as SimpleWorkshop
	crafting_panel.open_for_station(bench.station_type if bench else &"workshop", station_id, has_slot)


func _on_stove_panel_requested(station_id: StringName) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	crafting_panel.open_for_station(&"stove", station_id, false)


func _on_trade_panel_requested() -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	trade_panel.open_panel()


func _on_visitor_event_panel_requested(event_id: String) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -5.0, 0.05, 0.12)
	visitor_event_panel.open_for_event(event_id)


func _on_radio_panel_requested(broadcast: Dictionary) -> void:
	if overnight_panel.is_panel_open():
		return
	close_non_overnight_modals()
	radio_panel.open_with_broadcast(broadcast)


func _on_day_end_requested(forced_by_clock: bool) -> void:
	if GameState.is_turning_drill():
		drill_exit_requested.emit()
		return
	close_non_overnight_modals()
	AudioManager.play_sfx(&"ui_paper", -4.5, 0.04, 0.15)
	overnight_panel.open_assignment(forced_by_clock)


func _on_placement_mode_started(recipe_id: StringName, _facility_type: StringName) -> void:
	controls.set_placement(recipe_id)
	_rebuild_slot_badges()


func _on_placement_mode_ended() -> void:
	controls.set_placement(&"")
	_clear_widgets(_slot_badges)


func _rebuild_slot_badges() -> void:
	_clear_widgets(_slot_badges)
	if _build_slot_manager == null:
		return

	for cfg in _build_slot_manager.get_available_slots():
		var sid := StringName(cfg["id"])
		var btn: Button = ChalkIcons.make_paper_button("在此建造", true, Vector2(102, 36))
		btn.pressed.connect(func() -> void: build_slot_chosen.emit(sid))
		_slot_badges_root.add_child(btn)
		_slot_badges[sid] = btn


func _process(_delta: float) -> void:
	if not _slot_badges.is_empty() and is_instance_valid(_camera) and _build_slot_manager != null:
		for sid in _slot_badges.keys():
			var btn: Button = _slot_badges[sid]
			if not is_instance_valid(btn):
				continue
			var wp: Vector3 = _build_slot_manager.get_slot_world_pos(sid) + Vector3(0.0, 1.05, 0.5)
			if _camera.is_position_behind(wp):
				btn.visible = false
			else:
				btn.visible = true
				var sp: Vector2 = _camera.unproject_position(wp)
				btn.position = sp - btn.size * 0.5


func _on_interactable_registered(item: Node) -> void:
	if not (item is InteractableBase):
		return
	var inter := item as InteractableBase
	if _bubbles.has(inter.interactable_id):
		return
	var bubble := preload("res://scenes/ui/interaction_bubble.tscn").instantiate() as WorldInteractionBubble
	bubble.talk_target_at = $HudRoot/WorldToastLayer/Voices.talk_target_at
	bubble.setup(inter, _camera)
	bubble.bubble_clicked.connect(_on_bubble_clicked)
	bubble.bubble_hover_changed.connect(_on_bubble_hover_changed)
	_bubbles_root.add_child(bubble)
	_bubbles[inter.interactable_id] = bubble


func _on_interactable_removed(interactable_id: StringName) -> void:
	var bubble: WorldInteractionBubble = _bubbles.get(interactable_id, null)
	DynamicControls.discard(bubble)
	_bubbles.erase(interactable_id)
	_toast_layer.set_hover_tooltip(false, "", Vector2.ZERO)


func _on_bubble_clicked(interactable: InteractableBase, is_double_click: bool) -> void:
	interactable_bubble_activated.emit(interactable, is_double_click)


func _on_bubble_hover_changed(interactable: InteractableBase, hovered: bool, screen_pos: Vector2) -> void:
	if hovered and is_instance_valid(interactable):
		_toast_layer.set_hover_tooltip(true, interactable.get_action_tooltip(), screen_pos)
	else:
		_toast_layer.set_hover_tooltip(false, "", Vector2.ZERO)


func _on_npc_registered(npc_node: Node) -> void:
	if not (npc_node is NightNpcAgent):
		return
	var npc := npc_node as NightNpcAgent
	if _npc_bubbles.has(npc.npc_id):
		return
	var bubble := preload("res://scenes/ui/npc_target_bubble.tscn").instantiate() as NpcTargetBubble
	bubble.setup(npc, _camera)
	if outbreak_strip and npc is InfectedAgent:
		bubble.response = outbreak_strip.current_response()
	bubble.npc_clicked.connect(func(clicked_npc: NightNpcAgent) -> void:
		npc_attack_activated.emit(clicked_npc)
	)
	bubble.npc_hover_changed.connect(func(hovered_npc: NightNpcAgent, hovered: bool, screen_pos: Vector2) -> void:
		if hovered and is_instance_valid(hovered_npc):
			_toast_layer.set_hover_tooltip(true, bubble.get_action_tooltip(), screen_pos)
		else:
			_toast_layer.set_hover_tooltip(false, "", Vector2.ZERO)
	)
	_npc_bubbles_root.add_child(bubble)
	_npc_bubbles[npc.npc_id] = bubble


func _on_npc_removed(npc_id: StringName) -> void:
	var bubble: NpcTargetBubble = _npc_bubbles.get(npc_id, null)
	DynamicControls.discard(bubble)
	_npc_bubbles.erase(npc_id)
	_toast_layer.set_hover_tooltip(false, "", Vector2.ZERO)
