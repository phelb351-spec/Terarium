#!/usr/bin/env python3
"""
TERARIUM v0.16 — PRO ARTICULATED 3D PIXEL-ART CHIBI FOX WITCH (assets/meshes/fox_witch.tmesh)

Built to match dz13n3.jpg (CHIBI FOX WITCH - 4-VIEW TURNAROUND SHEET) 1:1 from
FRONT, 3/4, SIDE, and BACK with:
  - Seamless 360-degree orthographic-projected chibi head (razor-sharp anime eyes,
    blush, smile, bangs, hair flower clip, side braids, ZERO white-bg bleed!)
  - Real 3D sculpted curved fox ears with fluffy white inner fur & orange outer fur
  - Completely DETACHED flowing wavy orange back hair cape (sways freely behind torso!)
  - Real separated puffed-sleeve left & right arms + cute peach hands (right grips broom!)
  - Authentic starry dark-brown flared pleated skirt + scalloped hem
  - Real marigold flower broom + laced ankle boots with flower charms + fluffy fox tail!
"""

import os
import sys
import math
from PIL import Image, ImageDraw

sys.path.insert(0, "/home/antigravity/phelb351-spec/Terarium/tools")
import reconstruct_splats as rs
from mesh_lib import (
    AtlasBuilder, MeshRig, clamp, lerp, lerp_col,
    v_add, v_sub, v_mul, v_norm, dilate_rgba_colors, strip_dark_exterior_outline
)

OUT_DIR = "/home/antigravity/phelb351-spec/Terarium/assets/meshes"
DEBUG_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/48b3afba-128c-4716-9309-7a24e6de8826/scratch/v16_fox_witch"


def is_orange_hair_rgb(r, g, b):
    """True for Fox Witch's warm orange/amber/gold hair tones (rejects skin, white bg, brown broom)."""
    if r < 140:
        return False
    # Reject pale cream/peach skin & white background (high blue!)
    if b > 145 and (r - b) < 95:
        return False
    # Reject dark brown broom/skirt
    if r < 160 and g < 105:
        return False
    return (r > g + 22) and (g > b + 15)


def sample_clamped(img, u, v):
    w, h = img.size
    x = clamp(int(u * (w - 1) + 0.5), 0, w - 1)
    y = clamp(int(v * (h - 1) + 0.5), 0, h - 1)
    return img.getpixel((x, y))


def crop_norm(img, u0, v0, u1, v1):
    w, h = img.size
    x0 = clamp(int(round(u0 * w)), 0, w - 1)
    y0 = clamp(int(round(v0 * h)), 0, h - 1)
    x1 = clamp(int(round(u1 * w)), x0 + 1, w)
    y1 = clamp(int(round(v1 * h)), y0 + 1, h)
    return img.crop((x0, y0, x1, y1))


def keep_largest_component(rgba_img):
    """Keeps only the largest opaque connected component, eliminating stray floating speckles."""
    w, h = rgba_img.size
    px = rgba_img.load()
    visited = bytearray(w * h)
    best_comp = []
    for y in range(h):
        for x in range(w):
            if px[x, y][3] < 128 or visited[y * w + x]:
                continue
            comp = []
            stack = [(x, y)]
            visited[y * w + x] = 1
            while stack:
                cx, cy = stack.pop()
                comp.append((cx, cy))
                for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < w and 0 <= ny < h and not visited[ny * w + nx] and px[nx, ny][3] >= 128:
                        visited[ny * w + nx] = 1
                        stack.append((nx, ny))
            if len(comp) > len(best_comp):
                best_comp = comp
    keep = set(best_comp)
    out = rgba_img.copy()
    opx = out.load()
    for y in range(h):
        for x in range(w):
            if (x, y) not in keep:
                opx[x, y] = (0, 0, 0, 0)
    return out


