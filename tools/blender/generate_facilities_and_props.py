"""
Headless Blender 5.1 generator for all interactive facilities, interactive props,
melee weapons, and interior decorative clutter (.glb, strictly < 800 tris each).

Run:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/generate_facilities_and_props.py
"""

import math
import os
import random
import sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_utils import MeshBuilder, export_glb, get_material, palette, reset_scene


def _interior_palette():
    p = palette()
    # Larger value steps read at room scale, including in low ambient light.
    p.update(
        timber=get_material("Wood_Burnished", (0.37, 0.295, 0.24)),
        raw=get_material("Wood_Exposed", (0.52, 0.44, 0.34)),
        linen=get_material("Fabric_Linen", (0.59, 0.56, 0.50)),
        ash=get_material("Plaster_Ash", (0.46, 0.44, 0.41)),
    )
    return p


def _relief(mb, outline, depth, pos, mat, rot=(0, 0, 0)):
    """Extrude an XZ silhouette towards the camera. Origin sits on the front face."""
    frame = mb._xform(pos, rot)
    rings = [[mb.bm.verts.new(frame @ Vector((x, y, z))) for x, z in outline]
             for y in (0, depth)]
    front, back = rings
    faces = [mb.bm.faces.new(front), mb.bm.faces.new(back[::-1])]
    for i in range(len(outline)):
        faces.append(mb.bm.faces.new((front[i], front[i-1], back[i-1], back[i])))
    mb._assign_mat(faces, mat)


def _cloth(mb, center_x, width, path, cols, fabric, hem, seed):
    """Fold a strip of cloth over an edge, with pinched ridges and an uneven bound hem.

    The path follows a cross section from the hanging front edge to the back.
    Lower rows are free to crumple while upper rows rest against a solid surface.
    """
    rng = random.Random(seed)
    phase = rng.uniform(0, 6.28)
    rows = []
    for j, (y, z) in enumerate(path):
        loose = max(0, 1 - j / 3)
        row = []
        for i in range(cols + 1):
            u = i / cols
            fold = math.sin(u * 17 + phase + j * .36) + .6 * math.cos(u * 35 - j * .2)
            curl = .035 * math.sin(6 * u + phase) + .02 * fold + rng.uniform(-.009, .009)
            row.append((
                center_x + width * (u - .5) + .018 * math.sin(j * .7 + u * 4),
                y + .025 * fold * loose,
                z + loose * curl + (1 - loose) * (.009 * fold + .006),
            ))
        rows.append(row)

    # Give the cloth thickness so that its underside is visible above eye level.
    layers = []
    for inner in (0, 1):
        grid = []
        for j, row in enumerate(rows):
            grid.append([mb.bm.verts.new((x, y + (.012 * inner if j < 3 else 0),
                                         z - (.012 * inner if j >= 2 else 0))) for x, y, z in row])
        layers.append(grid)
        for j in range(len(grid) - 1):
            for i in range(cols):
                strip = (grid[j][i], grid[j][i+1], grid[j+1][i+1], grid[j+1][i])
                face = mb.bm.faces.new(strip if not inner else strip[::-1])
                face.material_index = mb.mat_idx(hem if j == 0 or i == 1 else fabric)
    def boundary(grid):
        return (grid[0] + [row[-1] for row in grid[1:]] +
                grid[-1][-2::-1] + [row[0] for row in grid[-2:0:-1]])
    outside, inside = map(boundary, layers)
    for i in range(len(outside)):
        seam = mb.bm.faces.new((outside[i], outside[i-1], inside[i-1], inside[i]))
        seam.material_index = mb.mat_idx(hem)


def _bottle(mb, x, y, z, height, mat):
    mb.add_tube_path([(x, y, z + h * height) for h in (0, .60, .75, .96, 1)],
                     radius=[height * r for r in (.16, .16, .065, .065, .09)],
                     segments=7, mat=mat)


# =============================================================================
# 1. CORE FACILITIES (assets/models/facilities/)
# =============================================================================

def build_simple_workshop():
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("SimpleWorkshop")

    # Thick plank tabletop (3 slightly separated weathered planks for tactile silhouette)
    for idx, py in enumerate([-0.24, 0.0, 0.24]):
        mb.add_box((1.44, 0.22, 0.085), pos=(0.0, py, 0.88), mat=p["raw"], bevel=0.008)

    # Apron rails & front tool drawer with metal pull handle
    mb.add_box((1.30, 0.60, 0.14), pos=(0.0, 0.0, 0.77), mat=p["wood_dark"])
    mb.add_box((0.52, 0.04, 0.13), pos=(0.24, -0.31, 0.77), mat=p["wood_warm"], bevel=0.005)
    mb.add_box((0.14, 0.035, 0.025), pos=(0.24, -0.34, 0.77), mat=p["metal_iron"])

    # Four sturdy legs + lower stretchers + lower storage shelf with scrap wood box
    for lx in (-0.63, 0.63):
        for ly in (-0.28, 0.28):
            mb.add_box((0.085, 0.085, 0.85), pos=(lx, ly, 0.425), mat=p["wood_dark"])
    mb.add_box((1.28, 0.54, 0.05), pos=(0.0, 0.0, 0.25), mat=p["wood_worn"])
    # Scrap crate on lower shelf
    mb.add_box((0.40, 0.34, 0.22), pos=(-0.34, -0.02, 0.385), rot=(0.0, 0.0, 0.12), mat=p["wood_warm"])
    mb.add_box((0.46, 0.10, 0.05), pos=(0.26, 0.05, 0.30), rot=(0.0, 0.0, -0.18), mat=p["wood_plank"])

    # Back tool pegboard uprights & slatted rack
    for lx in (-0.64, 0.64):
        mb.add_box((0.06, 0.06, 0.72), pos=(lx, 0.33, 1.24), mat=p["wood_dark"])
    for i, color in enumerate(("wood_worn", "timber", "wood_plank", "timber")):
        mb.add_box((1.35 - .024*(i%2), .045, .124), (0, .35, 1.074+.134*i),
                   (0, .006*(i-1), 0), mat=p[color])
    mb.add_box((1.34, 0.09, 0.035), pos=(0.0, 0.30, 1.54), mat=p["wood_dark"])  # top small shelf

    # Mounted tools on pegboard (hand saw, hammer, wrench)
    # Hand saw
    mb.add_box((0.42, 0.015, 0.09), pos=(-0.26, 0.31, 1.32), rot=(0.0, 0.08, 0.0), mat=p["metal_steel"])
    mb.add_box((0.11, 0.03, 0.11), pos=(-0.48, 0.31, 1.33), mat=p["wood_warm"])
    # Hammer
    mb.add_box((0.03, 0.025, 0.28), pos=(0.16, 0.31, 1.27), rot=(0.0, -0.1, 0.0), mat=p["wood_warm"])
    mb.add_box((0.12, 0.04, 0.045), pos=(0.15, 0.31, 1.40), mat=p["metal_dark"])
    # Wrench
    mb.add_box((0.035, 0.018, 0.26), pos=(0.36, 0.31, 1.28), rot=(0.0, 0.12, 0.0), mat=p["metal_iron"])
    mb.add_box((0.07, 0.02, 0.05), pos=(0.35, 0.31, 1.40), mat=p["metal_iron"])

    # Heavy bench vise clamped on front-left corner (-X, -Y front)
    mb.add_box((0.20, 0.22, 0.13), pos=(-0.50, -0.26, 0.98), mat=p["metal_dark"])
    mb.add_box((0.18, 0.05, 0.14), pos=(-0.50, -0.39, 1.01), mat=p["metal_iron"])  # movable jaw
    mb.add_cylinder(0.015, 0.015, 0.22, segments=6, pos=(-0.50, -0.45, 0.97), rot=(0.0, math.pi * 0.5, 0.0), mat=p["metal_steel"])
    mb.add_cylinder(.028, .026, .061, segments=6, pos=(-.50, -.431, .97),
                    rot=(math.pi/2, 0, 0), mat=p["metal_iron"])

    # Tabletop work props (small plank & mallet)
    mb.add_box((0.36, 0.11, 0.035), pos=(0.18, -0.05, 0.94), rot=(0.0, 0.0, 0.24), mat=p["wood_plank"])
    mb.add_box((0.09, 0.05, 0.05), pos=(0.44, -0.14, 0.95), rot=(0.0, 0.0, -0.35), mat=p["metal_rust"])

    # Bent desk light, patched notes and scrap stacked under the bench.
    mb.add_tube_path([(-.56, .07, .92), (-.72, .07, 1.38), (-.43, .07, 1.777),
                      (-.29, .066, 1.76)], .017, segments=5, mat=p["metal_dark"])
    mb.add_cylinder(.132, .057, .113, segments=8, pos=(-.26, .065, 1.70),
                    rot=(0, -.44, 0), mat=p["metal_iron"])
    mb.add_cylinder(.116, .116, .013, segments=8, pos=(-.234, .065, 1.645),
                    rot=(0, -.44, 0), mat=p["raw"])
    for x, z, angle, mat in ((-.365, 1.14, .15, "paper_clutter"), (-.227, 1.126, -.14, "raw")):
        mb.add_box((.146, .009, .178), (x, .299 + angle * .01, z), (0, angle, 0), mat=p[mat])
    for i in range(4):
        mb.add_box((.061, .085, .342 + i*.023), (-.457 + .063*i, .028, .459),
                   (0, -.16 + .13*i, 0), mat=p["timber" if i%2 else "raw"])
    mb.add_box((1.23, .026, .024), (0, -.308, .684), mat=p["timber"])
    mb.add_box((.55, .09, .055), (.22, .028, .348), (0, -.011, .2), mat=p["raw"])
    mb.add_cylinder(.083, .085, .155, segments=8, pos=(.52, .087, 1.0), mat=p["metal_iron"])

    mb.finalize_object(uv_scale=1.1)
    export_glb("facilities/simple_workshop.glb", max_tris=800)


