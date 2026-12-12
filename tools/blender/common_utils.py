"""
Shared Blender 5.1 headless low-poly modeling, UV, material, and glTF 2.0 (.glb) export utilities
for `this-plague-of-ours` (Stage 6 art upgrade).

Coordinate convention (matches Godot 4.7 + glTF Y-up export):
  - Blender +X -> Godot +X (right)
  - Blender +Z -> Godot +Y (up, ground plane at Z = 0)
  - Blender -Y -> Godot +Z (front, facing camera)
  - Blender +Y -> Godot -Z (back, against rear wall)
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Matrix, Vector, Euler

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MODELS_ROOT = os.path.join(PROJECT_ROOT, "assets", "models")


def reset_scene():
    """Clear all objects, meshes, armatures, actions, and materials from the Blender scene."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30


def ensure_dir(path: str):
    os.makedirs(path, exist_ok=True)


def srgb_to_linear_channel(c: float) -> float:
    c = max(0.0, min(1.0, float(c)))
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def get_material(name: str, color, roughness: float = 0.86, metallic: float = 0.0, emission=None, alpha: float = 1.0):
    """Create or fetch a semantic Principled BSDF material.
    Accepts intuitive sRGB color tuples and converts them to Blender's linear Principled BSDF
    color space so glTF exports exact moody dark tones without 2.2x gamma washout!
    Material names carry semantic prefixes (Wood_, Metal_, Brick_, Fabric_, Char_, Ember_, etc.)
    so Godot's ModelLibrary maps them to the matching 3D world-space charcoal surface shader."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = None
    for n in nt.nodes:
        if n.type == "BSDF_PRINCIPLED":
            bsdf = n
            break
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    lin = (srgb_to_linear_channel(color[0]), srgb_to_linear_channel(color[1]), srgb_to_linear_channel(color[2]))
    bsdf.inputs["Base Color"].default_value = (lin[0], lin[1], lin[2], alpha)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 0.99 and "Alpha" in bsdf.inputs:
        bsdf.inputs["Alpha"].default_value = alpha
    if emission is not None and "Emission Color" in bsdf.inputs:
        elin = (srgb_to_linear_channel(emission[0]), srgb_to_linear_channel(emission[1]), srgb_to_linear_channel(emission[2]))
        bsdf.inputs["Emission Color"].default_value = (elin[0], elin[1], elin[2], 1.0)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = 1.0
    return mat


def palette():
    """Muted, gritty, dark-charcoal This War of Mine material palette (sRGB values, auto-converted to linear)."""
    return {
        "wood_dark": get_material("Wood_Dark", (0.16, 0.135, 0.115), roughness=0.92),
        "wood_warm": get_material("Wood_Warm", (0.27, 0.22, 0.17), roughness=0.88),
        "wood_plank": get_material("Wood_Plank", (0.29, 0.25, 0.20), roughness=0.90),
        "wood_worn": get_material("Wood_Worn", (0.22, 0.20, 0.18), roughness=0.93),
        "metal_dark": get_material("Metal_Dark", (0.13, 0.135, 0.145), roughness=0.72, metallic=0.50),
        "metal_iron": get_material("Metal_Iron", (0.23, 0.235, 0.25), roughness=0.66, metallic=0.55),
        "metal_steel": get_material("Metal_Steel", (0.48, 0.50, 0.53), roughness=0.45, metallic=0.68),
        "metal_rust": get_material("Metal_Rust", (0.30, 0.20, 0.15), roughness=0.85, metallic=0.35),
        "metal_brass": get_material("Metal_Brass", (0.58, 0.40, 0.19), roughness=0.52, metallic=0.60),
        "brick_rubble": get_material("Brick_Rubble", (0.25, 0.21, 0.19), roughness=0.97),
        "concrete_grey": get_material("Concrete_Grey", (0.24, 0.235, 0.225), roughness=0.96),
        "plaster_worn": get_material("Plaster_Worn", (0.33, 0.31, 0.29), roughness=0.95),
        "fabric_mattress": get_material("Fabric_Mattress", (0.46, 0.44, 0.40), roughness=0.95),
        "fabric_blanket": get_material("Fabric_Blanket", (0.24, 0.28, 0.31), roughness=0.94),
        "fabric_sofa": get_material("Fabric_Sofa", (0.25, 0.21, 0.19), roughness=0.95),
        "fabric_sack": get_material("Fabric_Sack", (0.36, 0.33, 0.28), roughness=0.95),
        "fabric_tarp": get_material("Fabric_Tarp", (0.16, 0.18, 0.17), roughness=0.93),
        "med_white": get_material("Metal_MedWhite", (0.52, 0.54, 0.53), roughness=0.78, metallic=0.15),
        "med_cross": get_material("Paint_MedRed", (0.56, 0.18, 0.15), roughness=0.84),
        "paper_clutter": get_material("Paper_Clutter", (0.34, 0.32, 0.29), roughness=0.96),
        "snow_dust": get_material("Snow_Dust", (0.68, 0.72, 0.76), roughness=0.94),
        "ember_glow": get_material("Ember_Glow", (0.28, 0.14, 0.08), roughness=0.9, emission=(0.28, 0.14, 0.08)),
        "dial_glow": get_material("Dial_Glow", (0.88, 0.64, 0.25), roughness=0.5, emission=(0.88, 0.64, 0.25)),
        "bulb_glow": get_material("Bulb_Glow", (1.0, 0.92, 0.76), roughness=0.2, emission=(1.0, 0.92, 0.76)),
        "window_glass": get_material("Window_Glass", (0.72, 0.78, 0.84), roughness=0.25, alpha=0.52),
        "shadow_black": get_material("Shadow_Black", (0.012, 0.014, 0.018), roughness=1.0),
        "ruin_dark": get_material("Ruin_Dark", (0.22, 0.25, 0.29), roughness=0.96),
        "bark_dark": get_material("Wood_Bark", (0.14, 0.14, 0.15), roughness=0.96),
        "pine_foliage": get_material("Pine_Foliage", (0.20, 0.23, 0.26), roughness=0.96),
        "sign_accent": get_material("Sign_Accent", (0.86, 0.56, 0.22), roughness=0.80, emission=(0.65, 0.38, 0.12)),
    }


def apply_box_uvs(bm: bmesh.types.BMesh, scale: float = 1.0):
    """Fast deterministic box-projected UVs for every face loop (guaranteed non-degenerate UVs)."""
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x, co.y
            elif ax >= ay and ax >= az:
                u, v = co.y, co.z
            else:
                u, v = co.x, co.z
            loop[uv_layer].uv = (u * scale, v * scale)


class MeshBuilder:
    """Ergonomic multi-material low-poly bmesh builder producing clean outward-normal UV'd meshes."""

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.materials = []
        self._mat_index = {}

    def mat_idx(self, mat) -> int:
        if mat.name not in self._mat_index:
            self._mat_index[mat.name] = len(self.materials)
            self.materials.append(mat)
        return self._mat_index[mat.name]

    def _assign_mat(self, faces, mat):
        idx = self.mat_idx(mat)
        for f in faces:
            f.material_index = idx

    def _xform(self, pos=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)) -> Matrix:
        m = Matrix.Translation(Vector(pos))
        m @= Euler(rot, "XYZ").to_matrix().to_4x4()
        m @= Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        return m

    def add_box(self, size, pos=(0, 0, 0), rot=(0, 0, 0), mat=None, bevel: float = 0.0):
        ret = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = ret["verts"]
        # Scale before bevel so bevel width is uniform in meters
        bmesh.ops.scale(self.bm, vec=Vector(size), verts=verts)
        if bevel > 0.0005:
            edges = list({e for v in verts for e in v.link_edges})
            res = bmesh.ops.bevel(
                self.bm,
                geom=edges,
                offset=bevel,
                offset_type="OFFSET",
                segments=1,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
            verts = [v for v in (set(verts) | set(res.get("verts", []))) if v.is_valid]
        m = Matrix.Translation(Vector(pos)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        faces = list({f for v in verts for f in v.link_faces})
        if mat is not None:
            self._assign_mat(faces, mat)
        return verts

    def add_tapered_box(self, size_bot, size_top, height, pos=(0, 0, 0), rot=(0, 0, 0), mat=None):
        """Creates a frustum box centered at `pos` with bottom size `(bx, by)`, top `(tx, ty)`, and `height`."""
        bx, by = size_bot[0] * 0.5, size_bot[1] * 0.5
        tx, ty = size_top[0] * 0.5, size_top[1] * 0.5
        hz = height * 0.5
        coords = [
            (-bx, -by, -hz), (bx, -by, -hz), (bx, by, -hz), (-bx, by, -hz),
            (-tx, -ty, hz), (tx, -ty, hz), (tx, ty, hz), (-tx, ty, hz),
        ]
        vs = [self.bm.verts.new(c) for c in coords]
        face_defs = [
            (0, 3, 2, 1),
            (4, 5, 6, 7),
            (0, 1, 5, 4),
            (1, 2, 6, 5),
            (2, 3, 7, 6),
            (3, 0, 4, 7),
        ]
        faces = [self.bm.faces.new([vs[i] for i in fd]) for fd in face_defs]
        m = Matrix.Translation(Vector(pos)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(self.bm, matrix=m, verts=vs)
        if mat is not None:
            self._assign_mat(faces, mat)
        return vs

    def add_cylinder(self, radius_bot, radius_top, height, segments=10, pos=(0, 0, 0), rot=(0, 0, 0), mat=None, cap_ends=True):
        ret = bmesh.ops.create_cone(
            self.bm,
            cap_ends=cap_ends,
            cap_tris=False,
            segments=segments,
            radius1=radius_bot,
            radius2=radius_top,
            depth=height,
        )
        verts = ret["verts"]
        m = Matrix.Translation(Vector(pos)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        faces = list({f for v in verts for f in v.link_faces})
        if mat is not None:
            self._assign_mat(faces, mat)
        return verts

    def add_ico(self, radius, subdivisions=1, pos=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), mat=None, jitter=0.0, rng=None):
        ret = bmesh.ops.create_icosphere(self.bm, subdivisions=subdivisions, radius=radius)
        verts = ret["verts"]
        if jitter > 0.0:
            r = rng or random.Random(42)
            for v in verts:
                v.co.x *= 1.0 + r.uniform(-jitter, jitter)
                v.co.y *= 1.0 + r.uniform(-jitter, jitter)
                v.co.z *= 1.0 + r.uniform(-jitter, jitter)
        m = self._xform(pos=pos, rot=rot, scale=scale)
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        faces = list({f for v in verts for f in v.link_faces})
        if mat is not None:
            self._assign_mat(faces, mat)
        return verts

    def add_grid_sheet(self, size_x, size_y, nx, ny, pos=(0, 0, 0), rot=(0, 0, 0), mat=None, z_fn=None, thickness=0.04):
        """Creates a softly sculpted folded sheet (blanket, pillow, tarp) with thickness."""
        verts_top = []
        verts_bot = []
        for iy in range(ny + 1):
            row_t = []
            row_b = []
            fy = (iy / ny - 0.5) * size_y
            for ix in range(nx + 1):
                fx = (ix / nx - 0.5) * size_x
                dz = z_fn(fx, fy, ix / nx, iy / ny) if z_fn else 0.0
                row_t.append(self.bm.verts.new((fx, fy, dz + thickness * 0.5)))
                row_b.append(self.bm.verts.new((fx, fy, dz - thickness * 0.5)))
            verts_top.append(row_t)
            verts_bot.append(row_b)

        faces = []
        for iy in range(ny):
            for ix in range(nx):
                faces.append(self.bm.faces.new((verts_top[iy][ix], verts_top[iy][ix + 1], verts_top[iy + 1][ix + 1], verts_top[iy + 1][ix])))
                faces.append(self.bm.faces.new((verts_bot[iy][ix], verts_bot[iy + 1][ix], verts_bot[iy + 1][ix + 1], verts_bot[iy][ix + 1])))
        # Stitch perimeter edges
        for ix in range(nx):
            faces.append(self.bm.faces.new((verts_top[0][ix + 1], verts_top[0][ix], verts_bot[0][ix], verts_bot[0][ix + 1])))
            faces.append(self.bm.faces.new((verts_top[ny][ix], verts_top[ny][ix + 1], verts_bot[ny][ix + 1], verts_bot[ny][ix])))
        for iy in range(ny):
            faces.append(self.bm.faces.new((verts_top[iy][0], verts_top[iy + 1][0], verts_bot[iy + 1][0], verts_bot[iy][0])))
            faces.append(self.bm.faces.new((verts_top[iy + 1][nx], verts_top[iy][nx], verts_bot[iy][nx], verts_bot[iy + 1][nx])))

        all_v = [v for row in verts_top for v in row] + [v for row in verts_bot for v in row]
        m = Matrix.Translation(Vector(pos)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(self.bm, matrix=m, verts=all_v)
        if mat is not None:
            self._assign_mat(faces, mat)
        return all_v

    def add_tube_path(self, points, radius, segments=8, mat=None, cap_ends=True):
        """Extrudes a clean low-poly segmented tube along a list of 3D Vector/tuple points."""
        pts = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(pts):
            if i == 0:
                tangent = (pts[1] - pts[0]).normalized()
            elif i == len(pts) - 1:
                tangent = (pts[-1] - pts[-2]).normalized()
            else:
                tangent = ((pts[i + 1] - pts[i]).normalized() + (pts[i] - pts[i - 1]).normalized()).normalized()
            if tangent.length < 1e-5:
                tangent = Vector((0, 0, 1))
            ref = Vector((1, 0, 0)) if abs(tangent.x) < 0.85 else Vector((0, 1, 0))
            side = tangent.cross(ref).normalized()
            up = side.cross(tangent).normalized()
            r = radius[i] if isinstance(radius, (list, tuple)) else radius
            ring = []
            for s in range(segments):
                ang = (2.0 * math.pi * s) / segments
                offset = (side * math.cos(ang) + up * math.sin(ang)) * r
                ring.append(self.bm.verts.new(p + offset))
            rings.append(ring)

        faces = []
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(segments):
                sn = (s + 1) % segments
                faces.append(self.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s])))
        if cap_ends and len(rings) >= 2:
            faces.append(self.bm.faces.new(list(reversed(rings[0]))))
            faces.append(self.bm.faces.new(rings[-1]))
        if mat is not None:
            self._assign_mat(faces, mat)
        return [v for ring in rings for v in ring]

    def finalize_object(self, uv_scale: float = 1.0, smooth: bool = False, location=(0, 0, 0), parent=None):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        apply_box_uvs(self.bm, scale=uv_scale)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for m in self.materials:
            mesh.materials.append(m)
        if smooth:
            mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        else:
            mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))
        mesh.update()

        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = Vector(location)
        bpy.context.scene.collection.objects.link(obj)
        if parent is not None:
            obj.parent = parent
        return obj


