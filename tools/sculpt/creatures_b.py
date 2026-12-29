#!/usr/bin/env python3
"""
TERARIUM v0.14 — HIGH-DETAIL ARTICULATED 3D SPLAT SCULPTS (PART B: CREATURES 8–13)
  8. retro_fox          (7 separated bones: sleek orange body+leaf collar, alert fox head+ears, fluffy tail, 4 legs!)
  9. skeleton_crossbow  (8 separated bones: ribcage+quiver+loincloth, skull+fiery eyes, arm_l/r, wooden+steel crossbow, leg_l/r!)
 10. cute_bird          (5 separated bones: plump blue/cream body+beak+flower, wing_l/r, tail, feet!)
 11. retro_owl          (4 separated bones: speckled owl body+golden key, swiveling horned head+gold eyes, wing_l/r!)
 12. mushroom_sprite    (6 separated bones: cream stem+scarf+belt lantern, bouncing spotted red cap, leaf arm_l/r, leg_l/r!)
 13. crystal_crab       (5 separated bones: rounded mossy shell+amethyst crystal crown+cyan eyes, claw_l/r, legs_l/r!)
"""

import math
from splat_lib import RigSculptor, lerp, lerp_col, clamp


# =========================================================================
# 8. RETRO WOODLAND FOX (rsu4u2.jpg) — SLEEK QUADRUPED + LEAF PENDANT + BUSHY TAIL!
# =========================================================================
def sculpt_retro_fox():
    s = RigSculptor("retro_fox", base_rad=0.036)

    FUR_ORG    = (226, 124, 52)
    FUR_LT     = (244, 152, 74)
    FUR_DK     = (176, 82, 34)
    WHITE      = (248, 240, 228)
    PAW_DK     = (64, 48, 42)
    EAR_TIP    = (68, 50, 44)
    COLLAR     = (132, 98, 66)
    LEAF_GRN   = (76, 188, 64)
    LEAF_LT    = (132, 224, 96)
    NOSE_BLK   = (38, 30, 28)

    s.add_bone("body",   (0.0, 0.56, 0.0))
    s.add_bone("head",   (0.0, 0.78, 0.42))
    s.add_bone("tail",   (0.0, 0.60, -0.44))
    s.add_bone("leg_fl", (-0.15, 0.44, 0.28))
    s.add_bone("leg_fr", (0.15, 0.44, 0.28))
    s.add_bone("leg_bl", (-0.15, 0.44, -0.32))
    s.add_bone("leg_br", (0.15, 0.44, -0.32))

    # --- SLEEK FOX BODY + WHITE CHEST + LEATHER COLLAR & EMERALD LEAF PENDANT! ---
    def fox_body_cfn(ux, uy, uz, wp):
        if uy < -0.25 or (uz > 0.42 and uy < 0.25 and abs(ux) < 0.62):
            return WHITE
        return FUR_LT if uy > 0.35 else FUR_ORG
    s.ellipsoid("body", (0.0, 0.58, -0.02), (0.24, 0.23, 0.46), FUR_ORG, rad=0.038, density=1.15, color_fn=fox_body_cfn)
    # Leather collar + crisp emerald-green leaf pendant on white chest!
    s.disc_ring("body", (0.0, 0.68, 0.36), (0.0, 0.55, 0.84), 0.20, COLLAR, rad=0.034, count=14)
    s.paint_pixel_grid("body", (0.0, 0.53, 0.47), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        [
            ".G.",
            "GLG",
            "GLG",
            ".G.",
        ],
        {"G": LEAF_GRN, "L": LEAF_LT}, px_size=0.032, rad=0.028)

    # --- ALERT FOX HEAD + FLUFFY WHITE CHEEKS + POINTED SNOUT + DARK-TIPPED EARS! ---
    def fox_head_cfn(ux, uy, uz, wp):
        if uy < -0.08 and uz > -0.15:
            return WHITE
        return FUR_LT if uy > 0.35 else FUR_ORG
    s.ellipsoid("head", (0.0, 0.90, 0.48), (0.24, 0.21, 0.23), FUR_ORG, rad=0.035, density=1.2, color_fn=fox_head_cfn)
    # Pointed fox snout & crisp black button nose!
    s.capsule("head", (0.0, 0.84, 0.64), (0.0, 0.81, 0.84), 0.12, 0.048, FUR_ORG, rad=0.030,
              color_fn=lambda t, a, wp, n: WHITE if n[1] < -0.15 else FUR_ORG)
    s.ellipsoid("head", (0.0, 0.82, 0.86), (0.048, 0.038, 0.038), NOSE_BLK, rad=0.026)
    # Crisp amber fox eyes stamped on front of face!
    s.paint_pixel_grid("head", (0.0, 0.93, 0.70), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        [
            "DD...DD",
            "DW...WD",
            "DA...AD",
        ],
        {"D": (42, 26, 20), "W": (255, 252, 245), "A": (232, 152, 34)}, px_size=0.032, rad=0.026, curve_r=0.25)
    # Tall pointed dark-tipped fox ears with cream inner fluff!
    for side in (-1.0, 1.0):
        s.capsule("head", (side * 0.16, 1.05, 0.46), (side * 0.20, 1.35, 0.48), 0.095, 0.020, FUR_ORG, rad=0.030, sx=0.95, sz=0.60,
                  color_fn=lambda t, a, wp, n: EAR_TIP if t > 0.68 else (WHITE if (n[2] > 0.45 and t < 0.62) else FUR_ORG))

    # --- 4 SEPARATE SLENDER DARK-SOCKED FOX LEGS ---
    for bone, lx, lz in [("leg_fl", -0.15, 0.28), ("leg_fr", 0.15, 0.28), ("leg_bl", -0.15, -0.32), ("leg_br", 0.15, -0.32)]:
        s.capsule(bone, (lx, 0.06, lz), (lx, 0.46, lz), 0.056, 0.075, FUR_ORG, rad=0.032,
                  color_fn=lambda t, a, wp, n: PAW_DK if t < 0.48 else FUR_ORG)
        s.ellipsoid(bone, (lx, 0.05, lz + 0.045), (0.060, 0.048, 0.088), PAW_DK, rad=0.030)

    # --- BIG BUSHY WHITE-TIPPED FOX TAIL! ---
    s.tube_path("tail", [
        (0.0, 0.60, -0.44),
        (0.0, 0.48, -0.72),
        (0.0, 0.36, -0.96),
        (0.0, 0.46, -1.14),
    ], [0.09, 0.16, 0.17, 0.05], FUR_ORG, rad=0.038, density=1.15,
        color_fn=lambda t, a, wp, n: WHITE if t > 0.66 else lerp_col(FUR_DK, FUR_LT, t))

    return s


