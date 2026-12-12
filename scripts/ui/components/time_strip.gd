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
	$DayNumber.text = "%d 夜" % day if is_night else "%d 天" % day
	var numeral_size := clampi(32 - str(day).length() * 4, 12, 27)
	$DayNumber.add_theme_font_size_override("font_size", numeral_size)
	var minute := floori(minutes) % 1440
	$Clock.text = "%02d:%02d" % [minute / 60, minute % 60]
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

	# Progress of this shift, stamped into the margin of the time ticket.
	draw_line(Vector2(12, 9), Vector2(12, size.y - 9), Color("b96132"), 3.0)
	for index in range(7):
		var p := Vector2(size.x - 143.0, 7.0 + 6.0 * index)
		draw_line(p, p + Vector2(0, 3), Color(0.29, 0.25, 0.21, 0.42), 1.2, true)
	var cc := Vector2(120.0, 26.0)
	var cr: float = 13.0
	var dial_col := Color(0.55, 0.26, 0.12) if is_paused else Color(0.28, 0.26, 0.25)
	draw_arc(cc, cr, 0.0, TAU, 40, Color(dial_col, 0.32), 3.0, true)
	for i in 12:
		var tick := Vector2.from_angle(i * TAU / 12.0)
		draw_line(cc + tick * (cr - 1.0), cc + tick * (cr + 1.5), dial_col, 1.0, true)
	var ratio: float = 0.0
	if is_night:
		ratio = clampf((clock_minutes - ShelterConstants.NIGHT_START_MINUTES) / (ShelterConstants.NIGHT_END_MINUTES - ShelterConstants.NIGHT_START_MINUTES), 0.0, 1.0)
	else:
		ratio = clampf((clock_minutes - ShelterConstants.DAY_START_MINUTES) / (ShelterConstants.DAY_END_MINUTES - ShelterConstants.DAY_START_MINUTES), 0.0, 1.0)
	var ang: float = -PI * 0.5 + ratio * TAU
	draw_arc(cc, cr, -PI * 0.5, ang, 40, Color("b65522"), 3.0, true)
	draw_line(cc, cc + Vector2.from_angle(ang) * (cr - 3.2), dial_col, 2.0, true)
	draw_circle(cc, 2.0, dial_col)

	# The thermometer is visible only inside the shelter.
	if not is_night:
		var tc := Vector2(232.0, 26.0)
		var t_col := Color(0.14, 0.42, 0.78) if indoor_temp_c < 8.0 else (Color(0.78, 0.34, 0.08) if indoor_temp_c < ShelterConstants.COLD_DANGER_TEMP_C else Color(0.26, 0.25, 0.24))
		ChalkIcons.draw_icon(self, &"thermometer", tc, 12.5, t_col)
