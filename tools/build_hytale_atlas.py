#!/usr/bin/env python3
"""
TERARIUM — AUTHENTIC HYTALE 32x32 ILLUSTRATED TEXTURE PACK GENERATOR
Produces assets/textures/hytale_atlas.png (256x256 = 8x8 tiles of 32x32 px).

Calibrated directly against official Hytale Zone 1 / Autumn / Highlands art direction:
  - Calm, rich, velvety painterly greens (ZERO oversaturated neon lime glare!)
  - Deep furrowed hand-painted Oak, Silver Birch & Redwood Spruce bark plates
  - Crisp individual SERRATED OVAL LEAF CLUSTERS (Oak, Autumn Amber, Spruce Needles,
    Birch Olive-Gold & glowing Magical Azure-Lavender Ash Leaves!)
  - Full-height cascading Hytale hanging grass block sides
  - Hand-painted tall meadow grass, red-berry bushes, white daisies & lavender spikes
"""

import os
import math
import random
from PIL import Image, ImageDraw

OUT_PATH = "/home/antigravity/phelb351-spec/Terarium/assets/textures/hytale_atlas.png"
TILE = 32
GRID = 8


def clamp(v, lo, hi):
    return lo if v < lo else (hi if v > hi else v)


def lerp(a, b, t):
    return a + (b - a) * t


def lerp_col(c0, c1, t):
    t = clamp(t, 0.0, 1.0)
    return (
        int(round(c0[0] + (c1[0] - c0[0]) * t)),
        int(round(c0[1] + (c1[1] - c0[1]) * t)),
        int(round(c0[2] + (c1[2] - c0[2]) * t)),
    )


def tile_noise(x, y, seed, period=32):
    def h(ix, iy):
        ix %= period
        iy %= period
        n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0x7FFFFFFF
        n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
        return (n & 0xFFFF) / 65535.0
    x0 = int(math.floor(x))
    y0 = int(math.floor(y))
    fx = x - x0
    fy = y - y0
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    return lerp(lerp(h(x0, y0), h(x0 + 1, y0), ux), lerp(h(x0, y0 + 1), h(x0 + 1, y0 + 1), ux), uy)


def fbm_tile(x, y, seed, scale=4.0):
    v = 0.0
    amp = 0.55
    freq = 1.0
    for o in range(3):
        p = max(2, int(round(TILE / (scale / freq))))
        v += amp * tile_noise(x / scale * freq, y / scale * freq, seed + o * 97, period=p)
        freq *= 2.0
        amp *= 0.48
    return clamp(v, 0.0, 1.0)


def paint_grass_top(c_dark, c_mid, c_light, seed=11):
    """Calm velvety Hytale meadow grass top (low contrast, painterly brushwork)."""
    img = Image.new("RGBA", (TILE, TILE), c_mid + (255,))
    px = img.load()
    for y in range(TILE):
        for x in range(TILE):
            n = fbm_tile(x, y, seed, scale=8.0)
            st = tile_noise((x + y * 0.35) / 3.0, y / 6.0, seed + 50, period=16)
            t = clamp(n * 0.68 + st * 0.32, 0.0, 1.0)
            col = lerp_col(c_dark, c_mid, t * 1.5) if t < 0.55 else lerp_col(c_mid, c_light, (t - 0.55) / 0.45)
            px[x, y] = col + (255,)
    rng = random.Random(seed + 700)
    for _ in range(16):
        bx, by = rng.randrange(TILE), rng.randrange(TILE)
        col = c_light if rng.random() > 0.48 else c_dark
        for dy in range(2):
            px[(bx + dy) % TILE, (by - dy) % TILE] = lerp_col(px[(bx + dy) % TILE, (by - dy) % TILE][:3], col, 0.48) + (255,)
    return img