# =========================================================================
# 9. SKELETON WITH CROSSBOW (92v120.jpg) — REAL RIBCAGE + QUIVER + CROSSBOW!
# =========================================================================
def sculpt_skeleton_crossbow():
    s = RigSculptor("skeleton_crossbow", base_rad=0.038)

    BONE_LT    = (232, 220, 194)
    BONE_MID   = (196, 182, 152)
    BONE_DK    = (142, 128, 104)
    SOCKET_BLK = (38, 30, 28)
    EYE_FIRE   = (255, 108, 42)
    CLOTH_RED  = (148, 52, 54)
    CLOTH_DK   = (98, 34, 38)
    LEATHER    = (132, 82, 46)
    WOOD_BRN   = (148, 86, 42)
    STEEL_LT   = (186, 198, 210)
    STEEL_DK   = (114, 124, 136)
    FEATHER    = (224, 218, 206)

    s.add_bone("torso",    (0.0, 1.32, 0.0))
    s.add_bone("head",     (0.0, 1.88, 0.02))
    s.add_bone("arm_l",    (-0.34, 1.72, 0.0))
    s.add_bone("arm_r",    (0.34, 1.72, 0.0))
    s.add_bone("crossbow", (0.0, 1.18, 0.26))
    s.add_bone("leg_l",    (-0.18, 0.88, 0.0))
    s.add_bone("leg_r",    (0.18, 0.88, 0.0))

    # --- BONY SPINE, REAL SEPARATED RIBCAGE, PELVIS, RED LOINCLOTH & BACK QUIVER! ---
    s.capsule("torso", (0.0, 0.90, -0.02), (0.0, 1.86, 0.0), 0.065, 0.065, BONE_MID, rad=0.036)  # Spine
    # 4 distinct curved white rib rings with dark hollow gaps between them!
    for ry, rx, rz in [(1.68, 0.25, 0.16), (1.54, 0.27, 0.17), (1.40, 0.24, 0.15), (1.28, 0.19, 0.12)]:
        for i in range(16):
            a = (i / 16.0) * math.tau
            wx, wz = math.cos(a) * rx, math.sin(a) * rz
            s.add_splat("torso", (wx, ry, wz), 0.036, (math.cos(a), 0.1, math.sin(a)), BONE_LT if wz > 0 else BONE_MID)
    # Shoulder collarbone bar
    s.capsule("torso", (-0.34, 1.74, 0.0), (0.34, 1.74, 0.0), 0.055, 0.055, BONE_LT, rad=0.036)
    # Diagonal leather quiver strap across chest + quiver full of feathered arrows on BACK (-Z)!
    s.line("torso", (-0.24, 1.74, 0.16), (0.24, 1.24, 0.16), LEATHER, rad=0.036)
    s.capsule("torso", (-0.08, 1.24, -0.22), (0.24, 1.76, -0.22), 0.095, 0.11, LEATHER, rad=0.038)
    for ax_off in (-0.05, 0.0, 0.05):
        s.line("torso", (0.20 + ax_off, 1.72, -0.22), (0.30 + ax_off, 1.98, -0.24), FEATHER, rad=0.028)
    # Pelvis & ragged crimson loincloth!
    s.ellipsoid("torso", (0.0, 0.94, 0.0), (0.25, 0.12, 0.15), BONE_MID, rad=0.038)
    def cloth_cfn(t, a, wp, n):
        if t < 0.25 and math.sin(a * 6.0) < (0.25 - t) * 3.8 - 0.35:
            return None
        return CLOTH_DK if t < 0.3 else CLOTH_RED
    s.capsule("torso", (0.0, 0.62, 0.0), (0.0, 0.98, 0.0), 0.30, 0.25, CLOTH_RED, rad=0.038, color_fn=cloth_cfn, cap0=False)

    # --- SKULL + DARK SOCKETS + FIERY GLOWING RED-ORANGE EYES + GRINNING TEETH! ---
    s.ellipsoid("head", (0.0, 2.18, 0.02), (0.23, 0.24, 0.23), BONE_LT, rad=0.038, density=1.15)
    s.box("head", (0.0, 1.97, 0.10), (0.14, 0.08, 0.12), BONE_MID, rad=0.034)  # Jaw
    s.paint_pixel_grid("head", (0.0, 2.10, 0.245), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        [
            "KKK...KKK",
            "KFK...KFK",
            "KKK.K.KKK",
            "....K....",
            ".BKBKBKB.",
        ],
        {"K": SOCKET_BLK, "F": (EYE_FIRE[0], EYE_FIRE[1], EYE_FIRE[2], 1), "B": BONE_LT},
        px_size=0.034, rad=0.028, curve_r=0.25)

    # --- SEPARATE BONY ARMS REACHING FORWARD TO HOLD THE CROSSBOW! ---
    for bone, side in [("arm_l", -1.0), ("arm_r", 1.0)]:
        s.ellipsoid(bone, (side * 0.35, 1.72, 0.0), (0.075, 0.075, 0.075), BONE_LT, rad=0.034)
        s.capsule(bone, (side * 0.35, 1.72, 0.0), (side * 0.42, 1.38, 0.08), 0.048, 0.042, BONE_LT, rad=0.032)
        s.ellipsoid(bone, (side * 0.42, 1.38, 0.08), (0.058, 0.058, 0.058), BONE_MID, rad=0.030)
        s.capsule(bone, (side * 0.42, 1.38, 0.08), (side * 0.18, 1.18, 0.26), 0.042, 0.038, BONE_LT, rad=0.032)

    # --- CRISP WOODEN & STEEL CROSSBOW HELD IN FRONT (+Z)! ---
    # Wooden stock / tiller body
    s.capsule("crossbow", (-0.28, 1.19, 0.24), (0.28, 1.16, 0.44), 0.058, 0.046, WOOD_BRN, rad=0.036)
    # Curved steel bow prod spanning wide across front (+Z)
    prod_pts = []
    for i in range(9):
        u = (i / 8.0) * 2.0 - 1.0
        prod_pts.append((0.18 + u * 0.44, 1.16 - abs(u) * 0.06, 0.46 - (u * u) * 0.22))
    s.tube_path("crossbow", prod_pts, [0.034] * 9, STEEL_LT, rad=0.032)
    # Taut white bowstring & loaded steel bolt pointing forward!
    s.line("crossbow", prod_pts[0], (0.02, 1.19, 0.32), FEATHER, rad=0.022)
    s.line("crossbow", prod_pts[-1], (0.02, 1.19, 0.32), FEATHER, rad=0.022)
    s.line("crossbow", (0.02, 1.20, 0.32), (0.34, 1.17, 0.60), STEEL_LT, rad=0.028)
    s.add_splat("crossbow", (0.36, 1.17, 0.62), 0.040, (0, 0, 1), STEEL_LT)

    # --- SEPARATE ARTICULATED BONY LEGS ---
    for bone, side in [("leg_l", -1.0), ("leg_r", 1.0)]:
        lx = side * 0.19
        s.capsule(bone, (lx, 0.48, 0.02), (lx, 0.88, 0.0), 0.048, 0.056, BONE_LT, rad=0.034)
        s.ellipsoid(bone, (lx, 0.48, 0.04), (0.068, 0.065, 0.068), BONE_MID, rad=0.034)  # Knee
        s.capsule(bone, (lx, 0.08, 0.0), (lx, 0.46, 0.02), 0.042, 0.048, BONE_LT, rad=0.032)
        s.box(bone, (lx, 0.05, 0.08), (0.085, 0.045, 0.14), BONE_MID, rad=0.030)

    return s


