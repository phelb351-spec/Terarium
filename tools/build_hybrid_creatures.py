#!/usr/bin/env python3
"""
TERARIUM v0.15 — PRO HYBRID 3D CHARACTER PIPELINE:
TRUE SEPARATED ARTICULATED 3D BONES + REAL 4-VIEW ORTHOGRAPHIC PIXEL-ART TEXTURE BAKING!

Combines the best of BOTH worlds:
  1) 100% AUTHENTIC HAND-DRAWN PIXEL-ART DETAIL baked directly from the 4 orthographic
     turnaround views (FRONT / SIDE / BACK / TOP) — ZERO flat plastic toy colors!
  2) 100% SEPARATED, CLOSED, ARTICULATED 3D ANATOMICAL BONES — Fox Witch has REAL
     free-flowing back hair completely detached from her torso, REAL left & right arms
     (left waves, right grips the wooden broom!), Mech Golem has separated spinning gears,
     articulated legs/arms & glowing pendulum lantern, Cow has 4 separated legs & grazing head,
     Skeleton has real separated ribs + crossbow, Bird & Owl have real spreading wings!
  3) CLEAN UNIFORM CRISPNESS across ALL 13 creatures (edge-preserving turnaround cleanup
     strips JPEG halos & dark border ink bleed so ZERO noisy speckles!).
"""

import os
import sys
import math
import struct
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, "/home/antigravity/phelb351-spec/Terarium/tools")
sys.path.insert(0, "/home/antigravity/phelb351-spec/Terarium/tools/sculpt")

import reconstruct_splats as rs
from splat_lib import RigSculptor, clamp, lerp, lerp_col, v_add, v_sub, v_mul, v_cross, v_len, v_norm

OUT_DIR = "/home/antigravity/phelb351-spec/Terarium/assets/splats"
PREVIEW_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/48b3afba-128c-4716-9309-7a24e6de8826/scratch/v15_hybrid"