def paint_full_hanging_grass_side(c_deep, c_dark, c_mid, c_light, seed=21):
    """Signature Hytale full-height lush hanging grass side (natural rich olive-emerald)."""
    img = Image.new("RGBA", (TILE, TILE), c_dark + (255,))
    px = img.load()
    for y in range(TILE):
        ny = y / float(TILE - 1)
        for x in range(TILE):
            wave1 = math.sin(x * 0.78 + seed) * 2.2 + math.cos(x * 1.65) * 1.2
            wave2 = math.sin(x * 0.92 + 2.4 + seed) * 2.5 + math.sin(x * 2.1) * 1.1
            tier = ((y + wave1) % 11.0) / 11.0
            blade = math.sin(x * 1.55 + math.floor((y + wave1) / 11.0) * 1.9) * 0.5 + 0.5
            n = fbm_tile(x, y, seed, scale=6.0)
            shade = clamp((1.0 - ny * 0.48) * 0.55 + tier * 0.24 + blade * 0.21 + (n - 0.5) * 0.14, 0.0, 1.0)
            if y < 4 + int(wave2 * 0.4):
                col = lerp_col(c_mid, c_light, clamp(shade + 0.12, 0.0, 1.0))
            elif tier < 0.24:
                col = lerp_col(c_deep, c_dark, shade)
            else:
                col = lerp_col(c_dark, c_mid, shade)
            px[x, y] = col + (255,)
    return img


def paint_soil(c_dark, c_mid, c_light, seed=31, stratified=False):
    img = Image.new("RGBA", (TILE, TILE), c_mid + (255,))
    px = img.load()
    for y in range(TILE):
        for x in range(TILE):
            if stratified:
                n = fbm_tile(x, y * 1.8, seed, scale=7.0)
                band = 0.5 + 0.5 * math.sin(y * 0.58 + n * 2.4)
                t = clamp(n * 0.65 + band * 0.35, 0.0, 1.0)
            else:
                t = fbm_tile(x, y, seed, scale=6.0)
            col = lerp_col(c_dark, c_mid, t * 1.6) if t < 0.5 else lerp_col(c_mid, c_light, (t - 0.5) * 1.8)
            px[x, y] = col + (255,)
    rng = random.Random(seed + 100)
    for _ in range(14):
        bx, by = rng.randrange(TILE), rng.randrange(TILE)
        col = c_light if rng.random() > 0.5 else c_dark
        px[bx, by] = lerp_col(px[bx, by][:3], col, 0.55) + (255,)
    return img


def paint_hytale_stone(c_dark, c_mid, c_light, seed=51):
    img = Image.new("RGBA", (TILE, TILE), c_mid + (255,))
    px = img.load()
    for y in range(TILE):
        for x in range(TILE):
            n = fbm_tile(x, y, seed, scale=8.0)
            px[x, y] = lerp_col(c_dark, c_light, clamp(n * 0.85 + 0.08, 0.0, 1.0)) + (255,)
    courses = [(0, 11, [0, 17]), (11, 22, [8, 25]), (22, 32, [3, 19])]
    for row_i, (y0, y1, splits) in enumerate(courses):
        for y in range(y0, y1):
            for x in range(TILE):
                bi = sum(1 for sx in splits if x >= sx)
                tint = ((row_i * 7 + bi * 13 + seed) % 5 - 2) * 0.042
                r, g, b, _ = px[x, y]
                r = clamp(int(r * (1.0 + tint)), 0, 255)
                g = clamp(int(g * (1.0 + tint)), 0, 255)
                b = clamp(int(b * (1.0 + tint)), 0, 255)
                if y == y0:
                    r, g, b = lerp_col((r, g, b), c_light, 0.38)
                elif y == y1 - 1:
                    r, g, b = lerp_col((r, g, b), c_dark, 0.52)
                for sx in splits:
                    if x == sx:
                        r, g, b = lerp_col((r, g, b), c_dark, 0.44)
                    elif x == (sx + 1) % TILE:
                        r, g, b = lerp_col((r, g, b), c_light, 0.25)
                px[x, y] = (r, g, b, 255)
    return img


def paint_mossy_stone_side(seed=41):
    stone = paint_hytale_stone((96, 106, 116), (120, 132, 142), (148, 160, 168), seed=seed + 5)
    grass = paint_full_hanging_grass_side((32, 66, 16), (48, 94, 22), (68, 124, 30), (92, 150, 40), seed=seed)
    spx = stone.load()
    gpx = grass.load()
    for x in range(TILE):
        hang = int(11 + 4.0 * math.sin(x * 0.72) + 2.5 * math.cos(x * 1.85))
        for y in range(TILE):
            if y < hang:
                spx[x, y] = gpx[x, y]
            elif y == hang:
                r, g, b, _ = spx[x, y]
                spx[x, y] = (int(r * 0.65), int(g * 0.70), int(b * 0.72), 255)
    return stone


