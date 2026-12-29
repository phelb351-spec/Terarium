#!/usr/bin/env python3
"""
TERARIUM v0.14 — HIGH-DETAIL ARTICULATED 3D SPLAT SCULPTS (PART A: CREATURES 1–7)
  1. fox_witch           (11 separated bones: torso, skirt, head, hair_back, ear_l/r, arm_l/r, broom, leg_l/r, tail!)
  2. mech_golem          (10 separated bones: torso, gear_f/b, head, bell, arm_heavy, arm_lantern, lantern, leg_l/r!)
  3. zelda_slime         (3 bones: glossy aqua body + smile, internal golden pearl core, bouncy tendril!)
  4. floating_scarecrow  (5 separated bones: cloak, head, arm_l, arm_r, pendulum lantern!)
  5. seelie_spirit       (7 separated bones: orb body, pearl core, horn_l/r, fin_l/r, comet tail!)
  6. zelda_cow           (8 separated bones: spotted body+saddle, horned head, swinging gold bell, tail, 4 legs!)
  7. retro_zombie        (6 separated bones: torso, head+headband, outstretched arm_l/r, leg_l/r!)
"""

import math
from splat_lib import RigSculptor, lerp, lerp_col, clamp


# =========================================================================
# 1. CHIBI FOX WITCH (dz13n3.jpg) — COMPLETELY SEPARATED HAIR, ARMS, BROOM, TAIL!
# =========================================================================
def sculpt_fox_witch():
    s = RigSculptor("fox_witch", base_rad=0.050)

    # Curated warm pixel-art palette sampled directly from dz13n3.jpg
    SKIN       = (252, 224, 202)
    BLUSH      = (244, 152, 138)
    HAIR_LIGHT = (252, 158, 62)
    HAIR_MID   = (236, 118, 38)
    HAIR_DARK  = (186, 76, 28)
    EAR_INNER  = (252, 240, 226)
    EAR_TIP    = (146, 56, 26)
    BLOUSE     = (216, 72, 34)
    BLOUSE_DK  = (164, 44, 26)
    BOW_COL    = (142, 28, 28)
    SKIRT_TOP  = (104, 68, 52)
    SKIRT_BOT  = (82, 50, 38)
    LACE       = (246, 232, 212)
    STAR_GOLD  = (255, 226, 116)
    BOOT_BRN   = (92, 54, 34)
    BOOT_CUFF  = (196, 112, 48)
    TAIL_WHITE = (252, 246, 238)
    WOOD_DARK  = (112, 62, 34)
    WOOD_LIGHT = (164, 98, 54)
    ROPE       = (198, 146, 72)
    FLOWER_YEL = (252, 178, 52)
    FLOWER_ORG = (224, 96, 28)

    # 12 FULLY ARTICULATED ANATOMICAL BONES!
    s.add_bone("torso",     (0.0, 0.88, 0.0))
    s.add_bone("skirt",     (0.0, 0.80, 0.0))
    s.add_bone("head",      (0.0, 1.18, 0.0))
    s.add_bone("hair_back", (0.0, 1.52, -0.18))
    s.add_bone("ear_l",     (-0.19, 1.72, 0.02))
    s.add_bone("ear_r",     (0.19, 1.72, 0.02))
    s.add_bone("arm_l",     (-0.22, 1.10, 0.04))
    s.add_bone("arm_r",     (0.22, 1.10, 0.04))
    s.add_bone("broom",     (0.38, 0.86, 0.16))  # Parented to arm_r hand in Godot!
    s.add_bone("leg_l",     (-0.11, 0.46, 0.0))
    s.add_bone("leg_r",     (0.11, 0.46, 0.0))
    s.add_bone("tail",      (0.0, 0.56, -0.22))

    # --- TORSO (Puffy red-orange witch blouse + collar + cute red bow) ---
    s.capsule("torso", (0.0, 0.78, 0.0), (0.0, 1.14, 0.0), 0.18, 0.19, BLOUSE, rad=0.052, density=0.90, sx=1.12, sz=0.86,
              color_fn=lambda t, a, wp, n: BLOUSE_DK if (t > 0.85 or abs(math.sin(a * 5.0)) > 0.88) else BLOUSE)
    s.disc_ring("torso", (0.0, 1.13, 0.02), (0, 1, 0), 0.15, SKIRT_BOT, rad=0.040)
    s.disc_ring("torso", (0.0, 0.80, 0.0), (0, 1, 0), 0.21, SKIRT_BOT, rad=0.040)
    s.paint_pixel_grid("torso", (0.0, 1.03, 0.18), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        ["R.R.R", "RRRRR", ".R.R.", "R...R"], {"R": BOW_COL}, px_size=0.032, rad=0.030, push_out=0.025)

    # --- FLARED DARK-BROWN STARRY SKIRT (separate swaying skirt bone!) ---
    def skirt_cfn(t, a, wp, n):
        if t < 0.11:
            return LACE
        ang_idx = int((a + math.pi) * 4.5)
        if 0.22 < t < 0.46 and (ang_idx % 3 == 0) and abs((t - 0.34) * 14.0 - ((ang_idx % 2) - 0.5)) < 0.38:
            return (STAR_GOLD[0], STAR_GOLD[1], STAR_GOLD[2], 1)
        return lerp_col(SKIRT_BOT, SKIRT_TOP, t)
    s.capsule("skirt", (0.0, 0.38, 0.0), (0.0, 0.80, 0.0), 0.40, 0.20, SKIRT_TOP, rad=0.052, density=0.92,
              color_fn=skirt_cfn, cap0=False, cap1=True)

    # --- HEAD (Round adorable chibi head + crisp pixel-art anime face + bangs!) ---
    s.ellipsoid("head", (0.0, 1.46, 0.02), (0.31, 0.30, 0.28), SKIN, rad=0.046, density=0.95)
    face_rows = [
        "DDD.....DDD",
        "DWD.....DWD",
        "DAD.....DAD",
        "DGD.....DGD",
        "PP...M...PP",
    ]
    face_pal = {
        "D": (52, 24, 18),
        "W": (255, 252, 245),
        "A": (236, 128, 34),
        "G": (255, 206, 68),
        "P": BLUSH,
        "M": (188, 92, 82),
    }
    s.paint_pixel_grid("head", (0.0, 1.41, 0.295), (1, 0, 0), (0, 1, 0), (0, 0, 1),
                       face_rows, face_pal, px_size=0.036, rad=0.032, curve_r=0.31, push_out=0.032)

    # Orange hair cap + fluffy sculpted bangs framing forehead (leaves face 100% open!)
    def hair_cap_cfn(ux, uy, uz, wp):
        if uz > 0.34 and uy < 0.34 and abs(ux) < 0.74:
            return None
        if uz > 0.32 and uy < 0.44 + 0.10 * math.sin(ux * 10.0) and abs(ux) < 0.70:
            return None
        return lerp_col(HAIR_DARK, HAIR_LIGHT, clamp(uy * 0.65 + 0.45, 0.0, 1.0))
    s.ellipsoid("head", (0.0, 1.50, -0.01), (0.355, 0.335, 0.335), HAIR_MID, rad=0.050, density=0.92, color_fn=hair_cap_cfn)

    # Framing wavy front side-hair curls hugging left & right cheeks (attached to head, clear of arms!)
    for side in (-1.0, 1.0):
        s.tube_path("head", [
            (side * 0.30, 1.54, 0.12),
            (side * 0.33, 1.34, 0.12),
            (side * 0.29, 1.18, 0.08),
        ], [0.085, 0.072, 0.048], HAIR_MID, rad=0.044, density=0.88,
            color_fn=lambda t, a, wp, n: lerp_col(HAIR_LIGHT, HAIR_DARK, t * 0.65))
    s.ellipsoid("head", (-0.28, 1.52, 0.24), (0.055, 0.055, 0.035), FLOWER_YEL, rad=0.032)
    s.add_splat("head", (-0.28, 1.52, 0.28), 0.026, (0, 0, 1), (255, 245, 190), 0)

    # --- SEPARATE FLOWING WAVY BACK HAIR CURTAIN (SWAYS FREELY BEHIND BACK!) ---
    for lock_x, lock_z, lock_len, lock_r in [
        (-0.27, -0.19, 0.70, 0.105),
        (-0.13, -0.25, 0.78, 0.115),
        (0.00,  -0.28, 0.82, 0.120),
        (0.13,  -0.25, 0.78, 0.115),
        (0.27,  -0.19, 0.70, 0.105),
    ]:
        s.tube_path("hair_back", [
            (lock_x * 0.85, 1.52, lock_z * 0.75),
            (lock_x * 1.12, 1.24, lock_z - 0.05),
            (lock_x * 1.22, 1.00, lock_z - 0.09),
            (lock_x * 1.02, 1.52 - lock_len, lock_z - 0.04),
        ], [lock_r, lock_r * 1.05, lock_r * 0.92, lock_r * 0.52], HAIR_MID, rad=0.050, density=0.85,
            color_fn=lambda t, a, wp, n: lerp_col(HAIR_LIGHT, HAIR_DARK, t * 0.75))

    # --- SEPARATE POINTED FOX EARS ---
    for bone, side in [("ear_l", -1.0), ("ear_r", 1.0)]:
        def ear_cfn(t, a, wp, n, _side=side):
            if t > 0.78: return EAR_TIP
            if n[2] > 0.45 and 0.12 < t < 0.72: return EAR_INNER
            return lerp_col(HAIR_LIGHT, HAIR_MID, t)
        s.capsule(bone, (side * 0.19, 1.72, 0.02), (side * 0.24, 2.28, 0.04), 0.135, 0.025, HAIR_MID,
                  rad=0.042, density=0.90, sx=0.95, sz=0.58, color_fn=ear_cfn)

    # --- SEPARATE ARTICULATED LEFT & RIGHT ARMS (CLEARLY VISIBLE OUTSIDE HAIR!) ---
    # Left arm (-X): clearly angled outward so red sleeve & cute peach hand are 100% visible!
    s.ellipsoid("arm_l", (-0.25, 1.08, 0.04), (0.095, 0.090, 0.090), BLOUSE, rad=0.042, density=0.9)
    s.capsule("arm_l", (-0.26, 1.06, 0.04), (-0.43, 0.80, 0.10), 0.072, 0.058, BLOUSE, rad=0.040, density=0.9)
    s.disc_ring("arm_l", (-0.42, 0.81, 0.10), (0.4, 1.0, -0.1), 0.062, SKIRT_BOT, rad=0.032)
    s.ellipsoid("arm_l", (-0.46, 0.75, 0.12), (0.058, 0.058, 0.058), SKIN, rad=0.034)

    # Right arm (+X): clearly reaches out & grips the wooden broomstick!
    s.ellipsoid("arm_r", (0.25, 1.08, 0.04), (0.095, 0.090, 0.090), BLOUSE, rad=0.042, density=0.9)
    s.capsule("arm_r", (0.26, 1.06, 0.04), (0.37, 0.86, 0.15), 0.072, 0.058, BLOUSE, rad=0.040, density=0.9)
    s.disc_ring("arm_r", (0.36, 0.87, 0.14), (-0.4, 1.0, -0.2), 0.062, SKIRT_BOT, rad=0.032)
    s.ellipsoid("arm_r", (0.38, 0.85, 0.16), (0.060, 0.058, 0.060), SKIN, rad=0.034)

    # --- SEPARATE WITCH'S FLOWER BROOM (held cleanly in right hand!) ---
    s.capsule("broom", (0.37, 0.34, 0.16), (0.41, 1.84, 0.15), 0.032, 0.028, WOOD_DARK, rad=0.034, density=0.92,
              color_fn=lambda t, a, wp, n: WOOD_LIGHT if n[2] > 0.35 else WOOD_DARK)
    s.capsule("broom", (0.37, 0.31, 0.16), (0.37, 0.40, 0.16), 0.070, 0.054, ROPE, rad=0.034)
    def flower_cfn(ux, uy, uz, wp):
        pat = math.sin(ux * 16.0) * math.cos(uy * 16.0) * math.sin(uz * 16.0)
        return FLOWER_YEL if pat > -0.05 else FLOWER_ORG
    s.ellipsoid("broom", (0.37, 0.18, 0.16), (0.19, 0.18, 0.19), FLOWER_ORG, rad=0.044, density=1.0, color_fn=flower_cfn)

    # --- SEPARATE ARTICULATED LEGS & CUFFED BROWN BOOTS ---
    for bone, side in [("leg_l", -1.0), ("leg_r", 1.0)]:
        lx = side * 0.115
        s.capsule(bone, (lx, 0.22, 0.0), (lx, 0.48, 0.0), 0.062, 0.072, SKIN, rad=0.040, density=0.9)
        s.capsule(bone, (lx, 0.06, 0.0), (lx, 0.23, 0.0), 0.070, 0.074, BOOT_BRN, rad=0.040, density=0.9,
                  color_fn=lambda t, a, wp, n: BOOT_CUFF if t > 0.76 else BOOT_BRN)
        s.ellipsoid(bone, (lx, 0.055, 0.045), (0.072, 0.055, 0.105), BOOT_BRN, rad=0.038, density=0.9)

    # --- SEPARATE BIG FLUFFY FOX TAIL ---
    s.tube_path("tail", [
        (0.0,   0.56, -0.22),
        (-0.14, 0.46, -0.44),
        (-0.34, 0.44, -0.52),
        (-0.50, 0.56, -0.40),
        (-0.56, 0.68, -0.26),
    ], [0.11, 0.17, 0.19, 0.14, 0.05], HAIR_MID, rad=0.050, density=0.92,
        color_fn=lambda t, a, wp, n: TAIL_WHITE if t > 0.62 else lerp_col(HAIR_DARK, HAIR_LIGHT, t))

    return s


