class_name InteractableBase
extends Node3D

## Abstract base class for all shelter & night-scavenging interactables.
## Keeps gameplay state, multi-action support, room fog membership, and reservation
## logic cleanly decoupled from its `Visual` child subtree.

@export var interactable_id: StringName = &""
@export var display_label: String = "交互物"
@export var interactable_type: StringName = &"generic"
@export var floor_index: int = 0
@export var duration: float = 2.0

var room_id: String = ""
var active_worker_id: StringName = &""
var active_action_id: StringName = &"default"
var work_progress: float = 0.0
var is_destroyed: bool = false

@onready var _visual_root: Node3D = $Visual
@onready var _stand_point: Marker3D = $InteractionPoint
@onready var _bubble_anchor: Marker3D = $BubbleAnchor


func setup_base(p_id: StringName, p_label: String, p_type: StringName, p_floor: int, p_duration: float) -> void:
	interactable_id = p_id
	display_label = p_label
	interactable_type = p_type
	floor_index = p_floor
	duration = p_duration
	# Preserve authored paths for tracks targeting fixed scene instances.
	if owner == null:
		name = "Interactable_%s" % String(p_id)


func register_to_state() -> void:
	GameState.register_interactable(self)


func can_interact() -> bool:
	return not is_destroyed


## If false, WorldInteractionBubble completely hides itself (e.g. Front Door when nobody is knocking).
func should_show_bubble() -> bool:
	return not is_destroyed


## Optional passive progress ring [0..1] for autonomous facilities (e.g. Rainwater Collector filling).
func get_passive_progress() -> float:
	return -1.0


## Optional urgent accent highlight on the bubble ring (e.g. Visitor knocking or Ready water).
func has_urgent_alert() -> bool:
	return false


## If true, clicking this bubble opens a UI panel immediately instead of running a work timer.
func opens_modal_directly() -> bool:
	return false


func open_modal() -> void:
	pass


## Returns contextual multi-action entries (used by Night Doors & Locked Cabinets).
## Empty array means standard single-click interaction.
func get_context_actions() -> Array[Dictionary]:
	return []


func is_sleep_interaction() -> bool:
	return false


## True for continuous toggleable interactions (sleeping in bed, peeking through door).
func is_continuous_action() -> bool:
	return is_sleep_interaction()


func is_working() -> bool:
	return active_worker_id != &""


func is_busy_by_other(survivor_id: StringName) -> bool:
	return active_worker_id != &"" and active_worker_id != survivor_id


func get_effective_duration() -> float:
	return duration


## Returns the exact Z = 0 floor standing coordinate for a survivor approaching from `from_pos`.
func get_interaction_stand_point(_from_pos: Vector3) -> Vector3:
	return _project_stand_point(_stand_point)


## X is editable in the scene. Y and Z must stay on the walkable floor plane.
func _project_stand_point(marker: Marker3D) -> Vector3:
	var fy: float = GameState.get_floor_y(floor_index)
	var xb: Vector2 = GameState.get_floor_x_bounds(floor_index)
	var clamped_x: float = clampf(marker.global_position.x, xb.x, xb.y)
	return Vector3(clamped_x, fy, ShelterConstants.PLAY_Z)


func get_bubble_world_pos() -> Vector3:
	return _bubble_anchor.global_position


func get_work_anim_mode() -> StringName:
	return &"work_back"


func get_work_status_text() -> String:
	return "处理 %s" % display_label


func get_action_tooltip() -> String:
	return display_label


func get_icon_variant() -> StringName:
	return interactable_type


func begin_work_action(survivor_id: StringName, action_id: StringName = &"default") -> bool:
	active_action_id = action_id
	var ok: bool = begin_work(survivor_id)
	if not ok:
		active_action_id = &"default"
	return ok


func begin_work(survivor_id: StringName) -> bool:
	if not can_interact() or is_busy_by_other(survivor_id):
		return false
	active_worker_id = survivor_id
	work_progress = 0.0
	GameState.interactable_state_changed.emit(interactable_id)
	return true


## Advances work progress (scaled by survivor's work_speed_multiplier).
## Returns true on the exact tick work finishes.
func update_work(delta: float, survivor_id: StringName, speed_mult: float = 1.0) -> bool:
	if active_worker_id != survivor_id or not can_interact():
		return false
	var eff_dur: float = get_effective_duration()
	if eff_dur <= 0.01:
		work_progress = 1.0
	else:
		work_progress = clampf(work_progress + (delta * maxf(speed_mult, 0.1)) / eff_dur, 0.0, 1.0)
	_on_work_progress_visual(work_progress)
	if work_progress >= 1.0:
		active_worker_id = &""
		complete_work(survivor_id)
		active_action_id = &"default"
		return true
	return false


func cancel_work(survivor_id: StringName) -> void:
	if active_worker_id != survivor_id:
		return
	active_worker_id = &""
	active_action_id = &"default"
	work_progress = 0.0
	_on_work_progress_visual(0.0)
	GameState.interactable_state_changed.emit(interactable_id)


## A resumed daytime checkpoint has no live work orders. Return the
## reserved supplies to the checkpoint copy, never to the running world.
func reserved_items() -> Dictionary:
	return {}


func cancel_pending_reservation(_survivor_id: StringName) -> void:
	pass


func complete_work(_survivor_id: StringName) -> void:
	work_progress = 0.0
	if is_inside_tree():
		GameState.interactable_state_changed.emit(interactable_id)


func _on_work_progress_visual(_progress: float) -> void:
	pass
