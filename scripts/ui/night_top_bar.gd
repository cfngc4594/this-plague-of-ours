class_name NightTopBar
extends Control

signal backpack_pressed()
signal run_to_exit_pressed()

@onready var _mode_toggle_bar: Control = $Mode
@onready var _weapon_strip: Control = $Equipment


func setup() -> void:
	$Mode/Shortcut.visible = not DisplayServer.is_touchscreen_available()
	$TimeStrip.speed_requested.connect(GameState.set_time_scale)
	$Backpack.clicked.connect(backpack_pressed.emit)
	$Exit.clicked.connect(run_to_exit_pressed.emit)
	_mode_toggle_bar.clicked.connect(GameState.toggle_night_action_mode)
	_weapon_strip.clicked.connect(GameState.cycle_equipped_weapon)
	GameState.night_time_updated.connect($TimeStrip.apply_time)
	GameState.backpack_changed.connect(_on_backpack_or_weapon_changed)
	GameState.night_action_mode_changed.connect(_on_night_action_mode_changed)
	GameState.equipped_weapon_changed.connect(_on_equipped_weapon_changed)


func fit_layout(narrow: bool, compact: bool) -> void:
	$TimeStrip.fit_layout(compact)
	$Backpack.fit_layout(narrow, Rect2(-4, 62, 193, 46))
	$Exit.fit_layout(narrow, Rect2(201, 62, 154, 46))
	$Mode.fit_layout(narrow, Rect2(-4, 116, 193, 46))
	$Equipment.fit_layout(narrow, Rect2(201, 116, 252, 46))
	$Location.position.y = 169 if narrow else 212


func show_location(location_id: StringName) -> void:
	var location := ScavengeLocationDatabase.get_location(location_id)
	$Location.text = "地点  %s" % location.get("name", "拾荒地点")
	$Location.reset_size()
	_on_backpack_or_weapon_changed()


func _refresh_count_badge() -> void:
	if GameState.night_backpack != null:
		%Count.text = "%d/%d" % [GameState.night_backpack.get_used_slots(), GameState.night_backpack.capacity]


func _on_backpack_or_weapon_changed() -> void:
	_refresh_count_badge()
	_refresh_combat_and_weapon_bars()


func _on_night_action_mode_changed(_mode: int) -> void:
	_refresh_combat_and_weapon_bars()


func _on_equipped_weapon_changed(_wid: StringName) -> void:
	_refresh_combat_and_weapon_bars()


func _refresh_combat_and_weapon_bars() -> void:
	if not GameState.is_night_scavenge_active():
		return
	var is_combat: bool = GameState.is_combat_mode()
	if _mode_toggle_bar != null:
		_mode_toggle_bar.set_combat_state(is_combat)
	if _weapon_strip != null:
		var wstats: Dictionary = GameState.get_equipped_weapon_stats()
		var avail_count: int = GameState.get_available_night_weapons().size()
		_weapon_strip.set_weapon_info(wstats["id"], String(wstats["name"]), int(round(float(wstats["damage"]))), float(wstats["backstab_mult"]), avail_count > 1, is_combat)
