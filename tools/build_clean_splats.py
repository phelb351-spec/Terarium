#!/usr/bin/env python3
"""
Terarium — Clean Organic 3D Sculpt-to-Gaussian-Splat Generator (.tsplat)
Follows Mert Cobanov's pixelart-gaussiansplat workflow:
  1) Sculpt clean, smooth, organic 3D anatomical geometry with pure locked palettes
     (ZERO noisy 2D JPEG compression speckle!)
  2) Sample dense, uniform, smooth-normal 3D Gaussian Splats onto every surface
  3) Write exact binary TSPL format consumed by SplatBuilder.load_tsplat() in Godot 4.3
"""
import math
import os
import struct

OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "splats")

def hex_rgb(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))

def norm3(x, y, z):
    l = math.sqrt(x*x + y*y + z*z)
    if l < 1e-6:
        return (0.0, 1.0, 0.0)
    return (x/l, y/l, z/l)

class PartCloud:
    def __init__(self, name, pivot=(0.0, 0.0, 0.0)):
        self.name = name
        self.pivot = pivot
        self.splats = []  # (lx, ly, lz, rad, nx, ny, nz, r, g, b, flag)

    def add(self, pos, rad, normal, rgb, flag=0):
        # pos is in rig space -> store relative to part pivot
        lx = pos[0] - self.pivot[0]
        ly = pos[1] - self.pivot[1]
        lz = pos[2] - self.pivot[2]
        nx, ny, nz = norm3(*normal)
        self.splats.append((lx, ly, lz, rad, nx, ny, nz, rgb[0], rgb[1], rgb[2], flag))

    def ellipsoid(self, center, radii, rgb_fn, count=180, rad=0.055, flag=0):
        """Fibonacci-sphere smooth surface sampling — zero holes, zero grid lines!"""
        golden = math.pi * (3.0 - math.sqrt(5.0))
        cx, cy, cz = center
        rx, ry, rz = radii
        for i in range(count):
            t = (i + 0.5) / count
            uy = 1.0 - 2.0 * t
            ring = math.sqrt(max(0.0, 1.0 - uy * uy))
            th = golden * i
            ux = math.cos(th) * ring
            uz = math.sin(th) * ring
            px = cx + ux * rx
            py = cy + uy * ry
            pz = cz + uz * rz
            n = norm3(ux / max(rx, 0.01), uy / max(ry, 0.01), uz / max(rz, 0.01))
            col = rgb_fn(ux, uy, uz, px, py, pz) if callable(rgb_fn) else rgb_fn
            self.add((px, py, pz), rad, n, col, flag)

    def cylinder(self, p0, p1, r0, r1, rgb_fn, rings=10, per_ring=14, rad=0.052, flag=0, cap_ends=True):
        dx, dy, dz = p1[0]-p0[0], p1[1]-p0[1], p1[2]-p0[2]
        length = math.sqrt(dx*dx + dy*dy + dz*dz)
        if length < 1e-5:
            return
        ux, uy, uz = dx/length, dy/length, dz/length
        ref = (0.0, 0.0, 1.0) if abs(uz) < 0.9 else (1.0, 0.0, 0.0)
        # ax = cross(up, ref)
        ax = norm3(uy*ref[2] - uz*ref[1], uz*ref[0] - ux*ref[2], ux*ref[1] - uy*ref[0])
        az = norm3(ax[1]*uz - ax[2]*uy, ax[2]*ux - ax[0]*uz, ax[0]*uy - ax[1]*ux)
        for ri in range(rings):
            t = ri / max(rings - 1, 1)
            cx = p0[0] + dx*t; cy = p0[1] + dy*t; cz = p0[2] + dz*t
            r = r0 + (r1 - r0) * t
            ang_off = ri * 0.42
            for si in range(per_ring):
                a = ang_off + (si / per_ring) * math.tau
                ca, sa = math.cos(a), math.sin(a)
                nx = ax[0]*ca + az[0]*sa
                ny = ax[1]*ca + az[1]*sa
                nz = ax[2]*ca + az[2]*sa
                px, py, pz = cx + nx*r, cy + ny*r, cz + nz*r
                col = rgb_fn(t, a, px, py, pz) if callable(rgb_fn) else rgb_fn
                self.add((px, py, pz), rad, (nx, ny, nz), col, flag)
        if cap_ends:
            col0 = rgb_fn(0.0, 0.0, *p0) if callable(rgb_fn) else rgb_fn
            col1 = rgb_fn(1.0, 0.0, *p1) if callable(rgb_fn) else rgb_fn
            self.add(p0, max(rad, r0 * 0.95), (-ux, -uy, -uz), col0, flag)
            self.add(p1, max(rad, r1 * 0.95), (ux, uy, uz), col1, flag)

    def curve_tube(self, pts, radii, rgb, segs=6, per_ring=10, rad=0.046, flag=0):
        for i in range(len(pts) - 1):
            p0, p1 = pts[i], pts[i+1]
            r0, r1 = radii[i], radii[i+1]
            self.cylinder(p0, p1, r0, r1, rgb, rings=segs, per_ring=per_ring, rad=rad, flag=flag, cap_ends=(i==len(pts)-2))

