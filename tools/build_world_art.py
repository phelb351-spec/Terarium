#!/usr/bin/env python3
"""
Generate authentic painterly pixel-art 16:10 key-art banners for the 3 Create World
Mode Cards (EXPLORACAO, CRIATIVO, HARDCORE) and the 4 Zone World Card thumbnails!
Crisp Hytale-inspired fantasy voxel landscapes — zero generic placeholder rectangles.
"""
import math
import os
import random
from PIL import Image, ImageDraw

TEX_DIR = "/home/antigravity/phelb351-spec/Terarium/assets/textures"
os.makedirs(TEX_DIR, exist_ok=True)


def clamp(v, lo=0, hi=255):
    return max(lo, min(hi, int(v)))


def lerp_col(c1, c2, t):
    t = max(0.0, min(1.0, t))
    return (
        clamp(c1[0] + (c2[0] - c1[0]) * t),
        clamp(c1[1] + (c2[1] - c1[1]) * t),
        clamp(c1[2] + (c2[2] - c1[2]) * t),
    )


def draw_sky_gradient(img, top_c, mid_c, hor_c):
    w, h = img.size
    px = img.load()
    for y in range(h):
        t = y / float(h - 1)
        c = lerp_col(top_c, mid_c, t * 2.0) if t < 0.5 else lerp_col(mid_c, hor_c, (t - 0.5) * 2.0)
        for x in range(w):
            px[x, y] = c