def build_bed_facility():
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("BedFacility")

    # Reclaimed timber rails, with head and foot posts continuing down to the floor.
    mb.add_box((1.58, 0.05, 0.12), pos=(0.0, -0.37, 0.29), mat=p["wood_warm"])
    mb.add_box((1.58, 0.05, 0.12), pos=(0.0, 0.37, 0.29), mat=p["wood_warm"])
    mb.add_box((1.48, 0.72, 0.05), pos=(0.0, 0.0, 0.27), mat=p["wood_dark"])  # slat base

    # Slatted headboard (-X) & low footboard (+X)
    mb.add_box((0.065, 0.075, 0.80), pos=(-0.77, -0.37, 0.40), mat=p["wood_dark"])
    mb.add_box((0.065, 0.075, 0.80), pos=(-0.77, 0.37, 0.40), mat=p["wood_dark"])
    mb.add_box((0.055, 0.74, 0.09), pos=(-0.77, 0.0, 0.76), mat=p["wood_warm"])
    mb.add_box((0.045, 0.72, 0.07), pos=(-0.77, 0.0, 0.56), mat=p["wood_warm"])
    mb.add_box((0.045, 0.72, 0.07), pos=(-0.77, 0.0, 0.41), mat=p["wood_warm"])

    mb.add_box((0.065, 0.075, 0.48), pos=(0.77, -0.37, 0.24), mat=p["wood_dark"])
    mb.add_box((0.065, 0.075, 0.48), pos=(0.77, 0.37, 0.24), mat=p["wood_dark"])
    mb.add_box((0.055, 0.74, 0.08), pos=(0.77, 0.0, 0.44), mat=p["wood_warm"])

    # Softly beveled mattress
    mb.add_box((1.44, 0.72, 0.17), pos=(0.0, 0.0, 0.385), mat=p["fabric_mattress"], bevel=0.03)

    # Sculpted pillow with gentle central indent
    def pillow_z(fx, fy, u, v):
        d = ((u - 0.5) * 2.0) ** 2 + ((v - 0.5) * 2.0) ** 2
        dome = max(0.0, 1.0 - d * 0.85) * 0.065
        indent = -0.018 * math.exp(-d * 4.5)
        return dome + indent

    mb.add_grid_sheet(0.36, 0.54, 4, 4, pos=(-0.48, 0.0, 0.50), mat=p["fabric_mattress"], z_fn=pillow_z, thickness=0.045)

    # Thick blanket turned down over the side. Keep the mattress surface free for sleep poses.
    _cloth(mb, .154, 1.06, [(-.474, .184), (-.467, .227), (-.444, .387),
                           (-.401, .489), (-.32, .507), (-.141, .519), (.09, .51), (.35, .497)],
           11, p["fabric_blanket"], p["fabric_sack"], 21)
    # Uneven folded sheets and a small trunk tucked underneath.
    mb.add_box((.37, .41, .167), (-.413, -.05, .084), mat=p["timber"], bevel=.016)
    mb.add_box((.39, .43, .035), (-.413, -.05, .165), mat=p["wood_dark"])
    mb.add_box((.084, .016, .06), (-.413, -.263, .133), mat=p["raw"])
    for y in (-.366, .366):
        mb.add_tapered_box((.103, .103), (.067, .067), .057, (-.77, y, .82), mat=p["raw"])
    mb.add_box((.072, .735, .043), (-.77, 0, .809), mat=p["timber"])

    mb.finalize_object(uv_scale=1.2)
    export_glb("facilities/bed_facility.glb", max_tris=800)


def _flue_bands(mb, p, x, y, r):
    for z in (1.19, 1.73, 2.21):
        mb.add_cylinder(r+.011, r+.011, .048, segments=8, pos=(x, y, z),
                        mat=p["metal_dark"], cap_ends=False)


def build_crude_stove():
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("CrudeStove")

    # 4 sturdy corner angle-iron legs
    for lx in (-0.39, 0.39):
        for ly in (-0.25, 0.25):
            mb.add_box((0.065, 0.065, 0.18), pos=(lx, ly, 0.09), mat=p["metal_dark"])

    # Heavy sheet-metal / firebrick stove body with beveled edge
    mb.add_box((0.88, 0.62, 0.66), pos=(0.0, 0.0, 0.49), mat=p["metal_rust"], bevel=0.012)
    # Cast-iron cooking top plate + circular burner rings
    mb.add_box((0.96, 0.68, 0.055), pos=(0.0, 0.0, 0.845), mat=p["metal_dark"], bevel=0.008)
    mb.add_cylinder(0.19, 0.19, 0.02, segments=12, pos=(0.16, -0.02, 0.88), mat=p["metal_iron"])
    mb.add_cylinder(0.13, 0.13, 0.02, segments=10, pos=(-0.24, -0.06, 0.88), mat=p["metal_iron"])

    # Front cast-iron firebox door frame + recessed glowing ember grate (`Ember_Glow`)
    mb.add_box((0.46, 0.04, 0.32), pos=(0.0, -0.32, 0.48), mat=p["metal_dark"])
    mb.add_box((0.36, 0.03, 0.22), pos=(0.0, -0.33, 0.48), mat=p["ember_glow"])
    # Vertical iron grate bars in front of embers
    for gx in (-0.11, 0.0, 0.11):
        mb.add_box((0.022, 0.02, 0.23), pos=(gx, -0.345, 0.48), mat=p["metal_dark"])
    # Lower ash tray drawer
    mb.add_box((0.40, 0.04, 0.10), pos=(0.0, -0.32, 0.24), mat=p["metal_iron"])
    mb.add_box((0.10, 0.03, 0.02), pos=(0.0, -0.35, 0.24), mat=p["metal_steel"])

    # Iron cooking pot sitting on right burner with handles & lid knob
    mb.add_cylinder(0.155, 0.175, 0.22, segments=12, pos=(0.16, -0.02, 1.00), mat=p["metal_dark"])
    mb.add_cylinder(0.18, 0.15, 0.035, segments=12, pos=(0.16, -0.02, 1.125), mat=p["metal_iron"])
    mb.add_cylinder(0.028, 0.022, 0.04, segments=8, pos=(0.16, -0.02, 1.155), mat=p["wood_dark"])
    for sx in (-0.19, 0.19):
        mb.add_box((0.055, 0.03, 0.025), pos=(0.16 + sx, -0.02, 1.07), mat=p["metal_steel"])

    # Chimney stovepipe rising from rear-left with collar & top elbow toward back wall (+Y)
    mb.add_cylinder(0.105, 0.105, 0.08, segments=10, pos=(-0.26, 0.18, 0.91), mat=p["metal_dark"])
    mb.add_tube_path(
        [(-0.26, 0.18, 0.92), (-0.26, 0.18, 2.25), (-0.26, 0.28, 2.40), (-0.26, 0.48, 2.44)],
        radius=0.078,
        segments=8,
        mat=p["metal_iron"],
    )

    _flue_bands(mb, p, -.26, .18, .078)
    # A bent towel rail and the vent slots just below the cooktop.
    mb.add_tube_path([(-.335, -.302, .746), (-.335, -.414, .746),
                      (.335, -.414, .746), (.335, -.302, .746)],
                     .016, segments=6, mat=p["metal_steel"])
    for x in (-.24, -.12, 0, .12, .24):
        mb.add_box((.072, .022, .035), (x, -.316, .688), mat=p["metal_dark"])
    for x in (-.39, .39):
        mb.add_box((.05, .032, .647), (x, -.316, .49), mat=p["metal_iron"])
    mb.add_box((.91, .67, .04), (0, 0, .166), mat=p["metal_dark"])
    for i in range(3):
        kindling = mb.add_box((.08, .09, .55 - .05 * i), (.517 + .07*i, -.15, .24 - .019*i),
                              (.04, -.24 - .11*i, .2), mat=p["timber" if i%2 else "raw"])
        minimum = min(v.co.z for v in kindling)
        for v in kindling:
            v.co.z -= minimum

    mb.finalize_object(uv_scale=1.2)
    export_glb("facilities/crude_stove.glb", max_tris=800)


