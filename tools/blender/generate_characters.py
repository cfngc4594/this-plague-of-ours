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
from mathutils import Euler, Vector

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
        # Keep weights ON the BMesh. Python BMVert handles can change when an
        # operation reallocates the mesh, silently dropping earlier assignments.
        self.deform = self.bm.verts.layers.deform.verify()
        self.bones = {bone[0]: index for index, bone in enumerate(BONE_DEFS)}

    def face(self, verts, mat, smooth=True):
        if mat not in self.materials:
            self.materials.append(mat)
        face = self.bm.faces.new(verts)
        face.material_index = self.materials.index(mat)
        face.smooth = smooth
        return face

    def loft(self, sections, sides, mat, weights, *, bands=None, caps=True, warp=None):
        """Contoured cross sections in millimetres, bottom to top.

        Each section is (z, x, y, half_width, half_depth, optional oblique cut).
        The first vertex always faces forward. Shared rings keep bent joints
        closed and let the weight gradient follow the bend of a sleeve.
        """
        rings = []
        for i, (z, x, y, rx, ry, *tilt) in enumerate(sections):
            ring = []
            for j in range(sides):
                a = math.tau * j / sides
                sx, sy = math.sin(a), -math.cos(a)
                point = Vector((x + rx * sx, y + ry * sy, z + (tilt[0] * sx if tilt else 0)))
                if warp:
                    warp(point, i, sx, sy)
                vert = self.bm.verts.new(point * .001)
                blend = weights(i, sx, sy) if callable(weights) else weights
                if isinstance(blend, str):
                    blend = {blend: 1.0}
                total = sum(blend.values())
                assert total > 0 and len(blend) <= 4
                for bone, amount in blend.items():
                    if amount > 0:
                        vert[self.deform][self.bones[bone]] = amount / total
                ring.append(vert)
            if rings:
                prev = rings[-1]
                surface = (bands or {}).get(i, mat)
                for j in range(sides):
                    self.face([prev[j-1], prev[j], ring[j], ring[j-1]], surface)
            rings.append(ring)
        if caps:
            self.face(rings[0][::-1], mat, False)
            self.face(rings[-1], mat, False)

    def finalize_skinned_mesh(self, arm_obj):
        # A mirrored sleeve flips winding on one side.
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.normal_update()
        apply_box_uvs(self.bm, scale=2.2)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.materials:
            mesh.materials.append(m)
        mesh.update()
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = arm_obj
        for name, index in self.bones.items():
            group = obj.vertex_groups.new(name=name)
            assert group.index == index
        assert all(abs(sum(influence.weight for influence in v.groups) - 1.0) < .001 for v in mesh.vertices)
        mod = obj.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj
        return obj


def blend(a, b, t):
    return {a: 1.0 - t, b: t}


