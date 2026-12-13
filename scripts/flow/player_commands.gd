class_name PlayerCommands
extends Node

## Routes camera, HUD and keyboard commands to the current area. No actor or
## navigation reference is cached across a day/night transition.
const ActorOverlay := preload("res://scripts/ui/actor_overlay.gd")
var actors: ActorOverlay
var _world: WorldRoot
var shelter_camera: ShelterCamera
var shelter_hud: ShelterHud


func setup(world: WorldRoot, camera: ShelterCamera, hud: ShelterHud) -> void:
	_world = world
	shelter_camera = camera
	shelter_hud = hud
	shelter_camera.floor_clicked.connect(on_floor_clicked)
	shelter_camera.right_clicked.connect(_on_right_clicked)
	shelter_hud.interactable_bubble_activated.connect(on_interactable_bubble_activated)
	shelter_hud.interactable_action_selected.connect(_on_interactable_action_selected)
	shelter_hud.npc_attack_activated.connect(_on_npc_attack_activated)
	shelter_hud.build_slot_chosen.connect(_on_build_slot_chosen)
	shelter_hud.craft_confirmed.connect(on_craft_confirmed)
	shelter_hud.front_door_alert_pressed.connect(_on_front_door_alert_pressed)
	shelter_hud.run_to_exit_pressed.connect(command_run_to_exit)


## Finds the nearest reachable ExitZone in the active night location and runs the scavenger to it.
func command_run_to_exit() -> bool:
	if not GameState.is_night_scavenge_active():
		return false
	if shelter_hud != null:
		shelter_hud.close_non_overnight_modals()

	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return false
	var agent := selected as SurvivorAgent

	var best_exit: ExitZone = null
	var best_dist: float = INF
	for item in GameState.get_all_interactables():
		if item is ExitZone:
			var ez := item as ExitZone
			var stand: Vector3 = ez.get_interaction_stand_point(agent.global_position)
			var segs: Array[NavGraph.PathSegment] = _world.area.nav_graph.find_path(agent.global_position, stand)
			var dist: float = 0.0 if agent.global_position.distance_to(stand) <= 0.25 else (_world.area.nav_graph.get_path_length(segs) if not segs.is_empty() else INF)
			if dist < best_dist:
				best_dist = dist
				best_exit = ez

	if best_exit == null:
		return false

	if shelter_camera != null:
		shelter_camera.focus_on_node(agent)
	GameState.emit_toast(agent.global_position + Vector3(0.0, 2.0, 0.0), "全速跑向撤离出口！", true)
	return agent.command_interact_with(best_exit, true, &"default")


# ---- Gameplay Dispatch Handlers ----

func on_floor_clicked(screen_pos: Vector2, is_double_click: bool) -> void:
	if GameState.is_modal_open():
		return
	if shelter_hud != null:
		shelter_hud.close_action_popup()

	if actors and actors.handle_click(screen_pos):
		return

	var plane_hit: Dictionary = shelter_camera.screen_to_play_plane(screen_pos)
	if not plane_hit.get("hit", false):
		return

	if GameState.is_placement_mode and not GameState.is_night_scavenge_active():
		var slot_id: StringName = _world.build_slots.pick_slot_at_play_point(plane_hit["pos"])
		if slot_id != &"":
			_on_build_slot_chosen(slot_id)
		return

	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	if GameState.run_state != null and GameState.run_state.is_survivor_away_helping(agent.survivor_id):
		return

	var picked: Dictionary = _world.area.nav_graph.pick_floor_point_in_world(plane_hit["pos"])
	if not picked.get("valid", false):
		return

	var target_pos: Vector3 = picked["pos"]
	if agent.command_move_to(target_pos, is_double_click):
		GameState.floor_click_feedback.emit(target_pos, is_double_click)
		# In Night Scavenging, issuing a move order smoothly resumes follow if paused by drag-scouting!
		if GameState.is_night_scavenge_active() and shelter_camera != null:
			shelter_camera.focus_on_node(agent)


func _on_right_clicked(_screen_pos: Vector2) -> void:
	if shelter_hud != null:
		shelter_hud.close_action_popup()
	if GameState.is_placement_mode:
		GameState.cancel_placement_mode()