# =========================================================================
# 10. CUTE BLUE BIRD (5at3k9.jpg) — PLUMP SONGBIRD + HEAD FLOWER + FLAPPING WINGS!
# =========================================================================
def sculpt_cute_bird():
    s = RigSculptor("cute_bird", base_rad=0.032)

    BLUE_LT    = (118, 194, 242)
    BLUE_MID   = (76, 156, 218)
    BLUE_DK    = (48, 108, 174)
    BELLY_CRM  = (252, 236, 206)
    BELLY_SHD  = (236, 198, 162)
    BEAK_ORG   = (244, 164, 52)
    FLOWER_PNK = (248, 134, 152)
    FLOWER_YEL = (254, 224, 96)
    LEAF_GRN   = (84, 186, 82)
    EYE_BLK    = (28, 32, 42)
    EYE_WHT    = (255, 255, 255)

    s.add_bone("body",   (0.0, 0.48, 0.0))
    s.add_bone("wing_l", (-0.28, 0.48, -0.02))
    s.add_bone("wing_r", (0.28, 0.48, -0.02))
    s.add_bone("tail",   (0.0, 0.34, -0.34))

    # --- PLUMP ROUND SONGBIRD BODY (sky-blue crown/back + warm fluffy cream belly!) ---
    def bird_cfn(ux, uy, uz, wp):
        # Fluffy cream belly & cheek mask on front (+Z)
        if uz > 0.16 and uy < 0.32:
            return BELLY_SHD if uy < -0.58 else BELLY_CRM
        return BLUE_LT if uy > 0.25 else BLUE_MID
    s.ellipsoid("body", (0.0, 0.48, 0.0), (0.31, 0.34, 0.34), BLUE_MID, rad=0.034, density=1.2, color_fn=bird_cfn)
    # Cute tuft of feathers on top of head!
    s.capsule("body", (0.0, 0.78, 0.02), (0.0, 0.92, -0.04), 0.065, 0.020, BLUE_LT, rad=0.028)
    # Little pink flower with yellow center & green leaf on top-right of head (+X)!
    s.ellipsoid("body", (0.16, 0.78, 0.14), (0.075, 0.070, 0.040), FLOWER_PNK, rad=0.026)
    s.add_splat("body", (0.16, 0.78, 0.18), 0.026, (0, 0.2, 1), FLOWER_YEL)
    s.add_splat("body", (0.23, 0.73, 0.14), 0.028, (0.3, 0, 1), LEAF_GRN)
    # Cute orange beak & big sparkly dark eyes!
    s.capsule("body", (0.0, 0.57, 0.31), (0.0, 0.56, 0.43), 0.065, 0.022, BEAK_ORG, rad=0.026)
    for side in (-1.0, 1.0):
        s.paint_pixel_grid("body", (side * 0.14, 0.62, 0.31), (1, 0, 0), (0, 1, 0), (side * 0.35, 0.1, 0.93),
            [
                "WK",
                "KK",
            ],
            {"K": EYE_BLK, "W": EYE_WHT}, px_size=0.036, rad=0.030)
    # Tiny orange bird feet & 3 toes!
    for side in (-1.0, 1.0):
        fx = side * 0.12
        s.line("body", (fx, 0.16, 0.0), (fx, 0.04, 0.02), BEAK_ORG, rad=0.024)
        for tx in (-0.06, 0.0, 0.06):
            s.line("body", (fx, 0.04, 0.02), (fx + tx, 0.03, 0.12), BEAK_ORG, rad=0.020)

    # --- SEPARATE FLAPPING FEATHERED WINGS ---
    for bone, side in [("wing_l", -1.0), ("wing_r", 1.0)]:
        s.wing_blade(bone, (side * 0.27, 0.50, 0.04), (side * 0.14, -0.20, -0.26), (0.0, -0.18, -0.14), (side * 0.9, 0.2, 0.1),
                     BLUE_MID, BLUE_DK, rad=0.032)

    # --- SEPARATE WAGGING BLUE TAIL FEATHERS ---
    s.wing_blade("tail", (0.0, 0.34, -0.32), (0.0, 0.14, -0.24), (0.14, 0.0, -0.04), (0, 1, 0), BLUE_MID, BLUE_DK, rad=0.030)
    s.wing_blade("tail", (0.0, 0.34, -0.32), (0.0, 0.14, -0.24), (-0.14, 0.0, -0.04), (0, 1, 0), BLUE_MID, BLUE_DK, rad=0.030)

    return s


