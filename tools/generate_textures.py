#!/usr/bin/env python3
"""
Procedural seamless charcoal cross-hatching, weathered surface grunge,
paper tooth, and soft lamp halo texture generator for `this-plague-of-ours`.

Outputs lightweight Web-friendly PNG textures under `assets/textures/`.
"""

import math
import os
import numpy as np
from PIL import Image

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
TEX_DIR = os.path.join(PROJECT_ROOT, "assets", "textures")


def ensure_dir(p: str):
    os.makedirs(p, exist_ok=True)


def tileable_fbm(size: int, base_freq: int, octaves: int, seed: int, persistence: float = 0.52) -> np.ndarray:
    """Generates strictly seamless periodic 2D fBm noise in [0, 1] using FFT/periodic trigonometric harmonics."""
    rng = np.random.default_rng(seed)
    y = np.linspace(0.0, 2.0 * math.pi, size, endpoint=False)
    x = np.linspace(0.0, 2.0 * math.pi, size, endpoint=False)
    xx, yy = np.meshgrid(x, y)

    acc = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    amp_sum = 0.0
    for oct_i in range(octaves):
        freq = base_freq * (2 ** oct_i)
        # Build periodic value grid of shape (freq, freq) and smoothly bilinearly upsample via bicubic PIL
        grid = rng.random((freq, freq)).astype(np.float32)
        # Pad with periodic wrap before resizing so edges match 100% seamlessly
        pad = 2
        wrapped = np.pad(grid, pad, mode="wrap")
        # Resize wrapped grid so inner region maps exactly to [0, size)
        img = Image.fromarray((wrapped * 255.0).astype(np.uint8), mode="L")
        scale = size / float(freq)
        big_sz = int(round((freq + 2 * pad) * scale))
        resized = np.asarray(img.resize((big_sz, big_sz), Image.Resampling.BICUBIC), dtype=np.float32) / 255.0
        start = int(round(pad * scale))
        layer = resized[start:start + size, start:start + size]
        if layer.shape != (size, size):
            layer = np.asarray(
                Image.fromarray((layer * 255.0).astype(np.uint8)).resize((size, size), Image.Resampling.BILINEAR),
                dtype=np.float32,
            ) / 255.0
        acc += layer * amp
        amp_sum += amp
        amp *= persistence
    out = acc / max(amp_sum, 1e-6)
    return np.clip(out, 0.0, 1.0)


def draw_tileable_strokes(size: int, angle_deg: float, count: int, width_range, length_range, opacity_range, seed: int) -> np.ndarray:
    """
    Renders organic dry-charcoal strokes wrapped seamlessly across a periodic (size x size) canvas.
    Returns float array in [0, 1] where 1.0 = clean white paper, 0.0 = dense charcoal black.
    """
    rng = np.random.default_rng(seed)
    canvas = np.ones((size, size), dtype=np.float32)
    paper_tooth = tileable_fbm(size, base_freq=16, octaves=3, seed=seed + 77)

    rad = math.radians(angle_deg)
    dx_base = math.cos(rad)
    dy_base = math.sin(rad)

    for _ in range(count):
        x0 = rng.uniform(0, size)
        y0 = rng.uniform(0, size)
        ang_jit = rad + rng.uniform(-0.085, 0.085)
        dx = math.cos(ang_jit)
        dy = math.sin(ang_jit)
        nx = -dy
        ny = dx

        length = rng.uniform(length_range[0], length_range[1])
        width = rng.uniform(width_range[0], width_range[1])
        opacity = rng.uniform(opacity_range[0], opacity_range[1])
        wobble_amp = rng.uniform(0.3, 1.4)
        wobble_freq = rng.uniform(0.05, 0.14)
        wobble_phase = rng.uniform(0, 6.28)

        steps = max(int(length * 1.4), 8)
        ts = np.linspace(0.0, 1.0, steps)
        # Taper pressure gently at stroke start and end
        taper = np.sin(ts * math.pi) ** 0.55
        dist = ts * length
        wob = np.sin(dist * wobble_freq + wobble_phase) * wobble_amp

        cx = x0 + dx * dist + nx * wob
        cy = y0 + dy * dist + ny * wob

        # Stamp small cross-section brush across stroke width
        half_w = max(1, int(math.ceil(width)))
        for ow in np.linspace(-width * 0.5, width * 0.5, max(2, half_w * 2)):
            falloff = max(0.0, 1.0 - abs(ow) / max(width * 0.65, 0.5))
            px = np.mod(np.round(cx + nx * ow).astype(np.int32), size)
            py = np.mod(np.round(cy + ny * ow).astype(np.int32), size)
            tooth = paper_tooth[py, px]
            # Dry charcoal catches on paper ridges (higher tooth -> darker deposit)
            deposit = opacity * taper * falloff * np.clip((tooth - 0.16) * 1.45, 0.15, 1.0)
            canvas[py, px] = np.minimum(canvas[py, px], 1.0 - deposit)

    # Subtle toothy smudge blur to feel like real soft willow charcoal
    img = Image.fromarray(np.clip(canvas * 255.0, 0, 255).astype(np.uint8), mode="L")
    arr = np.asarray(img, dtype=np.float32) / 255.0
    return arr


