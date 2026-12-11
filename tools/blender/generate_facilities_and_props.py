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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_utils import MeshBuilder, export_glb, palette, reset_scene


# =============================================================================
# 1. CORE FACILITIES (assets/models/facilities/)
# =============================================================================

def build_simple_workshop():
    reset_scene()
    p = palette()
    mb = MeshBuilder("SimpleWorkshop")

    # Thick plank tabletop (3 slightly separated weathered planks for tactile silhouette)
    for idx, py in enumerate([-0.24, 0.0, 0.24]):
        mb.add_box((1.44, 0.22, 0.085), pos=(0.0, py, 0.88), mat=p["wood_plank"], bevel=0.008)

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
    mb.add_box((1.38, 0.045, 0.56), pos=(0.0, 0.35, 1.28), mat=p["wood_worn"])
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

    # Tabletop work props (small plank & mallet)
    mb.add_box((0.36, 0.11, 0.035), pos=(0.18, -0.05, 0.94), rot=(0.0, 0.0, 0.24), mat=p["wood_plank"])
    mb.add_box((0.09, 0.05, 0.05), pos=(0.44, -0.14, 0.95), rot=(0.0, 0.0, -0.35), mat=p["metal_rust"])

    mb.finalize_object(uv_scale=1.1)
    export_glb("facilities/simple_workshop.glb", max_tris=800)


def build_bed_facility():
    reset_scene()
    p = palette()
    mb = MeshBuilder("BedFacility")

    # Bed frame rails & 4 corner legs (length along X = 1.62m, depth along Y = 0.84m)
    for lx in (-0.77, 0.77):
        for ly in (-0.37, 0.37):
            mb.add_box((0.075, 0.075, 0.32), pos=(lx, ly, 0.16), mat=p["wood_dark"])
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

    # Wrinkled draped blanket covering lower 2/3 of bed with slight overhang toward front (-Y)
    def blanket_z(fx, fy, u, v):
        fold = 0.022 * math.sin(u * 10.5 + v * 3.2) + 0.012 * math.cos(v * 7.0 - u * 4.0)
        # Drop slightly at front edge (v near 0 -> fy near -size_y/2)
        drape = -0.085 * max(0.0, (0.18 - v) / 0.18) ** 1.5 if v < 0.18 else 0.0
        edge_drop = -0.045 * max(0.0, (u - 0.86) / 0.14) ** 1.5 if u > 0.86 else 0.0
        return fold + drape + edge_drop

    mb.add_grid_sheet(1.06, 0.82, 6, 5, pos=(0.20, -0.03, 0.505), mat=p["fabric_blanket"], z_fn=blanket_z, thickness=0.035)

    mb.finalize_object(uv_scale=1.2)
    export_glb("facilities/bed_facility.glb", max_tris=800)


def build_crude_stove():
    reset_scene()
    p = palette()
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

    mb.finalize_object(uv_scale=1.2)
    export_glb("facilities/crude_stove.glb", max_tris=800)


def build_simple_heater():
    reset_scene()
    p = palette()
    mb = MeshBuilder("SimpleHeater")

    # 4 splayed cast-iron feet
    for lx in (-0.25, 0.25):
        for ly in (-0.22, 0.22):
            ang_x = -0.18 if ly < 0 else 0.18
            ang_y = 0.18 if lx < 0 else -0.18
            mb.add_tapered_box((0.055, 0.055), (0.08, 0.08), 0.18, pos=(lx, ly, 0.09), rot=(ang_x, ang_y, 0.0), mat=p["metal_dark"])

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

    mb.finalize_object(uv_scale=1.2)
    export_glb("facilities/simple_heater.glb", max_tris=800)


def build_rainwater_collector():
    reset_scene()
    p = palette()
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
    mb.add_cylinder(0.11, 0.44, 0.34, segments=12, pos=(0.0, -0.02, 1.18), mat=p["metal_steel"])
    mb.add_cylinder(0.085, 0.095, 0.18, segments=8, pos=(0.0, -0.02, 0.94), mat=p["metal_iron"])

    mb.finalize_object(uv_scale=1.2)
    export_glb("facilities/rainwater_collector.glb", max_tris=800)


def build_radio_facility():
    reset_scene()
    p = palette()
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

    mb.finalize_object(uv_scale=1.5)
    export_glb("facilities/radio_facility.glb", max_tris=800)


# =============================================================================
# 2. INTERACTIVE PROPS & WEAPONS (assets/models/props/)
# =============================================================================

