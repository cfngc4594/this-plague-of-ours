"""
Headless Blender 5.1 generator for architectural elements (staircase, ladder,
window frame, hanging lamp) and exterior war-torn skyline silhouettes (.glb, < 800 tris each).

Run:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python tools/blender/generate_architecture.py
"""

import math
import random
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_utils import MeshBuilder, export_glb, palette, reset_scene


def build_staircase_wood():
    """
    Standard 3.2m run (X in [-1.6..+1.6]) x 3.2m rise (Blender Z in [0..3.2], Godot Y in [0..3.2]),
    depth 1.12m centered at Y=0. Origin at (0, 0, 0) bottom-center of the run.
    """
    reset_scene()
    p = palette()
    mb = MeshBuilder("StaircaseWood")

    x0, x1 = -1.6, 1.6
    y0, y1 = 0.0, 3.2
    dx = x1 - x0
    dy = y1 - y0
    slope_len = math.hypot(dx, dy)
    slope_ang = math.atan2(dy, dx)  # rotation around Blender Y -> tilts +X up! Wait: check rotation sign!
    # In Blender right-handed coords, rotating around +Y by -slope_ang moves (+1, 0, 0) to (cos, 0, +sin)!
    rot_y = -slope_ang
    depth = 1.12

    # 14 wooden treads with slight overhang nosing
    steps = 14
    tread_w = dx / steps
    step_h = dy / steps
    for i in range(steps):
        sx = x0 + (i + 0.5) * tread_w
        sz = y0 + (i + 1.0) * step_h
        mb.add_box((tread_w + 0.055, depth, 0.068), pos=(sx, 0.0, sz - 0.034), mat=p["wood_plank"])

    # Twin sloped heavy timber stringers (front -Y and back +Y)
    for side_y in (-depth * 0.48, depth * 0.48):
        mb.add_box((slope_len + 0.14, 0.085, 0.25), pos=(0.0, side_y, dy * 0.5 - 0.09), rot=(0.0, rot_y, 0.0), mat=p["wood_dark"])

    # Front sloped handrail & balusters (front of staircase is Blender -Y -> Godot +Z)
    rail_y = -depth * 0.48
    mb.add_box((slope_len + 0.16, 0.085, 0.075), pos=(0.0, rail_y, dy * 0.5 + 0.90), rot=(0.0, rot_y, 0.0), mat=p["wood_warm"])
    # Mid parallel safety bar
    mb.add_box((slope_len + 0.06, 0.045, 0.045), pos=(0.0, rail_y, dy * 0.5 + 0.48), rot=(0.0, rot_y, 0.0), mat=p["wood_dark"])

    # Bottom & top heavy newel posts with caps
    mb.add_box((0.095, 0.095, 1.02), pos=(x0 + 0.05, rail_y, 0.51), mat=p["wood_dark"])
    mb.add_box((0.12, 0.12, 0.05), pos=(x0 + 0.05, rail_y, 1.04), mat=p["wood_warm"])
    mb.add_box((0.095, 0.095, 1.02), pos=(x1 - 0.05, rail_y, dy + 0.51), mat=p["wood_dark"])
    mb.add_box((0.12, 0.12, 0.05), pos=(x1 - 0.05, rail_y, dy + 1.04), mat=p["wood_warm"])

    # 6 intermediate vertical balusters along slope
    for b in range(1, 7):
        t = b / 7.0
        bx = x0 + t * dx
        bz = y0 + t * dy
        mb.add_box((0.048, 0.048, 0.92), pos=(bx, rail_y, bz + 0.46), mat=p["wood_dark"])

    # Upper landing safety guardrail spanning the open stairwell along front edge (Blender Y = -0.62 -> Godot Z = -0.24 relative to -0.86)
    guard_x0 = x0 - 0.08
    guard_x1 = x1 - 0.36
    guard_len = guard_x1 - guard_x0
    guard_cx = (guard_x0 + guard_x1) * 0.5
    guard_y = -0.62
    mb.add_box((guard_len, 0.085, 0.075), pos=(guard_cx, guard_y, dy + 0.93), mat=p["wood_warm"])
    mb.add_box((guard_len, 0.05, 0.05), pos=(guard_cx, guard_y, dy + 0.48), mat=p["wood_dark"])
    for g in range(6):
        gx = guard_x0 + (guard_len - 0.08) * (g / 5.0) + 0.04
        mb.add_box((0.06, 0.06, 0.94), pos=(gx, guard_y, dy + 0.47), mat=p["wood_dark"])

    mb.finalize_object(uv_scale=0.9)
    export_glb("architecture/staircase_wood.glb", max_tris=800)