def sculpt_head(cb, style, skin, hair, hat, accent, dark):
    # A recessed jaw hinge, sloped forehead, brow ridge, lips and chin. The
    # side-on camera sees these changes of plane even in a backlit silhouette.
    female = style == "long_hair"
    cb.loft([(1440, 0, 10, 55, 56), (1515, 0, 3, 48, 53),
             (1580, 0, -5, 50, 65)], 7, skin,
            lambda i, *_: blend("Neck", "Head", (0, .35, .9)[i]))
    jaw = 48 if female else 56
    cb.loft([
        (1521, 0, -73, 24, 25), (1535, 0, -60, jaw-11, 47),
        (1558, 0, -45, jaw, 61), (1594, 0, -20, 75, 85),
        (1610, 0, -12, 77, 87), (1630, 0, -11, 78, 98),
        (1663, 0, -8, 77, 96), (1708, 0, -3, 69, 77),
        (1730, 0, -2, 40, 50),
    ], 12, skin, "Head")
    cb.loft([(1572, 0, -101, 14, 10), (1584, 0, -110, 17, 24),
             (1628, 0, -101, 8, 10)], 5, skin, "Head")
    for side in (-1, 1):
        cb.loft([(1578, 72*side, -4, 9, 12), (1612, 76*side, 0, 12, 19),
                 (1630, 71*side, 2, 8, 12)], 5, skin, "Head")
        # A narrow dark plane in each eye socket, widening into a spectacle rim.
        low = 1601 if style == "beard_glasses" else 1610
        cb.loft([(low, 36*side, -92, 21, 8, side*2),
                 (1623, 34*side, -95, 31, 14, side*5)], 5, dark, "Head")
    cb.loft([(1551, 0, -103, 18, 4), (1556, 0, -104, 21, 5)], 4, dark, "Head")

    def hairline(p, i, x, y):
        # Push hair away from the face, lower over the nape and temples.
        if i == 0:
            p.z += -53 * y - 7 * x + 6 * math.sin(8*x)
            if y > 0:
                p.y -= 60*y*y
                p.x *= .91
                p.z += 17*y
            if y < -.8:
                p.y -= 23
        if i == 1:
            p.z -= 25 * y + 6 * x

    cb.loft([(1611, 0, 22, 83, 110), (1670, 0, -3, 90, 109),
             (1727, -6, 0, 72, 91), (1750, -11, -7, 35, 45)], 12, hair, "Head",
            warp=hairline)
    if style == "rider":
        # The skirt drops behind the ears, leaving the face open. The brow,
        # piping and straps all follow the same head joint as the helmet.
        def shell(p, i, x, y):
            if i <= 1:
                p.z -= (47 + 22*y) * min(1.0, max(0.0, 1.1 + y*1.4))
        cb.loft([(1640, 0, 4, 106, 130), (1657, 0, 4, 113, 139),
                 (1695, 0, 3, 116, 136), (1708, 0, 1, 111, 130),
                 (1761, 0, 2, 75, 89), (1779, 0, 0, 31, 32)],
                12, hat, "Head", bands={1: dark, 3: accent}, warp=shell)
        cb.loft([(1633, 0, -134, 83, 53), (1645, 0, -128, 85, 58)],
                7, dark, "Head", warp=lambda p, i, x, y: setattr(p, "z", p.z + 12*y))
        for side in (-1, 1):
            cb.loft([(1518, 22*side, -62, 18, 10), (1549, 63*side, -58, 6, 13),
                     (1622, 93*side, -18, 7, 17)], 4, dark, "Head", caps=False)
    elif female:
        # Low ponytail, wool hair tie and loose wisps at the temples.
        cb.loft([(1410, -28, 172, 21, 22), (1490, -23, 156, 42, 43),
                 (1575, -12, 116, 27, 28), (1591, -9, 104, 30, 31),
                 (1635, 0, 69, 62, 60)], 8, hair,
                lambda i, *_: blend("Neck", "Head", (.42, .78, 1, 1, 1)[i]),
                bands={3: accent})
    elif style == "beard_glasses":
        cb.loft([(1553, 0, -101, 35, 11), (1569, 0, -104, 29, 10)],
                6, hair, "Head")
        cb.loft([(1606, 0, -104, 12, 4), (1613, 0, -107, 13, 5)],
                4, dark, "Head")
    elif style == "beanie":
        cb.loft([(1642, 0, 5, 96, 117, 5), (1678, 0, 2, 101, 122, 4),
                 (1684, 0, 1, 95, 115), (1731, -2, 12, 86, 89),
                 (1762, -13, 27, 42, 49)], 10, hat, "Head", bands={1: accent})
    elif style in ("tactical_cap", "trader_cap"):
        brim = 107 if style == "trader_cap" else 95
        cb.loft([(1646, 0, 3, 90, 114), (1678, 0, 0, brim, 126),
                 (1728, 0, 0, 85, 100), (1754, 0, 2, 37, 50)], 10, hat, "Head")
        cb.loft([(1644, 0, -123, 73, 55), (1661, 0, -120, 79, 59)], 8, hat, "Head",
                warp=lambda p, i, x, y: setattr(p, "z", p.z + 12*x*x + 12*y))
        if style == "tactical_cap":
            cb.loft([(1502, 0, -41, 56, 73, 12), (1540, 0, -34, 74, 91, 3),
                     (1585, 0, -27, 84, 107, -4)], 8, accent, "Head")


