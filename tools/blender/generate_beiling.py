"""Compact, reusable 1950s factory housing and street props. Dimensions in metres."""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_utils import MeshBuilder, export_glb, get_material, palette, reset_scene


def begin(name):
    reset_scene()
    p = palette()
    p.update(
        render=get_material("Plaster_Lime", (.73, .68, .57)),
        sill=get_material("Concrete_Sill", (.55, .54, .49)),
        green=get_material("Metal_Green", (.19, .36, .32)),
        blue=get_material("Metal_Blue", (.16, .31, .42)),
        red=get_material("Fabric_Couplet", (.76, .16, .09)),
        ochre=get_material("Metal_Mustard", (.9, .54, .08)),
        pane=get_material("Metal_Pane", (.18, .22, .26)),
        sky=get_material("Metal_Sky", (.38, .45, .49)),
    )
    return MeshBuilder(name), p


def finish(model, filename):
    model.finalize_object()
    export_glb("architecture/" + filename + ".glb", max_tris=799)


def apartment(enclosed):
    m, p = begin("EnclosedBalcony" if enclosed else "WalkupBay")
    m.add_box((3.10, 3, 3.20), (0, 1.50, 1.60), mat=p["render"])
    m.add_box((3.13, .20, .17), (0, -.045, .073), mat=p["sill"])
    rng = random.Random(52 if enclosed else 39)
    # Spots of exposed red brick below the flaking lime render.
    for row, count in enumerate([2, 3, 1]):
        for col in range(count):
            m.add_box((.24, .018, .083), (1.30 - col*.252 - (row % 2)*.12, -.012, .34 + row*.098),
                      mat=rng.choice([p["brick_rubble"], p["metal_rust"]]))
    # The window pocket sits behind the sill and steel transoms.
    offset = .41 if enclosed else .02
    w = 2.65 if enclosed else 1.95
    x = 0 if enclosed else -.20
    count = 5 if enclosed else 3
    if enclosed:
        m.add_box((2.84, .53, .90), (0, -.22, .59), mat=p["green"])
        m.add_box((2.79, .48, 1.61), (0, -.20, 1.81), mat=p["metal_iron"])
        for index in range(5):
            m.add_box((.487, .028, .54), (-1.079 + index*.54, -.49, .57), mat=p["sill"])
    y = -.10 - offset
    m.add_box((w+.18, .13, 1.7), (x, y+.057, 1.83), mat=p["metal_dark"])
    for index in range(count):
        cx = x - w/2 + w*(index+.5)/count
        m.add_box((w/count-.05, .04, 1.54), (cx, y-.028, 1.83),
                  mat=p[("sky", "pane", "pane", "sky", "pane")[index]])
    for index in range(count+1):
        m.add_box((.057, .086, 1.65), (x - w/2 + index*w/count, y-.05, 1.83), mat=p["sill"])
    for z in [1.04, 2.23, 2.62]:
        m.add_box((w+.11, .12, .069), (x, y-.05, z), mat=p["sill"])
    m.add_box((w+.28, .37, .092), (x, y-.05, 1), mat=p["sill"])
    m.add_box((w+.24, .32, .043), (x, y-.07, 1.06), mat=p["snow_dust"])
    if enclosed:
        m.add_box((2.94, .78, .092), (0, -.34, 2.76), rot=(.12, 0, 0), mat=p["blue"])
        m.add_box((2.98, .75, .052), (0, -.34, 2.83), rot=(.12, 0, 0), mat=p["snow_dust"])
    else:
        # Window guards and a rusted outdoor condenser on angle iron.
        for n in range(9):
            m.add_box((.026, .026, 1.04), (x-.93+n*.232, y-.22, 1.51), mat=p["metal_iron"])
        m.add_box((w+.05, .04, .045), (x, y-.22, 2), mat=p["metal_iron"])
        m.add_box((.81, .39, .52), (.92, -.24, .645), mat=p["med_white"])
        m.add_cylinder(.19, .19, .045, 12, (.81, -.44, .65), (math.pi/2, 0, 0), mat=p["metal_iron"])
        for angle in (0, .78, 1.57, 2.35):
            m.add_box((.39, .018, .023), (.81, -.48, .65), rot=(0, angle, 0), mat=p["sill"])
        m.add_box((.97, .48, .059), (.92, -.24, .35), mat=p["metal_rust"])
        m.add_tube_path([(1.31, -.25, .56), (1.40, -.28, .50), (1.46, -.18, .64), (1.45, 0, .95)],
                        .03, 5, p["med_white"])
    finish(m, "balcony" if enclosed else "walkup")