def build_ladder_wood_metal():
    """Vertical 3.2m floor-to-floor steel/iron ladder extending 0.48m above upper hatch, origin at bottom-center."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("LadderWoodMetal")

    total_h = 3.68
    half_w = 0.25

    # Twin steel side rails + floor anchor feet
    for sx in (-half_w, half_w):
        mb.add_box((0.052, 0.062, total_h), pos=(sx, 0.0, total_h * 0.5), mat=p["metal_iron"])
        mb.add_box((0.09, 0.11, 0.04), pos=(sx, 0.0, 0.02), mat=p["metal_dark"])
        # Curved safety top loop cap
        mb.add_box((0.05, 0.14, 0.05), pos=(sx, 0.05, total_h - 0.02), mat=p["metal_dark"])

    # 12 cylindrical metal rungs
    for i in range(12):
        rz = 0.26 + i * 0.29
        mb.add_cylinder(0.020, 0.020, half_w * 2.0, segments=6, pos=(0.0, 0.0, rz), rot=(0.0, math.pi * 0.5, 0.0), mat=p["metal_steel"])

    # Upper hatch timber trim collar (relative to ladder z = -0.34, hatch spans [-1.02..-0.18] -> local Blender Y +0.26)
    mb.add_box((0.08, 0.88, 0.11), pos=(-0.52, 0.26, 3.22), mat=p["wood_dark"])
    mb.add_box((0.08, 0.88, 0.11), pos=(0.52, 0.26, 3.22), mat=p["wood_dark"])
    mb.add_box((1.12, 0.08, 0.11), pos=(0.0, 0.68, 3.22), mat=p["wood_dark"])

    mb.finalize_object(uv_scale=1.2)
    export_glb("architecture/ladder_wood_metal.glb", max_tris=800)


def build_window_frame():
    """War-torn recessed timber window (1.45m x 1.55m, origin at window center) with mullions, sill & broken corner plank."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("WindowFrame")

    ww = 1.45
    wh = 1.55
    bt = 0.36

    # Outer casing frame + deep protruding interior wooden sill
    mb.add_box((ww + 0.18, bt + 0.14, 0.095), pos=(0.0, -0.02, -wh * 0.5), mat=p["wood_dark"])  # Sill
    mb.add_box((ww + 0.16, bt + 0.09, 0.095), pos=(0.0, -0.01, wh * 0.5), mat=p["wood_dark"])  # Header
    mb.add_box((0.09, bt + 0.08, wh), pos=(-ww * 0.5, -0.01, 0.0), mat=p["wood_dark"])  # Left jamb
    mb.add_box((0.09, bt + 0.08, wh), pos=(ww * 0.5, -0.01, 0.0), mat=p["wood_dark"])  # Right jamb

    # Inner sash frame & cross mullions
    mb.add_box((0.05, 0.055, wh - 0.08), pos=(0.0, 0.02, 0.0), mat=p["wood_worn"])
    mb.add_box((ww - 0.08, 0.055, 0.05), pos=(0.0, 0.02, 0.10), mat=p["wood_worn"])
    mb.add_box((ww - 0.08, 0.04, 0.035), pos=(0.0, 0.02, -0.32), mat=p["wood_worn"])

    # Recessed glazing putty, sash stiles and chipped planks. The boards are
    # a separate mesh, so intact windows can keep their complete inner sash.
    for side in (-1, 1):
        mb.add_box((0.035, 0.08, 1.44), pos=(side * 0.654, -0.013, 0.0), mat=p["wood_plank"])
        mb.add_box((0.024, 0.05, 1.55), pos=(side * 0.782, -0.202, 0.01), mat=p["wood_worn"])
        mb.add_box((1.32, 0.07, 0.03), pos=(0.0, -0.02, side * 0.711), mat=p["wood_plank"])
        mb.add_box((0.027, 0.055, 1.39), pos=(side * 0.346, 0.015, 0.0), mat=p["wood_dark"])
        mb.add_box((0.09, 0.16, 0.16), pos=(side * 0.54, -0.17, -0.90), mat=p["wood_dark"])
    mb.add_box((1.76, 0.14, 0.045), pos=(0.0, -0.28, -0.74), mat=p["wood_worn"])
    mb.add_box((1.71, 0.115, 0.042), pos=(0.0, -0.18, 0.84), mat=p["wood_plank"])
    boards = MeshBuilder("Shutters")
    for x, z, a, length, w in ((0.02, -0.45, -0.13, 1.62, 0.14), (-0.14, -0.16, 0.18, 1.28, 0.10),
                               (0.36, 0.15, -0.40, 0.94, 0.15), (-0.3, 0.23, 0.34, 1.04, 0.095)):
        boards.add_box((length, 0.035, w), pos=(x, -0.24, z), rot=(0.0, a, 0.0), mat=p["wood_worn"])
        for side in (-1, 1):
            dx = side * (length / 2 - 0.09)
            boards.add_box((0.017, 0.018, 0.017), pos=(x + dx * math.cos(a), -0.262, z - dx * math.sin(a)), mat=p["metal_dark"])
    boards.finalize_object()

    # Translucent cold overcast window glass pane (`Window_Glass`)
    mb.add_box((ww - 0.08, 0.018, wh - 0.08), pos=(0.0, 0.05, 0.0), mat=p["window_glass"])

    mb.finalize_object(uv_scale=1.1)
    export_glb("architecture/window_frame.glb", max_tris=600)


def build_hanging_lamp():
    """Industrial enamelled iron hanging lamp (origin at bulb center `(0,0,0)` with cord rising `+Z` 0.45m)."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("HangingLamp")

    # Ceiling rosette cap & slender hanging cord
    mb.add_cylinder(0.055, 0.04, 0.035, segments=8, pos=(0.0, 0.0, 0.44), mat=p["metal_dark"])
    mb.add_cylinder(0.009, 0.009, 0.34, segments=6, pos=(0.0, 0.0, 0.27), mat=p["shadow_black"])
    # Flared vintage iron lampshade & socket neck
    mb.add_cylinder(0.036, 0.028, 0.06, segments=8, pos=(0.0, 0.0, 0.105), mat=p["metal_iron"])
    mb.add_cylinder(0.18, 0.045, 0.075, segments=10, pos=(0.0, 0.0, 0.055), mat=p["metal_dark"])
    # Bare glowing tungsten bulb (`Bulb_Glow`)
    mb.add_ico(0.048, subdivisions=1, pos=(0.0, 0.0, -0.005), scale=(0.95, 0.95, 1.15), mat=p["bulb_glow"])

    mb.finalize_object(uv_scale=2.0)
    export_glb("architecture/hanging_lamp.glb", max_tris=400)


def build_exterior_ruin_building(rel_path: str, width: float, height: float, depth: float, seed_val: int):
    """War-torn bombed apartment building silhouette with jagged collapsed roofline & hollow window bays."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("ExteriorRuinBuilding")

    # Main stepped masonry massing (bottom flush at Z = 0)
    # Left wing (taller, partially bombed roof)
    lh = height * 0.94
    mb.add_box((width * 0.56, depth, lh), pos=(-width * 0.22, 0.0, lh * 0.5), mat=p["ruin_dark"])
    # Right wing (lower collapsed upper story)
    rh = height * 0.68
    mb.add_box((width * 0.48, depth * 0.92, rh), pos=(width * 0.26, 0.08, rh * 0.5), mat=p["ruin_dark"])

    # Jagged broken parapet teeth along bombed top edges
    teeth = [
        (-width * 0.42, lh + 0.55, 0.85, 1.15),
        (-width * 0.18, lh + 0.32, 1.10, 0.72),
        (width * 0.04, rh + 0.95, 0.75, 1.95),
        (width * 0.36, rh + 0.42, 0.90, 0.90),
    ]
    for tx, tz, tw, th in teeth:
        mb.add_box((tw, depth * 0.72, th), pos=(tx, 0.0, tz), mat=p["ruin_dark"])

    # Side broken chimney / elevator shaft silhouette
    mb.add_box((width * 0.16, depth * 0.42, height * 0.24), pos=(-width * 0.36, 0.15, lh + height * 0.12), mat=p["metal_dark"])

    # Dark hollow window cutouts pressed slightly proud of front facade (-Y) for unmistakable urban skyline
    rows = 3 if height < 10.0 else 4
    cols = 3
    for r in range(rows):
        wz = 1.6 + r * 2.15
        for c in range(cols):
            wx = -width * 0.34 + c * (width * 0.34)
            max_z = lh - 0.8 if wx < 0.1 else rh - 0.8
            if wz + 0.65 > max_z:
                continue
            mb.add_box((0.76, 0.12, 1.18), pos=(wx, -depth * 0.5 - 0.02, wz), mat=p["shadow_black"])

    mb.finalize_object(uv_scale=0.35)
    export_glb(rel_path, max_tris=600)