def build_outerwear(cb, spec, coat, lining, accent, dark):
    # One continuous coat, with tension at the belt and shoulder seams.
    width = spec["body_width"]
    hem = round(1000 * spec["coat_hem_z"])
    waist = 142 if spec["head_style"] == "long_hair" else 158

    def drape(i, x, y):
        if i < 3:
            # Weight the cloth on each side to the thigh underneath it.
            x = max(-1.0, min(1.0, x*2.5))
            amount = (.98, .96, .25)[i]
            return {"Hips": 1 - amount, "LeftUpperLeg": amount * (.5 + x*.5),
                    "RightUpperLeg": amount * (.5 - x*.5)}
        if i <= 6:
            return blend("Hips", "Spine", (.14, .36, .57, .8)[i-3])
        return blend("Spine", "Spine1", (.17, .6, .84, 1, 1, 1)[i-7])

    def wrinkles(p, i, x, y):
        p.x *= (.65 + width * .35) if i < 4 else width
        p.y += 5 * math.sin(x * 10 + i*.7)
        if i < 2:
            p.z += 12 * math.cos(10*x + .4) - 25*y
            if abs(x) < .01:
                # Walking vents at the front and back keep the coat off the knees.
                p.z = (841 if y < 0 else max(hem, 765)) + i*25
        if i == 11:
            p.z -= 23 * abs(x)

    cb.loft([
        (hem, 0, 8, 207, 150, -9), (hem+18, 0, 7, 210, 154, -6),
        (883, 0, 5, 205, 143, 8), (963, 0, 4, 184, 124, -17),
        (994, 1, 3, waist, 109, -13), (1020, 2, 1, waist+4, 113, -18),
        (1052, -3, 0, waist+14, 125, 5), (1104, -5, 3, waist+2, 113, 13),
        (1215, -1, -2, 176, 130, -25), (1309, 0, -8, 190, 135, -4),
        (1387, 0, 0, 207, 112, 2), (1445, 0, 4, 174, 98),
        (1469, 0, 4, 83, 72),
    ], 12, coat, drape, warp=wrinkles,
        bands={1: dark, 5: accent, 10: dark} if spec["head_style"] == "rider" else {1: lining, 5: dark},
        caps=False)

    # Open lapels, pocket slits, and a raised collar.
    for s in (-1, 1):
        cb.loft([(1124, 8*s, -117, 7, 6), (1325, 49*s, -139, 33, 12, 29*s),
                 (1347, 55*s, -129, 25, 14, -11*s),
                 (1435, 86*s, -84, 35, 25, -14*s)], 5, lining,
                lambda i, *_: blend("Spine", "Spine1", (.2, 1, 1, 1)[i]))
        cb.loft([(867, 143*s, -102, 12, 12), (954, 95*s, -108, 14, 12)],
                4, lining, "Hips")
    cb.loft([(1370, 0, -15, 96, 113, -16), (1436, 0, -11, 118, 131, 8),
             (1456, 0, -6, 91, 121, 7), (1488, 0, -3, 107, 114, -11),
             (1521, 0, 0, 81, 92, 12)], 9, accent,
            lambda i, *_: blend("Spine1", "Neck", (0, .12, .23, .52, .7)[i]),
            bands={1: lining, 2: lining})
    if spec["has_scarf_tail"]:
        cb.loft([(1173, -14, -143, 28, 9, -9), (1265, -26, -156, 34, 13, 15),
                 (1385, 12, -142, 38, 17, -2), (1467, 15, -102, 44, 24, -15)],
                6, accent, lambda i, *_: blend("Spine", "Spine1", (.4, .77, 1, 1)[i]))