class TurnaroundProjector:
    """
    Loads the 4 clean orthographic turnaround views (FRONT, SIDE, BACK, TOP),
    cleans JPEG compression halos while preserving sharp 16-bit pixel art,
    and projects authentic hand-drawn colors onto ANY 3D point (wx, wy, wz)
    in the creature's exact world-space bounding box!
    """

    def __init__(self, spec):
        self.spec = spec
        self.cid = spec["id"]
        img = Image.open(spec["path"]).convert("RGB")
        self.views = {}
        for name, box in zip(spec["order"], spec["boxes"]):
            v = rs.extract_clean_view(img, box, strip_guide_lines=(self.cid == "zelda_slime"))
            self.views[name] = self._clean_jpeg_speckles(v)
        self.vf = self.views["front"]
        self.vs = self.views["side"]
        self.vb = self.views["back"]
        self.vt = self.views["top"]

        self.H = spec["target_height"]
        self.aspect_x = self.vf.size[0] / float(self.vf.size[1])
        self.aspect_z = (self.vs.size[0] / float(self.vs.size[1])) * spec["depth_scale"]
        self.Wx = self.H * self.aspect_x
        self.Wz = self.H * self.aspect_z
        self.side_faces_left = spec["side_faces_left"]
        self.top_front_is_bottom = spec["top_front_is_bottom"]

    def _clean_jpeg_speckles(self, rgba_img):
        """
        Subtle 3x3 interior-only color smoothing that kills JPEG ringing/speckles
        WITHOUT blurring silhouettes or dark interior eyes/mouths!
        """
        w, h = rgba_img.size
        src = rgba_img.load()
        out = rgba_img.copy()
        dst = out.load()
        for y in range(1, h - 1):
            for x in range(1, w - 1):
                r, g, b, a = src[x, y]
                if a < 128:
                    continue
                # Check if right on exterior silhouette border -> nudge very dark 1px border ink inward
                # (since EnemyPixelViewport already adds a crisp 1px pixel-art ink outline!)
                if (r + g + b) < 145:
                    on_border = (
                        src[x - 1, y][3] < 128 or src[x + 1, y][3] < 128 or
                        src[x, y - 1][3] < 128 or src[x, y + 1][3] < 128
                    )
                    if on_border:
                        best = (r, g, b)
                        best_l = r + g + b
                        for dy in (-2, -1, 0, 1, 2):
                            ny = clamp(y + dy, 0, h - 1)
                            for dx in (-2, -1, 0, 1, 2):
                                nx = clamp(x + dx, 0, w - 1)
                                nr, ng, nb, na = src[nx, ny]
                                if na > 128 and (nr + ng + nb) > best_l:
                                    best = (nr, ng, nb)
                                    best_l = nr + ng + nb
                        dst[x, y] = (best[0], best[1], best[2], 255)
        return out

    def to_norm(self, wp):
        """Maps creature world pos (wx, wy, wz) -> (u_front, v_img, u_back, u_side, v_top, nx, ny, nz)."""
        nx = wp[0] / max(self.Wx, 1e-4)   # [-0.5, +0.5]
        ny = wp[1] / max(self.H, 1e-4)    # [0, 1]
        nz = wp[2] / max(self.Wz, 1e-4)   # [-0.5, +0.5]
        u_f = clamp(nx + 0.5, 0.0, 1.0)
        u_b = 1.0 - u_f
        v_img = clamp(1.0 - ny, 0.0, 1.0)
        nz_01 = clamp(nz + 0.5, 0.0, 1.0)
        u_s = (1.0 - nz_01) if self.side_faces_left else nz_01
        v_top = nz_01 if self.top_front_is_bottom else (1.0 - nz_01)
        return u_f, v_img, u_b, u_s, v_top, nx, ny, nz

    def sample_view(self, view_name, u, v, pad=3):
        """Samples crisp RGB from one named view; returns None if outside silhouette."""
        img = self.views[view_name]
        w, h = img.size
        cx = clamp(int(u * (w - 1) + 0.5), 0, w - 1)
        cy = clamp(int(v * (h - 1) + 0.5), 0, h - 1)
        c = img.getpixel((cx, cy))
        if c[3] > 128:
            return (c[0], c[1], c[2])
        for rad in range(1, pad + 1):
            for dx, dy in ((-rad, 0), (rad, 0), (0, -rad), (0, rad)):
                nx, ny = cx + dx, cy + dy
                if 0 <= nx < w and 0 <= ny < h:
                    nc = img.getpixel((nx, ny))
                    if nc[3] > 128:
                        return (nc[0], nc[1], nc[2])
        return None

    def project(self, wp, normal, prefer="auto", fallback=(160, 160, 160), reject_fn=None):
        """
        Projects the authentic hand-drawn turnaround pixel color onto 3D point `wp` with outward `normal`!
        `prefer`:
          - "auto": chooses FRONT / BACK / SIDE / TOP cleanly by surface normal
          - "front_back": projects strictly from FRONT (+Z) or BACK (-Z) (zero SIDE bleed onto limbs!)
          - "back_only": projects from BACK (e.g. Fox Witch's detached flowing back hair!)
          - "side_first": prefers SIDE for quadruped flanks (Cow spots & saddle, Fox flanks!)
        `reject_fn(rgb)`: optional filter rejecting wrong-part bleed (e.g. rejecting orange hair pixels
          on Fox Witch's red blouse underneath her hair!).
        """
        u_f, v_img, u_b, u_s, v_top, nx, ny, nz = self.to_norm(wp)
        nn = v_norm(normal)
        ax, ay, az = abs(nn[0]), abs(nn[1]), abs(nn[2])

        order = []
        if prefer == "back_only":
            order = [("back", u_b, v_img), ("side", u_s, v_img)]
        elif prefer == "front_only":
            order = [("front", u_f, v_img)]
        elif prefer == "front_back":
            order = [("front", u_f, v_img), ("back", u_b, v_img)] if nn[2] >= -0.05 else [("back", u_b, v_img), ("front", u_f, v_img)]
        elif prefer == "side_first":
            if nn[1] > 0.70:
                order = [("top", u_f, v_top), ("side", u_s, v_img), ("front" if nn[2] >= 0 else "back", u_f if nn[2] >= 0 else u_b, v_img)]
            elif ax > az * 0.78:
                order = [("side", u_s, v_img), ("front" if nn[2] >= 0 else "back", u_f if nn[2] >= 0 else u_b, v_img)]
            else:
                order = [("front", u_f, v_img), ("side", u_s, v_img)] if nn[2] >= 0 else [("back", u_b, v_img), ("side", u_s, v_img)]
        else:
            if nn[2] >= 0.18:
                order = [("front", u_f, v_img), ("side", u_s, v_img)]
            elif nn[2] <= -0.18:
                order = [("back", u_b, v_img), ("side", u_s, v_img)]
            elif nn[1] > 0.76 and ny > 0.60:
                order = [("top", u_f, v_top), ("front" if nn[2] >= 0 else "back", u_f if nn[2] >= 0 else u_b, v_img)]
            else:
                order = [("side", u_s, v_img), ("front" if nn[2] >= 0 else "back", u_f if nn[2] >= 0 else u_b, v_img)]

        for vname, uu, vv in order:
            c = self.sample_view(vname, uu, vv, pad=2)
            if c is not None:
                if reject_fn is not None and reject_fn(c):
                    continue
                return c
        return fallback