def build_exterior_utility_pole():
    """Iconic ref_01 crooked Eastern European timber utility pole with twin crossarms, insulators & snapped wires."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("ExteriorUtilityPole")

    lean = 0.045
    # Tapered wooden pole (7.6m tall)
    mb.add_cylinder(0.13, 0.085, 7.6, segments=8, pos=(0.0, 0.0, 3.8), rot=(0.0, lean, 0.0), mat=p["bark_dark"])
    # Twin crossarms + diagonal angle braces + ceramic insulators
    for cz, cw in ((6.85, 1.65), (6.15, 1.32)):
        cx = math.sin(lean) * cz
        mb.add_box((cw, 0.095, 0.095), pos=(cx, 0.0, cz), rot=(0.0, lean, 0.0), mat=p["wood_dark"])
        mb.add_box((0.52, 0.04, 0.04), pos=(cx - 0.24, 0.0, cz - 0.22), rot=(0.0, 0.72, 0.0), mat=p["metal_dark"])
        mb.add_box((0.52, 0.04, 0.04), pos=(cx + 0.24, 0.0, cz - 0.22), rot=(0.0, -0.72, 0.0), mat=p["metal_dark"])
        for ix in (-cw * 0.42, -cw * 0.18, cw * 0.18, cw * 0.42):
            mb.add_cylinder(0.032, 0.026, 0.10, segments=6, pos=(cx + ix, 0.0, cz + 0.08), mat=p["plaster_worn"])

    # Two draped broken cable stubs hanging from upper crossarm
    mb.add_tube_path(
        [(0.68, 0.0, 6.90), (1.35, -0.05, 6.25), (1.95, -0.08, 5.10)],
        radius=0.015,
        segments=5,
        mat=p["shadow_black"],
    )
    mb.add_tube_path(
        [(-0.68, 0.0, 6.90), (-1.45, 0.04, 6.45), (-2.15, 0.06, 5.75)],
        radius=0.015,
        segments=5,
        mat=p["shadow_black"],
    )

    mb.finalize_object(uv_scale=0.6)
    export_glb("architecture/exterior_utility_pole.glb", max_tris=600)


def build_exterior_dead_tree():
    """Bleak gnarled winter dead tree silhouette (8.8m tall, bottom at Z=0) with skeletal forked branches."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("ExteriorDeadTree")

    # Main twisted tapering trunk
    mb.add_tube_path(
        [(0.0, 0.0, 0.0), (0.08, -0.04, 1.8), (-0.06, 0.05, 3.8), (0.12, -0.06, 5.8), (0.04, 0.0, 7.6), (-0.12, 0.04, 8.8)],
        radius=[0.24, 0.19, 0.15, 0.11, 0.065, 0.025],
        segments=6,
        mat=p["bark_dark"],
    )
    # Major forked winter limbs & secondary twigs
    branches = [
        ([(0.02, 0.0, 3.4), (-0.85, -0.12, 4.5), (-1.75, -0.20, 5.5), (-2.35, -0.15, 6.2)], [0.11, 0.075, 0.045, 0.018]),
        ([(-0.85, -0.12, 4.5), (-1.15, 0.25, 5.8), (-1.45, 0.35, 6.8)], [0.06, 0.038, 0.015]),
        ([(0.06, 0.02, 4.3), (1.05, 0.14, 5.4), (1.95, 0.22, 6.5), (2.45, 0.18, 7.2)], [0.10, 0.068, 0.04, 0.016]),
        ([(1.05, 0.14, 5.4), (1.42, -0.24, 6.7), (1.72, -0.32, 7.7)], [0.055, 0.032, 0.014]),
        ([(0.10, -0.05, 5.7), (-0.65, 0.18, 6.9), (-1.22, 0.26, 7.9)], [0.075, 0.045, 0.016]),
        ([(0.08, -0.02, 6.4), (0.78, -0.18, 7.5), (1.28, -0.22, 8.4)], [0.065, 0.038, 0.015]),
    ]
    for pts, rads in branches:
        mb.add_tube_path(pts, radius=rads, segments=5, mat=p["bark_dark"])

    # Branchlets taper to a few millimetres against the winter sky.
    rng = random.Random(489)
    for pts, _ in branches:
        for j in range(5):
            a, b = pts[-2], pts[-1]
            t = j / 4.0
            x, y, z = (u + (v - u) * t for u, v in zip(a, b))
            dx = rng.uniform(-0.64, 0.64)
            dz = rng.uniform(0.48, 1.16)
            tip = (x + dx, y + rng.uniform(-0.38, 0.38), z + dz)
            knot = (x + dx * 0.67, y, z + dz * 0.48)
            mb.add_tube_path([(x, y, z), knot, tip], [0.025, 0.017, 0.005], 3, p["bark_dark"], False)
            if j % 2:
                mb.add_tube_path([knot, (x - dx * 0.3, y, z + dz * 0.8)], [0.017, 0.004], 3, p["bark_dark"], False)
    mb.finalize_object(uv_scale=0.5)
    export_glb("architecture/exterior_dead_tree.glb", max_tris=790)