def build_delivery_box(cb, load, shell, piping, tape):
    # An insulated box with a raised lid, square sides and clipped corners.
    def corners(p, i, x, y):
        index = round(math.atan2(x, -y) * 4 / math.pi) % 8
        width, depth = [(184, 132), (192, 140), (192, 140), (192, 140),
                        (192, 140), (198, 146), (198, 146), (181, 130)][i]
        p.x = width * (-.91, .91, 1, 1, .91, -.91, -1, -1)[index]
        p.y = 259 + depth * (-1, -1, -.89, .89, 1, 1, .89, -.89)[index]

    cb.loft([(z, 0, 0, 1, 1) for z in (979, 1002, 1093, 1124, 1323, 1342, 1398, 1411)],
            8, shell, load, bands={1: piping, 3: tape, 5: piping, 7: piping}, warp=corners)
    for s in (-1, 1):
        cb.loft([(1085, 140*s, 132, 19, 12), (1190, 179*s, 4, 19, 27),
                 (1310, 127*s, -113, 22, 18), (1439, 124*s, -72, 21, 23),
                 (1448, 129*s, 23, 23, 22), (1358, 118*s, 148, 22, 23)],
                4, piping, lambda i, *_: load if i in (0, 5) else "Spine1", caps=False)


def build_pack(arm_obj, spec, canvas, lining, leather, accent):
    # Its own skinned object so survivors can leave it off indoors.
    cb = SkinnedCharBuilder("TravelPack")
    load = {"Spine1": .64, "Spine": .36}
    if spec["head_style"] == "rider":
        build_delivery_box(cb, load, canvas, leather, accent)
        cb.finalize_skinned_mesh(arm_obj)
        return
    w, d, h = [round(v * 500) for v in spec["pack_size"]]
    y = 107 + d
    cb.loft([(1190-h, 0, y, w-28, d-22, -4), (1230-h, 0, y+8, w, d, 5),
             (1170, 0, y+14, w+10, d+10, -9), (1160+h, 0, y, w, d, -5),
             (1200+h, 0, y-10, w-20, d-20, -8)], 9, canvas, load)
    cb.loft([(1105+h, 0, y+6, w+14, d+17, 6), (1162+h, 0, y+5, w+17, d+16, -5),
             (1202+h, 0, y-5, w-18, d-17, -6)], 8, lining, load)
    for s in (-1, 1):
        # Strap over each shoulder and a side pouch below the flap.
        cb.loft([(1100, 133*s, 114, 21, 12), (1166, 173*s, -28, 23, 24), (1302, 126*s, -112, 23, 18),
                 (1422, 131*s, -79, 23, 22), (1440, 130*s, 12, 23, 24),
                 (1160+h, (w-41)*s, y-20, 22, 26)], 5, leather,
                lambda i, *_: load if i in (0, 5) else "Spine1",
                warp=lambda p, i, x, y: setattr(p, "z", p.z + (18*y if i in (3, 4) else 0)))
        cb.loft([(1236-h, w*s, y+10, 26, d*.49), (1270-h, w*s, y+3, 41, d*.75),
                 (1390-h, w*s, y, 34, d*.67, -9*s)], 6, canvas, load)
    cb.finalize_skinned_mesh(arm_obj)


