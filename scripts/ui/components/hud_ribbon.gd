@tool
extends Control

## One click target and paper sound for the three hand-drawn ribbon styles.
signal clicked()

enum Style { ACTION, MODE, EQUIPMENT }
@export var style: Style = Style.ACTION
@export var icon_id: StringName = &"box"

var _is_combat := false
var _hovered := false


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))


func _set_hovered(value: bool) -> void:
	_hovered = value
	queue_redraw()


func set_combat_state(in_combat: bool) -> void:
	_is_combat = in_combat
	$Caption.text = "COMBAT  战斗模式" if _is_combat else "SCAVENGE  拾荒模式"
	queue_redraw()


func set_weapon_info(wid: StringName, wname: String, dmg: int, bs_mult: float, can_cycle: bool, in_combat: bool) -> void:
	icon_id = wid
	_is_combat = in_combat
	var cycle_tip := " ⇄" if can_cycle else ""
	$Caption.text = "%s  攻%d · 背刺%.1fx%s" % [wname, dmg, bs_mult, cycle_tip]
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not Engine.is_editor_hint() and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			accept_event()
			AudioManager.play_sfx(&"ui_paper", -4.5, 0.05, 0.06)
			clicked.emit()


func _draw() -> void:
	if size.x < 60.0 or size.y < 2.0:
		return
	match style:
		Style.ACTION:
			_draw_action()
		Style.MODE:
			_draw_mode()
		Style.EQUIPMENT:
			_draw_equipment()


func _draw_action() -> void:
	var w: float = size.x
	var h: float = size.y
	var bg := Color(0.14, 0.145, 0.16, 0.94) if _hovered else Color(0.05, 0.055, 0.065, 0.88)
	var ribbon_end: float = w - 38.0
	ChalkIcons.draw_ink_strip(self, Vector2(ribbon_end, h), bg)
	if _hovered:
		draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(4.0, h)), ShelterConstants.COLOR_ACCENT_ORANGE, true)
	var ic_pos := Vector2(w - 19.0, h * 0.5)
	# Crisp dark halo behind external white icon so it stays razor visible over bright overcast sky (ref_01!)
	draw_circle(ic_pos + Vector2(0.0, 1.0), 13.5, Color(0.04, 0.045, 0.055, 0.52))
	var ic_col := Color(1.0, 0.98, 0.92) if _hovered else Color(0.95, 0.94, 0.91)
	ChalkIcons.draw_icon(self, icon_id, ic_pos, 10.8, ic_col)


func _draw_mode() -> void:
	var w: float = size.x
	var h: float = size.y
	var bg: Color
	if _is_combat:
		bg = Color(0.84, 0.24, 0.12, 0.96) if _hovered else Color(0.70, 0.18, 0.09, 0.94)
	else:
		bg = Color(0.72, 0.34, 0.10, 0.96) if _hovered else Color(0.56, 0.24, 0.06, 0.92)
	ChalkIcons.draw_ink_strip(self, size, bg)
	if _is_combat or _hovered:
		draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(4.0, h)), Color(1.0, 0.84, 0.52, 0.95), true)
	var ic_id: StringName = &"combat" if _is_combat else &"scavenge"
	ChalkIcons.draw_icon(self, ic_id, Vector2(w - 22.0, h * 0.5), 9.5, Color(0.98, 0.96, 0.92))


func _draw_equipment() -> void:
	var w: float = size.x
	var h: float = size.y
	var bg: Color
	if _is_combat:
		bg = Color(0.28, 0.14, 0.10, 0.92) if _hovered else Color(0.20, 0.10, 0.08, 0.88)
	else:
		bg = Color(0.16, 0.14, 0.13, 0.88) if _hovered else Color(0.08, 0.075, 0.075, 0.82)
	var poly := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(w, 1.0),
		Vector2(w - 7.0, h * 0.55),
		Vector2(w - 2.0, h),
		Vector2(0.0, h - 1.0),
	])
	draw_colored_polygon(poly, bg)
	ChalkIcons.draw_icon(self, icon_id, Vector2(w - 20.0, h * 0.5), 9.0, Color(0.95, 0.92, 0.88))
