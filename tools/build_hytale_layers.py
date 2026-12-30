#!/usr/bin/env python3
"""
TERARIUM WORLDGEN V2 — ILLUSTRATED HYTALE 2x2-BLOCK (64x64 = 32px/block) TEXTURE2DARRAY PACK!

Following official Hytale art direction (32px/block illustrated albedo, soft colored shadows,
zero harsh Minecraft 16x16 static!) + WorldGen V2 Greedy Meshing contract:
  - Each layer is 64x64 pixels = seamless 2x2 world blocks (world_uv = world_coord * 0.5)!
  - Eliminates 1x1 block grid repetition AND completely prevents mipmap/atlas seam bleeding
    when Greedy Meshing merges large flat grass/stone surfaces!
  - Saved as a crisp vertical strip `res://worldgen_v2/data/textures/hytale_layers_64.png`
    (64 x (64 * N_LAYERS)) sliced into a Godot `Texture2DArray` at startup, PLUS a visual
    contact sheet preview in scratch for QA inspection!
"""

import os
import math
import random
from PIL import Image, ImageDraw

OUT_STRIP = "/home/antigravity/phelb351-spec/Terarium/worldgen_v2/data/textures/hytale_layers_64.png"
OUT_PREVIEW = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/48b3afba-128c-4716-9309-7a24e6de8826/scratch/v18_wg2/hytale_layers_preview.png"
S = 64  # 64x64 per layer = 2x2 blocks at 32px/block!


def clamp(v, lo, hi): return lo if v < lo else (hi if v > hi else v)
def lerp(a, b, t): return a + (b - a) * t
def lerp_col(c0, c1, t):
    t = clamp(t, 0.0, 1.0)
    return (
        int(round(c0[0] + (c1[0] - c0[0]) * t)),
        int(round(c0[1] + (c1[1] - c0[1]) * t)),
        int(round(c0[2] + (c1[2] - c0[2]) * t)),
    )


def pnoise(x, y, seed, period):
    def h(ix, iy):
        ix %= period; iy %= period
        n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0x7FFFFFFF
        n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
        return (n & 0xFFFF) / 65535.0
    x0 = int(math.floor(x)); y0 = int(math.floor(y))
    fx = x - x0; fy = y - y0
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    return lerp(lerp(h(x0, y0), h(x0 + 1, y0), ux), lerp(h(x0, y0 + 1), h(x0 + 1, y0 + 1), ux), uy)


def fbm(x, y, seed, base_scale=16.0):
    v = 0.0; amp = 0.56; freq = 1.0
    for o in range(3):
        p = max(2, int(round(S / (base_scale / freq))))
        v += amp * pnoise(x / base_scale * freq, y / base_scale * freq, seed + o * 97, p)
        freq *= 2.0; amp *= 0.48
    return clamp(v, 0.0, 1.0)


def paint_meadow_top(c_dark, c_mid, c_light, seed=11, flecks=44):
    """Velvety illustrated Hytale 2x2 grass top (low contrast, lush subtle painted blades!)."""
    img = Image.new("RGBA", (S, S), c_mid + (255,))
    px = img.load()
    for y in range(S):
        for x in range(S):
            n = fbm(x, y, seed, 16.0)
            st = pnoise((x + y * 0.32) / 5.0, y / 10.0, seed + 55, 16)
            t = clamp(n * 0.68 + st * 0.32, 0.0, 1.0)
            col = lerp_col(c_dark, c_mid, t * 1.6) if t < 0.52 else lerp_col(c_mid, c_light, (t - 0.52) / 0.48)
            px[x, y] = col + (255,)
    rng = random.Random(seed + 777)
    for _ in range(flecks):
        bx, by = rng.randrange(S), rng.randrange(S)
        col = c_light if rng.random() > 0.45 else c_dark
        for k in range(3):
            px[(bx + k) % S, (by - k) % S] = lerp_col(px[(bx + k) % S, (by - k) % S][:3], col, 0.48) + (255,)
    return img