def entrance():
    m, p = begin("UnitEntrance")
    m.add_box((3.1, 1.64, 3.20), (0, .82, 1.60), mat=p["render"])
    m.add_box((3.12, .06, 1.17), (0, -.03, .60), mat=p["green"])
    m.add_box((1.80, .19, 2.36), (.15, -.11, 1.18), mat=p["metal_dark"])
    for x in (-.26, .56):
        m.add_box((.785, .08, 2.22), (x, -.21, 1.11), mat=p["green"])
        m.add_box((.62, .07, .84), (x, -.244, .57), mat=p["metal_iron"])
        m.add_box((.64, .055, .92), (x, -.244, 1.61), mat=p["pane"])
        for j in range(4):
            m.add_box((.028, .035, .96), (x-.22+j*.15, -.295, 1.61), mat=p["metal_steel"])
        m.add_box((.044, .09, .30), (x+(.30 if x<0 else -.30), -.31, 1), mat=p["metal_steel"])
    for x in (-.89, 1.19):
        m.add_box((.19, .012, 1.74), (x, -.073, 1.35), rot=(0, x*.024, 0), mat=p["red"])
    m.add_box((2.65, 1.51, .19), (.15, -.73, 2.44), mat=p["sill"])
    m.add_box((2.70, 1.59, .07), (.15, -.74, 2.56), mat=p["snow_dust"])
    m.add_box((1.98, .78, .125), (.15, -.56, .064), mat=p["sill"])
    for i in range(7):
        m.add_box((.16, .014, .231), (-1.32 + .19*(i%2), -.08, 1.24+(i//2)*.181),
                  rot=(0, math.sin(i)*.18, 0), mat=p["fabric_mattress"] if i % 3 else p["paper_clutter"])
    finish(m, "unit_entrance")


def scooter():
    m, p = begin("Runner")
    # Step-through electric scooter, seen in profile from the street.
    for x in (-.57, .61):
        for r, w, segments, col in [(.238, .105, 16, "metal_dark"), (.166, .112, 12, "metal_steel"),
                                     (.128, .122, 9, "metal_iron"), (.046, .147, 6, "metal_steel")]:
            m.add_cylinder(r, r, w, segments, (x, 0, .245), (math.pi/2, 0, 0), mat=p[col])
    m.add_tube_path([(-.58, -.09, .245), (-.41, -.095, .34), (.20, -.09, .30),
                     (.42, -.02, .77), (.31, 0, 1.04)], .047, 6, p["metal_iron"])
    m.add_box((.46, .36, .096), (.06, 0, .278), mat=p["metal_dark"])
    m.add_tapered_box((.62, .30), (.46, .38), .29, (-.38, 0, .501), mat=p["blue"])
    m.add_box((.68, .39, .119), (-.34, 0, .702), mat=p["metal_dark"], bevel=.038)
    m.add_box((.45, .45, .061), (-.77, 0, .665), mat=p["metal_rust"])
    m.add_box((.48, .50, .42), (-.76, 0, .898), mat=p["ochre"])
    m.add_box((.51, .53, .067), (-.76, 0, 1.111), mat=p["metal_dark"])
    m.add_box((.488, .51, .046), (-.76, 0, .843), mat=p["med_white"])
    m.add_box((.14, .38, .54), (.34, 0, .62), rot=(0, .32, 0), mat=p["blue"])
    m.add_tube_path([(.604, -.063, .24), (.52, -.075, .56), (.37, 0, .91)], .03, 6, p["metal_steel"])
    m.add_box((.226, .31, .12), (.40, 0, .974), mat=p["med_white"])
    m.add_tube_path([(.22, -.32, 1), (.316, -.24, 1.05), (.36, 0, 1.04),
                     (.31, .24, 1.05), (.22, .32, 1)], .023, 5, p["metal_dark"])
    m.add_tube_path([(.33, -.23, 1.03), (.39, -.27, 1.20), (.34, -.31, 1.27)], .012, 4, p["metal_dark"])
    m.add_ico(.06, 1, (.34, -.31, 1.27), (1, .5, .72), mat=p["metal_steel"])
    m.add_box((.036, .035, .33), (-.19, -.15, .15), rot=(.26, .28, 0), mat=p["metal_dark"])
    finish(m, "scooter")


def pipe_run():
    m, p = begin("HeatMain")
    for x in (-2.62, 2.62):
        m.add_box((.18, .37, 3.18), (x, 0, 1.59), mat=p["sill"])
        m.add_box((.26, 1.08, .17), (x, 0, 3.22), mat=p["sill"])
        m.add_box((.34, .57, .69), (x, 0, .33), mat=p["concrete_grey"])
    for y, z, r in ((-.22, 3.45, .142), (.21, 3.53, .206)):
        m.add_cylinder(r, r, 8.5, 9, (0, y, z), (0, math.pi/2, 0), mat=p["metal_rust"])
        m.add_box((8.5, r*1.32, .056), (0, y, z+r), mat=p["snow_dust"])
        for x in (-3.55, -1.62, .66, 2.88):
            m.add_cylinder(r+.029, r+.029, .071, 9, (x, y, z), (0, math.pi/2, 0), mat=p["metal_iron"])
    finish(m, "heat_main")


if __name__ == "__main__":
    apartment(False)
    apartment(True)
    entrance()
    scooter()
    pipe_run()