# =========================================================================
# 2. ANCIENT MECHANICAL GOLEM (loexo0.jpg) — 10 ARTICULATED BONES + GLOWING LANTERN!
# =========================================================================
def sculpt_mech_golem():
    s = RigSculptor("mech_golem", base_rad=0.080)

    VERDIGRIS  = (96, 148, 124)
    VERD_DK    = (62, 98, 86)
    RUST       = (146, 88, 54)
    BRASS      = (194, 138, 68)
    IRON_DK    = (64, 62, 58)
    MOSS       = (82, 166, 62)
    MOSS_LT    = (124, 198, 76)
    FLOWER     = (248, 214, 58)
    CYAN_GLOW  = (112, 248, 228)
    LANT_GLOW  = (242, 255, 178)
    NEST       = (118, 82, 46)

    s.add_bone("torso",       (0.0, 2.20, 0.0))
    s.add_bone("gear_f",      (0.30, 2.40, 0.68))
    s.add_bone("gear_b",      (-0.24, 2.38, -0.68))
    s.add_bone("head",        (-0.22, 2.92, 0.22))
    s.add_bone("bell",        (0.56, 3.24, -0.04))
    s.add_bone("arm_heavy",   (-0.84, 2.60, 0.04))
    s.add_bone("arm_lantern", (0.82, 2.60, 0.02))
    s.add_bone("lantern",     (1.04, 1.06, 0.14))  # Parented to arm_lantern hand!
    s.add_bone("leg_l",       (-0.40, 1.32, 0.0))
    s.add_bone("leg_r",       (0.40, 1.32, 0.0))

    # --- ROUND BOILER TORSO (verdigris, rust rivets, moss blanket, flowers, chimney, glowing vent!) ---
    def boiler_cfn(ux, uy, uz, wp):
        if uy > 0.56 + 0.12 * math.sin(ux * 6.0):
            return MOSS_LT if uy > 0.76 else MOSS
        if abs(uy) < 0.06 or abs(ux) < 0.05:
            return BRASS
        if (ux * 0.7 - uy * 0.6 + uz * 0.3) > 0.36:
            return RUST
        if (-ux * 0.6 - uy * 0.5 - uz * 0.4) > 0.32:
            return RUST
        return VERDIGRIS if uy > -0.2 else VERD_DK
    s.ellipsoid("torso", (0.0, 2.26, 0.0), (0.72, 0.78, 0.68), VERDIGRIS, rad=0.084, density=0.88, color_fn=boiler_cfn)

    for fx, fy, fz in [(0.16, 3.04, 0.06), (-0.06, 3.02, -0.10), (0.78, 2.94, 0.08), (-0.78, 2.94, 0.08)]:
        s.ellipsoid("torso", (fx, fy, fz), (0.07, 0.06, 0.07), FLOWER, rad=0.052)

    s.capsule("torso", (0.0, 1.24, 0.0), (0.0, 1.54, 0.0), 0.28, 0.32, IRON_DK, rad=0.072, density=0.85,
              color_fn=lambda t, a, wp, n: BRASS if int(t * 6) % 2 == 0 else IRON_DK)
    s.ellipsoid("torso", (0.0, 1.24, 0.0), (0.44, 0.20, 0.30), VERDIGRIS, rad=0.072, density=0.85)

    # Glowing 4-bar cyan chest vent grille on +Z front!
    s.box("torso", (0.0, 1.92, 0.64), (0.26, 0.19, 0.05), IRON_DK, rad=0.054, density=0.85)
    for gx in (-0.16, -0.055, 0.055, 0.16):
        s.line("torso", (gx, 1.79, 0.71), (gx, 2.05, 0.71), CYAN_GLOW, rad=0.044, flag=1)

    for side in (-1.0, 1.0):
        s.ellipsoid("torso", (side * 0.78, 2.70, 0.02), (0.30, 0.22, 0.30), RUST, rad=0.072, density=0.85,
                    color_fn=lambda ux, uy, uz, wp: MOSS if uy > 0.32 else (BRASS if uy < -0.35 else RUST))

    s.capsule("torso", (0.34, 2.86, -0.18), (0.42, 3.50, -0.24), 0.11, 0.14, RUST, rad=0.064, density=0.85)
    s.capsule("torso", (0.42, 3.42, -0.16), (0.56, 3.34, -0.04), 0.04, 0.04, IRON_DK, rad=0.044)
    s.capsule("torso", (-0.16, 1.98, -0.70), (-0.16, 2.64, -0.70), 0.16, 0.16, BRASS, rad=0.066, density=0.85)

    # --- SPINNING FRONT & BACK BRASS CLOCKWORK GEARS ---
    for bone, gx, gy, gz, gdir, gr in [("gear_f", 0.30, 2.40, 0.68, 1.0, 0.21), ("gear_b", -0.24, 2.38, -0.68, -1.0, 0.24)]:
        s.disc_ring(bone, (gx, gy, gz), (0, 0, gdir), gr, BRASS, rad=0.046, count=12)
        for ti in range(8):
            a = (ti / 8.0) * math.tau
            s.add_splat(bone, (gx + math.cos(a) * (gr + 0.05), gy + math.sin(a) * (gr + 0.05), gz), 0.044, (0, 0, gdir), BRASS)
        s.add_splat(bone, (gx, gy, gz + gdir * 0.02), 0.065, (0, 0, gdir), IRON_DK)

    # --- LANTERN-TURRET HEAD + GLOWING CYAN EYE + WIDE ROOF + BIRD NEST! ---
    s.capsule("head", (-0.22, 2.84, 0.06), (-0.22, 3.16, 0.26), 0.12, 0.11, IRON_DK, rad=0.062, density=0.85)
    s.box("head", (-0.22, 3.36, 0.30), (0.20, 0.22, 0.20), BRASS, rad=0.064, density=0.85)
    s.ellipsoid("head", (-0.22, 3.36, 0.52), (0.14, 0.14, 0.06), CYAN_GLOW, rad=0.048, flag=1)
    s.capsule("head", (-0.22, 3.58, 0.30), (-0.22, 3.76, 0.30), 0.36, 0.11, VERDIGRIS, rad=0.064, density=0.85)
    s.disc_ring("head", (-0.22, 3.80, 0.30), (0, 1, 0), 0.15, NEST, rad=0.050, count=10)
    s.ellipsoid("head", (-0.22, 3.78, 0.30), (0.11, 0.06, 0.11), NEST, rad=0.048)

    # --- SEPARATE DANGLING BRASS SHOULDER BELL ---
    s.capsule("bell", (0.56, 2.98, -0.04), (0.56, 3.24, -0.04), 0.16, 0.05, BRASS, rad=0.054, density=0.85)
    s.add_splat("bell", (0.56, 2.93, -0.04), 0.052, (0, -1, 0), IRON_DK)

    # --- SEPARATE HEAVY HYDRAULIC PISTON ARM (viewer-LEFT -X!) ---
    s.capsule("arm_heavy", (-0.84, 2.60, 0.04), (-1.00, 1.88, 0.12), 0.13, 0.12, BRASS, rad=0.068, density=0.85)
    s.capsule("arm_heavy", (-1.02, 1.88, 0.14), (-1.12, 1.04, 0.24), 0.25, 0.28, RUST, rad=0.072, density=0.85,
              color_fn=lambda t, a, wp, n: BRASS if (t < 0.14 or t > 0.86 or abs(t - 0.5) < 0.08) else RUST)
    s.box("arm_heavy", (-1.12, 0.86, 0.26), (0.19, 0.14, 0.14), VERDIGRIS, rad=0.060, density=0.85)
    for f_off in (-0.13, -0.045, 0.045, 0.13):
        s.capsule("arm_heavy", (-1.12 + f_off, 0.72, 0.28), (-1.10 + f_off, 0.44, 0.22), 0.042, 0.034, IRON_DK, rad=0.042)

    # --- SEPARATE SLENDER LANTERN ARM (viewer-RIGHT +X!) + HANGING GLOWING LANTERN ---
    s.capsule("arm_lantern", (0.82, 2.60, 0.02), (0.94, 1.82, 0.06), 0.11, 0.095, BRASS, rad=0.062, density=0.85)
    s.capsule("arm_lantern", (0.94, 1.82, 0.06), (1.04, 1.12, 0.14), 0.095, 0.082, VERDIGRIS, rad=0.058, density=0.85)
    s.tube_path("arm_lantern", [(0.88, 2.35, 0.14), (1.02, 1.90, 0.16), (0.94, 1.45, 0.18)], [0.048, 0.044, 0.038], MOSS, rad=0.048)
    s.ellipsoid("arm_lantern", (1.04, 1.08, 0.14), (0.09, 0.09, 0.09), IRON_DK, rad=0.048)

    # CRYSTAL-CLEAR HANGING GLASS LANTERN (separate swinging bone parented to arm_lantern hand!)
    lx, lz = 1.04, 0.14
    s.line("lantern", (lx, 1.06, lz), (lx, 0.88, lz), IRON_DK, rad=0.038)
    s.capsule("lantern", (lx, 0.80, lz), (lx, 0.90, lz), 0.22, 0.07, VERDIGRIS, rad=0.050, density=0.88)
    s.ellipsoid("lantern", (lx, 0.56, lz), (0.16, 0.22, 0.16), LANT_GLOW, rad=0.056, flag=1)
    for cx, cz in ((-0.17, -0.17), (0.17, -0.17), (-0.17, 0.17), (0.17, 0.17)):
        s.line("lantern", (lx + cx, 0.34, lz + cz), (lx + cx, 0.80, lz + cz), IRON_DK, rad=0.032)
    s.disc_ring("lantern", (lx, 0.33, lz), (0, 1, 0), 0.18, BRASS, rad=0.044)

    # --- SEPARATE SLENDER ARTICULATED MECHANICAL LEGS ---
    for bone, side in [("leg_l", -1.0), ("leg_r", 1.0)]:
        gx = side * 0.40
        s.capsule(bone, (gx, 0.72, 0.04), (gx, 1.32, 0.0), 0.125, 0.145, VERDIGRIS, rad=0.066, density=0.85)
        s.ellipsoid(bone, (gx, 0.72, 0.08), (0.15, 0.13, 0.15), BRASS, rad=0.058, density=0.85)
        s.capsule(bone, (gx, 0.14, 0.0), (gx, 0.70, 0.04), 0.11, 0.13, RUST, rad=0.064, density=0.85)
        s.box(bone, (gx, 0.09, 0.10), (0.18, 0.09, 0.26), BRASS, rad=0.058, density=0.85,
              color_fn=lambda ux, uy, uz, wp: MOSS if (uy > 0.5 and uz > 0.2) else BRASS)

    return s