def paint_hanging_grass_side(c_deep, c_dark, c_mid, c_light, seed=21):
    """
    Signature Hytale FULL-HEIGHT hanging grass side (tiles cleanly every 32px vertically
    so 1-block terraces ALWAYS show bright lip + lush cascading grass blades!).
    """
    img = Image.new("RGBA", (S, S), c_dark + (255,))
    px = img.load()
    for y in range(S):
        ly = y % 32  # Repeat cleanly every 1 block vertically!
        ny = ly / 31.0
        for x in range(S):
            w1 = math.sin(x * 0.45 + seed) * 2.4 + math.cos(x * 1.1) * 1.2
            w2 = math.sin(x * 0.65 + 2.1 + seed) * 2.2 + math.sin(x * 1.7) * 1.0
            tier = ((ly + w1) % 10.5) / 10.5
            blade = math.sin(x * 1.35 + math.floor((ly + w1) / 10.5) * 2.1) * 0.5 + 0.5
            n = fbm(x, y, seed, 12.0)
            sh = clamp((1.0 - ny * 0.42) * 0.55 + tier * 0.24 + blade * 0.21 + (n - 0.5) * 0.14, 0.0, 1.0)
            if ly < 4 + int(w2 * 0.45):
                col = lerp_col(c_mid, c_light, clamp(sh + 0.16, 0.0, 1.0))
            elif tier < 0.22:
                col = lerp_col(c_deep, c_dark, sh)
            else:
                col = lerp_col(c_dark, c_mid, sh)
            px[x, y] = col + (255,)
    return img


def paint_soil(c_dark, c_mid, c_light, seed=31, stratified=False):
    img = Image.new("RGBA", (S, S), c_mid + (255,))
    px = img.load()
    for y in range(S):
        for x in range(S):
            if stratified:
                n = fbm(x, y * 1.6, seed, 14.0)
                band = 0.5 + 0.5 * math.sin(y * 0.35 + n * 2.6)
                t = clamp(n * 0.62 + band * 0.38, 0.0, 1.0)
            else:
                t = fbm(x, y, seed, 12.0)
            col = lerp_col(c_dark, c_mid, t * 1.7) if t < 0.5 else lerp_col(c_mid, c_light, (t - 0.5) * 1.8)
            px[x, y] = col + (255,)
    rng = random.Random(seed + 91)
    for _ in range(38):
        bx, by = rng.randrange(S), rng.randrange(S)
        col = c_light if rng.random() > 0.5 else c_dark
        for dx, dy in ((0, 0), (1, 0), (0, 1)):
            px[(bx + dx) % S, (by + dy) % S] = lerp_col(px[(bx + dx) % S, (by + dy) % S][:3], col, 0.45) + (255,)
    return img


def paint_hytale_stone(c_dark, c_mid, c_light, seed=51, strata_mode=False):
    """Illustrated Hytale carved limestone/slate/sandstone courses across 2x2 blocks (zero TV static!)."""
    img = Image.new("RGBA", (S, S), c_mid + (255,))
    px = img.load()
    for y in range(S):
        for x in range(S):
            n = fbm(x, y, seed, 14.0)
            if strata_mode:
                w = math.sin(y * 0.28 + n * 1.8) * 0.5 + 0.5
                t = clamp(n * 0.45 + w * 0.55, 0.0, 1.0)
            else:
                t = clamp(n * 0.85 + 0.08, 0.0, 1.0)
            px[x, y] = lerp_col(c_dark, c_light, t) + (255,)

    courses = [
        (0,  11, [0, 21, 44]),
        (11, 22, [10, 34, 54]),
        (22, 32, [4, 26, 48]),
        (32, 43, [14, 38, 58]),
        (43, 54, [2, 24, 46]),
        (54, 64, [12, 36, 56]),
    ]
    for ri, (y0, y1, splits) in enumerate(courses):
        for y in range(y0, y1):
            for x in range(S):
                bi = sum(1 for sx in splits if x >= sx)
                tint = ((ri * 7 + bi * 13 + seed) % 5 - 2) * 0.042
                r, g, b, _ = px[x, y]
                r = clamp(int(r * (1.0 + tint)), 0, 255)
                g = clamp(int(g * (1.0 + tint)), 0, 255)
                b = clamp(int(b * (1.0 + tint)), 0, 255)
                if y == y0:
                    r, g, b = lerp_col((r, g, b), c_light, 0.36)
                elif y == y1 - 1:
                    r, g, b = lerp_col((r, g, b), c_dark, 0.48)
                for sx in splits:
                    if x == sx:
                        r, g, b = lerp_col((r, g, b), c_dark, 0.42)
                    elif x == (sx + 1) % S:
                        r, g, b = lerp_col((r, g, b), c_light, 0.26)
                px[x, y] = (r, g, b, 255)
    return img