def build_simple_heater():
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("SimpleHeater")

    # 4 splayed cast-iron feet
    for lx in (-0.25, 0.25):
        for ly in (-0.22, 0.22):
            ang_x = -0.18 if ly < 0 else 0.18
            ang_y = 0.18 if lx < 0 else -0.18
            mb.add_tapered_box((0.055, 0.055), (0.08, 0.08), 0.18, pos=(lx, ly, 0.097), rot=(ang_x, ang_y, 0.0), mat=p["metal_dark"])

    # Bottom ash base rim & cast-iron cylindrical firebox drum
    mb.add_cylinder(0.38, 0.36, 0.09, segments=12, pos=(0.0, 0.0, 0.20), mat=p["metal_dark"])
    mb.add_cylinder(0.32, 0.30, 0.82, segments=12, pos=(0.0, 0.0, 0.65), mat=p["metal_rust"])

    # Iconic cast-iron vertical radiator cooling ribs/fins radiating around drum
    rib_count = 10
    for i in range(rib_count):
        ang = (2.0 * math.pi * i) / rib_count
        # Leave front firebox door window unobstructed (front is -Y -> ang around 3*pi/2)
        if abs(math.sin(ang) + 1.0) < 0.18 and abs(math.cos(ang)) < 0.55:
            continue
        rx = math.cos(ang) * 0.325
        ry = math.sin(ang) * 0.325
        mb.add_box((0.065, 0.025, 0.72), pos=(rx, ry, 0.65), rot=(0.0, 0.0, ang), mat=p["metal_iron"])

    # Heavy flanged top lid + warm-plate ring
    mb.add_cylinder(0.37, 0.35, 0.065, segments=12, pos=(0.0, 0.0, 1.08), mat=p["metal_dark"])
    mb.add_cylinder(0.24, 0.20, 0.04, segments=10, pos=(0.0, 0.0, 1.13), mat=p["metal_iron"])

    # Front cast-iron stove door + glowing grate (`Ember_Glow`)
    mb.add_box((0.36, 0.06, 0.34), pos=(0.0, -0.32, 0.54), mat=p["metal_dark"])
    mb.add_box((0.26, 0.03, 0.24), pos=(0.0, -0.345, 0.54), mat=p["ember_glow"])
    for gx in (-0.075, 0.0, 0.075):
        mb.add_box((0.018, 0.02, 0.25), pos=(gx, -0.358, 0.54), mat=p["metal_dark"])
    mb.add_box((0.03, 0.05, 0.09), pos=(0.16, -0.355, 0.54), mat=p["metal_steel"])  # door latch

    # Rear flue exhaust stovepipe with collar & elbow
    mb.add_tube_path(
        [(0.0, 0.14, 1.12), (0.0, 0.14, 2.32), (0.0, 0.26, 2.46), (0.0, 0.44, 2.50)],
        radius=0.072,
        segments=8,
        mat=p["metal_iron"],
    )

    _flue_bands(mb, p, 0, .14, .072)
    # Cast-iron retaining bands, ash pan, worn pull and a kettle warming on the rim.
    for z, r in ((.32, .344), (.95, .338)):
        mb.add_cylinder(r, r, .042, segments=12, pos=(0, 0, z),
                        mat=p["metal_iron"], cap_ends=False)
    mb.add_box((.30, .055, .088), (0, -.329, .318), mat=p["metal_dark"])
    mb.add_box((.116, .034, .027), (0, -.364, .325), mat=p["metal_steel"])
    mb.add_tube_path([(.075, -.122, 1.141), (.075, -.122, 1.273), (.075, -.122, 1.314)],
                     [.099, .115, .069], segments=8, mat=p["metal_iron"])
    mb.add_tube_path([(-.02, -.116, 1.205), (-.089, -.116, 1.244), (-.118, -.116, 1.307)],
                     [.043, .028, .019], segments=6, mat=p["metal_steel"])
    mb.add_tube_path([(.015, -.12, 1.279), (-.008, -.12, 1.388),
                      (.073, -.12, 1.429), (.164, -.12, 1.392), (.144, -.12, 1.28)],
                     .011, segments=5, mat=p["metal_dark"])
    mb.add_cylinder(.029, .037, .032, segments=7, pos=(.075, -.122, 1.321), mat=p["wood_dark"])

    mb.finalize_object(uv_scale=1.2)
    export_glb("facilities/simple_heater.glb", max_tris=800)


def build_rainwater_collector():
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("RainwaterCollector")

    # Timber support frame (rear posts + side rails + diagonal braces + base pallet)
    mb.add_box((0.86, 0.72, 0.06), pos=(0.0, 0.0, 0.03), mat=p["wood_dark"])
    for sx in (-0.39, 0.39):
        mb.add_box((0.07, 0.07, 1.32), pos=(sx, 0.26, 0.66), mat=p["wood_dark"])
        mb.add_box((0.055, 0.52, 0.06), pos=(sx, 0.02, 1.24), mat=p["wood_warm"])
        # Diagonal side brace
        mb.add_box((0.05, 0.44, 0.05), pos=(sx, 0.08, 1.05), rot=(0.72, 0.0, 0.0), mat=p["wood_dark"])
    mb.add_box((0.88, 0.07, 0.075), pos=(0.0, 0.26, 1.28), mat=p["wood_warm"])
    mb.add_box((0.86, 0.06, 0.06), pos=(0.0, -0.22, 1.24), mat=p["wood_warm"])

    # Coopered wooden barrel with slight belly profile & 3 iron hoops
    mb.add_cylinder(0.32, 0.36, 0.40, segments=12, pos=(0.0, -0.02, 0.26), mat=p["wood_warm"])
    mb.add_cylinder(0.36, 0.33, 0.42, segments=12, pos=(0.0, -0.02, 0.67), mat=p["wood_warm"])
    # Dark interior recess at barrel top
    mb.add_cylinder(0.30, 0.30, 0.04, segments=12, pos=(0.0, -0.02, 0.865), mat=p["shadow_black"])
    # 3 iron barrel bands
    for hz, hr in ((0.16, 0.338), (0.46, 0.366), (0.76, 0.346)):
        mb.add_cylinder(hr, hr, 0.035, segments=12, pos=(0.0, -0.02, hz), mat=p["metal_dark"], cap_ends=False)
    # Front wooden/brass tap spigot
    mb.add_cylinder(0.024, 0.020, 0.14, segments=6, pos=(0.0, -0.38, 0.24), rot=(math.pi * 0.5, 0.0, 0.0), mat=p["metal_brass"])
    mb.add_box((0.07, 0.02, 0.02), pos=(0.0, -0.43, 0.28), mat=p["metal_brass"])

    # Galvanized metal rain-catcher funnel mounted in upper frame
    mb.add_cylinder(0.11, 0.44, 0.34, segments=12, pos=(0.0, -0.02, 1.18), mat=p["metal_steel"], cap_ends=False)
    mb.add_cylinder(0.085, 0.095, 0.18, segments=8, pos=(0.0, -0.02, 0.94), mat=p["metal_iron"])

    # A rolled lip and dark interior give the funnel an open mouth.
    mb.add_cylinder(.451, .45, .024, segments=12, pos=(0, -.02, 1.343),
                    mat=p["metal_iron"], cap_ends=False)
    mb.add_cylinder(.409, .435, .022, segments=12, pos=(0, -.02, 1.322), mat=p["metal_dark"])
    for i in range(6):
        a = math.pi * (i + .5) / 6
        mb.add_tube_path([(r * math.cos(a), -.02-r * math.sin(a), z)
                          for r, z in ((.318, .06), (.353, .46), (.327, .87))],
                         .011, segments=4, mat=p["wood_dark"])
    mb.add_cylinder(.074, .096, .167, segments=8, pos=(0, -.455, .084), mat=p["metal_steel"])
    mb.add_cylinder(.086, .086, .013, segments=8, pos=(0, -.455, .166), mat=p["metal_dark"])
    for side in (-1, 1):
        mb.add_box((.047, .046, .47), (side*.39, -.06, 1.038),
                   (.788, 0, 0), mat=p["timber"])

    mb.finalize_object(uv_scale=1.2)
    export_glb("facilities/rainwater_collector.glb", max_tris=800)


def build_radio_facility():
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("RadioFacility")

    # Small worn wooden side table (0.78m wide x 0.44m deep x 0.65m tall)
    mb.add_box((0.78, 0.44, 0.055), pos=(0.0, 0.0, 0.635), mat=p["wood_plank"], bevel=0.006)
    mb.add_box((0.68, 0.36, 0.09), pos=(0.0, 0.0, 0.57), mat=p["wood_dark"])
    mb.add_box((0.64, 0.32, 0.035), pos=(0.0, 0.0, 0.18), mat=p["wood_worn"])
    for lx in (-0.33, 0.33):
        for ly in (-0.16, 0.16):
            mb.add_tapered_box((0.042, 0.042), (0.06, 0.06), 0.61, pos=(lx, ly, 0.305), mat=p["wood_dark"])

    # Vintage wooden cabinet radio resting on table (Z from 0.66 to 1.03)
    mb.add_box((0.56, 0.28, 0.35), pos=(-0.02, 0.0, 0.845), mat=p["wood_warm"], bevel=0.015)
    # Recessed front faceplate
    mb.add_box((0.50, 0.025, 0.29), pos=(-0.02, -0.135, 0.845), mat=p["wood_dark"])
    # Woven speaker grille ribs on left half
    mb.add_box((0.23, 0.02, 0.22), pos=(-0.13, -0.142, 0.845), mat=p["fabric_sack"])
    for rz in (0.78, 0.82, 0.86, 0.90):
        mb.add_box((0.23, 0.015, 0.014), pos=(-0.13, -0.152, rz), mat=p["wood_dark"])

    # Glowing amber backlit tuning dial (`Dial_Glow`) on upper right
    mb.add_box((0.19, 0.02, 0.095), pos=(0.11, -0.145, 0.905), mat=p["dial_glow"])
    # Two rotary tuning & volume knobs below dial
    for kx in (0.055, 0.165):
        mb.add_cylinder(0.026, 0.022, 0.032, segments=8, pos=(kx, -0.158, 0.78), rot=(math.pi * 0.5, 0.0, 0.0), mat=p["metal_brass"])

    # Angled telescoping metal whip antenna on rear-right corner
    mb.add_cylinder(0.018, 0.014, 0.08, segments=6, pos=(0.20, 0.09, 1.04), mat=p["metal_dark"])
    mb.add_cylinder(0.010, 0.005, 0.64, segments=6, pos=(0.27, 0.09, 1.35), rot=(0.0, 0.22, 0.0), mat=p["metal_steel"])
    mb.add_ico(0.016, subdivisions=1, pos=(0.34, 0.09, 1.66), mat=p["metal_steel"])

    # Scale markings, needle and a bowed leather carrying handle.
    for i in range(9):
        mb.add_box((.005, .006, .036 if i % 2 == 0 else .021),
                   (.034 + .019*i, -.157, .92), mat=p["wood_dark"])
    mb.add_box((.007, .007, .076), (.081, -.162, .91), mat=p["metal_rust"])
    mb.add_tube_path([(-.19, 0, 1.012), (-.164, 0, 1.091),
                      (.115, 0, 1.091), (.141, 0, 1.012)],
                     .016, segments=6, mat=p["wood_dark"])
    mb.add_tube_path([(.25, .098, .785), (.425, .088, .694), (.427, .07, .337),
                      (.48, -.074, .027), (.65, .044, .009), (.69, .18, .012)],
                     .009, segments=5, mat=p["metal_dark"])
    # Dog-eared radio programme guides.
    for i in range(5):
        mb.add_box((.34, .242, .023), (-.101+i*.008, -.035, .212+i*.023),
                   (0, 0, .17*math.sin(2*i)), mat=p["raw" if i%2 else "wood_worn"])
    mb.add_box((.57, .016, .019), (-.02, -.134, .683), mat=p["raw"])

    mb.finalize_object(uv_scale=1.5)
    export_glb("facilities/radio_facility.glb", max_tris=800)