# =========================================================================
# 11. RETRO GAME OWL (snwx4c.jpg) — GOLDEN KEY PENDANT + SWIVELING HORNED HEAD!
# =========================================================================
def sculpt_retro_owl():
    s = RigSculptor("retro_owl", base_rad=0.034)

    BRN_TOP    = (148, 98, 62)
    BRN_MID    = (122, 76, 46)
    BRN_DK     = (84, 52, 32)
    BELLY_CRM  = (236, 218, 188)
    GOLD_KEY   = (248, 202, 62)
    EYE_GOLD   = (244, 184, 42)
    PUPIL      = (32, 24, 20)
    BEAK       = (224, 182, 92)
    TALON      = (216, 168, 72)

    s.add_bone("body",   (0.0, 0.56, 0.0))
    s.add_bone("head",   (0.0, 0.84, 0.02))
    s.add_bone("wing_l", (-0.30, 0.66, -0.02))
    s.add_bone("wing_r", (0.30, 0.66, -0.02))

    # --- SPECKLED CREAM BELLY + BROWN FEATHERED BACK + CRISP GOLDEN KEY PENDANT! ---
    def owl_body_cfn(ux, uy, uz, wp):
        if uz > 0.18 and abs(ux) < 0.74:
            # Classic speckled cream owl chest with brown teardrop flecks!
            if (int((ux + 2.0) * 11) + int((uy + 2.0) * 10)) % 4 == 0 and abs(ux) > 0.14:
                return BRN_MID
            return BELLY_CRM
        return BRN_DK if (int((uy + 2.0) * 9) % 2 == 0) else BRN_TOP
    s.ellipsoid("body", (0.0, 0.54, 0.0), (0.31, 0.39, 0.30), BRN_MID, rad=0.036, density=1.2, color_fn=owl_body_cfn)
    # Brown leather collar + CRYSTAL-CLEAR GOLDEN KEY PENDANT stamped on chest!
    s.disc_ring("body", (0.0, 0.80, 0.02), (0, 1, 0), 0.28, BRN_DK, rad=0.030, count=16)
    s.paint_pixel_grid("body", (0.0, 0.64, 0.315), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        [
            ".KKK.",
            ".K.K.",
            "..K..",
            "..KK.",
            "..K..",
            "..KK.",
        ],
        {"K": (GOLD_KEY[0], GOLD_KEY[1], GOLD_KEY[2], 1)}, px_size=0.030, rad=0.026)
    # Tail feathers & golden talons!
    s.capsule("body", (0.0, 0.22, -0.20), (0.0, 0.10, -0.34), 0.16, 0.12, BRN_DK, rad=0.034, sx=1.3, sz=0.4)
    for side in (-1.0, 1.0):
        fx = side * 0.14
        s.line("body", (fx, 0.18, 0.02), (fx, 0.04, 0.04), TALON, rad=0.028)
        for tx in (-0.06, 0.0, 0.06):
            s.line("body", (fx, 0.04, 0.04), (fx + tx, 0.03, 0.15), TALON, rad=0.024)

    # --- SWIVELING HORNED OWL HEAD + BIG GOLDEN EYES + FEATHER EAR TUFTS! ---
    def owl_head_cfn(ux, uy, uz, wp):
        if uz > 0.32 and abs(ux) < 0.72 and uy < 0.38:
            return BELLY_CRM  # Pale owl facial disc
        return BRN_TOP
    s.ellipsoid("head", (0.0, 1.00, 0.02), (0.28, 0.24, 0.25), BRN_TOP, rad=0.035, density=1.2, color_fn=owl_head_cfn)
    # Big piercing golden owl eyes + hooked beak!
    s.paint_pixel_grid("head", (0.0, 1.01, 0.27), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        [
            "GGG...GGG",
            "GPK.B.KPG",
            "GGG.B.GGG",
        ],
        {"G": EYE_GOLD, "P": PUPIL, "K": (255, 248, 220), "B": BEAK}, px_size=0.036, rad=0.030, curve_r=0.28)
    s.capsule("head", (0.0, 0.98, 0.26), (0.0, 0.93, 0.34), 0.042, 0.018, BEAK, rad=0.024)
    # Iconic pointed horned-owl ear tufts!
    for side in (-1.0, 1.0):
        s.capsule("head", (side * 0.18, 1.16, 0.04), (side * 0.30, 1.32, 0.06), 0.068, 0.022, BRN_DK, rad=0.030)

    # --- SEPARATE SPREADING OWL WINGS ---
    for bone, side in [("wing_l", -1.0), ("wing_r", 1.0)]:
        s.wing_blade(bone, (side * 0.28, 0.72, 0.04), (side * 0.14, -0.44, -0.20), (0.0, -0.26, -0.18), (side * 0.92, 0.15, 0.1),
                     BRN_TOP, BRN_DK, rad=0.034)

    return s


