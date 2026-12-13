"""Purpose-built furnishings for the industrial district, Blender Z-up metres."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_utils import export_glb
from generate_beiling import begin

FACE = (math.pi/2, 0, 0)


def save(m, name):
    m.finalize_object()
    export_glb("county/" + name + ".glb", max_tris=799)


def boiler():
    m, p = begin("Boiler")
    m.add_box((1.68, .76, .28), (0, 0, .14), mat=p["concrete_grey"])
    m.add_cylinder(.786,.786,.69,14,(0,0,1.126),FACE,mat=p["green"])
    for radius, y, metal in ((.814,-.34,"metal_rust"), (.729,-.405,"metal_iron"), (.516,-.46,"metal_dark")):
        m.add_cylinder(radius,radius,.12,14,(0,y,1.126),FACE,mat=p[metal])
    for a in range(8):
        phi = math.pi*a/4
        m.add_cylinder(.053,.053,.066,5,(.626*math.cos(phi),-.476,1.126+.626*math.sin(phi)),FACE,mat=p["sill"])
    m.add_box((.874,.08,.386), (0,-.55,1.026), mat=p["metal_rust"])
    for i in range(4):
        m.add_box((.106,.044,.295), (-.284+.186*i,-.61,1.026), mat=p["metal_dark"])
    for x, radius, color in ((-.343,.145,"metal_rust"), (.341,.104,"metal_steel")):
        m.add_cylinder(radius,radius,.963,8,(x,.004,2.296),mat=p[color])
        for z in (1.9,2.627):
            m.add_cylinder(radius+.043,radius+.043,.072,8,(x,.004,z),mat=p["metal_iron"])
    m.add_box((.154,.197,.367), (0,-.189,2.017), mat=p["metal_iron"])
    m.add_cylinder(.184,.184,.13,10,(0,-.264,2.198),FACE,mat=p["sill"])
    m.add_box((.028,.024,.136), (-.036,-.344,2.24), rot=(0,-.64,0), mat=p["metal_dark"])
    save(m, "boiler")


def meter_case():
    m, p = begin("RelayPanel")
    m.add_box((1.235,.532,1.827), (0,0,.927), mat=p["green"])
    m.add_box((1.226,.073,.644), (0,-.271,1.426), mat=p["blue"])
    for x in (-.368, 0,.368):
        m.add_cylinder(.144,.144,.091,10,(x,-.324,1.514),FACE,mat=p["sill"])
        m.add_box((.027,.025,.104), (x-.017,-.38,1.538), rot=(0,.7-2*x,0), mat=p["metal_dark"])
        for i in range(4):
            m.add_box((.211,.028,.043), (x,-.28,.335+i*.088), mat=p["metal_iron"])
        for offset, color in ((-.074,"red"),(.074,"ochre")):
            m.add_cylinder(.044,.044,.07,6,(x+offset,-.325,1.238),FACE,mat=p[color])
    for side in [-1,1]:
        m.add_box((.492,.072,.073), (.284*side,-.287,.869), mat=p["metal_steel"])
    save(m, "parts_wall")


def clock():
    m, p = begin("TimeClock")
    m.add_box((.69,.456,1.31), (0,0,.682), mat=p["wood_warm"])
    for i in range(7):
        m.add_box((.573,.056,.054), (0,-.225,.286+i*.123), mat=p["sill"])
    m.add_cylinder(.32,.32,.16,14,(0,0,1.74),FACE,mat=p["metal_dark"])
    m.add_cylinder(.267,.267,.065,14,(0,-.083,1.74),FACE,mat=p["med_white"])
    for i in range(12):
        a = i*math.pi/6
        m.add_box((.025,.02,.054), (.223*math.sin(a),-.124,1.74+.223*math.cos(a)),
                  rot=(0,a,0), mat=p["metal_iron"])
    m.add_box((.025,.021,.244), (.083,-.137,1.672), rot=(0,-.91,0), mat=p["metal_dark"])
    m.add_box((.024,.022,.177), (-.045,-.139,1.805), rot=(0,-.587,0), mat=p["red"])
    save(m, "clock")


def canteen():
    m, p = begin("CanteenTable")
    for x in (-.83,.83):
        m.add_box((.087,.084,.82), (x,0,.414), mat=p["metal_iron"])
        m.add_box((.09,1.34,.066), (x,0,.19), mat=p["metal_iron"])
        for side in (-1,1):
            m.add_box((.086,.082,.447), (x,.579*side,.23), mat=p["metal_iron"])
    for y in (-.575,.575):
        m.add_box((2.044,.251,.072), (0,y,.454), mat=p["green"])
    m.add_box((2.043,.755,.087), (0,0,.823), mat=p["med_white"])
    for x,y in ((-.683,-.13),(-.247,.08),(.355,-.063)):
        m.add_cylinder(.09,.137,.103,9,(x,y,.921),mat=p["sill"])
        m.add_cylinder(.116,.116,.017,9,(x,y,.975),mat=p["metal_iron"])
        for yy in (y-.17, y-.205):
            m.add_box((.277,.016,.021), (x,yy,.882), rot=(0,0,.12), mat=p["wood_dark"])
    m.add_cylinder(.097,.111,.38,9,(.699,.055,1.055),mat=p["red"])
    m.add_cylinder(.068,.073,.116,9,(.699,.055,1.298),mat=p["metal_brass"])
    save(m, "canteen_table")

    m, p = begin("TicketCounter")
    m.add_box((3.07,.744,.895), (0,0,.453), mat=p["green"])
    for i in range(12):
        m.add_box((.228,.045,.716), (-1.372+i*.249,-.365,.431),mat=p["sky"])
    m.add_box((3.24,.815,.098), (0,0,.917), mat=p["med_white"])
    for x in (-1.43, 0, 1.43):
        m.add_box((.071,.087,.978), (x,.06,1.404), mat=p["metal_steel"])
    m.add_box((3.04,.197,.072), (0,.057,1.937), mat=p["metal_steel"])
    for x in (-1.06,-.41,.41,1.06):
        m.add_tapered_box((.47,.40),(.605,.51),.137,(x,-.033,1.038),mat=p["metal_iron"])
        m.add_box((.58,.5,.04), (x,-.033,1.11), mat=p["metal_steel"])
        m.add_box((.105,.078,.061), (x,-.033,1.15), mat=p["metal_dark"])
    save(m, "serving_window")

    m, p = begin("GrainSacks")
    for i in range(3):
        for j in range(3-i):
            x = -.706+.724*j+.35*i
            m.add_ico(1, 2, (x,0,.224+.391*i), scale=(.453,.365,.278), rot=(0,.08*j,.194*i), mat=p["fabric_sack"])
            m.add_box((.25,.032,.149), (x,-.343,.224+.391*i), mat=p["sill"])
            m.add_box((.176,.032,.037), (x,-.359,.254+.391*i), mat=p["red"])
    save(m, "flour_sacks")


if __name__ == "__main__":
    boiler()
    meter_case()
    clock()
    canteen()
