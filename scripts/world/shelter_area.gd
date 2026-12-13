class_name ShelterArea
extends GameplayArea

## Only the shelter has construction slots, a front door and a persistent team.
var watch: ShelterWatch
@onready var build_slots: BuildSlotManager = $BuildSlotManager


func _floor_of(node: Node3D) -> int:
	return nav_graph.get_floor_index(nav_graph.snap_y_to_floor(node.global_position.y))


func populate() -> void:
	shelter_builder.build_shelter()
	nav_graph.build_default_shelter_graph()
	nav_debug.setup(nav_graph)
	var rs := GameState.run_state
	var mats := shelter_builder.materials
	var details := preload("res://scripts/world/building/shelter_details.gd").new()
	add_child(details)
	details.build(mats)
	_spawn_doors(ShelterLayoutConfig.get_partition_walls())

	var workshop: SimpleWorkshop = $Interactables/Workshop
	workshop.build_workshop(ShelterLayoutConfig.WORKSHOP_ID, _floor_of(workshop), workshop.position, mats)
	var front_door: FrontDoorVisitor = $Interactables/FrontDoor
	front_door.build_front_door(mats, _floor_of(front_door))

	# Exterior wall breaches (boardable for home defense & insulation)
	for b_cfg in ShelterLayoutConfig.get_wall_breaches():
		var bid := StringName(b_cfg["id"])
		var breach := _props.breach_scene.instantiate() as WallBreach
		_props.add_child(breach)
		breach.build_breach(b_cfg, mats, rs.is_breach_patched(bid))

	_spawn_props(ShelterLayoutConfig.get_prop_interactables())
	build_slots.setup(_props, mats)
	GameState.survivor_recruited.connect(_on_survivor_recruited)
	GameState.away_helper_changed.connect(_on_away_helper_changed)

	# Restore the entire living roster, including recruits and away helpers.
	for sid in rs.get_roster_ids():
		var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(sid)
		if cfg.is_empty():
			continue
		var st: SurvivorSurvivalState = rs.get_survivor_state(sid)
		if st != null and not st.is_alive:
			continue
		var agent := _spawn_survivor(cfg)
		if rs.is_survivor_away_helping(sid):
			agent.visible = false
	_sync_away_helper_selection()
	if rs.outbreak:
		response = OutbreakResponse.new()
		_spawn_props(OutbreakSites.apartment_shadows())
		watch = ShelterWatch.new()
		watch.name = "ShelterWatch"
		add_child(watch)
		watch.setup(front_door, nav_graph)
		_resume_outbreak(rs.outbreak.home)


func _exit_tree() -> void:
	if GameState.survivor_recruited.is_connected(_on_survivor_recruited):
		GameState.survivor_recruited.disconnect(_on_survivor_recruited)
	if GameState.away_helper_changed.is_connected(_on_away_helper_changed):
		GameState.away_helper_changed.disconnect(_on_away_helper_changed)


func _on_survivor_recruited(survivor_id: StringName) -> void:
	if GameState.is_night_scavenge_active():
		return
	if GameState.get_survivor(survivor_id) != null:
		return
	var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(survivor_id)
	if cfg.is_empty():
		return
	var point: Marker3D = $ArrivalPoints/Recruit
	_spawn_survivor(cfg, {"floor": _floor_of(point), "x": point.global_position.x, "facing": 1.0})


func _on_away_helper_changed(away_dict: Dictionary) -> void:
	var away_sid := StringName(String(away_dict.get("survivor_id", "")))
	for s in GameState.get_all_survivors():
		if not (s is SurvivorAgent):
			continue
		var ag := s as SurvivorAgent
		var is_away: bool = (away_sid != &"" and ag.survivor_id == away_sid)
		if is_away:
			ag.interrupt_current_task(false)
			ag.visible = false
		elif not ag.visible:
			ag.return_from_helping($ArrivalPoints/ReturningHelper.global_position)
	_sync_away_helper_selection()


func _sync_away_helper_selection() -> void:
	if GameState.run_state == null:
		return
	if GameState.selected_survivor_id == &"" or GameState.run_state.is_survivor_away_helping(GameState.selected_survivor_id):
		for s in GameState.get_all_survivors():
			if s is SurvivorAgent and not GameState.run_state.is_survivor_away_helping((s as SurvivorAgent).survivor_id):
				GameState.select_survivor((s as SurvivorAgent).survivor_id)
				return


func capture_outbreak() -> void:
	if not watch:
		return
	var data := watch.capture()
	var hiding := {}
	for actor in GameState.get_all_survivors():
		if actor is SurvivorAgent and actor.is_hiding():
			hiding[String(actor.survivor_id)] = {
				"alcove": String(actor.get_active_interactable().interactable_id),
				"hidden": actor.is_hiding_undetected(),
			}
	data["hiding"] = hiding
	data["selected"] = String(GameState.selected_survivor_id)
	data["response"] = response.snapshot()
	GameState.run_state.outbreak.home = data


func _resume_outbreak(data: Dictionary) -> void:
	if data.is_empty() or data.get("day", -1) != GameState.run_state.day:
		return
	watch.resume(data)
	if data.get("response") is Dictionary:
		response.restore(data.response, nav_graph)
	if data.get("hiding") is Dictionary:
		for id in data.hiding:
			var actor := GameState.get_survivor(StringName(id)) as SurvivorAgent
			if not actor or not actor.visible or not data.hiding[id] is Dictionary:
				continue
			var record: Dictionary = data.hiding[id]
			var place := GameState.get_interactable(StringName(record.get("alcove", ""))) as HidingAlcove
			if place:
				actor.resume_hiding(place, record.get("hidden", false))
	GameState.select_survivor(StringName(data.get("selected", "")))
