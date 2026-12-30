#!/usr/bin/env python3
"""
Generate authentic Hytale-style botanical leaf frond texture (assets/textures/hytale_leaf_frond.png)
and carved fantasy stone+gold TERARIUM title logo (assets/textures/terarium_logo.png).
Zero AI slop — crisp hand-crafted painterly pixel art matching user references in4ubb, stj0lt, q78f81!
"""
import math
import os
import random
from PIL import Image, ImageDraw, ImageFilter

ROOT = "/home/antigravity/phelb351-spec/Terarium"
TEX_DIR = os.path.join(ROOT, "assets", "textures")
os.makedirs(TEX_DIR, exist_ok=True)


def clamp(v, lo=0, hi=255):
    return max(lo, min(hi, int(v)))


def build_hytale_leaf_frond():
    """
    64x64 crisp serrated botanical leaf spray (alpha cutout):
    Matches the feathery, jagged, organic leaf frond clusters on real Hytale
    Oak, Beech, Birch, Autumn, and Spruce trees in in4ubb.jpg & q78f81.jpg!
    """
    S = 64
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    px = img.load()
    rng = random.Random(7731)

    # Fanning pointed leaves radiating organically from center-bottom stem
    leaves = [
        # (cx, cy, length, width, angle_deg, shade)
        (32, 34, 15, 11, -90, 0.84),
        (24, 30, 17, 9, -135, 0.90),
        (40, 30, 17, 9,  -45, 0.92),
        (32, 22, 18, 9,  -90, 1.04),
        (18, 37, 16, 8, -165, 0.82),
        (46, 37, 16, 8,  -15, 0.84),
        (22, 21, 15, 7, -122, 1.00),
        (42, 21, 15, 7,  -58, 1.02),
        (16, 44, 14, 7,  160, 0.72),
        (48, 44, 14, 7,   20, 0.74),
        (26, 46, 14, 8,  125, 0.68),
        (38, 46, 14, 8,   55, 0.70),
        (32, 49, 13, 8,   90, 0.64),
        (12, 29, 12, 6, -155, 0.88),
        (52, 29, 12, 6,  -25, 0.90),
    ]

    for cx, cy, length, width, ang_deg, bias in leaves:
        rad = math.radians(ang_deg)
        ca, sa = math.cos(rad), math.sin(rad)
        for y in range(S):
            for x in range(S):
                dx = x - cx
                dy = y - cy
                # Local coords along leaf axis u in [-1, 1]
                lx = dx * ca + dy * sa
                ly = -dx * sa + dy * ca
                u = lx / float(length)
                if -0.85 <= u <= 1.0:
                    # Pointed botanical leaf profile + subtle serrated margin notches
                    profile = math.sin(max(0.0, (u + 0.85) / 1.85) * math.pi) ** 0.75
                    serration = 1.0 + 0.14 * math.sin(u * 14.0)
                    half_w = width * profile * serration
                    if abs(ly) <= half_w:
                        # Subtle darker central midrib & crisp edge shading (no shiny white blobs!)
                        midrib = -14 if abs(ly) < 0.9 and u < 0.7 else 0
                        tip_hi = max(0.0, u) * 26.0
                        base_ao = (1.0 - abs(ly) / max(1.0, half_w)) * 18.0
                        v = clamp(192 * bias + tip_hi + base_ao + midrib + rng.randint(-7, 7), 108, 250)
                        px[x, y] = (clamp(v * 0.97), clamp(v), clamp(v * 0.93), 255)

    out = img.copy()
    opx = out.load()
    for y in range(1, S - 1):
        for x in range(1, S - 1):
            r, g, b, a = px[x, y]
            if a > 0 and (px[x, y + 1][3] == 0 or px[x - 1, y][3] == 0):
                opx[x, y] = (clamp(r * 0.80), clamp(g * 0.82), clamp(b * 0.78), 255)

    out_path = os.path.join(TEX_DIR, "hytale_leaf_frond.png")
    out.save(out_path)
    print("Saved:", out_path)


