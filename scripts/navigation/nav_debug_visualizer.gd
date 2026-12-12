class_name NavDebugVisualizer
extends Node3D

## 3D visual debugger for the waypoint graph, edge categories (WALK / STAIR / LADDER),
## and live survivor paths. Toggled cleanly via GameState.nav_debug_enabled (V / F3).

const COLOR_NODE := Color(0.95, 0.96, 0.98, 1.0)
const COLOR_WALK := Color(0.28, 0.86, 0.62, 1.0)
const COLOR_STAIR := Color(0.96, 0.72, 0.24, 1.0)
const COLOR_LADDER := Color(0.92, 0.34, 0.56, 1.0)
const COLOR_ACTIVE_PATH := Color(1.0, 0.54, 0.16, 1.0)
const COLOR_SELECTED_PATH := Color(1.0, 0.94, 0.62, 1.0)

var _nav_graph: NavGraph
var _graph_mesh_inst: MeshInstance3D
var _path_mesh_inst: MeshInstance3D
var _graph_mesh: ImmediateMesh
var _path_mesh: ImmediateMesh
var _line_mat: StandardMaterial3D


func setup(nav_graph: NavGraph) -> void:
	_nav_graph = nav_graph

	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.vertex_color_use_as_albedo = true
	_line_mat.no_depth_test = true
	_line_mat.render_priority = 20

	_graph_mesh = ImmediateMesh.new()
	_graph_mesh_inst = MeshInstance3D.new()
	_graph_mesh_inst.name = "GraphDebugMesh"
	_graph_mesh_inst.mesh = _graph_mesh
	_graph_mesh_inst.material_override = _line_mat
	_graph_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_graph_mesh_inst)

	_path_mesh = ImmediateMesh.new()
	_path_mesh_inst = MeshInstance3D.new()
	_path_mesh_inst.name = "ActivePathsDebugMesh"
	_path_mesh_inst.mesh = _path_mesh
	_path_mesh_inst.material_override = _line_mat
	_path_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_path_mesh_inst)

	_rebuild_static_graph()
	visible = GameState.nav_debug_enabled
	GameState.nav_debug_toggled.connect(_on_nav_debug_toggled)


func _exit_tree() -> void:
	if GameState.nav_debug_toggled.is_connected(_on_nav_debug_toggled):
		GameState.nav_debug_toggled.disconnect(_on_nav_debug_toggled)


func rebuild_for_graph(nav_graph: NavGraph) -> void:
	_nav_graph = nav_graph
	_rebuild_static_graph()


func _on_nav_debug_toggled(enabled: bool) -> void:
	visible = enabled


func _rebuild_static_graph() -> void:
	_graph_mesh.clear_surfaces()
	if _nav_graph == null:
		return

	var z_off := Vector3(0.0, 0.14, 0.25)
	_graph_mesh.surface_begin(Mesh.PRIMITIVE_LINES)

	# Draw color-coded edges (locked doorway edges shown in muted crimson)
	for edge in _nav_graph.unique_edges:
		var a: Vector3 = _nav_graph.nodes[edge.from_id].pos + z_off
		var b: Vector3 = _nav_graph.nodes[edge.to_id].pos + z_off
		var col: Color = COLOR_WALK
		if edge.door_id != &"" and _nav_graph.is_door_locked(edge.door_id):
			col = Color(0.92, 0.24, 0.22, 1.0)
		elif edge.edge_type == NavGraph.EdgeType.STAIR:
			col = COLOR_STAIR
		elif edge.edge_type == NavGraph.EdgeType.LADDER:
			col = COLOR_LADDER
		_emit_line(_graph_mesh, a, b, col)
		# Double-line thickness cue for stairs & ladders
		if edge.edge_type != NavGraph.EdgeType.WALK:
			_emit_line(_graph_mesh, a + Vector3(0.0, 0.04, 0.0), b + Vector3(0.0, 0.04, 0.0), col)

	# Draw diamond markers at each waypoint node
	for nid in _nav_graph.nodes.keys():
		var p: Vector3 = _nav_graph.nodes[nid].pos + z_off
		var r: float = 0.11
		_emit_line(_graph_mesh, p + Vector3(-r, 0, 0), p + Vector3(0, r, 0), COLOR_NODE)
		_emit_line(_graph_mesh, p + Vector3(0, r, 0), p + Vector3(r, 0, 0), COLOR_NODE)
		_emit_line(_graph_mesh, p + Vector3(r, 0, 0), p + Vector3(0, -r, 0), COLOR_NODE)
		_emit_line(_graph_mesh, p + Vector3(0, -r, 0), p + Vector3(-r, 0, 0), COLOR_NODE)

	_graph_mesh.surface_end()


func _process(_delta: float) -> void:
	if not visible:
		return
	_redraw_active_paths()


func _redraw_active_paths() -> void:
	_path_mesh.clear_surfaces()
	var survivors: Array[Node] = GameState.get_all_survivors()
	var has_any_segments: bool = false
	for s in survivors:
		if s.has_method("get_remaining_path_points"):
			var pts: PackedVector3Array = s.get_remaining_path_points()
			if pts.size() >= 2:
				has_any_segments = true
				break
	if not has_any_segments:
		return

	var z_off := Vector3(0.0, 0.24, 0.35)
	_path_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for s in survivors:
		if not s.has_method("get_remaining_path_points"):
			continue
		var pts: PackedVector3Array = s.get_remaining_path_points()
		if pts.size() < 2:
			continue
		var is_sel: bool = (s.survivor_id == GameState.selected_survivor_id)
		var col: Color = COLOR_SELECTED_PATH if is_sel else COLOR_ACTIVE_PATH
		for i in range(pts.size() - 1):
			var a: Vector3 = pts[i] + z_off
			var b: Vector3 = pts[i + 1] + z_off
			_emit_line(_path_mesh, a, b, col)
			_emit_line(_path_mesh, a + Vector3(0.0, 0.035, 0.0), b + Vector3(0.0, 0.035, 0.0), col)
		# Target cross marker at path end
		var goal: Vector3 = pts[pts.size() - 1] + z_off
		var cr: float = 0.16
		_emit_line(_path_mesh, goal + Vector3(-cr, -cr, 0), goal + Vector3(cr, cr, 0), col)
		_emit_line(_path_mesh, goal + Vector3(-cr, cr, 0), goal + Vector3(cr, -cr, 0), col)
	_path_mesh.surface_end()


static func _emit_line(im: ImmediateMesh, a: Vector3, b: Vector3, color: Color) -> void:
	im.surface_set_color(color)
	im.surface_add_vertex(a)
	im.surface_set_color(color)
	im.surface_add_vertex(b)
