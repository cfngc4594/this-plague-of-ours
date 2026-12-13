class_name GameplayArea
extends Node3D

## Per-area geometry, navigation and shared prop restoration. An empty location
## uses the shelter's RunState dictionaries, exactly like the world_* accessors.
@onready var shelter_builder: ShelterBuilder = $ShelterWorld
@onready var nav_debug: NavDebugVisualizer = $NavDebugVisualizer
@onready var _props: PropLayout = $Interactables
@onready var _survivors_root: Node3D = $Survivors
var response: OutbreakResponse
var nav_graph := NavGraph.new()
var _location: Dictionary = {}


func _spawn_survivor(config: Dictionary, spawn: Dictionary = {}) -> SurvivorAgent:
	var agent := preload("res://scenes/characters/survivor.tscn").instantiate() as SurvivorAgent
	_survivors_root.add_child(agent)
	agent.setup(config, nav_graph, spawn)
	return agent


func _bay_id(wx: float, fidx: int) -> String:
	for bay in _location.get("room_bays", []):
		if int(bay["floor"]) == fidx and wx >= float(bay["x_min"]) - 0.05 and wx <= float(bay["x_max"]) + 0.05:
			return String(bay["id"])
	for ext in _location.get("exterior_zones", []):
		if fidx == 0 and wx >= float(ext["x_min"]) - 0.05 and wx <= float(ext["x_max"]) + 0.05:
			return String(ext["id"])
	return ""


func _spawn_doors(walls: Array) -> void:
	var rs := GameState.run_state
	var mats := shelter_builder.materials
	var location_id := GameState.get_active_location_id()
	for p in walls:
		if not p.get("has_door", false):
			continue
		var did := StringName(p["door_id"])
		var fidx: int = int(p["floor"])
		var wx: float = float(p["x"])
		var is_locked: bool = rs.is_world_door_locked(did, bool(p.get("starts_locked", false)), location_id)
		var is_open: bool = false if is_locked else rs.is_world_door_open(did, bool(p.get("starts_open", false)), location_id)
		var left_rid: String = _bay_id(wx - 0.5, fidx)
		var right_rid: String = _bay_id(wx + 0.5, fidx)
		var door := _props.door_scene.instantiate() as InteriorDoor
		_props.add_child(door)
		door.build_door(did, p["door_label"], fidx, wx, is_open, mats, is_locked, left_rid, right_rid)


func _spawn_props(props: Array) -> void:
	var rs := GameState.run_state
	var mats := shelter_builder.materials
	var location_id := GameState.get_active_location_id()
	for prop in props:
		var pid := StringName(prop["id"])
		var fidx: int = int(prop["floor"])
		var pos := PropLayout.prop_position(prop, GameState.active_floor_levels)
		var rid: String = _bay_id(float(prop["x"]), fidx)

		if prop["type"] == "rubble":
			if not rs.is_world_rubble_cleared(pid, location_id):
				var rubble := _props.rubble_scene.instantiate() as RubblePile
				rubble.room_id = rid
				_props.add_child(rubble)
				rubble.build_rubble(pid, prop["label"], fidx, pos, mats)
				rubble.cleared_with_loot.connect(_on_rubble_cleared_with_loot)
			elif rs.has_world_container_loot(pid, location_id):
				_spawn_loot_bundle(pid, String(prop["label"]) + "碎料", fidx, pos, rid)
		elif prop["type"] == "cabinet":
			var cab_locked: bool = rs.is_world_container_locked(pid, bool(prop.get("starts_locked", false)), location_id)
			var cab_searched: bool = rs.is_world_container_searched(pid, location_id)
			var cabinet := _props.cabinet_scene.instantiate() as ScavengeCabinet
			cabinet.room_id = rid
			_props.add_child(cabinet)
			cabinet.build_cabinet(pid, prop["label"], fidx, pos, mats, cab_searched, cab_locked, prop.get("model", ""))
		elif prop["type"] == "hiding_alcove":
			var alcove := _props.alcove_scene.instantiate() as HidingAlcove
			alcove.room_id = rid
			_props.add_child(alcove)
			alcove.build_alcove(pid, prop["label"], fidx, pos, mats)


func _spawn_loot_bundle(source_id: StringName, label: String, floor_idx: int, pos: Vector3, room_id: String = "") -> void:
	var bundle := preload("res://scenes/interactables/loot_bundle.tscn").instantiate() as LootBundle
	bundle.room_id = room_id
	_props.add_child(bundle)
	bundle.build_bundle(source_id, label, floor_idx, pos, shelter_builder.materials)


func _on_rubble_cleared_with_loot(container_id: StringName, label: String, floor_idx: int, world_pos: Vector3) -> void:
	var rid: String = ""
	if GameState.is_night_scavenge_active() and is_instance_valid(GameState.active_fog_manager):
		rid = GameState.active_fog_manager.find_room_at(world_pos.x, floor_idx)
	_spawn_loot_bundle(container_id, label, floor_idx, world_pos, rid)
	if GameState.is_night_scavenge_active():
		GameState.night_loot_panel_requested.emit(container_id, label)
	else:
		GameState.loot_panel_requested.emit(container_id, label)
