class_name OutbreakResponse
extends RefCounted

## One portable clock per party. The delay gives the actor time to
## leave the room. All timers use game seconds, including during fast time.
const YARD := Vector3(-11.35, 0, 0)
const ARM_TIME := 4.0
const RINGS := 3
const CLOCK_REUSE := 26.0
const ESCAPE_REUSE := 10.0
var clock_cooldown := 0.0
var escape_cooldown := 0.0
var next_ring := 0.0
var rings := 0
var clock_position := Vector3.ZERO


func at_exit(actor: SurvivorAgent) -> bool:
	if not actor or GameState.is_night_scavenge_active() or absf(actor.position.y) > 0.12:
		return false
	if actor.position.x > ShelterLayoutConfig.WALKABLE_X_MIN + 1.6:
		return false
	for node in GameState.get_all_npcs():
		if node is InfectedAgent and node.former_id != &"" and not node.outside:
			return true
	return false


func set_clock(actor: SurvivorAgent) -> bool:
	if not actor or not actor.visible or GameState.is_modal_open():
		return false
	var tip := actor.position + Vector3.UP * 1.9
	if clock_cooldown > 0.0:
		GameState.emit_toast(tip, "闹钟还要等 %d 秒" % ceili(clock_cooldown), false)
		return false
	if actor.is_hiding() or actor.current_edge_type != NavGraph.EdgeType.WALK and actor.is_busy():
		GameState.emit_toast(tip, "先回到平地再放闹钟", false)
		return false
	var yard := at_exit(actor)
	clock_position = YARD if yard else actor.position
	AudioManager.play_sfx(&"clock_set", 0, 0.03, 0.1, clock_position)
	clock_cooldown = CLOCK_REUSE
	next_ring = ARM_TIME
	rings = RINGS
	var tip_text := "闹钟扔进院里了，快躲开楼门！" if yard else "闹钟放好了，4 秒后响。快走！"
	GameState.emit_toast(tip, tip_text, true)
	return true


func tick(delta: float) -> void:
	if not GameState.is_clock_running():
		return
	clock_cooldown = maxf(0.0, clock_cooldown - delta)
	escape_cooldown = maxf(0.0, escape_cooldown - delta)
	if rings <= 0:
		return
	next_ring -= delta
	while rings > 0 and next_ring <= 0.0:
		if rings == RINGS:
			GameState.emit_toast(clock_position + Vector3.UP * 1.05, "铃铃铃！", true)
		GameState.emit_noise(clock_position, 14.0, &"lure", &"wind_up_clock", 1.0)
		AudioManager.play_sfx(&"clock_ring", -3.0, 0.015, 0.1, clock_position)
		rings -= 1
		next_ring += 1.35


func nearest(actor: SurvivorAgent) -> InfectedAgent:
	var choice: InfectedAgent
	var best := INF
	for node in GameState.get_all_npcs():
		var hunter := node as InfectedAgent
		if not hunter or not hunter.in_reach(actor):
			continue
		var d := hunter.position.distance_squared_to(actor.position)
		if d < best:
			choice = hunter
			best = d
	return choice


func evade(actor: SurvivorAgent, hunter: InfectedAgent = null) -> bool:
	if not actor or not actor.visible or GameState.is_modal_open():
		return false
	var tip := actor.position + Vector3.UP * 2
	if escape_cooldown > 0.0:
		GameState.emit_toast(tip, "还得喘口气 · %d 秒" % ceili(escape_cooldown), false)
		return false
	if not hunter:
		hunter = nearest(actor)
	if not hunter or not hunter.in_reach(actor):
		GameState.emit_toast(tip, "感染者靠近时才能推开", false)
		return false
	actor.interrupt_current_task()
	hunter.stumble()
	AudioManager.play_sfx(&"evade", -1.0, 0.06, 0.15, actor.position)
	escape_cooldown = ESCAPE_REUSE
	GameState.run_state.outbreak.escapes += 1
	GameState.emit_noise(actor.position, 5.8, &"player", actor.survivor_id, 0.65)
	GameState.emit_toast(tip, "推开了，快离开！", true)
	return true


func snapshot() -> Dictionary:
	return {
		"clock": clock_cooldown, "escape": escape_cooldown, "delay": next_ring,
		"rings": rings, "x": clock_position.x, "y": clock_position.y,
		"yard": clock_position == YARD and not GameState.is_night_scavenge_active(),
	}


func restore(data: Dictionary, graph: NavGraph) -> void:
	clock_cooldown = clampf(float(data.get("clock", 0)), 0, CLOCK_REUSE)
	escape_cooldown = clampf(float(data.get("escape", 0)), 0, ESCAPE_REUSE)
	next_ring = clampf(float(data.get("delay", 0)), 0, ARM_TIME)
	rings = clampi(int(data.get("rings", 0)), 0, RINGS)
	clock_position = graph.resume_point(data.get("x", 0), data.get("y", 0))
	if data.get("yard", false) and not GameState.is_night_scavenge_active():
		clock_position = YARD