func on_interactable_bubble_activated(interactable: InteractableBase, is_double_click: bool) -> void:
	if GameState.is_modal_open() or GameState.is_placement_mode:
		return
	if not is_instance_valid(interactable) or not interactable.can_interact():
		return

	# Multi-action interactables (Night closed/locked doors & locked cabinets) open contextual action menu!
	var actions: Array[Dictionary] = interactable.get_context_actions()
	if not actions.is_empty():
		if shelter_hud != null and shelter_hud.action_choice_popup != null:
			shelter_hud.action_choice_popup.open_for_interactable(interactable)
		return

	if shelter_hud != null:
		shelter_hud.close_action_popup()

	# Stations (Workshop, Stove) and already-open loot containers open their UI panel directly
	if interactable.opens_modal_directly():
		interactable.open_modal()
		return

	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	if agent.command_interact_with(interactable, is_double_click, &"default"):
		if GameState.is_night_scavenge_active() and shelter_camera != null:
			shelter_camera.focus_on_node(agent)


func _on_interactable_action_selected(interactable: InteractableBase, action_id: StringName) -> void:
	if GameState.is_modal_open() or not is_instance_valid(interactable):
		return
	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	if agent.command_interact_with(interactable, false, action_id):
		if GameState.is_night_scavenge_active() and shelter_camera != null:
			shelter_camera.focus_on_node(agent)


func _on_npc_attack_activated(npc: NightNpcAgent) -> void:
	if GameState.is_modal_open() or not is_instance_valid(npc) or npc.is_downed():
		return
	if shelter_hud != null:
		shelter_hud.close_action_popup()
	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	if npc is InfectedAgent and not GameState.is_combat_mode() and _world.area.response:
		_world.area.response.evade(agent, npc)
		return
	if agent.command_attack_npc(npc):
		if GameState.is_night_scavenge_active() and shelter_camera != null:
			shelter_camera.focus_on_node(agent)


func on_craft_confirmed(station_id: StringName, recipe_id: StringName, quantity: int = 1) -> void:
	var recipe: Dictionary = RecipeDatabase.get_recipe(recipe_id)
	if recipe.is_empty():
		return

	if recipe["result_type"] == &"facility":
		GameState.start_placement_mode(recipe_id)
		return

	var selected: Node = GameState.get_selected_survivor()
	if not is_instance_valid(selected) or not (selected is SurvivorAgent):
		return
	var agent := selected as SurvivorAgent
	var station: Node = GameState.get_interactable(station_id)
	if not is_instance_valid(station):
		return

	var prepared: bool = false
	if station is SimpleWorkshop:
		prepared = (station as SimpleWorkshop).prepare_item_recipe(recipe_id, agent.survivor_id, quantity)
	elif station is CrudeStove:
		prepared = (station as CrudeStove).prepare_cooking_recipe(recipe_id, agent.survivor_id, quantity)

	if prepared:
		agent.command_interact_with(station as InteractableBase, false)


func _on_build_slot_chosen(slot_id: StringName) -> void:
	if GameState.is_placement_mode and _world.build_slots != null:
		_world.build_slots.place_facility_on_slot(slot_id, GameState.active_placement_recipe_id)


func _on_front_door_alert_pressed() -> void:
	shelter_camera.frame_front_door(GameState.get_front_door_position())


