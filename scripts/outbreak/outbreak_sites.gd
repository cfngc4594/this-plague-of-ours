class_name OutbreakSites
extends RefCounted

## Fixed residents make a return journey intelligible. Health and absence
## use the same per-site ledger as the other people in the building.
const SUPPLIES := {
	&"occupied_clinic": {
		"oc_cab_f0_pharmacy": {"blocker": 1},
		"oc_cab_f2_medstore_locked": {"blocker": 1},
	},
}

const PLACEMENTS := {
	&"abandoned_house": [[&"listener", 1, -4.28]],
	&"ruined_grocery": [[&"runner", 2, 5.7]],
	&"occupied_clinic": [[&"heavy", 0, 6.35], [&"listener", 2, -6.8]],
	&"boiler_house": [[&"heavy", 1, -6.24]],
	&"canteen": [[&"listener", 1, 4.2]],
	&"textile_depot": [[&"listener", 2, -7.23], [&"runner", 0, 6.9]],
	&"bus_station": [[&"runner", 1, -5.38]],
	&"workers_hall": [[&"listener", 2, 7.2]],
	&"riverside_market": [[&"heavy", 0, -8.32]],
}

const TYPES := {
	&"listener": {
		"name": "探听者", "max_hp": 68, "damage": 15, "hearing": 1.22,
		"walk": 1.33, "chase": 2.78, "interval": 1.46,
		"coat_color": Color("425552"), "accent_color": Color("d6aa67"),
	},
	&"runner": {
		"name": "疾行者", "max_hp": 54, "damage": 13, "hearing": 1.0,
		"walk": 1.75, "chase": 3.32, "interval": 1.58,
		"coat_color": Color("863f34"), "accent_color": Color("dd6336"),
	},
	&"heavy": {
		"name": "撞门者", "max_hp": 98, "damage": 19, "hearing": 0.97,
		"walk": 1.12, "chase": 2.51, "interval": 0.91,
		"coat_color": Color("443b37"), "accent_color": Color("c1793b"),
	},
}


static func street_kind(day: int) -> StringName:
	return [&"listener", &"runner", &"heavy"][maxi(0, day - 1) % 3]


static func street_report(day: int) -> String:
	match street_kind(day):
		&"listener": return "三号楼的街坊说，今天有个影子贴着门听，连楼上拖椅子的声音都听得见。"
		&"runner": return "厂门口有人报信，今天有个跑得特别快的。别等它看见你才往暗处躲。"
		_: return "听见连着几下重响就离门远点，昨儿六号楼的木门没撑多久。"


static func profile(id: StringName, kind: StringName, floor_id: int, x: float) -> Dictionary:
	var spec: Dictionary = TYPES[kind].duplicate()
	spec.merge({"id": id, "kind": kind, "floor": floor_id, "x": x, "facing": -signf(x)})
	return spec


static func occupants(site: StringName, turned: Dictionary = {}) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for entry in PLACEMENTS.get(site, []):
		var id := StringName("infected_%s_%d" % [site, list.size()])
		list.append(profile(id, entry[0], entry[1], entry[2]))
	for id in turned:
		var former: TurnedResident = turned[id]
		if former.site == site and not former.departed:
			list.append(former.profile(id))
	return list


## Map previews use existing records only. Opening the map must not
## initialize any loot, mark a visit, or wake up a resident.
static func scout(site: StringName, records: Dictionary, humans: int, turned: Dictionary = {}) -> Dictionary:
	var names: PackedStringArray = []
	for spec in occupants(site, turned):
		var record: Dictionary = records.get(String(spec.id), {})
		if record.get("alive", true) and float(record.get("hp", spec.max_hp)) > 0.0:
			names.append(spec.name)
	var risk := mini(2, names.size() + mini(humans, 1))
	var label := ["低危", "警戒", "高危"][risk] as String
	if names.is_empty():
		label += " · 未见感染者"
	else:
		label += " · " + "、".join(names)
	return {"tier": risk, "label": label, "count": names.size()}


static func apartment_shadows() -> Array[Dictionary]:
	return [
		{"id": "shadow_g", "type": "hiding_alcove", "label": "一楼梯下",
				"floor": 0, "x": 0.06, "z": -1.62},
		{"id": "shadow_u", "type": "hiding_alcove", "label": "二楼管井",
				"floor": 1, "x": -1.82, "z": -1.64},
		{"id": "shadow_t", "type": "hiding_alcove", "label": "三楼库房",
				"floor": 2, "x": -0.22, "z": -1.62},
	]