def paint_mossy_stone_side(seed=41):
    stone = paint_hytale_stone((104, 114, 124), (128, 140, 150), (158, 170, 178), seed=seed + 5)
    grass = paint_hanging_grass_side((44, 86, 20), (62, 114, 24), (88, 152, 34), (118, 186, 46), seed=seed)
    spx = stone.load(); gpx = grass.load()
    for x in range(S):
        hang = int(12 + 3.8 * math.sin(x * 0.45) + 2.2 * math.cos(x * 1.25))
        for y in range(S):
            ly = y % 32
            if ly < hang:
                spx[x, y] = gpx[x, y]
            elif ly == hang:
                r, g, b, _ = spx[x, y]
                spx[x, y] = (int(r * 0.66), int(g * 0.70), int(b * 0.74), 255)
    return stone


def paint_ruin_marble(seed=61):
    img = paint_hytale_stone((174, 184, 192), (208, 216, 222), (236, 241, 244), seed=seed)
    px = img.load()
    for y in range(S):
        for x in range(S):
            flute = math.sin(x * math.pi * 2.0 / 8.0) * 0.065
            r, g, b, _ = px[x, y]
            px[x, y] = (clamp(int(r * (1 + flute)), 0, 255), clamp(int(g * (1 + flute)), 0, 255), clamp(int(b * (1 + flute)), 0, 255), 255)
    return img


def paint_bark(c_dark, c_mid, c_light, seed=71, birch=False):
    img = Image.new("RGBA", (S, S), c_mid + (255,))
    px = img.load()
    for y in range(S):
        for x in range(S):
            if birch:
                n = fbm(x, y, seed, 14.0)
                col = lerp_col(c_mid, c_light, n)
                hs = pnoise(x / 8.0, y / 2.2, seed + 22, 16)
                if hs > 0.79 and (y % 4 != 0):
                    col = lerp_col(col, c_dark, 0.72)
                px[x, y] = col + (255,)
            else:
                groove = math.sin(x * 0.62 + fbm(x, y, seed, 10.0) * 2.8) * 0.5 + 0.5
                n = fbm(x * 1.3, y * 0.6, seed + 12, 12.0)
                t = clamp(groove * 0.65 + n * 0.35, 0.0, 1.0)
                col = lerp_col(c_dark, c_mid, t * 1.6) if t < 0.5 else lerp_col(c_mid, c_light, (t - 0.5) * 1.8)
                px[x, y] = col + (255,)
    return img


def paint_water_or_lava(c_deep, c_mid, c_hi, seed=91):
    img = Image.new("RGBA", (S, S), c_mid + (235,))
    px = img.load()
    for y in range(S):
        for x in range(S):
            w1 = pnoise((x + y * 0.4) / 8.0, y / 8.0, seed, 8)
            w2 = pnoise(x / 5.0, (y - x * 0.3) / 6.0, seed + 33, 12)
            t = clamp(w1 * 0.58 + w2 * 0.42, 0.0, 1.0)
            if t > 0.78:
                col = lerp_col(c_mid, c_hi, (t - 0.78) / 0.22)
            else:
                col = lerp_col(c_deep, c_mid, t / 0.78)
            px[x, y] = col + (235,)
    return img