def _build_cabinet_common(rel_path: str, is_medical: bool = False):
    reset_scene()
    p = palette()
    body_mat = p["med_white"] if is_medical else p["wood_warm"]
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
    # 4 short corner feet
    for lx in (-0.46, 0.46):
        for ly in (-0.22, 0.22):
            mb.add_box((0.08, 0.08, 0.05), pos=(lx, ly, 0.025), mat=trim_mat)
    mb.finalize_object(uv_scale=1.1)

    # Left Door pivoted strictly at its left hinge edge (-0.46, -0.26, 0.88) in Blender -> (-0.46, 0.88, +0.26) in Godot
    dl = MeshBuilder("DoorL")
    dl.add_box((0.45, 0.045, 1.56), pos=(0.225, 0.0, 0.0), mat=body_mat, bevel=0.005)
    dl.add_box((0.35, 0.02, 0.58), pos=(0.225, -0.022, 0.34), mat=trim_mat)  # Upper trim panel
    dl.add_box((0.35, 0.02, 0.58), pos=(0.225, -0.022, -0.34), mat=trim_mat)  # Lower trim panel
    dl.add_box((0.03, 0.045, 0.16), pos=(0.38, -0.04, 0.04), mat=handle_mat)  # Handle
    if is_medical:
        # Red cross on left medical locker door
        dl.add_box((0.18, 0.012, 0.055), pos=(0.225, -0.036, 0.34), mat=p["med_cross"])
        dl.add_box((0.055, 0.012, 0.18), pos=(0.225, -0.036, 0.34), mat=p["med_cross"])
    dl.finalize_object(uv_scale=1.1, location=(-0.46, -0.26, 0.88))

    # Right Door pivoted strictly at its right hinge edge (+0.46, -0.26, 0.88)
    dr = MeshBuilder("DoorR")
    dr.add_box((0.45, 0.045, 1.56), pos=(-0.225, 0.0, 0.0), mat=body_mat, bevel=0.005)
    dr.add_box((0.35, 0.02, 0.58), pos=(-0.225, -0.022, 0.34), mat=trim_mat)
    dr.add_box((0.35, 0.02, 0.58), pos=(-0.225, -0.022, -0.34), mat=trim_mat)
    dr.add_box((0.03, 0.045, 0.16), pos=(-0.38, -0.04, 0.04), mat=handle_mat)
    dr.finalize_object(uv_scale=1.1, location=(0.46, -0.26, 0.88))

    # LockVisual (heavy iron locking bar + brass padlock on front, toggled by ScavengeCabinet)
    lk = MeshBuilder("LockVisual")
    lk.add_box((0.98, 0.04, 0.085), pos=(0.0, -0.31, 0.92), mat=p["metal_iron"])
    lk.add_box((0.16, 0.075, 0.18), pos=(0.0, -0.35, 0.83), mat=p["metal_brass"], bevel=0.008)
    lk.add_box((0.09, 0.04, 0.09), pos=(0.0, -0.35, 0.95), mat=p["metal_steel"])  # shackle
    lk.finalize_object(uv_scale=1.4)

    export_glb(rel_path, max_tris=800)


