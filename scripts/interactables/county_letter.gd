class_name CountyLetter
extends InteractableBase

var site: StringName


static func letter_id(location: StringName) -> StringName:
	return StringName("letter_" + String(location))


func configure(location: StringName, data: Dictionary) -> void:
	site = location
	setup_base(letter_id(site), data.title, &"letter", data.floor, 0.65)
	register_to_state()


func has_urgent_alert() -> bool:
	return true


func get_action_tooltip() -> String:
	return "查看留言  ·  " + display_label


func get_work_status_text() -> String:
	return "读留言"


func reader_present() -> bool:
	if not is_inside_tree() or is_destroyed or GameState.get_active_location_id() != site:
		return false
	var actor := GameState.get_survivor(GameState.night_scavenger_id) as SurvivorAgent
	return is_instance_valid(actor) and actor.global_position.distance_to(
		get_interaction_stand_point(actor.global_position)) < 0.32


func complete_work(who: StringName) -> void:
	super.complete_work(who)
	if who == GameState.night_scavenger_id and reader_present():
		GameState.letter_panel_requested.emit(interactable_id)


func decide(key: String) -> bool:
	if not reader_present() or GameState.get_interactable(interactable_id) != self:
		return false
	var run := GameState.run_state
	if not CountyErrands.choose(run, site, GameState.night_scavenger_id, GameState.night_backpack, key):
		return false
	is_destroyed = true
	GameState.unregister_interactable(interactable_id)
	GameState.letter_resolved.emit()
	GameState.backpack_changed.emit()
	for id in run.get_alive_survivor_ids():
		GameState.survival_stats_changed.emit(id)
	GameState.emit_toast(get_bubble_world_pos(), CountyStories.effects(CountyStories.get_choice(site, key)), true)
	queue_free()
	return true