def build_head_wrap_texture(vf, vb, vs, w=256, h=128):
    """
    Synthesizes a SEAMLESS 360-degree cylindrical wrap texture for Fox Witch's chibi head:
      - x in [0..w-1] maps theta in [-pi, +pi] (theta=0 at center = FRONT +Z!)
      - y in [0..h-1] maps normalized height ny from 0.848 (top of head) down to 0.576 (chin)
    Uses exact sin(theta) orthographic mapping on the front face + clean orange hair
    on crown/sides/back with smooth crossfade so ZERO seams or ear-outline bleed appear!
    """
    vb_hair = vb.copy()
    vbp = vb_hair.load()
    for py in range(vb_hair.height):
        for px in range(vb_hair.width):
            r, g, b, a = vbp[px, py]
            if a < 128 or not is_orange_hair_rgb(r, g, b):
                vbp[px, py] = (0, 0, 0, 0)
    vb_hair = dilate_rgba_colors(vb_hair, iterations=20, preserve_alpha=False)

    vs_hair = vs.copy()
    vsp = vs_hair.load()
    for py in range(vs_hair.height):
        for px in range(vs_hair.width):
            r, g, b, a = vsp[px, py]
            if a < 128 or not is_orange_hair_rgb(r, g, b):
                vsp[px, py] = (0, 0, 0, 0)
    vs_hair = dilate_rgba_colors(vs_hair, iterations=20, preserve_alpha=False)

    out = Image.new("RGBA", (w, h), (238, 126, 46, 255))
    dst = out.load()

    y_top = 0.848
    y_bot = 0.576

    for py in range(h):
        ny = lerp(y_top, y_bot, py / float(h - 1))
        v_img = 1.0 - ny
        for px in range(w):
            theta = -math.pi + (px / float(w - 1)) * (2.0 * math.pi)
            at = abs(theta)

            ub_hair = clamp(0.515 - math.sin(theta) * 0.14, 0.35, 0.68)
            c_back = sample_clamped(vb_hair, ub_hair, v_img)
            u_side = clamp(0.47 - math.cos(theta) * 0.19, 0.28, 0.66)
            c_side = sample_clamped(vs_hair, u_side, v_img)

            # Smooth side-to-back hair blend
            if at <= math.radians(108.0):
                c_hair = c_side
            elif at >= math.radians(132.0):
                c_hair = c_back
            else:
                tb = (at - math.radians(108.0)) / math.radians(24.0)
                c_hair = lerp_col(c_side, c_back, tb) + (255,)

            if at <= math.radians(62.0):
                u_f = 0.480 + math.sin(theta) * 0.228
                cf = sample_clamped(vf, u_f, v_img)
                use_front = (cf[3] >= 128)
                # Reject top ear-base white/grey pixels above her forehead bangs!
                if use_front and ny > 0.785 and not is_orange_hair_rgb(cf[0], cf[1], cf[2]):
                    use_front = False
                # Reject cheek skin bleeding past 48 deg
                if use_front and at > math.radians(48.0) and cf[0] > 215 and cf[1] > 180 and cf[2] > 160 and ny < 0.71:
                    use_front = False
                if use_front:
                    # Soft crossfade right at 52..62 deg into side hair so ZERO hard vertical seam!
                    if at > math.radians(52.0):
                        tf = (at - math.radians(52.0)) / math.radians(10.0)
                        c_m = lerp_col(cf, c_hair, tf)
                        dst[px, py] = (c_m[0], c_m[1], c_m[2], 255)
                    else:
                        dst[px, py] = (cf[0], cf[1], cf[2], 255)
                else:
                    dst[px, py] = (c_hair[0], c_hair[1], c_hair[2], 255)
            else:
                dst[px, py] = (c_hair[0], c_hair[1], c_hair[2], 255)

    return out


def build_blouse_wrap_texture(vf, w=128, h=64):
    """
    Extracts Fox Witch's real red-orange ruffled blouse + dark-brown ribbon bow
    from FRONT view (`x=0.365..0.595`, `y=0.430..0.575`) and wraps cleanly 360°
    around the torso with ZERO orange hair bleed!
    """
    crop = crop_norm(vf, 0.365, 1.0 - 0.578, 0.595, 1.0 - 0.425).resize((64, h), Image.Resampling.BILINEAR)
    cpx = crop.load()
    for py in range(h):
        for px in range(64):
            r, g, b, a = cpx[px, py]
            if a < 128 or (is_orange_hair_rgb(r, g, b) and (px < 13 or px > 50)):
                cpx[px, py] = (0, 0, 0, 0)
    crop = dilate_rgba_colors(crop, iterations=12, preserve_alpha=False)
    cpx = crop.load()

    out = Image.new("RGBA", (w, h), (196, 60, 32, 255))
    dst = out.load()
    for py in range(h):
        t_y = py / float(h - 1)
        base_back = lerp_col((206, 68, 34), (154, 42, 24), t_y)
        for px in range(w):
            theta = -math.pi + (px / float(w - 1)) * (2.0 * math.pi)
            if abs(theta) <= math.radians(78.0):
                u_c = clamp(0.5 + math.sin(theta) * 0.52, 0.0, 1.0)
                c = cpx[int(u_c * 63), py]
                dst[px, py] = (c[0], c[1], c[2], 255)
            else:
                pleat = 1.0 + 0.08 * math.sin(theta * 14.0)
                dst[px, py] = (
                    clamp(int(base_back[0] * pleat), 0, 255),
                    clamp(int(base_back[1] * pleat), 0, 255),
                    clamp(int(base_back[2] * pleat), 0, 255),
                    255,
                )
    return out