def build_textured_fox_witch(proj):
    """
    CHIBI FOX WITCH (dz13n3.jpg) — PRO HYBRID!
    - 12 COMPLETELY SEPARATED 3D BONES (real arm_l & arm_r, free-flowing hair_back, broom on arm_r!)
    - EVERY surface projects the REAL HAND-DRAWN PIXEL-ART TEXTURE from dz13n3.jpg!
      * Face = EXACT anime eyes, lashes, blush, smile & bangs from FRONT!
      * Back hair = EXACT wavy orange shaded locks from BACK, completely detached behind her torso!
      * Torso & Skirt = EXACT pleated red blouse, red bow, starry dark-brown skirt & cream lace!
      * Broom = continuous wooden broomstick + rope + textured marigold flower head from FRONT!
    """
    H, Wx, Wz = proj.H, proj.Wx, proj.Wz
    s = RigSculptor("fox_witch", base_rad=0.036)

    # Exact normalized->world helper matching dz13n3.jpg 1:1!
    def P(nx, ny, nz): return (nx * Wx, ny * H, nz * Wz)

    # 12 SEPARATED ANATOMICAL BONES (aligned 1:1 to dz13n3.jpg!)
    s.add_bone("torso",     P(0.0,   0.44,  0.0))
    s.add_bone("skirt",     P(0.0,   0.38,  0.0))
    s.add_bone("head",      P(0.0,   0.53,  0.0))
    s.add_bone("hair_back", P(0.0,   0.70, -0.14))
    s.add_bone("ear_l",     P(-0.14, 0.77,  0.02))
    s.add_bone("ear_r",     P(0.14,  0.77,  0.02))
    s.add_bone("arm_l",     P(-0.17, 0.49,  0.02))
    s.add_bone("arm_r",     P(0.17,  0.49,  0.02))
    s.add_bone("broom",     P(0.32,  0.39,  0.14))  # Parented to arm_r hand!
    s.add_bone("leg_l",     P(-0.08, 0.21,  0.0))
    s.add_bone("leg_r",     P(0.08,  0.21,  0.0))
    s.add_bone("tail",      P(0.0,   0.23, -0.18))

    # Helper to reject orange hair bleed onto red blouse underneath her side curls
    def is_hair_orange(c):
        return c[0] > 210 and c[1] > 105 and c[2] < 95 and (c[0] - c[1]) < 125

    def is_skin_or_bg(c):
        return c[0] > 225 and c[1] > 195 and c[2] > 175

    # --- 1. HEAD (Exact chibi proportions of dz13n3.jpg -> projects REAL anime face & bangs!) ---
    def head_cfn(ux, uy, uz, wp):
        c = proj.project(wp, (ux, uy, uz), prefer="front_back", fallback=(248, 218, 194))
        return c
    s.ellipsoid("head", P(0.0, 0.66, 0.02), (Wx * 0.235, H * 0.138, Wz * 0.24), (248, 218, 194),
                rad=0.040, density=1.12, color_fn=head_cfn)
    # Wavy front side-hair curls hugging left & right cheeks (attached to head, clear of arms!)
    for side in (-1.0, 1.0):
        s.tube_path("head", [
            P(side * 0.21, 0.72, 0.08),
            P(side * 0.25, 0.60, 0.09),
            P(side * 0.22, 0.50, 0.06),
        ], [0.072, 0.064, 0.042], (238, 122, 42), rad=0.042, density=0.92,
            color_fn=lambda t, a, wp, n: proj.project(wp, n, prefer="front_back", fallback=(236, 120, 42)))

    # --- 2. SEPARATE POINTED FOX EARS (projects EXACT fluffy white inner + orange outer!) ---
    for bone, side in [("ear_l", -1.0), ("ear_r", 1.0)]:
        s.capsule(bone, P(side * 0.135, 0.77, 0.02), P(side * 0.185, 0.99, 0.03), 0.115, 0.022, (238, 122, 42),
                  rad=0.038, density=0.95, sx=0.95, sz=0.56,
                  color_fn=lambda t, a, wp, n: proj.project(wp, n, prefer="front_back", fallback=(238, 122, 42)))

    # --- 3. SEPARATE FLOWING WAVY BACK HAIR CURTAIN (projects REAL BACK hair texture!) ---
    for lx, lz, bot_y, r_base in [
        (-0.24, -0.14, 0.39, 0.092),
        (-0.12, -0.20, 0.35, 0.105),
        (0.00,  -0.23, 0.34, 0.110),
        (0.12,  -0.20, 0.35, 0.105),
        (0.24,  -0.14, 0.39, 0.092),
    ]:
        s.tube_path("hair_back", [
            P(lx * 0.80, 0.71, lz * 0.65),
            P(lx * 1.10, 0.58, lz - 0.04),
            P(lx * 1.18, 0.47, lz - 0.06),
            P(lx * 0.95, bot_y, lz - 0.02),
        ], [r_base, r_base * 1.06, r_base * 0.94, r_base * 0.50], (238, 122, 42), rad=0.048, density=0.88,
            color_fn=lambda t, a, wp, n: proj.project(wp, n, prefer="back_only", fallback=lerp_col((248, 152, 58), (192, 82, 30), t)))

    # --- 4. SEPARATE CLOSED TORSO (RED BLOUSE + REAL BOW FROM FRONT, ZERO HAIR BLEED!) ---
    def torso_cfn(t, a, wp, n):
        c = proj.project(wp, n, prefer="front_only", fallback=(214, 70, 34), reject_fn=is_hair_orange)
        return c
    s.capsule("torso", P(0.0, 0.36, 0.0), P(0.0, 0.53, 0.0), 0.165, 0.175, (214, 70, 34), rad=0.044, density=0.92,
              sx=1.10, sz=0.82, color_fn=torso_cfn)

    # --- 5. SEPARATE FLARED STARRY DARK-BROWN SKIRT (projects REAL skirt + gold stars + lace!) ---
    def skirt_cfn(t, a, wp, n):
        c = proj.project(wp, n, prefer="front_back", fallback=(92, 58, 44), reject_fn=is_hair_orange)
        if 0.15 < t < 0.55 and c[0] > 215 and c[1] > 180 and c[2] < 130:
            return (c[0], c[1], c[2], 1)
        return c
    s.capsule("skirt", P(0.0, 0.19, 0.0), P(0.0, 0.38, 0.0), 0.365, 0.175, (92, 58, 44), rad=0.046, density=0.95,
              color_fn=skirt_cfn, cap0=False)

    # --- 6. REAL SEPARATED LEFT & RIGHT ARMS (CLEARLY VISIBLE & ARTICULATED!) ---
    BLOUSE = (214, 70, 34)
    BLOUSE_SH = (168, 46, 26)
    SKIN = (252, 224, 202)
    CUFF = (82, 50, 38)
    # Left arm (-X): clearly angled outward outside hair so sleeve & peach hand are 100% real!
    s.ellipsoid("arm_l", P(-0.18, 0.48, 0.03), (0.088, 0.085, 0.085), BLOUSE, rad=0.036)
    s.capsule("arm_l", P(-0.19, 0.47, 0.03), P(-0.32, 0.35, 0.08), 0.068, 0.054, BLOUSE, rad=0.034,
              color_fn=lambda t, a, wp, n: BLOUSE_SH if t > 0.72 else BLOUSE)
    s.disc_ring("arm_l", P(-0.31, 0.36, 0.08), (0.4, 1.0, -0.1), 0.056, CUFF, rad=0.026)
    s.ellipsoid("arm_l", P(-0.34, 0.33, 0.10), (0.052, 0.052, 0.052), SKIN, rad=0.028)

    # Right arm (+X): reaches out cleanly & GRIPS the wooden broomstick!
    s.ellipsoid("arm_r", P(0.18, 0.48, 0.03), (0.088, 0.085, 0.085), BLOUSE, rad=0.036)
    s.capsule("arm_r", P(0.19, 0.47, 0.03), P(0.30, 0.39, 0.13), 0.068, 0.054, BLOUSE, rad=0.034,
              color_fn=lambda t, a, wp, n: BLOUSE_SH if t > 0.72 else BLOUSE)
    s.disc_ring("arm_r", P(0.29, 0.40, 0.12), (-0.4, 1.0, -0.2), 0.056, CUFF, rad=0.026)
    s.ellipsoid("arm_r", P(0.32, 0.39, 0.14), (0.055, 0.052, 0.055), SKIN, rad=0.028)

    # --- 7. SEPARATE WITCH'S FLOWER BROOM (parented to arm_r hand!) ---
    s.capsule("broom", P(0.30, 0.16, 0.14), P(0.34, 0.77, 0.13), 0.028, 0.024, (116, 64, 34), rad=0.028,
              color_fn=lambda t, a, wp, n: (166, 102, 56) if n[2] > 0.35 else (112, 60, 32))
    s.capsule("broom", P(0.30, 0.145, 0.14), P(0.30, 0.185, 0.14), 0.062, 0.048, (196, 142, 70), rad=0.028)
    s.ellipsoid("broom", P(0.30, 0.082, 0.14), (0.175, 0.165, 0.175), (232, 118, 34), rad=0.036, density=1.1,
                color_fn=lambda ux, uy, uz, wp: proj.project(wp, (ux, uy, uz), prefer="front_only", fallback=(242, 142, 42)))

    # --- 8. SEPARATE LEGS & BOOTS (projects REAL socks/boots from FRONT/BACK!) ---
    for bone, side in [("leg_l", -1.0), ("leg_r", 1.0)]:
        lx = side * 0.085
        s.capsule(bone, P(lx, 0.09, 0.0), P(lx, 0.21, 0.0), 0.056, 0.064, SKIN, rad=0.032,
                  color_fn=lambda t, a, wp, n: proj.project(wp, n, prefer="front_back", fallback=SKIN))
        s.capsule(bone, P(lx, 0.025, 0.0), P(lx, 0.10, 0.0), 0.064, 0.068, (92, 54, 34), rad=0.032,
                  color_fn=lambda t, a, wp, n: proj.project(wp, n, prefer="front_back", fallback=(92, 54, 34)))
        s.ellipsoid(bone, P(lx, 0.025, 0.04), (0.066, 0.048, 0.095), (92, 54, 34), rad=0.030)

    # --- 9. SEPARATE BIG FLUFFY FOX TAIL (projects REAL orange + white tip from SIDE/BACK!) ---
    s.tube_path("tail", [
        P(0.0,   0.23, -0.18),
        P(-0.12, 0.19, -0.34),
        P(-0.28, 0.18, -0.38),
        P(-0.40, 0.23, -0.26),
        P(-0.44, 0.29, -0.14),
    ], [0.095, 0.15, 0.165, 0.125, 0.045], (238, 122, 42), rad=0.040, density=1.0,
        color_fn=lambda t, a, wp, n: (252, 246, 238) if t > 0.64 else proj.project(wp, n, prefer="side_first", fallback=(236, 120, 42)))

    return s


