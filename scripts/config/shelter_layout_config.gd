@tool
class_name ShelterLayoutConfig
extends RefCounted

## Three floors of the factory apartments. The old ground and first landing
## coordinates, object IDs and existing construction slots stay intact.

const HOUSE_X_MIN: float = -8.6
const HOUSE_X_MAX: float = 8.6
const WALKABLE_X_MIN: float = -8.15
const WALKABLE_X_MAX: float = 8.15

const FLOOR_LEVELS: Array[float] = [0.0, 3.2, 6.4]
const ROOF_Y := FLOOR_LEVELS[2] + ShelterConstants.FLOOR_HEIGHT + ShelterConstants.SLAB_THICKNESS

## Staircase connects Floor 0 G_Center to Floor 1 U_Hall
const STAIR_BOTTOM_X: float = -1.6
const STAIR_TOP_X: float = 1.6
const STAIR_BOTTOM_Y: float = FLOOR_LEVELS[0]
const STAIR_TOP_Y: float = FLOOR_LEVELS[1]

## Vertical ladder connects Floor 0 G_Right to Floor 1 U_Hall
const LADDER_X: float = 5.4
const LADDER_BOTTOM_Y: float = FLOOR_LEVELS[0]
const LADDER_TOP_Y: float = FLOOR_LEVELS[1]

static func get_floor_x_bounds() -> Array[Vector2]:
	var bounds: Array[Vector2] = []
	for _level in FLOOR_LEVELS:
		bounds.append(Vector2(WALKABLE_X_MIN, WALKABLE_X_MAX))
	return bounds


## Left-to-right waypoint order is stable for existing paths and saved positions.
static func get_navigation_points() -> Array[Array]:
	return [
		[
			{"x": WALKABLE_X_MIN, "tag": &"floor_end"},
			{"x": -7.3, "tag": &"poi"},
			{"x": -4.8, "tag": &"poi"},
			{"x": -3.0, "tag": &"door"},
			{"x": STAIR_BOTTOM_X, "tag": &"stair_bottom"},
			{"x": 0.0, "tag": &"floor"},
			{"x": 3.0, "tag": &"door"},
			{"x": LADDER_X, "tag": &"ladder_bottom"},
			{"x": 7.5, "tag": &"poi"},
			{"x": WALKABLE_X_MAX, "tag": &"floor_end"},
		],
		[
			{"x": WALKABLE_X_MIN, "tag": &"floor_end"},
			{"x": -7.2, "tag": &"poi"},
			{"x": -4.6, "tag": &"poi"},
			{"x": -3.0, "tag": &"door"},
			{"x": -0.6, "tag": &"floor"},
			{"x": STAIR_TOP_X, "tag": &"stair_top"},
			{"x": 3.0, "tag": &"arch"},
			{"x": LADDER_X, "tag": &"ladder_top"},
			{"x": 7.4, "tag": &"poi"},
			{"x": WALKABLE_X_MAX, "tag": &"floor_end"},
		],
		[
			{"x": WALKABLE_X_MIN, "tag": &"floor_end"},
			{"x": -7.6, "tag": &"poi"},
			{"x": -3.0, "tag": &"door"},
			{"x": STAIR_BOTTOM_X, "tag": &"stair_return"},
			{"x": 0.0, "tag": &"floor"},
			{"x": 3.0, "tag": &"door"},
			{"x": 7.55, "tag": &"poi"},
			{"x": WALKABLE_X_MAX, "tag": &"floor_end"},
		],
	]


