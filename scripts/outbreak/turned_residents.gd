class_name TurnedResidents
extends Node3D

## Separate from the street patrol. A turned resident does not wait at
## the entrance or disappear when the outside patrol gives up.
signal caught(victim: SurvivorAgent, amount: float)
var agents: Dictionary[StringName, InfectedAgent] = {}
var floorplan: NavGraph
var gate: FrontDoorVisitor
var curb: float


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
		agent.exit_gate = gate
		agent.mind.check_landings = true
		agent.caught.connect(caught.emit)
		if record.presence.is_empty():
			agent.begin_rising()
		else:
			agent.restore_presence(record.presence)
			if record.presence.get("outside", false):
				agent.position = Vector3(clampf(record.presence.x, curb, ShelterLayoutConfig.WALKABLE_X_MIN), 0, 0)
				agent.outside = true


func capture() -> void:
	for id in agents:
		GameState.run_state.outbreak.turned[id].presence = agents[id].capture_presence()


func tick(delta: float) -> void:
	# A single bite can add another agent in the middle of this tick.
	for id in agents.keys():
		if not GameState.is_clock_running():
			return
		var agent := agents[id]
		if agent.outside:
			_step_outside(id, agent, delta)
		else:
			agent.step_simulation(delta)


func _step_outside(id: StringName, agent: InfectedAgent, delta: float) -> void:
	var destination := curb if agent.leaving else ShelterLayoutConfig.WALKABLE_X_MIN
	agent.street_step(delta, destination, false)
	if not is_equal_approx(agent.position.x, destination):
		return
	if not agent.leaving:
		agent.outside = false
		GameState.emit_toast(gate.get_bubble_world_pos(), "它又循声回来了！", true)
		return
	var record := GameState.run_state.outbreak.turned[id]
	record.departed = true
	record.presence.clear()
	agents.erase(id)
	GameState.unregister_npc(agent.npc_id)
	remove_child(agent)
	agent.queue_free()
	var who := ShelterLayoutConfig.get_survivor_display_name(id)
	GameState.emit_toast(gate.get_bubble_world_pos(), who + "被引出院子了。", false)
	for sid in GameState.run_state.get_alive_survivor_ids():
		GameState.run_state.get_survivor_state(sid).add_journal_entry(GameState.run_state.day,
				"闹钟把%s引走了。脚步声过了传达室，慢慢听不见了。" % who)


func at_gate() -> bool:
	for agent in agents.values():
		if agent.blocks_entrance():
			return true
	return false


func alarm() -> bool:
	for agent in agents.values():
		if agent.outside or agent.rising > 0.0 or agent.activity == InfectedAgent.Activity.HUNT or \
				agent.mind.lead != InfectedMemory.Lead.NONE:
			return true
	return false


## A visible pursuit or a new turn takes precedence over a distant sweep.
func priority() -> InfectedAgent:
	var choice: InfectedAgent
	var best := -1
	for agent: InfectedAgent in agents.values():
		var rank := 0
		if agent.activity == InfectedAgent.Activity.HUNT:
			rank = 4
		elif agent.rising > 0:
			rank = 3
		elif agent.activity == InfectedAgent.Activity.BREAK:
			rank = 2
		elif agent.mind.lead != InfectedMemory.Lead.NONE:
			rank = 1
		if rank > best:
			choice = agent
			best = rank
	return choice
