class_name NpcTargetBubble
extends "res://scripts/ui/components/projected_bubble.gd"

## World-projected NPC awareness badge, HP bar, and COMBAT mode orange/backstab attack bubble.
## Strictly obeys RoomFogManager visibility: hidden whenever the NPC is behind fog or downed!

signal npc_clicked(npc: NightNpcAgent)
signal npc_hover_changed(npc: NightNpcAgent, hovered: bool, screen_pos: Vector2)

const Mark = preload("res://scripts/ui/components/npc_marker.gd")

var npc: NightNpcAgent
var response: OutbreakResponse
var _pulse_phase: float = 0.0

@onready var _mark: Mark = $Visual


func setup(p_npc: NightNpcAgent, p_camera: Camera3D) -> void:
	npc = p_npc
	_camera = p_camera
	name = "NpcBubble_%s" % String(npc.npc_id)
	$Visual.npc = npc
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _on_mouse_entered() -> void:
	_is_hovered = true
	if is_instance_valid(npc):
		npc_hover_changed.emit(npc, true, position + Vector2(size.x * 0.5, 16.0))


func _on_mouse_exited() -> void:
	_is_hovered = false
	if is_instance_valid(npc):
		npc_hover_changed.emit(npc, false, position + Vector2(size.x * 0.5, 16.0))


func _gui_input(event: InputEvent) -> void:
	if GameState.is_modal_open() or not is_instance_valid(npc) or npc.is_downed():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			accept_event()
			npc_clicked.emit(npc)


func get_action_tooltip() -> String:
	if not is_instance_valid(npc):
		return ""
	var faction_tag: String = "警惕占屋者" if npc.is_cautious_faction() else "敌对掠夺者"
	if npc.faction == &"infected":
		if not GameState.is_combat_mode():
			return "%s · %s · 点按推开，趁它失衡时离开" % [npc.display_name, npc.get_state_label()]
		faction_tag = "感染者"
	var hp_txt: String = "%d/%d" % [int(ceil(npc.hp)), int(npc.max_hp)]
	if not GameState.is_combat_mode():
		return "%s（%s · %s · HP %s · 按 Q 切战斗模式可攻击）" % [npc.display_name, faction_tag, npc.get_state_label(), hp_txt]
	var scav: SurvivorAgent = _get_scavenger()
	var weapon: Dictionary = GameState.get_equipped_weapon_stats()
	var wname: String = String(weapon.get("name", "拳头"))
	if scav != null and scav.is_backstab_opportunity(npc):
		var mult: float = float(weapon.get("backstab_mult", 2.2))
		return "【潜行背刺伏击】用%s突袭 %s（%.1fx 高倍重伤！）" % [wname, npc.display_name, mult]
	return "用%s正面攻击 %s（%s · HP %s）" % [wname, npc.display_name, faction_tag, hp_txt]


func _get_scavenger() -> SurvivorAgent:
	var s: Node = GameState.get_survivor(GameState.night_scavenger_id)
	return s as SurvivorAgent if (is_instance_valid(s) and s is SurvivorAgent) else null


func _process(delta: float) -> void:
	if not is_instance_valid(npc) or npc.is_downed() or not is_instance_valid(_camera):
		visible = false
		return
	var night := GameState.is_night_scavenge_active()
	if (night and not npc.is_visible_in_fog) or (not night and npc.faction != &"infected"):
		if _is_hovered:
			_is_hovered = false
			npc_hover_changed.emit(npc, false, position)
		visible = false
		return

	if not _project(npc.get_bubble_world_pos()):
		return
	_pulse_phase += delta * 5.2
	_animate_hover(delta, true)
	if npc is InfectedAgent and not GameState.is_combat_mode():
		# A distant tag must not steal clicks on the door or the resident behind it.
		var ready_to_push := response != null and response.escape_cooldown <= 0 and \
				(npc as InfectedAgent).in_reach(GameState.get_selected_survivor() as SurvivorAgent)
		if not ready_to_push and _is_hovered:
			_on_mouse_exited()
		_mark.can_push = ready_to_push
		mouse_filter = MOUSE_FILTER_STOP if ready_to_push else MOUSE_FILTER_IGNORE
		scale = Vector2.ONE * minf(1.24, _get_viewport_scale_compensation())
	else:
		mouse_filter = MOUSE_FILTER_STOP
		scale = Vector2.ONE * _get_viewport_scale_compensation()
	if _is_hovered and not GameState.is_modal_open():
		npc_hover_changed.emit(npc, true, Vector2(position.x + pivot_offset.x, position.y + 8.0))
	var in_combat := GameState.is_combat_mode()
	var scavenger := _get_scavenger() if in_combat else null
	var ambush := scavenger != null and scavenger.is_backstab_opportunity(npc)
	_mark.refresh(_is_hovered, _hover_anim, _pulse_phase, in_combat, ambush,
		GameState.get_equipped_weapon_id() if in_combat else &"")
