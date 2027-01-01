#!/usr/bin/env python3
"""
Compile Gemini-generated professional hand-painted Hytale textures into:
  1. worldgen_v2/data/textures/hytale_layers_64.png (layers 40..46 at exact 32px/block = 2x2 in 64x64!)
  2. assets/textures/hytale_props_atlas.png (512x256 -> 4x2 grid of crisp 128x128 prop materials!)
  3. assets/textures/tools_3d_sheet.png (upgrade smooth 2012 gray gradient -> forged iron & oak!)
  4. QA 3x3 tiling preview sheet for visual inspection before Godot import!
"""
import os
from PIL import Image, ImageEnhance, ImageFilter

ART_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/eacb6097-1c73-40c4-b18d-3931d54c0e11"
DEMOGU_SHEET = os.path.join(ART_DIR, "hytale_demogu_blocks_sheet_1798819727079.jpg")
BUILD_SHEET = os.path.join(ART_DIR, "hytale_build_blocks_sheet_1798819731300.jpg")
PROPS_SHEET = os.path.join(ART_DIR, "hytale_props_materials_sheet_1798819729733.jpg")

STRIP_PATH = "/home/antigravity/phelb351-spec/Terarium/worldgen_v2/data/textures/hytale_layers_64.png"
PROPS_ATLAS_PATH = "/home/antigravity/phelb351-spec/Terarium/assets/textures/hytale_props_atlas.png"
TOOLS_SHEET_PATH = "/home/antigravity/phelb351-spec/Terarium/assets/textures/tools_3d_sheet.png"
QA_PREVIEW_PATH = os.path.join(ART_DIR, "scratch", "pro_textures_qa.png")

BASE_LAYERS = 40


def crop_quad(sheet: Image.Image, col: int, row: int, margin_frac: float = 0.025) -> Image.Image:
    w, h = sheet.size
    hw, hh = w // 2, h // 2
    x0 = col * hw
    y0 = row * hh
    mx = int(hw * margin_frac)
    my = int(hh * margin_frac)
    return sheet.crop((x0 + mx, y0 + my, x0 + hw - mx, y0 + hh - my)).convert("RGBA")


def make_seamless(tile: Image.Image, blend_frac: float = 0.14) -> Image.Image:
    """Wrap-offset crossfade along edges so any hand-painted texture tiles seamlessly across greedy meshes!"""
    w, h = tile.size
    # Shift by half width/height so original seams move to center, then blend center seam gently
    shifted = Image.new("RGBA", (w, h))
    hx, hy = w // 2, h // 2
    shifted.paste(tile.crop((hx, hy, w, h)), (0, 0))
    shifted.paste(tile.crop((0, hy, hx, h)), (w - hx, 0))
    shifted.paste(tile.crop((hx, 0, w, hy)), (0, h - hy))
    shifted.paste(tile.crop((0, 0, hx, hy)), (w - hx, h - hy))

    # Build smooth diamond/edge blend mask (keep 72% interior untouched, blend outer 14% smoothly!)
    mask = Image.new("L", (w, h), 0)
    mpx = mask.load()
    bx = max(2, int(w * blend_frac))
    by = max(2, int(h * blend_frac))
    for y in range(h):
        dy = min(y, h - 1 - y)
        wy = 1.0 - min(1.0, dy / float(by))
        for x in range(w):
            dx = min(x, w - 1 - x)
            wx = 1.0 - min(1.0, dx / float(bx))
            a = max(wx, wy)
            # Smoothstep
            a = a * a * (3.0 - 2.0 * a)
            mpx[x, y] = int(a * 255)
    return Image.composite(shifted, tile, mask)