def build_exterior_streetlamp():
    """Classic cast-iron night streetlamp (4.7m tall, bottom at Z=0) for ref_04 eerie moonlit exits."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("ExteriorStreetlamp")

    # Fluted cast-iron base pedestal & slender pole
    mb.add_cylinder(0.18, 0.12, 0.65, segments=8, pos=(0.0, 0.0, 0.325), mat=p["metal_dark"])
    mb.add_cylinder(0.085, 0.058, 3.85, segments=8, pos=(0.0, 0.0, 2.55), mat=p["metal_dark"])
    # Decorative collar ring & top lantern bracket
    mb.add_cylinder(0.11, 0.11, 0.08, segments=8, pos=(0.0, 0.0, 4.35), mat=p["metal_iron"])
    # Hexagonal iron lantern hood & glowing bulb glass (`Bulb_Glow`)
    mb.add_cylinder(0.14, 0.22, 0.32, segments=6, pos=(0.0, 0.0, 4.56), mat=p["bulb_glow"])
    mb.add_cylinder(0.28, 0.04, 0.18, segments=6, pos=(0.0, 0.0, 4.80), mat=p["metal_dark"])  # Roof cap
    mb.add_cylinder(0.16, 0.16, 0.05, segments=6, pos=(0.0, 0.0, 4.38), mat=p["metal_dark"])  # Bottom ring

    mb.finalize_object(uv_scale=1.0)
    export_glb("architecture/exterior_streetlamp.glb", max_tris=500)


def build_door_frame():
    """Moulded timber interior doorway jambs, architrave trim & threshold (fits 0.24m wall, 1.36m wide x 2.30m high)."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("DoorFrame")

    t_part = 0.24
    door_h = 2.30
    door_z_half = 0.68

    # Back (+Y) and front (-Y) jamb posts + top header + stepped architrave casing trim on both faces
    mb.add_box((t_part + 0.05, 0.085, door_h), pos=(0.0, door_z_half - 0.042, door_h * 0.5), mat=p["wood_dark"])
    mb.add_box((t_part + 0.05, 0.085, door_h), pos=(0.0, -door_z_half + 0.042, door_h * 0.5), mat=p["wood_dark"])
    mb.add_box((t_part + 0.06, door_z_half * 2.0 + 0.08, 0.095), pos=(0.0, 0.0, door_h - 0.045), mat=p["wood_dark"])
    # Subtle protruding moulded trim collars on both wall faces
    for sx in (-t_part * 0.5 - 0.025, t_part * 0.5 + 0.025):
        mb.add_box((0.025, 0.11, door_h + 0.04), pos=(sx, door_z_half, door_h * 0.5 + 0.02), mat=p["wood_worn"])
        mb.add_box((0.025, 0.11, door_h + 0.04), pos=(sx, -door_z_half, door_h * 0.5 + 0.02), mat=p["wood_worn"])
        mb.add_box((0.028, door_z_half * 2.0 + 0.22, 0.11), pos=(sx, 0.0, door_h + 0.02), mat=p["wood_worn"])
    # Low worn timber threshold strip
    mb.add_box((t_part + 0.04, door_z_half * 2.0 - 0.06, 0.025), pos=(0.0, 0.0, 0.012), mat=p["wood_warm"])

    mb.finalize_object(uv_scale=1.1)
    export_glb("architecture/door_frame.glb", max_tris=400)


