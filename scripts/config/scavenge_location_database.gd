@tool
class_name ScavengeLocationDatabase
extends RefCounted

## Static data-driven configuration for Night Scavenging locations (Phase 3A).
## Each location defines its full 3D cutaway building geometry, multi-floor connectors,
## visibility rooms, locked/unlocked doors, rubble piles, locked/unlocked cabinets,
## exterior exit zones, and loot bias — cleanly decoupled from runtime persistence.

const LOCATION_ORDER: Array[StringName] = [
	&"abandoned_house",
	&"ruined_grocery",
	&"occupied_clinic",
	&"boiler_house",
	&"canteen",
	&"textile_depot",
	&"bus_station",
	&"workers_hall",
	&"riverside_market",
]

# Each builder returns a fresh dictionary. Runtime mutations must never
# change the defaults used by a second visit or a new run.
const _MAPS := {
	&"abandoned_house": preload("res://scripts/config/locations/abandoned_house.gd"),
	&"ruined_grocery": preload("res://scripts/config/locations/ruined_grocery.gd"),
	&"occupied_clinic": preload("res://scripts/config/locations/occupied_clinic.gd"),
	&"boiler_house": preload("res://scripts/config/locations/boiler_house.gd"),
	&"canteen": preload("res://scripts/config/locations/canteen.gd"),
	&"textile_depot": preload("res://scripts/config/locations/textile_depot.gd"),
	&"workers_hall": preload("res://scripts/config/locations/workers_hall.gd"),
	&"riverside_market": preload("res://scripts/config/locations/riverside_market.gd"),
	&"bus_station": preload("res://scripts/config/locations/bus_station.gd"),
}


static func get_location(location_id: StringName) -> Dictionary:
	if not _MAPS.has(location_id):
		return {}
	return _MAPS[location_id].definition()


static func get_all_locations() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for lid in LOCATION_ORDER:
		list.append(get_location(lid))
	return list