def build_limbs(cb, side, sign, width, coat, pants, boots, skin, tape=None):
    upper, lower, hand = (side + part for part in ("UpperArm", "LowerArm", "Hand"))

    def sleeve_weights(i, *_):
        if i <= 3:
            return lower
        if i <= 7:
            return blend(lower, upper, (.09, .43, .68, 1)[i-4])
        return blend(upper, "Spine1", (0, .08, .25, .46)[i-8])

    def sleeve(p, i, x, y):
        p.x *= sign * (.5 + width * .5)
        p.y += 7 * math.cos(6*x + i + sign)
        p.z -= 6 * y

    cb.loft([
        (881, 228, 0, 40, 45), (917, 227, 1, 43, 46, 1),
        (938, 229, 1, 54, 57, -10), (996, 225, -2, 48, 54, 15),
        (1081, 221, 0, 61, 67, -10), (1115, 219, 4, 53, 56, 12),
        (1143, 216, 6, 62, 66, 12), (1173, 214, 6, 56, 60, -14),
        (1262, 203, 1, 64, 73, 12), (1351, 197, 3, 71, 79, -11),
        (1406, 180, 4, 68, 64, -11), (1434, 169, 3, 44, 42, -12)
    ], 7, coat, sleeve_weights, warp=sleeve,
        bands={1: boots, 5: pants, 7: tape, 10: boots} if tape else {1: boots, 5: pants})

    # Wrist, flattened palm, curled knuckles and a separate thumb.
    wrist = 225 * sign * (.5 + width * .5)
    cb.loft([(746, wrist-17*sign, -12, 12, 20, 4), (775, wrist+4*sign, -7, 22, 39, 2),
             (812, wrist+7*sign, -4, 24, 45), (870, wrist, 0, 23, 29),
             (893, wrist, 0, 28, 32)], 6, skin, hand)
    cb.loft([(781, wrist-19*sign, -47, 9, 9), (844, wrist-7*sign, -28, 15, 18)],
            5, skin, hand)

    thigh, calf, foot = (side + part for part in ("UpperLeg", "LowerLeg", "Foot"))
    x = 95 * sign

    def trouser_weights(i, *_):
        if i < 5:
            return calf
        if i <= 9:
            return blend(calf, thigh, (.08, .36, .63, .88, 1)[i-5])
        return blend(thigh, "Hips", (0, .09, .32)[i-10])

    cb.loft([
        (139, x, 3, 62, 71, 12), (175, x, 3, 64, 69, -14),
        (205, x, 4, 53, 53, -15), (333, x, 14, 65, 74, 18),
        (406, x, 6, 58, 70, 19), (452, x, -9, 66, 72, -11),
        (471, x, -11, 59, 66, -13), (498, x, -8, 67, 75, 12),
        (530, x, 1, 66, 68, -9), (590, x, 5, 72, 83, -24),
        (707, x, 1, 80, 93, 9), (804, x, 5, 84, 91), (912, x, 7, 72, 79),
    ], 7, pants, trouser_weights, bands={6: boots},
        warp=lambda p, i, sx, sy: setattr(p, "x", x + (p.x-x)*width))

    # A defined outsole, broad toe box and slanted instep. The first three
    # rings move with the foot so toe-off never stretches the sole.
    cb.loft([(0, x, -63, 57, 128), (19, x, -63, 59, 129),
             (57, x, -63, 55, 119), (94, x, -19, 52, 82),
             (125, x, 1, 52, 63), (164, x, 3, 48, 53, -7)],
            8, boots, lambda i, *_: blend(foot, calf, (0, 0, 0, .20, .88, 1)[i]),
            bands={1: pants, 4: pants})