def write_tsplat(filename, parts):
    path = os.path.join(OUT_DIR, filename)
    total = sum(len(p.splats) for p in parts)
    with open(path, "wb") as f:
        f.write(b"TSPL")
        f.write(struct.pack("<H", len(parts)))
        for p in parts:
            nb = p.name.encode("utf-8")
            f.write(struct.pack("<B", len(nb)))
            f.write(nb)
            f.write(struct.pack("<fff", *p.pivot))
            f.write(struct.pack("<I", len(p.splats)))
            for (lx, ly, lz, rad, nx, ny, nz, r, g, b, fl) in p.splats:
                ix = max(-32767, min(32767, int(round(lx * 1000.0))))
                iy = max(-32767, min(32767, int(round(ly * 1000.0))))
                iz = max(-32767, min(32767, int(round(lz * 1000.0))))
                ir = max(1, min(255, int(round(rad / 0.002))))
                inx = max(-127, min(127, int(round(nx * 127.0))))
                iny = max(-127, min(127, int(round(ny * 127.0))))
                inz = max(-127, min(127, int(round(nz * 127.0))))
                f.write(struct.pack("<hhhBbbbBBBB", ix, iy, iz, ir, inx, iny, inz, r, g, b, fl))
    print(f"Wrote {filename}: {len(parts)} parts, {total} clean splats ({os.path.getsize(path)//1024} KB)")


