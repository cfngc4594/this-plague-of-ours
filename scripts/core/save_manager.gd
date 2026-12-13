class_name SaveManager
extends RefCounted

## Handles JSON persistence of RunState to user:// (native & Web IndexedDB compatible).
## Supports custom file paths so automated tests never touch the player's real save file.

const OUTBREAK_SAVE_PATH := "user://beiling_turning_save.json"
const PRE_TURNING_SAVE_PATH := "user://beiling_outbreak_save.json"
const DEFAULT_SAVE_PATH: String = "user://this_plague_of_ours_save.json"


static func save_run(run_state: RunState, path: String = DEFAULT_SAVE_PATH) -> bool:
	if run_state == null or (run_state.outbreak and run_state.outbreak.drill):
		return false
	# A caller using the legacy default must never replace the other campaign.
	if run_state.outbreak and path == DEFAULT_SAVE_PATH:
		path = OUTBREAK_SAVE_PATH
	if path == PRE_TURNING_SAVE_PATH or (not run_state.outbreak and path == OUTBREAK_SAVE_PATH):
		return false
	# Keep the last good checkpoint until all bytes of the new one are on disk.
	var pending := path + ".tmp"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: failed to open '%s' for writing (err=%d)" % [path, FileAccess.get_open_error()])
		return false
	var stored := file.store_string(run_state.to_json())
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK or DirAccess.rename_absolute(pending, path) != OK:
		DirAccess.remove_absolute(pending)
		push_error("SaveManager: could not replace '%s'" % path)
		return false
	return true


## Import only on boot and only into an empty slot. Never modify the earlier
## game's file, even when the two builds are launched in alternating order.
static func boot_outbreak(
	current := OUTBREAK_SAVE_PATH, previous := PRE_TURNING_SAVE_PATH
) -> RunState:
	if has_save(current):
		return load_run(current)
	var imported := load_run(previous)
	if imported == null or not imported.outbreak:
		return null
	# Keep the loaded state playable even if the first write fails. Normal
	# autosaves can retry in the new slot without changing the source file.
	save_run(imported, current)
	return imported


static func load_run(path: String = DEFAULT_SAVE_PATH) -> RunState:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var content: String = file.get_as_text()
	file.close()
	var rs := RunState.new()
	if not rs.from_json(content):
		push_error("SaveManager: corrupt or invalid JSON in '%s'" % path)
		return null
	return rs


static func has_save(path: String = DEFAULT_SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


static func delete_save(path: String = DEFAULT_SAVE_PATH) -> void:
	if FileAccess.file_exists(path):
		var err: Error = DirAccess.remove_absolute(path)
		if err != OK:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
