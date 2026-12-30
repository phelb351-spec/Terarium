#!/usr/bin/env python3
"""
TERARIUM — HAND-CRAFTED FANTASY GAME UI ICONS, ITEM ATLAS & CREST GENERATOR
Generates:
  1. assets/textures/terarium_crest.png (128x128 metallic silver/gold/emerald 'T' crest)
  2. assets/textures/ui_icons.png       (256x128 = 8x4 crisp 32x32 UI category & HUD icons)
  3. assets/textures/item_icons.png     (256x128 = 8x4 crisp 32x32 fantasy item/weapon/block icons)
Zero blurry vectors or generic placeholders — crisp painted fantasy pixel art matching Hytale UI!
"""

import os
import math
from PIL import Image, ImageDraw

OUT_DIR = "/home/antigravity/phelb351-spec/Terarium/assets/textures"


def clamp(v, lo, hi):
    return lo if v < lo else (hi if v > hi else v)


def lerp_col(c0, c1, t):
    t = clamp(t, 0.0, 1.0)
    return (
        int(round(c0[0] + (c1[0] - c0[0]) * t)),
        int(round(c0[1] + (c1[1] - c0[1]) * t)),
        int(round(c0[2] + (c1[2] - c0[2]) * t)),
    )


def outline_tile(img, outline_col=(14, 22, 34, 235)):
    """Adds a crisp 1px dark fantasy outline around non-transparent icon pixels."""
    w, h = img.size
    src = img.load()
    out = img.copy()
    dst = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] < 40:
                found = False
                for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] >= 120:
                        found = True
                        break
                if found:
                    dst[x, y] = outline_col
    return out


def build_crest():
    """Metallic silver-slate & antique gold 'T' fantasy shield crest (128x128)."""
    S = 128
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Outer shield silhouette (pointed gothic heater shield)
    shield_outer = [
        (18, 12), (110, 12), (116, 26), (110, 74),
        (90, 102), (64, 120), (38, 102), (18, 74), (12, 26),
    ]
    shield_mid = [
        (24, 18), (104, 18), (109, 30), (104, 72),
        (86, 97), (64, 113), (42, 97), (24, 72), (19, 30),
    ]
    shield_inner = [
        (30, 24), (98, 24), (102, 34), (98, 70),
        (82, 92), (64, 106), (46, 92), (30, 70), (26, 34),
    ]
    d.polygon(shield_outer, fill=(18, 28, 42, 255))
    d.polygon(shield_mid, fill=(188, 152, 74, 255))
    d.polygon(shield_inner, fill=(22, 46, 76, 255))

    # Subtle vertical emerald-sapphire metallic sheen inside shield
    px = img.load()
    for y in range(24, 108):
        for x in range(26, 103):
            r, g, b, a = px[x, y]
            if (r, g, b) == (22, 46, 76):
                t = (y - 24) / 84.0
                side = abs(x - 64) / 38.0
                base = lerp_col((32, 92, 134), (16, 38, 66), t * 0.75 + side * 0.25)
                if x < 64:
                    base = lerp_col(base, (72, 152, 198), 0.18)
                px[x, y] = base + (255,)

    # Ornate chiseled metallic 'T' monogram (silver + gold top bevel!)
    # Crossbar
    d.polygon([(34, 34), (94, 34), (90, 48), (38, 48)], fill=(232, 238, 246, 255))
    d.polygon([(36, 34), (92, 34), (90, 40), (38, 40)], fill=(252, 232, 168, 255))
    # Vertical stem
    d.polygon([(55, 46), (73, 46), (71, 92), (64, 100), (57, 92)], fill=(214, 224, 236, 255))
    d.polygon([(55, 46), (64, 46), (64, 100), (57, 92)], fill=(242, 246, 252, 255))
    # Emerald crystal diamond centerpiece at T junction
    d.polygon([(64, 37), (71, 44), (64, 51), (57, 44)], fill=(66, 214, 168, 255))
    d.polygon([(64, 39), (68, 44), (64, 46), (60, 44)], fill=(184, 255, 232, 255))

    # Crisp bevel highlights on gold rim
    d.line(shield_mid + [shield_mid[0]], fill=(240, 206, 118, 255), width=2)
    img.save(os.path.join(OUT_DIR, "terarium_crest.png"), optimize=True)