def build_shelter_attic_roof():
    """
    Iconic ref_01 war-torn mansard/gable timber attic roof (`19.6m` span, origin bottom-center at Z=0).
    Replaces flat solid-black triangle with layered weathered gable boarding, recessed diamond-lattice
    attic vent window, exposed attic trusses/rafters, jagged overhanging eaves, snow/ash ridge cap,
    and crumbling chimney — strictly < 800 tris!
    """
    reset_scene()
    p = palette()
    mb = MeshBuilder("ShelterAtticRoof")

    # Overall dimensions matching 2-story shelter span (X in [-9.04, +9.04], depth Y in [-2.05, +2.45])
    # Two-tier mansard/gambrel silhouette inspired directly by ref_01:
    eave_x, shoulder_x = 9.85, 6.85
    z_mid = 1.32
    z_top = 3.18
    d_back = 2.38   # Blender +Y = Godot -Z (back wall)
    d_front = -2.02 # Blender -Y = Godot +Z (cutaway front plane)
    y_center = (d_back + d_front) * 0.5
    depth = d_back - d_front

    # 1. Recessed weathered timber attic backdrop wall (visible behind thin cutaway rafters, like ref_01!)
    # Follow the pitch with a small inset so the gable meets the underside at both ends.
    mb.add_tapered_box((2 * (eave_x - 0.15), 0.24), (2 * (shoulder_x - 0.15), 0.24), z_mid,
                       pos=(0.0, 1.85, z_mid * 0.5), mat=p["wood_dark"])
    mb.add_tapered_box((13.2, 0.24), (0.30, 0.24), z_top - z_mid, pos=(0.0, 1.85, z_mid + (z_top - z_mid) * 0.5), mat=p["wood_dark"])

    # Horizontal weathered timber boarding slats across gable face (gives gritty texture instead of flat slab)
    for idx, rz in enumerate((0.24, 0.56, 0.88, 1.16, 1.46, 1.76, 2.06, 2.36)):
        if rz < z_mid:
            t = rz / z_mid
            w = 17.8 * (1.0 - t) + 13.2 * t
        else:
            t = (rz - z_mid) / (z_top - z_mid)
            w = 12.8 * (1.0 - t) + 0.6 * t
        if w < 1.2:
            continue
        mat_slat = p["wood_worn"] if (idx % 2 == 0) else p["wood_dark"]
        mb.add_box((w, 0.08, 0.22), pos=(0.0, 1.66, rz), mat=mat_slat)

    # 2. Outer mansard & upper pitched roof slopes (true A-frame pitched slopes!)
    # Note: In Blender right-handed coordinates, rotating around +Y by +ang tilts +X DOWN (right slope),
    # and by -ang tilts +X UP (left slope rising toward ridge)!
    # Lower mansard slopes: (-9.85, 0.0) -> (-6.85, z_mid) and (+6.85, z_mid) -> (+9.85, 0.0)
    low_dx = eave_x - shoulder_x
    low_len = math.hypot(low_dx, z_mid) + 0.60
    low_ang = math.atan2(z_mid, low_dx)
    for sgn in (-1.0, 1.0):
        cx = sgn * (eave_x + shoulder_x) * 0.5
        rot_y = sgn * low_ang  # sgn=-1 -> -low_ang (rises left-to-right); sgn=+1 -> +low_ang (falls left-to-right)
        # Main roof slope deck
        mb.add_box((low_len, depth + 0.36, 0.24), pos=(cx, y_center, z_mid * 0.5), rot=(0.0, rot_y, 0.0), mat=p["wood_dark"])
        # Crisp thin pitch-black cutaway lip right at front cutaway plane (Godot +Z = Blender -Y)
        mb.add_box((low_len + 0.14, 0.14, 0.30), pos=(cx, d_front - 0.02, z_mid * 0.5), rot=(0.0, rot_y, 0.0), mat=p["shadow_black"])
        # Overhanging broken eave strut bracket
        mb.add_box((0.20, 0.20, 0.78), pos=(sgn * 9.50, -0.2, -0.32), rot=(0.0, -sgn * 0.42, 0.0), mat=p["wood_dark"])

    # Upper pitched gable slopes: (-6.95, z_mid) -> (0.0, z_top) and (0.0, z_top) -> (+6.95, z_mid)
    up_dx = shoulder_x + 0.10
    up_dz = z_top - z_mid
    up_len = math.hypot(up_dx, up_dz) + 0.42
    up_ang = math.atan2(up_dz, up_dx)
    for sgn in (-1.0, 1.0):
        cx = sgn * up_dx * 0.5
        cz = z_mid + up_dz * 0.5
        rot_y = sgn * up_ang
        mb.add_box((up_len, depth + 0.28, 0.22), pos=(cx, y_center, cz), rot=(0.0, rot_y, 0.0), mat=p["wood_dark"])
        mb.add_box((up_len + 0.14, 0.14, 0.26), pos=(cx, d_front - 0.02, cz), rot=(0.0, rot_y, 0.0), mat=p["shadow_black"])

    # Windblown pockets follow the outside of the slates, leaving the attic beam bare.
    rng = random.Random(782)
    for x, width, height in (
        (-8.75, 1.58, 0.16), (-7.77, 0.52, 0.08), (-5.52, 1.05, 0.14),
        (-1.65, 1.26, 0.14), (2.93, 0.85, 0.09), (6.01, 1.62, 0.13), (9.27, 1.08, 0.14),
    ):
        if abs(x) > shoulder_x:
            pitch = low_ang
            z = (eave_x - abs(x)) * z_mid / low_dx
        else:
            pitch = up_ang
            z = z_top - abs(x) * up_dz / up_dx
        mb.add_ico(1.0, pos=(x, d_front + 0.06, z + 0.14), scale=(width / 2, 0.36, height),
                   rot=(0, math.copysign(pitch, x), 0), mat=p["snow_dust"], jitter=0.22, rng=rng)

    # Center ridge cap & horizontal mansard cutaway tie-beam separating lower attic & upper gable
    mb.add_box((1.1, depth + 0.36, 0.20), pos=(0.0, y_center, z_top + 0.04), mat=p["wood_dark"])
    mb.add_box((13.9, 0.18, 0.22), pos=(0.0, d_front - 0.02, z_mid), mat=p["shadow_black"])

    # 3. Exposed wooden attic trusses & vertical posts inside the shallow attic cavity (ref_01!)
    for px in (-6.4, -3.2, 0.0, 3.2, 6.4):
        mb.add_box((0.20, 0.22, z_mid - 0.04), pos=(px, 0.25, z_mid * 0.5), mat=p["wood_worn"])
    # Diagonal attic truss braces
    for bx, sgn in ((-4.8, 1.0), (-1.6, -1.0), (1.6, 1.0), (4.8, -1.0)):
        mb.add_box((0.13, 0.13, 1.18), pos=(bx, 0.45, z_mid * 0.54), rot=(0.0, sgn * 0.62, 0.0), mat=p["wood_dark"])
    # Jagged weathered shingles / broken ridge boards peeking over upper slopes for ragged silhouette
    for sx, sz, srot in ((-4.6, 1.85, -up_ang - 0.08), (-2.1, 2.40, -up_ang + 0.06), (2.2, 2.38, up_ang - 0.06), (4.8, 1.80, up_ang + 0.08)):
        mb.add_box((0.72, 0.16, 0.14), pos=(sx, -1.45, sz), rot=(0.0, srot, 0.0), mat=p["wood_worn"])

    # 4. Iconic ref_01 Center Diamond-Lattice Gable Attic Window (Z: 1.42 .. 2.24, X: -1.48 .. +1.48)
    gw, gh, gz = 2.96, 0.80, 1.82
    # Dark interior recess behind lattice
    mb.add_box((gw, 0.12, gh), pos=(0.0, -1.72, gz), mat=p["shadow_black"])
    # Pale misty attic backlight glaze
    mb.add_box((gw - 0.16, 0.04, gh - 0.14), pos=(0.0, -1.78, gz), mat=p["window_glass"])
    # Outer window casing frame
    mb.add_box((gw + 0.16, 0.14, 0.10), pos=(0.0, -1.84, gz + gh * 0.5), mat=p["wood_dark"])
    mb.add_box((gw + 0.16, 0.14, 0.10), pos=(0.0, -1.84, gz - gh * 0.5), mat=p["wood_dark"])
    mb.add_box((0.10, 0.14, gh), pos=(-gw * 0.5, -1.84, gz), mat=p["wood_dark"])
    mb.add_box((0.10, 0.14, gh), pos=(gw * 0.5, -1.84, gz), mat=p["wood_dark"])
    # Criss-cross diamond lattice mullions (ref_01 signature focal motif!)
    for lx in (-1.05, -0.52, 0.0, 0.52, 1.05):
        mb.add_box((0.052, 0.07, 1.00), pos=(lx, -1.86, gz), rot=(0.0, 0.68, 0.0), mat=p["wood_dark"])
        mb.add_box((0.052, 0.07, 1.00), pos=(lx, -1.86, gz), rot=(0.0, -0.68, 0.0), mat=p["wood_dark"])

    # 5. Crumbling dark brick chimney rising off left slope
    mb.add_box((0.96, 0.92, 1.65), pos=(-4.9, 0.65, 1.98), mat=p["brick_rubble"])
    mb.add_box((1.10, 1.06, 0.15), pos=(-4.9, 0.65, 2.78), mat=p["concrete_grey"])
    mb.add_box((0.72, 0.68, 0.12), pos=(-4.9, 0.65, 2.86), mat=p["shadow_black"])

    mb.finalize_object(uv_scale=0.45)
    export_glb("architecture/shelter_attic_roof.glb", max_tris=800)