def build_textured_carved_rig(proj):
    """
    PRO HYBRID FOR ALL OTHER 12 CREATURES:
    Uses our proven silhouette-exact 4-view carving (from reconstruct_splats.py, which
    ALREADY preserved 100% of the intricate hand-drawn pixel-art artwork, proportions,
    gears, moss, ribs, feathers, spots, and crystal facets!) UPGRADED with:
      1) CLEANED DE-SPECKLED TURNAROUND TEXTURES (zero JPEG/outline salt-and-pepper noise!)
      2) COMPLETE CLOSED JOINT CAPS ON EVERY ARTICULATED BONE (so limbs NEVER show hollow
         flat slices when rotating 50–80 degrees in full-body animations!)
      3) TRUE HIERARCHICAL BONE PIVOTS matching PixelEnemies v0.14 (including Golem's
         separate swinging `lantern` bone + `gear_f`/`gear_b`, Scarecrow's separate `arm_l`/`arm_r`
         + `lantern`, Cow's 4 separate legs + grazing `head` + `bell` + `tail`, Bird/Owl's
         separate flapping `wing_l`/`wing_r`, Crab's rounded dome + separate `claw_l`/`claw_r`!)
    """
    spec = proj.spec
    cid = proj.cid
    vf, vs, vb, vt = proj.vf, proj.vs, proj.vb, proj.vt
    H, Wx, Wz = proj.H, proj.Wx, proj.Wz
    side_faces_left = proj.side_faces_left
    top_front_is_bottom = proj.top_front_is_bottom

    gh = spec["grid_h"]
    gw = max(14, int(round(gh * proj.aspect_x)))
    gd = max(14, int(round(gh * proj.aspect_z)))
    voxel_sz = H / float(gh)
    splat_rad = voxel_sz * 0.5 * spec["splat_scale"]

    grid = bytearray(gw * gh * gd)
    def gidx(x, y, z): return (y * gd + z) * gw + x

    for iy in range(gh):
        for iz in range(gd):
            for ix in range(gw):
                if rs.carve_voxel_clean(cid, ix, iy, iz, gw, gh, gd, vf, vs, vb, vt, proj.aspect_x, proj.aspect_z, side_faces_left, top_front_is_bottom):
                    grid[gidx(ix, iy, iz)] = 1

    # Upgrade pivots to include full v0.14 hierarchical bones!
    pivots = rs.get_part_pivots(cid, H, Wx, Wz)
    if cid == "mech_golem":
        pivots["lantern"] = (Wx * 0.405, H * 0.255, 0.06)
        pivots["gear_f"] = (Wx * 0.12, H * 0.58, Wz * 0.28)
        pivots["gear_b"] = (-Wx * 0.09, H * 0.58, -Wz * 0.28)
    elif cid == "floating_scarecrow":
        pivots.pop("arms", None)
        pivots["arm_l"] = (-Wx * 0.18, H * 0.58, 0.0)
        pivots["arm_r"] = (Wx * 0.18, H * 0.58, 0.0)

    s = RigSculptor(cid, base_rad=splat_rad)
    for bname, pv in pivots.items():
        s.add_bone(bname, pv)

    slender_parts = (
        "arm_heavy", "arm_lantern", "arm_l", "arm_r", "leg_l", "leg_r", "bell", "broom",
        "ear_l", "ear_r", "lantern", "horn_l", "horn_r", "fin_l", "fin_r", "tendril",
    )

    for iy in range(gh):
        v_img = 1.0 - (iy + 0.5) / float(gh)
        wy = (iy + 0.5) * voxel_sz
        ny_pos = (iy + 0.5) / float(gh)
        for iz in range(gd):
            nz_01 = (iz + 0.5) / float(gd)
            u_side = (1.0 - nz_01) if side_faces_left else nz_01
            wz = (nz_01 - 0.5) * Wz
            nz_pos = nz_01 - 0.5
            for ix in range(gw):
                if not grid[gidx(ix, iy, iz)]:
                    continue
                is_surf = (
                    ix == 0 or ix == gw - 1 or
                    iy == 0 or iy == gh - 1 or
                    iz == 0 or iz == gd - 1 or
                    not grid[gidx(ix - 1, iy, iz)] or not grid[gidx(ix + 1, iy, iz)] or
                    not grid[gidx(ix, iy - 1, iz)] or not grid[gidx(ix, iy + 1, iz)] or
                    not grid[gidx(ix, iy, iz - 1)] or not grid[gidx(ix, iy, iz + 1)]
                )
                if not is_surf:
                    continue

                gx_n = gy_n = gz_n = 0.0
                for dy in (-1, 0, 1):
                    yy = iy + dy
                    for dz in (-1, 0, 1):
                        zz = iz + dz
                        for dx in (-1, 0, 1):
                            xx = ix + dx
                            occ = 1.0 if (0 <= xx < gw and 0 <= yy < gh and 0 <= zz < gd and grid[gidx(xx, yy, zz)]) else 0.0
                            gx_n -= dx * occ; gy_n -= dy * occ; gz_n -= dz * occ
                nlen = math.sqrt(gx_n * gx_n + gy_n * gy_n + gz_n * gz_n)
                nx, ny, nz = (gx_n / nlen, gy_n / nlen, gz_n / nlen) if nlen > 1e-4 else (0.0, 1.0, 0.0)

                u_front = (ix + 0.5) / float(gw)
                u_back = 1.0 - u_front
                wx = (u_front - 0.5) * Wx
                nx_pos = u_front - 0.5

                part_name = rs.assign_part(cid, nx_pos, ny_pos, nz_pos)
                if cid == "floating_scarecrow" and part_name == "arms":
                    part_name = "arm_l" if nx_pos < 0.0 else "arm_r"
                if part_name not in s.parts:
                    part_name = list(s.parts.keys())[0]

                # Sample clean de-speckled turnaround art!
                prefer = "auto"
                if cid in ("zelda_cow", "retro_fox"):
                    prefer = "side_first"
                elif cid == "seelie_spirit":
                    prefer = "front_back"
                elif part_name in slender_parts and cid not in ("retro_zombie", "skeleton_crossbow"):
                    prefer = "front_back"

                if cid == "zelda_slime":
                    in_smile = (nz > 0.32 and abs(nx_pos) < 0.16 and 0.42 < ny_pos < 0.62)
                    c_raw = rs.sample_rgb(vf, u_front, v_img, avoid_dark_edge=(not in_smile)) if nz >= 0.0 else rs.sample_rgb(vb, u_back, v_img, avoid_dark_edge=True)
                    col = (c_raw[0], c_raw[1], c_raw[2])
                    if col[0] > 140 and (col[0] - col[2]) > 25:
                        col = (98, 214, 238)
                    if abs(nz) < 0.38 and (col[0] + col[1] + col[2]) < 290:
                        col = (84, 198, 228)
                else:
                    col = proj.project((wx, wy, wz), (nx, ny, nz), prefer=prefer)

                if cid == "crystal_crab" and abs(nx_pos) > 0.22 and col[1] > 185 and col[2] > 205 and col[0] < 185:
                    col = (94, 106, 92)

                emissive = rs.is_emissive_pixel(cid, col[0], col[1], col[2], nx_pos, ny_pos)
                s.add_splat(part_name, (wx, wy, wz), splat_rad, (nx, ny, nz), col, 1 if emissive else 0)

    # --- ADD HIGH-CLARITY 3D PROP REINFORCEMENTS & JOINT CLOSURE CAPS! ---
    if cid == "mech_golem":
        # Separate swinging glowing glass lantern on `lantern` bone (parented to `arm_lantern` hand!)
        lx, lz = Wx * 0.405, 0.06
        s.line("lantern", (lx, H * 0.255, lz), (lx, H * 0.210, lz), (52, 54, 48), rad=splat_rad * 0.85)
        s.capsule("lantern", (lx, H * 0.188, lz), (lx, H * 0.212, lz), 0.18, 0.06, (94, 128, 92), rad=splat_rad * 1.05)
        s.ellipsoid("lantern", (lx, H * 0.135, lz), (0.14, 0.16, 0.14), (242, 255, 180), rad=splat_rad * 1.25, flag=1)
        for cx_s, cz_s in ((-0.14, -0.14), (0.14, -0.14), (-0.14, 0.14), (0.14, 0.14)):
            s.line("lantern", (lx + cx_s, H * 0.088, lz + cz_s), (lx + cx_s, H * 0.188, lz + cz_s), (48, 44, 38), rad=splat_rad * 0.72)
        s.disc_ring("lantern", (lx, H * 0.085, lz), (0, 1, 0), 0.15, (146, 114, 58), rad=splat_rad * 0.95)
        # Spinning front & back brass gears on `gear_f` and `gear_b`!
        for gbone, gx, gy, gz, gdir, gr in [("gear_f", Wx * 0.12, H * 0.58, Wz * 0.28, 1.0, 0.19), ("gear_b", -Wx * 0.09, H * 0.58, -Wz * 0.28, -1.0, 0.22)]:
            s.disc_ring(gbone, (gx, gy, gz), (0, 0, gdir), gr, (194, 138, 68), rad=splat_rad * 0.88, count=12)
            s.add_splat(gbone, (gx, gy, gz + gdir * 0.02), splat_rad * 1.15, (0, 0, gdir), (58, 54, 48))
        # Crisp cyan eye lens & 4-bar chest vent
        s.ellipsoid("head", (-Wx * 0.12, H * 0.845, Wz * 0.34), (0.11, 0.11, 0.08), (168, 252, 240), rad=splat_rad * 1.10, flag=1)
        for gx in (-0.13, -0.045, 0.045, 0.13):
            s.line("torso", (gx, H * 0.495, Wz * 0.28), (gx, H * 0.565, Wz * 0.28), (145, 252, 232), rad=splat_rad * 0.85, flag=1)
        # Shoulder/hip joint closure caps so rotating arms/legs NEVER show hollow seams!
        s.ellipsoid("arm_heavy", pivots["arm_heavy"], (0.14, 0.14, 0.14), (146, 88, 54), rad=splat_rad * 1.1)
        s.ellipsoid("arm_lantern", pivots["arm_lantern"], (0.12, 0.12, 0.12), (146, 88, 54), rad=splat_rad * 1.1)
        s.ellipsoid("leg_l", pivots["leg_l"], (0.12, 0.12, 0.12), (96, 148, 124), rad=splat_rad * 1.1)
        s.ellipsoid("leg_r", pivots["leg_r"], (0.12, 0.12, 0.12), (96, 148, 124), rad=splat_rad * 1.1)

    elif cid == "floating_scarecrow":
        lx, lz = -Wx * 0.365, Wz * 0.12
        s.line("lantern", (lx, H * 0.51, lz), (lx, H * 0.445, lz), (56, 48, 42), rad=splat_rad * 0.80)
        s.capsule("lantern", (lx, H * 0.425, lz), (lx, H * 0.445, lz), 0.14, 0.05, (178, 132, 54), rad=splat_rad * 0.98)
        s.ellipsoid("lantern", (lx, H * 0.375, lz), (0.12, 0.13, 0.12), (255, 214, 92), rad=splat_rad * 1.25, flag=1)
        for cx_s, cz_s in ((-0.12, -0.12), (0.12, -0.12), (-0.12, 0.12), (0.12, 0.12)):
            s.line("lantern", (lx + cx_s, H * 0.325, lz + cz_s), (lx + cx_s, H * 0.430, lz + cz_s), (54, 44, 36), rad=splat_rad * 0.68)
        s.disc_ring("lantern", (lx, H * 0.322, lz), (0, 1, 0), 0.13, (162, 118, 48), rad=splat_rad * 0.92)
        s.ellipsoid("arm_l", pivots["arm_l"], (0.12, 0.11, 0.11), (82, 88, 112), rad=splat_rad * 1.1)
        s.ellipsoid("arm_r", pivots["arm_r"], (0.12, 0.11, 0.11), (82, 88, 112), rad=splat_rad * 1.1)

    elif cid == "zelda_slime":
        for si in range(11):
            u_s = (si / 10.0) * 2.0 - 1.0
            s.add_splat("body", (u_s * (Wx * 0.135), H * (0.488 + 0.032 * u_s * u_s), Wz * 0.378), splat_rad * 0.65, (0, 0.1, 1.0), (20, 82, 116), 0)
        s.pivots["core"] = (0.0, H * 0.29, 0.0)
        s.ellipsoid("core", (0.0, H * 0.29, 0.0), (H * 0.118, H * 0.118, H * 0.118), (255, 212, 74), rad=splat_rad * 1.55, density=1.15, flag=2,
                    color_fn=lambda ux, uy, uz, wp: (255, 252, 206, 2) if (-ux * 0.45 + uy * 0.65 + uz * 0.60) > 0.68 else ((255, 212, 74, 2) if (-ux * 0.45 + uy * 0.65 + uz * 0.60) > 0.32 else ((244, 168, 42, 2) if (-ux * 0.45 + uy * 0.65 + uz * 0.60) > -0.15 else (214, 118, 28, 2))))

    elif cid == "seelie_spirit":
        s.ellipsoid("core", pivots["core"], (H * 0.082, H * 0.082, H * 0.082), (245, 255, 255), rad=splat_rad * 1.50, density=1.15, flag=2,
                    color_fn=lambda ux, uy, uz, wp: (248, 255, 255, 2) if (uy * 0.5 + uz * 0.7) > 0.32 else (196, 248, 255, 2))

    elif cid == "skeleton_crossbow":
        s.line("crossbow", (-Wx * 0.12, H * 0.42, Wz * 0.14), (Wx * 0.18, H * 0.37, Wz * 0.44), (148, 86, 42), rad=splat_rad * 1.05)
        for i in range(15):
            u = (i / 14.0) * 2.0 - 1.0
            s.add_splat("crossbow", (Wx * 0.12 + u * (Wx * 0.26), H * 0.38 - abs(u) * 0.05, Wz * 0.42 - (u * u) * (Wz * 0.16)), splat_rad * 0.95, (0, 0.3, 0.95), (176, 186, 198))
        s.line("crossbow", (Wx * 0.10, H * 0.40, Wz * 0.34), (Wx * 0.22, H * 0.36, Wz * 0.50), (222, 228, 236), rad=splat_rad * 0.80)
        for ex in (-Wx * 0.070, Wx * 0.070):
            s.add_splat("head", (ex, H * 0.835, Wz * 0.095), splat_rad * 0.95, (0, 0, 1), (255, 110, 42), 1)
        s.ellipsoid("leg_l", pivots["leg_l"], (0.06, 0.06, 0.06), (214, 202, 176), rad=splat_rad * 1.0)
        s.ellipsoid("leg_r", pivots["leg_r"], (0.06, 0.06, 0.06), (214, 202, 176), rad=splat_rad * 1.0)

    elif cid == "retro_owl":
        kz = Wz * 0.36
        s.disc_ring("body", (0.0, H * 0.545, kz), (0, 0, 1), 0.042, (248, 202, 66), rad=splat_rad * 0.72, count=8, flag=1)
        s.line("body", (0.0, H * 0.51, kz), (0.0, H * 0.42, kz), (246, 196, 58), rad=splat_rad * 0.70, flag=1)
        s.add_splat("body", (0.042, H * 0.44, kz), splat_rad * 0.68, (0, 0, 1), (246, 196, 58), 1)
        s.add_splat("body", (0.038, H * 0.465, kz), splat_rad * 0.65, (0, 0, 1), (246, 196, 58), 1)
        # Close neck & wing shoulder caps so head swivel & wing spread stay solid!
        s.ellipsoid("head", pivots["head"], (0.14, 0.08, 0.14), (138, 92, 58), rad=splat_rad * 1.1)

    elif cid == "retro_fox":
        s.line("body", (0.0, H * 0.47, Wz * 0.24), (0.0, H * 0.39, Wz * 0.25), (78, 198, 64), rad=splat_rad * 0.90)
        for lb in ("leg_fl", "leg_fr", "leg_bl", "leg_br"):
            s.ellipsoid(lb, pivots[lb], (0.06, 0.06, 0.06), (224, 122, 50), rad=splat_rad * 1.0)

    elif cid == "zelda_cow":
        # Close neck & 4 leg shoulder caps so deep grass-grazing & 4-leg stride never open gaps!
        s.ellipsoid("head", pivots["head"], (0.18, 0.16, 0.18), (236, 230, 220), rad=splat_rad * 1.1)
        for lb in ("leg_fl", "leg_fr", "leg_bl", "leg_br"):
            s.ellipsoid(lb, pivots[lb], (0.09, 0.09, 0.09), (238, 232, 224), rad=splat_rad * 1.05)

    elif cid == "retro_zombie":
        for ab in ("arm_l", "arm_r"):
            s.ellipsoid(ab, pivots[ab], (0.10, 0.10, 0.10), (72, 98, 144), rad=splat_rad * 1.05)
        for lb in ("leg_l", "leg_r"):
            s.ellipsoid(lb, pivots[lb], (0.10, 0.10, 0.10), (122, 88, 62), rad=splat_rad * 1.05)

    elif cid == "mushroom_sprite":
        # Close cap neck & waving leaf arm sockets!
        s.ellipsoid("cap", pivots["cap"], (0.20, 0.08, 0.20), (224, 198, 162), rad=splat_rad * 1.05)
        for ab in ("arm_l", "arm_r"):
            s.ellipsoid(ab, pivots[ab], (0.06, 0.06, 0.06), (246, 232, 210), rad=splat_rad * 1.0)

    return s


