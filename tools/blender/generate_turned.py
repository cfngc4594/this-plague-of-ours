"""Export only the former residents, retaining their own clothes and rig.

Blender --background --factory-startup --python tools/blender/generate_turned.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_utils import export_glb, get_material, reset_scene
from generate_characters import (
    CHARACTER_SPECS, SkinnedCharBuilder, add_layers, build_all_animations,
    build_limbs, build_outerwear, build_pack, create_armature, plant_foot,
    sculpt_head,
)
from generate_infected import clips

ROLES = {"pavle": "runner", "katia": "listener", "bruno": "heavy"}


def mesh(arm, spec):
    cb = SkinnedCharBuilder("Turned" + spec["mesh_name"].removeprefix("Survivor"))
    coat = get_material("Char_Coat", spec["coat_color"])
    edge = get_material("Char_Accent", spec["accent_color"])
    lining = get_material("Char_Lining", tuple(.78*c+.04 for c in spec["coat_color"]))
    hair = get_material("Char_Hair", spec["hair_color"])
    canvas = get_material("Char_Gear", spec.get("gear_color", (.18, .16, .14)))
    hat = get_material("Char_Hat", spec.get("hat_color", (.15, .15, .16)))
    pants = get_material("Char_Pants", (.18, .17, .16))
    boots = get_material("Char_Boots", (.09, .08, .08))
    skin = get_material("Char_Skin", (.61, .65, .58))
    stain = get_material("Char_Rust", (.34, .115, .075))
    bruise = get_material("Char_Shadow", (.20, .175, .18))
    eye = get_material("Ember_Glow_Eye", (1, .66, .26), emission=(1, .38, .10))
    style = spec["head_style"]
    build_outerwear(cb, spec, coat, lining, edge, boots)
    for vertex in cb.bm.verts:
        x, y, z = vertex.co
        if z < spec["coat_hem_z"] + .065:
            vertex.co.z -= .023 + .024*math.cos(36*x+21*y) + .016*math.sin(35*y)
    sculpt_head(cb, style, skin, hair, hat, edge, boots)
    add_layers(cb, spec, coat, lining, boots, hair, canvas)
    for side, s in (("Left", 1), ("Right", -1)):
        build_limbs(cb, side, s, spec["body_width"], coat, pants, boots,
                    skin, edge if style == "rider" else None)
        cb.loft([(1588, 52*s, -74, 23, 12, -7*s), (1622, 48*s, -87, 30, 22, s*8)],
                5, bruise, "Head", caps=False)
        cb.loft([(1606, 53*s, -102, 10, 7), (1618, 55*s, -102, 15, 11, 3*s)],
                4, eye, "Head", caps=False)
    # The dark lower lip and the loose, fraying right sleeve remain readable
    # in profile, even when the rider's helmet throws the eyes into shadow.
    cb.loft([(1540, 0, -95, 27, 12), (1559, 0, -98, 25, 14, -6)],
            5, bruise, "Head", caps=False)
    x = -227*(.5 + .5*spec["body_width"])
    cb.loft([(815, x-37, 25, 5, 4), (905, x-45, 19, 13, 22, -17),
             (997, x-39, 4, 22, 37, 12)], 5, stain, "RightLowerArm", caps=False)
    rust = cb.materials.index(stain)
    for face in cb.bm.faces:
        if cb.materials[face.material_index] not in (coat, lining, edge):
            continue
        x, y, z = face.calc_center_median()
        if (x < -.175 and z < 1.06) or (x > .15 and 1.28 < z < 1.37 and y < .01):
            face.material_index = rust
    build_pack(arm, spec, canvas, lining, boots, edge)
    cb.finalize_skinned_mesh(arm)


def ease(t, start, end):
    t = min(1, max(0, (t - start) / (end - start)))
    return t*t*(3-2*t)


def transition(kind, idle):
    # 96 frames. Catch a breath, buckle at the knees, hang still, listen
    # and finally rise. Each foot keeps its anchor as the pelvis shifts.
    def pose_at(t):
        fold = ease(t, .11, .335)
        rise = ease(t, .52, .94)
        down = fold - rise
        stiff = math.sin(math.pi*ease(t, .015, .16))
        jerk = math.sin(math.pi*ease(t, .426, .515))
        glance = math.sin(math.pi*ease(t, .45, .84))
        hand = ease(t, .50, .72) - ease(t, .82, 1)
        angle = {"listener": .40, "runner": -.29, "heavy": .23}[kind]
        height = .867 - .408*down + .019*stiff + .023*jerk
        offset = -.128*down - .018*stiff + .012*hand
        pitch = .13 + .90*down - .22*stiff + .08*jerk
        pose = {
            "Hips": (.052 + .17*down, 0, 0),
            "Spine": (.46*pitch, -.09*stiff, -.044*down),
            "Spine1": (.54*pitch, .09*jerk, .11*down),
            "Neck": (.11*down - .37*glance, .26*angle*glance, -.31*jerk),
            "Head": (-.075 + .30*down - .77*glance - .21*jerk,
                     angle*glance + .15*stiff, .19*down - .24*glance),
        }
        for side, s in (("Left", 1), ("Right", -1)):
            plant_foot(pose, side, height, .145*s - offset)
            lift = .11 + .57*stiff + 1.10*down + (.94 if s > 0 else .18)*hand
            bend = .28 + (.68 if s > 0 else 1.12)*stiff + .31*down + .25*jerk
            pose[side+"UpperArm"] = (lift, s*.12*stiff, s*(.045 + .28*down))
            pose[side+"LowerArm"] = (bend, .03*s, 0)
            pose[side+"Hand"] = (-.48*down - .36*hand, 0, .07*s)
        root = (.009*down, height - .90, offset)
        # Match the listening stance exactly at the handoff to locomotion.
        target, origin = idle(0)
        weight = ease(t, .76, 1)
        def mix(u, v):
            return tuple(a+(b-a)*weight for a, b in zip(u, v))
        neutral = (0, 0, 0)
        return ({key: mix(pose.get(key, neutral), target.get(key, neutral))
                 for key in pose.keys() | target.keys()}, mix(root, origin))

    return pose_at


if __name__ == "__main__":
    for resident, role in ROLES.items():
        reset_scene()
        skeleton = create_armature("Armature")
        spec = next(s for s in CHARACTER_SPECS if s["rel_path"].endswith("survivor_" + resident + ".glb"))
        mesh(skeleton, spec)
        motion = clips(role)
        motion["Turn"] = (96, transition(role, motion["Idle"][1]), False)
        build_all_animations(skeleton, motion)
        export_glb("characters/turned_" + resident + ".glb", max_tris=2499, with_animations=True)
