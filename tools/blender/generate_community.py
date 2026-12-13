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


def planter():
    m, p = begin("WindowGarden")
    for x in (-.594, .594):
        for y in (-.205, .205):
            m.add_box((.057, .062, 1.59), (x, y, .795), mat=p["green"])
        m.add_box((.066, .514, .084), (x, 0, 1.62), mat=p["green"])
    for z in (.42, 1.07):
        m.add_box((1.31, .529, .062), (0, 0, z-.081), mat=p["metal_iron"])
        for x in (-.29, .29):
            m.add_tapered_box((.473,.342), (.554,.411), .21, (x, 0, z+.048), mat=p["wood_plank"])
            m.add_box((.566, .43, .044), (x, 0, z+.146), mat=p["metal_rust"])
            m.add_box((.534, .398, .024), (x, 0, z+.17), mat=p["wood_dark"])
            m.add_box((.136, .022, .073), (x+.155, -.216, z+.062), mat=p["med_white"])
    m.add_box((1.33, .434, .075), (0, 0, 1.633), mat=p["metal_steel"])
    for z in (1.536, .906):
        m.add_cylinder(.032, .032, 1.134, 8, (0,-.13,z), (0, math.pi/2, 0), mat=p["med_white"])
    save(m, "planter")

    m, p = begin("Greens")
    for tray in (-.29, .29):
        for x in (-.164, 0, .153):
            for y in (-1, 1):
                for direction in (-1, 1):
                    m.add_ico(1, pos=(tray+x+direction*.041, .088*y, .1 + .021*y),
                              scale=(.061,.072,.154), rot=(.42*y,.54*direction,.42*x),
                              mat=p["green" if direction*y < 0 else "ochre"])
    save(m, "leaves")


def crock():
    m, p = begin("CabbageVat")
    for radius, top, z, height in ((.302,.46,.028,.43), (.46,.443,.458,.271),
                                   (.443,.389,.729,.196), (.406,.413,.925,.065)):
        m.add_cylinder(radius, top, height, 14, (0,0,z+height/2), mat=p["wood_dark"])
    for z, r in [(.171, .364), (.63, .458), (.71, .452), (.935, .422)]:
        m.add_cylinder(r, r, .032, 14, (0,0,z), mat=p["metal_brass"])
    m.add_cylinder(.377, .377, .04, 14, (0,0,1), mat=p["wood_plank"])
    m.add_box((.665,.135,.051), (0,0,1.032), rot=(0,0,.15), mat=p["wood_worn"])
    m.add_ico(.192, pos=(0,-.021,1.127), scale=(1,.748,.53), mat=p["sill"])
    m.add_box((.245,.017,.245), (0,-.458,.463), rot=(0,.785,0), mat=p["red"])
    m.add_box((.146,.019,.125), (0,-.461,.467), mat=p["metal_dark"])
    save(m, "crock")


def reading():
    m, p = begin("NewspaperCorner")
    for x in (-.604, .604):
        m.add_box((.072,.381,1.625), (x,.11,.818), mat=p["wood_warm"])
    m.add_box((1.18,.055,1.58), (0,.257,.826), mat=p["wood_dark"])
    for z in (.149,.734,1.164,1.612):
        m.add_box((1.32,.412,.07), (0,.104,z), mat=p["wood_plank"])
    for row, z in enumerate((.77, 1.202)):
        for i, color in enumerate(("green","red","sill","blue","sill","ochre","green","red","sky")):
            x = -.514 + .116*i
            h = .263 + .034*((row+i)%3)
            m.add_box((.084,.226,h), (x,.015,z+h*.5), rot=(0,-.28 if i == 8 else 0,0),
                      mat=p[color])
            m.add_box((.078,.026,.023), (x,-.108,z+.084), mat=p["med_white"])
    m.add_box((.56,.451,.065), (-.121,-.313,.428), mat=p["green"])
    for x in (-.34,.09):
        for y in (-.48,-.131):
            m.add_box((.046,.052,.424), (x,y,.214), mat=p["wood_warm"])
    for i in range(3):
        m.add_box((.331,.239,.061), (.361,-.134,.794+.064*i), rot=(0,0,.17*i), mat=p["sill"])
    save(m, "reading")


if __name__ == "__main__":
    sewing()
    salvage()
    planter()
    crock()
    reading()