def make_ui_icon(idx):
    """32x32 crisp UI icon for Character Creator categories & HUD utility buttons."""
    T = 32
    img = Image.new("RGBA", (T, T), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c_main = (224, 232, 244, 255)
    c_hi   = (252, 248, 236, 255)
    c_gold = (232, 186, 82, 255)
    c_sh   = (124, 146, 176, 255)

    if idx == 0:   # Body / Skin
        d.ellipse((11, 4, 21, 14), fill=c_main)
        d.rounded_rectangle((8, 15, 24, 27), radius=4, fill=c_main)
        d.rectangle((11, 24, 15, 29), fill=c_sh)
        d.rectangle((17, 24, 21, 29), fill=c_sh)
    elif idx == 1: # Hair / Scissors
        d.polygon([(7, 17), (10, 6), (17, 4), (24, 7), (26, 17), (22, 14), (17, 10), (11, 13)], fill=c_gold)
        d.polygon([(9, 16), (13, 8), (19, 7), (23, 12)], fill=c_hi)
        d.arc((8, 13, 24, 27), 0, 180, fill=c_main, width=2)
    elif idx == 2: # Eyes / Face
        d.ellipse((4, 10, 28, 22), fill=c_main)
        d.ellipse((11, 11, 21, 21), fill=(76, 164, 232, 255))
        d.ellipse((14, 14, 18, 18), fill=(24, 38, 62, 255))
        d.rectangle((13, 12, 15, 14), fill=c_hi)
    elif idx == 3: # Beard / Facial Hair
        d.polygon([(7, 10), (25, 10), (24, 22), (16, 28), (8, 22)], fill=c_main)
        d.rectangle((12, 13, 20, 16), fill=(24, 38, 62, 255))
    elif idx == 4: # Top / Shirt / Jacket
        d.polygon([(10, 6), (22, 6), (28, 12), (25, 17), (22, 14), (22, 26), (10, 26), (10, 14), (7, 17), (4, 12)], fill=c_main)
        d.polygon([(13, 6), (19, 6), (16, 11)], fill=(24, 38, 62, 255))
        d.line([(16, 11), (16, 25)], fill=c_gold, width=2)
    elif idx == 5: # Pants
        d.polygon([(9, 5), (23, 5), (24, 27), (18, 27), (16, 15), (14, 27), (8, 27)], fill=c_main)
        d.rectangle((9, 5, 23, 8), fill=c_gold)
    elif idx == 6: # Boots / Shoes
        d.polygon([(8, 7), (17, 7), (17, 19), (26, 20), (26, 26), (7, 26)], fill=c_main)
        d.rectangle((8, 7, 17, 10), fill=c_gold)
        d.rectangle((7, 23, 26, 26), fill=c_sh)
    elif idx == 7: # Hat / Headwear
        d.rounded_rectangle((8, 8, 24, 20), radius=4, fill=c_main)
        d.rectangle((4, 18, 28, 23), fill=c_gold)
        d.rectangle((10, 15, 22, 18), fill=c_sh)
    elif idx == 8: # Cape / Accessories
        d.polygon([(11, 5), (21, 5), (26, 27), (16, 24), (6, 27)], fill=c_main)
        d.rectangle((11, 5, 21, 9), fill=c_gold)
    elif idx == 9: # Randomize (Crossed Arrows)
        d.line([(6, 9), (14, 9), (20, 22), (26, 22)], fill=c_main, width=3)
        d.line([(6, 22), (14, 22), (20, 9), (26, 9)], fill=c_gold, width=3)
        d.polygon([(23, 5), (28, 9), (23, 13)], fill=c_gold)
        d.polygon([(23, 18), (28, 22), (23, 26)], fill=c_main)
    elif idx == 10: # Reset / Undo Arrow
        d.arc((6, 7, 25, 26), 30, 310, fill=c_main, width=3)
        d.polygon([(5, 11), (13, 11), (8, 4)], fill=c_gold)
    elif idx == 11: # Heart (HP)
        d.ellipse((5, 7, 17, 19), fill=(224, 58, 66, 255))
        d.ellipse((15, 7, 27, 19), fill=(224, 58, 66, 255))
        d.polygon([(6, 15), (26, 15), (16, 27)], fill=(224, 58, 66, 255))
        d.ellipse((8, 9, 13, 13), fill=(255, 154, 158, 255))
    elif idx == 12: # Stamina / Lightning Bolt
        d.polygon([(18, 3), (8, 17), (15, 17), (12, 29), (24, 14), (17, 14)], fill=(246, 204, 68, 255))
        d.polygon([(17, 6), (11, 15), (15, 15)], fill=(255, 246, 188, 255))
    elif idx == 13: # Shield (Defense)
        d.polygon([(6, 5), (26, 5), (25, 17), (16, 27), (7, 17)], fill=c_main)
        d.polygon([(9, 8), (23, 8), (22, 16), (16, 23), (10, 16)], fill=(76, 136, 196, 255))
    elif idx == 14: # Backpack / Inventory
        d.rounded_rectangle((6, 9, 26, 27), radius=5, fill=(176, 120, 68, 255))
        d.arc((11, 3, 21, 13), 180, 360, fill=c_gold, width=3)
        d.rectangle((9, 15, 23, 21), fill=(134, 86, 44, 255))
        d.rectangle((14, 14, 18, 18), fill=c_gold)
    elif idx == 15: # Compass / Map
        d.ellipse((4, 4, 28, 28), fill=c_sh)
        d.ellipse((7, 7, 25, 25), fill=(26, 42, 68, 255))
        d.polygon([(16, 8), (20, 16), (16, 15), (12, 16)], fill=(228, 72, 62, 255))
        d.polygon([(16, 24), (20, 16), (16, 17), (12, 16)], fill=c_main)
    elif idx == 16: # Settings Gear
        for a in range(0, 360, 45):
            rad = math.radians(a)
            cx = 16 + math.cos(rad) * 10
            cy = 16 + math.sin(rad) * 10
            d.rectangle((cx - 2, cy - 2, cx + 2, cy + 2), fill=c_main)
        d.ellipse((8, 8, 24, 24), fill=c_main)
        d.ellipse((12, 12, 20, 20), fill=(24, 38, 62, 255))
    elif idx == 17: # Sword (Attack)
        d.line([(7, 25), (24, 8)], fill=c_hi, width=4)
        d.line([(10, 16), (16, 22)], fill=c_gold, width=3)
        d.ellipse((5, 23, 10, 28), fill=c_gold)
    elif idx == 18: # Climb / Hand Grab
        d.rounded_rectangle((9, 12, 23, 25), radius=4, fill=c_main)
        for fx in (10, 14, 18, 21):
            d.rectangle((fx, 5, fx + 2, 13), fill=c_main)
        d.rectangle((6, 14, 9, 20), fill=c_gold)
    elif idx == 19: # Presets / Star
        pts = []
        for k in range(10):
            a = math.radians(-90 + k * 36)
            r = 12 if k % 2 == 0 else 5.2
            pts.append((16 + math.cos(a) * r, 16 + math.sin(a) * r))
        d.polygon(pts, fill=c_gold)
    elif idx == 20: # Book / Recipe
        d.rounded_rectangle((6, 5, 26, 27), radius=3, fill=(116, 78, 168, 255))
        d.rectangle((9, 5, 11, 27), fill=c_gold)
        d.rectangle((14, 10, 23, 13), fill=c_hi)
        d.rectangle((14, 16, 21, 18), fill=c_main)
    elif idx == 21: # Menu / Bars
        for yy in (8, 15, 22):
            d.rounded_rectangle((6, yy, 26, yy + 3), radius=1, fill=c_main)
    elif idx == 22: # Account / Crown User
        d.ellipse((10, 9, 22, 20), fill=c_main)
        d.pieslice((5, 19, 27, 34), 180, 360, fill=c_main)
        d.polygon([(9, 9), (11, 4), (16, 7), (21, 4), (23, 9)], fill=c_gold)
    elif idx == 23: # Globe / Worlds
        d.ellipse((5, 5, 27, 27), fill=(64, 144, 210, 255))
        d.polygon([(9, 9), (16, 8), (19, 14), (13, 18), (8, 14)], fill=(92, 178, 86, 255))
        d.polygon([(17, 17), (24, 16), (23, 23), (16, 23)], fill=(92, 178, 86, 255))
        d.ellipse((5, 5, 27, 27), outline=c_main, width=2)
    return outline_tile(img)


def make_item_icon(idx):
    """32x32 hand-painted fantasy item/weapon/tool/resource/block icons for Hotbar & Inventory!"""
    T = 32
    img = Image.new("RGBA", (T, T), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    if idx == 0:   # Iron Sword
        d.polygon([(26, 5), (27, 9), (14, 22), (10, 18), (23, 5)], fill=(210, 220, 232, 255))
        d.line([(25, 6), (12, 19)], fill=(248, 252, 255, 255), width=2)
        d.line([(8, 15), (17, 24)], fill=(214, 168, 66, 255), width=3)
        d.line([(6, 26), (12, 20)], fill=(128, 76, 42, 255), width=3)
        d.ellipse((4, 24, 9, 29), fill=(232, 186, 82, 255))
    elif idx == 1: # Copper Pickaxe
        d.line([(6, 26), (22, 10)], fill=(138, 88, 48, 255), width=3)
        d.arc((8, 4, 28, 24), 290, 40, fill=(216, 128, 72, 255), width=5)
        d.arc((9, 5, 27, 23), 300, 30, fill=(248, 178, 118, 255), width=2)
    elif idx == 2: # Forester Axe
        d.line([(7, 26), (23, 10)], fill=(138, 88, 48, 255), width=3)
        d.polygon([(14, 7), (25, 6), (26, 17), (18, 18)], fill=(186, 198, 212, 255))
        d.line([(24, 7), (25, 16)], fill=(246, 252, 255, 255), width=2)
    elif idx == 3: # Hunter Bow
        d.arc((6, 5, 25, 27), 230, 130, fill=(166, 106, 54, 255), width=3)
        d.line([(12, 7), (12, 25)], fill=(230, 224, 206, 255), width=1)
        d.line([(7, 24), (24, 8)], fill=(214, 192, 150, 255), width=2)
        d.polygon([(22, 6), (27, 6), (26, 11)], fill=(218, 228, 238, 255))
    elif idx == 4: # Glowing Torch
        d.line([(12, 27), (19, 13)], fill=(132, 82, 44, 255), width=4)
        d.ellipse((14, 6, 24, 16), fill=(244, 128, 34, 255))
        d.ellipse((16, 7, 22, 13), fill=(255, 228, 96, 255))
    elif idx == 5: # Crimson Berries (Food)
        d.polygon([(11, 9), (16, 5), (22, 9), (17, 13)], fill=(78, 156, 46, 255))
        for bx, by in ((11, 17), (19, 16), (15, 22)):
            d.ellipse((bx - 4, by - 4, bx + 4, by + 4), fill=(214, 46, 42, 255))
            d.rectangle((bx - 2, by - 2, bx, by), fill=(255, 152, 122, 255))
    elif idx == 6: # Iron Ingot
        d.polygon([(6, 18), (15, 11), (26, 14), (17, 22)], fill=(212, 222, 234, 255))
        d.polygon([(6, 18), (17, 22), (17, 26), (6, 22)], fill=(138, 150, 166, 255))
        d.polygon([(17, 22), (26, 14), (26, 18), (17, 26)], fill=(104, 116, 132, 255))
    elif idx == 7: # Wood Planks / Sticks
        d.line([(7, 24), (23, 8)], fill=(148, 94, 48, 255), width=4)
        d.line([(10, 26), (26, 11)], fill=(176, 116, 64, 255), width=3)
    elif idx == 8: # Leather Hide
        d.polygon([(7, 9), (24, 8), (26, 22), (16, 25), (6, 21)], fill=(174, 108, 56, 255))
        d.polygon([(10, 12), (21, 11), (22, 20), (10, 19)], fill=(204, 134, 74, 255))
    elif idx == 9: # Emerald Grass Block (Isometric)
        d.polygon([(16, 5), (27, 11), (16, 17), (5, 11)], fill=(106, 174, 52, 255))
        d.polygon([(5, 11), (16, 17), (16, 27), (5, 21)], fill=(122, 86, 54, 255))
        d.polygon([(16, 17), (27, 11), (27, 21), (16, 27)], fill=(92, 64, 40, 255))
        d.polygon([(5, 11), (16, 17), (16, 21), (5, 15)], fill=(72, 132, 34, 255))
        d.polygon([(16, 17), (27, 11), (27, 15), (16, 21)], fill=(54, 104, 26, 255))
    elif idx == 10: # Carved Stone Block
        d.polygon([(16, 5), (27, 11), (16, 17), (5, 11)], fill=(166, 178, 188, 255))
        d.polygon([(5, 11), (16, 17), (16, 27), (5, 21)], fill=(128, 140, 152, 255))
        d.polygon([(16, 17), (27, 11), (27, 21), (16, 27)], fill=(96, 108, 120, 255))
    elif idx == 11: # Oak Log Block
        d.polygon([(16, 5), (27, 11), (16, 17), (5, 11)], fill=(184, 138, 86, 255))
        d.polygon([(5, 11), (16, 17), (16, 27), (5, 21)], fill=(92, 56, 34, 255))
        d.polygon([(16, 17), (27, 11), (27, 21), (16, 27)], fill=(66, 38, 22, 255))
    elif idx == 12: # Cyan Crystal Shard (Rare)
        d.polygon([(16, 4), (23, 13), (20, 26), (12, 26), (9, 13)], fill=(76, 218, 238, 255))
        d.polygon([(16, 4), (19, 13), (16, 26), (12, 13)], fill=(188, 252, 255, 255))
    elif idx == 13: # Flame Rune Blade (Epic)
        d.polygon([(26, 4), (27, 9), (14, 22), (10, 18), (22, 5)], fill=(232, 76, 38, 255))
        d.line([(25, 6), (12, 19)], fill=(255, 224, 96, 255), width=2)
        d.line([(8, 15), (17, 24)], fill=(184, 62, 198, 255), width=3)
        d.line([(6, 26), (12, 20)], fill=(62, 42, 78, 255), width=3)
    elif idx == 14: # Golden Knight Cuirass
        d.polygon([(8, 7), (24, 7), (27, 14), (23, 16), (22, 26), (10, 26), (9, 16), (5, 14)], fill=(218, 172, 66, 255))
        d.polygon([(12, 10), (20, 10), (19, 22), (13, 22)], fill=(246, 214, 114, 255))
        d.polygon([(16, 13), (19, 16), (16, 19), (13, 16)], fill=(64, 192, 224, 255))
    elif idx == 15: # Healing Potion
        d.rectangle((13, 5, 19, 10), fill=(186, 132, 76, 255))
        d.ellipse((8, 11, 24, 27), fill=(218, 48, 68, 255))
        d.ellipse((11, 14, 16, 19), fill=(255, 156, 168, 255))
    return outline_tile(img)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    build_crest()

    ui_atlas = Image.new("RGBA", (256, 128), (0, 0, 0, 0))
    for i in range(24):
        ui_atlas.paste(make_ui_icon(i), ((i % 8) * 32, (i // 8) * 32))
    ui_atlas.save(os.path.join(OUT_DIR, "ui_icons.png"), optimize=True)

    item_atlas = Image.new("RGBA", (256, 128), (0, 0, 0, 0))
    for i in range(16):
        item_atlas.paste(make_item_icon(i), ((i % 8) * 32, (i // 8) * 32))
    item_atlas.save(os.path.join(OUT_DIR, "item_icons.png"), optimize=True)
    print("Generated terarium_crest.png, ui_icons.png, item_icons.png!")


if __name__ == "__main__":
    main()
