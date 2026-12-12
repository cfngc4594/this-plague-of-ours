@tool
extends RefCounted

## Coordinates shared by the cutaway, the imported meshes and the contact solver.
## Z=0 stays walkable even while somebody is using the stairs in front of it.
const LANDING_EDGE := 0.30
const STAIR_Z := 0.96
const TREAD_COUNT := 14
const TREAD_RISE := ShelterConstants.FLOOR_HEIGHT / TREAD_COUNT
const TREAD_OVERHANG := 0.0275
const LADDER_Z := 0.73
const LADDER_REACH := 0.40
# View the climbing back at an angle so the near rail doesn't hide the
# shoulders. The rung ends still clear the rear edge of the floor.
const LADDER_YAW := 2.00
const FIRST_RUNG := 0.26
const RUNG_HEIGHT := 0.29
const RUNG_COUNT := 12
const RAIL_TOP := 3.68
