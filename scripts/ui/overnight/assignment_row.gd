extends PanelContainer

signal role_picked(survivor_id: StringName, role: StringName)


func configure(agent: SurvivorAgent, state: SurvivorSurvivalState, choice: StringName, beds_full: bool) -> void:
	%Portrait.texture = ModelLibrary.get_portrait_texture(agent.survivor_id)
	%Survivor.text = "%s    ·    背包 %d 格" % [agent.display_name, agent.backpack_slots]
	%Status.visible = state != null
	if state != null:
		%Status.text = "%s  ·  %s  ·  %s  ·  %s" % [
			state.get_hunger_tier(), state.get_fatigue_tier(), state.get_health_tier(), state.get_mood_tier()
		]
	if choice == &"scavenge":
		get_theme_stylebox("panel").border_color = ShelterConstants.COLOR_ACCENT_ORANGE
	%SleepBed.disabled = beds_full and choice != &"sleep_bed"
	var roles := {&"sleep_bed": %SleepBed, &"sleep_floor": %SleepFloor, &"guard": %Guard, &"scavenge": %Scavenge}
	for role in roles:
		var button: Button = roles[role]
		button.pressed.connect(role_picked.emit.bind(agent.survivor_id, role))
		if role == choice:
			var selected := StyleBoxFlat.new()
			selected.bg_color = Color(0.30, 0.16, 0.06, 0.96)
			selected.border_color = ShelterConstants.COLOR_ACCENT_ORANGE
			selected.set_border_width_all(2)
			button.add_theme_stylebox_override("normal", selected)
			button.add_theme_stylebox_override("hover", selected)