# =========================================================================
# 1. ZELDA COW — Unmistakable cute pastoral spotted cow w/ curved horns & golden bell!
# =========================================================================
def build_zelda_cow():
    CREAM = hex_rgb("#F7F3EA")
    SPOT  = hex_rgb("#3C2B24")
    SNOUT = hex_rgb("#F4AEB4")
    NOSE  = hex_rgb("#7A3E46")
    HORN  = hex_rgb("#EDE2C4")
    HORN_T= hex_rgb("#9E8864")
    EYE   = hex_rgb("#1E1818")
    WHITE = hex_rgb("#FFFFFF")
    COLLAR= hex_rgb("#C8342E")
    GOLD  = hex_rgb("#F2C438")
    HOOF  = hex_rgb("#2E2420")
    UDDER = hex_rgb("#F2B8BE")

    def cow_body_col(ux, uy, uz, px, py, pz):
        # Clean bold organic cow patches (NEVER noisy speckles!)
        if (px - 0.24)**2 + (py - 0.88)**2 + (pz + 0.14)**2 < 0.12:
            return SPOT
        if (px + 0.26)**2 + (py - 0.80)**2 + (pz - 0.18)**2 < 0.11:
            return SPOT
        if (px + 0.14)**2 + (py - 0.96)**2 + (pz + 0.42)**2 < 0.09:
            return SPOT
        return CREAM

    body = PartCloud("body", (0.0, 0.78, 0.0))
    body.ellipsoid((0.0, 0.80, -0.05), (0.42, 0.34, 0.62), cow_body_col, count=520, rad=0.064)
    # Cute pink udder underneath
    body.ellipsoid((0.0, 0.48, -0.26), (0.16, 0.10, 0.16), UDDER, count=60, rad=0.048)
    # Red collar around neck
    body.cylinder((0.0, 0.84, 0.44), (0.0, 0.88, 0.56), 0.29, 0.27, COLLAR, rings=5, per_ring=20, rad=0.052, cap_ends=False)

    head = PartCloud("head", (0.0, 0.96, 0.52))
    def cow_head_col(ux, uy, uz, px, py, pz):
        # Left eye patch (iconic spotted cow!)
        if px < -0.04 and py > 0.92 and pz > 0.60 and (px + 0.18)**2 + (py - 1.04)**2 < 0.042:
            return SPOT
        return CREAM
    head.ellipsoid((0.0, 0.98, 0.74), (0.28, 0.27, 0.28), cow_head_col, count=300, rad=0.055)
    # Fluffy hair tuft on forehead
    head.ellipsoid((0.0, 1.24, 0.76), (0.15, 0.09, 0.13), CREAM, count=65, rad=0.046)
    # Big adorable rounded pink snout!
    head.ellipsoid((0.0, 0.84, 0.96), (0.24, 0.15, 0.16), SNOUT, count=160, rad=0.050)
    # Two clear dark nostrils
    head.ellipsoid((-0.09, 0.85, 1.10), (0.038, 0.032, 0.025), NOSE, count=18, rad=0.032)
    head.ellipsoid(( 0.09, 0.85, 1.10), (0.038, 0.032, 0.025), NOSE, count=18, rad=0.032)
    # Expressive dark eyes + bright white sparkle
    for sx in (-1.0, 1.0):
        head.ellipsoid((sx * 0.18, 1.02, 0.96), (0.055, 0.065, 0.040), EYE, count=26, rad=0.035)
        head.add((sx * 0.17, 1.05, 1.00), 0.024, (0, 0, 1), WHITE, flag=1)
        # Floppy ears (dark brown on left, cream on right!)
        ear_c = SPOT if sx < 0 else CREAM
        head.ellipsoid((sx * 0.36, 1.08, 0.68), (0.14, 0.06, 0.08), ear_c, count=48, rad=0.044)
        # Curved upward ivory horns!
        head.curve_tube(
            [(sx * 0.18, 1.18, 0.68), (sx * 0.33, 1.28, 0.66), (sx * 0.38, 1.44, 0.68)],
            [0.065, 0.052, 0.026],
            lambda t, a, x, y, z: HORN_T if t > 0.65 else HORN,
            segs=6, per_ring=10, rad=0.042
        )

    bell = PartCloud("bell", (0.0, 0.72, 0.60))
    bell.cylinder((0.0, 0.70, 0.62), (0.0, 0.50, 0.64), 0.06, 0.12, GOLD, rings=6, per_ring=12, rad=0.044)
    bell.ellipsoid((0.0, 0.47, 0.64), (0.05, 0.05, 0.05), hex_rgb("#B8861B"), count=20, rad=0.034)

    tail = PartCloud("tail", (0.0, 0.88, -0.64))
    tail.curve_tube([(0.0, 0.88, -0.64), (0.0, 0.68, -0.76), (0.0, 0.46, -0.78)], [0.036, 0.030, 0.026], CREAM, segs=5, per_ring=8, rad=0.036)
    tail.ellipsoid((0.0, 0.42, -0.78), (0.07, 0.09, 0.07), SPOT, count=36, rad=0.040)

    legs = []
    for name, lx, lz in [("leg_fl", -0.22, 0.34), ("leg_fr", 0.22, 0.34), ("leg_bl", -0.22, -0.40), ("leg_br", 0.22, -0.40)]:
        lp = PartCloud(name, (lx, 0.52, lz))
        lp.cylinder((lx, 0.52, lz), (lx, 0.14, lz), 0.11, 0.09, CREAM, rings=7, per_ring=12, rad=0.048)
        lp.cylinder((lx, 0.14, lz), (lx, 0.02, lz), 0.095, 0.10, HOOF, rings=4, per_ring=12, rad=0.046)
        legs.append(lp)

    write_tsplat("zelda_cow.tsplat", [body, head, bell, tail] + legs)