def to_2x2_voxel_layer(tile: Image.Image, seamless: bool = True, crisp_sharp: float = 1.25, sat: float = 1.0, bri: float = 1.0, alternate_flip: bool = False) -> Image.Image:
    """
    Convert a high-res Gemini hand-painted tile into an authentic 32px/block Hytale 2x2-tiled 64x64 layer!
    chunk_mesher maps world_uv = world_coord * 0.5 -> 32px per 1.0 world block!
    """
    src = make_seamless(tile, 0.12) if seamless else tile.copy()
    if sat != 1.0:
        src = ImageEnhance.Color(src).enhance(sat)
    if bri != 1.0:
        src = ImageEnhance.Brightness(src).enhance(bri)
    # Downscale with LANCZOS -> crisp painterly 32x32 pixel-art clarity (no muddy blur!)
    sub = src.resize((32, 32), Image.LANCZOS)
    if crisp_sharp > 1.0:
        sub = ImageEnhance.Sharpness(sub).enhance(crisp_sharp)
    out = Image.new("RGBA", (64, 64), (0, 0, 0, 255))
    out.paste(sub, (0, 0))
    if alternate_flip:
        # Subtle organic variation across the 2x2 block cluster (breaks grid repetition on ores/rock!)
        out.paste(sub.transpose(Image.FLIP_LEFT_RIGHT), (32, 0))
        out.paste(sub.transpose(Image.FLIP_TOP_BOTTOM), (0, 32))
        out.paste(sub.transpose(Image.ROTATE_180), (32, 32))
    else:
        out.paste(sub, (32, 0))
        out.paste(sub, (0, 32))
        out.paste(sub, (32, 32))
    return out