## Room bay chunks (each chunk builds separate MeshInstance3D nodes so GL Compatibility
## never exceeds per-mesh dynamic light limits).
static func get_room_bays() -> Array[Dictionary]:
	return [
		{
			"id": "g_left",
			"name": "一楼储藏室",
			"floor": 0,
			"x_min": -8.6,
			"x_max": -3.0,
			"wall_color": Color(0.34, 0.32, 0.29),
			"floor_color": Color(0.26, 0.23, 0.20),
			"light_pos": Vector3(-5.8, 2.75, -0.35),
			"light_color": Color(1.0, 0.84, 0.64),
			"light_energy": 2.35,
			"light_range": 6.2,
			"has_window": true,
			"window_x": -6.3,
		},
		{
			"id": "g_center",
			"name": "一楼楼梯厅",
			"floor": 0,
			"x_min": -3.0,
			"x_max": 3.0,
			"wall_color": Color(0.38, 0.36, 0.33),
			"floor_color": Color(0.28, 0.25, 0.22),
			"light_pos": Vector3(-0.3, 2.78, -0.35),
			"light_color": Color(1.0, 0.88, 0.68),
			"light_energy": 2.85,
			"light_range": 6.8,
			"has_window": false,
			"window_x": 0.0,
		},
		{
			"id": "g_right",
			"name": "一楼工坊",
			"floor": 0,
			"x_min": 3.0,
			"x_max": 8.6,
			"wall_color": Color(0.31, 0.31, 0.30),
			"floor_color": Color(0.23, 0.22, 0.20),
			"light_pos": Vector3(6.0, 2.75, -0.35),
			"light_color": Color(1.0, 0.82, 0.60),
			"light_energy": 2.30,
			"light_range": 6.0,
			"has_window": true,
			"window_x": 7.0,
		},
		{
			"id": "u_left",
			"name": "二楼西室",
			"floor": 1,
			"x_min": -8.6,
			"x_max": -3.0,
			"wall_color": Color(0.36, 0.34, 0.32),
			"floor_color": Color(0.27, 0.24, 0.20),
			"light_pos": Vector3(-5.8, 5.95, -0.35),
			"light_color": Color(1.0, 0.88, 0.72),
			"light_energy": 2.40,
			"light_range": 6.2,
			"has_window": true,
			"window_x": -5.6,
		},
		{
			"id": "u_hall_west",
			"name": "二楼长廊",
			"floor": 1,
			"x_min": -3.0,
			"x_max": 3.0,
			"wall_color": Color(0.40, 0.38, 0.35),
			"floor_color": Color(0.29, 0.26, 0.22),
			"light_pos": Vector3(0.0, 5.98, -0.35),
			"light_color": Color(1.0, 0.90, 0.74),
			"light_energy": 2.95,
			"light_range": 7.0,
			"has_window": true,
			"window_x": -0.4,
			"stair_cutout": Vector2(STAIR_BOTTOM_X, STAIR_TOP_X),
		},
		{
			"id": "u_hall_east",
			"name": "二楼长廊东侧",
			"floor": 1,
			"x_min": 3.0,
			"x_max": 8.6,
			"wall_color": Color(0.32, 0.31, 0.30),
			"floor_color": Color(0.25, 0.23, 0.20),
			"light_pos": Vector3(5.8, 5.95, -0.35),
			"light_color": Color(0.98, 0.84, 0.64),
			"light_energy": 2.20,
			"light_range": 6.0,
			"has_window": false,
			"window_x": 0.0,
			"ladder_cutout": Vector2(LADDER_X - 0.52, LADDER_X + 0.52),
		},
		{
			"id": "t_left", "name": "三楼西屋", "floor": 2, "x_min": -8.6, "x_max": -3.0,
			"wall_color": Color("827663"), "floor_color": Color("433e37"),
			"light_pos": Vector3(-5.35, 9.08, -0.5), "light_color": Color("ffcf94"),
			"light_energy": 2.05, "light_range": 5.9,
			"has_window": true, "window_x": -5.55,
		},
		{
			"id": "t_landing", "name": "三楼楼道", "floor": 2, "x_min": -3.0, "x_max": 3.0,
			"wall_color": Color("716f64"), "floor_color": Color("494641"),
			"light_pos": Vector3(-0.75, 9.21, -0.22), "light_color": Color("ffc992"),
			"light_energy": 2.8, "light_range": 6.5,
			"has_window": false, "stair_cutout": Vector2(STAIR_BOTTOM_X, STAIR_TOP_X),
		},
		{
			"id": "t_right", "name": "三楼水房", "floor": 2, "x_min": 3.0, "x_max": 8.6,
			"wall_color": Color("626355"), "floor_color": Color("474340"),
			"light_pos": Vector3(5.7, 9.06, -0.3), "light_color": Color("cedde0"),
			"light_energy": 1.65, "light_range": 6.0,
			"has_window": true, "window_x": 6.0,
		},
	]

## The east passage on the second storey is open.
static func get_partition_walls() -> Array[Dictionary]:
	return [
		{
			"id": "wall_g_west",
			"floor": 0,
			"x": -3.0,
			"has_door": true,
			"door_id": "door_g_west",
			"door_label": "一楼西侧门",
			"starts_open": false,
		},
		{
			"id": "wall_g_east",
			"floor": 0,
			"x": 3.0,
			"has_door": true,
			"door_id": "door_g_east",
			"door_label": "一楼东侧门",
			"starts_open": true,
		},
		{
			"id": "wall_u_west",
			"floor": 1,
			"x": -3.0,
			"has_door": true,
			"door_id": "door_u_west",
			"door_label": "二楼西室门",
			"starts_open": false,
		},
		{
			"id": "wall_t_west", "floor": 2, "x": -3.0, "has_door": true,
			"door_id": "door_t_west", "door_label": "三楼西屋门", "starts_open": true,
		},
		{
			"id": "wall_t_east", "floor": 2, "x": 3.0, "has_door": true,
			"door_id": "door_t_east", "door_label": "三楼水房门", "starts_open": false,
		},
	]