# =========================================================================
# 2. ANCIENT MECH GOLEM — Clean mossy bronze guardian w/ glowing cyan core & amber lantern!
# =========================================================================
def build_mech_golem():
    BRONZE = hex_rgb("#786E5C")
    DARK   = hex_rgb("#4A443B")
    MOSS   = hex_rgb("#4F8A42")
    BRASS  = hex_rgb("#C99A3E")
    CYAN   = hex_rgb("#68F0FF")
    AMBER  = hex_rgb("#FFD858")

    def golem_col(ux, uy, uz, px, py, pz):
        if uy > 0.45 and math.sin(px * 9.0 + pz * 7.0) > 0.0:
            return MOSS
        return BRONZE

    torso = PartCloud("torso", (0.0, 1.35, 0.0))
    torso.ellipsoid((0.0, 1.48, 0.0), (0.52, 0.46, 0.36), golem_col, count=420, rad=0.068)
    torso.cylinder((0.0, 1.06, 0.0), (0.0, 0.90, 0.0), 0.28, 0.32, DARK, rings=5, per_ring=14, rad=0.058)
    # Glowing cyan chest furnace core
    torso.ellipsoid((0.0, 1.46, 0.34), (0.17, 0.18, 0.08), CYAN, count=64, rad=0.046, flag=1)
    # Rounded mossy shoulder pauldrons
    for sx in (-1.0, 1.0):
        torso.ellipsoid((sx * 0.62, 1.78, 0.0), (0.24, 0.22, 0.24), golem_col, count=110, rad=0.058)

    head = PartCloud("head", (0.0, 1.96, 0.04))
    head.cylinder((0.0, 1.96, 0.04), (0.0, 2.34, 0.04), 0.22, 0.20, BRONZE, rings=7, per_ring=16, rad=0.054)
    head.ellipsoid((0.0, 2.40, 0.04), (0.28, 0.10, 0.28), MOSS, count=85, rad=0.052)
    head.ellipsoid((-0.08, 2.16, 0.23), (0.05, 0.05, 0.03), CYAN, count=18, rad=0.034, flag=1)
    head.ellipsoid(( 0.08, 2.16, 0.23), (0.05, 0.05, 0.03), CYAN, count=18, rad=0.034, flag=1)

    gear_f = PartCloud("gear_f", (0.24, 1.62, 0.34))
    gear_f.cylinder((0.24, 1.62, 0.30), (0.24, 1.62, 0.38), 0.16, 0.16, BRASS, rings=3, per_ring=14, rad=0.042)
    gear_b = PartCloud("gear_b", (-0.22, 1.68, -0.34))
    gear_b.cylinder((-0.22, 1.68, -0.30), (-0.22, 1.68, -0.38), 0.18, 0.18, BRASS, rings=3, per_ring=14, rad=0.044)

    bell = PartCloud("bell", (-0.42, 2.02, 0.12))
    bell.cylinder((-0.42, 2.02, 0.12), (-0.42, 1.84, 0.12), 0.06, 0.11, BRASS, rings=4, per_ring=10, rad=0.040)

    arm_heavy = PartCloud("arm_heavy", (0.76, 1.70, 0.0))
    arm_heavy.cylinder((0.76, 1.68, 0.0), (0.82, 1.15, 0.06), 0.16, 0.19, BRONZE, rings=8, per_ring=14, rad=0.058)
    arm_heavy.ellipsoid((0.84, 0.94, 0.10), (0.24, 0.26, 0.24), DARK, count=140, rad=0.060)

    arm_lantern = PartCloud("arm_lantern", (-0.72, 1.70, 0.0))
    arm_lantern.cylinder((-0.72, 1.68, 0.0), (-0.74, 1.06, 0.08), 0.14, 0.12, BRONZE, rings=8, per_ring=12, rad=0.052)

    lantern = PartCloud("lantern", (-0.74, 1.02, 0.10))
    lantern.cylinder((-0.74, 0.96, 0.10), (-0.74, 0.68, 0.10), 0.12, 0.11, AMBER, rings=5, per_ring=12, rad=0.046, flag=1)
    lantern.ellipsoid((-0.74, 0.98, 0.10), (0.14, 0.06, 0.14), DARK, count=36, rad=0.042)
    lantern.ellipsoid((-0.74, 0.64, 0.10), (0.13, 0.05, 0.13), DARK, count=30, rad=0.040)

    leg_l = PartCloud("leg_l", (-0.28, 0.88, 0.0))
    leg_l.cylinder((-0.28, 0.88, 0.0), (-0.30, 0.12, 0.0), 0.16, 0.14, BRONZE, rings=8, per_ring=14, rad=0.058)
    leg_l.ellipsoid((-0.30, 0.08, 0.08), (0.18, 0.10, 0.24), DARK, count=64, rad=0.054)

    leg_r = PartCloud("leg_r", (0.28, 0.88, 0.0))
    leg_r.cylinder((0.28, 0.88, 0.0), (0.30, 0.12, 0.0), 0.16, 0.14, BRONZE, rings=8, per_ring=14, rad=0.058)
    leg_r.ellipsoid((0.30, 0.08, 0.08), (0.18, 0.10, 0.24), DARK, count=64, rad=0.054)

    write_tsplat("mech_golem.tsplat", [torso, head, gear_f, gear_b, bell, arm_heavy, arm_lantern, lantern, leg_l, leg_r])


