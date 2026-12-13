class_name DoorIntegrity
extends RefCounted

## Only instantiated in the outbreak campaign. A damaged door belongs to
## one address even when two buildings happen to use the same door ID.
const INTERIOR := 3
const LOCKED := 5
const ENTRY := 5
const REINFORCED := 8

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
	recoil = 0.31
	direction = 1.0 if from_left else -1.0
	return true


func update(delta: float) -> float:
	recoil = maxf(recoil - delta, 0.0)
	return direction * 0.38 * recoil * sin(recoil * 51.0)
