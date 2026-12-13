"""Purpose-built furnishings for the industrial district, Blender Z-up metres."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_utils import MeshBuilder, export_glb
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


def cloth():
    m, p = begin("RollShelves")
    for x in (-.938,.938):
        for y in (-.263,.263):
            m.add_box((.062,.079,2.098), (x,y,1.049), mat=p["green"])
    for row in range(4):
        z = .099 + .597*row
        m.add_box((1.937, .654, .067), (0,0,z), mat=p["metal_iron"])
        if row == 3:
            continue
        for col in range(4):
            color = ("sky","fabric_sack","blue","red","fabric_mattress")[(col+row*3)%5]
            x = -.674+col*.445
            m.add_cylinder(.2,.2,.824,8,(x,-.026,z+.248),FACE,mat=p[color])
            m.add_cylinder(.068,.068,.064,6,(x,-.443,z+.248),FACE,mat=p["sill"])
    save(m, "rolls")
    m, p = begin("CottonBales")
    for i in range(4):
        x = -.54 if i%2 else .54
        h = .325 + (i//2)*.61
        m.add_tapered_box((1.04,.694), (.988,.631), .59, (x,0,h), mat=p["fabric_sack" if i%3 else "sill"])
        for dx in (-.29,.29):
            m.add_box((.063,.693,.603), (x+dx,0,h), mat=p["fabric_tarp"])
        m.add_box((.311,.029,.188), (x,-.344,h), mat=p["med_white"])
        m.add_box((.17,.013,.034), (x,-.369,h), mat=p["blue"])
    save(m, "bales")


def station():
    m, p = begin("Coach")
    m.add_box((6.52,1.975,1.769), (0,0,1.47), mat=p["sill"])
    m.add_tapered_box((6.746,2.202), (6.679,2.135), .819, (0,0,.937), mat=p["blue"])
    m.add_box((6.775,2.176,.106), (0,0,1.365), mat=p["ochre"])
    m.add_box((6.663,2.096,.142), (0,0,2.402), mat=p["med_white"])
    m.add_tapered_box((6.68,2.101), (6.21,1.984), .105, (0,0,2.536), mat=p["snow_dust"])
    for x in [-2.142,1.857]:
        m.add_cylinder(.462,.462,.382,12,(x,-1.061,.453),FACE,mat=p["metal_dark"])
        m.add_cylinder(.218,.218,.041,10,(x,-1.259,.453),FACE,mat=p["metal_steel"])
        m.add_cylinder(.104,.104,.047,8,(x,-1.28,.453),FACE,mat=p["metal_iron"])
    for col in range(7):
        x = -2.821 + col*.813
        m.add_box((.736,.084,.792), (x,-.996,1.876), mat=p["pane" if col%3 == 0 else "metal_dark"])
        m.add_box((.731,.094,.024), (x,-1.024,2.032), mat=p["sky"])
    for x in (2.678, 3.055):
        m.add_box((.343,.111,1.738), (x,-1.055,1.413), mat=p["metal_dark"])
        m.add_box((.284,.033,.815), (x,-1.119,1.844), mat=p["pane"])
    for x in [-3.2, 3.2]:
        m.add_box((.467,2.23,.152), (x,0,.538), mat=p["metal_iron"])
        m.add_box((.158,.033,.167), (x,-1.117,.948), mat=p["red" if x < 0 else "ochre"])
    for x in [-1.12,-.344,.437]:
        m.add_box((.741,.018,.539), (x,-1.101,.948), mat=p["green"])
        m.add_box((.119,.019,.043), (x,-1.115,1.117), mat=p["metal_steel"])
    save(m, "bus")

    m,p = begin("WaitingBench")
    m.add_box((2.092,.073,.079), (0,0,.349), mat=p["metal_steel"])
    for x in (-.741,.741):
        m.add_box((.076,.146,.413), (x,0,.21), mat=p["metal_iron"])
        m.add_box((.076,.557,.045), (x,0,.046), mat=p["metal_iron"])
    for x in (-.681,0,.681):
        m.add_box((.643,.544,.105), (x,0,.45), mat=p["blue"])
        m.add_box((.639,.108,.655), (x,.228,.745), rot=(-.241,0,0),mat=p["blue"])
        m.add_box((.594,.124,.079), (x,.288,1.056), mat=p["sky"])
    for x in (-1.013,-.341,.341,1.013):
        m.add_box((.034,.444,.053), (x,0,.649), mat=p["metal_steel"])
        m.add_box((.037,.038,.307), (x,-.196,.524), mat=p["metal_steel"])
    save(m, "bench")

    m,p = begin("TicketOffice")
    m.add_box((2.017,.514,1.052), (0,0,.533), mat=p["blue"])
    m.add_box((2.13,.75,.078), (0,-.102,1.086), mat=p["sill"])
    m.add_box((1.978,.147,1.117), (0,.164,1.618), mat=p["pane"])
    for i in range(11):
        x = (i-5)*.196
        h = .69 if i in [2,3,7,8] else .887
        m.add_box((.026,.031,h), (x,-.095,2.023-h*.5), mat=p["metal_steel"])
    for x in (-1.012,0,1.012):
        m.add_box((.073,.37,.914), (x,0,1.572), mat=p["green"])
    m.add_box((2.154,.454,.082), (0,0,1.996), mat=p["green"])
    save(m, "ticket")


def cinema():
    m, p = begin("Screen")
    m.add_box((3.25, .22, .34), (0, 0, .17), mat=p["wood_warm"])
    m.add_box((3.26, .12, 2.23), (0, .04, 1.51), mat=p["metal_dark"])
    m.add_box((2.74, .073, 1.554), (0, -.042, 1.486), mat=p["render"])
    for side in [-1, 1]:
        for i in range(4):
            x = side * (1.18 + i*.116)
            m.add_cylinder(.099, .133, 2.317, 6, (x, -.14 - i%2*.038, 1.53), mat=p["red"])
    for i in range(6):
        m.add_ico(.34, 1, ((i-2.5)*.524, -.153, 2.565), scale=(1.28, .4, .829), mat=p["red"])
    save(m, "screen")

    m, p = begin("CinemaSeats")
    for x in [-.948, -.316, .316, .948]:
        m.add_box((.316, .274, .42), (x, 0, .219), mat=p["wood_warm"])
        m.add_box((.571, .531, .12), (x, 0, .462), mat=p["red"])
        m.add_box((.58, .114, .806), (x, .178, .792), rot=(-.152, 0, 0), mat=p["red"])
        m.add_box((.52, .123, .084), (x, .212, 1.14), mat=p["wood_warm"])
    for x in [-1.264, -.632, 0, .632, 1.264]:
        m.add_box((.061, .478, .073), (x, -.079, .655), mat=p["wood_warm"])
        m.add_box((.045, .065, .667), (x, -.204, .341), mat=p["metal_iron"])
    save(m, "cinema_seats")

    m, p = begin("Projection")
    m.add_box((.74, .54, .785), (0, 0, .398), mat=p["green"])
    m.add_box((.751, .565, .111), (0, 0, .794), mat=p["metal_dark"])
    m.add_box((.462, .488, .525), (0, 0, 1.091), mat=p["metal_iron"])
    m.add_cylinder(.123, .177, .247, 9, (-.344, 0, 1.14), (0, math.pi/2, 0), mat=p["metal_dark"])
    for x in [-.274, .274]:
        m.add_cylinder(.264, .264, .162, 12, (x, -.041, 1.592), FACE, mat=p["metal_steel"])
        for i in range(5):
            a = i*math.tau/5
            m.add_cylinder(.071, .071, .034, 5,
                           (x + .14*math.cos(a), -.134, 1.592 + .14*math.sin(a)), FACE, mat=p["metal_dark"])
    save(m, "projector")


def market():
    m, p = begin("ProduceStall")
    for side in [-1, 1]:
        m.add_box((.078, .609, .847), (side * .79, 0, .42), mat=p["wood_warm"])
    for i in range(4):
        m.add_box((1.95, .087, .134), (0, -.32, .13+i*.187), mat=p["wood_warm"])
    m.add_box((2.07, .826, .114), (0, 0, .837), mat=p["wood_warm"])
    for x in [-.94, -.31, .31, .94]:
        m.add_box((.024, .643, .183), (x, 0, .971), mat=p["wood_warm"])
    for i, c in enumerate(["green", "ochre", "red"]):
        for j in range(8):
            m.add_ico(.122, 1, ((i-1)*.623 + (j%3-1)*.173, -.219+j//3*.207, 1.016+j//3*.053),
                      scale=(.866, .876, 1.16), rot=(0, j*.34, 0), mat=p[c])
    m.add_box((1.926, .04, .109), (0, -.363, .956), mat=p["wood_warm"])
    save(m, "produce")

    m, p = begin("MarketScales")
    m.add_box((.945, .602, .925), (0, 0, .464), mat=p["wood_warm"])
    m.add_box((1.06, .684, .074), (0, 0, .94), mat=p["green"])
    m.add_box((.646, .471, .113), (0, 0, 1.049), mat=p["blue"])
    m.add_cylinder(.254, .254, .371, 14, (0, 0, 1.316), FACE, mat=p["blue"])
    m.add_cylinder(.224, .224, .072, 14, (0, -.179, 1.316), FACE, mat=p["med_white"])
    m.add_box((.029, .028, .194), (.042, -.232, 1.406), rot=(0, .402, 0), mat=p["red"])
    m.add_cylinder(.229, .431, .132, 10, (0, 0, 1.611), mat=p["metal_steel"])
    save(m, "scales")


def cabinets():
    m, p = begin("ChangingLocker")
    for side in [-1, 1]:
        m.add_box((.065, .588, 1.821), (side*.493, 0, .91), mat=p["green"])
        door = MeshBuilder("DoorL" if side == 1 else "DoorR")
        x = side * .218
        door.add_box((.432, .049, 1.624), (x, 0, 0), mat=p["green"])
        for i in range(4):
            door.add_box((.276, .028, .024), (x, -.031, .468 + i*.064), mat=p["metal_iron"])
        door.add_box((.149, .022, .076), (x, -.034, .302), mat=p["sill"])
        door.add_box((.038, .059, .175), (side*.353, -.051, .006), mat=p["metal_steel"])
        door.finalize_object(location=(-side*.449, -.263, .933))
    m.add_box((.933, .067, 1.681), (0, .26, .91), mat=p["metal_dark"])
    for z in (.074, 1.405, 1.793):
        m.add_box((1.027, .628, .071), (0, 0, z), mat=p["green"])
    m.add_box((.039, .525, 1.727), (0, 0, .897), mat=p["blue"])
    lock = MeshBuilder("LockVisual")
    lock.add_box((.208, .063, .093), (0, -.393, .894), mat=p["ochre"])
    lock.finalize_object()
    save(m, "locker")

    m, p = begin("MarketCrate")
    for i in range(5):
        z = .137 + .139*i
        for side in [-1, 1]:
            m.add_box((1.141, .052, .106), (0, side*.332, z), mat=p["wood_plank"])
            m.add_box((.061, .642, .111), (side*.526, 0, z), mat=p["wood_warm"])
    for x in [-.424, .424]:
        m.add_box((.086, .049, .813), (x, -.364, .415), mat=p["wood_worn"])
    m.add_box((1.068, .629, .539), (0, 0, .308), mat=p["wood_dark"])
    for i in range(12):
        m.add_ico(.153, 1, ((i%4-1.5)*.246, (i//4-1)*.186, .598), scale=(1, .8, 1.03),
                  rot=(0, i*.34, 0), mat=p[("green", "sill", "ochre")[i%3]])
    lid = MeshBuilder("Lid")
    for i in range(5):
        lid.add_box((1.118, .119, .042), (0, -.08-i*.143, .01), mat=p["wood_plank"])
    lid.add_box((.198, .027, .104), (-.119, -.731, -.046), mat=p["render"])
    lid.finalize_object(location=(0, .349, .799))
    save(m, "market_crate")

    m, p = begin("LeftLuggage")
    for level, (color, width, x) in enumerate([("wood_warm", 1.126, 0), ("blue", .98, -.036), ("red", .832, .048)]):
        z = .15 + .281*level
        m.add_box((width, .612, .274), (x, 0, z), mat=p[color])
        for side in [-1, 1]:
            m.add_box((.048, .632, .278), (x + side*width*.339, 0, z), mat=p["wood_worn"])
            m.add_box((.056, .069, .078), (x + side*width*.219, -.297, z+.025), mat=p["ochre"])
            m.add_box((.029, .07, .078), (x+.104*side, -.329, z-.034), mat=p["metal_iron"])
        m.add_box((.233, .046, .039), (x, -.356, z-.067), mat=p["metal_iron"])
    lid = MeshBuilder("Lid")
    lid.add_box((.853, .612, .114), (0, -.306, .051), mat=p["red"])
    for x in [-.282, .282]:
        lid.add_box((.048, .628, .127), (x, -.31, .051), mat=p["wood_worn"])
    lid.add_box((.147, .02, .093), (.112, -.62, .047), rot=(0, .32, 0), mat=p["render"])
    lid.finalize_object(location=(.048, .306, .84))
    save(m, "cases")


def neighborhood_mail():
    m, p = begin("NoticeRail")
    m.add_box((.444, .249, .074), (0, 0, .042), mat=p["metal_iron"])
    m.add_box((.061, .068, 1.403), (0, 0, .714), mat=p["green"])
    m.add_box((.596, .085, .768), (0, 0, 1.29), mat=p["wood_warm"])
    m.add_box((.573, .044, .729), (0, -.045, 1.29), mat=p["green"])
    m.add_box((.467, .077, .566), (-.011, -.081, 1.304), rot=(0, .045, 0), mat=p["render"])
    m.add_box((.315, .034, .041), (-.018, -.122, 1.492), mat=p["red"])
    for i, w in enumerate([.348, .238, .313, .276, .167]):
        m.add_box((w, .03, .013), (-.185+w*.5, -.128, 1.409-i*.056), mat=p["wood_warm"])
    m.add_box((.092, .024, .09), (.129, -.138, 1.129), rot=(0, -.187, 0), mat=p["red"])
    m.add_cylinder(.027, .027, .056, 6, (0, -.124, 1.553), FACE, mat=p["ochre"])
    m.add_box((.656, .165, .036), (0, -.042, 1.683), mat=p["metal_steel"])
    save(m, "letternote")


if __name__ == "__main__":
    boiler()
    meter_case()
    clock()
    canteen()
    cloth()
    station()
    cinema()
    market()
    cabinets()
    neighborhood_mail()