# =========================================================================
# 3. FLOATING SCARECROW — Clean burlap head, pointed hat, tattered indigo cloak & lantern!
# =========================================================================
def build_floating_scarecrow():
    CLOAK = hex_rgb("#3C4664")
    PATCH = hex_rgb("#6E4E38")
    SACK  = hex_rgb("#C9A66B")
    HAT   = hex_rgb("#5A4232")
    GLOW  = hex_rgb("#FFB840")
    WOOD  = hex_rgb("#6A482E")

    body = PartCloud("body", (0.0, 0.85, 0.0))
    body.cylinder((0.0, 1.30, 0.0), (0.0, 0.35, 0.0), 0.24, 0.40, lambda t, a, x, y, z: PATCH if t > 0.68 and math.sin(a * 3.0) > 0.3 else CLOAK, rings=11, per_ring=18, rad=0.058)
    # Glowing amber rune on chest
    body.ellipsoid((0.0, 1.06, 0.26), (0.08, 0.10, 0.05), GLOW, count=30, rad=0.038, flag=1)

    head = PartCloud("head", (0.0, 1.42, 0.0))
    head.ellipsoid((0.0, 1.54, 0.0), (0.22, 0.22, 0.22), SACK, count=180, rad=0.050)
    head.ellipsoid((-0.08, 1.56, 0.21), (0.045, 0.045, 0.03), GLOW, count=16, rad=0.032, flag=1)
    head.ellipsoid(( 0.08, 1.56, 0.21), (0.045, 0.045, 0.03), GLOW, count=16, rad=0.032, flag=1)
    # Wide-brimmed crooked wizard/scarecrow hat
    head.ellipsoid((0.0, 1.72, 0.0), (0.44, 0.06, 0.44), HAT, count=110, rad=0.052)
    head.curve_tube([(0.0, 1.74, 0.0), (0.04, 1.98, -0.02), (0.16, 2.22, -0.08)], [0.22, 0.14, 0.04], HAT, segs=5, per_ring=12, rad=0.048)

    arm_l = PartCloud("arm_l", (-0.26, 1.24, 0.0))
    arm_l.cylinder((-0.26, 1.24, 0.0), (-0.82, 1.20, 0.04), 0.11, 0.07, CLOAK, rings=7, per_ring=10, rad=0.048)
    arm_r = PartCloud("arm_r", (0.26, 1.24, 0.0))
    arm_r.cylinder((0.26, 1.24, 0.0), (0.82, 1.20, 0.04), 0.11, 0.07, CLOAK, rings=7, per_ring=10, rad=0.048)

    lantern = PartCloud("lantern", (-0.78, 1.16, 0.04))
    lantern.cylinder((-0.78, 1.10, 0.04), (-0.78, 0.84, 0.04), 0.09, 0.08, GLOW, rings=5, per_ring=10, rad=0.042, flag=1)
    lantern.ellipsoid((-0.78, 1.12, 0.04), (0.11, 0.05, 0.11), WOOD, count=24, rad=0.038)

    write_tsplat("floating_scarecrow.tsplat", [body, head, arm_l, arm_r, lantern])