def paint_ruin_marble(seed=61):
    img = paint_hytale_stone((164, 174, 180), (198, 206, 212), (226, 232, 236), seed=seed)
    px = img.load()
    for y in range(TILE):
        for x in range(TILE):
            flute = math.sin(x * math.pi * 2.0 / 8.0) * 0.075
            r, g, b, _ = px[x, y]
            px[x, y] = (
                clamp(int(r * (1.0 + flute)), 0, 255),
                clamp(int(g * (1.0 + flute)), 0, 255),
                clamp(int(b * (1.0 + flute)), 0, 255),
                255,
            )
    return img


def paint_hytale_bark(c_crevice, c_dark, c_mid, c_light, seed=71, style="oak"):
    """
    AUTHENTIC HYTALE 32x32 HAND-PAINTED TREE BARK (refs 8eolob, fum02a, 6pj6s1):
    - Oak: sculpted vertical interlocking wooden bark plates with carved deep umber crevices & subtle knots!
    - Birch/Grove: smooth pale ash-cream bark with crisp dark horizontal lenticels & weathered shadow bands!
    - Pine: chunky reddish-brown layered bark scales!
    """
    img = Image.new("RGBA", (TILE, TILE), c_mid + (255,))
    px = img.load()

    if style == "birch":
        for y in range(TILE):
            for x in range(TILE):
                n = fbm_tile(x, y, seed, scale=7.0)
                vert = math.sin(x * 0.55 + n * 1.4) * 0.12
                t = clamp(n * 0.72 + 0.16 + vert, 0.0, 1.0)
                col = lerp_col(c_dark, c_mid, t * 1.4) if t < 0.6 else lerp_col(c_mid, c_light, (t - 0.6) / 0.4)
                px[x, y] = col + (255,)
        # Crisp hand-painted dark horizontal birch lenticels & knots
        rng = random.Random(seed + 404)
        for _ in range(18):
            lx = rng.randrange(TILE)
            ly = rng.randrange(TILE)
            w = rng.randint(3, 8)
            thick = 2 if rng.random() > 0.72 else 1
            for dy in range(thick):
                for dx in range(w):
                    col = c_crevice if (dy == 0 and 0 < dx < w - 1) else c_dark
                    px[(lx + dx) % TILE, (ly + dy) % TILE] = col + (255,)
        return img

    # Oak / Pine sculpted vertical bark plates with bevel highlights and deep crevices!
    plates = [0, 6, 13, 19, 26] if style == "oak" else [0, 8, 16, 24]
    for y in range(TILE):
        for x in range(TILE):
            warp = (fbm_tile(x, y * 0.6, seed, scale=8.0) - 0.5) * 3.4
            wx = (x + warp) % TILE
            # Distance to nearest vertical crevice
            min_d = 99.0
            plate_idx = 0
            for idx, p0 in enumerate(plates):
                d = abs(((wx - p0 + TILE * 0.5) % TILE) - TILE * 0.5)
                if d < min_d:
                    min_d = d
                if wx >= p0:
                    plate_idx = idx
            # Subtle horizontal plate breaks (staggered per vertical strip!)
            h_period = 14 if style == "oak" else 10
            hy = (y + plate_idx * 5 + int(warp * 0.6)) % h_period
            n = fbm_tile(x * 1.3, y * 0.55, seed + 17, scale=6.0)
            plate_var = ((plate_idx * 11 + (y // h_period) * 7 + seed) % 5 - 2) * 0.045

            if min_d < 0.85 or hy == 0:
                col = lerp_col(c_crevice, c_dark, n * 0.5)
            elif min_d < 1.65:
                # Shadowed edge of bark ridge
                col = lerp_col(c_dark, c_mid, 0.35 + n * 0.35)
            else:
                # Raised painterly bark plate with soft sunlit highlight along left edge
                hi_boost = 0.28 if (min_d < 2.6 and ((wx - plates[plate_idx]) % TILE) < 3.5) else 0.0
                t = clamp(0.32 + n * 0.48 + hi_boost + plate_var, 0.0, 1.0)
                col = lerp_col(c_dark, c_mid, t * 1.6) if t < 0.55 else lerp_col(c_mid, c_light, (t - 0.55) / 0.45)
            px[x, y] = col + (255,)
    return img


def paint_hero_stone_cube(seed=81):
    """Beveled Hytale fantasy stone cube for RockHero — sculpted borders + subtle moss corners!"""
    img = paint_hytale_stone((112, 122, 132), (148, 158, 168), (188, 198, 206), seed=seed)
    px = img.load()
    for y in range(TILE):
        for x in range(TILE):
            d = min(x, y, TILE - 1 - x, TILE - 1 - y)
            r, g, b, _ = px[x, y]
            if d == 0:
                r, g, b = lerp_col((r, g, b), (68, 78, 90), 0.65)
            elif d == 1:
                r, g, b = lerp_col((r, g, b), (210, 218, 224), 0.42) if (x < 28 and y < 28) else lerp_col((r, g, b), (86, 96, 108), 0.42)
            elif d == 2:
                r, g, b = lerp_col((r, g, b), (202, 212, 220), 0.22)
            if (x + y < 8) or (x + (TILE - 1 - y) < 6):
                r, g, b = lerp_col((r, g, b), (76, 132, 38), 0.58)
            px[x, y] = (r, g, b, 255)
    return img


def _draw_pointed_leaf(px, cx, cy, length, width, angle, c_edge, c_fill, c_vein):
    """Paints a single crisp pointed oval Hytale leaf with shaded edge + bright leaf tip/vein!"""
    ca = math.cos(angle)
    sa = math.sin(angle)
    r_bound = int(math.ceil(max(length, width))) + 1
    for dy in range(-r_bound, r_bound + 1):
        for dx in range(-r_bound, r_bound + 1):
            x = int(round(cx + dx))
            y = int(round(cy + dy))
            if x < 0 or x >= TILE or y < 0 or y >= TILE:
                continue
            # Rotate into leaf-local space (u along leaf length [-1..1], v across width [-1..1])
            u = (dx * ca + dy * sa) / max(length, 0.5)
            v = (-dx * sa + dy * ca) / max(width, 0.5)
            # Pointed almond/serrated leaf equation: |v| <= (1 - u^2) * (1 - 0.18*|u|)
            max_v = (1.0 - u * u) * 0.95
            if abs(u) <= 1.0 and abs(v) <= max_v:
                edge_dist = max_v - abs(v)
                if edge_dist < 0.24 or u < -0.75:
                    col = c_edge
                elif abs(v) < 0.16 and u > -0.35 and u < 0.55:
                    col = c_vein
                else:
                    col = c_fill
                px[x, y] = col + (255,)


def paint_hytale_leaf_cluster(c_deep, c_dark, c_mid, c_light, c_hi, seed=101, style="oak"):
    """
    AUTHENTIC HYTALE 32x32 HAND-PAINTED LEAF CLUSTER (refs 6pj6s1, fum02a, im31c1):
    Built from 28–36 individual pointed oval/serrated leaves layered back-to-front with
    rich internal depth & crisp silhouette teeth — NEVER blobby circles or flat cubes!
    """
    img = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    px = img.load()
    rng = random.Random(seed)

    if style == "pine":
        # Cascading alpine spruce needle bough fans (dark inner core -> layered needle fronds!)
        rows = [
            (23, 13, c_deep, c_dark),
            (19, 13, c_dark, c_mid),
            (14, 11, c_dark, c_mid),
            (10, 9,  c_mid,  c_light),
            (6,  6,  c_mid,  c_hi),
        ]
        for ry, rx, ce, cf in rows:
            for k in range(-rx, rx + 1, 3):
                ang = math.pi * 0.5 + (k / max(float(rx), 1.0)) * 0.65
                _draw_pointed_leaf(px, 16 + k, ry + abs(k) * 0.22, 4.8, 2.2, ang, ce, cf, c_hi)
        return img

    # Back-to-front rosette of crisp pointed leaves radiating organically from twigs
    leaves = []
    count = 48 if style != "birch" else 42
    for i in range(count):
        ang = (i / float(count)) * math.tau + rng.uniform(-0.22, 0.22)
        dist = rng.uniform(1.5, 11.6) if i > 8 else rng.uniform(0.0, 5.2)
        cx = 16.0 + math.cos(ang) * dist
        cy = 16.0 + math.sin(ang) * dist * 0.92
        leaf_ang = ang + rng.uniform(-0.45, 0.45)
        l_len = rng.uniform(3.9, 5.8) if style != "birch" else rng.uniform(3.4, 5.0)
        l_wid = l_len * rng.uniform(0.50, 0.68)
        # Depth order: bottom/outer shadow leaves drawn first, top/sunlit leaves on top!
        height_score = clamp(1.0 - (cy / 30.0) + rng.uniform(-0.18, 0.18), 0.0, 1.0)
        leaves.append((height_score, cx, cy, l_len, l_wid, leaf_ang))

    leaves.sort(key=lambda item: item[0])
    for h_sc, cx, cy, l_len, l_wid, leaf_ang in leaves:
        if h_sc < 0.28:
            ce, cf, cv = c_deep, c_dark, c_mid
        elif h_sc < 0.58:
            ce, cf, cv = c_dark, c_mid, c_light
        elif h_sc < 0.82:
            ce, cf, cv = c_mid, c_light, c_hi
        else:
            ce, cf, cv = c_mid, c_hi, lerp_col(c_hi, (255, 252, 232), 0.25)
        _draw_pointed_leaf(px, cx, cy, l_len, l_wid, leaf_ang, ce, cf, cv)

    return img


def paint_tall_grass_card(seed=141):
    """Calm natural Hytale meadow grass blades (blends seamlessly into emerald meadow top!)."""
    img = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    px = img.load()
    c_sh   = (46, 90, 22)
    c_base = (64, 118, 28)
    c_mid  = (86, 146, 38)
    c_tip  = (114, 174, 50)
    blades = [
        (5,  17, -3.5, 2.0),
        (9,  23, -2.5, 2.2),
        (13, 26, -1.0, 2.4),
        (16, 28,  0.5, 2.5),
        (20, 25,  2.0, 2.3),
        (24, 21,  3.2, 2.1),
        (27, 15,  4.0, 1.9),
    ]
    for bi, (bx, h_bl, lean, width) in enumerate(blades):
        for step in range(h_bl):
            t = step / float(max(h_bl - 1, 1))
            y = TILE - 1 - step
            cx = bx + lean * (t * t)
            w = max(0.6, width * (1.0 - t * 0.75))
            col = lerp_col(c_sh if bi % 2 == 0 else c_base, c_mid, min(t * 1.4, 1.0)) if t < 0.65 else lerp_col(c_mid, c_tip, (t - 0.65) / 0.35)
            for dx in range(int(math.floor(cx - w)), int(math.ceil(cx + w)) + 1):
                if 0 <= dx < TILE and 0 <= y < TILE:
                    px[dx, y] = col + (255,)
    return img


def paint_berry_bush_card(seed=151):
    """Hytale leafy rounded berry bush card with crimson berries (refs 1 & 4!)."""
    img = paint_hytale_leaf_cluster((26, 56, 14), (42, 84, 20), (62, 118, 28), (88, 148, 38), (114, 174, 52), seed=seed)
    d = ImageDraw.Draw(img)
    rng = random.Random(seed + 99)
    for _ in range(11):
        bx = rng.randint(6, 25)
        by = rng.randint(6, 24)
        if img.getpixel((bx, by))[3] > 128:
            d.ellipse((bx - 1, by - 1, bx + 2, by + 2), fill=(198, 44, 34, 255))
            img.putpixel((bx, by), (244, 118, 76, 255))
    return img


def paint_flower_card(kind="daisy", seed=161):
    img = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    stems = [(7, 17, -2), (13, 22, -1), (19, 24, 1), (25, 18, 2)]
    for sx, sh, lean in stems:
        for s in range(sh):
            t = s / float(sh)
            x = int(round(sx + lean * t))
            y = TILE - 1 - s
            if 0 <= x < TILE and 0 <= y < TILE:
                col = (52, 102, 24, 255) if t < 0.5 else (72, 130, 32, 255)
                img.putpixel((x, y), col)
                if x + 1 < TILE and s < sh // 2:
                    img.putpixel((x + 1, y), (44, 88, 20, 255))
        fx = clamp(int(round(sx + lean)), 3, TILE - 4)
        fy = clamp(TILE - 1 - sh, 3, TILE - 4)
        if kind == "daisy":
            for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2), (-2, -2), (2, -2), (-2, 2), (2, 2)):
                d.ellipse((fx + dx - 1, fy + dy - 1, fx + dx + 1, fy + dy + 1), fill=(242, 245, 238, 255))
            d.ellipse((fx - 1, fy - 1, fx + 1, fy + 1), fill=(238, 192, 38, 255))
        else:
            is_lav = (sx % 2 == 1)
            c_main = (142, 86, 208, 255) if is_lav else (222, 94, 56, 255)
            c_hi   = (194, 144, 244, 255) if is_lav else (246, 166, 86, 255)
            for k in range(0, 7, 2):
                yy = clamp(fy + k - 2, 1, TILE - 2)
                d.ellipse((fx - 2, yy - 1, fx + 2, yy + 1), fill=c_main)
                img.putpixel((fx, yy), c_hi)
    return img


def build_atlas():
    atlas = Image.new("RGBA", (TILE * GRID, TILE * GRID), (0, 0, 0, 0))

    def put(col_i, row_i, tile_img):
        atlas.paste(tile_img, (col_i * TILE, row_i * TILE))

    # ROW 0: CALM NATURAL HYTALE GRASS TOPS, HANGING SIDES, SOIL & SAND
    put(0, 0, paint_grass_top((70, 124, 30), (88, 146, 38), (108, 168, 48), seed=11))
    put(1, 0, paint_full_hanging_grass_side((32, 66, 16), (48, 94, 22), (68, 124, 30), (92, 150, 40), seed=21))
    put(2, 0, paint_grass_top((144, 84, 34), (170, 104, 42), (194, 126, 54), seed=13))
    put(3, 0, paint_full_hanging_grass_side((94, 48, 18), (120, 66, 26), (148, 88, 34), (176, 112, 46), seed=23))
    put(4, 0, paint_soil((106, 76, 50), (132, 96, 64), (154, 118, 80), seed=31))
    put(5, 0, paint_soil((76, 52, 34), (98, 68, 44), (118, 84, 56), seed=33, stratified=True))
    put(6, 0, paint_soil((174, 152, 112), (200, 180, 136), (220, 202, 158), seed=35))
    put(7, 0, paint_mossy_stone_side(seed=41))

    # ROW 1: STONE, RUINS, SCULPTED HYTALE BARKS (OAK, BIRCH, PINE), HERO CUBE & SNOW
    put(0, 1, paint_hytale_stone((96, 108, 120), (124, 138, 148), (156, 168, 178), seed=51))
    put(1, 1, paint_hytale_stone((58, 66, 76), (78, 88, 100), (104, 116, 128), seed=53))
    put(2, 1, paint_ruin_marble(seed=61))
    put(3, 1, paint_hytale_bark((36, 20, 12), (58, 34, 20), (80, 48, 30), (104, 66, 42), seed=71, style="oak"))
    put(4, 1, paint_hytale_bark((52, 46, 42), (146, 138, 128), (186, 180, 170), (216, 212, 204), seed=73, style="birch"))
    put(5, 1, paint_hytale_bark((44, 20, 12), (72, 36, 22), (98, 52, 32), (124, 70, 44), seed=75, style="pine"))
    put(6, 1, paint_hero_stone_cube(seed=81))
    put(7, 1, paint_grass_top((206, 220, 234), (226, 236, 246), (242, 248, 252), seed=91))

    # ROW 2: AUTHENTIC SERRATED HYTALE LEAF CLUSTERS, FLORA & MAGICAL ASH LEAVES!
    put(0, 2, paint_hytale_leaf_cluster((26, 56, 14), (42, 86, 20), (66, 122, 30), (92, 150, 40), (118, 174, 54), seed=101, style="oak"))
    put(1, 2, paint_hytale_leaf_cluster((112, 46, 12), (152, 72, 16), (190, 106, 24), (222, 146, 36), (242, 184, 68), seed=103, style="oak"))
    put(2, 2, paint_hytale_leaf_cluster((18, 46, 34), (28, 68, 46), (44, 96, 62), (64, 124, 78), (88, 150, 96), seed=105, style="pine"))
    put(3, 2, paint_hytale_leaf_cluster((56, 90, 18), (84, 128, 26), (116, 160, 36), (148, 188, 50), (178, 210, 74), seed=107, style="birch"))
    put(4, 2, paint_tall_grass_card(seed=141))
    put(5, 2, paint_berry_bush_card(seed=151))
    put(6, 2, paint_flower_card("daisy", seed=161))
    put(7, 2, paint_flower_card("lavender", seed=163))

    # ROW 3 (tile 0,3): Glowing Magical Azure-Lavender Ash Cave-Indicator Leaf Cluster!
    put(0, 3, paint_hytale_leaf_cluster((72, 74, 148), (102, 108, 192), (138, 146, 228), (176, 184, 246), (212, 224, 255), seed=119, style="birch"))

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    atlas.save(OUT_PATH, optimize=True)
    print("Saved Hytale Atlas:", OUT_PATH, atlas.size)


if __name__ == "__main__":
    build_atlas()
