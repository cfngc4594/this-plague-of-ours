@tool
extends Node

## Runs only in an explicit headless editor check. Opening this file in a
## normal editor never touches the current scene, starts a game or quits.
var _failures := 0
var _scenes := 0
var _mounts := 0


func _ready() -> void:
	if Engine.is_editor_hint() and DisplayServer.get_name() == "headless" and "--check-previews" in OS.get_cmdline_user_args():
		_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		_failures += 1


func _run() -> void:
	if not is_inside_tree():
		return
	await _check_directory("res://scenes")
	_check(_scenes > 0 and _mounts > 0, "Expected scenes with visual model mounts")
	print("=== Editor previews: %d scenes, %d model mounts, %d failures ===" % [_scenes, _mounts, _failures])
	get_tree().quit(1 if _failures else 0)


func _check_directory(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() != "tscn":
			continue
		var path := folder.path_join(file)
		var packed := load(path) as PackedScene
		_check(packed != null, "Could not load " + path)
		if not packed:
			continue
		var instance := packed.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		add_child(instance)
		await get_tree().process_frame
		await get_tree().process_frame
		_check_mounts(instance)
		if file == "exploration_area.tscn":
			await _cycle_locations(instance)
		remove_child(instance)
		instance.queue_free()
		_scenes += 1
	for directory in DirAccess.get_directories_at(folder):
		await _check_directory(folder.path_join(directory))


func _check_mounts(instance: Node) -> void:
	for node in instance.find_children("*", "Node3D", true, false):
		if not node is ModelMount or node.model_path.is_empty():
			continue
		var count := 0
		for child in node.get_children():
			if child.owner == null and child.scene_file_path.ends_with(".glb"):
				count += 1
		_check(count == 1 and node.get_model() != null, "Missing or repeated GLB in " + str(node.get_path()))
		_mounts += 1


func _cycle_locations(area: Node) -> void:
	var building: ShelterBuilder = area.get_node("ShelterWorld")
	var rooms := building.get_node("Rooms")
	# A user-owned node placed by an artist must survive a preview refresh.
	var anchor := Marker3D.new()
	rooms.add_child(anchor)
	anchor.owner = area
	var locations: Array[StringName] = [&"shelter"]
	locations.append_array(ScavengeLocationDatabase.LOCATION_ORDER)
	locations.append(&"shelter")
	for id in locations:
		building.preview_location = String(id)
		await get_tree().process_frame
		await get_tree().process_frame
		var shelter := id == &"shelter"
		var config := ScavengeLocationDatabase.get_location(id)
		var bays: Array = ShelterLayoutConfig.get_room_bays() if shelter else config.room_bays
		var walls: Array = ShelterLayoutConfig.get_partition_walls() if shelter else config.partition_walls
		var props: Array = ShelterLayoutConfig.get_prop_interactables() if shelter else config.props
		var expected_count: int = props.size() + (ShelterLayoutConfig.get_wall_breaches().size() if shelter else config.exterior_zones.size())
		for wall in walls:
			if wall.get("has_door", false):
				expected_count += 1
		var preview := area.get_node("Interactables/LayoutPreview")
		var notice := CountyStories.get_letter(id)
		var found: Array[Node] = []
		for child in preview.get_children():
			if child.scene_file_path == "res://scenes/interactables/county_letter.tscn":
				found.append(child)
		if not notice.is_empty():
			expected_count += 1
			var position := PropLayout.letter_position(notice, config.floor_levels)
			_check(found.size() == 1 and found[0].position.is_equal_approx(position)
					and found[0].get_node("Visual/ModelMount").get_model() != null,
					"Exactly one modeled letter in the right room " + id)
		else:
			_check(found.is_empty(), "No stray letter " + id)
		_check(is_instance_valid(anchor) and anchor.get_parent() == rooms, "Preview deleted an authored node")
		_check(rooms.find_children("Room_*", "Node3D", false, false).size() == bays.size(), "Wrong room count for " + id)
		_check(preview.owner == null and preview.get_child_count() == expected_count, "Unexpected props for " + id)
		_check_mounts(area)
		print("Preview ", id, " rooms=", bays.size(), " props=", preview.get_child_count())