# =============================================================================
# 2. INTERACTIVE PROPS & WEAPONS (assets/models/props/)
# =============================================================================

def _build_cabinet_common(rel_path: str, is_medical: bool = False):
    reset_scene()
    p = _interior_palette()
    body_mat = p["med_white"] if is_medical else p["timber"]
    trim_mat = p["metal_iron"] if is_medical else p["wood_dark"]
    handle_mat = p["metal_steel"] if is_medical else p["metal_brass"]

    # Main cabinet carcass (bottom at Z=0, width=1.08m, height=1.76m, depth=0.56m)
    mb = MeshBuilder("CabinetBody")
    mb.add_box((1.06, 0.06, 1.68), pos=(0.0, 0.25, 0.86), mat=body_mat)  # Back
    mb.add_box((0.065, 0.54, 1.68), pos=(-0.495, 0.0, 0.86), mat=body_mat)  # Left side
    mb.add_box((0.065, 0.54, 1.68), pos=(0.495, 0.0, 0.86), mat=body_mat)  # Right side
    mb.add_box((1.06, 0.54, 0.07), pos=(0.0, 0.0, 0.06), mat=trim_mat)  # Plinth base
    mb.add_box((1.14, 0.60, 0.085), pos=(0.0, -0.01, 1.72), mat=trim_mat, bevel=0.012)  # Crown cornice
    # Interior shelves + dark backing shadow
    mb.add_box((0.92, 0.44, 0.04), pos=(0.0, 0.02, 0.62), mat=trim_mat)
    mb.add_box((0.92, 0.44, 0.04), pos=(0.0, 0.02, 1.16), mat=trim_mat)
    mb.add_box((0.90, 0.025, 1.54), pos=(0.0, 0.20, 0.86), mat=p["shadow_black"])
    # Old wardrobes have a flared cornice, reeded stiles and turned feet.
    for side in (-1, 1):
        for ly in (-.22, .22):
            mb.add_tapered_box((.064, .065), (.1, .105), .065,
                               pos=(side * .46, ly, .0325), mat=trim_mat)
        if not is_medical:
            for x, y, width, color in ((.50, -.275, .07, "wood_dark"),
                                        (.49, -.292, .025, "raw")):
                mb.add_box((width, .028, 1.56), (side * x, y, .88), mat=p[color])
    if not is_medical:
        mb.add_tapered_box((1.07, .56), (1.20, .64), .08, pos=(0, -.01, 1.778), mat=body_mat)
        mb.add_box((1.21, .65, .023), (0, -.01, 1.825), mat=p["raw"])
        mb.add_box((1.085, .57, .035), (0, -.01, .105), mat=p["raw"])
        # A forgotten leather case with contrasting straps and a dropped handle.
        mb.add_box((.63, .37, .18), (-.145, -.055, 1.925), mat=p["wood_worn"], bevel=.025)
        for x in (-.34, .052):
            mb.add_box((.034, .38, .184), (x, -.055, 1.926), mat=trim_mat)
            mb.add_box((.04, .012, .037), (x, -.248, 1.94), mat=handle_mat)
        mb.add_tube_path([(-.22, -.24, 1.944), (-.206, -.273, 1.898),
                          (-.094, -.273, 1.898), (-.08, -.24, 1.944)],
                         radius=.009, segments=4, mat=handle_mat)
        # One loose slat left behind when searched.
        mb.add_box((.32, .22, .021), (-.21, -.034, .653), (0, 0, .22), mat=p["wood_warm"])
    else:
        for x, h in ((-.34, .27), (-.19, .21)):
            _bottle(mb, x, -.06, 1.763, h, p["metal_iron"])
        mb.add_box((.23, .14, .1), (.18, -.03, 1.813), (0, 0, -.15), mat=p["paper_clutter"])
    mb.finalize_object(uv_scale=1.1)

    # Relief belongs to each hinged mesh so all details travel with the door.
    for side, name in ((1, "DoorL"), (-1, "DoorR")):
        door = MeshBuilder(name)
        x = .225 * side
        door.add_box((.45, .045, 1.56), (x, 0, 0), mat=body_mat)
        if is_medical:
            # Painted inset label, enameled vents and riveted steel pull.
            door.add_box((.31, .018, .28), (x, -.025, .40), mat=trim_mat)
            if side > 0:
                door.add_box((.18, .012, .055), (x, -.036, .40), mat=p["med_cross"])
                door.add_box((.055, .014, .18), (x, -.036, .40), mat=p["med_cross"])
            else:
                door.add_box((.215, .012, .135), (x, -.038, .41), (0, .12, 0), mat=p["linen"])
            for i in range(5):
                door.add_box((.30, .012, .023), (x, -.029, -.62 + i * .056),
                             (-.26, 0, 0), mat=trim_mat)
        else:
            for inset, panel, y in ((0, trim_mat, -.030), (.021, p["wood_plank"], -.038)):
                r = .174 - inset
                # Segmented arched upper panel, chamfered lower panel.
                arch = [(-r, -.164 + inset), (r, -.164 + inset), (r, .59),
                        (.8 * r, .66 - inset), (.36 * r, .704 - inset),
                        (-.36 * r, .704 - inset), (-.8 * r, .66 - inset), (-r, .59)]
                _relief(door, arch, .012, (x, y, 0), panel)
                door.add_box((r * 2, .011, .46 - 2 * inset), (x, y + .005, -.465), mat=panel)
            # Chips where the finish has flaked off at the kick rail.
            _relief(door, [(-.11, 0), (.095, 0), (.056, .014), (.035, .003),
                           (-.024, .032), (-.026, .009)], .006,
                    (x - side * .05, -.026, -.755 + .015 * side), p["raw"])
        door.add_tube_path([(.38 * side, -.03, .135), (.38 * side, -.074, .112),
                            (.38 * side, -.074, -.016), (.38 * side, -.03, -.04)],
                           radius=.013, segments=5, mat=handle_mat)
        door.finalize_object(uv_scale=1.1, location=(-.46 * side, -.26, .88))

    # LockVisual (heavy iron locking bar + brass padlock on front, toggled by ScavengeCabinet)
    lk = MeshBuilder("LockVisual")
    lk.add_box((0.98, 0.04, 0.085), pos=(0.0, -0.31, 0.92), mat=p["metal_iron"])
    lk.add_box((0.16, 0.075, 0.18), pos=(0.0, -0.35, 0.83), mat=p["metal_brass"], bevel=0.008)
    lk.add_box((0.09, 0.04, 0.09), pos=(0.0, -0.35, 0.95), mat=p["metal_steel"])  # shackle
    lk.finalize_object(uv_scale=1.4)

    export_glb(rel_path, max_tris=800)


def build_rubble_pile():
    """Slumped mortar, chipped bricks, loose shale and snapped roof laths."""
    reset_scene()
    p = _interior_palette()
    rng = random.Random(107)
    mb = MeshBuilder("RubblePile")

    # A broad mound gives the loose fragments a surface to settle on.
    for x, y, z, width, depth, height, mat in (
            (-.16, .05, .16, .63, .49, .39, "wood_dark"),
            (.28, -.06, .12, .51, .41, .27, "brick_rubble"),
            (.04, -.20, .09, .64, .32, .20, "concrete_grey")):
        verts = mb.add_ico(1, pos=(x, y, z), scale=(width, depth, height),
                           mat=p[mat], jitter=.19, rng=rng)
        for v in verts:
            v.co.z = max(0, v.co.z)

    # Broken edges read better at a distance than tiny bevels on perfect bricks.
    for i in range(33):
        t = i * 2.39996  # golden-angle spread
        d = math.sqrt(i / 32)
        x = .92 * d * math.cos(t) - .08
        y = .64 * d * math.sin(t) - .08
        z = max(0, .355 * (1 - (d/.74) ** 1.42))
        length = rng.uniform(.15, .36) * (1.17 - .72 * d)
        h = length * rng.uniform(.25, .70)
        mat = rng.choice(("timber", "plaster_worn", "wood_dark", "ash", "brick_rubble"))
        verts = mb.add_tapered_box((length, h * 1.4), (length * .81, h), h,
                                   (x, y, z + .4 * h), (rng.uniform(-.55, .33),
                                   rng.uniform(-.60, .63), t + .25), p[mat])
        for v in verts:
            v.co.x += h * rng.uniform(-.25, .23)
            v.co.z += h * rng.uniform(-.16, .20)
        # Ground peripheral fragments, but avoid collapsing faces into the floor.
        dz = min(v.co.z for v in verts) - z
        for v in verts:
            v.co.z -= dz

    splinter = [(-.54, -.046), (.45, -.046), (.36, -.019),
                (.51, -.013), (.29, .001), (.43, .016), (.40, .046), (-.54, .046)]
    for pos, rot, mat in (((.18, -.34, .31), (.12, -.36, .14), "wood_worn"),
                          ((-.30, -.09, .37), (.22, -.52, 2.92), "timber"),
                          ((.21, .12, .40), (-.33, -.21, .30), "wood_dark")):
        _relief(mb, splinter, .10, pos, p[mat], rot)
    # Twisted ends cut the outline of the pile against the lit wall.
    for x, d in ((.14, .13), (.23, .17)):
        mb.add_tube_path([(x, .04, .20), (x + d, .01, .60),
                          (x + d + .18, .02, .65), (x + d + .24, .04, .70)],
                         .011, segments=4, mat=p["metal_rust" if x < .2 else "metal_iron"])

    mb.finalize_object(uv_scale=1.4)
    export_glb("props/rubble_pile.glb", max_tris=800)