def save_gray(arr: np.ndarray, filename: str):
    path = os.path.join(TEX_DIR, filename)
    img = Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), mode="L")
    img.save(path, optimize=True)
    kb = os.path.getsize(path) / 1024.0
    print(f"[TEX] {filename:30s} | {img.size[0]}x{img.size[1]} | {kb:5.1f} KB")


def generate_hatch_tiers():
    sz = 256
    paper = tileable_fbm(sz, base_freq=14, octaves=3, seed=11)
    # Tier 1: crisp visible diagonal dry-graphite charcoal strokes (~ -44 deg)
    s1 = draw_tileable_strokes(sz, angle_deg=-44.0, count=260, width_range=(1.2, 2.5), length_range=(42, 118), opacity_range=(0.48, 0.84), seed=101)
    h_light = np.clip(s1 * (0.93 + 0.07 * paper), 0.10, 1.0)
    save_gray(h_light, "hatch_light.png")

    # Tier 2: bold diagonal + opposing cross-hatch (+38 deg) for shaded wall corners & mid-shadows
    s2a = draw_tileable_strokes(sz, angle_deg=-44.0, count=360, width_range=(1.4, 2.9), length_range=(48, 128), opacity_range=(0.56, 0.90), seed=202)
    s2b = draw_tileable_strokes(sz, angle_deg=38.0, count=260, width_range=(1.2, 2.4), length_range=(38, 102), opacity_range=(0.46, 0.78), seed=203)
    h_mid = np.clip(np.minimum(s2a, s2b * 0.96 + 0.04) * (0.88 + 0.12 * paper), 0.06, 1.0)
    save_gray(h_mid, "hatch_mid.png")

    # Tier 3: dense gritty charcoal shadow cross-hatching (3 angles + heavy soot wash)
    s3a = draw_tileable_strokes(sz, angle_deg=-44.0, count=480, width_range=(1.7, 3.6), length_range=(52, 136), opacity_range=(0.66, 0.94), seed=303)
    s3b = draw_tileable_strokes(sz, angle_deg=38.0, count=410, width_range=(1.6, 3.2), length_range=(44, 124), opacity_range=(0.60, 0.88), seed=304)
    s3c = draw_tileable_strokes(sz, angle_deg=-78.0, count=240, width_range=(1.4, 2.8), length_range=(36, 98), opacity_range=(0.48, 0.78), seed=305)
    h_dark = np.clip(np.minimum(np.minimum(s3a, s3b), s3c) * (0.72 + 0.28 * paper), 0.02, 0.92)
    save_gray(h_dark, "hatch_dark.png")