def add_layers(cb, spec, coat, lining, dark, hair, canvas):
    # At game scale these broad folds and asymmetric accents read more clearly
    # than small surface details, especially when the figures are backlit.
    style = spec["head_style"]
    if style in ("rider", "beanie"):
        # Collapsed hood gathered at the nape.
        cb.loft([(1299, -11, 133, 62, 36, -16), (1377, 1, 108, 131, 70, 9),
                 (1428, -5, 71, 145, 87, -20), (1477, 0, 49, 113, 88, 11)],
                9, coat, "Spine1", bands={3: lining})
    if style == "long_hair":
        # Two flyaways, one tucked behind the ear.
        for s in (-1, 1):
            cb.loft([(1461 + s*31, 85*s, -28, 4, 6), (1544, 84*s, -44, 13, 19),
                     (1631, 72*s, -36, 17, 22)], 5, hair, "Head")
    if style == "beard_glasses":
        # Scuffed work apron, tied at the waist.
        cb.loft([(774, 0, -136, 161, 44, 20), (936, -1, -112, 171, 42, 9),
                 (1009, 0, -83, 152, 37, -21)], 8, canvas,
                lambda i, x, y: blend("Hips", "LeftUpperLeg" if x > 0 else "RightUpperLeg",
                                      (.68, .03, 0)[i]), bands={2: dark})
        cb.loft([(991, 0, -113, 148, 32), (1154, 0, -115, 123, 29),
                 (1284, 0, -132, 88, 26), (1308, 0, -135, 92, 26)], 6, canvas,
                lambda i, *_: blend("Spine", "Spine1", (0, .36, .94, 1)[i]),
                bands={3: lining})
        for s in (-1, 1):
            cb.loft([(1610, 69*s, -43, 6, 52), (1616, 69*s, -42, 7, 55)],
                    5, dark, "Head")
    if style in ("beanie", "trader_cap", "tactical_cap"):
        # Patched leather satchel on one hip.
        cb.loft([(746, -181, 17, 29, 69, 7), (789, -185, 23, 43, 104),
                 (858, -181, 20, 41, 99), (907, -181, 13, 24, 83, 9)],
                7, canvas, blend("Hips", "RightUpperLeg", .6), bands={3: lining})
    if style == "tactical_cap":
        cb.loft([(1225, 217, 0, 79, 87, -9), (1310, 212, 0, 82, 89, 9)],
                8, lining, "LeftUpperArm")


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

    m_lining = get_material("Char_Lining", tuple(.95*c + .081 for c in coat_col))
    build_outerwear(cb, spec, m_coat, m_lining, m_accent, m_boots)
    sculpt_head(cb, spec["head_style"], m_skin, m_hair, m_hat, m_accent, m_boots)
    add_layers(cb, spec, m_coat, m_lining, m_boots, m_hair, m_gear)
    for side, sign in (("Left", 1), ("Right", -1)):
        tape = m_accent if spec["head_style"] == "rider" else None
        build_limbs(cb, side, sign, spec["body_width"], m_coat, m_pants, m_boots, m_skin, tape)
    build_pack(arm_obj, spec, m_gear, m_lining, m_boots, m_accent)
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

    # Bake foot plants at full frame rate. Slower movements need half as many keys.
    step = 1 if name in ("Run", "Walk") else 2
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


def ankle_path(t, keys):
    """Periodic cubic Hermite interpolation of (forward, sole lift, toe pitch)."""
    index = max(i for i, key in enumerate(keys) if key[0] <= t)
    def key(i):
        wrap, pos = divmod(i, len(keys))
        return (keys[pos][0] + wrap, *keys[pos][1:])
    a, b, c, d = (key(i) for i in range(index - 1, index + 3))
    dt = c[0] - b[0]
    u = (t - b[0]) / dt
    result = []
    for col in range(1, 4):
        start = dt * (c[col] - a[col]) / (c[0] - a[0])
        end = dt * (d[col] - b[col]) / (d[0] - b[0])
        result.append((1-u)**2 * ((1+2*u)*b[col] + u*start)
                      + u**2 * ((3-2*u)*c[col] - (1-u)*end))
    return result


# Outsole extents relative to each ankle, in metres along the forward axis.
HEEL, TOE, ANKLE_HEIGHT = -.065, .191, .085


def plant_foot(pose, side, height, forward, clearance=0.0, pitch=0.0):
    """Solve hip/knee/ankle angles for a planted heel, flat sole or toe-off."""
    anchor = HEEL if pitch > 0 else TOE
    ankle = ANKLE_HEIGHT * math.cos(pitch) - anchor * math.sin(pitch)
    down = height - ankle - max(0, clearance)
    upper, lower = .415, .400
    cosine = (down*down + forward*forward - upper*upper - lower*lower) / (2*upper*lower)
    bend = math.acos(max(-1.0, min(.9999, cosine)))
    angle = math.atan2(forward, down) + math.atan2(lower * math.sin(bend), upper + lower * math.cos(bend))
    pose[side + "UpperLeg"] = (angle + pose["Hips"][0], 0, 0)
    pose[side + "LowerLeg"] = (-bend, 0, 0)
    pose[side + "Foot"] = (pitch - angle + bend, 0, 0)


# Metres per full cycle. Both feet land at phase 0 of their own cycle,
# with the right foot half a cycle behind the left.
WALK_STRIDE = 1.65 / 1.08
RUN_STRIDE = 3.55 / 1.68

