"""
Headless Blender 5.1 generator for realistic-proportion (1.75m tall, feet at Y=0)
rigged low-poly humanoid character `.glb` models with 9 NLA skeletal animations:
  Idle, Walk, Run, Climb, Work, Hide, Sleep, Attack, Downed

Outputs under `assets/models/characters/` (each strictly < 2,500 tris):
  - survivor_pavle.glb
  - survivor_katia.glb
  - survivor_bruno.glb
  - npc_squatter.glb
  - npc_raider.glb
  - visitor_trader.glb

Coordinate & Bone conventions (100% Mixamo-hot-swap compatible in Godot 4.7):
  - Character faces Godot +Z (Blender -Y), feet soles at Y = 0, crown at Y = 1.75m
  - Standard humanoid bone names: Hips, Spine, Spine1, Neck, Head,
    LeftUpperArm, LeftLowerArm, LeftHand, RightUpperArm, RightLowerArm, RightHand,
    LeftUpperLeg, LeftLowerLeg, LeftFoot, RightUpperLeg, RightLowerLeg, RightFoot

Run:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/generate_characters.py
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_utils import apply_box_uvs, export_glb, get_material, reset_scene


# =============================================================================
# 1. STANDARD HUMANOID ARMATURE (1.75m realistic proportions)
# =============================================================================

BONE_DEFS = [
    # (name, head, tail, parent)
    ("Hips",          (0.000,  0.000, 0.900), (0.000,  0.000, 1.030), None),
    ("Spine",         (0.000,  0.000, 1.030), (0.000,  0.000, 1.240), "Hips"),
    ("Spine1",        (0.000,  0.000, 1.240), (0.000,  0.000, 1.445), "Spine"),
    ("Neck",          (0.000,  0.000, 1.445), (0.000,  0.000, 1.525), "Spine1"),
    ("Head",          (0.000,  0.000, 1.525), (0.000,  0.000, 1.750), "Neck"),

    # Left side = +X (anatomical left when facing Blender -Y / Godot +Z)
    ("LeftUpperArm",  (0.185,  0.000, 1.405), (0.215,  0.000, 1.125), "Spine1"),
    ("LeftLowerArm",  (0.215,  0.000, 1.125), (0.225,  0.000, 0.875), "LeftUpperArm"),
    ("LeftHand",      (0.225,  0.000, 0.875), (0.225,  0.000, 0.775), "LeftLowerArm"),

    # Right side = -X (anatomical right -> faces foreground camera when walking +X!)
    ("RightUpperArm", (-0.185, 0.000, 1.405), (-0.215, 0.000, 1.125), "Spine1"),
    ("RightLowerArm", (-0.215, 0.000, 1.125), (-0.225, 0.000, 0.875), "RightUpperArm"),
    ("RightHand",     (-0.225, 0.000, 0.875), (-0.225, 0.000, 0.775), "RightLowerArm"),

    ("LeftUpperLeg",  (0.095,  0.000, 0.900), (0.095,  0.000, 0.485), "Hips"),
    ("LeftLowerLeg",  (0.095,  0.000, 0.485), (0.095,  0.000, 0.085), "LeftUpperLeg"),
    ("LeftFoot",      (0.095,  0.000, 0.085), (0.095, -0.145, 0.025), "LeftLowerLeg"),

    ("RightUpperLeg", (-0.095, 0.000, 0.900), (-0.095, 0.000, 0.485), "Hips"),
    ("RightLowerLeg", (-0.095, 0.000, 0.485), (-0.095, 0.000, 0.085), "RightUpperLeg"),
    ("RightFoot",     (-0.095, 0.000, 0.085), (-0.095, -0.145, 0.025), "RightLowerLeg"),
]


def create_armature(name: str = "Armature"):
    arm_data = bpy.data.armatures.new(name)
    arm_obj = bpy.data.objects.new(name, arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    created = {}
    for bname, head, tail, parent_name in BONE_DEFS:
        eb = arm_data.edit_bones.new(bname)
        eb.head = Vector(head)
        eb.tail = Vector(tail)
        if parent_name:
            eb.parent = created[parent_name]
        # Align local +Z toward character forward (-Y) so local +X rotation is consistent pitch!
        # For Feet (pointing along -Y), align +Z toward world +Z instead.
        if "Foot" in bname:
            eb.align_roll(Vector((0.0, 0.0, 1.0)))
        else:
            eb.align_roll(Vector((0.0, -1.0, 0.0)))
        created[bname] = eb

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


# =============================================================================
# 2. SCULPTED LOW-POLY SKINNED CHARACTER MESH BUILDER
# =============================================================================

class SkinnedCharBuilder:
    """Builds a clean low-poly realistic-proportion character mesh with deterministic bone weights."""

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.materials = []
        self._mat_index = {}
        # Map BMVert -> dict[bone_name, weight]
        self.weights = {}

    def mat_idx(self, mat) -> int:
        if mat.name not in self._mat_index:
            self._mat_index[mat.name] = len(self.materials)
            self.materials.append(mat)
        return self._mat_index[mat.name]

    def _tag(self, verts, faces, mat, bone_weights):
        idx = self.mat_idx(mat)
        for f in faces:
            f.material_index = idx
        for v in verts:
            self.weights[v] = dict(bone_weights)

    def add_tapered_limb(self, p0, p1, rx0, ry0, rx1, ry1, segments, mat, w0, w1, cap0=True, cap1=True, mid_bulge=1.0):
        """Creates a smooth 3-ring contoured anatomical segment between p0 and p1 with interpolated bone weights."""
        v0 = Vector(p0)
        v1 = Vector(p1)
        axis = (v1 - v0)
        length = axis.length
        if length < 1e-5:
            return
        d = axis.normalized()
        ref = Vector((0.0, -1.0, 0.0)) if abs(d.y) < 0.85 else Vector((0.0, 0.0, 1.0))
        right = ref.cross(d).normalized()
        fwd = d.cross(right).normalized()

        rings = []
        ring_t = (0.0, 0.5, 1.0)
        for t in ring_t:
            center = v0.lerp(v1, t)
            bulge = mid_bulge if abs(t - 0.5) < 0.1 else 1.0
            rx = (rx0 * (1.0 - t) + rx1 * t) * bulge
            ry = (ry0 * (1.0 - t) + ry1 * t) * bulge
            ring = []
            for s in range(segments):
                ang = (2.0 * math.pi * s) / segments
                pt = center + right * (math.cos(ang) * rx) + fwd * (math.sin(ang) * ry)
                v = self.bm.verts.new(pt)
                ring.append(v)
                # Blend weights cleanly from w0 -> w1
                bw = {}
                for k, val in w0.items():
                    bw[k] = bw.get(k, 0.0) + val * (1.0 - t)
                for k, val in w1.items():
                    bw[k] = bw.get(k, 0.0) + val * t
                self.weights[v] = bw
            rings.append(ring)

        faces = []
        for r_i in range(len(rings) - 1):
            r_a, r_b = rings[r_i], rings[r_i + 1]
            for s in range(segments):
                sn = (s + 1) % segments
                faces.append(self.bm.faces.new((r_a[s], r_a[sn], r_b[sn], r_b[s])))
        if cap0:
            faces.append(self.bm.faces.new(list(reversed(rings[0]))))
        if cap1:
            faces.append(self.bm.faces.new(rings[-1]))

        idx = self.mat_idx(mat)
        for f in faces:
            f.material_index = idx

    def add_box(self, size, pos, rot=(0, 0, 0), mat=None, bone_weights=None):
        ret = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = ret["verts"]
        bmesh.ops.scale(self.bm, vec=Vector(size), verts=verts)
        m = Matrix.Translation(Vector(pos)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        faces = list({f for v in verts for f in v.link_faces})
        self._tag(verts, faces, mat, bone_weights or {"Hips": 1.0})
        return verts

    def add_sculpted_head(self, center, rx, ry, rz, mat, bone_weights):
        ret = bmesh.ops.create_icosphere(self.bm, subdivisions=2, radius=1.0)
        verts = ret["verts"]
        for v in verts:
            x, y, z = v.co.x, v.co.y, v.co.z
            # Taper lower jaw slightly for realistic human head silhouette
            jaw_taper = 0.78 if z < -0.2 else 1.0
            v.co.x = x * rx * jaw_taper
            v.co.y = y * ry * (0.92 if z < -0.3 else 1.0)
            v.co.z = z * rz
            # Subtle brow & chin contour on forward face (-Y)
            if y < -0.35 and -0.2 < z < 0.25 and abs(x) < 0.25:
                v.co.y -= 0.015  # subtle nose bridge
            v.co += Vector(center)
        faces = list({f for v in verts for f in v.link_faces})
        self._tag(verts, faces, mat, bone_weights)
        return verts

    def finalize_skinned_mesh(self, arm_obj):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        apply_box_uvs(self.bm, scale=2.2)

        # Preserve vertex weight lookup by vertex index before converting to Mesh
        self.bm.verts.ensure_lookup_table()
        vert_weights_by_idx = []
        for v in self.bm.verts:
            vert_weights_by_idx.append(self.weights.get(v, {"Hips": 1.0}))

        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for m in self.materials:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        mesh.update()

        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = arm_obj

        # Create vertex groups for every bone and assign normalized deterministic weights
        vgroups = {}
        for bname, _, _, _ in BONE_DEFS:
            vgroups[bname] = obj.vertex_groups.new(name=bname)
        for vi, bw in enumerate(vert_weights_by_idx):
            total = sum(bw.values())
            if total <= 1e-6:
                vgroups["Hips"].add([vi], 1.0, "REPLACE")
                continue
            for bname, w in bw.items():
                if w > 0.001 and bname in vgroups:
                    vgroups[bname].add([vi], w / total, "REPLACE")

        mod = obj.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj
        return obj


def build_character_mesh(arm_obj, spec: dict):
    cb = SkinnedCharBuilder(spec["mesh_name"])

    coat_col = spec["coat_color"]
    accent_col = spec["accent_color"]
    pants_col = (coat_col[0] * 0.58, coat_col[1] * 0.58, coat_col[2] * 0.62)

    m_coat = get_material("Char_Coat", coat_col, roughness=0.92)
    m_accent = get_material("Char_Accent", accent_col, roughness=0.88)
    m_pants = get_material("Char_Pants", pants_col, roughness=0.94)
    m_boots = get_material("Char_Boots", (0.10, 0.095, 0.095), roughness=0.88)
    m_skin = get_material("Char_Skin", (0.58, 0.49, 0.43), roughness=0.84)
    m_hair = get_material("Char_Hair", spec.get("hair_color", (0.11, 0.095, 0.085)), roughness=0.95)
    m_gear = get_material("Char_Gear", spec.get("gear_color", (0.18, 0.16, 0.14)), roughness=0.90)
    m_hat = get_material("Char_Hat", spec.get("hat_color", (0.15, 0.15, 0.16)), roughness=0.90)

    bw_scale = spec.get("body_width", 1.0)
    coat_len = spec.get("coat_hem_z", 0.66)

    # ---- Torso & Layered Coat Silhouette ----
    # Pelvis / waist
    cb.add_tapered_limb(
        (0, 0, 0.86), (0, 0, 1.06),
        0.145 * bw_scale, 0.105, 0.155 * bw_scale, 0.112,
        segments=8, mat=m_coat,
        w0={"Hips": 0.9, "Spine": 0.1}, w1={"Hips": 0.3, "Spine": 0.7},
    )
    # Mid torso / chest
    cb.add_tapered_limb(
        (0, 0, 1.05), (0, 0, 1.28),
        0.155 * bw_scale, 0.112, 0.185 * bw_scale, 0.125,
        segments=8, mat=m_coat,
        w0={"Spine": 0.85, "Spine1": 0.15}, w1={"Spine": 0.25, "Spine1": 0.75},
    )
    # Upper chest / shoulders
    cb.add_tapered_limb(
        (0, 0, 1.27), (0, 0, 1.445),
        0.185 * bw_scale, 0.125, 0.165 * bw_scale, 0.105,
        segments=8, mat=m_coat,
        w0={"Spine1": 1.0}, w1={"Spine1": 0.9, "Neck": 0.1},
    )

    # Flared coat hem skirt (splits softly across hips + upper thighs so legs stride smoothly!)
    cb.add_tapered_limb(
        (0, 0.005, coat_len), (0, 0, 0.89),
        0.185 * bw_scale, 0.135, 0.150 * bw_scale, 0.108,
        segments=8, mat=m_coat,
        w0={"Hips": 0.55, "LeftUpperLeg": 0.225, "RightUpperLeg": 0.225},
        w1={"Hips": 0.95, "Spine": 0.05},
        cap0=False, cap1=False,
    )

    # Distinctive scarf / tactical collar / belt accent
    cb.add_tapered_limb(
        (0, -0.01, 1.38), (0, -0.015, 1.485),
        0.125 * bw_scale, 0.115, 0.105 * bw_scale, 0.100,
        segments=8, mat=m_accent,
        w0={"Spine1": 0.8, "Neck": 0.2}, w1={"Spine1": 0.4, "Neck": 0.6},
    )
    # Draped scarf tail in front (-Y)
    if spec.get("has_scarf_tail", True):
        cb.add_box((0.085, 0.035, 0.24), pos=(0.04, -0.125, 1.29), rot=(0.06, 0.0, 0.08), mat=m_accent, bone_weights={"Spine1": 0.85, "Spine": 0.15})

    # Optional tactical chest rig / sash for hostile raider
    if spec.get("is_raider", False):
        cb.add_box((0.35 * bw_scale, 0.26, 0.22), pos=(0.0, -0.005, 1.26), mat=m_gear, bone_weights={"Spine1": 0.7, "Spine": 0.3})
        cb.add_box((0.37 * bw_scale, 0.27, 0.075), pos=(0.0, -0.005, 1.33), mat=m_accent, bone_weights={"Spine1": 1.0})

    # Backpack / Rucksack on rear (+Y in Blender -> -Z in Godot so silhouette facing is 100% unmistakable!)
    pack_size = spec.get("pack_size", (0.26, 0.15, 0.38))
    pack_pos = (0.0, 0.125 + pack_size[1] * 0.42, 1.20)
    cb.add_box(pack_size, pos=pack_pos, mat=m_gear, bone_weights={"Spine1": 0.65, "Spine": 0.35})
    # Top rolled blanket/flap on pack
    cb.add_tapered_limb(
        (-pack_size[0] * 0.48, pack_pos[1], pack_pos[2] + pack_size[2] * 0.52),
        (pack_size[0] * 0.48, pack_pos[1], pack_pos[2] + pack_size[2] * 0.52),
        0.045, 0.045, 0.045, 0.045, segments=6, mat=m_accent,
        w0={"Spine1": 1.0}, w1={"Spine1": 1.0},
    )

    # ---- Neck & Sculpted Realistic Head ----
    cb.add_tapered_limb(
        (0, 0, 1.445), (0, 0, 1.535),
        0.056, 0.056, 0.050, 0.052, segments=6, mat=m_skin,
        w0={"Neck": 0.7, "Spine1": 0.3}, w1={"Neck": 0.5, "Head": 0.5},
    )
    # Head centered at Z=1.635, rz=0.115 -> top of head = 1.750m exact!
    cb.add_sculpted_head((0.0, -0.005, 1.635), 0.092, 0.105, 0.115, m_skin, {"Head": 1.0})

    # Headgear / Hair / Beard distinguishing each survivor & NPC silhouette
    head_style = spec.get("head_style", "short_hair")
    if head_style == "short_hair":
        cb.add_sculpted_head((0.0, 0.012, 1.662), 0.100, 0.112, 0.096, m_hair, {"Head": 1.0})
    elif head_style == "long_hair":
        # Katia: crown + flowing rear/side hair mass framing neck
        cb.add_sculpted_head((0.0, 0.014, 1.660), 0.104, 0.116, 0.098, m_hair, {"Head": 1.0})
        cb.add_box((0.20, 0.10, 0.24), pos=(0.0, 0.068, 1.54), mat=m_hair, bone_weights={"Head": 0.75, "Neck": 0.25})
    elif head_style == "beard_glasses":
        # Bruno: fuller crown hair + sculpted beard chin + glasses rim bar
        cb.add_sculpted_head((0.0, 0.008, 1.668), 0.100, 0.110, 0.090, m_hair, {"Head": 1.0})
        cb.add_box((0.145, 0.095, 0.105), pos=(0.0, -0.048, 1.565), mat=m_hair, bone_weights={"Head": 1.0})
        cb.add_box((0.155, 0.025, 0.032), pos=(0.0, -0.108, 1.648), mat=m_hat, bone_weights={"Head": 1.0})
    elif head_style == "beanie":
        # Squatter: snug knit winter beanie
        cb.add_sculpted_head((0.0, 0.005, 1.685), 0.102, 0.112, 0.086, m_hat, {"Head": 1.0})
        cb.add_tapered_limb((0, 0.002, 1.655), (0, 0.002, 1.695), 0.104, 0.114, 0.102, 0.112, 8, m_accent, {"Head": 1.0}, {"Head": 1.0})
    elif head_style == "tactical_cap":
        # Hostile Raider: tactical peaked cap + red face bandana mask
        cb.add_sculpted_head((0.0, 0.004, 1.682), 0.104, 0.114, 0.080, m_hat, {"Head": 1.0})
        cb.add_box((0.15, 0.10, 0.022), pos=(0.0, -0.125, 1.675), rot=(0.12, 0.0, 0.0), mat=m_hat, bone_weights={"Head": 1.0})
        cb.add_box((0.165, 0.12, 0.075), pos=(0.0, -0.042, 1.585), mat=m_accent, bone_weights={"Head": 1.0})
    elif head_style == "trader_cap":
        # Franko: flat cloth cap with brim
        cb.add_sculpted_head((0.0, 0.006, 1.686), 0.108, 0.118, 0.068, m_hat, {"Head": 1.0})
        cb.add_box((0.16, 0.09, 0.024), pos=(0.0, -0.118, 1.672), rot=(0.14, 0.0, 0.0), mat=m_hat, bone_weights={"Head": 1.0})

    # ---- Arms (Left = +X, Right = -X) ----
    for side, sgn in (("Left", 1.0), ("Right", -1.0)):
        ua = f"{side}UpperArm"
        la = f"{side}LowerArm"
        hd = f"{side}Hand"
        sx = sgn * 0.185 * bw_scale
        ex = sgn * 0.215 * bw_scale
        wx = sgn * 0.225 * bw_scale

        # Shoulder cap + Upper Arm sleeve
        cb.add_tapered_limb(
            (sx, 0, 1.405), (ex, 0, 1.125),
            0.064 * bw_scale, 0.064 * bw_scale, 0.052, 0.052,
            segments=7, mat=m_coat,
            w0={"Spine1": 0.25, ua: 0.75}, w1={ua: 0.9, la: 0.1},
        )
        # Forearm sleeve
        cb.add_tapered_limb(
            (ex, 0, 1.125), (wx, 0, 0.875),
            0.050, 0.050, 0.042, 0.042,
            segments=7, mat=m_coat,
            w0={ua: 0.15, la: 0.85}, w1={la: 0.95, hd: 0.05},
        )
        # Hand
        cb.add_tapered_limb(
            (wx, 0, 0.875), (wx, -0.01, 0.775),
            0.036, 0.042, 0.028, 0.036,
            segments=6, mat=m_skin,
            w0={la: 0.15, hd: 0.85}, w1={hd: 1.0},
        )

    # ---- Legs & Sculpted Boots (Left = +X, Right = -X; soles strictly on Z = 0.0!) ----
    for side, sgn in (("Left", 1.0), ("Right", -1.0)):
        ul = f"{side}UpperLeg"
        ll = f"{side}LowerLeg"
        ft = f"{side}Foot"
        lx = sgn * 0.095

        # Thigh
        cb.add_tapered_limb(
            (lx, 0, 0.900), (lx, 0, 0.485),
            0.080 * bw_scale, 0.082, 0.062, 0.064,
            segments=7, mat=m_pants,
            w0={"Hips": 0.2, ul: 0.8}, w1={ul: 0.85, ll: 0.15},
        )
        # Shin (pants down to boot cuff at Z = 0.20)
        cb.add_tapered_limb(
            (lx, 0, 0.485), (lx, 0.005, 0.195),
            0.060, 0.062, 0.050, 0.052,
            segments=7, mat=m_pants,
            w0={ul: 0.15, ll: 0.85}, w1={ll: 1.0},
        )
        # Boot shaft (Z = 0.205 -> 0.075)
        cb.add_tapered_limb(
            (lx, 0.002, 0.205), (lx, -0.005, 0.070),
            0.056, 0.058, 0.052, 0.058,
            segments=7, mat=m_boots,
            w0={ll: 0.95, ft: 0.05}, w1={ll: 0.25, ft: 0.75},
        )
        # Boot foot & toe box sitting strictly flush on Z = 0.0!
        cb.add_box((0.098, 0.215, 0.078), pos=(lx, -0.055, 0.039), mat=m_boots, bone_weights={ft: 1.0})

    return cb.finalize_skinned_mesh(arm_obj)


# =============================================================================
# 3. 9 CLEAN SKELETAL NLA ANIMATIONS (Idle/Walk/Run/Climb/Work/Hide/Sleep/Attack/Downed)
# =============================================================================

def _reset_pose(arm_obj):
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        pb.scale = Vector((1.0, 1.0, 1.0))


def _key_pose(arm_obj, frame: int, pose_dict: dict, hips_loc=(0.0, 0.0, 0.0)):
    """Applies bone Euler rotations (radians) + optional Hips bone-local location and inserts keyframes."""
    _reset_pose(arm_obj)
    # Note: Hips bone points straight UP (+Z world), so bone-local Y = world UP (+Z),
    # bone-local Z = world FORWARD (-Y), bone-local X = world LEFT (+X) or RIGHT (-X).
    hips_pb = arm_obj.pose.bones["Hips"]
    hips_pb.location = Vector(hips_loc)
    hips_pb.keyframe_insert(data_path="location", frame=frame)

    for bname, _, _, _ in BONE_DEFS:
        pb = arm_obj.pose.bones[bname]
        rot = pose_dict.get(bname, (0.0, 0.0, 0.0))
        pb.rotation_euler = Euler(rot, "XYZ")
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)


def _record_action(arm_obj, name: str, frame_count: int, eval_fn, loop: bool = True):
    """Creates a Blender 5.1 Action, keys every sample frame smoothly, and pushes it to a named NLA Track."""
    act = bpy.data.actions.new(name=name)
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = act

    # Sample every 2 frames + exact end frame for silky-smooth glTF playback with minimal keyframe bytes
    step = 2
    frames = list(range(1, frame_count + 1, step))
    if frames[-1] != frame_count + 1:
        frames.append(frame_count + 1)

    for f in frames:
        t = (f - 1) / float(frame_count)
        if loop and f == frame_count + 1:
            t = 0.0
        pose_dict, hips_loc = eval_fn(t)
        _key_pose(arm_obj, f, pose_dict, hips_loc)

    # Push to dedicated NLA track named identically to the action so glTF exports clean clip names!
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 1, act)
    strip.action_frame_start = 1
    strip.action_frame_end = frame_count + 1
    track.mute = False
    arm_obj.animation_data.action = None


def build_all_animations(arm_obj):
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")

    # Reminder of verified bone-local X rotation sign (from align_roll((0, -1, 0))):
    #   +X rot on Spine/Spine1/Head -> leans FORWARD (-Y)
    #   +X rot on UpperLeg          -> swings leg FORWARD (-Y)
    #   -X rot on LowerLeg          -> bends knee BACKWARD (anatomical flexion!)
    #   +X rot on UpperArm          -> raises arm FORWARD (-Y)
    #   +X rot on LowerArm          -> bends elbow FORWARD/UP (anatomical flexion!)

    # 1. Idle (2.0s loop) — natural grounded weary survival stance (subtle contrapposto & breathing, ref_01/02)
    def anim_idle(t):
        a = t * 2.0 * math.pi
        b = math.sin(a)
        pose = {
            "Hips": (0.04, 0.05, 0.0),
            "Spine": (0.09 + 0.02 * b, -0.04, 0.015 * math.sin(a * 0.5)),
            "Spine1": (0.07 + 0.025 * b, 0.0, 0.0),
            "Head": (-0.06 - 0.02 * b, 0.07 * math.sin(a), 0.0),
            "LeftUpperArm": (0.10 + 0.02 * b, 0.0, 0.08),
            "LeftLowerArm": (0.28 + 0.04 * b, 0.0, 0.0),
            "RightUpperArm": (0.12 - 0.02 * b, 0.0, -0.08),
            "RightLowerArm": (0.32 + 0.04 * b, 0.0, 0.0),
            "LeftUpperLeg": (0.12, 0.0, 0.03),
            "LeftLowerLeg": (-0.16, 0.0, 0.0),
            "RightUpperLeg": (-0.10, 0.0, -0.03),
            "RightLowerLeg": (-0.08, 0.0, 0.0),
        }
        return pose, (0.0, -0.015 + 0.008 * b, 0.0)

    # 2. Walk (1.0s loop) — natural grounded survival stride
    def anim_walk(t):
        a = t * 2.0 * math.pi
        s = math.sin(a)
        c = math.cos(a)
        bob = abs(c) * 0.028 - 0.018
        l_knee = -max(0.0, -c) * 0.52 - 0.06
        r_knee = -max(0.0, c) * 0.52 - 0.06
        pose = {
            "Hips": (0.04, -s * 0.06, 0.0),
            "Spine": (0.07, s * 0.07, 0.0),
            "Spine1": (0.05, s * 0.06, 0.0),
            "Head": (-0.08, -s * 0.04, 0.0),
            "LeftUpperLeg": (s * 0.48, 0.0, 0.01),
            "LeftLowerLeg": (l_knee, 0.0, 0.0),
            "LeftFoot": (-s * 0.18 - l_knee * 0.35, 0.0, 0.0),
            "RightUpperLeg": (-s * 0.48, 0.0, -0.01),
            "RightLowerLeg": (r_knee, 0.0, 0.0),
            "RightFoot": (s * 0.18 - r_knee * 0.35, 0.0, 0.0),
            "LeftUpperArm": (-s * 0.42, 0.0, 0.05),
            "LeftLowerArm": (0.24 + max(0.0, -s) * 0.25, 0.0, 0.0),
            "RightUpperArm": (s * 0.42, 0.0, -0.05),
            "RightLowerArm": (0.24 + max(0.0, s) * 0.25, 0.0, 0.0),
        }
        return pose, (0.0, bob, 0.0)

    # 3. Run (0.67s loop) — urgent hunched sprint
    def anim_run(t):
        a = t * 2.0 * math.pi
        s = math.sin(a)
        c = math.cos(a)
        bob = abs(c) * 0.055 - 0.045
        l_knee = -max(0.0, -c) * 0.95 - 0.16
        r_knee = -max(0.0, c) * 0.95 - 0.16
        pose = {
            "Hips": (0.12, -s * 0.10, 0.0),
            "Spine": (0.16, s * 0.12, 0.0),
            "Spine1": (0.12, s * 0.10, 0.0),
            "Head": (-0.22, -s * 0.05, 0.0),
            "LeftUpperLeg": (s * 0.78 + 0.12, 0.0, 0.01),
            "LeftLowerLeg": (l_knee, 0.0, 0.0),
            "LeftFoot": (-s * 0.22, 0.0, 0.0),
            "RightUpperLeg": (-s * 0.78 + 0.12, 0.0, -0.01),
            "RightLowerLeg": (r_knee, 0.0, 0.0),
            "RightFoot": (s * 0.22, 0.0, 0.0),
            "LeftUpperArm": (-s * 0.82 + 0.10, 0.0, 0.08),
            "LeftLowerArm": (0.95 + max(0.0, -s) * 0.35, 0.0, 0.0),
            "RightUpperArm": (s * 0.82 + 0.10, 0.0, -0.08),
            "RightLowerArm": (0.95 + max(0.0, s) * 0.35, 0.0, 0.0),
        }
        return pose, (0.0, bob, 0.0)

    # 4. Climb (1.07s loop) — vertical ladder climbing (reaching arms up + lifting opposite knees)
    def anim_climb(t):
        a = t * 2.0 * math.pi
        s = math.sin(a)
        pose = {
            "Spine": (0.10, 0.0, -s * 0.04),
            "Spine1": (0.08, 0.0, -s * 0.04),
            "Head": (-0.26, 0.0, 0.0),
            "LeftUpperArm": (1.85 + s * 0.65, 0.0, 0.12),
            "LeftLowerArm": (0.75 - s * 0.45, 0.0, 0.0),
            "RightUpperArm": (1.85 - s * 0.65, 0.0, -0.12),
            "RightLowerArm": (0.75 + s * 0.45, 0.0, 0.0),
            "LeftUpperLeg": (0.58 - s * 0.48, 0.0, 0.04),
            "LeftLowerLeg": (-0.85 + s * 0.48, 0.0, 0.0),
            "RightUpperLeg": (0.58 + s * 0.48, 0.0, -0.04),
            "RightLowerLeg": (-0.85 - s * 0.48, 0.0, 0.0),
        }
        return pose, (0.0, 0.03 * math.sin(2.0 * a), 0.0)

    # 5. Work (1.2s loop) — digging / crafting / lockpicking hunched work motion
    def anim_work(t):
        a = t * 2.0 * math.pi
        s = math.sin(a)
        s2 = math.sin(a * 2.0)
        pose = {
            "Hips": (0.12, 0.0, 0.0),
            "Spine": (0.24 + 0.05 * s, 0.0, 0.0),
            "Spine1": (0.20 + 0.06 * s, 0.06 * s, 0.0),
            "Head": (0.18 - 0.04 * s, 0.0, 0.0),
            "LeftUpperArm": (0.68 + 0.24 * s, 0.0, -0.12),
            "LeftLowerArm": (0.78 - 0.18 * s, 0.0, 0.0),
            "RightUpperArm": (0.74 - 0.28 * s, 0.0, 0.12),
            "RightLowerArm": (0.85 + 0.25 * s2, 0.0, 0.0),
            "LeftUpperLeg": (0.22, 0.0, 0.04),
            "LeftLowerLeg": (-0.34, 0.0, 0.0),
            "RightUpperLeg": (-0.06, 0.0, -0.04),
            "RightLowerLeg": (-0.18, 0.0, 0.0),
        }
        return pose, (0.0, -0.07 + 0.015 * abs(s), 0.0)

    # 6. Hide (1.6s loop) — deep crouched stealth posture tucked in shadow alcove
    def anim_hide(t):
        a = t * 2.0 * math.pi
        b = math.sin(a)
        pose = {
            "Hips": (0.18, 0.0, 0.0),
            "Spine": (0.28 + 0.02 * b, 0.0, 0.0),
            "Spine1": (0.22 + 0.02 * b, 0.0, 0.0),
            "Head": (-0.25, 0.10 * b, 0.0),
            "LeftUpperLeg": (1.12, 0.0, 0.08),
            "LeftLowerLeg": (-1.52, 0.0, 0.0),
            "LeftFoot": (0.42, 0.0, 0.0),
            "RightUpperLeg": (0.88, 0.0, -0.08),
            "RightLowerLeg": (-1.38, 0.0, 0.0),
            "RightFoot": (0.50, 0.0, 0.0),
            "LeftUpperArm": (0.55, 0.0, -0.15),
            "LeftLowerArm": (0.92, 0.0, 0.0),
            "RightUpperArm": (0.62, 0.0, 0.15),
            "RightLowerArm": (0.98, 0.0, 0.0),
        }
        return pose, (0.0, -0.32 + 0.008 * b, 0.0)

    # 7. Sleep (2.0s loop) — lying flat on bed mattress (~Y=0.58m) with gentle breathing
    def anim_sleep(t):
        a = t * 2.0 * math.pi
        b = math.sin(a)
        # Rotate Hips around X by -PI/2 -> character lies on back along +Y/-Z; or rotate Z by PI/2 to lie sideways!
        # Since BedFacility runs along X and character faces +X/-X (rotated +-PI/2 around Y),
        # pitching Hips backward (-PI/2 around X) lays character horizontally ALONG the bed length!
        pose = {
            "Hips": (-math.pi * 0.48, 0.0, 0.12),
            "Spine": (0.04 + 0.025 * b, 0.0, 0.0),
            "Spine1": (0.06 + 0.03 * b, 0.0, 0.0),
            "Head": (0.14, 0.10, 0.0),
            "LeftUpperArm": (0.18, 0.0, 0.12),
            "LeftLowerArm": (0.42, 0.0, 0.0),
            "RightUpperArm": (0.22, 0.0, -0.14),
            "RightLowerArm": (0.52, 0.0, 0.0),
            "LeftUpperLeg": (0.20, 0.0, 0.04),
            "LeftLowerLeg": (-0.28, 0.0, 0.0),
            "RightUpperLeg": (0.08, 0.0, -0.04),
            "RightLowerLeg": (-0.12, 0.0, 0.0),
        }
        # Lower Hips from 0.90 down to bed surface ~0.58 -> delta Y = -0.32
        return pose, (0.0, -0.32 + 0.008 * b, -0.06)

    # 8. Attack (0.6s one-shot) — crisp melee / backstab slash swing with right arm
    def anim_attack(t):
        # 0.0..0.33 windup, 0.33..0.68 explosive slash strike, 0.68..1.0 follow-through recovery
        if t < 0.33:
            k = t / 0.33
            arm_r_x = 0.6 + k * 1.95       # raise right weapon high overhead
            elbow_r = 0.75 + k * 0.55
            twist = -0.38 * k
            lean = 0.06 - 0.08 * k
        elif t < 0.68:
            k = (t - 0.33) / 0.35
            s = math.sin(k * math.pi * 0.5)
            arm_r_x = 2.55 - s * 2.25      # slam right weapon forward & down!
            elbow_r = 1.30 - s * 1.05
            twist = -0.38 + s * 0.86
            lean = -0.02 + s * 0.34
        else:
            k = (t - 0.68) / 0.32
            arm_r_x = 0.30 + k * 0.45
            elbow_r = 0.25 + k * 0.55
            twist = 0.48 * (1.0 - k)
            lean = 0.32 - 0.20 * k

        pose = {
            "Hips": (0.10, twist * 0.45, 0.0),
            "Spine": (lean, twist * 0.65, 0.0),
            "Spine1": (lean * 0.6, twist * 0.65, 0.0),
            "Head": (-lean * 0.8, -twist * 0.5, 0.0),
            "RightUpperArm": (arm_r_x, -0.18, -0.16),
            "RightLowerArm": (elbow_r, 0.0, 0.0),
            "LeftUpperArm": (0.65 - twist * 0.3, 0.0, 0.14),
            "LeftLowerArm": (0.85, 0.0, 0.0),
            "LeftUpperLeg": (0.38, 0.0, 0.04),
            "LeftLowerLeg": (-0.42, 0.0, 0.0),
            "RightUpperLeg": (-0.28, 0.0, -0.04),
            "RightLowerLeg": (-0.24, 0.0, 0.0),
        }
        return pose, (0.0, -0.06, 0.08 * max(0.0, lean))

    # 9. Downed (0.8s loop/hold) — collapsed prone on the floor (Y ~ 0.13m)
    def anim_downed(t):
        pose = {
            "Hips": (math.pi * 0.49, 0.12, 0.15),
            "Spine": (-0.06, 0.08, 0.0),
            "Spine1": (-0.05, 0.05, 0.0),
            "Head": (-0.18, 0.48, 0.12),
            "LeftUpperArm": (1.15, 0.0, 0.65),
            "LeftLowerArm": (0.55, 0.0, 0.0),
            "RightUpperArm": (0.45, 0.0, -0.58),
            "RightLowerArm": (0.35, 0.0, 0.0),
            "LeftUpperLeg": (0.14, 0.0, 0.18),
            "LeftLowerLeg": (-0.22, 0.0, 0.0),
            "RightUpperLeg": (-0.06, 0.0, -0.16),
            "RightLowerLeg": (-0.12, 0.0, 0.0),
        }
        # Drop hips down to ground level (0.90 -> 0.13 => -0.77)
        return pose, (0.0, -0.77, 0.0)

    _record_action(arm_obj, "Idle",   60, anim_idle,   loop=True)
    _record_action(arm_obj, "Walk",   30, anim_walk,   loop=True)
    _record_action(arm_obj, "Run",    20, anim_run,    loop=True)
    _record_action(arm_obj, "Climb",  32, anim_climb,  loop=True)
    _record_action(arm_obj, "Work",   36, anim_work,   loop=True)
    _record_action(arm_obj, "Hide",   48, anim_hide,   loop=True)
    _record_action(arm_obj, "Sleep",  60, anim_sleep,  loop=True)
    _record_action(arm_obj, "Attack", 18, anim_attack, loop=False)
    _record_action(arm_obj, "Downed", 24, anim_downed, loop=True)

    _reset_pose(arm_obj)
    bpy.ops.object.mode_set(mode="OBJECT")


# =============================================================================
# 4. CHARACTER ROSTER SPECS & EXPORT
# =============================================================================

CHARACTER_SPECS = [
    {
        "rel_path": "characters/survivor_pavle.glb",
        "mesh_name": "SurvivorPavle",
        "coat_color": (0.24, 0.26, 0.29),
        "accent_color": (0.68, 0.64, 0.56),
        "hair_color": (0.16, 0.14, 0.12),
        "head_style": "short_hair",
        "body_width": 0.98,
        "coat_hem_z": 0.72,
        "pack_size": (0.25, 0.14, 0.36),
        "has_scarf_tail": True,
    },
    {
        "rel_path": "characters/survivor_katia.glb",
        "mesh_name": "SurvivorKatia",
        "coat_color": (0.32, 0.28, 0.27),
        "accent_color": (0.76, 0.44, 0.24),
        "hair_color": (0.12, 0.10, 0.10),
        "head_style": "long_hair",
        "body_width": 0.90,
        "coat_hem_z": 0.58,
        "pack_size": (0.23, 0.13, 0.34),
        "has_scarf_tail": True,
    },
    {
        "rel_path": "characters/survivor_bruno.glb",
        "mesh_name": "SurvivorBruno",
        "coat_color": (0.27, 0.30, 0.25),
        "accent_color": (0.76, 0.68, 0.42),
        "hair_color": (0.13, 0.11, 0.10),
        "head_style": "beard_glasses",
        "body_width": 1.08,
        "coat_hem_z": 0.68,
        "pack_size": (0.27, 0.16, 0.38),
        "has_scarf_tail": False,
    },
    {
        "rel_path": "characters/npc_squatter.glb",
        "mesh_name": "NpcSquatter",
        "coat_color": (0.30, 0.27, 0.23),
        "accent_color": (0.68, 0.58, 0.34),
        "hat_color": (0.17, 0.16, 0.15),
        "head_style": "beanie",
        "body_width": 1.00,
        "coat_hem_z": 0.64,
        "pack_size": (0.26, 0.15, 0.36),
        "has_scarf_tail": False,
    },
    {
        "rel_path": "characters/npc_raider.glb",
        "mesh_name": "NpcRaider",
        "coat_color": (0.22, 0.20, 0.20),
        "accent_color": (0.78, 0.25, 0.19),
        "hat_color": (0.13, 0.13, 0.14),
        "head_style": "tactical_cap",
        "body_width": 1.10,
        "coat_hem_z": 0.72,
        "pack_size": (0.27, 0.16, 0.36),
        "has_scarf_tail": False,
        "is_raider": True,
    },
    {
        "rel_path": "characters/visitor_trader.glb",
        "mesh_name": "VisitorTrader",
        "coat_color": (0.29, 0.24, 0.20),
        "accent_color": (0.86, 0.52, 0.18),
        "hat_color": (0.16, 0.15, 0.15),
        "gear_color": (0.33, 0.26, 0.20),
        "head_style": "trader_cap",
        "body_width": 1.04,
        "coat_hem_z": 0.60,
        "pack_size": (0.34, 0.26, 0.54),  # iconic oversized merchant rucksack!
        "has_scarf_tail": True,
    },
]


def main():
    print("=== Generating Stage 6 Rigged Animated Characters (.glb) ===")
    for spec in CHARACTER_SPECS:
        reset_scene()
        arm = create_armature("Armature")
        build_character_mesh(arm, spec)
        build_all_animations(arm)
        export_glb(spec["rel_path"], max_tris=2500, with_animations=True)
    print("=== Characters complete! ===")


if __name__ == "__main__":
    main()