def build_attic_repairs():
    """Shattered slate edges, bent flashing and stored lumber on the attic floor."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("AtticRepairs")
    rng = random.Random(2428)
    for side in (-1, 1):
        for i in range(15):
            x = rng.uniform(0.2, 6.8)
            z = 3.18 - x * 1.86 / 6.95
            ang = side * (0.26 + rng.uniform(-0.24, 0.17))
            mb.add_box((rng.uniform(0.12, 0.73), rng.uniform(0.45, 1.25), rng.uniform(0.04, 0.14)),
                       pos=(side * x, -1.40, z + rng.uniform(0.12, 0.26)),
                       rot=(rng.uniform(-0.18, 0.08), ang, 0), mat=p["wood_worn"] if i % 3 else p["metal_iron"])
        for i in range(6):
            x = side * (3.9 + i * 0.35)
            h = rng.uniform(0.58, 1.25)
            mb.add_box((rng.uniform(0.16, 0.35), 0.08, h), pos=(x, -0.18, h / 2),
                       rot=(0.0, rng.uniform(-0.3, 0.3), 0.0), mat=p["wood_plank"])
        for i in range(3):
            x = side * (1.96 + i * 1.6)
            height = 1.58 - abs(x) * 0.26
            mb.add_box((0.11, 0.13, height), pos=(x, -1.66, 1.32 + height / 2), mat=p["wood_worn"])
    for i in range(4):
        mb.add_box((2.85, 0.26, 0.16), pos=(-1.1 + 0.10 * i, -0.42, 0.09 + i * 0.16),
                   rot=(0.0, rng.uniform(-0.03, 0.03), 0.0), mat=p["wood_worn"])
    mb.add_cylinder(0.16, 0.13, 0.70, segments=6, pos=(-5.08, 0.65, 3.13), mat=p["brick_rubble"])
    mb.add_cylinder(0.17, 0.18, 0.08, segments=6, pos=(-5.08, 0.65, 3.46), mat=p["wood_dark"])
    mb.finalize_object()
    export_glb("architecture/attic_repairs.glb")


def build_plaster_fragments():
    """Non-blocking broken floorboard ends, spalled plaster and wood shims for one bay."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("PlasterFragments")
    rng = random.Random(522)
    for i in range(20):
        x = rng.uniform(-2.71, 2.71)
        w = rng.uniform(0.055, 0.33)
        mb.add_box((w, rng.uniform(0.14, 0.41), rng.uniform(0.035, 0.11)),
                   pos=(x, -1.87, rng.uniform(-0.027, 0.036)),
                   rot=(0, rng.uniform(-0.21, 0.21), rng.uniform(-0.22, 0.22)),
                   mat=p["shadow_black"] if i % 4 else p["wood_dark"])
    for x0, y0 in ((-2.26, -0.46), (-0.27, -1.23), (1.82, 0.68)):
        for j in range(8):
            r = rng.uniform(0.034, 0.118)
            mb.add_ico(r, pos=(x0 + rng.uniform(-0.46, 0.48), y0 + rng.uniform(-0.45, 0.45), r * 0.15),
                       scale=(1.0, 0.78, 0.35), jitter=0.42, rng=rng, mat=p["concrete_grey"] if j % 2 else p["brick_rubble"])
    for x in (-1.96, -1.43, -0.16, 0.42, 0.87):
        mb.add_box((rng.uniform(0.16, 0.44), 0.128, 0.007), pos=(x, rng.uniform(-1.71, -0.74), 0.011),
                   rot=(0.0, 0.015, rng.random() * 3.1), mat=p["paper_clutter"])
    mb.finalize_object()
    export_glb("architecture/plaster_fragments.glb")


