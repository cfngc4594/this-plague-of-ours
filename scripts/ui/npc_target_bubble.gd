class_name NpcTargetBubble
extends Control

## World-projected NPC awareness badge, HP bar, and COMBAT mode orange/backstab attack bubble.
## Strictly obeys RoomFogManager visibility: hidden whenever the NPC is behind fog or downed!

signal npc_clicked(npc: NightNpcAgent)
signal npc_hover_changed(npc: NightNpcAgent, hovered: bool, screen_pos: Vector2)

const BASE_W: float = 96.0
const BASE_H: float = 78.0
const CIRCLE_R: float = 20.0

var npc: NightNpcAgent
var _camera: Camera3D
var _is_hovered: bool = false
var _hover_anim: float = 0.0
var _pulse_phase: float = 0.0


func setup(p_npc: NightNpcAgent, p_camera: Camera3D) -> void:
	npc = p_npc
	_camera = p_camera
	name = "NpcBubble_%s" % String(npc.npc_id)
	custom_minimum_size = Vector2(BASE_W, BASE_H)
	size = Vector2(BASE_W, BASE_H)
	pivot_offset = Vector2(BASE_W * 0.5, BASE_H * 0.65)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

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
	if not GameState.is_night_scavenge_active() or not npc.is_visible_in_fog:
		if _is_hovered:
			_is_hovered = false
			npc_hover_changed.emit(npc, false, position)
		visible = false
		return

	var wp: Vector3 = npc.get_bubble_world_pos()
	if _camera.is_position_behind(wp):
		visible = false
		return

	visible = true
	var sp: Vector2 = _camera.unproject_position(wp)
	position = sp - Vector2(size.x * 0.5, size.y * 0.65)

	_pulse_phase += delta * 5.2
	var target_h: float = 1.0 if (_is_hovered and not GameState.is_modal_open()) else 0.0
	_hover_anim = lerpf(_hover_anim, target_h, clampf(delta * 14.0, 0.0, 1.0))
	var comp: float = _get_viewport_scale_compensation()
	scale = Vector2(comp, comp)

	if _is_hovered and not GameState.is_modal_open():
		npc_hover_changed.emit(npc, true, Vector2(sp.x, position.y + 8.0))
	queue_redraw()


func _get_viewport_scale_compensation() -> float:
	var vp: Viewport = get_viewport()
	if vp == null:
		return 1.0
	var vp_w: float = maxf(vp.get_visible_rect().size.x, 1.0)
	var win_w: float = float(DisplayServer.window_get_size().x) / maxf(DisplayServer.screen_get_scale(), 1.0)
	var px_per_unit: float = win_w / vp_w
	return clampf(1.0 / maxf(px_per_unit, 0.35), 1.0, 2.2)


func _draw() -> void:
	if not is_instance_valid(npc) or npc.is_downed():
		return

	var cx: float = size.x * 0.5
	var font: Font = ChalkIcons.get_ui_font()
	var in_combat: bool = GameState.is_combat_mode()
	var scav: SurvivorAgent = _get_scavenger()
	var can_backstab: bool = in_combat and scav != null and scav.is_backstab_opportunity(npc)

	# 1. Top compact state tag & health bar
	var bar_w: float = 54.0
	var bar_x: float = cx - bar_w * 0.5
	var bar_y: float = 16.0

	var state_mark: String = ""
	var state_col: Color = Color(0.84, 0.84, 0.82)
	match npc.ai_state:
		NightNpcAgent.AiState.SUSPICIOUS:
			state_mark = "? 警惕"
			state_col = Color(0.96, 0.80, 0.28)
		NightNpcAgent.AiState.ALERT:
			state_mark = "! 警告"
			state_col = ShelterConstants.COLOR_ACCENT_ORANGE
		NightNpcAgent.AiState.HOSTILE:
			state_mark = "! 敌对"
			state_col = ShelterConstants.COLOR_DANGER_RED
		_:
			state_mark = "占屋者" if npc.is_cautious_faction() else "掠夺者"
			state_col = Color(0.88, 0.78, 0.54) if npc.is_cautious_faction() else Color(0.92, 0.44, 0.34)

	var tsz: Vector2 = font.get_string_size(state_mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	draw_rect(Rect2(Vector2(cx - tsz.x * 0.5 - 5.0, 0.0), Vector2(tsz.x + 10.0, 15.0)), Color(0.05, 0.055, 0.065, 0.82), true)
	draw_string(font, Vector2(cx - tsz.x * 0.5, 11.5), state_mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, state_col)

	# HP bar (always visible in combat or when injured)
	if in_combat or npc.hp < npc.max_hp or npc.is_alert_or_hostile():
		var hp_ratio: float = clampf(npc.hp / maxf(npc.max_hp, 1.0), 0.0, 1.0)
		draw_rect(Rect2(Vector2(bar_x - 1.0, bar_y - 1.0), Vector2(bar_w + 2.0, 7.0)), Color(0.04, 0.04, 0.05, 0.85), true)
		var fill_col: Color = ShelterConstants.COLOR_DANGER_RED if not npc.is_cautious_faction() else ShelterConstants.COLOR_ACCENT_ORANGE
		draw_rect(Rect2(Vector2(bar_x, bar_y), Vector2(bar_w * hp_ratio, 5.0)), fill_col, true)

	# 2. Vivid orange/crimson clickable COMBAT attack bubble (or muted awareness circle in SCAVENGE)
	var bc := Vector2(cx, 50.0)
	var r: float = CIRCLE_R * lerpf(1.0, 1.14, _hover_anim)

	if in_combat:
		var pulse: float = 0.5 + 0.5 * sin(_pulse_phase)
		draw_circle(bc + Vector2(0.0, 2.0), r + 3.5, Color(0.0, 0.0, 0.0, 0.48))
		var bg_col: Color
		var ring_col: Color
		if can_backstab:
			bg_col = Color(0.68, 0.22, 0.05, 0.94) if _is_hovered else Color(0.50, 0.16, 0.04, 0.90)
			ring_col = Color(1.0, 0.72, 0.24, 1.0)
			# Extra pulsing ambush halo
			draw_arc(bc, r + 4.0 + pulse * 3.0, 0.0, TAU, 36, Color(1.0, 0.54, 0.14, 0.55), 2.0, true)
		else:
			bg_col = Color(0.60, 0.16, 0.10, 0.94) if _is_hovered else Color(0.42, 0.11, 0.08, 0.88)
			ring_col = ShelterConstants.COLOR_ACCENT_ORANGE if _is_hovered else Color(0.95, 0.44, 0.20, 0.96)
		draw_circle(bc, r, bg_col)
		draw_arc(bc, r, 0.0, TAU, 36, ring_col, 2.4, true)
		var ic_id: StringName = &"backstab" if can_backstab else GameState.get_equipped_weapon_id()
		ChalkIcons.draw_icon(self, ic_id, bc, 11.5, Color(0.98, 0.96, 0.92))
	else:
		# Subtle dark status emblem in SCAVENGE mode (still clickable to prompt Q -> COMBAT!)
		draw_circle(bc, 13.0, Color(0.06, 0.065, 0.075, 0.70))
		draw_arc(bc, 13.0, 0.0, TAU, 24, state_col, 1.6, true)
		ChalkIcons.draw_icon(self, &"combat", bc, 7.5, Color(0.84, 0.83, 0.80, 0.82))
