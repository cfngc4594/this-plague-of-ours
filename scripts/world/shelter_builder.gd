@tool
class_name ShelterBuilder
extends Node3D

signal preview_built(layout: Dictionary)

## Shared architecture asset paths, also used by asset validation.
const GLB_STAIRCASE: String = "res://assets/models/architecture/staircase_wood.glb"
const GLB_LADDER: String = "res://assets/models/architecture/ladder_wood_metal.glb"
const GLB_WINDOW: String = "res://assets/models/architecture/window_frame.glb"
const GLB_DOOR_FRAME: String = "res://assets/models/architecture/door_frame.glb"
const GLB_HANGING_LAMP: String = "res://assets/models/architecture/hanging_lamp.glb"
const GLB_ATTIC_REPAIRS: String = "res://assets/models/architecture/attic_repairs.glb"
const GLB_FRAGMENT: String = "res://assets/models/architecture/plaster_fragments.glb"
const GLB_ATTIC_ROOF: String = "res://assets/models/architecture/shelter_attic_roof.glb"
const GLB_UTILITY_POLE: String = "res://assets/models/architecture/exterior_utility_pole.glb"
const GLB_DEAD_TREE: String = "res://assets/models/architecture/exterior_dead_tree.glb"
const GLB_PINE_TREE: String = "res://assets/models/architecture/exterior_pine_tree.glb"
const GLB_YARD_FENCE: String = "res://assets/models/architecture/exterior_yard_fence.glb"
const GLB_WALL: String = "res://assets/models/architecture/garden_wall.glb"
const GLB_LINE: String = "res://assets/models/architecture/clothesline.glb"
const GLB_PANTRY: String = "res://assets/models/architecture/pantry.glb"
const GLB_NOTICES: String = "res://assets/models/architecture/notices.glb"
const GLB_STREETLAMP: String = "res://assets/models/architecture/exterior_streetlamp.glb"

const GLB_PROP_RADIATOR: String = "res://assets/models/props/prop_radiator.glb"
const GLB_PROP_SOFA: String = "res://assets/models/props/prop_broken_sofa.glb"
const GLB_PROP_TABLE_CHAIR: String = "res://assets/models/props/prop_wood_table_chair.glb"
const GLB_PROP_CRATES: String = "res://assets/models/props/prop_empty_crates.glb"
const GLB_PROP_FRAME: String = "res://assets/models/props/prop_tilted_frame.glb"
const GLB_PORTRAIT: String = "res://assets/models/props/prop_frame_portrait.glb"
const GLB_TOWN: String = "res://assets/models/props/prop_frame_town.glb"
const GLB_PROP_CLUTTER: String = "res://assets/models/props/prop_floor_clutter.glb"

## Data-driven cutaway. The preview builds only graphics, never actors, game
## state or saves. A live area always supplies the actual location instead.
@export var preview_location := "shelter":
	set(value):
		preview_location = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_preview.call_deferred()
@export_tool_button("刷新建筑预览") var refresh_preview := _refresh_preview

var materials: ProceduralMaterials


func _validate_property(property: Dictionary) -> void:
	if property.name == "preview_location":
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = "shelter," + ",".join(ScavengeLocationDatabase.LOCATION_ORDER)


func _ready() -> void:
	if Engine.is_editor_hint():
		_refresh_preview.call_deferred()


func _refresh_preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	var layout: Dictionary = {}
	if preview_location != "shelter":
		layout = ScavengeLocationDatabase.get_location(StringName(preview_location))
		if layout.is_empty():
			return
	_build(layout)
	preview_built.emit(layout)


func build_shelter() -> void:
	_build({})


func build_night_location(loc: Dictionary) -> void:
	if not loc.is_empty():
		_build(loc)


func _build(location: Dictionary) -> void:
	materials = ProceduralMaterials.new()
	var night := not location.is_empty()
	if night:
		materials.apply_night_palette()
	($WinterDistrict.material_override as ShaderMaterial).set_shader_parameter("night", night)
	if not Engine.is_editor_hint():
		_sync_graphite(GameState.charcoal_enabled)
		if not GameState.charcoal_toggled.is_connected(_sync_graphite):
			GameState.charcoal_toggled.connect(_sync_graphite)
	for section in [$Rooms, $Structure, $Exterior]:
		section.begin(materials)
		section.build(location)


func _sync_graphite(on: bool) -> void:
	($WinterDistrict.material_override as ShaderMaterial).set_shader_parameter("graphite", on)


func _exit_tree() -> void:
	if not Engine.is_editor_hint() and GameState.charcoal_toggled.is_connected(_sync_graphite):
		GameState.charcoal_toggled.disconnect(_sync_graphite)