# =========================================================================
# 3. ZELDA-STYLE SLIME (zgrbjb.jpg) — GLOSSY AQUA CHUCHU + GOLDEN PEARL CORE!
# =========================================================================
def sculpt_zelda_slime():
    s = RigSculptor("zelda_slime", base_rad=0.044)

    AQUA_TOP   = (132, 232, 248)
    AQUA_MID   = (84, 206, 236)
    AQUA_BOT   = (58, 168, 214)
    GLOSS      = (228, 252, 255)
    SMILE_COL  = (22, 84, 122)

    s.add_bone("body",    (0.0, 0.0, 0.0))
    s.add_bone("core",    (0.0, 0.46, 0.0))
    s.add_bone("tendril", (0.0, 1.18, 0.0))

    rings = 22
    for ri in range(rings):
        t = ri / float(rings - 1)
        y = 0.05 + t * 1.15
        if t < 0.15:
            rad_r = lerp(0.74, 0.64, t / 0.15)
        else:
            u = (t - 0.15) / 0.85
            rad_r = 0.64 * math.pow(max(0.0, 1.0 - u * u * 0.94), 0.58)
        n_seg = max(8, int(round(2.0 * math.pi * max(rad_r, 0.08) / 0.054)))
        ang_off = (ri % 2) * (math.pi / n_seg)
        for si in range(n_seg):
            a = ang_off + (si / float(n_seg)) * math.tau
            wave = (1.0 + 0.085 * math.cos(a * 7.0)) if t < 0.18 else 1.0
            rx = rad_r * wave
            wx, wz = math.cos(a) * rx, math.sin(a) * rx
            ny = lerp(-0.25, 0.95, t)
            n = (math.cos(a), ny, math.sin(a))
            c = lerp_col(AQUA_BOT, AQUA_TOP, t)
            # Glossy curved white highlight streak cleanly on upper-LEFT shoulder (-X, +Z: a around 2.15..2.52)!
            if 0.45 < t < 0.80 and 2.12 < a < 2.48:
                c = GLOSS
            elif 0.18 < t < 0.34 and (si % 8 == 0):
                c = GLOSS
            s.add_splat("body", (wx, y, wz), 0.048, n, c, 0)

    # Crisp cute curved teal smile pushed cleanly in front of jelly surface (+Z)!
    for i in range(13):
        u = (i / 12.0) * 2.0 - 1.0
        sx = u * 0.21
        sy = 0.74 + 0.055 * (u * u)
        sz = 0.585 - 0.045 * (u * u)
        s.add_splat("body", (sx, sy, sz), 0.032, (0, 0.1, 1.0), SMILE_COL, 0)

    def gold_cfn(ux, uy, uz, wp):
        hl = -ux * 0.45 + uy * 0.65 + uz * 0.60
        if hl > 0.68: return (255, 252, 206, 2)
        if hl > 0.30: return (255, 212, 74, 2)
        if hl > -0.18: return (244, 168, 42, 2)
        return (214, 118, 28, 2)
    s.ellipsoid("core", (0.0, 0.46, 0.0), (0.20, 0.20, 0.20), (255, 212, 74), rad=0.052, density=1.2, flag=2, color_fn=gold_cfn)

    s.tube_path("tendril", [
        (0.0, 1.18, 0.0),
        (0.02, 1.38, 0.02),
        (0.14, 1.54, -0.02),
        (0.24, 1.50, -0.04),
    ], [0.095, 0.068, 0.088, 0.055], AQUA_TOP, rad=0.042,
        color_fn=lambda t, a, wp, n: GLOSS if (t > 0.55 and n[1] > 0.3) else AQUA_TOP)

    return s