def paint_cutout_leaves(c_deep, c_dark, c_mid, c_light, c_hi, seed=101, pine=False):
    """Crisp 64x64 illustrated foliage block texture (tiling organic leaves with subtle sky gaps!)."""
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = random.Random(seed)
    for _ in range(135):
        cx = rng.uniform(0, S); cy = rng.uniform(0, S)
        rad = rng.uniform(3.2, 6.2) if not pine else rng.uniform(2.5, 4.8)
        t_up = rng.uniform(0.0, 1.0)
        col = c_deep if t_up < 0.22 else (c_dark if t_up < 0.48 else (c_mid if t_up < 0.78 else c_light))
        for ox in (-S, 0, S):
            for oy in (-S, 0, S):
                if -8 <= cx + ox <= S + 8 and -8 <= cy + oy <= S + 8:
                    d.ellipse((cx + ox - rad, cy + oy - rad, cx + ox + rad, cy + oy + rad), fill=col + (255,))
    for _ in range(55):
        lx, ly = rng.randrange(S), rng.randrange(S)
        if img.getpixel((lx, ly))[3] > 128:
            img.putpixel((lx, ly), c_hi + (255,))
    return img


def paint_glow_crystal(c_dark, c_mid, c_hi, seed=121):
    img = Image.new("RGBA", (S, S), c_mid + (255,))
    px = img.load()
    for y in range(S):
        for x in range(S):
            facet = abs(math.sin((x * 0.25 + y * 0.14) + fbm(x, y, seed, 16.0) * 2.2))
            col = lerp_col(c_dark, c_mid, facet * 1.4) if facet < 0.6 else lerp_col(c_mid, c_hi, (facet - 0.6) / 0.4)
            px[x, y] = col + (255,)
    return img


def paint_obsidian(seed=131):
    img = paint_hytale_stone((28, 22, 40), (44, 34, 62), (76, 54, 108), seed=seed)
    px = img.load()
    # Glowing violet-magenta volcanic veins!
    for y in range(S):
        for x in range(S):
            n = fbm(x * 1.2, y * 1.2, seed + 50, 12.0)
            if abs(n - 0.5) < 0.032:
                px[x, y] = (156, 78, 224, 255)
    return img