def build_terarium_logo():
    """
    520x132 carved fantasy metallic-gold & stone-slate TERARIUM emblem logo
    for the cinematic Main Menu (replaces generic plain text!).
    """
    W, H = 520, 132
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Subtle ornate horizontal gold-and-emerald banner bar behind letters
    # Tapered diamond ends
    bar_y1, bar_y2 = 96, 102
    d.polygon([(38, 99), (56, bar_y1), (W - 56, bar_y1), (W - 38, 99), (W - 56, bar_y2), (56, bar_y2)],
              fill=(18, 28, 44, 210), outline=(218, 174, 78, 240))
    # Central emerald diamond jewel on the divider
    cx = W // 2
    d.polygon([(cx, 88), (cx + 12, 99), (cx, 110), (cx - 12, 99)],
              fill=(54, 214, 152, 255), outline=(245, 214, 128, 255))
    d.polygon([(cx, 91), (cx + 6, 99), (cx, 104), (cx - 6, 99)],
              fill=(140, 248, 204, 255))

    # Crisp hand-drawn blocky-beveled fantasy letters: T E R A R I U M
    # 5x7 pixel-art glyph matrices scaled cleanly with 3D stone bevel & gold highlight!
    GLYPHS = {
        "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
        "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
        "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
        "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
        "I": ["111",   "010",   "010",   "010",   "010",   "010",   "111"],
        "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
        "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    }
    word = "TERARIUM"
    cell = 9
    gap = 12
    total_w = sum(len(GLYPHS[ch][0]) * cell for ch in word) + gap * (len(word) - 1)
    start_x = (W - total_w) // 2
    start_y = 18

    # First pass: soft dark drop shadow
    cur_x = start_x
    for ch in word:
        g = GLYPHS[ch]
        for r_idx, row in enumerate(g):
            for c_idx, bit in enumerate(row):
                if bit == "1":
                    x0 = cur_x + c_idx * cell
                    y0 = start_y + r_idx * cell
                    d.rectangle([x0 - 2, y0 + 2, x0 + cell + 2, y0 + cell + 5], fill=(8, 12, 22, 215))
        cur_x += len(g[0]) * cell + gap

    # Second pass: carved gold-to-ivory vertical gradient with top bevel & dark bronze underside
    cur_x = start_x
    for ch in word:
        g = GLYPHS[ch]
        for r_idx, row in enumerate(g):
            t = r_idx / 6.0
            # Warm sunlit antique gold gradient (bright champagne top -> rich amber bronze bottom)
            cr = clamp(252 - t * 62)
            cg = clamp(232 - t * 92)
            cb = clamp(162 - t * 108)
            for c_idx, bit in enumerate(row):
                if bit == "1":
                    x0 = cur_x + c_idx * cell
                    y0 = start_y + r_idx * cell
                    # Outer dark bronze rim
                    d.rectangle([x0 - 1, y0 - 1, x0 + cell, y0 + cell], fill=(64, 42, 16, 255))
                    # Main gold body
                    d.rectangle([x0, y0, x0 + cell - 1, y0 + cell - 1], fill=(cr, cg, cb, 255))
                    # Top-left bright specular bevel
                    if r_idx == 0 or g[r_idx - 1][c_idx] == "0":
                        d.rectangle([x0, y0, x0 + cell - 1, y0 + 1], fill=(255, 248, 216, 255))
                    # Bottom deep gold bevel
                    if r_idx == 6 or g[r_idx + 1][c_idx] == "0":
                        d.rectangle([x0, y0 + cell - 2, x0 + cell - 1, y0 + cell - 1], fill=(142, 94, 30, 255))
        cur_x += len(g[0]) * cell + gap

    out_path = os.path.join(TEX_DIR, "terarium_logo.png")
    img.save(out_path)
    print("Saved:", out_path)


if __name__ == "__main__":
    build_hytale_leaf_frond()
    build_terarium_logo()
