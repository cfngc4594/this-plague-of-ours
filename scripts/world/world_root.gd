class_name WorldRoot
extends Node3D

## Only this node owns the lifetime of a playable area. Unparent synchronously
## (including during a signal callback), then let Godot free it at frame end.
@export var shelter_scene: PackedScene
@export var exploration_scene: PackedScene
var area: GameplayArea

var build_slots: BuildSlotManager:
	get:
		return (area as ShelterArea).build_slots if area is ShelterArea else null

var fog: RoomFogManager:
	get:
		return (area as ExplorationArea).fog if area is ExplorationArea else null


func enter_shelter() -> void:
	if area != null:
		return
	# The first shelter is authored in main.tscn so it can be seen in the editor.
	area = get_node_or_null("Shelter")
	if area == null:
		area = shelter_scene.instantiate() as ShelterArea
		add_child(area)
	(area as ShelterArea).populate()


func enter_exploration(location: Dictionary, resume: Dictionary = {}) -> SurvivorAgent:
	assert(area == null)
	# On a cold start into an expedition the editor's shelter was never
	# populated. Detach it before the first night frame.
	var preview := get_node_or_null("Shelter")
	if preview:
		remove_child(preview)
		preview.queue_free()
	area = exploration_scene.instantiate() as ExplorationArea
	add_child(area)
	return (area as ExplorationArea).populate(location, resume)


func leave_area() -> void:
	if area == null:
		return
	GameState.active_fog_manager = null
	remove_child(area)
	area.queue_free()
	area = null
	# The backpack and night counters must live through the upcoming settlement.
	GameState.reset_scene_registries(false)