def count_scene_triangles() -> int:
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            mesh = obj.data
            mesh.calc_loop_triangles()
            total += len(mesh.loop_triangles)
    return total


def export_glb(rel_path: str, max_tris: int = 800, with_animations: bool = False):
    """Apply transforms cleanly on mesh objects, verify triangle budget, and export binary .glb."""
    full_path = os.path.join(MODELS_ROOT, rel_path)
    ensure_dir(os.path.dirname(full_path))

    # Apply scale on unparented mesh objects (skip armatures/skinned or intentionally pivoted children)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH" and obj.parent is None and not with_animations:
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
            obj.select_set(False)

    tris = count_scene_triangles()
    status = "OK" if tris <= max_tris else f"OVER_BUDGET({tris}>{max_tris})"

    export_kwargs = dict(
        filepath=full_path,
        export_format="GLB",
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_apply=False if with_animations else True,
        export_animations=with_animations,
        export_skins=with_animations,
    )
    if with_animations:
        export_kwargs["export_animation_mode"] = "NLA_TRACKS"
        export_kwargs["export_nla_strips"] = True
        # Character strips start on frame 1. Preserve the keyed interval
        # without a one-frame pause before the first footfall in Godot.
        export_kwargs["export_anim_slide_to_zero"] = True
        export_kwargs["export_bake_animation"] = True
        export_kwargs["export_optimize_animation_size"] = True

    bpy.ops.export_scene.gltf(**export_kwargs)
    size_kb = os.path.getsize(full_path) / 1024.0
    print(f"[GLB] {rel_path:45s} | tris={tris:4d}/{max_tris:<4d} [{status}] | {size_kb:6.1f} KB")
    if tris > max_tris:
        raise RuntimeError(f"Asset {rel_path} exceeded triangle budget: {tris} > {max_tris}")
    return tris
