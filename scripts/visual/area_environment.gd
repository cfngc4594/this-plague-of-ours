class_name AreaEnvironment
extends Node3D

## The authored WorldEnvironment and sun are the day preset. Never mutate the
## shared environment resource when applying a cold wave.
@export var night_environment: Environment
@export var night_light_color := Color(0.58, 0.81, 0.74)
@export var night_energy := 0.21
@export var cold_ambient := Color(0.41, 0.54, 0.71)
@export var cold_light_color := Color(0.70, 0.87, 1.0)

@onready var weather: WeatherAtmosphere = $WeatherAtmosphere
@onready var _world: WorldEnvironment = $WorldEnvironment
@onready var _sun: DirectionalLight3D = $ExteriorDirectionalLight
@onready var _day_environment: Environment = _world.environment
@onready var _day_light_color: Color = _sun.light_color
@onready var _day_energy: float = _sun.light_energy


func sync_from_state() -> void:
	var night := GameState.is_night_scavenge_active()
	var cold := not night and GameState.run_state != null and GameState.run_state.is_cold_wave_day()
	weather.set_cold_wave_active(cold)
	_world.environment = night_environment if night else _day_environment
	_sun.light_energy = night_energy if night else _day_energy
	_sun.light_color = night_light_color if night else _day_light_color
	if cold:
		var cold_day := _day_environment.duplicate() as Environment
		cold_day.ambient_light_color = cold_ambient
		_world.environment = cold_day
		_sun.light_color = cold_light_color