def build_interior_door():
    """Hinged wooden panel door leaf: pivot at (0,0,0), extends along Godot +Z (Blender -Y) width 1.22m, height 2.22m."""
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("InteriorDoor")

    door_w = 1.22
    door_h = 2.22
    door_t = 0.075

    # Outer stiles (hinge stile at y=0, latch stile at y=-door_w) + top/mid/bottom rails
    mb.add_box((door_t, 0.14, door_h), pos=(0.0, -0.07, door_h * 0.5), mat=p["wood_warm"])
    mb.add_box((door_t, 0.14, door_h), pos=(0.0, -(door_w - 0.07), door_h * 0.5), mat=p["wood_warm"])
    mb.add_box((door_t, door_w - 0.28, 0.16), pos=(0.0, -door_w * 0.5, door_h - 0.08), mat=p["wood_warm"])
    mb.add_box((door_t, door_w - 0.28, 0.16), pos=(0.0, -door_w * 0.5, 1.02), mat=p["wood_warm"])
    mb.add_box((door_t, door_w - 0.28, 0.20), pos=(0.0, -door_w * 0.5, 0.10), mat=p["wood_warm"])
    # Recessed inner wooden panels (thinner in X so light & charcoal catch the panel moulding!)
    mb.add_box((0.036, door_w - 0.26, 0.96), pos=(0.0, -door_w * 0.5, 1.58), mat=p["wood_worn"])
    mb.add_box((0.036, door_w - 0.26, 0.74), pos=(0.0, -door_w * 0.5, 0.57), mat=p["wood_worn"])
    # Center vertical mullion dividing upper & lower twin panels
    mb.add_box((0.058, 0.09, 1.86), pos=(0.0, -door_w * 0.5, 1.12), mat=p["wood_dark"])

    # Iron hinges on hinge edge (y = -0.02)
    for hz in (0.36, 1.84):
        mb.add_cylinder(0.018, 0.018, 0.11, segments=6, pos=(0.0, -0.01, hz), mat=p["metal_dark"])

    # Escutcheon plates + metal lever handles on both sides of latch stile
    hy = -(door_w - 0.14)
    mb.add_box((0.095, 0.06, 0.20), pos=(0.0, hy, 1.00), mat=p["metal_dark"])
    for sx in (-0.068, 0.068):
        mb.add_box((0.055, 0.028, 0.028), pos=(sx, hy, 1.03), mat=p["metal_iron"])
        mb.add_box((0.024, 0.12, 0.026), pos=(sx + (0.02 if sx > 0 else -0.02), hy + 0.05, 1.03), mat=p["metal_steel"])

    # Raised, chamfered panels visible on both sides as the door swings.
    for y in (-.35, -.87):
        for z, h in ((.575, .638), (1.58, .842)):
            mb.add_box((.064, .345, h), (0, y, z), mat=p["timber"], bevel=.015)
            mb.add_box((.067, .295, h-.07), (0, y, z), mat=p["wood_plank"])
    for x in (-.036, .036):
        mb.add_box((.017, 1.062, .049), (x, -.609, .082), mat=p["wood_dark"])
        mb.add_box((.016, .892, .022), (x, -.614, 1.065), mat=p["raw"])
    # Long splinters of exposed timber near the latch and kick rail.
    for side in (-1, 1):
        for y, z, width in ((-.18, .11, .18), (-.664, .089, .27), (-1.063, 1.08, .117)):
            _relief(mb, [(0, 0), (.32*width, -.01), (width, .015),
                         (.25*width, .016), (.1*width, .053), (.11*width, .015)],
                    .009, (side*.042, y, z), p["raw"], (0, 0, side*math.pi/2))

    mb.finalize_object(uv_scale=1.1)
    export_glb("props/interior_door.glb", max_tris=800)


def build_padlock_bar():
    """Iron hasp latch + heavy brass padlock mounted on locked InteriorDoor."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("PadlockBar")
    mb.add_box((0.15, 0.34, 0.09), pos=(0.0, -1.04, 1.15), mat=p["metal_iron"])
    mb.add_box((0.18, 0.14, 0.20), pos=(0.0, -1.10, 1.02), mat=p["metal_brass"], bevel=0.01)
    mb.add_box((0.12, 0.09, 0.09), pos=(0.0, -1.10, 1.14), mat=p["metal_steel"])
    mb.finalize_object(uv_scale=1.5)
    export_glb("props/padlock_bar.glb", max_tris=400)


def build_wall_breach_hole():
    """Flush jagged bombed outer-wall breach with dark shattered masonry rim & cold outdoor light slit
    (oriented for right outer wall wall_side=+1.0 where inner face is -X; flip Y 180 deg for left)."""
    reset_scene()
    p = palette()
    rng = random.Random(211)
    mb = MeshBuilder("WallBreachHole")

    # Flush recessed dark bombed opening pressed neatly into outer wall surface (no protruding shelf!)
    mb.add_box((0.12, 0.88, 1.04), pos=(0.04, 0.0, 1.14), mat=p["shadow_black"])
    # Cold misty sky draft slit deep inside the crack
    mb.add_box((0.03, 0.56, 0.72), pos=(-0.03, 0.0, 1.14), mat=p["window_glass"])

    # Slim flush jagged fractured masonry collar hugging the outer wall
    jagged_bricks = [
        (-0.02, -0.46, 0.76, (0.14, 0.14, 0.24)),
        (-0.01, -0.49, 1.10, (0.15, 0.15, 0.26)),
        (-0.02, -0.44, 1.44, (0.14, 0.14, 0.24)),
        (-0.02, 0.46, 0.80, (0.14, 0.15, 0.24)),
        (-0.01, 0.48, 1.16, (0.15, 0.14, 0.26)),
        (-0.02, 0.43, 1.48, (0.14, 0.14, 0.22)),
        (-0.02, -0.18, 1.68, (0.14, 0.32, 0.14)),
        (-0.02, 0.18, 1.66, (0.14, 0.34, 0.13)),
        (-0.02, -0.20, 0.58, (0.15, 0.34, 0.14)),
        (-0.02, 0.20, 0.60, (0.14, 0.32, 0.13)),
    ]
    for bx, by, bz, bsz in jagged_bricks:
        mb.add_box(bsz, pos=(bx, by, bz), rot=(rng.uniform(-0.12, 0.12), rng.uniform(-0.05, 0.05), 0.0), mat=p["brick_rubble"])

    # Small pile of fallen dark bricks tucked cleanly against baseboard (-X interior)
    for fx, fy, rz in ((-0.16, -0.20, 0.4), (-0.22, 0.14, -0.6), (-0.14, 0.28, 0.9), (-0.28, -0.04, 0.2)):
        mb.add_box((0.16, 0.10, 0.075), pos=(fx, fy, 0.038), rot=(0.04, -0.04, rz), mat=p["brick_rubble"])

    mb.finalize_object(uv_scale=1.3)
    export_glb("props/wall_breach_hole.glb", max_tris=800)


def build_wall_breach_boards():
    """Salvaged wooden planks nailed across a patched wall breach (interior face on -X for wall_side=+1.0)."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("WallBreachBoards")

    # Backing sealed timber plug inside hole
    mb.add_box((0.14, 1.02, 1.16), pos=(0.02, 0.0, 1.14), mat=p["wood_dark"])
    # 5 uneven horizontal salvaged planks on interior face (-X)
    plank_specs = [
        (0.66, 0.04, 1.24, p["wood_plank"]),
        (0.90, -0.05, 1.20, p["wood_warm"]),
        (1.14, 0.03, 1.26, p["wood_plank"]),
        (1.38, -0.03, 1.18, p["wood_worn"]),
        (1.62, 0.05, 1.22, p["wood_warm"]),
    ]
    for pz, rx, plen, pmat in plank_specs:
        mb.add_box((0.055, plen, 0.175), pos=(-0.10, 0.0, pz), rot=(rx, 0.0, 0.0), mat=p["wood_plank"] if pmat is None else pmat)
        # Iron nail heads at both plank ends
        for ny in (-plen * 0.42, plen * 0.42):
            mb.add_box((0.02, 0.025, 0.025), pos=(-0.132, ny, pz), mat=p["metal_dark"])

    # Heavy diagonal reinforcement cross-brace
    mb.add_box((0.06, 0.15, 1.26), pos=(-0.155, 0.0, 1.14), rot=(0.48, 0.0, 0.0), mat=p["wood_dark"])

    mb.finalize_object(uv_scale=1.2)
    export_glb("props/wall_breach_boards.glb", max_tris=800)


