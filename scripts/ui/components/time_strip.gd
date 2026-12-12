@tool
extends Control

## Day and night share the dial and speed controls. Layout differences
## are overrides on the TimeStrip instance in each HUD.
signal speed_requested(scale_value: float)

@export var is_night := false:
	set(value):
		is_night = value
		queue_redraw()

var clock_minutes := 360.0
var is_paused := false
var indoor_temp_c := 15.0

@onready var _pause: Button = $SpeedRow/Pause
@onready var _normal: Button = $SpeedRow/Normal
@onready var _fast: Button = $SpeedRow/Fast


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_pause.pressed.connect(speed_requested.emit.bind(0.0))
	_normal.pressed.connect(speed_requested.emit.bind(1.0))
	_fast.pressed.connect(speed_requested.emit.bind(2.0))


func apply_time(day: int, minutes: float, speed: float, modal_paused: bool) -> void:
	$DayNumber.text = str(day)
	$Clock.text = RunState.format_clock_minutes(minutes)
	clock_minutes = minutes
	is_paused = modal_paused or speed <= 0.0
	_paint_speed(_pause, modal_paused or speed <= 0.01)
	_paint_speed(_normal, not modal_paused and absf(speed - 1.0) < 0.05)
	_paint_speed(_fast, not modal_paused and speed >= 1.5)
	queue_redraw()


func _paint_speed(button: Button, active: bool) -> void:
	button.theme_type_variation = &"CurrentSpeed" if active else &"ClockSpeed"


func _draw() -> void:
	if size.x < 18.0 or size.y < 2.0:
		return
	var sheet := ChalkIcons.paper_texture(size, ChalkIcons.Stock.HEADER)
	draw_texture(sheet, Vector2(2.0, 4.0), Color(0.0, 0.0, 0.0, 0.53))
	draw_texture(sheet, Vector2.ZERO, Color(0.995, 0.984, 0.955))

	# Analog circular clock dial (x = 116, y = 26)
	var cc := Vector2(116.0, 26.0)
	var cr: float = 13.0
	var dial_col := Color(0.55, 0.26, 0.12) if is_paused else Color(0.28, 0.26, 0.25)
	draw_arc(cc, cr, 0.0, TAU, 32, dial_col, 2.2, true)
	var ratio: float = 0.0
	if is_night:
		ratio = clampf((clock_minutes - ShelterConstants.NIGHT_START_MINUTES) / (ShelterConstants.NIGHT_END_MINUTES - ShelterConstants.NIGHT_START_MINUTES), 0.0, 1.0)
	else:
		ratio = clampf((clock_minutes - ShelterConstants.DAY_START_MINUTES) / (ShelterConstants.DAY_END_MINUTES - ShelterConstants.DAY_START_MINUTES), 0.0, 1.0)
	var ang: float = -PI * 0.5 + ratio * TAU
	draw_line(cc, cc + Vector2(cos(ang), sin(ang)) * (cr - 3.2), Color(0.76, 0.30, 0.10), 2.0, true)
	draw_line(cc, cc + Vector2(0.0, -(cr - 5.5)), dial_col, 1.8, true)
	draw_circle(cc, 2.0, dial_col)

	# ref_01 thermometer icon next to indoor temperature readout (Daytime mode)
	if not is_night:
		var tc := Vector2(232.0, 26.0)
		var t_col := Color(0.14, 0.42, 0.78) if indoor_temp_c < 8.0 else (Color(0.78, 0.34, 0.08) if indoor_temp_c < ShelterConstants.COLD_DANGER_TEMP_C else Color(0.26, 0.25, 0.24))
		ChalkIcons.draw_icon(self, &"thermometer", tc, 12.5, t_col)
