class_name TurnedResidents
extends Node3D

## Separate from the street patrol. A turned resident does not wait at
## the entrance or disappear when the outside patrol gives up.
signal caught(victim: SurvivorAgent, amount: float)
var agents: Dictionary[StringName, InfectedAgent] = {}
var floorplan: NavGraph


func sync() -> void:
	var state := GameState.run_state.outbreak
	for id in state.turned:
		var record := state.turned[id]
		if not record.is_home() or agents.has(id):
			continue
		var agent := load("res://scenes/characters/infected.tscn").instantiate() as InfectedAgent
		agents[id] = agent
		add_child(agent)
		agent.set_process(false)
		agent.configure(record.profile(id), floorplan, ShelterLayoutConfig.get_room_bays())
		agent.mind.check_landings = true
		agent.caught.connect(caught.emit)
		if record.presence.is_empty():
			agent.begin_rising()
		else:
			agent.restore_presence(record.presence)


func capture() -> void:
	for id in agents:
		GameState.run_state.outbreak.turned[id].presence = agents[id].capture_presence()


func tick(delta: float) -> void:
	# A single bite can add another agent in the middle of this tick.
	for id in agents.keys():
		if not GameState.is_clock_running():
			return
		agents[id].step_simulation(delta)


func alarm() -> bool:
	for agent in agents.values():
		if agent.rising > 0.0 or agent.activity == InfectedAgent.Activity.HUNT or \
				agent.mind.lead != InfectedMemory.Lead.NONE:
			return true
	return false