def generate_surface_grunges():
    sz = 256
    y_idx = np.arange(sz)
    x_idx = np.arange(sz)
    xx, yy = np.meshgrid(x_idx, y_idx)

    # 1. Organic weathered peeling plaster + damp water stains + mottled soot + hairline cracks (ref_01/02 walls!)
    broad = tileable_fbm(sz, base_freq=3, octaves=4, seed=401)
    med = tileable_fbm(sz, base_freq=7, octaves=4, seed=404)
    fine = tileable_fbm(sz, base_freq=22, octaves=3, seed=402)
    # Organic multi-layer plaster flaking (smooth blotchy depressions where outer plaster peeled off)
    peel_noise = tileable_fbm(sz, base_freq=5, octaves=4, seed=409)
    peel_mask = np.clip((peel_noise - 0.44) * 5.2, 0.0, 1.0)
    # Soft faint aged vertical wallpaper grain (subtle, never harsh stripes)
    stripes = 0.5 + 0.5 * np.sin(xx * (2.0 * math.pi * 12.0 / sz) + broad * 1.4)
    wallpaper = 0.91 + 0.09 * stripes
    exposed_undercoat = 0.44 + 0.30 * med * (0.72 + 0.28 * fine)
    water_streaks = draw_tileable_strokes(sz, angle_deg=89.0, count=72, width_range=(1.4, 4.5), length_range=(38, 128), opacity_range=(0.14, 0.34), seed=405)
    cracks = draw_tileable_strokes(sz, angle_deg=68.0, count=34, width_range=(0.8, 1.5), length_range=(26, 76), opacity_range=(0.24, 0.48), seed=403)
    plaster = (exposed_undercoat * (1.0 - peel_mask) + (0.68 + 0.32 * broad) * wallpaper * peel_mask)
    plaster = plaster * (0.74 + 0.26 * fine) * (0.68 + 0.32 * water_streaks) * (0.68 + 0.32 * cracks)
    p_min, p_max = np.percentile(plaster, 2), np.percentile(plaster, 98)
    plaster = np.clip((plaster - p_min) / max(p_max - p_min, 1e-4) * 0.68 + 0.30, 0.24, 1.0)
    save_gray(plaster, "grunge_plaster.png")

    # 2. Worn timber floorboards & weathered dark wood grain (floors, furniture, stairs, ref_01/02!)
    grain_base = tileable_fbm(sz, base_freq=6, octaves=4, seed=501)
    wood_streak = tileable_fbm(sz, base_freq=10, octaves=4, seed=502)
    fiber = np.sin(yy * 0.46 + grain_base * 10.5) * 0.5 + 0.5
    plank_seams = np.ones((sz, sz), dtype=np.float32)
    for row in (0, 32, 64, 96, 128, 160, 192, 224):
        plank_seams[row:row + 2, :] = 0.22
        plank_seams[(row + 2) % sz, :] = 0.74
    # Slight per-plank brightness variation so wooden floorboards look authentically aged
    plank_var = np.ones((sz, sz), dtype=np.float32)
    plank_tones = (0.78, 0.96, 0.84, 0.72, 0.92, 0.80, 0.88, 0.75)
    for pi, tone in enumerate(plank_tones):
        plank_var[pi * 32:(pi + 1) * 32, :] = tone
    scratches = draw_tileable_strokes(sz, angle_deg=3.0, count=120, width_range=(0.9, 2.0), length_range=(40, 120), opacity_range=(0.24, 0.50), seed=503)
    wood = (0.52 + 0.34 * wood_streak + 0.14 * fiber) * plank_var * (0.76 + 0.24 * scratches) * (0.28 + 0.72 * plank_seams)
    wood = np.clip(wood, 0.18, 1.0)
    save_gray(wood, "grunge_wood.png")

    # 3. Distressed brick / concrete / cast-iron surface grunge
    pitting = tileable_fbm(sz, base_freq=12, octaves=4, seed=601)
    mottle = tileable_fbm(sz, base_freq=4, octaves=3, seed=602)
    wear = draw_tileable_strokes(sz, angle_deg=-25.0, count=115, width_range=(1.1, 2.5), length_range=(22, 68), opacity_range=(0.30, 0.58), seed=603)
    brick_metal = 0.36 + 0.64 * (0.46 * mottle + 0.34 * pitting + 0.20 * wear)
    brick_metal = np.clip(brick_metal, 0.24, 1.0)
    save_gray(brick_metal, "grunge_brick_metal.png")

    # 4. Paper tooth grain for subtle atmospheric post finish
    p_tooth = tileable_fbm(sz, base_freq=20, octaves=3, seed=701)
    p_fibers = draw_tileable_strokes(sz, angle_deg=-35.0, count=75, width_range=(0.7, 1.3), length_range=(16, 48), opacity_range=(0.12, 0.26), seed=702)
    paper_grain = np.clip(0.32 + 0.46 * p_tooth + 0.22 * p_fibers, 0.0, 1.0)
    save_gray(paper_grain, "paper_grain.png")


def generate_lamp_halo():
    """128x128 soft radial glow texture (RGBA) for warm/cool hanging lamp halos & subtle dust motes."""
    sz = 128
    lin = np.linspace(-1.0, 1.0, sz)
    xx, yy = np.meshgrid(lin, lin)
    r = np.sqrt(xx * xx + yy * yy)
    alpha = np.clip(1.0 - r, 0.0, 1.0)
    # Smooth exponential soft halo falloff
    glow = (alpha ** 2.6) * 0.92 + np.exp(-r * r * 14.0) * 0.45
    glow = np.clip(glow, 0.0, 1.0)
    rgba = np.zeros((sz, sz, 4), dtype=np.uint8)
    rgba[:, :, 0] = 255
    rgba[:, :, 1] = 250
    rgba[:, :, 2] = 240
    rgba[:, :, 3] = (glow * 255.0).astype(np.uint8)
    path = os.path.join(TEX_DIR, "lamp_halo.png")
    Image.fromarray(rgba, mode="RGBA").save(path, optimize=True)
    kb = os.path.getsize(path) / 1024.0
    print(f"[TEX] {'lamp_halo.png':30s} | {sz}x{sz} RGBA | {kb:5.1f} KB")


def main():
    ensure_dir(TEX_DIR)
    print("=== Generating Stage 6 Charcoal & Grunge Textures ===")
    generate_hatch_tiers()
    generate_surface_grunges()
    generate_lamp_halo()
    print("=== Texture generation complete! ===")


if __name__ == "__main__":
    main()