# =========================================================================
# 4. MAGICAL FLOATING SCARECROW (bphclb.jpg) — SEPARATE ARMS, HAT, PENDULUM LANTERN!
# =========================================================================
def sculpt_floating_scarecrow():
    s = RigSculptor("floating_scarecrow", base_rad=0.052)

    CLOAK_DK   = (66, 72, 92)
    CLOAK_MID  = (88, 96, 118)
    PATCH_RUST = (146, 74, 58)
    BURLAP     = (196, 166, 120)
    BURLAP_DK  = (146, 118, 82)
    HAT_BRN    = (114, 86, 66)
    HAT_DK     = (78, 56, 44)
    STRAW      = (224, 186, 98)
    WOOD       = (118, 76, 44)
    GOLD_GLOW  = (255, 212, 78)
    FLAME_CORE = (255, 250, 198)
    IRON       = (56, 48, 44)

    s.add_bone("cloak",   (0.0, 1.48, 0.0))
    s.add_bone("head",    (0.0, 2.04, 0.0))
    s.add_bone("arm_l",   (-0.32, 1.84, 0.0))
    s.add_bone("arm_r",   (0.32, 1.84, 0.0))
    s.add_bone("lantern", (-0.82, 1.72, 0.08))  # Parented to arm_l!

    # Wooden stake protruding underneath floating cloak
    s.capsule("cloak", (0.0, 0.08, 0.0), (0.0, 0.72, 0.0), 0.055, 0.075, WOOD, rad=0.044)
    # Tattered flowing dark-blue scarecrow coat with jagged ragged bottom & rust patches!
    def cloak_cfn(t, a, wp, n):
        # Ragged jagged hem at bottom
        if t < 0.20 and math.sin(a * 7.0) < (0.20 - t) * 4.2 - 0.35:
            return None
        if 0.25 < t < 0.45 and math.sin(a * 2.0 + 0.6) > 0.65:
            return PATCH_RUST
        return lerp_col(CLOAK_DK, CLOAK_MID, t)
    s.capsule("cloak", (0.0, 0.46, 0.0), (0.0, 1.92, 0.0), 0.56, 0.24, CLOAK_MID, rad=0.052, density=1.1,
              color_fn=cloak_cfn, cap0=False)
    # Frayed straw waist rope + dangling rope ends
    s.disc_ring("cloak", (0.0, 1.38, 0.0), (0, 1, 0), 0.36, STRAW, rad=0.044, count=16)
    s.tube_path("cloak", [(0.18, 1.36, 0.32), (0.28, 1.05, 0.34), (0.34, 0.84, 0.30)], [0.045, 0.036, 0.025], STRAW, rad=0.034)
    # Frayed burlap neck collar
    s.disc_ring("cloak", (0.0, 1.94, 0.0), (0, 1, 0), 0.28, BURLAP_DK, rad=0.048, count=14)
    # RADIANT GLOWING GOLDEN DIAMOND HEART RUNE on chest!
    s.paint_pixel_grid("cloak", (0.0, 1.66, 0.32), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        [
            "..G..",
            ".GFG.",
            "GFFFG",
            ".GFG.",
            "..G..",
        ],
        {"G": (GOLD_GLOW[0], GOLD_GLOW[1], GOLD_GLOW[2], 1), "F": (FLAME_CORE[0], FLAME_CORE[1], FLAME_CORE[2], 1)},
        px_size=0.044, rad=0.040)

    # --- SEPARATE BURLAP HEAD + GLOWING GOLDEN EYES + STITCHED GRIN + CROOKED WITCH HAT! ---
    s.ellipsoid("head", (0.0, 2.18, 0.0), (0.28, 0.28, 0.26), BURLAP, rad=0.046, density=1.1)
    # Glowing eyes & stitched scarecrow smile!
    s.paint_pixel_grid("head", (0.0, 2.16, 0.265), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        [
            ".EE...EE.",
            ".EE...EE.",
            ".........",
            "S.S.S.S.S",
            ".SSSSSSS.",
        ],
        {"E": (GOLD_GLOW[0], GOLD_GLOW[1], GOLD_GLOW[2], 1), "S": (48, 34, 26)},
        px_size=0.042, rad=0.034, curve_r=0.28)
    # Wide floppy witch hat brim + crumpled crooked pointed crown!
    s.ellipsoid("head", (0.0, 2.40, 0.0), (0.64, 0.08, 0.58), HAT_BRN, rad=0.050,
                color_fn=lambda ux, uy, uz, wp: HAT_DK if uy < -0.2 else HAT_BRN)
    s.tube_path("head", [
        (0.0,  2.42, 0.0),
        (0.02, 2.66, -0.02),
        (0.14, 2.90, -0.06),
        (0.28, 3.00, -0.10),
    ], [0.30, 0.22, 0.11, 0.03], HAT_BRN, rad=0.048,
        color_fn=lambda t, a, wp, n: HAT_DK if t < 0.14 else HAT_BRN)

    # --- SEPARATE OUTSTRETCHED T-POSE SLEEVES & STRAW HANDS ---
    for bone, side in [("arm_l", -1.0), ("arm_r", 1.0)]:
        s.capsule(bone, (side * 0.28, 1.84, 0.0), (side * 0.88, 1.84, 0.0), 0.13, 0.11, CLOAK_MID, rad=0.046,
                  color_fn=lambda t, a, wp, n: PATCH_RUST if (0.35 < t < 0.58 and n[2] > 0.3) else CLOAK_MID)
        # Flared straw bundle fingers sticking out past sleeves!
        for sy_off, sz_off in [(0.08, 0.02), (0.0, 0.05), (-0.08, 0.02), (0.03, -0.05)]:
            s.line(bone, (side * 0.88, 1.84, 0.0), (side * 1.12, 1.84 + sy_off, sz_off), STRAW, rad=0.034)

    # --- SEPARATE SWINGING BRASS LANTERN (parented to arm_l!) ---
    lx, lz = -0.82, 0.08
    s.line("lantern", (lx, 1.78, lz), (lx, 1.56, lz), IRON, rad=0.032)
    s.capsule("lantern", (lx, 1.48, lz), (lx, 1.58, lz), 0.17, 0.06, (176, 130, 54), rad=0.038)
    s.ellipsoid("lantern", (lx, 1.30, lz), (0.12, 0.16, 0.12), GOLD_GLOW, rad=0.046, flag=1,
                color_fn=lambda ux, uy, uz, wp: (FLAME_CORE[0], FLAME_CORE[1], FLAME_CORE[2], 1) if abs(uy) < 0.5 else (GOLD_GLOW[0], GOLD_GLOW[1], GOLD_GLOW[2], 1))
    for cx, cz in ((-0.13, -0.13), (0.13, -0.13), (-0.13, 0.13), (0.13, 0.13)):
        s.line("lantern", (lx + cx, 1.12, lz + cz), (lx + cx, 1.48, lz + cz), IRON, rad=0.028)
    s.disc_ring("lantern", (lx, 1.11, lz), (0, 1, 0), 0.14, (162, 118, 48), rad=0.036)

    return s