def build_exterior_pine_tree():
    """Tall ghostly winter spruce/pine silhouette (`ref_01` right flank, 11.5m tall, bottom at Z=0)."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("ExteriorPineTree")

    rng = random.Random(217)
    mb.add_tube_path([(0, 0, 0), (-0.08, 0, 5), (0.07, 0, 8.9), (0.24, 0, 11.4)],
                     [0.14, 0.085, 0.056, 0.012], 6, p["bark_dark"])
    # Each bough is a two-sided, serrated fan. The two faces of each
    # drooping spray are offset so it retains volume at oblique angles.
    spray_uv = {}
    for i in range(40):
        z = 2.05 + i * 0.228 + rng.uniform(-0.15, 0.15)
        az = i * 2.40 + rng.uniform(-0.29, 0.29)
        span = (11.6 - z) ** 0.79 * rng.uniform(0.30, 0.49)
        cx = 0.24 * max(0.0, (z - 7.0) / 4.4)
        def point(t, drop, spread=0.0):
            dx, dy = math.cos(az), math.sin(az)
            return (cx + span * (dx * t - dy * spread), span * (dy * t + dx * spread), z - span * drop)
        root = mb.bm.verts.new(point(0, 0))
        tip = mb.bm.verts.new(point(1, 0.29))
        edge = [root]
        for j in range(1, 8):
            t = j * 0.12
            drop = 0.22 * t + (rng.uniform(0.18, 0.36) if j % 2 else 0.13)
            edge.append(mb.bm.verts.new(point(t, drop, rng.uniform(-0.14, 0.14))))
        edge.append(tip)
        for j, vertex in enumerate(edge):
            spray_uv[vertex] = (j / 8, 0.96 if j in (0, 8) else 0.0)
        for side in (-1, 1):
            spine = mb.bm.verts.new(point(0.48, 0.052, 0.085 * side))
            spray_uv[spine] = (0.5, 1.0)
            for a, b in zip(edge, edge[1:]):
                face = mb.bm.faces.new((a, b, spine) if side > 0 else (b, a, spine))
                face.material_index = mb.mat_idx(p["pine_foliage"])
            face = mb.bm.faces.new((tip, root, spine) if side > 0 else (root, tip, spine))
            face.material_index = mb.mat_idx(p["pine_foliage"])
    # Store the distance from each twig to the drooping edge in the UV.
    # The glTF exporter inverts V when converting Blender's bottom-left UVs.
    mb.bm.verts.index_update()
    profile = {v.index: uv for v, uv in spray_uv.items()}
    obj = mb.finalize_object(uv_scale=0.35)
    uv_layer = obj.data.uv_layers.active.data
    for loop in obj.data.loops:
        if loop.vertex_index in profile:
            uv_layer[loop.index].uv = profile[loop.vertex_index]
    export_glb("architecture/exterior_pine_tree.glb", max_tris=799)


def build_exterior_yard_fence():
    """Crooked war-torn wooden yard fence & broken gate section (4.6m wide, bottom at Z=0, ref_01 left yard)."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("ExteriorYardFence")

    # Twin horizontal fence stringers
    mb.add_box((4.6, 0.06, 0.08), pos=(0.0, 0.0, 0.45), mat=p["wood_dark"])
    mb.add_box((4.6, 0.06, 0.08), pos=(0.0, 0.0, 1.12), rot=(0.0, 0.02, 0.0), mat=p["wood_dark"])
    # 13 uneven broken vertical fence slats with missing teeth & wartime slant
    slats = [
        (-2.15, 1.48, 0.04), (-1.80, 1.38, -0.06), (-1.45, 1.52, 0.02),
        (-1.08, 0.92, 0.12), (-0.72, 1.44, -0.04), (-0.36, 1.50, 0.05),
        (0.02, 1.25, -0.09), (0.42, 1.48, 0.03), (0.78, 0.78, 0.14),
        (1.16, 1.42, -0.05), (1.52, 1.46, 0.02), (1.88, 1.18, -0.08),
        (2.18, 1.52, 0.04),
    ]
    for sx, sh, tilt in slats:
        mb.add_box((0.20, 0.045, sh), pos=(sx, -0.04, sh * 0.5), rot=(0.0, tilt, 0.0), mat=p["wood_worn"])

    mb.finalize_object(uv_scale=0.8)
    export_glb("architecture/exterior_yard_fence.glb", max_tris=400)