def build_rubble_pile():
    """Gritty dark collapsed masonry, broken bricks, ash mound & splintered beams (matches ref_02 low profile)."""
    reset_scene()
    p = palette()
    rng = random.Random(107)
    mb = MeshBuilder("RubblePile")

    # Dark slumped dirt/ash & collapsed plaster core mounds (low profile, flush at Z >= 0)
    mounds = [
        (0.42, (0.0, 0.0, 0.16), (1.52, 1.14, 0.44), p["brick_rubble"]),
        (0.30, (-0.36, 0.06, 0.18), (1.12, 0.96, 0.56), p["concrete_grey"]),
        (0.28, (0.36, -0.05, 0.15), (1.14, 0.90, 0.50), p["wood_dark"]),
        (0.22, (0.02, 0.05, 0.32), (1.18, 0.86, 0.58), p["brick_rubble"]),
        (0.18, (-0.16, -0.18, 0.11), (1.08, 0.84, 0.42), p["concrete_grey"]),
    ]
    for rad, pos, sc, mat in mounds:
        verts = mb.add_ico(rad, subdivisions=1, pos=pos, scale=sc, rot=(0, 0, rng.uniform(0, 6.28)), mat=mat, jitter=0.26, rng=rng)
        for v in verts:
            if v.co.z < 0.0:
                v.co.z = 0.0

    # Scattered broken dark masonry bricks around base & peak
    brick_specs = [
        ((-0.58, -0.22, 0.045), (0.08, 0.14, 0.42), p["brick_rubble"]),
        ((0.54, -0.24, 0.045), (-0.06, -0.18, -0.65), p["brick_rubble"]),
        ((0.14, -0.38, 0.04), (0.05, 0.10, 0.25), p["concrete_grey"]),
        ((-0.24, 0.32, 0.055), (0.14, -0.10, 1.10), p["brick_rubble"]),
        ((0.28, 0.28, 0.06), (-0.12, 0.18, -0.40), p["concrete_grey"]),
        ((-0.08, -0.12, 0.42), (0.28, -0.22, 0.85), p["brick_rubble"]),
        ((0.22, -0.08, 0.36), (-0.22, 0.16, -0.55), p["brick_rubble"]),
    ]
    for bpos, brot, bmat in brick_specs:
        mb.add_box((0.22, 0.11, 0.085), pos=bpos, rot=brot, mat=bmat)

    # Splintered dark charred wooden rafters & bent iron rebar sticking naturally out of heap
    mb.add_box((1.24, 0.11, 0.07), pos=(0.10, -0.14, 0.36), rot=(0.14, -0.32, 0.26), mat=p["wood_dark"])
    mb.add_box((0.92, 0.10, 0.065), pos=(-0.22, 0.10, 0.42), rot=(-0.18, 0.36, -0.42), mat=p["wood_worn"])
    mb.add_box((0.68, 0.075, 0.045), pos=(0.24, 0.15, 0.28), rot=(0.24, 0.22, 0.58), mat=p["wood_dark"])
    mb.add_cylinder(0.014, 0.012, 0.72, segments=6, pos=(-0.14, -0.06, 0.52), rot=(0.35, -0.46, 0.15), mat=p["metal_rust"])

    mb.finalize_object(uv_scale=1.4)
    export_glb("props/rubble_pile.glb", max_tris=800)


def build_interior_door():
    """Hinged wooden panel door leaf: pivot at (0,0,0), extends along Godot +Z (Blender -Y) width 1.22m, height 2.22m."""
    reset_scene()
    p = palette()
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
    p = palette()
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

    # Tattered dark overhang cloth/curtain & leaning broken plank creating unmistakable stealth silhouette
    def drape_z(fx, fy, u, v):
        return 0.035 * math.sin(u * 11.0)

    mb.add_grid_sheet(1.16, 0.48, 5, 2, pos=(0.0, -0.18, 2.02), rot=(math.pi * 0.5, 0.0, 0.0), mat=p["fabric_tarp"], z_fn=drape_z, thickness=0.025)
    mb.add_box((0.14, 0.04, 1.15), pos=(-0.44, -0.22, 0.56), rot=(0.08, 0.22, 0.15), mat=p["wood_worn"])

    mb.finalize_object(uv_scale=1.1)
    export_glb("props/hiding_alcove.glb", max_tris=800)


def build_loot_bundle():
    """Battered salvage crate + slumped canvas supply sack & strapped roll."""
    reset_scene()
    p = palette()
    rng = random.Random(303)
    mb = MeshBuilder("LootBundle")

    # Open/battered wooden salvage crate
    mb.add_box((0.56, 0.42, 0.26), pos=(-0.12, 0.02, 0.13), rot=(0.0, 0.0, 0.10), mat=p["wood_warm"])
    mb.add_box((0.60, 0.46, 0.045), pos=(-0.12, 0.02, 0.24), rot=(0.0, 0.0, 0.10), mat=p["wood_dark"])
    # Slumped tied burlap/canvas supply sack beside crate
    verts = mb.add_ico(0.22, subdivisions=1, pos=(0.24, -0.04, 0.17), scale=(1.08, 0.92, 0.85), mat=p["fabric_sack"], jitter=0.14, rng=rng)
    for v in verts:
        if v.co.z < 0.0:
            v.co.z = 0.0
    mb.add_cylinder(0.06, 0.09, 0.08, segments=7, pos=(0.24, -0.04, 0.35), mat=p["fabric_sack"])
    # Rolled tarp/cloth strapped on top of crate
    mb.add_cylinder(0.075, 0.075, 0.44, segments=8, pos=(-0.10, 0.0, 0.33), rot=(0.0, math.pi * 0.5, 0.28), mat=p["fabric_blanket"])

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
    mb.add_box((0.86, 0.055, 0.26), pos=(0.06, 0.78, 1.84), rot=(0.0, -0.03, 0.0), mat=p["sign_accent"])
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
    p = palette()
    mb = MeshBuilder("PropRadiator")

    # 8 cast-iron vertical radiator fins
    for i in range(8):
        fx = -0.42 + i * 0.12
        mb.add_box((0.045, 0.14, 0.62), pos=(fx, 0.0, 0.42), mat=p["metal_iron"], bevel=0.006)
    # Top & bottom manifold pipes
    mb.add_cylinder(0.026, 0.026, 1.02, segments=6, pos=(0.0, 0.0, 0.66), rot=(0.0, math.pi * 0.5, 0.0), mat=p["metal_dark"])
    mb.add_cylinder(0.026, 0.026, 1.02, segments=6, pos=(0.0, 0.0, 0.18), rot=(0.0, math.pi * 0.5, 0.0), mat=p["metal_dark"])
    # Floor inlet pipe & round shutoff valve wheel
    mb.add_cylinder(0.018, 0.018, 0.72, segments=6, pos=(-0.54, 0.0, 0.36), mat=p["metal_dark"])
    mb.add_cylinder(0.042, 0.042, 0.016, segments=8, pos=(-0.54, 0.0, 0.73), mat=p["metal_rust"])
    # Legs
    for lx in (-0.42, 0.42):
        mb.add_box((0.05, 0.14, 0.12), pos=(lx, 0.0, 0.06), mat=p["metal_dark"])

    mb.finalize_object(uv_scale=1.5)
    export_glb("props/prop_radiator.glb", max_tris=800)


