"""Workshop machinery and community equipment for the Beiling apartment block."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_utils import export_glb
from generate_beiling import begin


def save(model, name):
    model.finalize_object()
    export_glb("facilities/" + name + ".glb", max_tris=799)


def table(m, p, frame):
    m.add_box((1.38, .67, .068), (0, 0, .83), mat=p["wood_warm"])
    m.add_box((1.4, .026, .04), (0, -.34, .83), mat=p["sill"])
    for side in (-1, 1):
        x = .53 * side
        for y in (-.24, .24):
            m.add_box((.068, .065, .81), (x, y, .411), rot=(-y*.47, 0, 0), mat=p[frame])
        m.add_box((.073, .62, .055), (x, 0, .042), mat=p[frame])
        m.add_box((.134, .36, .14), (x, -.106, .732), mat=p["wood_plank"])
    m.add_box((1.12, .048, .083), (0, .204, .28), mat=p[frame])


def sewing():
    m, p = begin("Treadle")
    table(m, p, "metal_iron")
    # Cast iron pedal, crank, v-belt and brass-edged balance wheel.
    for xx in range(-3, 4):
        m.add_box((.042, .32, .028), (xx*.063, -.104, .132), rot=(.31, 0, 0), mat=p["metal_iron"])
    m.add_cylinder(.021, .021, 1.06, 6, (0, -.105, .132), (0, math.pi/2, 0), mat=p["metal_steel"])
    for x, radius, z in ((.391, .204, .385), (.391, .158, 1.191)):
        m.add_cylinder(radius, radius, .043, 12, (x, 0, z), (0, math.pi/2, 0), mat=p["metal_brass"])
        for a in (0, math.pi/3, 2*math.pi/3):
            m.add_box((.067, .025, 2*radius-.012), (x, 0, z), rot=(a, 0, 0), mat=p["metal_iron"])
    for y in (-.177, .177):
        m.add_box((.021, .02, .81), (.39, y, .79), rot=(y*.32, 0, 0), mat=p["fabric_sack"])
    m.add_box((.746, .37, .038), (-.054, 0, .885), mat=p["metal_dark"])
    m.add_tapered_box((.224,.218), (.143,.137), .362, (.219, 0, 1.06), mat=p["metal_iron"])
    m.add_box((.61, .15, .136), (-.017, 0, 1.198), mat=p["metal_iron"])
    m.add_box((.55, .015, .017), (-.024, -.079, 1.22), mat=p["metal_brass"])
    m.add_cylinder(.076, .097, .214, 8, (-.29, 0, 1.15), mat=p["metal_dark"])
    m.add_box((.02, .02, .152), (-.29, 0, .978), mat=p["metal_steel"])
    m.add_cylinder(.052, .052, .115, 7, (.16, -.01, 1.323), mat=p["red"])
    m.add_box((.34,.44,.027), (-.295,-.128,.926), mat=p["sky"])
    m.add_box((.344,.036,.43), (-.295,-.36,.716), rot=(.04,0,0), mat=p["sky"])
    for z in (.52, .567):
        m.add_box((.351,.01,.014), (-.295,-.386,z), mat=p["med_white"])
    save(m, "sewing")


def salvage():
    m, p = begin("PartsBench")
    table(m, p, "green")
    m.add_box((1.275, .073, .58), (0, .254, 1.163), mat=p["blue"])
    m.add_box((1.324, .215, .044), (0, .189, 1.473), mat=p["green"])
    for ix in range(4):
        x = -.45 + ix*.30
        for row in range(2):
            z = 1.041 + row*.275
            m.add_box((.26, .188, .145), (x, .14, z), mat=p["sky" if (ix+row)%3 else "ochre"])
            m.add_box((.114, .017, .057), (x, .043, z+.015), mat=p["med_white"])
    for z in (.173, .246):
        m.add_box((.724, .443, .073), (-.107, 0, z), mat=p["metal_iron"])
    m.add_box((.297,.278,.193), (-.41,-.159,.959), mat=p["green"])
    m.add_cylinder(.116,.116,.343,8, (-.408,-.155,1.172), (0,math.pi/2,0), mat=p["metal_iron"])
    m.add_cylinder(.166,.166,.045,12, (-.197,-.155,1.173), (0,math.pi/2,0), mat=p["metal_steel"])
    for i in range(3):
        m.add_cylinder(.129, .129, .061, 8, (.361, -.114, .898+i*.064), mat=p["metal_brass" if i == 1 else "metal_rust"])
    m.add_box((.444,.141,.063), (.333,-.209,1.09), rot=(.08,0,.24), mat=p["sill"])
    save(m, "salvage")


if __name__ == "__main__":
    sewing()
    salvage()