def build_skirt_wrap_texture(vf, vs, w=256, h=96):
    """
    Extracts Fox Witch's CLEAN dark-brown starry pleated skirt + scalloped ruffled hem
    from the unobstructed central FRONT skirt (`x=0.22..0.74`) and tiles it seamlessly
    360° around the bell skirt — ZERO red sleeve, ZERO hand, ZERO broomstick, ZERO tail!
    """
    # Clean unobstructed central front skirt (width ~125px in vf)
    clean_sk = crop_norm(vf, 0.230, 1.0 - 0.430, 0.725, 1.0 - 0.198).resize((128, h), Image.Resampling.BILINEAR)
    fpx = clean_sk.load()
    for py in range(h):
        for px in range(128):
            r, g, b, a = fpx[px, py]
            # Keep only dark cocoa-brown skirt, gold/cream stars, & scalloped dark hem!
            # Reject any bright orange sleeve/hair or pale skin intruding at the very top corners
            if a < 128 or (py < 30 and (r > 160 and g < 115 and b < 90)) or (py < 30 and r > 215 and g > 175 and b > 155):
                fpx[px, py] = (0, 0, 0, 0)
    clean_sk = dilate_rgba_colors(clean_sk, iterations=24, preserve_alpha=False)
    fpx = clean_sk.load()

    # Seamlessly tile (mirror-repeat 2x around 360 deg so stars & scalloped hem wrap smoothly everywhere!)
    out = Image.new("RGBA", (w, h), (86, 56, 44, 255))
    dst = out.load()
    for py in range(h):
        for px in range(w):
            # Map px in [0..255] -> smooth triangle wave in [0.06..0.94] of clean_sk (128px)
            phase = ((px + 64) % 256) / 128.0  # 0..2
            u = phase if phase <= 1.0 else (2.0 - phase)
            u = 0.06 + u * 0.88
            c = fpx[clamp(int(u * 127), 0, 127), py]
            dst[px, py] = (c[0], c[1], c[2], 255)
    return out


def build_back_hair_cape_texture(vb, w=192, h=144):
    """
    Extracts Fox Witch's lush wavy orange back-hair cape directly from BACK view (`vb`),
    keeps ONLY the main connected hair component (zero floating broom/skirt dots!),
    and preserves a crisp wavy alpha-cutout silhouette!
    """
    crop = crop_norm(vb, 0.055, 1.0 - 0.835, 0.965, 1.0 - 0.305).resize((w, h), Image.Resampling.BILINEAR)
    px = crop.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 128:
                px[x, y] = (0, 0, 0, 0)
                continue
            is_broom = (x < int(w * 0.17) and r < 175 and g < 115)
            is_skirt = (y > int(h * 0.56) and r < 145 and g < 98)
            is_white_tail = (y > int(h * 0.74) and r > 222 and g > 208 and b > 192)
            is_hand = (y > int(h * 0.76) and (x < int(w * 0.15) or x > int(w * 0.85)) and r > 218 and g > 172 and b > 148)
            if is_broom or is_skirt or is_white_tail or is_hand:
                px[x, y] = (0, 0, 0, 0)
            elif not is_orange_hair_rgb(r, g, b):
                if not (r > 75 and r > g + 12 and g > b + 6 and y < int(h * 0.92)):
                    px[x, y] = (0, 0, 0, 0)

    crop = keep_largest_component(crop)
    crop = strip_dark_exterior_outline(crop, lum_thresh=165)
    crop = dilate_rgba_colors(crop, iterations=6, preserve_alpha=True)
    return crop


def build_ear_textures(vf, vb):
    """
    Extracts crisp FRONT (fluffy white inner + orange outer) & BACK (orange + chestnut tip)
    ear textures from dz13n3.jpg with clean warm-orange edge bleed (ZERO dark streak bleed!).
    """
    def clean_ear(crop):
        c = crop.resize((64, 80), Image.Resampling.BILINEAR)
        # Strip 2px of dark exterior outline so dilation extends pure orange fur, not dark grey!
        for _ in range(2):
            c = strip_dark_exterior_outline(c, lum_thresh=210)
        px = c.load()
        for y in range(80):
            for x in range(64):
                r, g, b, a = px[x, y]
                if a >= 128 and (r + g + b) < 175 and (x < 10 or x > 53 or y < 8):
                    px[x, y] = (0, 0, 0, 0)
        return dilate_rgba_colors(c, iterations=20, preserve_alpha=False)

    ear_f = clean_ear(crop_norm(vf, 0.255, 0.005, 0.430, 1.0 - 0.780))
    ear_b = clean_ear(crop_norm(vb, 0.570, 0.005, 0.745, 1.0 - 0.780))
    return ear_f, ear_b


def build_broom_flower_texture(vf, w=96, h=96):
    """Extracts the crisp orange/gold marigold flower bouquet texture directly from dz13n3.jpg!"""
    crop = crop_norm(vf, 0.695, 1.0 - 0.165, 0.935, 1.0 - 0.015).resize((w, h), Image.Resampling.BILINEAR)
    px = crop.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 128 or (r + g + b) < 130:
                px[x, y] = (0, 0, 0, 0)
    crop = dilate_rgba_colors(crop, iterations=14, preserve_alpha=False)
    return crop