# Coordinates relative to the moving pelvis.
WALK_PATH = (
    (0,    .348, 0, .19), (.09, .211, 0, 0), (.24, -.019, 0, 0),
    (.39, -.247, 0, -.04), (.49, -.400, 0, -.32), (.54, -.452, 0, -.53),
    (.62, -.432, .043, -.68), (.75, -.120, .071, -.4),
    (.88,  .252, .053, .04), (.96, .375, .017, .21),
)
RUN_PATH = (
    (0,   .305, 0, .11), (.08, .136, 0, 0), (.19, -.096, 0, 0),
    (.32, -.371, 0, -.46), (.42, -.538, .080, -.89), (.55, -.534, .232, -1.18),
    (.67, -.296, .233, -.95), (.81, .162, .177, -.24), (.93, .361, .076, .07),
)


def _smoothstep(start, end, phase):
    t = max(0.0, min(1.0, (phase - start) / (end - start)))
    return t*t * (3.0 - 2.0*t)


def step_ankle(phase, running):
    """Keep the rolling sole's contact point fixed while the body advances."""
    path = RUN_PATH if running else WALK_PATH
    stride = RUN_STRIDE if running else WALK_STRIDE
    release, airborne = (.34, .47) if running else (.55, .70)
    forward, clearance, pitch = ankle_path(phase, path)

    # Ease between the free swing and the next heel strike across the loop.
    # The new stance starts at phase 1, so its lead-in uses negative time.
    if phase >= .91:
        weight = _smoothstep(.91, 1.0, phase)
        phase -= 1.0
    else:
        weight = 1.0 - _smoothstep(release, airborne, phase)
    anchor = HEEL if pitch > 0 else TOE
    roll = anchor * (1.0 - math.cos(pitch)) - ANKLE_HEIGHT * math.sin(pitch)
    planted = path[0][1] - stride * phase + roll
    return forward + weight * (planted - forward), clearance, pitch


def stride_leg(pose, side, sign, height, step):
    """Counter the pelvis rotation while keeping the boot's rolling contact."""
    tilt, turn, _ = pose["Hips"]
    forward, clearance, pitch = step
    # The hip sockets sit 95 mm either side of centre. Subtract the socket's
    # fore-aft travel before solving for the same world-space ankle path.
    forward += sign * .095 * math.sin(turn)
    plant_foot(pose, side, height, forward, clearance, pitch)
    # Thigh rest axes reverse hip X and Y. Undo the parent's turn ahead of
    # the leg's sagittal swing so that knees and soles still track forward.
    thigh = side + "UpperLeg"
    swing = pose[thigh][0] - tilt
    corrected = Euler((tilt, 0, 0)).to_matrix() @ Euler((swing, turn, 0)).to_matrix()
    pose[thigh] = corrected.to_euler("XYZ")


