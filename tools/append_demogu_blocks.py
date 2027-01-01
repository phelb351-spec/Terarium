#!/usr/bin/env python3
"""
Idempotently append 7 painterly 64x64 layers onto worldgen_v2/data/textures/hytale_layers_64.png:
  40: ORE_DEMOGU       (cracked abyssal rock split by neon-magenta radioactive veins & crystals!)
  41: DEMOGU_BRICK     (carved dark obsidian-slate citadel bricks with subtle violet seams!)
  42: DEMOGU_WALL      (fractured abyssal basalt-slate with glowing violet cracks!)
  43: MAGMA_STONE      (scorched volcanic basalt cracked with molten orange-gold lava!)
  44: CITADEL_PILLAR   (fluted dark-obsidian runic pillar with vertical glowing magenta glyph!)
  45: COBBLESTONE_BRICK (warm hand-painted Hytale stone brick block for player construction!)
  46: OAK_PLANKS       (warm Hytale oak plank flooring/wall block for player construction!)
"""
import math
import random
from PIL import Image, ImageDraw

STRIP_PATH = "/home/antigravity/phelb351-spec/Terarium/worldgen_v2/data/textures/hytale_layers_64.png"
BASE_LAYERS = 40


def _clamp(v):
    return max(0, min(255, int(v)))


def make_demogu_ore(base_rock):
    # Matches user's DEMOGU ORE reference sheet (craggy dark obsidian + vivid glowing magenta fissures & spikes!)
    tile = Image.new("RGBA", (64, 64), (24, 20, 32, 255))
    px = tile.load()
    rng = random.Random(6661)
    # 1. Voronoi-like dark cracked stone plates
    pts = [(rng.randint(6, 58), rng.randint(6, 58)) for _ in range(11)]
    for y in range(64):
        for x in range(64):
            dists = []
            for ix, (cx, cy) in enumerate(pts):
                # tileable wrap distance
                dx = min(abs(x - cx), 64 - abs(x - cx))
                dy = min(abs(y - cy), 64 - abs(y - cy))
                dists.append((math.hypot(dx, dy), ix))
            dists.sort()
            d0, i0 = dists[0]
            d1, _ = dists[1]
            edge = d1 - d0
            grain = rng.randint(-5, 5)
            if edge < 1.8:
                # Blazing white-pink core vein
                px[x, y] = (255, 196, 255, 255)
            elif edge < 3.6:
                # Vivid radioactive magenta-violet glow
                px[x, y] = (224, 48, 224, 255)
            elif edge < 5.4:
                # Deep purple aura bleeding into obsidian
                px[x, y] = (118, 30, 146, 255)
            else:
                # Craggy charcoal-obsidian rock facet
                shade = 38 + (i0 % 4) * 8 + grain
                if d0 < 4.0:
                    shade += 10
                px[x, y] = (_clamp(shade * 0.95), _clamp(shade * 0.88), _clamp(shade * 1.18), 255)
    # 2. Chunky glowing crystal nuggets embedded at intersections
    d = ImageDraw.Draw(tile)
    for cx, cy in [(18, 20), (46, 16), (32, 42), (12, 48), (52, 48)]:
        d.polygon([(cx, cy - 5), (cx + 4, cy), (cx, cy + 5), (cx - 4, cy)], fill=(196, 44, 218, 255), outline=(44, 16, 60, 255))
        d.polygon([(cx, cy - 3), (cx + 2, cy - 1), (cx, cy + 2), (cx - 2, cy - 1)], fill=(255, 212, 255, 255))
    return tile


def make_demogu_brick():
    # Matches Demogu Brick from user's DEMOGU ORE reference sheet
    im = Image.new("RGBA", (64, 64), (30, 24, 40, 255))
    d = ImageDraw.Draw(im)
    rng = random.Random(6662)
    rows = [(0, 15, 0), (16, 31, 16), (32, 47, 8), (48, 63, 24)]
    for y0, y1, xoff in rows:
        # Subtle violet-dark mortar line
        d.rectangle([0, y1 - 1, 63, y1], fill=(56, 30, 74, 255))
        for bx in range(-32, 96, 32):
            x0 = bx + xoff
            x1 = x0 + 30
            c0 = max(0, x0)
            c1 = min(63, x1)
            if c1 <= c0:
                continue
            tone = rng.randint(46, 62)
            base = (_clamp(tone * 0.96), _clamp(tone * 0.86), _clamp(tone * 1.18), 255)
            hi = (_clamp(tone * 1.24), _clamp(tone * 1.10), _clamp(tone * 1.48), 255)
            sh = (_clamp(tone * 0.65), _clamp(tone * 0.56), _clamp(tone * 0.84), 255)
            d.rectangle([c0, y0, c1, y1 - 2], fill=base)
            d.line([(c0, y0), (c1, y0)], fill=hi)
            d.line([(c0, y0), (c0, y1 - 2)], fill=hi)
            d.line([(c0, y1 - 2), (c1, y1 - 2)], fill=sh)
            # Small weathered brick chips & faint runic speck
            for _ in range(5):
                sx = rng.randint(c0 + 2, max(c0 + 2, c1 - 2))
                sy = rng.randint(y0 + 2, max(y0 + 2, y1 - 4))
                d.point((sx, sy), fill=sh if rng.random() < 0.7 else hi)
            if x0 >= 0 and x0 < 64:
                d.line([(x0 - 1, y0), (x0 - 1, y1)], fill=(62, 32, 82, 255))
    return im