def build_material_strips():
    """Creates clean hand-shaded pixel-art texture strips for sleeves, boots, wood, skin & fluffy fox tail."""
    # 1. Sleeve (puffed vermilion blouse + lace cuff + peach hand) 64x64
    sleeve = Image.new("RGBA", (64, 64), (212, 74, 36, 255))
    d = ImageDraw.Draw(sleeve)
    for y in range(64):
        t = y / 63.0
        for x in range(64):
            fold = math.sin(x * 0.45) * 0.06
            if t < 0.72:
                base = lerp_col((224, 86, 40), (168, 46, 26), t / 0.72)
                c = (clamp(int(base[0] * (1 + fold)), 0, 255),
                     clamp(int(base[1] * (1 + fold)), 0, 255),
                     clamp(int(base[2] * (1 + fold)), 0, 255), 255)
            elif t < 0.84:
                # Dark cocoa cuff with subtle cream stitch
                c = (78, 46, 36, 255) if (y % 4 != 0) else (106, 68, 52, 255)
            else:
                # Warm chibi peach hand
                c = lerp_col((252, 224, 200), (242, 198, 174), (t - 0.84) / 0.16) + (255,)
            sleeve.putpixel((x, y), c)

    # 2. Leg & laced flower boot 64x96 (top=peach skin, bottom=brown laced boot + orange flower!)
    leg_boot = Image.new("RGBA", (64, 96), (252, 224, 200, 255))
    for y in range(96):
        t = y / 95.0
        for x in range(64):
            if t < 0.54:
                # Warm peach leg skin
                sh = 1.0 - 0.06 * abs((x / 31.5) - 1.0)
                c = (int(252 * sh), int(222 * sh), int(198 * sh), 255)
            elif t < 0.59:
                # Boot rim cuff
                c = (64, 38, 28, 255)
            elif t < 0.90:
                # Rich dark-brown leather ankle boot
                base = lerp_col((104, 64, 42), (72, 42, 28), (t - 0.59) / 0.31)
                c = base + (255,)
                # Cream crisscross laces on front (x near 32)
                if abs(x - 32) <= 4 and ((y % 7) in (1, 2)):
                    c = (232, 206, 168, 255)
            else:
                # Sole & heel
                c = (52, 30, 22, 255)
            leg_boot.putpixel((x, y), c)
    # Paint cute orange 4-petal flower charm on BOTH sides of boot ankle (x=14 and x=50, y=72)
    bd = ImageDraw.Draw(leg_boot)
    for fx in (14, 50):
        fy = 70
        for dx, dy in ((-4, 0), (4, 0), (0, -4), (0, 4), (-3, -3), (3, -3), (-3, 3), (3, 3)):
            bd.ellipse((fx + dx - 3, fy + dy - 3, fx + dx + 3, fy + dy + 3), fill=(246, 146, 46, 255))
        bd.ellipse((fx - 2, fy - 2, fx + 2, fy + 2), fill=(255, 222, 110, 255))

    # 3. Fluffy Fox Tail (warm orange fur -> jagged fur transition -> cream-white fluffy tip!) 64x96
    tail = Image.new("RGBA", (64, 96), (238, 122, 42, 255))
    for y in range(96):
        t = y / 95.0  # 0=root, 1=tip
        for x in range(64):
            jag = 0.065 * math.sin(x * 0.65) + 0.035 * math.cos(x * 1.45)
            if t > 0.62 + jag:
                # Fluffy cream-white tail tip with subtle warm shadow
                c = lerp_col((254, 248, 240), (234, 218, 202), (1.0 - t) * 0.5) + (255,)
            else:
                # Rich orange fox fur with soft strand shading
                strand = math.sin(x * 0.8 + y * 0.12) * 0.08
                base = lerp_col((212, 92, 30), (248, 148, 54), t / 0.65)
                c = (clamp(int(base[0] * (1 + strand)), 0, 255),
                     clamp(int(base[1] * (1 + strand)), 0, 255),
                     clamp(int(base[2] * (1 + strand)), 0, 255), 255)
            tail.putpixel((x, y), c)

    # 4. Wooden broomstick + golden straw tie collar 32x64
    wood = Image.new("RGBA", (32, 64), (126, 72, 42, 255))
    for y in range(64):
        for x in range(32):
            if y >= 50:
                # Golden straw & twine binding collar
                band = (224, 178, 92) if (y % 3 != 0) else (168, 124, 58)
                if 54 <= y <= 57:
                    band = (108, 72, 38)  # dark twine knot
                wood.putpixel((x, y), band + (255,))
            else:
                grain = math.sin(x * 0.7 + y * 0.25) * 0.09
                base = (138, 82, 48) if (x < 16) else (106, 60, 34)
                wood.putpixel((x, y), (
                    clamp(int(base[0] * (1 + grain)), 0, 255),
                    clamp(int(base[1] * (1 + grain)), 0, 255),
                    clamp(int(base[2] * (1 + grain)), 0, 255), 255
                ))

    # 5. Pure orange shaded hair strip for front side-hair locks 64x96
    hair_lock = Image.new("RGBA", (64, 96), (242, 132, 48, 255))
    for y in range(96):
        t = y / 95.0
        for x in range(64):
            wave = math.sin(x * 0.55 + y * 0.14) * 0.09
            base = lerp_col((252, 162, 68), (206, 92, 34), t)
            hair_lock.putpixel((x, y), (
                clamp(int(base[0] * (1 + wave)), 0, 255),
                clamp(int(base[1] * (1 + wave)), 0, 255),
                clamp(int(base[2] * (1 + wave)), 0, 255), 255
            ))

    return sleeve, leg_boot, tail, wood, hair_lock


