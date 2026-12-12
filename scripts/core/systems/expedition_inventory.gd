class_name ExpeditionInventory
extends RefCounted

## Finite backpack transfers and equipment must change together before notifying the HUD.
var session: GameSession
var run_state: RunState:
	get:
		return session.run_state


func _init(runtime: GameSession) -> void:
	session = runtime


func get_available_night_weapons() -> Array[StringName]:
	var weapons: Array[StringName] = []
	for wid in ItemDatabase.WEAPON_PRIORITY:
		if wid == &"fists":
			weapons.append(wid)
		elif session.night_backpack != null and session.night_backpack.has_item(wid):
			weapons.append(wid)
	return weapons


func get_best_available_night_weapon() -> StringName:
	var avail: Array[StringName] = get_available_night_weapons()
	return avail[0] if not avail.is_empty() else &"fists"


func get_equipped_weapon_id() -> StringName:
	sync_equipment()
	return session.selected_weapon_id


func get_equipped_weapon_stats() -> Dictionary:
	return ItemDatabase.get_weapon_stats(get_equipped_weapon_id())


func set_equipped_weapon(weapon_id: StringName) -> void:
	var avail: Array[StringName] = get_available_night_weapons()
	if not avail.has(weapon_id):
		weapon_id = get_best_available_night_weapon()
	if session.selected_weapon_id != weapon_id:
		session.selected_weapon_id = weapon_id
		session.equipped_weapon_changed.emit(session.selected_weapon_id)


func cycle_equipped_weapon() -> StringName:
	var avail: Array[StringName] = get_available_night_weapons()
	if avail.is_empty():
		return &"fists"
	var idx: int = avail.find(session.selected_weapon_id)
	var next_id: StringName = avail[(idx + 1) % avail.size()]
	set_equipped_weapon(next_id)
	return next_id


func sync_equipment() -> void:
	var avail: Array[StringName] = get_available_night_weapons()
	if not avail.has(session.selected_weapon_id):
		session.selected_weapon_id = avail[0] if not avail.is_empty() else &"fists"
		session.equipped_weapon_changed.emit(session.selected_weapon_id)


## Transfers items between a night container and the finite-slot night backpack.
func transfer_container_to_backpack(container_id: StringName, item_id: StringName, amount: int = 1) -> int:
	if not session.is_night_scavenge_active() or run_state == null or session.night_backpack == null:
		return 0
	var loc_id: StringName = session.active_location_id
	var loot: Dictionary = run_state.get_world_container_loot(container_id, loc_id)
	var avail: int = int(loot.get(String(item_id), 0))
	if avail <= 0:
		return 0
	var room: int = session.night_backpack.get_max_addable(item_id)
	var to_move: int = mini(mini(avail, maxi(amount, 0)), room)
	if to_move <= 0:
		return 0
	var removed: int = run_state.remove_from_world_container(container_id, item_id, to_move, loc_id)
	var added: int = session.night_backpack.add_item(item_id, removed)
	if added < removed:
		run_state.put_into_world_container(container_id, item_id, removed - added, loc_id)
	if added > 0:
		# Auto-equip better weapon if player picked up knife/crowbar/shovel while holding weaker gear
		if ItemDatabase.is_weapon_item(item_id):
			var cur_idx: int = ItemDatabase.WEAPON_PRIORITY.find(session.selected_weapon_id)
			var new_idx: int = ItemDatabase.WEAPON_PRIORITY.find(item_id)
			if new_idx >= 0 and (cur_idx < 0 or new_idx < cur_idx):
				session.selected_weapon_id = item_id
				session.equipped_weapon_changed.emit(session.selected_weapon_id)
		session.backpack_changed.emit()
		session.container_loot_changed.emit(container_id)
	return added


func transfer_all_container_to_backpack(container_id: StringName) -> int:
	if not session.is_night_scavenge_active() or run_state == null or session.night_backpack == null:
		return 0
	var total_added: int = 0
	var loc_id: StringName = session.active_location_id
	for iid in ItemDatabase.ITEM_ORDER:
		var loot: Dictionary = run_state.get_world_container_loot(container_id, loc_id)
		var avail: int = int(loot.get(String(iid), 0))
		if avail > 0:
			total_added += transfer_container_to_backpack(container_id, iid, avail)
	return total_added


func transfer_backpack_to_container(container_id: StringName, item_id: StringName, amount: int = 1) -> int:
	if not session.is_night_scavenge_active() or run_state == null or session.night_backpack == null:
		return 0
	var removed: int = session.night_backpack.remove_item(item_id, amount)
	if removed <= 0:
		return 0
	run_state.put_into_world_container(container_id, item_id, removed, session.active_location_id)
	sync_equipment()
	session.backpack_changed.emit()
	session.container_loot_changed.emit(container_id)
	return removed


func transfer_backpack_slot_to_container(container_id: StringName, slot_idx: int, amount: int = 1) -> int:
	if not session.is_night_scavenge_active() or run_state == null or session.night_backpack == null:
		return 0
	var res: Dictionary = session.night_backpack.remove_from_slot(slot_idx, amount)
	var removed: int = int(res.get("removed", 0))
	var iid: StringName = res.get("item_id", &"")
	if removed <= 0 or iid == &"":
		return 0
	run_state.put_into_world_container(container_id, iid, removed, session.active_location_id)
	sync_equipment()
	session.backpack_changed.emit()
	session.container_loot_changed.emit(container_id)
	return removed
