class_name DoorIntegrity
extends RefCounted

## Only instantiated in the outbreak campaign. A damaged door belongs to
## one address even when two buildings happen to use the same door ID.
const INTERIOR := 3
const LOCKED := 5
const ENTRY := 5
const REINFORCED := 8
const IMPACT_TIME := 0.31

var _records: Dictionary
var _key: String
var capacity: int
var remaining: int:
	get:
		return clampi(int(_records.get(_key, capacity)), 0, REINFORCED)
	set(value):
		_records[_key] = clampi(value, 0, REINFORCED)

var recoil := 0.0
var direction := 1.0


func _init(state: OutbreakState, site: StringName, id: StringName, maximum: int) -> void:
	_records = state.doors
	_key = String(site) + "/" + String(id)
	capacity = maximum


func strike(from_left: bool) -> bool:
	if remaining <= 0:
		return false
	remaining -= 1
	recoil = IMPACT_TIME
	direction = 1.0 if from_left else -1.0
	return true


func update(delta: float) -> float:
	recoil = maxf(recoil - delta, 0.0)
	return direction * 0.38 * recoil * sin(recoil * 51.0)


static func is_upkeep(action_id: StringName) -> bool:
	return action_id == &"mend" or action_id == &"brace"


func _cost(brace: bool) -> Dictionary:
	if brace:
		return {"wood": 2, "parts": 1}
	return {"wood": 2 if capacity == ENTRY else 1}


func action(brace: bool) -> Dictionary:
	var cost := _cost(brace)
	var label := "加固到 8 格 · 木头 2 零件 1" if brace else "修补到 %d 格 · 木头 %d" % [capacity, cost.wood]
	return {
		"id": &"brace" if brace else &"mend", "label": label, "icon": &"workshop",
		"enabled": GameState.run_state.has_items(cost), "accent": brace,
		"disabled_reason": "仓库材料不足",
	}


## Pay on completion. Another worker can use up resources on the way,
## and a cancelled order must never lose or duplicate a plank.
func mend(door: InteractableBase, sid: StringName) -> bool:
	var brace := door.active_action_id == &"brace"
	var goal := REINFORCED if brace else capacity
	if remaining >= goal or GameState.is_night_scavenge_active():
		return false
	if not GameState.run_state.consume_items(_cost(brace)):
		GameState.emit_toast(door.get_bubble_world_pos(), "仓库材料不足", false)
		return false
	remaining = goal
	recoil = 0.0
	GameState.inventory_changed.emit()
	GameState.emit_toast(door.get_bubble_world_pos(), "加固完成" if brace else "门修好了", true)
	GameState.emit_noise(door.global_position, 8.5, &"player", sid, 0.84)
	AudioManager.play_sfx(&"build_hammer", -3.0, 0.06, 0.2)
	return true
