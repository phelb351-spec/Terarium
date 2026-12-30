#!/usr/bin/env python3
"""
Idempotently append 11 painterly 64x64 layers (10 Terraria Starter Ores + Workbench)
onto worldgen_v2/data/textures/hytale_layers_64.png (layers 28..38, total 39 layers).
"""
import math
import random
from PIL import Image, ImageDraw

STRIP_PATH = "/home/antigravity/phelb351-spec/Terarium/worldgen_v2/data/textures/hytale_layers_64.png"
BASE_LAYERS = 28

ORES = [
    # (name, seed, base_layer_idx, ore_main, ore_hi, ore_dark)
    ("copper",   101, 8,  (218, 122,  58), (248, 178, 110), (132,  62,  26)),
    ("tin",      102, 8,  (174, 166, 122), (218, 212, 168), (104,  98,  68)),
    ("iron",     103, 8,  (182, 172, 164), (228, 222, 216), (112,  94,  86)),
    ("lead",     104, 9,  (102, 124, 148), (154, 178, 202), ( 56,  68,  86)),
    ("silver",   105, 9,  (208, 218, 232), (248, 252, 255), (126, 138, 156)),
    ("tungsten", 106, 9,  (132, 180, 144), (186, 228, 196), ( 74, 112,  86)),
    ("gold",     107, 9,  (242, 200,  62), (255, 242, 146), (168, 122,  24)),
    ("platinum", 108, 9,  (186, 216, 246), (236, 248, 255), (110, 142, 176)),
    ("demonite", 109, 10, (138,  82, 240), (206, 156, 255), ( 68,  32, 136)),
    ("crimtane", 110, 10, (228,  52,  72), (255, 134, 144), (126,  20,  34)),
]


def make_ore_tile(base_img, seed, main_c, hi_c, dark_c):
    tile = base_img.copy()
    d = ImageDraw.Draw(tile)
    rng = random.Random(seed)
    # Paint 9-12 chunky crystalline Hytale/Terraria ore clusters with top highlight & dark socket AO!
    for _ in range(11):
        cx = rng.randint(6, 57)
        cy = rng.randint(6, 57)
        rx = rng.randint(3, 6)
        ry = rng.randint(2, 5)
        # Dark rock cavity outline
        d.rectangle([cx - rx - 1, cy - ry, cx + rx + 1, cy + ry + 1], fill=(38, 36, 44, 255))
        # Deep ore base
        d.rectangle([cx - rx, cy - ry, cx + rx, cy + ry], fill=dark_c + (255,))
        # Main ore crystal face
        d.rectangle([cx - rx + 1, cy - ry, cx + rx, cy + ry - 1], fill=main_c + (255,))
        # Crisp bright specular facet on top-left
        d.rectangle([cx - rx + 1, cy - ry, cx - 1, cy - 1], fill=hi_c + (255,))
    return tile


def make_workbench_tile():
    im = Image.new("RGBA", (64, 64), (138, 92, 52, 255))
    d = ImageDraw.Draw(im)
    # Oak planks with beveled dark seams
    for y in range(0, 64, 16):
        d.rectangle([0, y, 63, y + 14], fill=(154 + (y % 32) // 4, 104, 58, 255))
        d.rectangle([0, y + 14, 63, y + 15], fill=(82, 52, 28, 255))
    # Iron corner brackets
    for bx, by in [(0, 0), (54, 0), (0, 54), (54, 54)]:
        d.rectangle([bx, by, bx + 9, by + 9], fill=(98, 108, 122, 255))
        d.rectangle([bx + 2, by + 2, bx + 7, by + 7], fill=(152, 164, 180, 255))
    # Blue parchment crafting blueprint + mini hammer silhouette in center!
    d.rectangle([14, 14, 48, 46], fill=(42, 92, 148, 255), outline=(228, 214, 178, 255), width=2)
    d.line([(20, 24), (42, 24)], fill=(180, 224, 255, 255), width=2)
    d.line([(20, 32), (38, 32)], fill=(180, 224, 255, 255), width=2)
    d.line([(20, 39), (34, 39)], fill=(180, 224, 255, 255), width=2)
    return im


def main():
    strip = Image.open(STRIP_PATH).convert("RGBA")
    w = strip.width
    base_h = w * BASE_LAYERS
    base_strip = strip.crop((0, 0, w, base_h))

    extra = []
    for name, seed, base_idx, main_c, hi_c, dark_c in ORES:
        rock = base_strip.crop((0, base_idx * w, w, (base_idx + 1) * w))
        extra.append(make_ore_tile(rock, seed, main_c, hi_c, dark_c))
    extra.append(make_workbench_tile())

    total_layers = BASE_LAYERS + len(extra)
    out = Image.new("RGBA", (w, w * total_layers), (0, 0, 0, 0))
    out.paste(base_strip, (0, 0))
    for i, tile in enumerate(extra):
        out.paste(tile, (0, (BASE_LAYERS + i) * w))
    out.save(STRIP_PATH)
    print(f"Updated {STRIP_PATH} -> {w}x{w * total_layers} ({total_layers} layers: 28 base + 10 Terraria ores + Workbench)")


if __name__ == "__main__":
    main()