## Open structural archways (visual room-bay framing without blocking doorway)
static func get_open_archways() -> Array[Dictionary]:
	return [
		{
			"id": "arch_u_east",
			"floor": 1,
			"x": 3.0,
		},
	]

## Original coordinates remain available to compatibility callers. The two
## fixed instances and their editable transforms live in shelter.tscn.
const WORKSHOP_ID: StringName = &"workshop_main"
const WORKSHOP_FLOOR: int = 0
const WORKSHOP_X: float = 1.85
const WORKSHOP_Z: float = -1.30

## Front door & exterior visitor waiting point (Floor 0 outer-left entrance)
const FRONT_DOOR_ID: StringName = &"front_door"
const FRONT_DOOR_FLOOR: int = 0
const FRONT_DOOR_X: float = -8.35
const FRONT_DOOR_Z: float = 0.0
const FRONT_VISITOR_X: float = -9.45

## Exterior wall breaches that can be boarded up to strengthen home defense & insulation
static func get_wall_breaches() -> Array[Dictionary]:
	return [
		{
			"id": "breach_g_east",
			"label": "一楼东墙破洞",
			"floor": 0,
			"x": 8.48,
			"z": -0.42,
			"side": 1.0,
			"cost": {&"wood": 4, &"parts": 2},
		},
		{
			"id": "breach_u_west",
			"label": "二楼西墙破洞",
			"floor": 1,
			"x": -8.48,
			"z": -0.42,
			"side": -1.0,
			"cost": {&"wood": 4, &"parts": 2},
		},
	]

## Keep the landings and the access to the water room clear.
static func get_build_slots() -> Array[Dictionary]:
	return [
		{
			"id": "slot_g_left",
			"label": "一楼储藏室空位",
			"floor": 0,
			"x": -6.0,
			"z": -1.25,
		},
		{
			"id": "slot_g_right",
			"label": "一楼工坊空位",
			"floor": 0,
			"x": 4.2,
			"z": -1.25,
		},
		{
			"id": "slot_u_left",
			"label": "二楼西室空位",
			"floor": 1,
			"x": -6.0,
			"z": -1.25,
		},
		{
			"id": "slot_u_center",
			"label": "二楼长廊空位",
			"floor": 1,
			"x": 3.95,
			"z": -1.25,
		},
		{
			"id": "slot_g_east",
			"label": "一楼工坊东空位",
			"floor": 0,
			"x": 6.45,
			"z": -1.25,
		},
		{
			"id": "slot_u_hall_west",
			"label": "二楼楼梯口空位",
			"floor": 1,
			"x": 2.25,
			"z": -1.25,
		},
		{
			"id": "slot_u_east",
			"label": "二楼东侧空位",
			"floor": 1,
			"x": 6.55,
			"z": -1.25,
		},
		{"id": "slot_t_window", "label": "三楼西窗", "floor": 2, "x": -5.8, "z": -1.18},
		{"id": "slot_t_west", "label": "三楼西屋", "floor": 2, "x": -3.98, "z": -1.18},
		{"id": "slot_t_basin", "label": "三楼水房", "floor": 2, "x": 4.03, "z": -1.18},
		{"id": "slot_t_east", "label": "三楼东窗", "floor": 2, "x": 5.83, "z": -1.18},
		{"id": "slot_t_corner", "label": "三楼东墙", "floor": 2, "x": 7.64, "z": -1.18},
	]