# =========================================================================
# 5. SEELIE SPIRIT (hzipnq.jpg) — RADIANT CYAN ORB + FLOWING HORNS, FINS & TAIL!
# =========================================================================
def sculpt_seelie_spirit():
    s = RigSculptor("seelie_spirit", base_rad=0.038)

    CYAN_PALE  = (208, 248, 255)
    CYAN_MID   = (124, 222, 246)
    CYAN_DEEP  = (78, 178, 228)
    PEARL      = (248, 255, 255)

    s.add_bone("body",   (0.0, 0.90, 0.0))
    s.add_bone("core",   (0.0, 0.90, 0.02))
    s.add_bone("horn_l", (-0.14, 1.14, 0.0))
    s.add_bone("horn_r", (0.14, 1.14, 0.0))
    s.add_bone("fin_l",  (-0.26, 0.86, 0.0))
    s.add_bone("fin_r",  (0.26, 0.86, 0.0))
    s.add_bone("tail",   (0.0, 0.64, -0.04))

    # Luminous translucent sky-cyan orb body
    s.ellipsoid("body", (0.0, 0.90, 0.0), (0.28, 0.28, 0.28), CYAN_MID, rad=0.042, density=1.15,
                color_fn=lambda ux, uy, uz, wp: lerp_col(CYAN_DEEP, CYAN_PALE, clamp(uy * 0.55 + 0.55, 0.0, 1.0)))
    # Radiant inner pearl core (flag=2)
    s.ellipsoid("core", (0.0, 0.90, 0.02), (0.14, 0.14, 0.14), PEARL, rad=0.044, density=1.2, flag=2)

    # Twin gracefully waving ethereal ribbon horns!
    for bone, side in [("horn_l", -1.0), ("horn_r", 1.0)]:
        s.tube_path(bone, [
            (side * 0.14, 1.14, 0.02),
            (side * 0.26, 1.32, -0.06),
            (side * 0.20, 1.50, -0.16),
            (side * 0.30, 1.66, -0.22),
        ], [0.070, 0.056, 0.042, 0.018], CYAN_MID, rad=0.034,
            color_fn=lambda t, a, wp, n: lerp_col(CYAN_MID, CYAN_PALE, t))

    # Twin delicate swimming fin-wings!
    for bone, side in [("fin_l", -1.0), ("fin_r", 1.0)]:
        s.wing_blade(bone, (side * 0.24, 0.88, 0.0), (side * 0.36, -0.24, -0.14), (0.0, -0.22, -0.08), (0.0, 0.3, 0.95),
                     CYAN_PALE, CYAN_DEEP, rad=0.034)

    # Flowing comet tail sweeping down & back!
    s.tube_path("tail", [
        (0.0, 0.66, -0.02),
        (0.04, 0.44, -0.14),
        (-0.06, 0.22, -0.24),
        (0.02, 0.04, -0.32),
    ], [0.14, 0.10, 0.06, 0.02], CYAN_MID, rad=0.036,
        color_fn=lambda t, a, wp, n: lerp_col(CYAN_MID, CYAN_DEEP, t))

    return s


