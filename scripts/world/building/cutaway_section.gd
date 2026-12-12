@tool
class_name CutawaySection
extends Node3D

## Shared primitives for the cutaway. Only generated (unowned) children are
## disposable. Never remove anything placed in these branches by the artist.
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