## Non-door interactables (rubble piles & scavengeable cabinets with deterministic Day 1 loot)
static func get_prop_interactables() -> Array[Dictionary]:
	return [
		{
			"id": "rubble_g_left",
			"type": "rubble",
			"label": "废墟堆",
			"floor": 0,
			"x": -4.3,
			"z": -0.55,
			"loot": {"wood": 5, "parts": 4, "fuel": 2},
		},
		{
			"id": "cabinet_g_left",
			"type": "cabinet",
			"label": "旧储物柜",
			"floor": 0,
			"x": -7.65,
			"z": -1.45,
			"loot": {"wood": 4, "parts": 4, "raw_food": 2, "water": 3},
		},
		{
			"id": "cabinet_g_right",
			"type": "cabinet",
			"label": "工具柜",
			"floor": 0,
			"x": 7.55,
			"z": -1.45,
			"loot": {"wood": 4, "parts": 6, "fuel": 2, "bandage": 1, "wire": 1},
		},
		{
			"id": "rubble_u_left",
			"type": "rubble",
			"label": "坍塌砖堆",
			"floor": 1,
			"x": -4.3,
			"z": -0.55,
			"loot": {"wood": 4, "parts": 3, "fuel": 1},
		},
		{
			"id": "cabinet_u_left",
			"type": "cabinet",
			"label": "衣柜",
			"floor": 1,
			"x": -7.65,
			"z": -1.45,
			"loot": {"vegetables": 2, "water": 3, "meds": 1, "bandage": 1, "millet": 1, "cloth": 4},
		},
		{
			"id": "rubble_u_east",
			"type": "rubble",
			"label": "木料碎堆",
			"floor": 1,
			"x": 7.45,
			"z": -0.55,
			"loot": {"wood": 6, "parts": 3, "raw_food": 1},
		},
		{
			"id": "cabinet_t_left", "type": "cabinet", "label": "退休工人的更衣柜",
			"floor": 2, "x": -7.62, "z": -1.38,
			"loot": {"wood": 2, "parts": 2, "flour": 2, "tea": 1, "kraut": 1, "book": 2, "seed": 1},
		},
		{
			"id": "rubble_t_landing", "type": "rubble", "label": "堆在楼道的旧门窗",
			"floor": 2, "x": 2.02, "z": -0.92, "loot": {"wood": 4, "parts": 1, "scrap": 4, "wire": 1},
		},
	]

## Starter supplies already in OUR THINGS on Day 1 morning
static func get_initial_inventory() -> Dictionary:
	return {
		"wood": 4,
		"parts": 4,
		"fuel": 1,
		"water": 2,
		"cooked_food": 1,
		"dumplings": 1,
		"lockpick": 1,
	}

## Initial 2 survivors (with Day 1 starting 4-axis survival stats so ref_02 tags show immediately)
static func get_survivor_configs() -> Array[Dictionary]:
	return [
		{
			"id": "pavle",
			"display_name": "周远",
			"subtitle": "外卖骑手",
			"backpack_slots": 12,
			"floor": 0,
			"x": -2.1,
			"facing": 1.0,
			"coat_color": Color(0.81, 0.51, 0.08),
			"accent_color": Color(0.91, 0.85, 0.64),
			"portrait_style": 0,
			"initial_stats": {
				"hunger": 54.0,
				"fatigue": 30.0,
				"injury": 34.0,
				"illness": 0.0,
				"mood": 58.0,
			},
		},
		{
			"id": "katia",
			"display_name": "林岚",
			"subtitle": "旧货摊主",
			"backpack_slots": 10,
			"floor": 1,
			"x": -5.8,
			"facing": 1.0,
			"coat_color": Color(0.32, 0.28, 0.27),
			"accent_color": Color(0.76, 0.44, 0.24),
			"portrait_style": 1,
			"initial_stats": {
				"hunger": 36.0,
				"fatigue": 52.0,
				"injury": 0.0,
				"illness": 38.0,
				"mood": 54.0,
			},
		},
	]


## Dynamically recruitable survivors who may knock on the shelter front door during the run.
static func get_recruitable_survivor_configs() -> Array[Dictionary]:
	return [
		{
			"id": "bruno",
			"display_name": "马师傅",
			"subtitle": "食堂掌勺",
			"backpack_slots": 10,
			"floor": 0,
			"x": -7.4,
			"facing": 1.0,
			"coat_color": Color(0.27, 0.30, 0.25),
			"accent_color": Color(0.76, 0.68, 0.42),
			"portrait_style": 2,
			"initial_stats": {
				"hunger": 58.0,
				"fatigue": 48.0,
				"injury": 0.0,
				"illness": 12.0,
				"mood": 52.0,
			},
		},
	]


static func get_all_survivor_configs() -> Array[Dictionary]:
	var all_cfgs: Array[Dictionary] = []
	all_cfgs.append_array(get_survivor_configs())
	all_cfgs.append_array(get_recruitable_survivor_configs())
	return all_cfgs


static func get_survivor_config(survivor_id: StringName) -> Dictionary:
	for cfg in get_all_survivor_configs():
		if StringName(cfg["id"]) == survivor_id:
			return cfg
	return {}


static func get_survivor_display_name(survivor_id: StringName) -> String:
	var cfg: Dictionary = ShelterLayoutConfig.get_survivor_config(survivor_id)
	if not cfg.is_empty():
		return String(cfg["display_name"])
	return String(survivor_id)