# =========================================================================
# 6. ZELDA-STYLE COW (wzb4y5.jpg) — 8 ARTICULATED BONES + SADDLE + SWINGING BELL!
# =========================================================================
def sculpt_zelda_cow():
    s = RigSculptor("zelda_cow", base_rad=0.046)

    WHITE      = (244, 240, 232)
    CREAM      = (224, 214, 198)
    BLACK_SPOT = (54, 52, 56)
    MUZZLE_PNK = (242, 186, 174)
    MUZZLE_DK  = (204, 138, 128)
    HORN_GOLD  = (226, 180, 96)
    HORN_DK    = (176, 124, 54)
    ROPE_RED   = (186, 48, 44)
    BELL_GOLD  = (232, 178, 66)
    BELL_DK    = (166, 114, 38)
    SADDLE_RED = (176, 54, 46)
    SADDLE_TAN = (168, 124, 78)
    SADDLE_GLD = (232, 192, 84)
    HOOF       = (68, 56, 48)

    s.add_bone("body",   (0.0, 0.92, 0.0))
    s.add_bone("head",   (0.0, 1.18, 0.56))
    s.add_bone("bell",   (0.0, 0.88, 0.64))
    s.add_bone("tail",   (0.0, 1.10, -0.74))
    s.add_bone("leg_fl", (-0.28, 0.62, 0.40))
    s.add_bone("leg_fr", (0.28, 0.62, 0.40))
    s.add_bone("leg_bl", (-0.28, 0.62, -0.46))
    s.add_bone("leg_br", (0.28, 0.62, -0.46))

    # --- SPOTTED BARREL BODY + EMBROIDERED ZELDA SADDLE BLANKET + RED ROPE COLLAR! ---
    def cow_body_cfn(ux, uy, uz, wp):
        # Embroidered red & gold saddle blanket draped across the cow's back (uy > 0.25, |uz| < 0.48)!
        if uy > 0.22 and -0.48 < uz < 0.36:
            if abs(uz + 0.06) > 0.36 or uy < 0.32:
                return SADDLE_GLD
            if abs(uz + 0.06) > 0.28 or uy < 0.44:
                return SADDLE_RED
            return SADDLE_TAN
        # Classic Holstein cow black spots!
        spot = math.sin(ux * 4.5 + uz * 3.2) * math.cos(uy * 4.2 - uz * 2.8)
        if spot > 0.32:
            return BLACK_SPOT
        return WHITE if uy > -0.35 else CREAM
    s.ellipsoid("body", (0.0, 0.96, -0.06), (0.46, 0.42, 0.72), WHITE, rad=0.052, density=1.1, color_fn=cow_body_cfn)
    # Red braided rope collar around neck!
    s.disc_ring("body", (0.0, 1.06, 0.56), (0.0, 0.45, 0.90), 0.34, ROPE_RED, rad=0.052, count=16)

    # --- SCULPTED COW HEAD + PINK MUZZLE + EXPRESSIVE EYES + FLUFFY TUFT + CURVED GOLDEN HORNS! ---
    def cow_head_cfn(ux, uy, uz, wp):
        # Classic Holstein black eye patches flanking a clean white center blaze!
        if abs(ux) > 0.28 and uy > -0.15 and uz > -0.20:
            return BLACK_SPOT
        return WHITE
    s.ellipsoid("head", (0.0, 1.24, 0.72), (0.30, 0.32, 0.32), WHITE, rad=0.044, density=1.15, color_fn=cow_head_cfn)
    # Soft pink cow muzzle protruding forward (+Z) + dark nostrils!
    s.ellipsoid("head", (0.0, 1.08, 1.00), (0.22, 0.16, 0.16), MUZZLE_PNK, rad=0.040,
                color_fn=lambda ux, uy, uz, wp: MUZZLE_DK if (uz > 0.5 and abs(abs(ux) - 0.42) < 0.18 and abs(uy - 0.10) < 0.25) else MUZZLE_PNK)
    # Crisp amber-brown eyes stamped on sides of face!
    for side in (-1.0, 1.0):
        s.paint_pixel_grid("head", (side * 0.21, 1.28, 0.94), (1, 0, 0), (0, 1, 0), (side * 0.35, 0, 0.94),
            [
                "DDD",
                "DWD",
                "DGD",
            ],
            {"D": (34, 24, 20), "W": (255, 255, 250), "G": (218, 152, 48)}, px_size=0.032, rad=0.028)
    # Fluffy cream forehead hair tuft
    s.ellipsoid("head", (0.0, 1.54, 0.78), (0.20, 0.12, 0.18), WHITE, rad=0.042)
    # Floppy ears & SINGLE crisp curved ribbed golden horns!
    for side in (-1.0, 1.0):
        s.capsule("head", (side * 0.26, 1.38, 0.66), (side * 0.50, 1.34, 0.64), 0.08, 0.05, BLACK_SPOT, rad=0.038,
                  color_fn=lambda t, a, wp, n: MUZZLE_DK if n[2] > 0.4 else BLACK_SPOT)
        s.tube_path("head", [
            (side * 0.22, 1.50, 0.70),
            (side * 0.44, 1.58, 0.72),
            (side * 0.52, 1.78, 0.74),
            (side * 0.44, 1.94, 0.74),
        ], [0.075, 0.068, 0.052, 0.022], HORN_GOLD, rad=0.038,
            color_fn=lambda t, a, wp, n: HORN_DK if int(t * 10) % 2 == 0 else HORN_GOLD)

    # --- SEPARATE SWINGING GOLDEN COWBELL ---
    s.capsule("bell", (0.0, 0.58, 0.68), (0.0, 0.84, 0.66), 0.14, 0.06, BELL_GOLD, rad=0.038,
              color_fn=lambda t, a, wp, n: BELL_DK if t < 0.18 else BELL_GOLD)
    s.capsule("bell", (0.0, 0.44, 0.68), (0.0, 0.58, 0.68), 0.045, 0.032, HORN_GOLD, rad=0.032)

    # --- 4 SEPARATE ARTICULATED COW LEGS ---
    for bone, lx, lz in [
        ("leg_fl", -0.28, 0.40), ("leg_fr", 0.28, 0.40),
        ("leg_bl", -0.28, -0.46), ("leg_br", 0.28, -0.46),
    ]:
        s.capsule(bone, (lx, 0.14, lz), (lx, 0.64, lz), 0.095, 0.125, WHITE, rad=0.042,
                  color_fn=lambda t, a, wp, n, _lx=lx: BLACK_SPOT if (0.45 < t < 0.75 and (_lx > 0)) else WHITE)
        s.capsule(bone, (lx, 0.04, lz + 0.02), (lx, 0.16, lz), 0.095, 0.090, HOOF, rad=0.040)

    # --- SEPARATE SWISHING TAIL ---
    s.tube_path("tail", [(0.0, 1.10, -0.74), (0.0, 0.78, -0.86), (0.0, 0.50, -0.92)], [0.055, 0.045, 0.040], WHITE, rad=0.036)
    s.ellipsoid("tail", (0.0, 0.40, -0.94), (0.085, 0.13, 0.085), CREAM, rad=0.038)

    return s