def build_prop_broken_sofa():
    """Saggy, worn-out abandoned 2-seater sofa."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("PropBrokenSofa")

    # Exposed wooden base frame & 4 squat legs (one slightly crooked!)
    for lx, ly in ((-0.76, -0.32), (0.76, -0.32), (-0.76, 0.32), (0.76, 0.32)):
        mb.add_box((0.07, 0.07, 0.14), pos=(lx, ly, 0.07), mat=p["wood_dark"])
    mb.add_box((1.62, 0.74, 0.18), pos=(0.0, 0.0, 0.22), mat=p["fabric_sofa"])

    # Slanted backrest & uneven worn armrests
    mb.add_box((1.64, 0.18, 0.62), pos=(0.0, 0.30, 0.58), rot=(0.14, 0.0, 0.0), mat=p["fabric_sofa"], bevel=0.025)
    mb.add_box((0.18, 0.74, 0.42), pos=(-0.78, -0.02, 0.46), rot=(0.0, -0.06, 0.0), mat=p["fabric_sofa"], bevel=0.02)
    mb.add_box((0.18, 0.74, 0.40), pos=(0.78, -0.02, 0.44), rot=(0.0, 0.09, 0.0), mat=p["fabric_sofa"], bevel=0.02)

    # Two slightly askew lumpy seat cushions
    mb.add_box((0.68, 0.56, 0.14), pos=(-0.35, -0.08, 0.37), rot=(0.03, -0.04, 0.03), mat=p["fabric_blanket"], bevel=0.025)
    mb.add_box((0.68, 0.56, 0.14), pos=(0.35, -0.12, 0.36), rot=(-0.05, 0.05, -0.07), mat=p["fabric_sofa"], bevel=0.025)

    mb.finalize_object(uv_scale=1.1)
    export_glb("props/prop_broken_sofa.glb", max_tris=800)


def build_prop_wood_table_chair():
    """Weathered wooden dining table + slightly askew slatted chair + tin mug."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("PropWoodTableChair")

    # Table centered at X = -0.12
    tx = -0.12
    mb.add_box((1.06, 0.68, 0.055), pos=(tx, 0.0, 0.74), mat=p["wood_plank"], bevel=0.006)
    mb.add_box((0.94, 0.56, 0.08), pos=(tx, 0.0, 0.68), mat=p["wood_dark"])
    for lx in (-0.46, 0.46):
        for ly in (-0.27, 0.27):
            mb.add_box((0.06, 0.06, 0.72), pos=(tx + lx, ly, 0.36), mat=p["wood_dark"])
    # Tin mug & folded paper on table
    mb.add_cylinder(0.04, 0.042, 0.095, segments=8, pos=(tx - 0.22, -0.08, 0.815), mat=p["metal_steel"])
    mb.add_box((0.22, 0.16, 0.008), pos=(tx + 0.16, 0.06, 0.772), rot=(0.0, 0.0, 0.22), mat=p["paper_clutter"])

    # Askew wooden chair tucked on right side (X = +0.58)
    cx, cy, crot = 0.58, -0.04, -0.32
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

    mb.finalize_object(uv_scale=1.2)
    export_glb("props/prop_wood_table_chair.glb", max_tris=800)