# =========================================================================
# 12. ORIGINAL #1: WALKING RED MUSHROOM SPRITE (Bouncy cap + leaf arms + lantern!)
# =========================================================================
def sculpt_mushroom_sprite():
    s = RigSculptor("mushroom_sprite", base_rad=0.036)

    CAP_RED    = (218, 62, 48)
    CAP_DK     = (168, 38, 34)
    SPOT_WHT   = (252, 244, 228)
    GILL_TAN   = (224, 198, 162)
    STEM_CRM   = (248, 234, 212)
    SCARF_GRN  = (96, 152, 74)
    SCARF_DK   = (66, 112, 52)
    LEAF_GRN   = (104, 188, 76)
    BELT_BRN   = (136, 88, 52)
    LANT_GLOW  = (255, 226, 98)

    s.add_bone("body",  (0.0, 0.44, 0.0))
    s.add_bone("cap",   (0.0, 0.76, 0.0))
    s.add_bone("arm_l", (-0.28, 0.50, 0.02))
    s.add_bone("arm_r", (0.28, 0.50, 0.02))
    s.add_bone("leg_l", (-0.14, 0.20, 0.0))
    s.add_bone("leg_r", (0.14, 0.20, 0.0))

    # --- PLUMP CREAM STEM BODY + CUTE FACE + GREEN SCARF + BELT & GLOWING SPORE LANTERN! ---
    s.ellipsoid("body", (0.0, 0.48, 0.0), (0.29, 0.34, 0.27), STEM_CRM, rad=0.038, density=1.15)
    # Adorable sparkly dark eyes & rosy blush cheeks!
    s.paint_pixel_grid("body", (0.0, 0.68, 0.275), (1, 0, 0), (0, 1, 0), (0, 0, 1),
        [
            "WK...KW",
            "KK...KK",
            "P.....P",
        ],
        {"K": (58, 34, 28), "W": (255, 252, 246), "P": (246, 156, 146)}, px_size=0.036, rad=0.030, curve_r=0.28)
    # Woven green moss scarf + dangling front scarf tail!
    s.disc_ring("body", (0.0, 0.55, 0.0), (0, 1, 0), 0.30, SCARF_GRN, rad=0.044, count=16)
    s.capsule("body", (-0.12, 0.52, 0.28), (-0.14, 0.34, 0.30), 0.055, 0.048, SCARF_DK, rad=0.032)
    # Rope belt + tiny glowing golden spore lantern on right hip (+X)!
    s.disc_ring("body", (0.0, 0.34, 0.0), (0, 1, 0), 0.30, BELT_BRN, rad=0.030, count=16)
    s.ellipsoid("body", (0.22, 0.30, 0.22), (0.075, 0.095, 0.075), LANT_GLOW, rad=0.036, flag=1)
    s.disc_ring("body", (0.22, 0.39, 0.22), (0, 1, 0), 0.068, BELT_BRN, rad=0.024, count=8)

    # --- SEPARATE BOUNCING SPOTTED RED TOADSTOOL CAP! ---
    spots = [(0.0, 0.92, 0.28), (-0.65, 0.52, 0.55), (0.65, 0.52, 0.55), (-0.52, 0.60, -0.60), (0.52, 0.60, -0.60), (0.0, 0.62, -0.78), (-0.86, 0.28, -0.05), (0.86, 0.28, -0.05)]
    def cap_cfn(ux, uy, uz, wp):
        if uy < -0.15:
            return GILL_TAN  # Tan mushroom gills underneath!
        for sx, sy, sz in spots:
            if (ux - sx) ** 2 + (uy - sy) ** 2 + (uz - sz) ** 2 < 0.075:
                return SPOT_WHT
        return CAP_RED if uy > 0.2 else CAP_DK
    s.ellipsoid("cap", (0.0, 0.96, 0.0), (0.56, 0.42, 0.54), CAP_RED, rad=0.044, density=1.15, color_fn=cap_cfn, cap_y_min=-0.42)

    # --- SEPARATE WAVING ARMS HOLDING LITTLE GREEN LEAVES! ---
    for bone, side in [("arm_l", -1.0), ("arm_r", 1.0)]:
        s.capsule(bone, (side * 0.26, 0.50, 0.02), (side * 0.44, 0.38, 0.08), 0.068, 0.052, STEM_CRM, rad=0.032)
        s.capsule(bone, (side * 0.44, 0.40, 0.08), (side * 0.58, 0.54, 0.10), 0.065, 0.020, LEAF_GRN, rad=0.028, sx=1.0, sz=0.45)

    # --- SEPARATE STUBBY WALKING FEET ---
    for bone, side in [("leg_l", -1.0), ("leg_r", 1.0)]:
        s.capsule(bone, (side * 0.14, 0.06, 0.02), (side * 0.14, 0.22, 0.0), 0.085, 0.095, STEM_CRM, rad=0.034)

    return s