def build_pantry():
    """Two salvaged boards with assorted tins, jars, a stack of books and a mug."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("Pantry")
    rng = random.Random(492)
    for z in (0, 0.43):
        mb.add_box((1.62, 0.235, 0.038), pos=(0, -0.126, z), mat=p["wood_plank"])
        for x in (-0.54, 0.54):
            mb.add_box((0.033, 0.025, 0.16), pos=(x, -0.027, z - 0.094), mat=p["metal_dark"])
            mb.add_box((0.025, 0.23, 0.024), pos=(x, -0.124, z - 0.038), mat=p["metal_iron"])
            mb.add_box((0.023, 0.20, 0.021), pos=(x, -0.090, z - 0.103), rot=(-0.76, 0, 0), mat=p["metal_iron"])
        for j in range(5):
            x = -0.66 + j * 0.165 if z > 0 else 0.67 - 0.186 * j
            h = rng.uniform(0.14, 0.29)
            r = rng.uniform(0.048, 0.074)
            mat = rng.choice(["fabric_tarp", "metal_iron", "metal_steel", "metal_rust"])
            mb.add_cylinder(r, r * 0.94, h, 6, pos=(x, -0.12, z + 0.02 + h/2), mat=p[mat])
            mb.add_cylinder(r, r * 0.8, 0.026, 6, pos=(x, -0.12, z + h + 0.028), mat=p["metal_dark"])
            if j % 2:
                mb.add_cylinder(r * 1.04, r * 1.04, h * 0.46, 6, pos=(x, -0.12, z + 0.02 + h/2), mat=p["med_white"])
    for x, z, count in ((0.63, 0.47, 3), (-0.58, 0.04, 2)):
        for i in range(count):
            mb.add_box((0.29, 0.21, 0.04), pos=(x, -0.12, z + i * 0.042),
                       rot=(0, 0, rng.uniform(-0.14, 0.16)), mat=p["paper_clutter"] if i % 2 else p["wood_warm"])
    mb.finalize_object()
    export_glb("architecture/pantry.glb")


def build_clothesline():
    """A line of patched, folded cloth. Origin is at the two high endpoints."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("Laundry")
    def sag(x):
        return 0.33 * ((x / 2.55) ** 2 - 1.0)
    mb.add_tube_path([(i * 0.255, 0, sag(i * 0.255)) for i in range(-10, 11)],
                     0.011, 3, p["wood_dark"], False)
    for i, (x, w, h, mat) in enumerate(((-1.44, 0.42, 0.48, "fabric_blanket"), (-0.91, 0.31, 0.33, "fabric_mattress"),
                                      (0.05, 0.85, 0.69, "fabric_tarp"), (1.10, 0.53, 0.51, "paper_clutter"))):
        angle = -math.atan(x * 0.66 / 2.55 ** 2)
        mb.add_grid_sheet(w, h, 6, 2, pos=(x, -0.034, sag(x) - h/2),
                          rot=(math.pi/2 - 0.09, angle, 0.0), mat=p[mat],
                          z_fn=lambda _x, _y, u, v: 0.042 * math.cos(u * 15.0 + v * 0.5 + i) - 0.032 * v, thickness=0.012)
        for dx in (-0.40, 0.40):
            xx = x + w * dx
            mb.add_box((0.026, 0.071, 0.091), pos=(xx, -0.026, sag(xx)), rot=(0, angle, 0), mat=p["wood_plank"])
    mb.finalize_object()
    export_glb("architecture/clothesline.glb")


def build_notices():
    """Old pins, an uneven weekly calendar and overlapping torn notices."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("Notices")
    rng = random.Random(9)
    for i, (x, z) in enumerate(((-0.46, 0.12), (-0.23, -0.04), (-0.24, 0.22),
                                (0.06, 0.26), (0.02, -0.18), (0.41, 0.0))):
        w, h = (0.38, 0.53) if i == 5 else (rng.uniform(0.15, 0.30), rng.uniform(0.22, 0.39))
        a = rng.uniform(-0.31, 0.31) if i < 5 else 0.0
        y = -0.01 - 0.011 * i
        mb.add_box((w, 0.007, h), pos=(x, y, z), rot=(0, a, 0), mat=p["paper_clutter"] if i in (0, 3, 4) else p["med_white"])
        mb.add_box((0.019, 0.014, 0.019), pos=(x + math.sin(a) * h * 0.38, y - 0.005, z + h * 0.38), mat=p["metal_rust"])
        for j in range(4):
            dz = h * (0.28 - j * 0.155)
            mb.add_box((w * rng.uniform(0.41, 0.88), 0.005, h * (0.15 if not j else 0.026)),
                       pos=(x + math.sin(a) * dz, y - 0.006, z + dz), rot=(0, a, 0),
                       mat=p["med_cross"] if i == 5 and j == 0 else p["wood_worn"])
    mb.finalize_object()
    export_glb("architecture/notices.glb")


def build_garden_wall():
    """Broken brick garden wall with leaning posts, rubble and an iron gate."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("GardenWall")
    rng = random.Random(11)
    for x in (-2.5, 0.33, 2.4):
        mb.add_box((0.42, 0.46, 1.54), pos=(x, 0, 0.77), mat=p["brick_rubble"])
        mb.add_box((0.53, 0.55, 0.09), pos=(x, 0, 1.56), mat=p["concrete_grey"])
        for i in range(4):
            mb.add_box((0.24, 0.023, 0.10), pos=(x + (-1)**i * 0.081, -0.23, i * 0.33 + 0.22), mat=p["metal_rust"])
    for i in range(9):
        x = -2.1 + i * 0.26
        ht = rng.uniform(1.06, 1.64)
        mb.add_box((0.032, 0.034, ht), pos=(x, 0, ht/2), rot=(0, rng.uniform(-0.09, 0.04), 0), mat=p["metal_dark"])
    for z in (0.25, 1.02):
        mb.add_box((2.6, 0.055, 0.04), pos=(-1.15, 0, z), rot=(0, -0.03, 0), mat=p["metal_iron"])
    for i in range(6):
        h = rng.uniform(0.4, 1.1)
        mb.add_box((0.29, 0.34, h), pos=(0.67 + 0.28 * i, 0, h/2), mat=p["brick_rubble"])
    for i in range(16):
        mb.add_ico(rng.uniform(0.09, 0.30), pos=(rng.uniform(-2.1, 2.1), rng.uniform(-0.8, -0.16), 0.09),
                   scale=(1.2, 0.9, 0.61), jitter=0.36, rng=rng, mat=p["concrete_grey"])
    mb.finalize_object()
    export_glb("architecture/garden_wall.glb")


def main():
    print("=== Generating Stage 6 Architecture & Exterior Silhouettes (.glb) ===")
    build_staircase_wood()
    build_ladder_wood_metal()
    build_window_frame()
    build_hanging_lamp()
    build_door_frame()
    build_shelter_attic_roof()
    build_attic_repairs()
    build_plaster_fragments()
    build_clothesline()
    build_notices()
    build_pantry()
    build_garden_wall()
    build_exterior_ruin_building("architecture/exterior_ruin_building.glb", 6.2, 9.4, 3.4, 1)
    build_exterior_ruin_building("architecture/exterior_ruin_tall.glb", 7.0, 11.8, 3.8, 2)
    build_exterior_utility_pole()
    build_exterior_dead_tree()
    build_exterior_pine_tree()
    build_exterior_yard_fence()
    build_exterior_streetlamp()
    print("=== Architecture & Exterior Silhouettes complete! ===")


if __name__ == "__main__":
    main()