# =========================================================================
# 4. RETRO FOX — Clean vibrant orange fox w/ white chest, leaf pendant & fluffy tail!
# =========================================================================
def build_retro_fox():
    ORANGE = hex_rgb("#E26828")
    CREAM  = hex_rgb("#FAF2E4")
    DARK   = hex_rgb("#2E221E")
    LEAF   = hex_rgb("#4EC458")

    body = PartCloud("body", (0.0, 0.46, 0.0))
    body.ellipsoid((0.0, 0.48, -0.04), (0.24, 0.22, 0.40), lambda ux, uy, uz, px, py, pz: CREAM if (uz > 0.35 and uy < 0.2) else ORANGE, count=300, rad=0.052)
    # Green leaf pendant on chest!
    body.ellipsoid((0.0, 0.44, 0.35), (0.06, 0.08, 0.04), LEAF, count=22, rad=0.032)

    head = PartCloud("head", (0.0, 0.68, 0.30))
    head.ellipsoid((0.0, 0.72, 0.42), (0.22, 0.19, 0.22), lambda ux, uy, uz, px, py, pz: CREAM if uy < -0.25 else ORANGE, count=200, rad=0.048)
    # Pointed snout + black nose
    head.cylinder((0.0, 0.66, 0.56), (0.0, 0.64, 0.74), 0.11, 0.05, CREAM, rings=5, per_ring=10, rad=0.040)
    head.ellipsoid((0.0, 0.65, 0.75), (0.04, 0.035, 0.035), DARK, count=14, rad=0.028)
    for sx in (-1.0, 1.0):
        head.ellipsoid((sx * 0.11, 0.75, 0.60), (0.036, 0.042, 0.028), DARK, count=16, rad=0.028)
        # Tall pointy ears
        head.curve_tube([(sx * 0.14, 0.86, 0.38), (sx * 0.18, 1.06, 0.40)], [0.08, 0.02], lambda t, a, x, y, z: DARK if t > 0.72 else ORANGE, segs=5, per_ring=10, rad=0.038)

    tail = PartCloud("tail", (0.0, 0.52, -0.42))
    tail.curve_tube([(0.0, 0.52, -0.42), (0.0, 0.64, -0.68), (0.0, 0.76, -0.92)], [0.09, 0.15, 0.06], lambda t, a, x, y, z: CREAM if t > 0.62 else ORANGE, segs=6, per_ring=12, rad=0.048)

    legs = []
    for name, lx, lz in [("leg_fl", -0.13, 0.20), ("leg_fr", 0.13, 0.20), ("leg_bl", -0.13, -0.24), ("leg_br", 0.13, -0.24)]:
        lp = PartCloud(name, (lx, 0.34, lz))
        lp.cylinder((lx, 0.34, lz), (lx, 0.14, lz), 0.07, 0.06, ORANGE, rings=5, per_ring=10, rad=0.040)
        lp.cylinder((lx, 0.14, lz), (lx, 0.02, lz), 0.06, 0.055, DARK, rings=4, per_ring=10, rad=0.038)
        legs.append(lp)

    write_tsplat("retro_fox.tsplat", [body, head, tail] + legs)