# =========================================================================
# 13. ORIGINAL #2: AMETHYST CRYSTAL ROCK CRAB (Rounded dome + crystals + claws!)
# =========================================================================
def sculpt_crystal_crab():
    s = RigSculptor("crystal_crab", base_rad=0.044)

    STONE_LT   = (136, 146, 134)
    STONE_MID  = (98, 108, 98)
    STONE_DK   = (66, 74, 68)
    MOSS_GRN   = (108, 148, 72)
    VISOR_BLK  = (26, 30, 34)
    EYE_CYAN   = (96, 248, 255)
    CRYS_LT    = (224, 146, 255)
    CRYS_MID   = (168, 78, 232)
    CRYS_DK    = (114, 46, 178)

    s.add_bone("shell",  (0.0, 0.62, 0.0))
    s.add_bone("claw_l", (-0.36, 0.36, 0.36))
    s.add_bone("claw_r", (0.36, 0.36, 0.36))
    s.add_bone("legs_l", (-0.48, 0.38, 0.0))
    s.add_bone("legs_r", (0.48, 0.38, 0.0))

    # --- ROUNDED MOSSY ARMORED STONE CARAPACE + DARK VISOR + GLOWING CYAN EYES! ---
    def shell_cfn(ux, uy, uz, wp):
        # Dark recessed shadow visor under front brow!
        if uz > 0.55 and -0.45 < uy < 0.05 and abs(ux) < 0.48:
            return VISOR_BLK
        # Moss patches on stone plates
        if uy > 0.15 and math.sin(ux * 6.0 + uz * 5.0) > 0.52:
            return MOSS_GRN
        # Stone plate cracks
        if abs(uy - 0.18) < 0.06 or abs(ux) < 0.05:
            return STONE_DK
        return STONE_LT if uy > 0.2 else STONE_MID
    s.ellipsoid("shell", (0.0, 0.60, 0.0), (0.62, 0.42, 0.56), STONE_MID, rad=0.048, density=1.15, color_fn=shell_cfn, cap_y_min=-0.65)
    # Two fierce glowing cyan eyes peeking under front visor!
    for side in (-1.0, 1.0):
        s.ellipsoid("shell", (side * 0.16, 0.50, 0.54), (0.095, 0.055, 0.045), EYE_CYAN, rad=0.036, flag=1)

    # --- FACETED GLOWING AMETHYST CRYSTAL CROWN ON TOP OF SHELL! ---
    crystals = [
        ((0.0, 0.92, 0.0),   (0.0, 1.56, 0.0),    0.16, 0.03),   # Tall central spire
        ((-0.24, 0.88, 0.04), (-0.36, 1.38, 0.06), 0.12, 0.025),
        ((0.24, 0.88, 0.04),  (0.36, 1.38, 0.06),  0.12, 0.025),
        ((-0.14, 0.86, -0.22), (-0.22, 1.28, -0.30), 0.10, 0.022),
        ((0.14, 0.86, -0.22),  (0.22, 1.28, -0.30),  0.10, 0.022),
        ((0.0, 0.88, 0.22),    (0.0, 1.26, 0.30),    0.10, 0.022),
    ]
    for p0, p1, r0, r1 in crystals:
        s.capsule("shell", p0, p1, r0, r1, CRYS_MID, rad=0.042,
                  color_fn=lambda t, a, wp, n: (CRYS_LT[0], CRYS_LT[1], CRYS_LT[2], 1) if t > 0.65 else (CRYS_MID if t > 0.25 else CRYS_DK))

    # --- SEPARATE HEAVY SNAPPING ROCK PINCER CLAWS! ---
    for bone, side in [("claw_l", -1.0), ("claw_r", 1.0)]:
        s.capsule(bone, (side * 0.42, 0.38, 0.30), (side * 0.44, 0.24, 0.66), 0.12, 0.15, STONE_LT, rad=0.042)
        # Upper & lower curved pincer jaws!
        s.capsule(bone, (side * 0.44, 0.28, 0.66), (side * 0.22, 0.28, 0.86), 0.10, 0.045, STONE_LT, rad=0.038)
        s.capsule(bone, (side * 0.44, 0.18, 0.64), (side * 0.24, 0.16, 0.80), 0.085, 0.040, STONE_DK, rad=0.036)

    # --- SEPARATE SCUTTLING CRAB LEGS (3 per side!) ---
    for bone, side in [("legs_l", -1.0), ("legs_r", 1.0)]:
        for lz in (0.12, -0.14, -0.38):
            s.tube_path(bone, [
                (side * 0.50, 0.38, lz),
                (side * 0.78, 0.32, lz - 0.04),
                (side * 0.84, 0.06, lz - 0.06),
            ], [0.085, 0.072, 0.042], STONE_MID, rad=0.038,
                color_fn=lambda t, a, wp, n: STONE_DK if t > 0.65 else STONE_MID)

    return s
