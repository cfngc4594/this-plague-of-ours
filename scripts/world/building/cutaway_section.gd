@tool
class_name CutawaySection
extends Node3D

## Shared primitives for the cutaway. Only generated (unowned) children are
## disposable. Never remove anything placed in these branches by the artist.
const IVORY := Color("eee2c5")
var materials: ProceduralMaterials


func begin(palette: ProceduralMaterials) -> void:
	materials = palette
	for child in get_children():
		if child.owner == null:
			remove_child(child)
			child.queue_free()


func _hang_cable(parent: Node3D, a: Vector3, b: Vector3, sag: float) -> void:
	var wire := ImmediateMesh.new()
	wire.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, materials.cut_black)
	for i in range(17):
		var t := i / 16.0
		var point := a.lerp(b, t) + Vector3.DOWN * (4.0 * sag * t * (1.0 - t))
		wire.surface_add_vertex(point + Vector3.DOWN * 0.014)
		wire.surface_add_vertex(point + Vector3.UP * 0.014)
	wire.surface_end()
	var strand := MeshInstance3D.new()
	strand.name = "SuspendedCable"
	strand.mesh = wire
	strand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(strand)


static func _add_box(
	parent: Node3D,
	node_name: String,
	size: Vector3,
	pos: Vector3,
	mat: Material,
	cast_shadows: bool = true
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _add_cylinder(
	parent: Node3D,
	node_name: String,
	radius: float,
	height: float,
	pos: Vector3,
	mat: Material,
	cast_shadows: bool = true,
	rot: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 10
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	if not cast_shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _paint(ink: Color) -> Material:
	var m := materials.make_room_wall_material(ink)
	ProceduralMaterials.set_material_emission(m, ink, 0.55)
	return m


func _plate(text: String, pos: Vector3, width: float, height: float, paint: Color) -> void:
	_add_box(self, "SignRim", Vector3(width, height, 0.04), pos, _paint(IVORY), false)
	# Fluorescent bulbs sit directly above some boards. Keep the lettering legible
	# even on a very bright wall, while leaving the rim and wall lit by the room.
	var enamel := StandardMaterial3D.new()
	enamel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	enamel.albedo_color = paint.darkened(0.14)
	_add_box(self, "Enamel", Vector3(width - 0.05, height - 0.05, 0.035), pos + Vector3.BACK * 0.03, enamel, false)
	_sign(text, pos + Vector3.BACK * 0.061, minf(height * 0.72, (width - 0.27) / text.length()), IVORY)


func _sign(text: String, pos: Vector3, height: float, ink: Color) -> void:
	var lettering := Label3D.new()
	lettering.text = text
	lettering.font = ChalkIcons.get_bundled_font()
	lettering.font_size = 64
	lettering.pixel_size = height / 64.0
	lettering.outline_size = 1
	lettering.outline_modulate = ink
	lettering.modulate = ink
	lettering.position = pos
	lettering.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lettering)
