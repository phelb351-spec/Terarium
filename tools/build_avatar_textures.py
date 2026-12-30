#!/usr/bin/env python3
"""
Generate high-resolution 512x512 (4x4 grid of 128x128 painterly tiles)
assets/textures/avatar_sheet.png following Hypixel Studios' official
Thomas Frick Hytale painting rules:
- Two-brush painterly look (soft volumetric gradients + crisp pixel-art seams/folds)
- Colored shadows (warm peach/violet shadows — NEVER flat desaturated grey/black!)
- Imaginary top-down spotlight (brighter crown/shoulders/collars, rich shaded hems)
- Baked ambient occlusion under collars, corset edges, belts, and boot cuffs!
"""
import math
import os
import random
from PIL import Image, ImageDraw

OUT_PATH = "/home/antigravity/phelb351-spec/Terarium/assets/textures/avatar_sheet.png"
S = 128
GRID = 4


def clamp(v, lo=0, hi=255):
    return max(lo, min(hi, int(round(v))))


def new_tile(bg=(0, 0, 0, 0)):
    return Image.new("RGBA", (S, S), bg)


def blend_px(im, x, y, col):
    if x < 0 or y < 0 or x >= S or y >= S:
        return
    r, g, b, a = col
    if a <= 0:
        return
    br, bg, bb, ba = im.getpixel((x, y))
    af = a / 255.0
    inv = 1.0 - af
    out_a = clamp(a + ba * inv)
    if out_a == 0:
        return
    out_r = clamp((r * af + br * (ba / 255.0) * inv) / (out_a / 255.0))
    out_g = clamp((g * af + bg * (ba / 255.0) * inv) / (out_a / 255.0))
    out_b = clamp((b * af + bb * (ba / 255.0) * inv) / (out_a / 255.0))
    im.putpixel((x, y), (out_r, out_g, out_b, out_a))


def tile_skin():
    """(0,0) Warm Hytale painterly skin with top-down spotlight & subsurface warm-peach shadows."""
    im = new_tile((248, 240, 232, 255))
    px = im.load()
    rng = random.Random(101)
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            nx = abs((x / float(S - 1)) - 0.5) * 2.0
            # Top-down spotlight + warm coral subsurface shift in lower chin/edges!
            top_hi = (1.0 - ny) * 10.0
            edge_sh = (nx ** 2.0) * 16.0 + (ny ** 1.6) * 22.0
            n = rng.uniform(-1.2, 1.2)
            r = 250.0 + top_hi * 0.4 - edge_sh * 0.68 + n
            g = 244.0 + top_hi * 0.3 - edge_sh * 0.92 + n
            b = 238.0 + top_hi * 0.2 - edge_sh * 1.05 + n
            px[x, y] = (clamp(r), clamp(g), clamp(b), 255)
    return im


