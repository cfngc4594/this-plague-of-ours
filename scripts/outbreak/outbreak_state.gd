class_name OutbreakState
extends RefCounted

## Only the outbreak campaign owns these records. The original campaign
## has no outbreak object and keeps its original file and JSON shape.
var street := StreetNoise.new()
var doors: Dictionary = {}
var home: Dictionary = {}
var turned: Dictionary[StringName, TurnedResident] = {}
var bites: Dictionary[StringName, BiteClock] = {}
# Live flags are set when the shelter restores its watch. No visitors
# or maintenance should interrupt an attack in progress.
var drill := false # Transient practice runs have no save slot.
var active := false
var entry_busy := false
var gate_outward := false
var intrusions := 0
var escapes := 0


func add_bite(id: StringName, now: float) -> BiteClock:
	if bites.has(id):
		bites[id].bitten_again(now)
	else:
		bites[id] = BiteClock.new(now)
	return bites[id]


func snapshot() -> Dictionary:
	var residents := {}
	for id in turned:
		residents[String(id)] = turned[id].snapshot()
	var clocks := {}
	for id in bites:
		clocks[String(id)] = bites[id].snapshot()
	return {
		"turned": residents, "bites": clocks,
		"street": street.snapshot(), "gate_outward": gate_outward,
		"doors": doors.duplicate(true), "home": home.duplicate(true),
		"intrusions": intrusions, "escapes": escapes,
	}


static func restore(data: Dictionary) -> OutbreakState:
	var state := OutbreakState.new()
	state.gate_outward = data.get("gate_outward") == true
	if data.get("turned") is Dictionary:
		for key in data.turned:
			if key is String and not key.is_empty():
				var record := TurnedResident.restore(data.turned[key])
				if record:
					state.turned[StringName(key)] = record
	if data.get("bites") is Dictionary:
		for key in data.bites:
			if key is String and not key.is_empty():
				var clock := BiteClock.restore(data.bites[key])
				if clock:
					state.bites[StringName(key)] = clock
	if data.get("street") is Dictionary:
		state.street.restore(data.street)
	if data.get("doors") is Dictionary:
		state.doors = data.doors.duplicate(true)
	if data.get("home") is Dictionary:
		state.home = data.home.duplicate(true)
	for key in ["intrusions", "escapes"]:
		var count: Variant = data.get(key)
		if count is int or count is float:
			state.set(key, maxi(0, int(count)))
	return state