def main():
    s_dem = Image.open(DEMOGU_SHEET).convert("RGBA")
    s_bld = Image.open(BUILD_SHEET).convert("RGBA")
    s_prp = Image.open(PROPS_SHEET).convert("RGBA")

    t_dem_ore   = crop_quad(s_dem, 0, 0, 0.025)
    t_dem_brick = crop_quad(s_dem, 1, 0, 0.025)
    t_dem_wall  = crop_quad(s_dem, 0, 1, 0.025)
    t_magma     = crop_quad(s_dem, 1, 1, 0.025)

    t_pillar    = crop_quad(s_bld, 0, 0, 0.025)
    t_cobble    = crop_quad(s_bld, 1, 0, 0.025)
    t_oak       = crop_quad(s_bld, 0, 1, 0.025)
    t_hearth    = crop_quad(s_bld, 1, 1, 0.025)

    t_iron      = crop_quad(s_prp, 0, 0, 0.025)
    t_walnut    = crop_quad(s_prp, 1, 0, 0.025)
    t_coals     = crop_quad(s_prp, 0, 1, 0.025)
    t_terracotta= crop_quad(s_prp, 1, 1, 0.025)

    # 1. UPDATE hytale_layers_64.png (layers 40..46 at TRUE 32px/block 2x2 scale!)
    strip = Image.open(STRIP_PATH).convert("RGBA")
    w = strip.width  # 64
    base_strip = strip.crop((0, 0, w, w * BASE_LAYERS))

    # Also upgrade LAVA (layer 21) with rich warm volcanic molten glow from our hand-painted coals/magma!
    lava_src = ImageEnhance.Brightness(ImageEnhance.Color(t_coals).enhance(1.25)).enhance(1.22)
    lava_layer = to_2x2_voxel_layer(lava_src, seamless=True, crisp_sharp=1.15, alternate_flip=True)
    base_strip.paste(lava_layer, (0, 21 * w))

    # Calm slight saturation on overly bright emerald grass layers (0, 1) so sunlit meadows are soothing Hytale sage-emerald!
    for gl in (0, 1):
        gt = base_strip.crop((0, gl * w, w, (gl + 1) * w))
        gt = ImageEnhance.Color(gt).enhance(0.84)
        gt = ImageEnhance.Brightness(gt).enhance(0.95)
        base_strip.paste(gt, (0, gl * w))

    extra_layers = [
        to_2x2_voxel_layer(t_dem_ore,   seamless=True,  crisp_sharp=1.35, sat=1.12, bri=1.08, alternate_flip=True),  # 40 ORE_DEMOGU
        to_2x2_voxel_layer(t_dem_brick, seamless=True,  crisp_sharp=1.30, sat=0.96, bri=1.14, alternate_flip=False), # 41 DEMOGU_BRICK
        to_2x2_voxel_layer(t_dem_wall,  seamless=True,  crisp_sharp=1.30, sat=0.96, bri=1.14, alternate_flip=True),  # 42 DEMOGU_WALL
        to_2x2_voxel_layer(t_magma,     seamless=True,  crisp_sharp=1.35, sat=1.10, bri=1.12, alternate_flip=True),  # 43 MAGMA_STONE
        to_2x2_voxel_layer(t_pillar,    seamless=False, crisp_sharp=1.35, sat=1.02, bri=1.14, alternate_flip=False), # 44 CITADEL_PILLAR
        to_2x2_voxel_layer(t_cobble,    seamless=True,  crisp_sharp=1.30, sat=0.96, bri=1.04, alternate_flip=False), # 45 COBBLESTONE_BRICK
        to_2x2_voxel_layer(t_oak,       seamless=True,  crisp_sharp=1.30, sat=0.95, bri=1.02, alternate_flip=False), # 46 OAK_PLANKS
    ]

    total = BASE_LAYERS + len(extra_layers)
    out_strip = Image.new("RGBA", (w, w * total), (0, 0, 0, 255))
    out_strip.paste(base_strip, (0, 0))
    for i, lay in enumerate(extra_layers):
        out_strip.paste(lay, (0, (BASE_LAYERS + i) * w))
    out_strip.save(STRIP_PATH)
    print(f"SAVED {STRIP_PATH}: {out_strip.size} ({total} layers)")

    # 2. BUILD DEDICATED 512x256 (4x2 of 128x128) HAND-PAINTED HYTALE PROP ATLAS!
    # Layout (col, row):
    #   (0,0) Hearth Kiln Stone Masonry   (1,0) Hammered Blacksmith Iron   (2,0) Honey Oak Planks     (3,0) Dark Walnut Timber
    #   (0,1) Glowing Hearth Coal Bed     (1,1) Terracotta & Brass Trim    (2,1) Carved Demogu Brick  (3,1) Olive-Grey Castle Stone
    atlas_tiles = [
        (0, 0, make_seamless(t_hearth, 0.10)),
        (1, 0, t_iron),
        (2, 0, make_seamless(t_oak, 0.08)),
        (3, 0, make_seamless(t_walnut, 0.08)),
        (0, 1, make_seamless(t_coals, 0.10)),
        (1, 1, t_terracotta),
        (2, 1, make_seamless(t_dem_brick, 0.08)),
        (3, 1, make_seamless(t_cobble, 0.10)),
    ]
    props_atlas = Image.new("RGBA", (512, 256), (0, 0, 0, 255))
    for col, row, src_t in atlas_tiles:
        im128 = ImageEnhance.Sharpness(src_t.resize((128, 128), Image.LANCZOS)).enhance(1.18)
        props_atlas.paste(im128, (col * 128, row * 128))
    props_atlas.save(PROPS_ATLAS_PATH)
    print(f"SAVED {PROPS_ATLAS_PATH}: {props_atlas.size}")

    # 3. UPGRADE tools_3d_sheet.png (kill the 2012 smooth-gray bevel gradient in quadrant (1,1)!)
    tools_img = Image.open(TOOLS_SHEET_PATH).convert("RGBA")
    tw = tools_img.width // 2
    oak_t = ImageEnhance.Sharpness(t_oak.resize((tw, tw), Image.LANCZOS)).enhance(1.15)
    iron_t = ImageEnhance.Sharpness(t_iron.resize((tw, tw), Image.LANCZOS)).enhance(1.15)
    # Keep (0,0) clean weapon blade steel slightly softened with subtle iron hammer grain!
    blade_orig = tools_img.crop((0, 0, tw, tw))
    iron_light = ImageEnhance.Brightness(iron_t).enhance(1.85)
    blade_mix = Image.blend(blade_orig, iron_light, 0.28)
    tools_img.paste(blade_mix, (0, 0))
    tools_img.paste(oak_t, (tw, 0))
    tools_img.paste(iron_t, (tw, tw))
    tools_img.save(TOOLS_SHEET_PATH)
    print(f"UPGRADED {TOOLS_SHEET_PATH}: {tools_img.size}")

    # 4. SAVE QA CONTACT SHEET (3x3 repeat of all 7 new voxel blocks + prop atlas!)
    os.makedirs(os.path.dirname(QA_PREVIEW_PATH), exist_ok=True)
    qa = Image.new("RGBA", (7 * 104 + 12, 380), (22, 24, 30, 255))
    for i, lay in enumerate(extra_layers):
        # Show 3x3 single-block (32px) repeat -> 96x96 per block!
        sub32 = lay.crop((0, 0, 32, 32))
        rep = Image.new("RGBA", (96, 96))
        for ry in range(3):
            for rx in range(3):
                rep.paste(sub32, (rx * 32, ry * 32))
        qa.paste(rep, (10 + i * 104, 10))
    qa.paste(props_atlas.resize((512, 256), Image.NEAREST), (10, 116))
    qa.save(QA_PREVIEW_PATH)
    print(f"SAVED QA PREVIEW: {QA_PREVIEW_PATH}")


if __name__ == "__main__":
    main()