# =========================================================================
# 5. RETRO ZOMBIE — Clean mossy-green zombie w/ torn blue tunic & glowing eyes!
# =========================================================================
def build_retro_zombie():
    SKIN  = hex_rgb("#7BA378")
    HAIR  = hex_rgb("#2C342E")
    TUNIC = hex_rgb("#426288")
    PANTS = hex_rgb("#6A4E3C")
    EYE   = hex_rgb("#D8FF9A")

    torso = PartCloud("torso", (0.0, 0.92, 0.0))
    torso.ellipsoid((0.0, 1.06, 0.0), (0.28, 0.32, 0.18), TUNIC, count=220, rad=0.052)

    head = PartCloud("head", (0.0, 1.38, 0.0))
    head.ellipsoid((0.0, 1.56, 0.0), (0.23, 0.24, 0.22), lambda ux, uy, uz, px, py, pz: HAIR if uy > 0.45 else SKIN, count=200, rad=0.048)
    head.ellipsoid((-0.08, 1.56, 0.21), (0.04, 0.04, 0.03), EYE, count=14, rad=0.030, flag=1)
    head.ellipsoid(( 0.08, 1.56, 0.21), (0.04, 0.04, 0.03), EYE, count=14, rad=0.030, flag=1)

    arm_l = PartCloud("arm_l", (-0.34, 1.28, 0.0))
    arm_l.cylinder((-0.34, 1.28, 0.0), (-0.36, 1.22, 0.56), 0.10, 0.08, lambda t, a, x, y, z: TUNIC if t < 0.4 else SKIN, rings=7, per_ring=10, rad=0.046)
    arm_r = PartCloud("arm_r", (0.34, 1.28, 0.0))
    arm_r.cylinder((0.34, 1.28, 0.0), (0.36, 1.22, 0.56), 0.10, 0.08, lambda t, a, x, y, z: TUNIC if t < 0.4 else SKIN, rings=7, per_ring=10, rad=0.046)

    leg_l = PartCloud("leg_l", (-0.14, 0.72, 0.0))
    leg_l.cylinder((-0.14, 0.72, 0.0), (-0.14, 0.04, 0.0), 0.11, 0.09, lambda t, a, x, y, z: SKIN if t > 0.82 else PANTS, rings=7, per_ring=10, rad=0.048)
    leg_r = PartCloud("leg_r", (0.14, 0.72, 0.0))
    leg_r.cylinder((0.14, 0.72, 0.0), (0.14, 0.04, 0.0), 0.11, 0.09, lambda t, a, x, y, z: SKIN if t > 0.82 else PANTS, rings=7, per_ring=10, rad=0.048)

    write_tsplat("retro_zombie.tsplat", [torso, head, arm_l, arm_r, leg_l, leg_r])


# =========================================================================
# 6. SKELETON CROSSBOW — Clean ivory bone archer w/ red cloth & crossbow!
# =========================================================================
def build_skeleton_crossbow():
    BONE  = hex_rgb("#ECE6D4")
    DARK  = hex_rgb("#262224")
    CLOTH = hex_rgb("#8C2D2E")
    WOOD  = hex_rgb("#7A4E2A")
    STEEL = hex_rgb("#9AA4B2")

    torso = PartCloud("torso", (0.0, 0.96, 0.0))
    torso.cylinder((0.0, 1.34, 0.0), (0.0, 0.86, 0.0), 0.22, 0.16, BONE, rings=7, per_ring=14, rad=0.048)
    torso.ellipsoid((0.0, 0.78, 0.0), (0.22, 0.14, 0.16), CLOTH, count=80, rad=0.048)

    head = PartCloud("head", (0.0, 1.40, 0.0))
    head.ellipsoid((0.0, 1.58, 0.0), (0.21, 0.22, 0.21), BONE, count=180, rad=0.046)
    head.ellipsoid((-0.07, 1.58, 0.20), (0.048, 0.052, 0.03), DARK, count=16, rad=0.030)
    head.ellipsoid(( 0.07, 1.58, 0.20), (0.048, 0.052, 0.03), DARK, count=16, rad=0.030)

    arm_l = PartCloud("arm_l", (-0.28, 1.28, 0.0))
    arm_l.cylinder((-0.28, 1.28, 0.0), (-0.18, 1.12, 0.40), 0.065, 0.055, BONE, rings=6, per_ring=8, rad=0.040)
    arm_r = PartCloud("arm_r", (0.28, 1.28, 0.0))
    arm_r.cylinder((0.28, 1.28, 0.0), (0.18, 1.12, 0.40), 0.065, 0.055, BONE, rings=6, per_ring=8, rad=0.040)

    crossbow = PartCloud("crossbow", (0.0, 1.12, 0.44))
    crossbow.cylinder((0.0, 1.12, 0.24), (0.0, 1.12, 0.78), 0.055, 0.045, WOOD, rings=7, per_ring=8, rad=0.038)
    crossbow.curve_tube([(-0.44, 1.12, 0.62), (0.0, 1.12, 0.76), (0.44, 1.12, 0.62)], [0.035, 0.045, 0.035], STEEL, segs=6, per_ring=8, rad=0.036)

    leg_l = PartCloud("leg_l", (-0.12, 0.74, 0.0))
    leg_l.cylinder((-0.12, 0.74, 0.0), (-0.13, 0.04, 0.0), 0.065, 0.055, BONE, rings=7, per_ring=8, rad=0.040)
    leg_r = PartCloud("leg_r", (0.12, 0.74, 0.0))
    leg_r.cylinder((0.12, 0.74, 0.0), (0.13, 0.04, 0.0), 0.065, 0.055, BONE, rings=7, per_ring=8, rad=0.040)

    write_tsplat("skeleton_crossbow.tsplat", [torso, head, arm_l, arm_r, crossbow, leg_l, leg_r])