def build_fox_witch():
    spec = [s for s in rs.SPECS if s["id"] == "fox_witch"][0]
    img = Image.open(spec["path"]).convert("RGB")
    vf = rs.extract_clean_view(img, spec["boxes"][0], strip_guide_lines=False)
    vb = rs.extract_clean_view(img, spec["boxes"][1], strip_guide_lines=False)
    vs = rs.extract_clean_view(img, spec["boxes"][2], strip_guide_lines=False)

    # --- 1. ASSEMBLE CRISP 512x512 PIXEL-ART TEXTURE ATLAS ---
    atlas = AtlasBuilder(512, 512)
    head_tex = build_head_wrap_texture(vf, vb, vs, 256, 128)
    blouse_tex = build_blouse_wrap_texture(vf, 128, 64)
    skirt_tex = build_skirt_wrap_texture(vf, vs, 256, 96)
    hair_cape_tex = build_back_hair_cape_texture(vb, 192, 144)
    ear_f_tex, ear_b_tex = build_ear_textures(vf, vb)
    broom_fl_tex = build_broom_flower_texture(vf, 96, 96)
    sleeve_tex, leg_boot_tex, tail_tex, wood_tex, hair_lock_tex = build_material_strips()

    r_head   = atlas.put_patch("head",      head_tex,      4,   4,   256, 128, keep_alpha=False)
    r_hair_c = atlas.put_patch("hair_cape", hair_cape_tex, 268, 4,   192, 144, keep_alpha=True)
    r_skirt  = atlas.put_patch("skirt",     skirt_tex,     4,   140, 256, 96,  keep_alpha=False)
    r_blouse = atlas.put_patch("blouse",    blouse_tex,    4,   244, 128, 64,  keep_alpha=False)
    r_ear_f  = atlas.put_patch("ear_f",     ear_f_tex,     268, 156, 64,  80,  keep_alpha=False)
    r_ear_b  = atlas.put_patch("ear_b",     ear_b_tex,     340, 156, 64,  80,  keep_alpha=False)
    r_broom  = atlas.put_patch("broom_fl",  broom_fl_tex,  412, 156, 92,  92,  keep_alpha=False)
    r_sleeve = atlas.put_patch("sleeve",    sleeve_tex,    140, 244, 64,  64,  keep_alpha=False)
    r_leg    = atlas.put_patch("leg_boot",  leg_boot_tex,  4,   316, 64,  96,  keep_alpha=False)
    r_tail   = atlas.put_patch("tail",      tail_tex,      76,  316, 64,  96,  keep_alpha=False)
    r_wood   = atlas.put_patch("wood",      wood_tex,      148, 316, 32,  64,  keep_alpha=False)
    r_hlock  = atlas.put_patch("hair_lock", hair_lock_tex, 188, 316, 64,  96,  keep_alpha=False)

    os.makedirs(DEBUG_DIR, exist_ok=True)
    atlas.img.save(os.path.join(DEBUG_DIR, "fox_witch_atlas.png"))

    # --- 2. BUILD EXACT 12-BONE ARTICULATED 3D CHIBI MESH (H = 2.00m) ---
    H = 2.00
    rig = MeshRig("fox_witch")

    # Exact anatomical pivots (matching fox_witch_grid.png & pixel_enemies.gd!)
    rig.add_bone("torso",     (0.0,        0.44 * H,  0.0))
    rig.add_bone("skirt",     (0.0,        0.42 * H,  0.0))
    rig.add_bone("head",      (0.0,        0.58 * H,  0.0))
    rig.add_bone("hair_back", (0.0,        0.81 * H, -0.09 * H))
    rig.add_bone("ear_l",     (-0.072 * H, 0.79 * H,  0.005 * H))
    rig.add_bone("ear_r",     (0.072 * H,  0.79 * H,  0.005 * H))
    rig.add_bone("arm_l",     (-0.088 * H, 0.525 * H, 0.005 * H))
    rig.add_bone("arm_r",     (0.088 * H,  0.525 * H, 0.005 * H))
    rig.add_bone("broom",     (0.205 * H,  0.415 * H, 0.130 * H))  # Parented to arm_r hand!
    rig.add_bone("leg_l",     (-0.044 * H, 0.22 * H,  0.0))
    rig.add_bone("leg_r",     (0.044 * H,  0.22 * H,  0.0))
    rig.add_bone("tail",      (0.0,        0.24 * H, -0.105 * H))

    # --- BONE 1: CHIBI HEAD (exact y = 0.576..0.848, cute rounded cheeks + 1:1 anime face UV!) ---
    hy_mid = 0.712 * H
    rx_h = 0.132 * H
    ry_h = 0.136 * H
    rz_h = 0.124 * H

    def head_deform(theta, phi, wp):
        x, y, z = wp
        # Soft chibi cheek puff in lower face & subtle chin taper, slightly flatter face plane
        if phi > math.pi * 0.52:
            t_low = (phi - math.pi * 0.52) / (math.pi * 0.48)
            cheek = 1.0 + 0.08 * math.sin(t_low * math.pi) * (1.0 - 0.5 * abs(math.cos(theta)))
            x *= cheek
        if math.cos(theta) > 0.2:
            # Gently flatten the very front face plane so anime eyes read super crisp in 3/4!
            z = lerp(z, 0.012 * H + (z - 0.012 * H) * 0.90, (math.cos(theta) - 0.2) / 0.8)
        return (x, y, z)

    def head_uv(theta, phi, wp, n):
        lu = (theta + math.pi) / (2.0 * math.pi)
        # Exact vertical orthographic mapping (ZERO spherical eye squash!)
        lv = clamp((0.848 * H - wp[1]) / ((0.848 - 0.576) * H), 0.0, 1.0)
        return atlas.uv_of(r_head, lu, lv)

    rig.ellipsoid("head", (0.0, hy_mid, 0.012 * H), (rx_h, ry_h, rz_h), head_uv,
                  segs_u=32, segs_v=20, deform_fn=head_deform)

    # Delicate sculpted front cheek-framing side-hair locks (clear of puffed sleeves!)
    for side in (-1.0, 1.0):
        rig.loft_tube(
            "head",
            [
                (side * 0.115 * H, 0.75 * H,  0.035 * H),
                (side * 0.138 * H, 0.65 * H,  0.045 * H),
                (side * 0.145 * H, 0.56 * H,  0.025 * H),
                (side * 0.122 * H, 0.48 * H, -0.015 * H),
            ],
            [(0.028 * H, 0.024 * H), (0.032 * H, 0.026 * H), (0.026 * H, 0.020 * H), (0.010 * H, 0.010 * H)],
            lambda th, t, wp, n: atlas.uv_of(r_hlock, (th / (2 * math.pi)) % 1.0, t),
            segs=10, cap0=True, cap1=True
        )

    # --- BONE 2 & 3: SCULPTED 3D POINTED FOX EARS (front white fur + back orange/chestnut!) ---
    for bone, side in [("ear_l", -1.0), ("ear_r", 1.0)]:
        # Build a plump 3D pointed triangular-teardrop ear shell!
        # Height y from 0.785*H (base) to 1.000*H (sharp pointed tip!)
        rows, cols = 10, 10
        for is_back in (False, True):
            pts_g, uv_g, n_g = [], [], []
            for r in range(rows + 1):
                tv = r / float(rows)  # 0=tip (y=1.00), 1=base (y=0.785)
                wy = lerp(1.000 * H, 0.782 * H, tv)
                # Pointed leaf/fox-ear width envelope (0 at tip, full at tv=0.65, narrows slightly at root)
                half_w = (0.056 * H) * (math.sin(tv * math.pi * 0.78) ** 0.85)
                cx_ear = side * lerp(0.095 * H, 0.072 * H, tv)
                cz_ear = lerp(0.022 * H, 0.002 * H, tv)
                prow, urow, nrow = [], [], []
                for c in range(cols + 1):
                    tu = c / float(cols)  # 0=outer left, 1=outer right
                    s = tu * 2.0 - 1.0    # [-1, +1]
                    wx = cx_ear + s * half_w
                    arch = math.sqrt(max(0.0, 1.0 - s * s))
                    if not is_back:
                        # Slightly scooped front inner ear face
                        wz = cz_ear + (0.008 * H) * arch * (1.0 - 0.55 * tv)
                        n = v_norm((s * 0.35, 0.15, 0.92))
                        # Mirror UV horizontally for right ear so inner/outer match!
                        u_tex = tu if side < 0 else (1.0 - tu)
                        uv = atlas.uv_of(r_ear_f, u_tex, tv)
                    else:
                        # Rounded domed outer orange back of ear (real plush 3D thickness from SIDE!)
                        wz = cz_ear - (0.056 * H) * arch * (0.38 + 0.62 * math.sin(tv * math.pi * 0.85))
                        n = v_norm((s * 0.55, 0.15, -0.82))
                        u_tex = (1.0 - tu) if side < 0 else tu
                        uv = atlas.uv_of(r_ear_b, u_tex, tv)
                    prow.append((wx, wy, wz))
                    nrow.append(n)
                    urow.append(uv)
                pts_g.append(prow); n_g.append(nrow); uv_g.append(urow)
            rig.add_grid(bone, pts_g, uv_g, norms_grid=n_g, flip_winding=is_back)

    # --- BONE 4: COMPLETELY DETACHED FLOWING WAVY BACK HAIR CAPE (`hair_back`) ---
    # Seamless scalp attachment at crown (ZERO sky gap in SIDE view!) billowing out
    # into a lush, thick double-walled S-wave hair curtain clearly behind torso & arms!
    hr, hc = 14, 18
    for layer_i, (z_off, is_inner) in enumerate([(0.0, False), (0.068 * H, True)]):
        pts_g, uv_g, n_g = [], [], []
        for r in range(hr + 1):
            tv = r / float(hr)  # 0=top crown (0.835*H), 1=bottom wavy tips (0.305*H)
            wy = lerp(0.835 * H, 0.305 * H, tv)
            # Lush width matching dz13n3.jpg FRONT & BACK: peeks out around puffed sleeves!
            half_w = H * (0.145 + 0.142 * math.sin(min(tv * 1.32, 1.0) * math.pi * 0.74))
            # Outer layer starts tucked smoothly into back of skull (-0.045*H) & swells out smoothly
            # Inner layer follows right behind back of neck (-0.07*H) with real plush thickness!
            if not is_inner:
                z_center = H * (-0.048 - 0.155 * math.sin(tv * math.pi * 0.80) - 0.035 * tv)
            else:
                z_center = H * (-0.048 - 0.088 * math.sin(tv * math.pi * 0.80) - 0.015 * tv)
            prow, urow, nrow = [], [], []
            for c in range(hc + 1):
                tu = c / float(hc)
                s = (1.0 - tu) * 2.0 - 1.0  # tu=0 -> +1 (+X), tu=1 -> -1 (-X)
                wx = s * half_w
                # Wrap smoothly around back of head/temples so SIDE view has ZERO gap!
                wrap_z = (0.095 * H) * (s * s) * (1.0 - 0.42 * tv)
                ripple = (0.014 * H) * math.sin(tu * math.pi * 6.0 + tv * 4.2) * tv
                wz = z_center + wrap_z + ripple
                n = v_norm((s * 0.50, 0.12, -0.86 if not is_inner else 0.86))
                prow.append((wx, wy, wz))
                nrow.append(n)
                urow.append(atlas.uv_of(r_hair_c, tu, tv))
            pts_g.append(prow); n_g.append(nrow); uv_g.append(urow)
        rig.add_grid("hair_back", pts_g, uv_g, norms_grid=n_g, flip_winding=(not is_inner))

    # --- BONE 5: RED-ORANGE RUFFLED BLOUSE TORSO (`torso`) ---
    torso_prof = [
        (0.585 * H, 0.048 * H, 0.044 * H, 0.0),
        (0.555 * H, 0.080 * H, 0.064 * H, 0.0),
        (0.500 * H, 0.084 * H, 0.068 * H, 0.005 * H),
        (0.445 * H, 0.076 * H, 0.064 * H, 0.0),
        (0.415 * H, 0.074 * H, 0.062 * H, 0.0),
    ]
    rig.lathe(
        "torso", torso_prof,
        lambda th, ty, wp, n: atlas.uv_of(r_blouse, (th + math.pi) / (2 * math.pi), ty),
        segs=22, cap_top=True, cap_bot=True
    )

    # --- BONE 6: FLARED PLEATED STARRY DARK-BROWN SKIRT (`skirt`) ---
    skirt_prof = [
        (0.432 * H, 0.078 * H, 0.068 * H, 0.0),
        (0.395 * H, 0.108 * H, 0.095 * H, 0.0),
        (0.340 * H, 0.144 * H, 0.128 * H, -0.005 * H),
        (0.275 * H, 0.172 * H, 0.152 * H, -0.008 * H),
        (0.220 * H, 0.186 * H, 0.164 * H, -0.010 * H),
        (0.196 * H, 0.178 * H, 0.156 * H, -0.010 * H),
    ]
    rig.lathe(
        "skirt", skirt_prof,
        lambda th, ty, wp, n: atlas.uv_of(r_skirt, (th + math.pi) / (2 * math.pi), ty),
        segs=30, pleat_amp=0.068, pleat_freq=12, cap_top=True, cap_bot=True
    )

    # --- BONE 7 & 8: REAL SEPARATED PUFFED-SLEEVE ARMS + HANDS (`arm_l`, `arm_r`) ---
    # Left arm (-X): hangs gracefully outward outside skirt & hair, open peach hand clearly visible!
    rig.loft_tube(
        "arm_l",
        [
            (-0.080 * H, 0.528 * H, 0.005 * H),
            (-0.118 * H, 0.488 * H, 0.015 * H),
            (-0.146 * H, 0.438 * H, 0.030 * H),
            (-0.168 * H, 0.395 * H, 0.042 * H),
            (-0.180 * H, 0.378 * H, 0.048 * H),
            (-0.198 * H, 0.352 * H, 0.055 * H),
        ],
        [0.032 * H, 0.042 * H, 0.044 * H, 0.028 * H, 0.022 * H, 0.025 * H],
        lambda th, t, wp, n: atlas.uv_of(r_sleeve, (th / (2 * math.pi)) % 1.0, t),
        segs=14, cap0=True, cap1=True
    )
    # Right arm (+X): reaches outward & forward and firmly grips the wooden broomstick!
    rig.loft_tube(
        "arm_r",
        [
            (0.080 * H, 0.528 * H, 0.005 * H),
            (0.120 * H, 0.486 * H, 0.028 * H),
            (0.156 * H, 0.440 * H, 0.068 * H),
            (0.182 * H, 0.418 * H, 0.102 * H),
            (0.196 * H, 0.415 * H, 0.120 * H),
            (0.212 * H, 0.415 * H, 0.136 * H),
        ],
        [0.032 * H, 0.042 * H, 0.044 * H, 0.028 * H, 0.022 * H, 0.028 * H],
        lambda th, t, wp, n: atlas.uv_of(r_sleeve, (th / (2 * math.pi)) % 1.0, t),
        segs=14, cap0=True, cap1=True
    )

    # --- BONE 9: WITCH'S MARIGOLD FLOWER BROOM (`broom`, parented to `arm_r` hand!) ---
    # Slender wooden broomstick passing cleanly through right hand (exact angle from dz13n3.jpg!)
    rig.loft_tube(
        "broom",
        [
            (0.226 * H, 0.688 * H, 0.145 * H),
            (0.214 * H, 0.535 * H, 0.138 * H),
            (0.205 * H, 0.415 * H, 0.130 * H),
            (0.196 * H, 0.225 * H, 0.122 * H),
            (0.194 * H, 0.165 * H, 0.120 * H),
        ],
        [0.011 * H, 0.012 * H, 0.013 * H, 0.015 * H, 0.028 * H],
        lambda th, t, wp, n: atlas.uv_of(r_wood, (th / (2 * math.pi)) % 1.0, t),
        segs=10, cap0=True, cap1=True
    )
    # Lush textured orange marigold flower cluster head at bottom of broom!
    def marigold_deform(theta, phi, wp):
        x, y, z = wp
        bump = 1.0 + 0.09 * math.sin(theta * 5.0 + phi * 4.0) * math.cos(phi * 5.0 - theta * 3.0)
        cx, cy, cz = 0.192 * H, 0.088 * H, 0.120 * H
        return (cx + (x - cx) * bump, cy + (y - cy) * bump, cz + (z - cz) * bump)

    rig.ellipsoid(
        "broom", (0.192 * H, 0.088 * H, 0.120 * H), (0.082 * H, 0.086 * H, 0.082 * H),
        lambda th, ph, wp, n: atlas.uv_of(
            r_broom,
            clamp(0.5 + 0.46 * math.sin(ph) * math.sin(th), 0.0, 1.0),
            clamp(ph / math.pi, 0.0, 1.0)
        ),
        segs_u=20, segs_v=14, deform_fn=marigold_deform
    )

    # --- BONE 10 & 11: SLENDER LEGS + LACED FLOWER ANKLE BOOTS (`leg_l`, `leg_r`) ---
    for bone, side in [("leg_l", -1.0), ("leg_r", 1.0)]:
        lx = side * 0.044 * H
        leg_prof = [
            (0.228 * H, 0.032 * H, 0.032 * H, 0.0),
            (0.155 * H, 0.029 * H, 0.029 * H, 0.0),
            (0.098 * H, 0.028 * H, 0.028 * H, 0.0),
            (0.092 * H, 0.033 * H, 0.034 * H, 0.002 * H),
            (0.045 * H, 0.034 * H, 0.044 * H, 0.010 * H),
            (0.016 * H, 0.036 * H, 0.052 * H, 0.016 * H),
            (0.000 * H, 0.032 * H, 0.048 * H, 0.014 * H),
        ]
        rig.lathe(
            bone, leg_prof,
            lambda th, ty, wp, n: atlas.uv_of(r_leg, (th + math.pi) / (2 * math.pi), ty),
            center_xz=(lx, 0.0), segs=16, cap_top=True, cap_bot=True
        )

    # --- BONE 12: BIG FLUFFY ORANGE & WHITE FOX TAIL (`tail`) ---
    rig.loft_tube(
        "tail",
        [
            (0.000 * H,  0.245 * H, -0.105 * H),
            (-0.045 * H, 0.215 * H, -0.185 * H),
            (-0.115 * H, 0.165 * H, -0.235 * H),
            (-0.188 * H, 0.148 * H, -0.205 * H),
            (-0.238 * H, 0.182 * H, -0.130 * H),
            (-0.260 * H, 0.232 * H, -0.075 * H),
        ],
        [
            (0.036 * H, 0.034 * H),
            (0.068 * H, 0.064 * H),
            (0.082 * H, 0.076 * H),
            (0.074 * H, 0.068 * H),
            (0.044 * H, 0.040 * H),
            (0.010 * H, 0.010 * H),
        ],
        lambda th, t, wp, n: atlas.uv_of(r_tail, (th / (2 * math.pi)) % 1.0, t),
        segs=14, cap0=True, cap1=True
    )

    out_path = rig.export(OUT_DIR, atlas.img)
    return out_path


if __name__ == "__main__":
    build_fox_witch()