def draw_voxel_tree(d, x, y, scale, trunk_c, leaf_dark, leaf_mid, leaf_hi):
    tw = max(3, int(4 * scale))
    th = max(10, int(18 * scale))
    d.rectangle([x - tw // 2, y - th, x + tw // 2, y], fill=trunk_c)
    # Billowy layered Hytale canopy silhouette
    blobs = [
        (-8, -th - 2, 9, leaf_dark),
        ( 8, -th - 1, 9, leaf_dark),
        ( 0, -th - 6, 11, leaf_mid),
        (-5, -th - 12, 8, leaf_mid),
        ( 5, -th - 11, 8, leaf_hi),
        ( 0, -th - 16, 8, leaf_hi),
    ]
    for bx, by, r, col in blobs:
        rr = int(r * scale)
        cx = x + int(bx * scale)
        cy = y + int(by * scale)
        d.rectangle([cx - rr, cy - rr, cx + rr, cy + rr], fill=col)
        d.rectangle([cx - rr + 2, cy - rr - 2, cx + rr - 2, cy + rr + 2], fill=col)


def draw_spruce(d, x, y, scale, trunk_c, dark_c, mid_c, hi_c):
    tw = max(2, int(3 * scale))
    th = max(16, int(30 * scale))
    d.rectangle([x - tw // 2, y - th, x + tw // 2, y], fill=trunk_c)
    for tier in range(5):
        ty = y - int((8 + tier * 5.5) * scale)
        w = int((12 - tier * 2.1) * scale)
        h = int(5 * scale)
        col = dark_c if tier < 2 else (mid_c if tier < 4 else hi_c)
        d.polygon([(x, ty - h), (x - w, ty + 2), (x + w, ty + 2)], fill=col)


def build_mode_exploration():
    """Sunlit Emerald Grove valley, ancient stone archway, winding river & lush trees."""
    W, H = 260, 148
    img = Image.new("RGB", (W, H))
    draw_sky_gradient(img, (44, 134, 214), (108, 186, 238), (192, 232, 248))
    d = ImageDraw.Draw(img)

    # Soft warm sunlit clouds
    for cx, cy, rw, rh in [(52, 28, 30, 8), (186, 22, 36, 9), (225, 42, 22, 6)]:
        d.rectangle([cx - rw, cy - rh, cx + rw, cy + rh], fill=(238, 248, 255))
        d.rectangle([cx - rw + 8, cy - rh - 5, cx + rw - 8, cy], fill=(250, 253, 255))

    # Distant blue-green alpine mountain silhouettes
    d.polygon([(0, 102), (38, 56), (78, 86), (132, 46), (188, 82), (234, 54), (260, 88), (260, 148), (0, 148)],
              fill=(96, 152, 178))
    d.polygon([(110, 62), (132, 46), (150, 60), (136, 65), (124, 58)], fill=(226, 242, 252))

    # Mid rolling emerald hills
    for x in range(0, W, 6):
        hy = int(92 + math.sin(x * 0.032) * 11 + math.cos(x * 0.07) * 5)
        d.rectangle([x, hy, x + 6, H], fill=(72, 148, 54))
        d.rectangle([x, hy, x + 6, hy + 4], fill=(104, 178, 66))

    # Ancient weathered stone ruin arch (focal point like Hytale Exploration card!)
    rx, ry = 130, 96
    d.rectangle([rx - 28, ry - 40, rx - 16, ry + 8], fill=(162, 170, 178))
    d.rectangle([rx + 16, ry - 40, rx + 28, ry + 8], fill=(142, 150, 160))
    d.rectangle([rx - 32, ry - 48, rx + 32, ry - 36], fill=(182, 190, 196))
    # Moss creeping over stone arch
    d.rectangle([rx - 28, ry - 48, rx - 6, ry - 42], fill=(74, 152, 54))
    d.rectangle([rx + 12, ry - 44, rx + 28, ry - 38], fill=(88, 168, 58))
    # Warm glowing emerald-cyan rune portal light inside arch
    d.ellipse([rx - 10, ry - 28, rx + 10, ry - 8], fill=(92, 224, 186))
    d.ellipse([rx - 5, ry - 23, rx + 5, ry - 13], fill=(198, 255, 236))

    # Foreground lush meadow + sparkling stream
    for x in range(0, W, 4):
        hy = int(112 + math.sin(x * 0.045 + 1.2) * 7)
        d.rectangle([x, hy, x + 4, H], fill=(64, 136, 44))
        d.rectangle([x, hy, x + 4, hy + 4], fill=(106, 184, 62))
    d.polygon([(95, 148), (118, 114), (144, 114), (170, 148)], fill=(48, 164, 214))
    d.polygon([(108, 148), (124, 118), (138, 118), (154, 148)], fill=(96, 206, 238))

    # Framing Hytale Oak & Autumn trees
    draw_voxel_tree(d, 38, 122, 1.35, (74, 48, 30), (44, 102, 32), (68, 142, 42), (104, 178, 54))
    draw_voxel_tree(d, 224, 124, 1.4, (72, 46, 28), (168, 86, 22), (212, 126, 28), (242, 176, 48))
    draw_voxel_tree(d, 82, 106, 0.85, (80, 54, 34), (48, 108, 34), (74, 148, 44), (110, 184, 56))
    draw_voxel_tree(d, 188, 108, 0.9, (124, 118, 112), (118, 158, 38), (148, 188, 46), (178, 212, 62))

    # Wildflower dots
    rng = random.Random(101)
    for _ in range(28):
        fx, fy = rng.randint(6, W - 6), rng.randint(118, H - 5)
        if not (102 <= fx <= 162):
            fc = rng.choice([(245, 244, 230), (226, 86, 74), (180, 128, 236)])
            d.rectangle([fx, fy, fx + 2, fy + 2], fill=fc)

    img.save(os.path.join(TEX_DIR, "mode_exploration.png"))


def build_mode_creative():
    """Bright azure sky, sunlit floating voxel islands, stone citadel & waterfalls (Hytale Creative card!)."""
    W, H = 260, 148
    img = Image.new("RGB", (W, H))
    draw_sky_gradient(img, (34, 118, 216), (86, 178, 242), (186, 236, 255))
    d = ImageDraw.Draw(img)

    # Billowing white horizon clouds
    for cx, cy, rw, rh in [(40, 118, 48, 14), (130, 128, 62, 16), (220, 116, 52, 15), (72, 34, 28, 7), (206, 28, 34, 8)]:
        d.rectangle([cx - rw, cy - rh, cx + rw, cy + rh], fill=(238, 248, 255))
        d.rectangle([cx - rw + 10, cy - rh - 6, cx + rw - 10, cy], fill=(252, 254, 255))

    # Left smaller floating island
    d.polygon([(22, 68), (74, 68), (64, 92), (48, 104), (32, 90)], fill=(122, 102, 86))
    d.rectangle([20, 62, 76, 70], fill=(92, 176, 62))
    draw_voxel_tree(d, 44, 64, 0.72, (74, 48, 30), (46, 108, 34), (74, 148, 44), (108, 186, 56))

    # Center HERO floating island with stone castle tower + cascading waterfall!
    d.polygon([(82, 82), (184, 82), (168, 116), (136, 134), (104, 114)], fill=(116, 98, 84))
    d.polygon([(94, 82), (136, 134), (104, 114)], fill=(92, 78, 68))
    d.rectangle([78, 74, 188, 84], fill=(96, 182, 64))
    d.rectangle([78, 74, 188, 78], fill=(128, 206, 78))

    # Voxel stone wizard/citadel tower on the island
    d.rectangle([118, 30, 148, 74], fill=(188, 196, 208))
    d.rectangle([136, 30, 148, 74], fill=(154, 164, 178))
    d.rectangle([114, 24, 152, 32], fill=(208, 214, 224))
    # Pointed royal cobalt roof
    d.polygon([(133, 6), (112, 26), (154, 26)], fill=(46, 96, 182))
    d.polygon([(133, 6), (133, 26), (154, 26)], fill=(34, 72, 144))
    # Glowing gold window
    d.rectangle([129, 44, 137, 54], fill=(252, 214, 96))

    # Waterfall pouring off the floating island!
    d.rectangle([156, 78, 166, 148], fill=(74, 194, 244))
    d.rectangle([159, 78, 163, 148], fill=(176, 238, 255))

    # Right floating island
    d.polygon([(198, 60), (246, 60), (236, 82), (222, 92), (208, 80)], fill=(120, 102, 86))
    d.rectangle([196, 54, 248, 62], fill=(94, 178, 62))
    draw_voxel_tree(d, 224, 56, 0.72, (74, 48, 30), (174, 92, 24), (218, 136, 32), (246, 182, 54))

    img.save(os.path.join(TEX_DIR, "mode_creative.png"))


def build_mode_hardcore():
    """Dramatic obsidian volcanic peaks, glowing magma river & ash sky."""
    W, H = 260, 148
    img = Image.new("RGB", (W, H))
    draw_sky_gradient(img, (26, 18, 30), (74, 30, 34), (168, 64, 34))
    d = ImageDraw.Draw(img)

    # Distant volcanic caldera & glowing smoke plume
    d.polygon([(0, 100), (54, 36), (92, 36), (138, 86), (192, 42), (222, 42), (260, 92), (260, 148), (0, 148)],
              fill=(46, 34, 42))
    # Glowing lava crater rim
    d.polygon([(62, 36), (84, 36), (78, 52), (68, 50)], fill=(252, 136, 34))
    d.polygon([(198, 42), (216, 42), (210, 56), (202, 54)], fill=(246, 108, 28))

    # Stepped basalt cliffs
    for x in range(0, W, 8):
        hy = int(96 + math.sin(x * 0.04) * 10)
        d.rectangle([x, hy, x + 8, H], fill=(38, 34, 42))
        d.rectangle([x, hy, x + 8, hy + 4], fill=(64, 56, 66))

    # Glowing magma river winding toward viewer
    d.polygon([(92, 148), (124, 96), (144, 96), (178, 148)], fill=(228, 72, 20))
    d.polygon([(106, 148), (129, 98), (140, 98), (162, 148)], fill=(255, 168, 44))
    d.polygon([(122, 148), (132, 102), (137, 102), (146, 148)], fill=(255, 232, 128))

    # Floating glowing embers
    rng = random.Random(666)
    for _ in range(34):
        ex, ey = rng.randint(8, W - 8), rng.randint(12, 110)
        ec = rng.choice([(255, 198, 76), (255, 118, 38), (242, 74, 32)])
        d.rectangle([ex, ey, ex + 2, ey + 2], fill=ec)

    img.save(os.path.join(TEX_DIR, "mode_hardcore.png"))


def build_zone_thumbs():
    """Thumbnails for Saved World cards matching each of the 4 WorldGen V2 zones."""
    # Zone 1 reuses Exploration valley crop; build Zone 2 (Desert) and Zone 3 (Tundra)!
    # Zone 2: Sunlit Sandstone Canyon
    W, H = 260, 148
    img2 = Image.new("RGB", (W, H))
    draw_sky_gradient(img2, (56, 142, 214), (136, 198, 236), (244, 218, 166))
    d2 = ImageDraw.Draw(img2)
    d2.polygon([(0, 96), (24, 52), (82, 52), (98, 92), (156, 92), (172, 46), (236, 46), (260, 94), (260, 148), (0, 148)],
               fill=(196, 122, 66))
    d2.rectangle([24, 62, 82, 70], fill=(168, 94, 52))
    d2.rectangle([172, 58, 236, 68], fill=(168, 94, 52))
    for x in range(0, W, 6):
        hy = int(102 + math.sin(x * 0.035) * 8)
        d2.rectangle([x, hy, x + 6, H], fill=(224, 178, 108))
        d2.rectangle([x, hy, x + 6, hy + 4], fill=(242, 204, 134))
    img2.save(os.path.join(TEX_DIR, "thumb_zone2.png"))

    # Zone 3: Frozen Peaks & Conifer Spruce Forest
    img3 = Image.new("RGB", (W, H))
    draw_sky_gradient(img3, (56, 114, 184), (124, 176, 224), (218, 238, 250))
    d3 = ImageDraw.Draw(img3)
    d3.polygon([(0, 102), (48, 34), (102, 82), (154, 26), (212, 78), (260, 48), (260, 148), (0, 148)],
               fill=(136, 168, 198))
    d3.polygon([(34, 54), (48, 34), (66, 56)], fill=(242, 248, 255))
    d3.polygon([(134, 52), (154, 26), (176, 56)], fill=(244, 250, 255))
    for x in range(0, W, 6):
        hy = int(102 + math.sin(x * 0.04) * 8)
        d3.rectangle([x, hy, x + 6, H], fill=(214, 232, 246))
        d3.rectangle([x, hy, x + 6, hy + 4], fill=(240, 248, 255))
    for sx, sy, sc in [(34, 128, 1.3), (78, 118, 1.0), (192, 122, 1.25), (232, 130, 1.15)]:
        draw_spruce(d3, sx, sy, sc, (64, 44, 34), (28, 76, 62), (42, 102, 82), (222, 242, 252))
    img3.save(os.path.join(TEX_DIR, "thumb_zone3.png"))
    print("Saved mode_exploration, mode_creative, mode_hardcore, thumb_zone2, thumb_zone3!")


if __name__ == "__main__":
    build_mode_exploration()
    build_mode_creative()
    build_mode_hardcore()
    build_zone_thumbs()