def make_demogu_wall():
    # Matches Demogu Wall from user's DEMOGU ORE reference sheet
    im = Image.new("RGBA", (64, 64), (24, 20, 34, 255))
    px = im.load()
    rng = random.Random(6663)
    pts = [(rng.randint(4, 60), rng.randint(4, 60)) for _ in range(14)]
    for y in range(64):
        for x in range(64):
            dists = []
            for ix, (cx, cy) in enumerate(pts):
                dx = min(abs(x - cx), 64 - abs(x - cx))
                dy = min(abs(y - cy), 64 - abs(y - cy))
                dists.append((math.hypot(dx, dy), ix))
            dists.sort()
            edge = dists[1][0] - dists[0][0]
            if edge < 1.5:
                px[x, y] = (140, 46, 162, 255)
            elif edge < 2.6:
                px[x, y] = (64, 26, 84, 255)
            else:
                v = 34 + (dists[0][1] % 5) * 6 + rng.randint(-4, 4)
                px[x, y] = (_clamp(v * 0.94), _clamp(v * 0.85), _clamp(v * 1.16), 255)
    return im


def make_magma_stone():
    # Scorched volcanic basalt cracked with glowing molten orange-gold lava fissures!
    im = Image.new("RGBA", (64, 64), (26, 20, 22, 255))
    px = im.load()
    rng = random.Random(6664)
    pts = [(rng.randint(5, 59), rng.randint(5, 59)) for _ in range(10)]
    for y in range(64):
        for x in range(64):
            dists = []
            for ix, (cx, cy) in enumerate(pts):
                dx = min(abs(x - cx), 64 - abs(x - cx))
                dy = min(abs(y - cy), 64 - abs(y - cy))
                dists.append((math.hypot(dx, dy), ix))
            dists.sort()
            edge = dists[1][0] - dists[0][0]
            if edge < 1.9:
                px[x, y] = (255, 228, 118, 255)
            elif edge < 3.8:
                px[x, y] = (252, 114, 28, 255)
            elif edge < 5.5:
                px[x, y] = (158, 42, 18, 255)
            else:
                v = 34 + (dists[0][1] % 4) * 7 + rng.randint(-4, 4)
                px[x, y] = (_clamp(v * 1.05), _clamp(v * 0.90), _clamp(v * 0.92), 255)
    return im