# =========================================================================
# 7. RETRO GAME ZOMBIE (3pwrjc.jpg) — OUTSTRETCHED REACHING ARMS & GLOWING EYES!
# =========================================================================
def sculpt_retro_zombie():
    s = RigSculptor("retro_zombie", base_rad=0.042)

    SKIN_GRN   = (124, 162, 128)
    SKIN_DK    = (88, 122, 96)
    HAIR_DK    = (64, 92, 62)
    BAND_CRM   = (216, 208, 182)
    SHIRT_BLU  = (72, 98, 144)
    SHIRT_DK   = (48, 66, 102)
    PANTS_BRN  = (122, 88, 62)
    BELT_TAN   = (176, 140, 82)
    EYE_GLOW   = (232, 248, 152)
    MOUTH_DK   = (58, 34, 34)

    s.add_bone("torso", (0.0, 1.08, 0.0))
    s.add_bone("head",  (0.0, 1.46, 0.0))
    s.add_bone("arm_l", (-0.36, 1.32, 0.02))
    s.add_bone("arm_r", (0.36, 1.32, 0.02))
    s.add_bone("leg_l", (-0.17, 0.78, 0.0))
    s.add_bone("leg_r", (0.17, 0.78, 0.0))

    # --- TORSO (Tattered blue tunic + brown rope waist belt) ---
    s.box("torso", (0.0, 1.08, 0.0), (0.28, 0.34, 0.19), SHIRT_BLU, rad=0.044,
          color_fn=lambda ux, uy, uz, wp: SKIN_GRN if (uy > 0.65 and uz > 0.4 and abs(ux) < 0.32) else (SHIRT_DK if uy < -0.7 else SHIRT_BLU))
    s.disc_ring("torso", (0.0, 0.84, 0.0), (0, 1, 0), 0.28, BELT_TAN, rad=0.038, count=14)

    # --- HEAD (Mossy zombie green + shaggy dark hair + knotted headband + GLOWING YELLOW EYES!) ---
    s.ellipsoid("head", (0.0, 1.74, 0.02), (0.30, 0.30, 0.28), SKIN_GRN, rad=0.042, density=1.1)
    # Shaggy dark green hair cap
    s.ellipsoid("head", (0.0, 1.88, 0.0), (0.33, 0.22, 0.31), HAIR_DK, rad=0.044, cap_y_min=0.05)
    # Knotted off-white cloth headband + dangling back tails!
    s.disc_ring("head", (0.0, 1.88, 0.02), (0, 1, 0), 0.315, BAND_CRM, rad=0.040, count=18)
    s.tube_path("head", [(0.0, 1.86, -0.30), (-0.10, 1.72, -0.36), (-0.16, 1.56, -0.38)], [0.045, 0.04, 0.03], BAND_CRM, rad=0.034)
    s.tube_path("head", [(0.0, 1.86, -0.30), (0.10, 1.72, -0.36), (0.16, 1.56, -0.38)], [0.045, 0.04, 0.03], BAND_CRM, rad=0.034)
    # Glowing yellow zombie eyes & snarling open mouth!
    s.paint_pixel_grid("head", (0.0, 1.69, 0.295), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        [
            "DD...DD",
            "EE...EE",
            "...N...",
            ".MMMMM.",
            ".MTMTM.",
        ],
        {"D": (42, 54, 42), "E": (EYE_GLOW[0], EYE_GLOW[1], EYE_GLOW[2], 1), "N": SKIN_DK, "M": MOUTH_DK, "T": BAND_CRM},
        px_size=0.044, rad=0.034, curve_r=0.30)

    # --- SEPARATE OUTSTRETCHED REACHING ZOMBIE ARMS (reaching cleanly FORWARD +Z!) ---
    for bone, side in [("arm_l", -1.0), ("arm_r", 1.0)]:
        ax = side * 0.38
        s.capsule(bone, (ax, 1.32, 0.02), (ax + side * 0.05, 1.24, 0.26), 0.11, 0.095, SHIRT_BLU, rad=0.040)
        s.capsule(bone, (ax + side * 0.05, 1.24, 0.26), (ax + side * 0.06, 1.18, 0.62), 0.085, 0.075, SKIN_GRN, rad=0.038)
        # Curled grasping zombie fingers!
        for fx in (-0.06, 0.0, 0.06):
            s.line(bone, (ax + side * 0.06 + fx, 1.18, 0.62), (ax + side * 0.06 + fx, 1.09, 0.72), SKIN_DK, rad=0.028)

    # --- SEPARATE ARTICULATED LEGS (Torn brown pants + bare green zombie feet!) ---
    for bone, side in [("leg_l", -1.0), ("leg_r", 1.0)]:
        lx = side * 0.17
        s.capsule(bone, (lx, 0.24, 0.0), (lx, 0.78, 0.0), 0.10, 0.12, PANTS_BRN, rad=0.042,
                  color_fn=lambda t, a, wp, n: SKIN_GRN if (0.35 < t < 0.55 and n[2] > 0.55) else PANTS_BRN)
        s.capsule(bone, (lx, 0.06, 0.0), (lx, 0.24, 0.0), 0.08, 0.085, SKIN_GRN, rad=0.038)
        s.box(bone, (lx, 0.06, 0.08), (0.10, 0.06, 0.15), SKIN_GRN, rad=0.036)

    return s
