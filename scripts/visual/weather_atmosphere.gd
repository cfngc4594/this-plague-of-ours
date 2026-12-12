class_name WeatherAtmosphere
extends Node3D

## Lightweight WebGL2 / GL Compatibility safe atmospheric particle effects:
## 1. Cold-wave exterior slanted snowfall (`ColdWaveSnowBack`, `ColdWaveSnowPorch`)
## 2. Subtle floating indoor dust motes (`IndoorDustMotes`) catching room lamplight (ref_01/02/04)
## 3. Night scavenging rain behind the cutaway, visible through windows and in the street.
## Strictly uses CPUParticles3D + unshaded quad billboards under `Visual` (zero extra lights,
## zero GPU transform-feedback shaders, safe in headless & WebGL2).

@onready var _snow_root: Node3D = $Visual/ColdWaveSnow
@onready var _snow_back: CPUParticles3D = $Visual/ColdWaveSnow/ColdWaveSnowBack
@onready var _snow_side: CPUParticles3D = $Visual/ColdWaveSnow/ColdWaveSnowPorch
@onready var _ambient_flurry: CPUParticles3D = $Visual/OvercastFlurry
@onready var _rain: CPUParticles3D = $Visual/NightRain
var _cold_active: bool = false


func _ready() -> void:
	GameState.game_mode_changed.connect(_on_game_mode_changed)
	_on_game_mode_changed(GameState.game_mode, GameState.get_active_location_id())


func _on_game_mode_changed(mode: int, _location_id: StringName) -> void:
	var night := mode == GameState.GameMode.NIGHT_SCAVENGE
	_rain.visible = night
	_rain.emitting = night
	_ambient_flurry.visible = not night
	_ambient_flurry.emitting = not night
	if night:
		set_cold_wave_active(false)


func set_cold_wave_active(active: bool) -> void:
	_cold_active = active
	if _snow_root != null:
		_snow_root.visible = active
	if _snow_back != null:
		_snow_back.emitting = active
	if _snow_side != null:
		_snow_side.emitting = active


func is_cold_wave_active() -> bool:
	return _cold_active
