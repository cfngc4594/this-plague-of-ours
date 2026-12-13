extends PanelContainer

signal role_picked(survivor_id: StringName, role: StringName)
signal treat_requested(survivor_id: StringName)


func configure(agent: SurvivorAgent, state: SurvivorSurvivalState, choice: StringName, beds_full: bool) -> void:
	%Portrait.texture = ModelLibrary.get_portrait_texture(agent.survivor_id)
	var slots := GameState.run_state.get_backpack_capacity(agent.survivor_id)
	%Survivor.text = "%s    ·    背包 %d 格" % [agent.display_name, slots]
	%Status.visible = state != null
	if state != null:
		%Status.text = "%s  ·  %s  ·  %s  ·  %s" % [
			state.get_hunger_tier(), state.get_fatigue_tier(), state.get_health_tier(), state.get_mood_tier()
		]
	var outbreak := GameState.run_state.outbreak
	if outbreak and outbreak.bites.has(agent.survivor_id):
		var clock := outbreak.bites[agent.survivor_id]
		var can_leave := GameState.infection.can_depart(agent.survivor_id)
		var warning := "留守会在楼里尸变" if can_leave else "撑不到出发时"
		%Status.text = "距尸变 %s  ·  %s" % [clock.countdown(GameState.campaign_minutes()), warning]
		%Status.add_theme_color_override("font_color", ChalkIcons.DANGER)
		%Scavenge.disabled = not can_leave
		%Treat.visible = GameState.infection.doses() > 0
		%Treat.tooltip_text = "现在给%s用一支阻断剂" % agent.display_name
		%Treat.pressed.connect(treat_requested.emit.bind(agent.survivor_id))
	%SleepBed.disabled = beds_full and choice != &"sleep_bed"
	var roles := {&"sleep_bed": %SleepBed, &"sleep_floor": %SleepFloor, &"guard": %Guard, &"scavenge": %Scavenge}
	for role in roles:
		var button: Button = roles[role]
		button.pressed.connect(role_picked.emit.bind(agent.survivor_id, role))
		button.set_pressed_no_signal(role == choice)


func _draw() -> void:
	# Keep each photo on a small torn-paper mat without framing the whole row.
	var face: TextureRect = %Portrait
	var mat := Rect2($Row.position + $Row/Profile.position + face.position, face.size).grow(5.0)
	draw_texture_rect(ChalkIcons.paper_texture(mat.size, ChalkIcons.Stock.HEADER), mat, false, ChalkIcons.PAPER)
	draw_line(Vector2(mat.end.x + 10, size.y - 1), Vector2(size.x - 10, size.y - 1), Color(ChalkIcons.MUTED, 0.22))