def tile_face_open():
    """(1,0) Authentic Hytale painterly face: soft warm cheek blush, subtle nose shadow, big calm eyes."""
    im = new_tile((0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # 1. Soft warm peachy-apricot cheek blush & nose-bridge warmth
    for cx in (22, 106):
        for dy in range(-10, 11):
            for dx in range(-16, 17):
                dist = (dx / 16.0) ** 2 + (dy / 10.0) ** 2
                if dist < 1.0:
                    a = int(((1.0 - dist) ** 1.5) * 82)
                    blend_px(im, cx + dx, 86 + dy, (242, 126, 106, a))

    # Subtle warm terracotta nose hint
    for dy in range(-3, 4):
        for dx in range(-6, 7):
            dist = (dx / 6.0) ** 2 + (dy / 3.0) ** 2
            if dist < 1.0:
                blend_px(im, 64 + dx, 81 + dy, (194, 126, 94, int((1.0 - dist) * 58)))

    # 2. Painterly warm-brown eyebrows (soft top highlight, warm dark underside)
    d.polygon([(14, 45), (42, 43), (44, 49), (16, 51)], fill=(92, 54, 34, 245))
    d.polygon([(86, 43), (114, 45), (112, 51), (84, 49)], fill=(92, 54, 34, 245))
    d.line([(17, 45), (41, 44)], fill=(142, 92, 56, 180), width=2)
    d.line([(87, 44), (111, 45)], fill=(142, 92, 56, 180), width=2)

    # 3. Expressive Hytale eyes (warm dark-plum lashes — never pure black!)
    for idx, ex in enumerate((17, 81)):
        # Soft warm socket AO above eye
        d.rounded_rectangle([ex - 2, 51, ex + 32, 60], radius=5, fill=(176, 118, 98, 52))
        # Crisp off-white sclera (never pure #FFFFFF!)
        d.rounded_rectangle([ex, 56, ex + 30, 78], radius=5, fill=(246, 248, 252, 255))
        # Cool lavender-blue upper lash shadow on sclera
        d.rectangle([ex + 2, 56, ex + 28, 61], fill=(204, 214, 232, 255))
        if idx == 0:
            d.polygon([(ex - 3, 56), (ex + 5, 52), (ex + 27, 53), (ex + 31, 57), (ex + 28, 59), (ex + 4, 58), (ex - 1, 59)], fill=(44, 28, 26, 255))
        else:
            d.polygon([(ex - 1, 57), (ex + 3, 53), (ex + 25, 52), (ex + 33, 56), (ex + 31, 59), (ex + 26, 58), (ex + 2, 59)], fill=(44, 28, 26, 255))
        d.line([(ex + 4, 79), (ex + 26, 79)], fill=(134, 88, 72, 165), width=2)

    # 4. Warm relaxed Hytale smile
    d.arc([50, 88, 78, 99], start=15, end=165, fill=(182, 98, 82, 235), width=4)
    d.arc([54, 91, 74, 101], start=25, end=155, fill=(232, 158, 136, 145), width=2)
    return im


def tile_face_blink():
    """(2,0) Gentle happy closed eyes."""
    im = new_tile((0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for cx in (22, 106):
        for dy in range(-9, 10):
            for dx in range(-14, 15):
                dist = (dx / 14.0) ** 2 + (dy / 9.0) ** 2
                if dist < 1.0:
                    blend_px(im, cx + dx, 86 + dy, (242, 126, 106, int(((1.0 - dist) ** 1.5) * 76)))
    d.polygon([(14, 48), (42, 46), (44, 52), (16, 53)], fill=(92, 54, 34, 245))
    d.polygon([(86, 46), (114, 48), (112, 53), (84, 52)], fill=(92, 54, 34, 245))
    for ex in (17, 81):
        d.arc([ex, 58, ex + 30, 76], start=12, end=168, fill=(46, 30, 26, 255), width=5)
    d.arc([50, 88, 78, 99], start=15, end=165, fill=(182, 98, 82, 235), width=4)
    return im


def tile_iris_mask():
    """(3,0) Luminous Hytale iris tucked under upper lash with colored deep rim & dual sparkle."""
    im = new_tile((0, 0, 0, 0))
    px = im.load()
    for cx in (34, 94):
        cy = 65.5
        rx = 11.6
        ry = 11.5
        for y in range(57, 78):
            for x in range(cx - 12, cx + 13):
                dx = (x - cx) / rx
                dy = (y - cy) / ry
                r2 = dx * dx + dy * dy
                if r2 <= 1.0:
                    r = math.sqrt(r2)
                    t = clamp((y - 57) / 20.0 * 255, 0, 255) / 255.0
                    v = 152.0 + (t ** 0.85) * 102.0
                    if r > 0.84:
                        v *= 0.45
                    if r < 0.36:
                        px[x, y] = (32, 32, 44, 255)
                    else:
                        cv = clamp(v, 54, 252)
                        px[x, y] = (cv, cv, cv, 255)
        d = ImageDraw.Draw(im)
        d.ellipse([cx - 7, 58, cx - 2, 63], fill=(252, 252, 255, 255))
        d.ellipse([cx + 3, 70, cx + 6, 73], fill=(252, 252, 255, 240))
    return im


def tile_hair():
    """(0,1) Painterly Hytale hair locks: soft volumetric sheen + warm-tinted lock grooves."""
    im = new_tile((200, 200, 200, 255))
    px = im.load()
    rng = random.Random(202)
    clumps = [rng.uniform(186, 236) for _ in range(S // 8 + 2)]
    for x in range(S):
        ci = x // 8
        frac = (x % 8) / 8.0
        base = clumps[ci] * (1.0 - frac) + clumps[ci + 1] * frac
        # Soft painted clump shadows (every 16px) — smoother & less stripy than before!
        groove = -22.0 * math.exp(-(((x % 16) - 1.0) / 1.8) ** 2)
        hi_ridge = 14.0 * math.exp(-(((x % 16) - 8.0) / 3.0) ** 2)
        for y in range(S):
            ny = y / float(S - 1)
            # Top-down spotlight + curved glossy hair halo!
            sheen = math.exp(-((ny - 0.26) / 0.16) ** 2) * 34.0
            top_light = (1.0 - ny) * 26.0 - 12.0
            wave = math.sin(y * 0.08 + x * 0.14) * 4.0
            v = base + groove + hi_ridge + sheen + top_light + wave
            # Slight warm shift in highlights, cool-violet tint in deep grooves
            px[x, y] = (clamp(v + 3, 128, 252), clamp(v, 122, 248), clamp(v - 2, 126, 250), 255)
    return im


def tile_flannel():
    """(1,1) Authentic Hytale painterly plaid flannel (soft warm woven checks + cloth folds + hem AO!)."""
    im = new_tile((220, 220, 220, 255))
    px = im.load()
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            # Soft painterly plaid checks (warm low-harshness contrast like barkkt.jpg!)
            gx = (x % 26) < 9
            gy = (y % 26) < 9
            gx_sub = (x % 26) in (17, 18)
            gy_sub = (y % 26) in (17, 18)
            v = 238.0
            if gx and gy:
                v = 172.0
            elif gx or gy:
                v = 204.0
            if gx_sub or gy_sub:
                v -= 12.0
            # Soft vertical cloth folds + top-down spotlight + bottom hem AO!
            fold = math.sin(x * 0.12) * 11.0 + math.cos(y * 0.07 + x * 0.05) * 6.0
            spotlight = (1.0 - ny) * 24.0 - (ny ** 2.0) * 34.0
            weave = 3.0 if ((x // 2 + y // 2) % 2 == 0) else -3.0
            val = v + fold + spotlight + weave
            # Colored shadow shift (warmer orange-gold in light, deeper plum-umber in folds!)
            r = clamp(val + 6.0, 124, 252)
            g = clamp(val - 2.0, 114, 246)
            b = clamp(val - 10.0 + ny * 12.0, 112, 242)
            px[x, y] = (r, g, b, 255)
    return im


def tile_tunic():
    """(2,1) Painterly Hytale peasant blouse with rich draped folds, collar AO & frayed hem!"""
    im = new_tile((218, 218, 218, 255))
    px = im.load()
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            fold = math.sin(x * 0.15) * 16.0 + math.cos(y * 0.10 + x * 0.06) * 8.0
            spot = (1.0 - ny) * 26.0 - (ny ** 1.8) * 34.0
            v = 224.0 + fold + spot
            # Subtle cool-purple shadow shift in lower crevices
            px[x, y] = (clamp(v - 2, 124, 252), clamp(v, 126, 252), clamp(v + 6, 134, 254), 255)
    d = ImageDraw.Draw(im)
    # Soft collar AO & top shoulder seam highlight
    d.arc([34, -18, 94, 26], start=0, end=180, fill=(138, 134, 152, 255), width=9)
    d.line([(0, 124), (127, 124)], fill=(122, 118, 138, 255), width=4)
    return im


def tile_mage_coat():
    """(3,1) Royal Hytale silver-trimmed mage robe with glowing cyan gem & embroidered gold edge."""
    im = new_tile((210, 210, 210, 255))
    px = im.load()
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            fold = math.sin(x * 0.14) * 15.0
            v = 224.0 + fold - ny * 40.0
            px[x, y] = (clamp(v - 4, 118, 248), clamp(v - 2, 120, 248), clamp(v + 8, 130, 254), 255)
    d = ImageDraw.Draw(im)
    d.rectangle([55, 0, 73, 127], fill=(236, 240, 250, 255))
    d.rectangle([52, 0, 54, 127], fill=(154, 162, 186, 255))
    d.rectangle([74, 0, 76, 127], fill=(154, 162, 186, 255))
    d.rectangle([0, 86, 127, 102], fill=(224, 232, 246, 255))
    d.polygon([(64, 78), (78, 94), (64, 110), (50, 94)], fill=(102, 224, 255, 255), outline=(244, 248, 255, 255))
    return im


def tile_pants():
    """(0,2) Painterly Hytale draped skirt & trousers: deep soft folds + top waist AO + hem shading."""
    im = new_tile((210, 210, 210, 255))
    px = im.load()
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            # Wide soft vertical cloth pleats (authentic painted Hytale drapery!)
            pleat = math.sin(x * 0.18) * 18.0 + math.sin(x * 0.36 + 0.8) * 7.0
            waist_ao = -22.0 * math.exp(-((ny) / 0.12) ** 2)
            hem_ao = -24.0 * math.exp(-((1.0 - ny) / 0.14) ** 2)
            v = 224.0 - ny * 26.0 + pleat + waist_ao + hem_ao
            # Subtle cool-indigo shadow shift
            px[x, y] = (clamp(v - 4, 118, 250), clamp(v - 2, 120, 250), clamp(v + 6, 128, 254), 255)
    return im


def tile_boots():
    """(1,2) Painterly Hytale leather boots: soft folded cuff, leather crease, brass buckle & stitched tan welt."""
    im = new_tile((196, 196, 196, 255))
    px = im.load()
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            nx = abs((x / float(S - 1)) - 0.5) * 2.0
            v = 220.0 - ny * 36.0 - (nx ** 1.6) * 24.0 + math.sin(x * 0.18) * 6.0
            px[x, y] = (clamp(v + 4, 116, 246), clamp(v, 112, 240), clamp(v - 4, 108, 236), 255)
    d = ImageDraw.Draw(im)
    # Soft highlighted folded leather cuff + deep shadow crease underneath
    d.rectangle([0, 0, 127, 24], fill=(240, 232, 220, 255))
    d.rectangle([0, 24, 127, 32], fill=(116, 102, 98, 255))
    # Ankle strap & warm brass buckle
    d.rectangle([0, 54, 127, 68], fill=(142, 128, 120, 255))
    d.rectangle([48, 50, 80, 72], fill=(238, 194, 82, 255))
    d.rectangle([56, 56, 72, 66], fill=(116, 104, 98, 255))
    # Crisp stitched tan welt + chunky dark espresso treaded sole
    d.rectangle([0, 100, 127, 109], fill=(222, 184, 130, 255))
    for sx in range(4, 126, 10):
        d.rectangle([sx, 103, sx + 4, 106], fill=(146, 108, 68, 255))
    d.rectangle([0, 109, 127, 127], fill=(82, 72, 70, 255))
    return im


def tile_straw():
    """(2,2) Golden woven straw hat & cream underskirt texture with warm braided ridges."""
    im = new_tile((234, 224, 202, 255))
    px = im.load()
    for y in range(S):
        for x in range(S):
            braid = ((x // 8 + y // 6) % 2) * 16 - (y % 6) * 3
            v = clamp(226 + braid, 172, 252)
            px[x, y] = (v, clamp(v - 6), clamp(v - 18), 255)
    return im


def tile_knit():
    """(3,2) Painterly draped crimson scarf / ribbed knit with deep warm folds & soft top sheen."""
    im = new_tile((220, 220, 220, 255))
    px = im.load()
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            drape = math.sin(y * 0.22 + math.sin(x * 0.08) * 1.6) * 20.0
            fold = math.cos(x * 0.11) * 12.0
            spot = (1.0 - ny) * 22.0 - ny * 26.0
            v = 220.0 + drape + fold + spot
            px[x, y] = (clamp(v + 4, 120, 252), clamp(v - 4, 110, 244), clamp(v - 2, 114, 246), 255)
    return im


def tile_cape():
    """(0,3) Rich draped cape / ribbon cloth with gold embroidered hem."""
    im = new_tile((212, 212, 212, 255))
    px = im.load()
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            fold = math.sin(x * 0.15) * 16.0
            v = clamp(226.0 - ny * 38.0 + fold, 126, 250)
            px[x, y] = (v, clamp(v - 2), clamp(v + 4), 255)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 114, 127, 122], fill=(242, 206, 110, 255))
    return im


def tile_graphic_tee():
    """(1,3) Boy's charcoal-indigo graphic tee with bold glowing cyan Hytale skull (barkkt.jpg!)."""
    im = new_tile((36, 40, 52, 255))
    px = im.load()
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            v = clamp(44 - ny * 14 + math.sin(x * 0.14) * 4, 24, 56)
            px[x, y] = (v, clamp(v + 3), clamp(v + 12), 255)
    d = ImageDraw.Draw(im)
    d.arc([32, -16, 96, 26], start=0, end=180, fill=(22, 24, 34, 255), width=8)
    cyan = (60, 200, 246, 255)
    cyan_hi = (134, 236, 255, 255)
    dark = (26, 30, 42, 255)
    d.rounded_rectangle([38, 34, 90, 74], radius=10, fill=cyan)
    d.rectangle([48, 70, 80, 88], fill=cyan)
    d.rectangle([42, 38, 86, 44], fill=cyan_hi)
    d.rounded_rectangle([46, 48, 59, 61], radius=3, fill=dark)
    d.rounded_rectangle([69, 48, 82, 61], radius=3, fill=dark)
    d.polygon([(64, 62), (60, 70), (68, 70)], fill=dark)
    for tx in (54, 62, 70):
        d.rectangle([tx, 76, tx + 4, 88], fill=dark)
    return im


def tile_bodice_armor():
    """(2,3) Painterly laced leather corset/vest with stitched side panels, brass eyelets & waist belt."""
    im = new_tile((212, 212, 212, 255))
    px = im.load()
    for y in range(S):
        ny = y / float(S - 1)
        for x in range(S):
            nx = abs((x / float(S - 1)) - 0.5) * 2.0
            v = 232.0 - ny * 28.0 - (nx ** 1.4) * 36.0 + math.sin(y * 0.12) * 5.0
            px[x, y] = (clamp(v + 4, 120, 250), clamp(v, 114, 246), clamp(v - 4, 112, 242), 255)
    d = ImageDraw.Draw(im)
    # Center corset placket shadow + warm leather seam lines
    d.rectangle([46, 0, 82, 127], fill=(166, 156, 152, 255))
    d.rectangle([44, 0, 48, 127], fill=(124, 112, 108, 255))
    d.rectangle([80, 0, 84, 127], fill=(124, 112, 108, 255))
    for ly in range(16, 106, 20):
        d.line([(48, ly), (80, ly + 14)], fill=(238, 228, 210, 255), width=3)
        d.line([(80, ly), (48, ly + 14)], fill=(238, 228, 210, 255), width=3)
        d.ellipse([44, ly - 2, 50, ly + 4], fill=(236, 198, 96, 255))
        d.ellipse([78, ly - 2, 84, ly + 4], fill=(236, 198, 96, 255))
    # Fitted lower leather belt & buckle trim
    d.rectangle([0, 108, 127, 127], fill=(138, 124, 118, 255))
    d.rectangle([52, 106, 76, 126], fill=(234, 192, 88, 255))
    d.rectangle([58, 111, 70, 121], fill=(130, 118, 112, 255))
    return im


def tile_goggles():
    """(3,3) Steampunk brass goggles & glowing cyan lenses."""
    im = new_tile((72, 54, 42, 255))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([8, 8, 120, 120], radius=22, fill=(196, 152, 72, 255), outline=(112, 80, 38, 255), width=6)
    d.rounded_rectangle([22, 22, 106, 106], radius=16, fill=(72, 204, 238, 255))
    d.polygon([(30, 32), (62, 26), (40, 68), (26, 56)], fill=(198, 246, 255, 220))
    return im


def main():
    atlas = Image.new("RGBA", (S * GRID, S * GRID), (0, 0, 0, 0))
    tiles = {
        (0, 0): tile_skin(),
        (1, 0): tile_face_open(),
        (2, 0): tile_face_blink(),
        (3, 0): tile_iris_mask(),
        (0, 1): tile_hair(),
        (1, 1): tile_flannel(),
        (2, 1): tile_tunic(),
        (3, 1): tile_mage_coat(),
        (0, 2): tile_pants(),
        (1, 2): tile_boots(),
        (2, 2): tile_straw(),
        (3, 2): tile_knit(),
        (0, 3): tile_cape(),
        (1, 3): tile_graphic_tee(),
        (2, 3): tile_bodice_armor(),
        (3, 3): tile_goggles(),
    }
    for (col, row), tile in tiles.items():
        atlas.paste(tile, (col * S, row * S))
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    atlas.save(OUT_PATH)
    print(f"Saved painterly Hytale 512x512 avatar atlas -> {OUT_PATH}")


if __name__ == "__main__":
    main()
