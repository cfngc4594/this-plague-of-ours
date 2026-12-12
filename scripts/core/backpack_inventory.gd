class_name BackpackInventory
extends RefCounted

## Pure-data finite-slot backpack used during Pre-Departure Packing & Night Scavenging.
## Mirrors This War of Mine's slot-based stacking rules:
## - Fixed number of slots (`capacity`, e.g., 10 or 12)
## - Each slot holds up to ItemDatabase.get_max_stack(item_id) units of one item type
## - Adding merges into existing non-full stacks of the same item before consuming new slots
## - Rejects additions cleanly when all slots are full and no partial stack has room

var capacity: int = ShelterConstants.DEFAULT_BACKPACK_SLOTS
var slots: Array[Dictionary] = [] # Each entry: {"item_id": StringName, "count": int}


func _init(p_capacity: int = ShelterConstants.DEFAULT_BACKPACK_SLOTS) -> void:
	capacity = maxi(p_capacity, 1)


func reset(p_capacity: int = -1) -> void:
	if p_capacity > 0:
		capacity = p_capacity
	slots.clear()


func get_used_slots() -> int:
	return slots.size()


func get_free_slots() -> int:
	return maxi(capacity - slots.size(), 0)


func is_full_for(item_id: StringName) -> bool:
	return get_max_addable(item_id) <= 0


func get_item_count(item_id: StringName) -> int:
	var total: int = 0
	for s in slots:
		if s["item_id"] == item_id:
			total += int(s["count"])
	return total


func has_item(item_id: StringName, amount: int = 1) -> bool:
	return get_item_count(item_id) >= amount


func get_total_item_count() -> int:
	var total: int = 0
	for s in slots:
		total += int(s["count"])
	return total


## Returns the exact maximum number of `item_id` units that can currently fit in this backpack.
func get_max_addable(item_id: StringName) -> int:
	var stack_cap: int = ItemDatabase.get_max_stack(item_id)
	var room: int = 0
	for s in slots:
		if s["item_id"] == item_id:
			room += maxi(stack_cap - int(s["count"]), 0)
	room += get_free_slots() * stack_cap
	return room


func can_add(item_id: StringName, amount: int = 1) -> bool:
	if amount <= 0:
		return true
	return get_max_addable(item_id) >= amount


## Adds up to `amount` of `item_id`, merging into partial stacks first and opening new slots up to `capacity`.
## Returns the actual quantity added (0 if backpack is full for this item).
func add_item(item_id: StringName, amount: int = 1) -> int:
	if amount <= 0 or not ItemDatabase.has_item(item_id):
		return 0
	var stack_cap: int = ItemDatabase.get_max_stack(item_id)
	var remaining: int = amount
	var added: int = 0

	# 1. Fill existing partial stacks of the same item
	for i in range(slots.size()):
		if remaining <= 0:
			break
		var s: Dictionary = slots[i]
		if s["item_id"] == item_id:
			var cur: int = int(s["count"])
			var space: int = maxi(stack_cap - cur, 0)
			if space > 0:
				var take: int = mini(space, remaining)
				s["count"] = cur + take
				remaining -= take
				added += take

	# 2. Allocate new slots until full
	while remaining > 0 and slots.size() < capacity:
		var take: int = mini(stack_cap, remaining)
		slots.append({"item_id": item_id, "count": take})
		remaining -= take
		added += take

	return added


## Removes up to `amount` of `item_id` (draining smallest/last stack first to free slots cleanly).
## Returns the actual quantity removed.
func remove_item(item_id: StringName, amount: int = 1) -> int:
	if amount <= 0:
		return 0
	var remaining: int = amount
	var removed: int = 0

	# Traverse backwards so partial/trailing stacks are freed first
	for i in range(slots.size() - 1, -1, -1):
		if remaining <= 0:
			break
		var s: Dictionary = slots[i]
		if s["item_id"] != item_id:
			continue
		var cur: int = int(s["count"])
		var drop: int = mini(cur, remaining)
		cur -= drop
		remaining -= drop
		removed += drop
		if cur <= 0:
			slots.remove_at(i)
		else:
			s["count"] = cur

	return removed


## Removes up to `amount` from a specific UI slot index.
## Returns {"item_id": StringName, "removed": int}.
func remove_from_slot(slot_idx: int, amount: int = 1) -> Dictionary:
	if slot_idx < 0 or slot_idx >= slots.size() or amount <= 0:
		return {"item_id": &"", "removed": 0}
	var s: Dictionary = slots[slot_idx]
	var iid: StringName = s["item_id"]
	var cur: int = int(s["count"])
	var drop: int = mini(cur, amount)
	cur -= drop
	if cur <= 0:
		slots.remove_at(slot_idx)
	else:
		s["count"] = cur
	return {"item_id": iid, "removed": drop}


## Returns aggregated Dictionary[String(item_id) -> int] of all items currently carried.
func to_item_counts() -> Dictionary:
	var out: Dictionary = {}
	for s in slots:
		var k: String = String(s["item_id"])
		out[k] = int(out.get(k, 0)) + int(s["count"])
	return out


func get_slots_copy() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for s in slots:
		copy.append({"item_id": s["item_id"], "count": int(s["count"])})
	return copy


## Restoring by total count would merge partial stacks and move other items.
static func from_saved_slots(saved_capacity: int, saved_slots: Array) -> BackpackInventory:
	if saved_capacity < 1 or saved_slots.size() > saved_capacity:
		return null
	var pack := BackpackInventory.new(saved_capacity)
	for slot in saved_slots:
		if not slot is Dictionary or not slot.get("item_id") is String and not slot.get("item_id") is StringName:
			return null
		var id := StringName(slot.item_id)
		var count := int(slot.get("count", 0))
		if not ItemDatabase.has_item(id) or count < 1 or count > ItemDatabase.get_max_stack(id):
			return null
		pack.slots.append({"item_id": id, "count": count})
	return pack