def build_prop_empty_crates():
    """Stacked weathered wooden supply crates."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("PropEmptyCrates")

    def add_crate(size, pos, rot_z, mat_main, mat_trim):
        sx, sy, sz = size
        mb.add_box((sx * 0.92, sy * 0.92, sz * 0.92), pos=pos, rot=(0.0, 0.0, rot_z), mat=mat_main)
        # Outer frame corner posts & top/bottom rails (low-poly crisp silhouette)
        mb.add_box((sx, sy, 0.055), pos=(pos[0], pos[1], pos[2] + sz * 0.46), rot=(0.0, 0.0, rot_z), mat=mat_trim)
        mb.add_box((sx, sy, 0.055), pos=(pos[0], pos[1], pos[2] - sz * 0.46), rot=(0.0, 0.0, rot_z), mat=mat_trim)

    add_crate((0.56, 0.48, 0.46), (-0.18, 0.02, 0.23), 0.08, p["wood_warm"], p["wood_dark"])
    add_crate((0.46, 0.42, 0.40), (0.34, -0.06, 0.20), -0.22, p["wood_worn"], p["wood_dark"])
    add_crate((0.44, 0.38, 0.36), (-0.08, 0.04, 0.64), 0.32, p["wood_plank"], p["wood_dark"])

    mb.finalize_object(uv_scale=1.3)
    export_glb("props/prop_empty_crates.glb", max_tris=800)


def build_prop_tilted_frame():
    """Subtle dark crooked wartime framed picture hanging on a back wall (matches ref_01/ref_02 muted art)."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("PropTiltedFrame")

    tilt = 0.09  # subtle melancholic wartime tilt
    mb.add_box((0.76, 0.040, 0.58), pos=(0.0, -0.022, 0.0), rot=(0.0, tilt, 0.0), mat=p["wood_dark"])
    # Aged muted charcoal-sepia canvas (never glaring bright white!)
    mb.add_box((0.62, 0.02, 0.44), pos=(0.0, -0.036, 0.0), rot=(0.0, tilt, 0.0), mat=p["concrete_grey"])
    # Subtle dark silhouette composition inside frame
    mb.add_box((0.58, 0.01, 0.16), pos=(0.0, -0.044, -0.09), rot=(0.0, tilt, 0.0), mat=p["wood_dark"])
    mb.add_box((0.16, 0.01, 0.22), pos=(-0.08, -0.044, 0.04), rot=(0.0, tilt, 0.0), mat=p["ruin_dark"])

    mb.finalize_object(uv_scale=1.5)
    export_glb("props/prop_tilted_frame.glb", max_tris=200)


def build_prop_floor_clutter():
    """Low-profile scattered wartime room clutter: newspapers, dented bucket, tins, fallen board."""
    reset_scene()
    p = palette()
    mb = MeshBuilder("PropFloorClutter")

    # Scattered yellowed newspapers
    mb.add_box((0.30, 0.22, 0.008), pos=(-0.38, -0.12, 0.005), rot=(0.0, 0.0, 0.42), mat=p["paper_clutter"])
    mb.add_box((0.26, 0.20, 0.008), pos=(-0.20, 0.08, 0.005), rot=(0.0, 0.0, -0.35), mat=p["paper_clutter"])
    mb.add_box((0.24, 0.18, 0.008), pos=(0.28, -0.18, 0.005), rot=(0.0, 0.0, 0.78), mat=p["paper_clutter"])
    # Dented metal bucket tipped slightly on its side
    mb.add_cylinder(0.10, 0.135, 0.26, segments=8, pos=(0.38, 0.14, 0.13), rot=(0.0, 0.08, 0.0), mat=p["metal_iron"])
    # Empty tin cans & fallen wooden plank
    mb.add_cylinder(0.042, 0.042, 0.11, segments=7, pos=(0.06, -0.04, 0.055), mat=p["metal_steel"])
    mb.add_cylinder(0.038, 0.038, 0.10, segments=7, pos=(0.14, -0.12, 0.038), rot=(math.pi * 0.5, 0.0, 0.6), mat=p["metal_rust"])
    mb.add_box((0.68, 0.11, 0.025), pos=(-0.06, 0.22, 0.015), rot=(0.0, 0.0, -0.24), mat=p["wood_plank"])

    mb.finalize_object(uv_scale=1.6)
    export_glb("props/prop_floor_clutter.glb", max_tris=500)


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
    build_prop_tilted_frame()
    build_prop_floor_clutter()
    print("=== Facilities & Props complete! ===")


if __name__ == "__main__":
    main()