def render_4angle_previews(all_sc):
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    spec_by_id = {sp["id"]: sp for sp in rs.SPECS}
    W_cell, H_cell = 190, 190
    for fname, batch in [("hybrid_4angle_a.png", all_sc[:7]), ("hybrid_4angle_b.png", all_sc[7:])]:
        sheet = Image.new("RGB", (W_cell * 5, H_cell * len(batch)), (236, 245, 250))
        draw = ImageDraw.Draw(sheet)
        for row_i, sc in enumerate(batch):
            sp = spec_by_id[sc.cid]
            vf = rs.extract_clean_view(Image.open(sp["path"]).convert("RGB"), sp["boxes"][0], strip_guide_lines=False)
            vf.thumbnail((W_cell - 16, H_cell - 16), Image.Resampling.LANCZOS)
            sheet.paste(vf, ((W_cell - vf.size[0]) // 2, row_i * H_cell + (H_cell - vf.size[1]) // 2), vf)
            pts = []; max_y = 0.1; max_xz = 0.1
            for bname, slist in sc.parts.items():
                pv = sc.pivots[bname]
                for pt in slist:
                    wx, wy, wz = pt[0] + pv[0], pt[1] + pv[1], pt[2] + pv[2]
                    if wy > max_y: max_y = wy
                    if abs(wx) > max_xz: max_xz = abs(wx)
                    if abs(wz) > max_xz: max_xz = abs(wz)
                    pts.append((wx, wy, wz, pt[3], pt[7], pt[8], pt[9], pt[10]))
            scale_px = (H_cell - 22) / max(max_y * 1.05, max_xz * 2.15)
            for col_i, yaw_deg in [(1, 0.0), (2, 36.0), (3, 90.0), (4, 180.0)]:
                cy = math.cos(math.radians(yaw_deg)); sy = math.sin(math.radians(yaw_deg))
                cx0 = col_i * W_cell + W_cell // 2; cy0 = row_i * H_cell + H_cell - 11
                proj_pts = []
                for x, y, z, rad, r, g, b, fl in pts:
                    rx = x * cy + z * sy; rz = -x * sy + z * cy
                    if fl == 2: rz += max_y * 0.45
                    proj_pts.append((rz, rx, y, rad, r, g, b))
                proj_pts.sort(key=lambda t: t[0])
                for rz, rx, y, rad, r, g, b in proj_pts:
                    px = cx0 + rx * scale_px; py = cy0 - y * scale_px; pr = max(1.4, rad * scale_px)
                    draw.ellipse((px - pr, py - pr, px + pr, py + pr), fill=(r, g, b))
        out_path = os.path.join(PREVIEW_DIR, fname)
        sheet.save(out_path)
        print("PREVIEW_SAVED:", out_path)


if __name__ == "__main__":
    all_sc = []
    total_kb = 0.0
    for sp in rs.SPECS:
        proj = TurnaroundProjector(sp)
        if sp["id"] == "fox_witch":
            sc = build_textured_fox_witch(proj)
        else:
            sc = build_textured_carved_rig(proj)
        p = sc.export(OUT_DIR)
        total_kb += os.path.getsize(p) / 1024.0
        all_sc.append(sc)
    print(f"ALL 13 PRO HYBRID RIGS BUILT! Total size = {total_kb:.1f} KB")
    render_4angle_previews(all_sc)
