"""Build only the three original Beiling infected characters.

Blender --background --factory-startup --python tools/blender/generate_infected.py
The shared resident generator supplies skinning, foot plants, and the
stair/ladder-compatible skeleton. No existing resident is re-exported.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from generate_characters import (
    SkinnedCharBuilder, build_all_animations, build_limbs, build_outerwear,
    create_armature, locomotion, plant_foot, sculpt_head,
)
from common_utils import export_glb, get_material, reset_scene

# Width through shoulders, jacket length, cloth and surviving trim.
WORKERS = {
    "listener": (1.02, .622, (.26, .33, .32), (.84, .67, .40)),
    "runner": (.89, .804, (.52, .25, .20), (.87, .39, .21)),
    "heavy": (1.20, .723, (.27, .23, .22), (.76, .47, .23)),
}


def weathered_coat(cb, style, width, hem, coat, lining, tape, dark):
    spec = dict(body_width=width, coat_hem_z=hem, head_style="bare", has_scarf_tail=False)
    build_outerwear(cb, spec, coat, lining, tape, dark)
    # Pull the hem unevenly on the two sides. Keep the first two rings
    # together so the binding stays attached when the wearer climbs.
    for vert in cb.bm.verts:
        x, y, z = vert.co
        if z < hem + .07:
            vert.co.z -= .027 + .043 * math.sin(39*x + 27*y) + .017 * math.cos(19*y)
    if style == "listener":
        # Unfastened tails of a torn muffler. Its tips catch on the coat.
        for s in (-1, 1):
            cb.loft([(945+76*s, -66*s, -147, 4, 5), (1118+15*s, -87*s, -119, 26, 10, -24),
                     (1283, -72*s, -154, 25, 9, 19), (1461, -29*s, -107, 38, 22)],
                    5, tape, lambda i, *_: ["Spine", "Spine", "Spine1", "Spine1"][i],
                    bands={2: lining}, caps=False)
    elif style == "heavy":
        for z, r, d, bone in [(1090, 213, 134, "Spine"), (1230, 228, 144, "Spine1")]:
            cb.loft([(z, 0, 0, r, d, 11), (z+20, 0, 0, r+1, d+1, 10),
                     (z+43, 0, 0, r, d, 10)], 10, tape, bone, bands={2: dark}, caps=False)
    else:
        # Frayed diagonal stripe on a short factory sports jacket.
        for s in (-1, 1):
            cb.loft([(971, s*140, -57, 27, 19), (1120, s*137, -36, 27, 31),
                     (1334, s*124, -70, 31, 19), (1434, s*101, -75, 30, 30)],
                    5, tape, lambda i, *_: ["Hips", "Spine", "Spine1", "Spine1"][i])


def face(cb, style, skin, hair, tape, dark):
    sculpt_head(cb, "bare", skin, hair, dark, tape, dark)
    socket = get_material("Char_Shadows", (.21, .19, .19))
    rim = get_material("Char_Lip", (.24, .12, .10))
    eye = get_material("Ember_Glow_Eye", (1, .65, .22), emission=(1, .38, .10))
    for s in (-1, 1):
        cb.loft([(1593, 45*s, -78, 14, 14, -7*s), (1613, 47*s, -82, 29, 24),
                 (1628, 44*s, -81, 26, 21, 8*s)], 6, socket, "Head")
        cb.loft([(1607, 56*s, -99, 8, 4), (1613, 55*s, -101, 15, 11),
                 (1619, 51*s, -100, 9, 7, 5*s)], 6, eye, "Head")
        # Angular hollows below the cheekbone.
        cb.loft([(1544, 42*s, -63, 11, 18), (1575, 61*s, -54, 10, 25, -13*s)],
                5, socket, "Head")
    cb.loft([(1530, 4, -99, 20, 7), (1541, 1, -99, 32, 11, 5),
             (1558, 0, -98, 38, 12, -3), (1562, 0, -99, 23, 11, 6)],
            7, rim, "Head", bands={2: dark})
    if style == "heavy":
        # Dented orange hard hat and an unlit, off-centre lamp bracket.
        cb.loft([(1636, 1, -12, 109, 151, -8), (1654, 1, -15, 108, 155, -6),
                 (1664, 0, 3, 103, 120, -7), (1738, -6, 12, 94, 106, 14),
                 (1784, -14, 9, 54, 56, -8)], 12, tape, "Head", bands={1: dark})
        cb.loft([(1658, -17, -122, 32, 34), (1718, -17, -117, 32, 38)], 6, dark, "Head")
    elif style == "listener":
        # A high wool hood with one ear flap hanging lower than the other.
        cb.loft([(1469, -8, 77, 109, 74), (1598, -9, 66, 128, 117, 26),
                 (1700, -2, 26, 123, 146, -8), (1781, 0, 36, 107, 121, -18),
                 (1813, -17, 68, 55, 60)], 11, hair, "Head", bands={1: dark})
        for s in (-1, 1):
            cb.loft([(1509+44*s, 96*s, 6, 19, 33), (1602, 93*s, 4, 33, 66, 20),
                     (1712, 83*s, 0, 29, 67)], 6, hair, "Head", bands={1: dark})
    else:
        for i in range(7):
            x = (i-3) * 20
            y = -48 + (i*31 % 83)
            cb.loft([(1690, x, y, 35, 44), (1740, x-19, y+18, 21, 31),
                     (1776+(17*i) % 43, x-23, y+46, 3, 4)], 5, hair, "Head")


def mesh(arm, style):
    width, hem, cloth, edge = WORKERS[style]
    cb = SkinnedCharBuilder("County_" + style)
    coat = get_material("Char_Coat", cloth)
    tape = get_material("Char_Accent", edge)
    lining = get_material("Char_Lining", (.25, .22, .19))
    pants = get_material("Char_Pants", (.17, .19, .20))
    dark = get_material("Char_Boots", (.087, .079, .084))
    skin = get_material("Char_Skin", (.57, .58, .51))
    hair = get_material("Char_Hair", (.19, .19, .16) if style == "listener" else (.105, .09, .08))
    weathered_coat(cb, style, width, hem, coat, lining, tape, dark)
    face(cb, style, skin, hair, tape, dark)
    for side, s in (("Left", 1), ("Right", -1)):
        build_limbs(cb, side, s, width, coat, pants, dark, skin, tape)
        # Loose fastener and a torn tag on the right cuff.
        if s < 0:
            x = -230*(.5 + .5*width)
            cb.loft([(793, x-36, 29, 6, 6), (893, x-38, 9, 17, 14),
                     (970, x-32, 1, 16, 28)], 5, tape, side+"LowerArm")
    cb.finalize_skinned_mesh(arm)


def clips(style):
    slant = {"listener": .36, "runner": .44, "heavy": .30}[style]
    elbow = {"listener": .76, "runner": .50, "heavy": .66}[style]

    def gait(t, run):
        pose, root = locomotion(t, run)
        wave = math.tau*t
        # Keep the existing planted-foot solution. One shoulder sags
        # between footfalls, while the other leads the next reach.
        for name, add in [("Spine", .41), ("Spine1", .59), ("Head", -.75)]:
            pitch, yaw, roll = pose[name]
            pose[name] = (pitch + slant*add, yaw, roll + .071*math.cos(wave-.25))
        pose["Neck"] = (-.12, .12*math.cos(wave+.2), -.12)
        for side, sign in (("Left", 1), ("Right", -1)):
            lead = .83 if sign > 0 else .26
            swing = .36*sign*math.cos(wave-.19)
            pose[side+"UpperArm"] = (lead-swing+(.43 if run else 0), sign*.09, sign*.13)
            pose[side+"LowerArm"] = (elbow+.17*math.sin(wave-.51), 0, 0)
            pose[side+"Hand"] = (-.46+.15*math.cos(wave-.64), sign*.05, .05)
        return pose, root

    def grounded(t, motion):
        wave = t * math.tau
        breathe = math.sin(wave)
        sway = math.cos(wave)
        turn = .10*sway
        lean = slant + .048*breathe
        height = .852 - .009*breathe
        reach = 0
        hip = 0
        tip = .14
        if motion == "listen":
            turn = .44*math.sin(wave-.32)
            tip = .30 + .11*sway
            lean -= .12*sway
        if motion == "stagger":
            lean = .66 + .13*breathe
            turn = -.09 + .15*breathe
            height = .755+.017*sway
            tip = .04
        if motion in ("strike", "lunge"):
            # Contact at 62% of the clip, with anticipation and recoil.
            load = math.sin(math.pi*min(t/.50, 1))
            reach = math.sin(math.pi*max(0, min((t-.29)/.66, 1)))**2
            hip = .079*reach-.055*load
            height = .826-.072*load+.004*reach
            lean = slant - .18*load + .23*reach
            turn = .26*load - .10*reach
        if motion == "ready":
            lean = slant-.16
            height -= .038
            tip = .10
        pose = {
            "Hips": (.068, 0, 0),
            "Spine": (.48*lean, .3*turn, .06*breathe),
            "Spine1": (.52*lean, .45*turn, -.06),
            "Neck": (-.16+.02*sway, .14*turn, -.08),
            "Head": (-.37*lean, .68*turn, tip+.04*sway),
        }
        for side, sign in (("Left", 1), ("Right", -1)):
            plant_foot(pose, side, height, .145*sign-hip)
            lift = (.59 if sign == 1 else .16)+.06*breathe
            flex = elbow + .07*sway
            if motion == "listen" and sign > 0:
                lift = .98 + .07*sway
                flex = 1.53 + .21*breathe
            elif motion == "stagger":
                lift, flex = .26-.18*breathe, .39
            elif motion == "ready":
                lift, flex = .96+.14*sign, .68
            elif motion in ("strike", "lunge"):
                lift = .96 + .27*reach + sign*.11
                flex = (1.37 if motion == "strike" else .84) - .61*reach
            pose[side+"UpperArm"] = (lift, .08*sign, sign*.15)
            pose[side+"LowerArm"] = (flex, 0, 0)
            pose[side+"Hand"] = (-.42+.35*reach, 0, sign*.1)
        return pose, (.008*sway, height-.9, hip)

    def bite(t):
        # The game samples this clip on its simulation clock. The shoulders
        # draw back first. The hands reach the sleeve before the head dips.
        # Contact is at 0.64 s, with 0.26 s left to recover.
        sec = .9 * t
        def ease(a, b):
            u = max(0, min(1, (sec - a) / (b - a)))
            return u*u*(3-2*u)
        load = ease(0, .31) - ease(.34, .57)
        grip = ease(.27, .54) - ease(.7, .89)
        snap = ease(.405, .636) - ease(.673, .9)
        recoil = math.sin(math.pi*ease(.66, .9))
        height = .814 - .093*load - .022*snap
        hip = -.079*load + .156*snap
        pitch = slant - .16 - .16*load + (1.04-slant)*snap
        tilt = {"listener": -.14, "runner": .105, "heavy": -.065}[style]
        pose = {
            "Hips": (.068 + .16*snap, 0, 0),
            "Spine": (.48*pitch, -.11*load, .028*grip),
            "Spine1": (.52*pitch, -.12*load + .08*snap, -.06),
            "Neck": (-.14 - .2*grip + .21*snap, .11*load, -.08),
            "Head": (-.37*(slant-.16) - .22*load - .10*snap - .39*recoil,
                     .14*load - .11*snap, .14 + tilt*grip),
        }
        for side, sign in (("Left", 1), ("Right", -1)):
            plant_foot(pose, side, height, .145*sign-hip)
            # Keep the forearms up against the sleeve as the spine pitches.
            lift = .96 + .14*sign - .39*load + .40*grip + .46*snap
            bend = .68 + .38*load - .44*grip + .60*snap
            pose[side+"UpperArm"] = (lift, .08*sign, sign*(.15+.14*load-.25*grip))
            pose[side+"LowerArm"] = (bend, .14*sign*grip, 0)
            pose[side+"Hand"] = (-.42+.52*grip, 0, sign*.1)
        return pose, (.008, height-.90, hip)

    return {
        "Idle": (54, lambda t: grounded(t, "idle"), True),
        "Walk": (30, lambda t: gait(t, False), True),
        "Run": (20, lambda t: gait(t, True), True),
        "Listen": (48, lambda t: grounded(t, "listen"), True),
        "Brace": (24, lambda t: grounded(t, "ready"), True),
        "Batter": (21, lambda t: grounded(t, "strike"), False),
        "Bite": (27, bite, False),
        "Attack": (18, lambda t: grounded(t, "lunge"), False),
        "Stagger": (30, lambda t: grounded(t, "stagger"), True),
    }


if __name__ == "__main__":
    for kind in WORKERS:
        reset_scene()
        skeleton = create_armature("Armature")
        mesh(skeleton, kind)
        build_all_animations(skeleton, clips(kind))
        export_glb("characters/infected_" + kind + ".glb", max_tris=2499, with_animations=True)
