class_name OutbreakState
extends RefCounted

## Only the outbreak campaign owns these records. The original campaign
## has no outbreak object and keeps its original file and JSON shape.
var street := StreetNoise.new()
var doors: Dictionary = {}
var home: Dictionary = {}
# Live flags are set when the shelter restores its watch. No visitors
# or maintenance should interrupt an attack in progress.
var active := false
var entry_busy := false
var intrusions := 0
var escapes := 0


func snapshot() -> Dictionary:
	return {
		"street": street.snapshot(),
		"doors": doors.duplicate(true), "home": home.duplicate(true),
		"intrusions": intrusions, "escapes": escapes,
	}


static func restore(data: Dictionary) -> OutbreakState:
	var state := OutbreakState.new()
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
