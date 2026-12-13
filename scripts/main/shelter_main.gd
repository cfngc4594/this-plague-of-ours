class_name ShelterMain
extends Node3D

## Persistent composition root and compatibility API. Area-specific references
## are resolved on access so callers cannot accidentally retain the previous map.
static var skip_autoload_on_boot := false
@export var outbreak_campaign := false

const MIN_ASPECT := 4.0 / 3.0
var _paused_for_rotation := false
var _web_resize: JavaScriptObject

@onready var world_root: WorldRoot = $WorldRoot
@onready var shelter_camera: ShelterCamera = $CameraRig
@onready var environment: AreaEnvironment = $Environment
@onready var game_flow: GameFlow = $GameFlow
@onready var charcoal_overlay: CharcoalOverlay = $PostProcessing
@onready var shelter_hud: ShelterHud = $UI

var active_save_path := SaveManager.DEFAULT_SAVE_PATH:
	set(value):
		active_save_path = value
		if is_node_ready():
			game_flow.active_save_path = value
			shelter_hud.save_path = value

var nav_graph: NavGraph:
	get:
		return world_root.area.nav_graph if world_root.area != null else null

var shelter_builder: ShelterBuilder:
	get:
		return world_root.area.shelter_builder if world_root.area != null else null

var nav_debug: NavDebugVisualizer:
	get:
		return world_root.area.nav_debug if world_root.area != null else null

var build_slot_manager: BuildSlotManager:
	get:
		return world_root.build_slots

var room_fog_manager: RoomFogManager:
	get:
		return world_root.fog

var weather_atmosphere: WeatherAtmosphere:
	get:
		return environment.weather


func _ready() -> void:
	# Keep the project name stable so existing user:// saves stay in place.
	if outbreak_campaign and active_save_path == SaveManager.DEFAULT_SAVE_PATH:
		active_save_path = SaveManager.OUTBREAK_SAVE_PATH
	get_window().title = "围城余生 · 北岭县" + (" · 失序 · 尸变" if outbreak_campaign else "")
	if OS.has_feature("web"):
		# A change to the letterbox alone doesn't resize Godot's viewport.
		# Listen to the same window as the rotation prompt, even while paused.
		_web_resize = JavaScriptBridge.create_callback(func(_args: Array) -> void: _fit_window.call_deferred())
		JavaScriptBridge.get_interface("window").addEventListener("resize", _web_resize)
	else:
		get_window().size_changed.connect(_fit_window, CONNECT_DEFERRED)
	_fit_window()
	charcoal_overlay.setup(shelter_camera)
	game_flow.active_save_path = active_save_path
	game_flow.start(world_root, environment, shelter_camera, shelter_hud, skip_autoload_on_boot, outbreak_campaign)


func _fit_window() -> void:
	var window := get_window()
	var available := Vector2(window.size)
	if OS.has_feature("web"):
		# The WebGL backing buffer can be two or three times the CSS viewport.
		var browser := JavaScriptBridge.get_interface("window")
		available = Vector2(browser.innerWidth, browser.innerHeight)
		_set_rotation_pause(browser.gameRequiresRotation == true)
	elif OS.has_feature("mobile"):
		available /= maxf(DisplayServer.screen_get_scale(), 1.0)
	if available.x <= 0 or available.y <= 0:
		return
	# keep_height expands horizontally. On narrower windows give the scene
	# more height down to 4:3, then letterbox without moving input off target.
	available.y = minf(available.y, available.x / MIN_ASPECT)
	var reference := Vector2i(1280, 720)
	if available.x < 960 or available.y < 540:
		reference = Vector2i((available * 1.2).round().max(Vector2(860, 480)))
	reference.y = maxi(reference.y, ceili(reference.x / available.aspect()))
	if window.content_scale_size != reference:
		window.content_scale_size = reference


func _set_rotation_pause(required: bool) -> void:
	# Freeze the opening and the world together. Never change the player's
	# clock speed or take over a pause held by another part of the game.
	if required and not get_tree().paused:
		shelter_camera.cancel_gestures()
		get_tree().paused = true
		_paused_for_rotation = true
	elif not required and _paused_for_rotation:
		get_tree().paused = false
		_paused_for_rotation = false


func _exit_tree() -> void:
	if _web_resize:
		JavaScriptBridge.get_interface("window").removeEventListener("resize", _web_resize)
	if _paused_for_rotation:
		get_tree().paused = false


func enter_night_scavenge(
	scavenger_id: StringName,
	location_id: StringName,
	assignments: Dictionary,
	packed_backpack: BackpackInventory
) -> bool:
	return game_flow.enter_night_scavenge(scavenger_id, location_id, assignments, packed_backpack)


func complete_night_evacuation(
	forced_by_dawn: bool,
	auto_save: bool = true,
	save_path: String = "",
	show_report_modal: bool = true
) -> Array[String]:
	return game_flow.finish_exploration(forced_by_dawn, &"", auto_save, _save_slot(save_path), show_report_modal)


func complete_night_after_scavenger_death(
	dead_survivor_id: StringName,
	auto_save: bool = true,
	save_path: String = "",
	show_report_modal: bool = true
) -> Array[String]:
	return game_flow.finish_exploration(false, dead_survivor_id, auto_save, _save_slot(save_path), show_report_modal)


func rebuild_world_from_run_state(new_state: RunState) -> void:
	game_flow.rebuild_world_from_run_state(new_state)


func start_new_run(target_days: int = ShelterConstants.DEFAULT_CEASEFIRE_DAYS) -> void:
	game_flow.start_new_run(target_days)


func reload_from_save(save_path: String = "") -> bool:
	return game_flow.reload_from_save(_save_slot(save_path))


func _save_slot(override_path: String) -> String:
	return active_save_path if override_path.is_empty() else override_path


func command_run_to_exit() -> bool:
	return game_flow.commands.command_run_to_exit()


func place_facility_on_slot(slot_id: StringName, recipe_id: StringName, worker: SurvivorAgent = null) -> ConstructionSite:
	if build_slot_manager == null:
		return null
	return build_slot_manager.place_facility_on_slot(slot_id, recipe_id, worker)


func _unhandled_key_input(event: InputEvent) -> void:
	game_flow.commands.handle_key(event)


func _on_floor_clicked(screen_pos: Vector2, is_double_click: bool) -> void:
	game_flow.commands.on_floor_clicked(screen_pos, is_double_click)


func _on_interactable_bubble_activated(interactable: InteractableBase, is_double_click: bool) -> void:
	game_flow.commands.on_interactable_bubble_activated(interactable, is_double_click)


func _on_craft_confirmed(station_id: StringName, recipe_id: StringName, quantity: int = 1) -> void:
	game_flow.commands.on_craft_confirmed(station_id, recipe_id, quantity)


func _on_overnight_confirmed(assignments: Dictionary) -> void:
	game_flow.confirm_overnight(assignments)


func _sync_daytime_weather_visuals() -> void:
	environment.sync_from_state()
