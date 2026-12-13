class_name TurnedResident
extends RefCounted

## The event survives both the daily street reset and a round trip to a site.
## Keep the original spot as a fallback when there is no live AI snapshot.
const RISE_SECONDS := 3.2
var site: StringName
var spot: Vector3
var facing: float
var presence: Dictionary = {}
var departed := false


func _init(location: StringName, position: Vector3, direction: float) -> void:
	site = location
	spot = Vector3(position.x, position.y, ShelterConstants.PLAY_Z)
	facing = -1.0 if direction < 0 else 1.0


func is_home() -> bool:
	return site == &"" and not departed


func snapshot() -> Dictionary:
	return {
		"site": String(site), "x": spot.x, "y": spot.y, "facing": facing,
		"presence": presence.duplicate(true), "departed": departed,
	}


static func restore(data: Variant) -> TurnedResident:
	if not data is Dictionary or not data.get("site") is String:
		return null
	var place := StringName(data.site)
	if place != &"" and not ScavengeLocationDatabase.LOCATION_ORDER.has(place):
		return null
	for key in ["x", "y", "facing"]:
		if not (data.get(key) is float or data.get(key) is int) or not is_finite(float(data[key])):
			return null
	var record := TurnedResident.new(place, Vector3(data.x, data.y, 0), data.facing)
	if InfectedAgent.can_resume(data.get("presence")):
		record.presence = data.presence.duplicate(true)
	record.departed = data.get("departed") is bool and data.departed
	return record


func profile(id: StringName) -> Dictionary:
	var kind := &"listener"
	match id:
		&"pavle": kind = &"runner"
		&"bruno": kind = &"heavy"
	var spec := OutbreakSites.profile(StringName("turned_" + String(id)), kind, 0, spot.x)
	var original := ShelterLayoutConfig.get_survivor_config(id)
	spec.name = String(original.display_name) + "·尸变"
	spec.coat_color = (original.coat_color as Color).darkened(0.14)
	spec.accent_color = (original.accent_color as Color).darkened(0.13)
	spec.former_id = id
	spec.facing = facing
	spec.spawn_y = spot.y
	return spec