func handle_key(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return

	if shelter_hud and shelter_hud.return_care.is_panel_open() and key.keycode != KEY_M:
		if key.keycode == KEY_ESCAPE:
			shelter_hud.return_care.cancel()
		get_viewport().set_input_as_handled()
		return

	if key.keycode == KEY_ESCAPE:
		if shelter_hud != null and shelter_hud.close_non_overnight_modals():
			get_viewport().set_input_as_handled()
			return
		if GameState.is_overnight_active and shelter_hud != null and shelter_hud.overnight_panel != null:
			shelter_hud.overnight_panel._on_back_pressed()
			get_viewport().set_input_as_handled()
			return
		if GameState.is_placement_mode:
			GameState.cancel_placement_mode()
			get_viewport().set_input_as_handled()
			return
		if shelter_camera != null and shelter_camera.is_focusing():
			shelter_camera.clear_focus()
			get_viewport().set_input_as_handled()
			return
		var s: Node = GameState.get_selected_survivor()
		if s is SurvivorAgent:
			(s as SurvivorAgent).interrupt_current_task(true)
		return

	# M toggles global mute anywhere (even over modals)
	if key.keycode == KEY_M:
		if AudioManager != null:
			AudioManager.toggle_mute()
		get_viewport().set_input_as_handled()
		return

	# I / B toggles OUR THINGS (day) or BACKPACK (night)
	if key.keycode == KEY_I or (key.keycode == KEY_B and GameState.is_night_scavenge_active()):
		if shelter_hud != null:
			if GameState.is_night_scavenge_active():
				if shelter_hud.night_loot_panel.is_panel_open():
					shelter_hud.night_loot_panel.close_panel()
				elif not GameState.is_overnight_active:
					shelter_hud.open_night_backpack_panel()
			else:
				if shelter_hud.inventory_panel.is_panel_open():
					shelter_hud.inventory_panel.close_panel()
				elif not GameState.is_overnight_active:
					shelter_hud.open_inventory_panel()
		get_viewport().set_input_as_handled()
		return

	if GameState.is_modal_open():
		return

	if _world.area and _world.area.response and key.keycode in [KEY_G, KEY_X, KEY_R, KEY_T]:
		match key.keycode:
			KEY_G: outbreak_action(&"cover")
			KEY_X: outbreak_action(&"evade")
			KEY_R: outbreak_action(&"clock")
			KEY_T: outbreak_action(&"treat")
		get_viewport().set_input_as_handled()
		return

	match key.keycode:
		KEY_Q:
			if GameState.is_night_scavenge_active():
				GameState.toggle_night_action_mode()
				var sel_s: Node = GameState.get_selected_survivor()
				if is_instance_valid(sel_s) and sel_s is Node3D:
					var m_txt: String = "已切换至【战斗模式】（点击视野内敌人发起攻击/背刺）" if GameState.is_combat_mode() else "已切换回【拾荒模式】"
					GameState.emit_toast((sel_s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), m_txt, GameState.is_combat_mode())
				get_viewport().set_input_as_handled()
		KEY_E:
			if GameState.is_night_scavenge_active():
				var nw: StringName = GameState.cycle_equipped_weapon()
				var sel_s: Node = GameState.get_selected_survivor()
				if is_instance_valid(sel_s) and sel_s is Node3D:
					GameState.emit_toast((sel_s as Node3D).global_position + Vector3(0.0, 2.0, 0.0), "当前近战武器：%s" % ItemDatabase.get_weapon_stats(nw)["name"], false)
				get_viewport().set_input_as_handled()
		KEY_1:
			GameState.select_survivor_by_index(0)
		KEY_2:
			GameState.select_survivor_by_index(1)
		KEY_3:
			GameState.select_survivor_by_index(2)
		KEY_TAB:
			GameState.cycle_selected_survivor()
			get_viewport().set_input_as_handled()
		KEY_F, KEY_SPACE:
			GameState.request_focus_survivor()
			get_viewport().set_input_as_handled()
		KEY_Z:
			if shelter_camera != null:
				shelter_camera.toggle_zoom_preset()
			get_viewport().set_input_as_handled()
		KEY_P:
			GameState.set_time_scale(0.0 if GameState.time_scale > 0.0 else 1.0)
		KEY_C, KEY_F2:
			GameState.toggle_charcoal()
		KEY_V, KEY_F3:
			GameState.toggle_nav_debug()
		KEY_H, KEY_F1:
			if is_instance_valid(shelter_hud):
				shelter_hud.toggle_controls_hint()


func outbreak_action(action: StringName) -> bool:
	var area := _world.area
	if GameState.is_modal_open() or not area or not area.response:
		return false
	var actor := GameState.get_selected_survivor() as SurvivorAgent
	if not actor or not actor.visible:
		return false
	GameState.cancel_placement_mode()
	shelter_hud.close_action_popup()
	match action:
		&"cover":
			if area is ShelterArea and area.watch:
				var count := (area as ShelterArea).watch.seek_cover()
				if count > 0:
					actors.announce("分头隐蔽", "%d 人正在前往暗处" % count)
				else:
					GameState.emit_toast(actor.position + Vector3.UP * 2, "已在躲藏或附近没有空位", false)
				return count > 0
		&"treat":
			var result := GameState.infection.treat(actor.survivor_id)
			if not result.ok:
				GameState.emit_toast(actor.position + Vector3.UP * 2, result.summary, false)
			return result.ok
		&"evade":
			return area.response.evade(actor)
		&"clock":
			return area.response.set_clock(actor)
	return false
