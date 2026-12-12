class_name ShelterConstants
extends RefCounted

## 1:1 physical scale constants (meters)
const CHARACTER_HEIGHT: float = 1.75
const FLOOR_HEIGHT: float = 3.2
const ROOM_DEPTH: float = 4.0
const PLAY_Z: float = 0.0

## Building Z bounds (interior spans [-2.0, +2.0] = 4.0m depth)
const ROOM_Z_BACK: float = -2.0
const ROOM_Z_FRONT: float = 2.0
const BACK_WALL_THICKNESS: float = 0.36
const OUTER_WALL_THICKNESS: float = 0.44
const PARTITION_WALL_THICKNESS: float = 0.24
const SLAB_THICKNESS: float = 0.30
const DOORWAY_HEIGHT: float = 2.30
const DOORWAY_Z_HALF: float = 0.68

## Survivor locomotion speeds (m/s)
const WALK_SPEED: float = 1.65
const RUN_SPEED: float = 3.55
## Measured along each incline. Leave time to transfer weight to the next tread/rung.
const STAIR_WALK_SPEED: float = 0.88
const STAIR_RUN_SPEED: float = 1.29
const LADDER_WALK_SPEED: float = 0.73
const LADDER_RUN_SPEED: float = 1.01

## Input thresholds (desktop + landscape touch friendly)
const DRAG_THRESHOLD_PX: float = 10.0
const DOUBLE_CLICK_MAX_DELAY: float = 0.32
const DOUBLE_CLICK_MAX_DIST_PX: float = 22.0

## Camera defaults (This War of Mine low-FOV side-view feel matching ref_01 framing)
const CAMERA_FOV: float = 32.0
const CAMERA_DEFAULT_Z: float = 28.3
const CAMERA_MIN_Z: float = 10.5
const CAMERA_MAX_Z: float = 31.5
const CAMERA_CLOSE_Z: float = 14.8
const CAMERA_NIGHT_DEFAULT_Z: float = 16.2
const CAMERA_DAMPING: float = 8.5
const CAMERA_KEY_PAN_SPEED: float = 10.0

## World bounds for camera clamping (daytime shelter defaults)
const WORLD_MIN_X: float = -10.5
const WORLD_MAX_X: float = 10.5
const WORLD_MIN_Y: float = 0.8
const WORLD_MAX_Y: float = 6.8

## Interaction durations (seconds)
const RUBBLE_CLEAR_DURATION: float = 3.2
const RUBBLE_SHOVEL_DURATION: float = 1.35
const CABINET_SEARCH_DURATION: float = 2.6
const DOOR_TOGGLE_DURATION: float = 0.65
const LOCKPICK_DURATION: float = 1.55
const CROWBAR_DURATION: float = 2.85
const EXIT_EVAC_DURATION: float = 0.25
const WALL_BREACH_PATCH_DURATION: float = 3.0
const FRONT_DOOR_ANSWER_DURATION: float = 0.55
const HEATER_FUEL_DURATION: float = 0.9
const RAIN_FILTER_DURATION: float = 1.15
const RAIN_COLLECT_DURATION: float = 0.9
const RADIO_TUNE_DURATION: float = 1.35

## Phase 4: Climate, facilities, visitors & campaign constants
const DEFAULT_CEASEFIRE_DAYS: int = 12
const QUICK_CEASEFIRE_DAYS: int = 6
const COLD_DANGER_TEMP_C: float = 10.0
const HEATER_MAX_FUEL: float = 6.0
const HEATER_DAY_BURN_PER_HOUR: float = 0.06
const HEATER_NIGHT_BURN: float = 1.0
const RAINWATER_FILL_GAME_HOURS: float = 3.5
const RAINWATER_YIELD_PER_FILTER: int = 4
const VISITOR_ARRIVE_MINUTES: float = 570.0 # 09:30 am
const VISITOR_LEAVE_MINUTES: float = 1110.0 # 06:30 pm
const AWAY_HELPER_RETURN_MINUTES: float = 1110.0 # 06:30 pm

## Phase 3B: Night stealth noise propagation radii (meters, 3D distance)
const NOISE_RADIUS_LOCKPICK: float = 1.6
const NOISE_RADIUS_WALK: float = 2.6
const NOISE_RADIUS_SEARCH: float = 2.8
const NOISE_RADIUS_DOOR: float = 3.4
const NOISE_RADIUS_NPC_MOVE: float = 4.4
const NOISE_RADIUS_NPC_VOICE: float = 5.8
const NOISE_RADIUS_RUBBLE: float = 7.0
const NOISE_RADIUS_RUN: float = 8.4
const NOISE_RADIUS_CROWBAR: float = 9.0
const NOISE_RADIUS_COMBAT: float = 12.8

## Phase 3B: NPC perception & combat constants
const NPC_PATROL_SPEED: float = 1.25
const NPC_INVESTIGATE_SPEED: float = 1.65
const NPC_CHASE_SPEED: float = 2.85
const NPC_VISION_RANGE: float = 8.4
const NPC_MELEE_RANGE: float = 1.20
const NPC_ATTACK_COOLDOWN: float = 1.25
const NPC_CAUTIOUS_WARN_DURATION: float = 4.2
const PLAYER_AMBIENT_WAVE_THRESHOLD: float = 5.2

## Daytime clock constants (06:00 am = 360 min .. 08:00 pm = 1200 min)
const DAY_START_MINUTES: float = 360.0
const DAY_END_MINUTES: float = 1200.0
## At 1x speed, 7.0 in-game minutes pass per real second (~120 real seconds per full day)
const GAME_MINUTES_PER_REAL_SEC: float = 7.0

## Night scavenging clock constants (09:00 pm = 1260 min .. 05:00 am = 1740 min)
const NIGHT_START_MINUTES: float = 1260.0
const NIGHT_END_MINUTES: float = 1740.0
## At 1x speed, 3.2 in-game minutes pass per real second (~150 real seconds per full night)
const NIGHT_MINUTES_PER_REAL_SEC: float = 3.2

## Default survivor backpack slot count for night scavenging
const DEFAULT_BACKPACK_SLOTS: int = 12

## Palette accents (This War of Mine inspired muted cold/warm contrast)
const COLOR_CUT_BLACK := Color(0.015, 0.016, 0.02, 1.0)
const COLOR_ACCENT_ORANGE := Color(0.91, 0.50, 0.15, 1.0)
const COLOR_DANGER_RED := Color(0.86, 0.28, 0.22, 1.0)
const COLOR_COLD_BLUE := Color(0.32, 0.66, 0.92, 1.0)
const COLOR_GOOD_GREEN := Color(0.48, 0.80, 0.54, 1.0)
const COLOR_PAPER_WHITE := Color(0.90, 0.89, 0.85, 1.0)
const COLOR_CHALK_BG := Color(0.075, 0.08, 0.09, 0.94)
const COLOR_RING_WHITE := Color(0.93, 0.92, 0.89, 1.0)
const COLOR_BUBBLE_BG := Color(0.06, 0.065, 0.075, 0.86)
const COLOR_BUBBLE_HOVER_BG := Color(0.14, 0.145, 0.16, 0.94)