def make_citadel_pillar():
    # Fluted obsidian-purple pillar with carved vertical glowing Demogu runic stripe
    im = Image.new("RGBA", (64, 64), (36, 30, 48, 255))
    d = ImageDraw.Draw(im)
    rng = random.Random(6665)
    for x in range(0, 64, 8):
        shade = 44 if (x // 8) % 2 == 0 else 56
        d.rectangle([x, 0, x + 6, 63], fill=(shade, int(shade * 0.88), int(shade * 1.18), 255))
        d.line([(x + 7, 0), (x + 7, 63)], fill=(24, 18, 34, 255))
    # Horizontal top/bottom carved bands
    d.rectangle([0, 0, 63, 7], fill=(64, 54, 82, 255))
    d.rectangle([0, 56, 63, 63], fill=(58, 48, 76, 255))
    d.line([(0, 8), (63, 8)], fill=(170, 58, 210, 255), width=2)
    d.line([(0, 55), (63, 55)], fill=(170, 58, 210, 255), width=2)
    # Center glowing runic strip
    d.rectangle([28, 12, 35, 51], fill=(52, 22, 74, 255))
    for ry in [16, 28, 40]:
        d.polygon([(31, ry - 3), (35, ry + 1), (31, ry + 5), (27, ry + 1)], fill=(228, 76, 248, 255))
        d.rectangle([30, ry, 32, ry + 2], fill=(255, 220, 255, 255))
    for _ in range(40):
        sx, sy = rng.randint(0, 63), rng.randint(0, 63)
        c = im.getpixel((sx, sy))
        im.putpixel((sx, sy), (_clamp(c[0] + rng.randint(-6, 6)), _clamp(c[1] + rng.randint(-6, 6)), _clamp(c[2] + rng.randint(-6, 6)), 255))
    return im


def make_cobblestone_brick():
    # Crisp Hytale castle stone bricks for player builds
    im = Image.new("RGBA", (64, 64), (72, 76, 84, 255))
    d = ImageDraw.Draw(im)
    rng = random.Random(6666)
    rows = [(0, 15, 0), (16, 31, 16), (32, 47, 8), (48, 63, 24)]
    for y0, y1, xoff in rows:
        d.rectangle([0, y1 - 1, 63, y1], fill=(64, 68, 76, 255))
        for bx in range(-32, 96, 32):
            x0, x1 = bx + xoff, bx + xoff + 30
            c0, c1 = max(0, x0), min(63, x1)
            if c1 <= c0:
                continue
            v = rng.randint(122, 148)
            base = (v, _clamp(v * 0.99), _clamp(v * 0.95), 255)
            hi = (_clamp(v + 24), _clamp(v + 22), _clamp(v + 18), 255)
            sh = (_clamp(v - 28), _clamp(v - 26), _clamp(v - 22), 255)
            d.rectangle([c0, y0, c1, y1 - 2], fill=base)
            d.line([(c0, y0), (c1, y0)], fill=hi)
            d.line([(c0, y0), (c0, y1 - 2)], fill=hi)
            d.line([(c0, y1 - 2), (c1, y1 - 2)], fill=sh)
            if 0 <= x0 < 64:
                d.line([(x0 - 1, y0), (x0 - 1, y1)], fill=(64, 68, 76, 255))
    return im


def make_oak_planks():
    # Warm Hytale painted oak planks with beveled dark seams & woodgrain
    im = Image.new("RGBA", (64, 64), (124, 84, 48, 255))
    d = ImageDraw.Draw(im)
    rng = random.Random(6667)
    for row in range(4):
        y0 = row * 16
        y1 = y0 + 15
        v_shift = (row % 2) * 8 - 4
        r0, g0, b0 = 158 + v_shift, 108 + v_shift, 62 + v_shift // 2
        d.rectangle([0, y0, 63, y1 - 1], fill=(r0, g0, b0, 255))
        d.line([(0, y0), (63, y0)], fill=(_clamp(r0 + 22), _clamp(g0 + 18), _clamp(b0 + 12), 255))
        d.line([(0, y1), (63, y1)], fill=(76, 48, 26, 255))
        # Subtle woodgrain streaks
        for _ in range(7):
            gx = rng.randint(0, 50)
            gy = rng.randint(y0 + 2, y1 - 2)
            glen = rng.randint(8, 22)
            d.line([(gx, gy), (min(63, gx + glen), gy)], fill=(_clamp(r0 - 14), _clamp(g0 - 12), _clamp(b0 - 8), 255))
        # Vertical plank joint + iron nail dots
        jx = (row * 22 + 12) % 56 + 4
        d.line([(jx, y0), (jx, y1)], fill=(76, 48, 26, 255))
        d.rectangle([jx - 3, y0 + 4, jx - 2, y0 + 5], fill=(66, 56, 48, 255))
        d.rectangle([jx + 2, y0 + 10, jx + 3, y0 + 11], fill=(66, 56, 48, 255))
    return im


def main():
    strip = Image.open(STRIP_PATH).convert("RGBA")
    w = strip.width
    base_strip = strip.crop((0, 0, w, w * BASE_LAYERS))
    basalt = base_strip.crop((0, 10 * w, w, 11 * w))

    extra = [
        make_demogu_ore(basalt),     # 40
        make_demogu_brick(),         # 41
        make_demogu_wall(),          # 42
        make_magma_stone(),          # 43
        make_citadel_pillar(),       # 44
        make_cobblestone_brick(),    # 45
        make_oak_planks(),           # 46
    ]
    total = BASE_LAYERS + len(extra)
    out = Image.new("RGBA", (w, w * total), (0, 0, 0, 0))
    out.paste(base_strip, (0, 0))
    for i, tile in enumerate(extra):
        out.paste(tile, (0, (BASE_LAYERS + i) * w))
    out.save(STRIP_PATH)
    print(f"Updated {STRIP_PATH} -> {w}x{w * total} ({total} layers: 40 base + 7 Demogu/Citadel/Building layers)")


if __name__ == "__main__":
    main()