LAYERS = [
    ("00_emerald_grass_top",   lambda: paint_meadow_top((70, 124, 30), (88, 146, 38), (108, 168, 48), 11)),
    ("01_emerald_grass_side",  lambda: paint_hanging_grass_side((32, 66, 16), (48, 94, 22), (68, 124, 30), (92, 150, 40), 21)),
    ("02_autumn_grass_top",    lambda: paint_meadow_top((144, 84, 34), (170, 104, 42), (194, 126, 54), 13)),
    ("03_autumn_grass_side",   lambda: paint_hanging_grass_side((94, 48, 18), (120, 66, 26), (148, 88, 34), (176, 112, 46), 23)),
    ("04_dirt_top",            lambda: paint_soil((106, 76, 50), (132, 96, 64), (154, 118, 80), 31)),
    ("05_subsoil_side",        lambda: paint_soil((76, 52, 34), (98, 68, 44), (118, 84, 56), 33, True)),
    ("06_desert_sand",         lambda: paint_meadow_top((188, 164, 114), (210, 186, 134), (228, 206, 156), 35, 22)),
    ("07_moss_stone_side",     lambda: paint_mossy_stone_side(41)),
    ("08_limestone",           lambda: paint_hytale_stone((96, 108, 120), (124, 138, 148), (156, 168, 178), 51)),
    ("09_dark_slate",          lambda: paint_hytale_stone((58, 66, 76), (78, 88, 100), (104, 116, 128), 53)),
    ("10_volcanic_basalt",     lambda: paint_hytale_stone((36, 36, 42), (52, 50, 58), (72, 68, 78), 55)),
    ("11_sandstone_strata",    lambda: paint_hytale_stone((164, 108, 62), (190, 134, 82), (216, 162, 108), 57, True)),
    ("12_snow_top",            lambda: paint_meadow_top((202, 218, 232), (222, 234, 244), (238, 246, 252), 91, 18)),
    ("13_glacier_ice",         lambda: paint_glow_crystal((92, 158, 204), (138, 198, 232), (202, 236, 248), 93)),
    ("14_ruin_marble",         lambda: paint_ruin_marble(61)),
    ("15_oak_bark",            lambda: paint_bark((44, 24, 14), (70, 42, 24), (96, 60, 38), 71)),
    ("16_birch_bark",          lambda: paint_bark((56, 52, 48), (184, 180, 172), (216, 212, 204), 73, True)),
    ("17_pine_bark",           lambda: paint_bark((62, 30, 18), (92, 48, 28), (118, 66, 40), 75)),
    ("18_lush_cave_moss",      lambda: paint_meadow_top((38, 118, 62), (56, 148, 80), (88, 182, 106), 115)),
    ("19_glow_crystal",        lambda: paint_glow_crystal((48, 174, 198), (94, 234, 244), (204, 255, 255), 121)),
    ("20_crystal_water",       lambda: paint_water_or_lava((32, 138, 182), (52, 176, 214), (156, 228, 244), 141)),
    ("21_molten_lava",         lambda: paint_water_or_lava((196, 42, 16), (242, 108, 24), (255, 224, 96), 143)),
    ("22_oak_leaves",          lambda: paint_cutout_leaves((26, 56, 14), (42, 86, 20), (66, 122, 30), (92, 150, 40), (118, 174, 54), 101)),
    ("23_autumn_leaves",       lambda: paint_cutout_leaves((112, 46, 12), (152, 72, 16), (190, 106, 24), (222, 146, 36), (242, 184, 68), 103)),
    ("24_pine_needles",        lambda: paint_cutout_leaves((18, 46, 34), (28, 68, 46), (44, 96, 62), (64, 124, 78), (88, 150, 96), 105, True)),
    ("25_birch_leaves",        lambda: paint_cutout_leaves((56, 90, 18), (84, 128, 26), (116, 160, 36), (148, 188, 50), (178, 210, 74), 107)),
    ("26_ash_cave_leaves",     lambda: paint_cutout_leaves((62, 56, 118), (92, 88, 168), (128, 138, 214), (168, 192, 244), (218, 236, 255), 109)),
    ("27_obsidian",            lambda: paint_obsidian(131)),
]


def main():
    os.makedirs(os.path.dirname(OUT_STRIP), exist_ok=True)
    os.makedirs(os.path.dirname(OUT_PREVIEW), exist_ok=True)

    n = len(LAYERS)
    strip = Image.new("RGBA", (S, S * n), (0, 0, 0, 0))
    cols = 7
    rows = (n + cols - 1) // cols
    prev = Image.new("RGB", (cols * (S + 4) + 4, rows * (S + 4) + 4), (28, 32, 40))

    for i, (name, fn) in enumerate(LAYERS):
        tile = fn()
        strip.paste(tile, (0, i * S))
        px = (i % cols) * (S + 4) + 4
        py = (i // cols) * (S + 4) + 4
        prev.paste(tile.convert("RGB"), (px, py))

    strip.save(OUT_STRIP, optimize=True)
    prev.save(OUT_PREVIEW)
    print(f"Built {n} illustrated Hytale 64x64 (2x2 block) layers -> {OUT_STRIP} ({os.path.getsize(OUT_STRIP)/1024:.1f} KB)")


if __name__ == "__main__":
    main()
