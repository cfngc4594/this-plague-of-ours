@tool
extends Control

@export var radius := 20.0
@export var health_width := 54.0
var npc: NightNpcAgent
var _is_hovered := false
var _hover_anim := 0.0
var _pulse_phase := 0.0
var can_push := false
var in_combat := false
var can_backstab := false
var _equipment: StringName


func refresh(hover: bool, amount: float, phase: float, combat: bool, ambush: bool, equipment: StringName) -> void:
	_is_hovered = hover
	_hover_anim = amount
	_pulse_phase = phase
	in_combat = combat
	can_backstab = ambush
	_equipment = equipment
	queue_redraw()


func _draw() -> void:
	var preview := Engine.is_editor_hint()
	if not preview and (not is_instance_valid(npc) or npc.is_downed()):
		return
	var anchor: Vector2 = $StatusAnchor.position
	var cx := anchor.x
	var font := ChalkIcons.get_bundled_font() if preview else ChalkIcons.get_ui_font()

	# 1. Top compact state tag & health bar
	var bar_w: float = health_width
	var bar_x: float = cx - bar_w * 0.5
	var text_size := get_theme_font_size(&"font_size", &"Caption")
	var bar_y := anchor.y + text_size + 7.0

	var state_mark: String = ""
	var state_col: Color = Color(0.84, 0.84, 0.82)
	match NightNpcAgent.AiState.SUSPICIOUS if preview else npc.ai_state:
		NightNpcAgent.AiState.SUSPICIOUS:
			state_mark = "? 警惕"
			state_col = Color(0.96, 0.80, 0.28)
		NightNpcAgent.AiState.ALERT:
			state_mark = "! 警告"
			state_col = ChalkIcons.ACCENT
		NightNpcAgent.AiState.HOSTILE:
			state_mark = "! 敌对"
			state_col = ChalkIcons.DANGER
		_:
			state_mark = "占屋者" if npc.is_cautious_faction() else "掠夺者"
			state_col = Color(0.88, 0.78, 0.54) if npc.is_cautious_faction() else Color(0.92, 0.44, 0.34)

	if not preview and npc is OutbreakLocal and npc.frightened > 0.0:
		state_mark = npc.get_state_label()
		state_col = ChalkIcons.COLD
	var infected := not preview and npc.faction == &"infected"
	if infected:
		var close := can_push and not in_combat
		state_mark = "推开  X" if close else npc.display_name + " · " + npc.get_state_label()
		state_col = ChalkIcons.ACCENT if close or npc.ai_state == NightNpcAgent.AiState.SUSPICIOUS else ChalkIcons.DANGER
		if not in_combat:
			anchor.y += 22.0
	var tsz := font.get_string_size(state_mark, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size)
	var strip := Rect2(Vector2(cx - tsz.x * 0.5 - 9.0, anchor.y - 2.0), Vector2(tsz.x + 18.0, text_size + 8.0))
	draw_texture_rect(ChalkIcons.paper_texture(Vector2(96, 30), ChalkIcons.Stock.INK), strip, false, Color(0.08, 0.08, 0.09, 0.9))
	draw_string(font, Vector2(cx - tsz.x * 0.5, anchor.y + text_size + 1.0), state_mark, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, state_col)

	if infected and not in_combat:
		var bar := Rect2(strip.position + Vector2(3, 3), Vector2(2, strip.size.y - 6))
		draw_rect(bar, state_col)
		draw_line(strip.end - Vector2(strip.size.x / 2, 0), strip.end - Vector2(strip.size.x / 2, -5), state_col, 2.0)
		return

	# HP bar (always visible in combat or when injured)
	if not preview and (in_combat or npc.hp < npc.max_hp or npc.is_alert_or_hostile()):
		var hp_ratio: float = clampf(npc.hp / maxf(npc.max_hp, 1.0), 0.0, 1.0)
		draw_rect(Rect2(Vector2(bar_x - 1.0, bar_y - 1.0), Vector2(bar_w + 2.0, 7.0)), Color(0.04, 0.04, 0.05, 0.85), true)
		var fill_col: Color = ChalkIcons.DANGER if not npc.is_cautious_faction() else ChalkIcons.ACCENT
		draw_rect(Rect2(Vector2(bar_x, bar_y), Vector2(bar_w * hp_ratio, 5.0)), fill_col, true)

	# 2. Vivid orange/crimson clickable COMBAT attack bubble (or muted awareness circle in SCAVENGE)
	var bc: Vector2 = $ActionAnchor.position
	var r: float = radius * lerpf(1.0, 1.14, _hover_anim)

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
			ring_col = ChalkIcons.ACCENT if _is_hovered else Color(0.95, 0.44, 0.20, 0.96)
		draw_circle(bc, r, bg_col)
		draw_arc(bc, r, 0.0, TAU, 36, ring_col, 2.4, true)
		var ic_id: StringName = &"backstab" if can_backstab else _equipment
		ChalkIcons.draw_icon(self, ic_id, bc, 11.5, Color(0.98, 0.96, 0.92))
	else:
		# Subtle dark status emblem in SCAVENGE mode (still clickable to prompt Q -> COMBAT!)
		draw_circle(bc, 13.0, Color(0.06, 0.065, 0.075, 0.70))
		draw_arc(bc, 13.0, 0.0, TAU, 24, state_col, 1.6, true)
		ChalkIcons.draw_icon(self, &"combat", bc, 7.5, Color(0.84, 0.83, 0.80, 0.82))