# =========================================================================
# 7. CRYSTAL CRAB — Smooth stone-armored crab w/ glowing purple amethyst spires & cyan eyes!
# =========================================================================
def build_crystal_crab():
    SHELL = hex_rgb("#68746E")
    DARK  = hex_rgb("#262C2E")
    CRYS  = hex_rgb("#B258F8")
    CRYS2 = hex_rgb("#DF9EFF")
    EYE   = hex_rgb("#62F2FF")

    shell = PartCloud("shell", (0.0, 0.36, 0.0))
    shell.ellipsoid((0.0, 0.38, 0.0), (0.46, 0.24, 0.38), SHELL, count=300, rad=0.056)
    # Dark visor recess + glowing cyan eyes
    shell.ellipsoid((0.0, 0.30, 0.32), (0.26, 0.10, 0.08), DARK, count=60, rad=0.042)
    shell.ellipsoid((-0.12, 0.31, 0.39), (0.055, 0.045, 0.03), EYE, count=18, rad=0.032, flag=1)
    shell.ellipsoid(( 0.12, 0.31, 0.39), (0.055, 0.045, 0.03), EYE, count=18, rad=0.032, flag=1)
    # Amethyst crystal crown spires!
    for cx, cz, h in [(0.0, -0.02, 0.50), (-0.18, 0.04, 0.38), (0.18, 0.04, 0.38), (-0.10, -0.14, 0.34), (0.12, -0.14, 0.36)]:
        shell.cylinder((cx, 0.56, cz), (cx * 1.15, 0.56 + h, cz), 0.10, 0.02, lambda t, a, x, y, z: CRYS2 if t > 0.65 else CRYS, rings=6, per_ring=10, rad=0.044, flag=1)

    claw_l = PartCloud("claw_l", (-0.42, 0.28, 0.24))
    claw_l.ellipsoid((-0.52, 0.26, 0.44), (0.15, 0.12, 0.18), SHELL, count=85, rad=0.046)
    claw_r = PartCloud("claw_r", (0.42, 0.28, 0.24))
    claw_r.ellipsoid(( 0.52, 0.26, 0.44), (0.15, 0.12, 0.18), SHELL, count=85, rad=0.046)

    legs_l = PartCloud("legs_l", (-0.40, 0.24, 0.0))
    legs_r = PartCloud("legs_r", ( 0.40, 0.24, 0.0))
    for lz in (-0.16, 0.0, 0.16):
        legs_l.curve_tube([(-0.40, 0.26, lz), (-0.60, 0.22, lz), (-0.66, 0.04, lz)], [0.055, 0.050, 0.035], SHELL, segs=4, per_ring=8, rad=0.038)
        legs_r.curve_tube([( 0.40, 0.26, lz), ( 0.60, 0.22, lz), ( 0.66, 0.04, lz)], [0.055, 0.050, 0.035], SHELL, segs=4, per_ring=8, rad=0.038)

    write_tsplat("crystal_crab.tsplat", [shell, claw_l, claw_r, legs_l, legs_r])

if __name__ == "__main__":
    build_zelda_cow()
    build_mech_golem()
    build_floating_scarecrow()
    build_retro_fox()
    build_retro_zombie()
    build_skeleton_crossbow()
    build_crystal_crab()
    print("ALL 7 CLEAN 3D GAUSSIAN SPLAT MODELS GENERATED!")