def locomotion(t, running):
    phase = t * math.tau
    if running:
        height = .815 - .05 * math.cos(2 * (phase - 1.01))
        tilt, lean, twist, swing = .09, .31, .155, .67
    else:
        height = .848 - .029 * math.cos(2 * phase)
        tilt, lean, twist, swing = .025, .13, .102, .36

    # The advancing hip leads the opposite shoulder. The back takes the
    # weight a little after each heel strike, then unwinds during push-off.
    pelvis = -(.072 if running else .046) * math.cos(phase + .13)
    shoulder = twist * math.cos(phase - .11)
    turn = shoulder - pelvis
    load = 2 * phase - (1.20 if running else .84)
    lumbar = (.029 if running else .024) * math.cos(load)
    chest = (.018 if running else .014) * math.cos(load - .34)
    roll = (.032 if running else .025) * math.sin(phase + .08)

    # Absorb some of the rebound in the neck. The eyes follow the motion
    # with a short delay instead of matching the chest on every footfall.
    flex = lumbar + chest
    follow = (.016 if running else .013) * math.cos(load - .82)
    pose = {
        "Hips": (tilt, pelvis, 0),
        "Spine": (.49 * lean + lumbar, .53 * turn, roll),
        "Spine1": (.51 * lean + chest, .47 * turn, 0),
        "Neck": (-.35 * flex, -.27 * shoulder, -.32 * roll),
        "Head": (-.67 * lean - .65 * flex + follow, -.46 * shoulder, -.18 * roll),
    }
    for side, sign, offset in (("Left", 1, 0), ("Right", -1, .5)):
        stride_leg(pose, side, sign, height, step_ankle((t + offset) % 1, running))
        # Forearms and loose wrists trail the shoulder through each reversal.
        arm = -sign * math.cos(phase - .24)
        elbow = -sign * math.cos(phase - .53)
        wrist = -sign * math.cos(phase - .78)
        bend = 1.26 + .25 * elbow if running else .34 + .15 * elbow
        pose[side + "UpperArm"] = (swing * arm, 0, sign * (.055 if running else .04))
        pose[side + "LowerArm"] = (bend, 0, 0)
        pose[side + "Hand"] = (-.11 - .09 * wrist, 0, 0)
    return pose, (.013 * math.sin(phase), height - .9, 0)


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
            "Hips": (0.025, 0, 0),
            "Spine": (.058 + .012*b, -.057, .011 * math.sin(a)),
            "Spine1": (.084 + .019*b, -.02, 0),
            "Head": (-.035 - .019*b, .056 * math.cos(a), .02),
            "LeftUpperArm": (.031 + .017*b, 0, .015),
            "LeftLowerArm": (.262 + .02*b, 0, 0),
            "RightUpperArm": (-.023 - .01*b, 0, -.015),
            "RightLowerArm": (.31 + .02*b, 0, 0),
        }
        height = .878 + .002*b
        plant_foot(pose, "Left", height, .127)
        plant_foot(pose, "Right", height, -.112)
        return pose, (.008, height - .9, 0)

    def anim_walk(t):
        return locomotion(t, running=False)

    def anim_run(t):
        return locomotion(t, running=True)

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
        height = .837 + .013 * s
        plant_foot(pose, "Left", height, .225)
        plant_foot(pose, "Right", height, -.162)
        return pose, (0.0, height - .9, 0.0)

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
        height = .58 + .005 * b
        plant_foot(pose, "Left", height, .202)
        plant_foot(pose, "Right", height, -.168, pitch=-.47)
        return pose, (0.0, height - .9, 0.0)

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
        "coat_color": (0.81, 0.51, 0.08),
        "accent_color": (0.91, 0.85, 0.64),
        "hair_color": (0.07, 0.06, 0.05),
        "hat_color": (0.94, 0.62, 0.09),
        "gear_color": (0.91, 0.57, 0.05),
        "head_style": "rider",
        "body_width": 0.98,
        "coat_hem_z": 0.773,
        "has_scarf_tail": False,
    },
    {
        "rel_path": "characters/survivor_katia.glb",
        "mesh_name": "SurvivorKatia",
        "coat_color": (0.32, 0.28, 0.27),
        "accent_color": (0.76, 0.44, 0.24),
        "hair_color": (0.065, 0.060, 0.065),
        "head_style": "long_hair",
        "body_width": 0.90,
        "coat_hem_z": 0.629,
        "pack_size": (0.23, 0.13, 0.34),
        "has_scarf_tail": True,
    },
    {
        "rel_path": "characters/survivor_bruno.glb",
        "mesh_name": "SurvivorBruno",
        "coat_color": (0.27, 0.30, 0.25),
        "accent_color": (0.76, 0.68, 0.42),
        "hair_color": (0.22, 0.21, 0.20),
        "gear_color": (0.50, 0.48, 0.40),
        "head_style": "beard_glasses",
        "body_width": 1.08,
        "coat_hem_z": 0.747,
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
        "coat_hem_z": 0.709,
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
        "coat_hem_z": 0.795,
        "pack_size": (0.27, 0.16, 0.36),
        "has_scarf_tail": False,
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
        export_glb(spec["rel_path"], max_tris=2499, with_animations=True)
    print("=== Characters complete! ===")


if __name__ == "__main__":
    main()