def build_hiding_alcove():
    """Deep shadowed recessed masonry/timber hiding niche against back wall."""
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("HidingAlcove")

    # Pitch-black deep shadow backing & floor shadow threshold
    mb.add_box((1.16, 0.12, 2.24), pos=(0.0, 0.18, 1.12), mat=p["shadow_black"])
    mb.add_box((1.30, 0.88, 0.018), pos=(0.0, -0.32, 0.009), mat=p["shadow_black"])

    # Flanking recessed masonry pilasters with corbel caps
    for sx in (-0.64, 0.64):
        mb.add_box((0.18, 0.44, 2.28), pos=(sx, -0.02, 1.14), mat=p["concrete_grey"])
        mb.add_box((0.23, 0.48, 0.14), pos=(sx, -0.03, 0.07), mat=p["wood_dark"])  # plinth
        mb.add_box((0.22, 0.50, 0.12), pos=(sx, -0.04, 2.24), mat=p["wood_dark"])  # capital
    # Heavy weathered timber header beam
    mb.add_box((1.54, 0.52, 0.22), pos=(0.0, -0.04, 2.38), mat=p["wood_dark"], bevel=0.01)

    # A sagging valance with a torn side curtain leaves a clear pocket at the center.
    rng = random.Random(71)

    def pleat(fx, fy, u, v):
        return .036*math.sin(u*27 + v*.68) + .019*math.cos(u*15 - v)

    curtain = mb.add_grid_sheet(1.16, .45, 15, 2, pos=(0, -.18, 2.015),
                                rot=(math.pi/2, 0, 0), mat=p["fabric_tarp"],
                                z_fn=pleat, thickness=.027)
    for i, vertex in enumerate(curtain):
        col, row = i % 16, (i // 16) % 3
        if row == 0:
            vertex.co.z += .108*math.sin(col*.27 + 1.11) + .026*math.cos(col*7.98)
    for i in range(5):
        h = rng.uniform(1.32, 1.99)
        x = .284 + i*.065
        _relief(mb, [(-.054, 0), (.041, -.078), (-.018, -h*.54), (.071, -h),
                     (-.014, -h+.087), (-.067, -.53*h)], .036,
                (x, -.223-.041*(i%2), 2.18), p["fabric_tarp" if i%2 else "fabric_sofa"])
    for x, length, angle in ((-.453, 1.15, .217), (-.56, .771, -.16)):
        plank = mb.add_box((.119, .044, length), (x, -.286, .495*length),
                           (.08, angle, .15), mat=p["wood_worn"])
        low = min(v.co.z for v in plank)
        for v in plank:
            v.co.z -= low
    for side in (-1, 1):
        for z in (.17, 2.117):
            mb.add_box((.205, .454, .044), (side*.64, -.023, z), mat=p["ash"])
    for i in range(5):
        mb.add_box((.125, .085, .043), (-.73+i*.083, -.451, .023),
                   (0, 0, i*1.28), mat=p["concrete_grey" if i%2 else "ash"])

    mb.finalize_object(uv_scale=1.1)
    export_glb("props/hiding_alcove.glb", max_tris=800)


def build_loot_bundle():
    """Battered salvage crate + slumped canvas supply sack & strapped roll."""
    reset_scene()
    p = _interior_palette()
    rng = random.Random(303)
    mb = MeshBuilder("LootBundle")

    # Open/battered wooden salvage crate
    mb.add_box((0.56, 0.42, 0.26), pos=(-0.12, 0.02, 0.13), rot=(0.0, 0.0, 0.10), mat=p["wood_warm"])
    mb.add_box((0.60, 0.46, 0.045), pos=(-0.12, 0.02, 0.24), rot=(0.0, 0.0, 0.10), mat=p["wood_dark"])
    # Slumped tied burlap/canvas supply sack beside crate
    verts = mb.add_ico(0.22, subdivisions=2, pos=(0.24, -0.04, 0.17), scale=(1.08, 0.92, 0.85), mat=p["fabric_sack"], jitter=0.092, rng=rng)
    for v in verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
    mb.add_cylinder(0.06, 0.09, 0.08, segments=7, pos=(0.24, -0.04, 0.35), mat=p["fabric_sack"])
    # Rolled tarp/cloth strapped on top of crate
    mb.add_cylinder(0.075, 0.075, 0.44, segments=8, pos=(-0.10, 0.0, 0.33), rot=(0.0, math.pi * 0.5, 0.28), mat=p["fabric_blanket"])

    # Buckled cloth straps, cinched bundle and paper shipping label.
    frame = mb._xform((-.10, 0, .33), (0, 0, .28))
    for sign in (-1, 1):
        mb.add_cylinder(.081, .081, .037, segments=8,
                        pos=frame @ Vector((.13*sign, 0, 0)),
                        rot=(0, math.pi/2, .28), cap_ends=False, mat=p["raw"])
    mb.add_cylinder(.084, .07, .033, segments=7, pos=(.24, -.04, .328), mat=p["wood_dark"])
    mb.add_tube_path([(.252, -.108, .334), (.269, -.24, .251), (.284, -.25, .133)],
                     .011, segments=4, mat=p["raw"])
    frame = mb._xform((-.12, .02, .13), (0, 0, .10))
    for x in (-.221, .221):
        mb.add_box((.043, .031, .237), frame @ Vector((x, -.211, 0)),
                   (0, 0, .10), mat=p["timber"])
    mb.add_box((.159, .012, .108), frame @ Vector((-.058, -.212, -.01)),
               (0, .089, .10), mat=p["linen"])
    mb.add_box((.129, .013, .018), frame @ Vector((-.058, -.216, .006)),
               (0, .089, .10), mat=p["paper_clutter"])
    for i in range(3):
        mb.add_box((.26, .20, .012), (.12-i*.034, -.276, .007 + .011*i),
                   (0, 0, .47-i*.38), mat=p["paper_clutter" if i%2 else "linen"])

    mb.finalize_object(uv_scale=1.4)
    export_glb("props/loot_bundle.glb", max_tris=800)


def build_exit_signpost():
    """Night evacuation street signpost with arrow board & stacked sandbags."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("ExitSignpost")

    # Leaning wooden post
    mb.add_box((0.10, 0.10, 2.08), pos=(0.0, 0.85, 1.04), rot=(0.0, 0.04, 0.0), mat=p["wood_dark"])
    # High-visibility chalk-orange arrow exit plank (`Sign_Accent`)
    mb.add_box((0.94, 0.061, 0.31), pos=(0.06, 0.78, 1.84), rot=(0.0, -0.045, 0.0), mat=p["wood_worn"], bevel=0.015)
    mb.add_box((0.51, 0.009, 0.04), pos=(0.07, 0.744, 1.84), rot=(0.0, -0.045, 0.0), mat=p["sign_accent"])
    for side in (-1, 1):
        mb.add_box((0.19, 0.012, 0.041), pos=(0.28, 0.743, 1.85 + side * 0.05),
                   rot=(0.0, 0.61 * side, 0.0), mat=p["sign_accent"])
        mb.add_cylinder(0.017, 0.017, 0.019, 6, pos=(-0.31, 0.745, 1.831 + side * 0.08),
                        rot=(math.pi/2, 0, 0), mat=p["metal_steel"])
    # Low stacked sandbags at street edge
    bag_positions = [
        (-0.34, 0.55, 0.09, 0.12),
        (0.02, 0.52, 0.09, -0.08),
        (0.36, 0.56, 0.09, 0.15),
        (-0.16, 0.56, 0.24, -0.06),
        (0.20, 0.55, 0.24, 0.09),
    ]
    for bx, by, bz, rz in bag_positions:
        mb.add_box((0.36, 0.22, 0.15), pos=(bx, by, bz), rot=(0.0, 0.0, rz), mat=p["fabric_sack"], bevel=0.04)

    mb.finalize_object(uv_scale=1.2)
    export_glb("props/exit_signpost.glb", max_tris=800)


# ---- MELEE WEAPONS (origin at right-hand grip; extends forward along Godot +Z = Blender -Y!) ----

def build_weapon_shovel():
    reset_scene()
    p = palette()
    mb = MeshBuilder("WeaponShovel")

    # Wooden shaft running along Blender -Y (Godot +Z) from rear grip (+0.26) to blade socket (-0.54)
    mb.add_cylinder(0.020, 0.022, 0.82, segments=8, pos=(0.0, -0.14, 0.0), rot=(math.pi * 0.5, 0.0, 0.0), mat=p["wood_warm"])
    # D-grip handle at rear (+Y)
    mb.add_box((0.025, 0.09, 0.025), pos=(0.0, 0.30, 0.045), mat=p["wood_dark"])
    mb.add_box((0.025, 0.09, 0.025), pos=(0.0, 0.30, -0.045), mat=p["wood_dark"])
    mb.add_box((0.028, 0.028, 0.12), pos=(0.0, 0.35, 0.0), mat=p["wood_dark"])
    # Riveted iron socket collar
    mb.add_cylinder(0.028, 0.024, 0.14, segments=8, pos=(0.0, -0.54, 0.0), rot=(math.pi * 0.5, 0.0, 0.0), mat=p["metal_iron"])
    # Tapered steel spade blade
    mb.add_tapered_box((0.18, 0.018), (0.14, 0.012), 0.20, pos=(0.0, -0.68, 0.0), rot=(math.pi * 0.5, 0.0, 0.0), mat=p["metal_steel"])
    mb.add_tapered_box((0.14, 0.012), (0.04, 0.006), 0.08, pos=(0.0, -0.82, 0.0), rot=(math.pi * 0.5, 0.0, 0.0), mat=p["metal_steel"])

    mb.finalize_object(uv_scale=2.0)
    export_glb("props/weapon_shovel.glb", max_tris=400)


def build_weapon_crowbar():
    reset_scene()
    p = palette()
    mb = MeshBuilder("WeaponCrowbar")

    # Hexagonal forged iron bar with curved claw hook at front (-Y) and angled chisel rear (+Y)
    pts = [
        (0.0, 0.16, 0.02),
        (0.0, 0.10, 0.0),
        (0.0, -0.38, 0.0),
        (0.0, -0.48, -0.03),
        (0.0, -0.52, -0.10),
        (0.0, -0.47, -0.15),
    ]
    mb.add_tube_path(pts, radius=[0.014, 0.018, 0.018, 0.018, 0.016, 0.012], segments=6, mat=p["metal_rust"])
    # Flat wedge tip at rear
    mb.add_box((0.034, 0.06, 0.010), pos=(0.0, 0.18, 0.028), rot=(0.26, 0.0, 0.0), mat=p["metal_steel"])

    mb.finalize_object(uv_scale=2.2)
    export_glb("props/weapon_crowbar.glb", max_tris=400)


def build_weapon_knife():
    reset_scene()
    p = palette()
    mb = MeshBuilder("WeaponKnife")

    # Wrapped grip handle at origin (0,0,0)
    mb.add_box((0.026, 0.13, 0.034), pos=(0.0, 0.01, 0.0), mat=p["wood_dark"], bevel=0.004)
    # Pommel cap & crossguard
    mb.add_box((0.030, 0.018, 0.038), pos=(0.0, 0.08, 0.0), mat=p["metal_iron"])
    mb.add_box((0.036, 0.016, 0.085), pos=(0.0, -0.06, 0.0), mat=p["metal_iron"])
    # Tapered combat steel blade pointing along -Y (Godot +Z)
    mb.add_tapered_box((0.008, 0.044), (0.005, 0.036), 0.18, pos=(0.0, -0.16, 0.004), rot=(math.pi * 0.5, 0.0, 0.0), mat=p["metal_steel"])
    mb.add_tapered_box((0.005, 0.036), (0.002, 0.004), 0.075, pos=(0.0, -0.285, 0.008), rot=(math.pi * 0.5, 0.0, 0.0), mat=p["metal_steel"])

    mb.finalize_object(uv_scale=3.0)
    export_glb("props/weapon_knife.glb", max_tris=400)


# =============================================================================
# 3. INTERIOR DECORATIVE LOW-POLY PROPS (pure visual, non-blocking)
# =============================================================================

def build_prop_radiator():
    """Old multi-fin cast-iron wall radiator."""
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("PropRadiator")

    # Tapered fluted sections, painted but with cast iron visible in the seams.
    for i in range(10):
        x = -.45 + i * .10
        mb.add_box((.068, .13, .62), (x, 0, .42), mat=p["med_white"], bevel=.022)
        mb.add_box((.022, .026, .46), (x, -.062, .42), mat=p["ash"])
    for z in (.18, .66):
        mb.add_cylinder(.035, .035, 1.07, segments=6, pos=(0, 0, z),
                        rot=(0, math.pi / 2, 0), mat=p["metal_dark"])
    mb.add_tube_path([(-.60, 0, 0), (-.60, 0, .60), (-.58, 0, .66), (-.50, 0, .66)],
                     .02, segments=6, mat=p["metal_iron"])
    mb.add_tube_path([(.50, 0, .18), (.61, 0, .18), (.68, 0, .12), (.68, 0, 0)],
                     .021, segments=6, mat=p["metal_iron"])
    mb.add_cylinder(.044, .044, .058, segments=8, pos=(-.60, 0, .57), mat=p["metal_rust"])
    mb.add_cylinder(.061, .061, .023, segments=8, pos=(-.60, -.056, .57),
                    rot=(math.pi / 2, 0, 0), mat=p["metal_rust"])
    for x in (-.35, .35):
        mb.add_tapered_box((.10, .17), (.07, .13), .14, (x, 0, .07), mat=p["metal_iron"])

    mb.finalize_object(uv_scale=1.5)
    export_glb("props/prop_radiator.glb", max_tris=800)


def build_prop_broken_sofa():
    """Saggy, worn-out abandoned 2-seater sofa."""
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("PropBrokenSofa")

    # Exposed wooden base frame & 4 squat legs (one slightly crooked!)
    for lx, ly in ((-0.76, -0.32), (0.76, -0.32), (-0.76, 0.32), (0.76, 0.32)):
        mb.add_box((0.07, 0.07, 0.14), pos=(lx, ly, 0.07), mat=p["wood_dark"])
    mb.add_box((1.62, 0.74, 0.18), pos=(0.0, 0.0, 0.22), mat=p["fabric_sofa"])

    # Collapsed sprung back, split into three padded sections.
    for i in range(3):
        x = (i - 1) * .52
        mb.add_box((.53, .22, .65 - .052 * i), (x, .25, .59 - .021 * i),
                   (-.16 - .046 * i, .04 * i, 0), mat=p["fabric_sofa"], bevel=.058)
        for z in (.55, .71):
            mb.add_ico(.018, pos=(x, .133 + (z - .55) * .18, z),
                       scale=(1.0, .85, 1.0), mat=p["fabric_tarp"])
    for side in (-1, 1):
        mb.add_box((.21, .74, .42), (side * .78, -.02, .46), (0, .09 * side, 0),
                   mat=p["fabric_sofa"], bevel=.049)
        mb.add_box((.68, .58, .14), (side * .35, -.10, .37), (-.05, .05 * side, -.044 * side),
                   mat=p["fabric_sack"] if side < 0 else p["fabric_sofa"], bevel=.042)
    # Linen thrown over one arm and trailing over the sprung edge.
    _cloth(mb, -.392, .53, [(-.48, .12), (-.48, .146), (-.452, .31),
                           (-.394, .45), (-.24, .473), (.135, .47)],
           9, p["fabric_blanket"], p["linen"], 15)
    mb.add_box((.33, .164, .31), (.46, -.034, .586), (-.36, -.48, -.21),
               mat=p["fabric_sack"], bevel=.073)
    mb.add_box((1.53, .038, .049), (0, -.375, .143), (0, .014, 0), mat=p["timber"])

    mb.finalize_object(uv_scale=1.1)
    export_glb("props/prop_broken_sofa.glb", max_tris=800)


def build_prop_wood_table_chair():
    """Weathered wooden dining table + slightly askew slatted chair + tin mug."""
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("PropWoodTableChair")

    # Table centered at X = -0.12
    tx = -0.12
    mb.add_box((1.06, 0.68, 0.055), pos=(tx, 0.0, 0.74), mat=p["wood_plank"], bevel=0.006)
    mb.add_box((0.94, 0.56, 0.08), pos=(tx, 0.0, 0.68), mat=p["wood_dark"])
    for lx in (-0.46, 0.46):
        for ly in (-0.27, 0.27):
            mb.add_box((0.06, 0.06, 0.72), pos=(tx + lx, ly, 0.36), mat=p["wood_dark"])
    # Repaired dining table with a linen runner and an abandoned place setting.
    _cloth(mb, tx - .052, .68, [(-.379, .49), (-.379, .54), (-.372, .69),
                                (-.336, .793), (-.16, .79), (.33, .789)],
           12, p["linen"], p["fabric_sack"], 8)
    _bottle(mb, tx - .41, .19, .768, .31, p["metal_iron"])
    mb.add_cylinder(.043, .073, .055, segments=8, pos=(tx + .056, -.17, .828), mat=p["fabric_sack"])
    mb.add_tube_path([(tx - .25, -.079, .886), (tx - .297, -.079, .883),
                      (tx - .297, -.079, .834), (tx - .25, -.079, .834)],
                     .006, segments=4, mat=p["metal_steel"])
    # Tin mug & folded paper on table
    mb.add_cylinder(0.04, 0.042, 0.095, segments=8, pos=(tx - 0.22, -0.08, 0.846), mat=p["metal_steel"])
    mb.add_box((0.22, 0.16, 0.008), pos=(tx + 0.16, 0.06, 0.805), rot=(0.0, 0.0, 0.22), mat=p["paper_clutter"])

    # Askew wooden chair tucked on right side (X = +0.58)
    cx, cy, crot = 0.62, -0.14, -0.67
    ca, sa = math.cos(crot), math.sin(crot)

    def cpos(lx, ly, lz):
        return (cx + lx * ca - ly * sa, cy + lx * sa + ly * ca, lz)

    mb.add_box((0.40, 0.40, 0.045), pos=cpos(0.0, 0.0, 0.44), rot=(0.0, 0.0, crot), mat=p["wood_warm"])
    for lx in (-0.17, 0.17):
        for ly in (-0.17, 0.17):
            h = 0.88 if lx > 0 else 0.43
            mb.add_box((0.042, 0.042, h), pos=cpos(lx, ly, h * 0.5), rot=(0.0, 0.0, crot), mat=p["wood_dark"])
    mb.add_box((0.035, 0.34, 0.08), pos=cpos(0.17, 0.0, 0.82), rot=(0.0, 0.0, crot), mat=p["wood_warm"])
    mb.add_box((0.035, 0.34, 0.06), pos=cpos(0.17, 0.0, 0.65), rot=(0.0, 0.0, crot), mat=p["wood_warm"])

    for ly in (-.09, 0, .09):
        mb.add_box((.025, .024, .32), cpos(.17, ly, .61), (0, 0, crot), mat=p["timber"])
    for ly in (-.17, .17):
        mb.add_box((.36, .036, .031), cpos(0, ly, .20), (0, 0, crot), mat=p["timber"])
    mb.finalize_object(uv_scale=1.2)
    export_glb("props/prop_wood_table_chair.glb", max_tris=800)


def build_prop_empty_crates():
    """Stacked weathered wooden supply crates."""
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("PropEmptyCrates")

    def add_crate(size, pos, angle, color, broken=False):
        sx, sy, sz = size
        frame = mb._xform(pos, (0, 0, angle))

        def plank(dims, local_pos, material, pitch=0):
            mb.add_box(dims, frame @ Vector(local_pos), (0, pitch, angle), mat=p[material])

        # Thin corner uprights around an open-topped slatted crate.
        for sign in (-1, 1):
            for side in (-1, 1):
                plank((.046, .052, sz), (sign * (sx/2-.038), side * (sy/2-.04), 0), "wood_dark")
            plank((.022, sy, sz), (sign * (sx/2-.012), 0, 0), color)
        plank((sx, sy, .024), (0, 0, -.5 * sz + .012), "wood_dark")
        plank((sx, .026, sz), (0, sy/2, 0), color)
        for i in (-1, 0, 1):
            if broken and i == 1:
                _relief(mb, [(-sx/2, 0), (.08, 0), (-.03, .017), (.04, .05), (-.09, .073),
                             (-.073, .10), (-sx/2, .10)], .028, frame @ Vector((0, -sy/2, sz/6)),
                        p[color], (0, 0, angle))
            else:
                plank((sx, .026, sz/3 - .018), (0, -sy/2, i * sz/3), color)
        for sign in (-1, 1):
            plank((.044, .026, sz), (sign * .43 * sx, -sy/2 - .018, 0), "wood_dark")
        if not broken:
            plank((sx * .92, .027, .054), (0, -sy/2 - .021, 0), "raw", -.54)
            plank((.126, .008, .055), (sx*.18, -sy/2 - .022, -sz/3), "paper_clutter")
            for i in (-1, 0, 1):
                plank((sx-.02, sy/3 - .016, .022), (0, i*sy/3, sz/2-.011), "wood_worn")

    add_crate((.56, .48, .46), (-.18, .02, .23), .08, "timber")
    add_crate((.46, .42, .40), (.37, -.06, .20), -.20, "wood_worn")
    add_crate((.44, .38, .36), (-.14, .04, .64), .22, "raw", broken=True)
    for i in (0, 1):
        mb.add_box((.07, .117, .46), (-.20 + i * .14, .07, .716),
                   (.12, .32 * (i-.7), .17), mat=p["wood_plank" if i else "wood_warm"])

    mb.finalize_object(uv_scale=1.3)
    export_glb("props/prop_empty_crates.glb", max_tris=800)


def build_prop_tilted_frame(subject="lake"):
    """Layered cut-paper scenes in different salvaged frames."""
    reset_scene()
    p = _interior_palette()
    name, filename, tilt, width, height = {
        "lake": ("PropTiltedFrame", "prop_tilted_frame", .082, .76, .58),
        "portrait": ("PropFramePortrait", "prop_frame_portrait", -.047, .53, .70),
        "town": ("PropFrameTown", "prop_frame_town", -.091, .91, .49),
    }[subject]
    mb = MeshBuilder(name)
    rot = (0, tilt, 0)
    frame = mb._xform(rot=rot)
    for inset, y, depth, mat in ((0, -.032, .05, "wood_dark"),
                                 (.06, -.052, .018, "raw"),
                                 (.08, -.061, .016, "timber"),
                                 (.13, -.069, .013, "ash")):
        mb.add_box((width-inset, depth, height-inset), (0, y, 0), rot, mat=p[mat])
    mb.add_tube_path([(-width*.31, -.018, height*.42), (0, -.016, height*.68),
                      (width*.31, -.018, height*.42)], .007, segments=4, mat=p["wood_dark"])

    def paint(curve, y, mat):
        _relief(mb, curve, .005, (0, y, 0), p[mat], rot)

    if subject == "portrait":
        # A family keepsake in an oval cut-out mat. Hair and collar overlap the profile.
        for rx, rz, depth, color in ((.173, .252, -.080, "timber"), (.162, .241, -.086, "linen")):
            paint([(rx * math.cos(i*math.pi/12), rz * math.sin(i*math.pi/12))
                   for i in range(24)], depth, color)
        paint([(-.10, -.145), (-.058, -.198), (-.01, -.218), (.063, -.20),
               (.103, -.156), (.035, -.087), (.026, -.048), (.074, -.04),
               (.077, -.018), (.083, -.015), (.077, -.006), (.095, .005),
               (.075, .043), (.075, .083), (.041, .127), (-.039, .139),
               (-.087, .043), (-.057, -.027), (-.042, -.084)], -.092, "timber")
        paint([(-.056, -.048), (-.076, -.016), (-.103, .009), (-.104, .05),
               (-.088, .068), (-.091, .107), (-.057, .153), (-.003, .163),
               (.047, .145), (.078, .088), (.032, .081), (.015, .058),
               (-.032, .039)], -.099, "wood_dark")
        paint([(-.105, -.143), (-.047, -.197), (.008, -.219), (.06, -.20),
               (.104, -.156), (.037, -.107), (-.014, -.139), (-.049, -.092)],
              -.102, "wood_dark")
    elif subject == "town":
        # A roofline seen from the river, behind the arches of an old bridge.
        paint([(-.385, -.17), (.385, -.17), (.385, .043), (.296, .043),
               (.296, .094), (.238, .094), (.238, .057), (.164, .057),
               (.164, -.01), (.084, -.01), (.084, .076), (.06, .161),
               (.033, .076), (.033, .02), (-.075, .02), (-.075, .049),
               (-.117, .091), (-.181, .049), (-.181, -.01), (-.273, -.01),
               (-.273, .065), (-.385, .065)], -.081, "ruin_dark")
        paint([(-.384, -.172), (.384, -.172), (.384, -.079), (-.384, -.079)],
              -.086, "paper_clutter")
        for i in range(4):
            x = -.384 + .192*i
            paint([(x, -.026), (x+.192, -.026), (x+.192, -.151),
                   (x+.163, -.151), (x+.153, -.095), (x+.124, -.067),
                   (x+.069, -.067), (x+.034, -.095), (x+.021, -.151),
                   (x, -.151)], -.092, "wood_dark")
        for x, z in ((-.322, .024), (-.157, .011), (-.099, .011), (.062, .043),
                     (.198, .016), (.26, .016), (.26, .062)):
            mb.add_box((.016, .006, .026), frame @ Vector((x, -.087, z)), rot, mat=p["linen"])
    else:
        mb.add_cylinder(.054, .054, .005, segments=12, pos=frame @ Vector((.092, -.078, .085)),
                        rot=(math.pi/2, tilt, 0), mat=p["linen"])
        paint([(-.31, -.22), (.31, -.22), (.31, .044), (.168, -.017), (.074, .005),
               (-.053, -.066), (-.18, .034), (-.31, .014)], -.081, "ruin_dark")
        paint([(-.31, -.21), (.24, -.21), (.046, -.156), (.175, -.102), (-.31, -.10)],
              -.085, "concrete_grey")
        paint([(-.31, -.21), (.31, -.21), (.31, -.067), (.11, -.159), (-.035, -.19),
               (-.124, -.115), (-.31, -.035)], -.09, "wood_dark")
        for x, height in ((-.217, .18), (-.157, .10), (.258, .048)):
            paint([(x-.049, -.108), (x+.049, -.108), (x+.023, -.04), (x+.041, -.046),
                   (x+.016, .006), (x+.027, .003), (x, height), (x-.034, .005),
                   (x-.023, .005), (x-.042, -.054), (x-.02, -.043)], -.094, "wood_dark")

    mb.finalize_object(uv_scale=1.5)
    export_glb("props/" + filename + ".glb", max_tris=500)


def build_prop_floor_clutter():
    """Low-profile scattered wartime room clutter: newspapers, dented bucket, tins, fallen board."""
    reset_scene()
    p = _interior_palette()
    mb = MeshBuilder("PropFloorClutter")

    # Scattered yellowed newspapers
    mb.add_box((0.30, 0.22, 0.008), pos=(-0.38, -0.12, 0.005), rot=(0.0, 0.0, 0.42), mat=p["paper_clutter"])
    mb.add_box((0.26, 0.20, 0.008), pos=(-0.20, 0.08, 0.005), rot=(0.0, 0.0, -0.35), mat=p["paper_clutter"])
    mb.add_box((0.24, 0.18, 0.008), pos=(0.28, -0.18, 0.005), rot=(0.0, 0.0, 0.78), mat=p["paper_clutter"])
    # Dented metal bucket tipped slightly on its side
    mb.add_cylinder(0.10, 0.135, 0.26, segments=8, pos=(0.38, 0.14, 0.138), rot=(0.0, 0.08, 0.0), mat=p["metal_iron"])
    # Empty tin cans & fallen wooden plank
    mb.add_cylinder(0.042, 0.042, 0.11, segments=7, pos=(0.06, -0.04, 0.055), mat=p["metal_steel"])
    mb.add_cylinder(0.038, 0.038, 0.10, segments=7, pos=(0.14, -0.12, 0.038), rot=(math.pi * 0.5, 0.0, 0.6), mat=p["metal_rust"])
    mb.add_box((0.68, 0.11, 0.025), pos=(-0.06, 0.22, 0.015), rot=(0.0, 0.0, -0.24), mat=p["wood_plank"])

    # Rusted pail with bail and rolled rim, then blown scraps and plaster chips.
    mb.add_tube_path([(.265, .14, .22), (.26, .142, .323), (.322, .15, .393),
                      (.461, .15, .393), (.53, .14, .337), (.52, .14, .218)],
                     .007, segments=4, mat=p["metal_steel"])
    mb.add_cylinder(.143, .143, .017, segments=8, pos=(.39, .14, .263),
                    rot=(0, .08, 0), mat=p["metal_steel"], cap_ends=False)
    mb.add_cylinder(.125, .125, .009, segments=8, pos=(.39, .14, .267),
                    rot=(0, .08, 0), mat=p["metal_dark"])
    _bottle(mb, -.13, -.055, 0, .244, p["metal_iron"])
    rng = random.Random(73)
    for i in range(13):
        x, y = rng.uniform(-.74, .69), rng.uniform(-.48, .13)
        h = rng.uniform(.008, .047)
        mb.add_tapered_box((h*3, h*1.5), (h*.7, h*.9), h, (x, y, .5*h),
                           (0, 0, rng.random() * 6), mat=p["ash" if i%3 else "timber"])
    for i in range(4):
        mb.add_box((.207, .14, .006), (-.4 + i * .04, -.08, .017 + i * .006),
                   (0, 0, -.21 * i), mat=p["linen" if i%2 else "paper_clutter"])

    mb.finalize_object(uv_scale=1.6)
    export_glb("props/prop_floor_clutter.glb", max_tris=600)


def main():
    print("=== Generating Stage 6 Facilities & Props (.glb) ===")
    build_simple_workshop()
    build_bed_facility()
    build_crude_stove()
    build_simple_heater()
    build_rainwater_collector()
    build_radio_facility()

    _build_cabinet_common("props/scavenge_cabinet.glb", is_medical=False)
    _build_cabinet_common("props/medicine_cabinet.glb", is_medical=True)
    build_rubble_pile()
    build_interior_door()
    build_padlock_bar()
    build_wall_breach_hole()
    build_wall_breach_boards()
    build_hiding_alcove()
    build_loot_bundle()
    build_exit_signpost()

    build_weapon_shovel()
    build_weapon_crowbar()
    build_weapon_knife()

    build_prop_radiator()
    build_prop_broken_sofa()
    build_prop_wood_table_chair()
    build_prop_empty_crates()
    for subject in ("lake", "portrait", "town"):
        build_prop_tilted_frame(subject)
    build_prop_floor_clutter()
    print("=== Facilities & Props complete! ===")


if __name__ == "__main__":
    main()
