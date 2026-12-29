#!/usr/bin/env python3
"""
TERARIUM v0.14 — PRO 3D ANATOMICAL GAUSSIAN SPLAT SCULPTING LIBRARY
Builds TRUE multi-part, closed, cleanly separated 3D anatomical characters
with curated 16-bit pixel-art palettes (ZERO JPEG noise, ZERO fused limbs,
ZERO flat 2D cutouts!) and exports compact rigged binary .tsplat files.

Every bone is a complete 3D object with its own pivot and parent-child bone
hierarchy (stored via standard flat pivot offsets or true parented bones in Godot),
allowing wide ±60-110 degree expressive animations without tearing!
"""

import os
import math
import struct
from PIL import Image, ImageDraw

OUT_DIR = "/home/antigravity/phelb351-spec/Terarium/assets/splats"


def clamp(v, lo, hi):
    return lo if v < lo else (hi if v > hi else v)


def lerp(a, b, t):
    return a + (b - a) * t


def lerp_col(c0, c1, t):
    t = clamp(t, 0.0, 1.0)
    return (
        int(round(c0[0] + (c1[0] - c0[0]) * t)),
        int(round(c0[1] + (c1[1] - c0[1]) * t)),
        int(round(c0[2] + (c1[2] - c0[2]) * t)),
    )


def v_add(a, b): return (a[0] + b[0], a[1] + b[1], a[2] + b[2])
def v_sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def v_mul(a, s): return (a[0] * s, a[1] * s, a[2] * s)
def v_dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )
def v_len(a): return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])
def v_norm(a):
    l = v_len(a)
    return (a[0] / l, a[1] / l, a[2] / l) if l > 1e-6 else (0.0, 1.0, 0.0)


class RigSculptor:
    """High-density 3D anatomical Gaussian Splat sculptor for one rigged creature."""

    def __init__(self, cid, base_rad=0.042):
        self.cid = cid
        self.base_rad = base_rad
        self.pivots = {}  # part_name -> (px, py, pz) in creature world coordinates
        self.parts = {}   # part_name -> list of (lx, ly, lz, rad, nx, ny, nz, r, g, b, flag)

    def add_bone(self, name, pivot):
        self.pivots[name] = (float(pivot[0]), float(pivot[1]), float(pivot[2]))
        if name not in self.parts:
            self.parts[name] = []

    def add_splat(self, bone, world_pos, rad, normal, col, flag=0):
        """Adds one splat in creature world coordinates; automatically stored relative to bone pivot."""
        pv = self.pivots[bone]
        n = v_norm(normal)
        self.parts[bone].append((
            world_pos[0] - pv[0],
            world_pos[1] - pv[1],
            world_pos[2] - pv[2],
            rad, n[0], n[1], n[2],
            int(clamp(col[0], 0, 255)),
            int(clamp(col[1], 0, 255)),
            int(clamp(col[2], 0, 255)),
            int(flag),
        ))

    def ellipsoid(self, bone, center, radii, col, rad=None, density=1.0, flag=0, color_fn=None, cap_y_min=-1.0, cap_y_max=1.0):
        """
        Dense surface-uniform Fibonacci ellipsoid!
        Automatically computes exact splat count from surface area so coverage is 100% solid & uniform
        with ZERO bald spots and ZERO excessive splat waste!
        color_fn(ux, uy, uz, world_pos) -> (r,g,b) or (r,g,b,flag) or None (to skip/cut out!).
        """
        r = rad if rad is not None else self.base_rad
        rx, ry, rz = radii
        # Knud Thomsen surface area approximation
        p = 1.6075
        area = 4.0 * math.pi * (((rx * ry) ** p + (rx * rz) ** p + (ry * rz) ** p) / 3.0) ** (1.0 / p)
        # Spacing ~ 1.15 * r -> splat area ~ pi * r^2; overlap factor 1.55 guarantees airtight shell
        count = max(18, int(round((area / (r * r * 1.65)) * density)))
        golden = math.pi * (3.0 - math.sqrt(5.0))
        for i in range(count):
            t = (i + 0.5) / float(count)
            uy = 1.0 - 2.0 * t
            if uy < cap_y_min or uy > cap_y_max:
                continue
            ring = math.sqrt(max(0.0, 1.0 - uy * uy))
            th = golden * i
            ux = math.cos(th) * ring
            uz = math.sin(th) * ring
            wp = (center[0] + ux * rx, center[1] + uy * ry, center[2] + uz * rz)
            n = v_norm((ux / max(rx, 1e-4), uy / max(ry, 1e-4), uz / max(rz, 1e-4)))
            c = col
            fl = flag
            if color_fn is not None:
                res = color_fn(ux, uy, uz, wp)
                if res is None:
                    continue
                if len(res) == 4:
                    c, fl = (res[0], res[1], res[2]), res[3]
                else:
                    c = res
            self.add_splat(bone, wp, r, n, c, fl)

    def capsule(self, bone, p0, p1, r0, r1, col, rad=None, density=1.0, flag=0, color_fn=None, cap0=True, cap1=True, sx=1.0, sz=1.0):
        """Smooth tapered 3D limb / tube / skirt / hat cone / horn / torso from p0 to p1 with rounded end caps!"""
        r = rad if rad is not None else self.base_rad
        diff = v_sub(p1, p0)
        length = v_len(diff)
        if length < 1e-5:
            return
        up = v_mul(diff, 1.0 / length)
        ref = (0.0, 0.0, 1.0) if abs(up[2]) < 0.9 else (1.0, 0.0, 0.0)
        ax = v_norm(v_cross(up, ref))
        az = v_norm(v_cross(ax, up))

        step = r * 1.12 / max(0.5, density)
        rings = max(3, int(math.ceil(length / step)) + 1)
        for ri in range(rings):
            t = ri / float(rings - 1)
            c_pt = (lerp(p0[0], p1[0], t), lerp(p0[1], p1[1], t), lerp(p0[2], p1[2], t))
            rad_ring = lerp(r0, r1, t)
            circ = 2.0 * math.pi * rad_ring * 0.5 * (sx + sz)
            n_seg = max(6, int(round(circ / (r * 1.15 / max(0.5, density)))))
            ang_off = (ri % 2) * (math.pi / n_seg)
            for si in range(n_seg):
                a = ang_off + (si / float(n_seg)) * math.tau
                ca, sa = math.cos(a), math.sin(a)
                d_vec = v_add(v_mul(ax, ca * sx), v_mul(az, sa * sz))
                wp = v_add(c_pt, v_mul(d_vec, rad_ring))
                n = v_norm(d_vec)
                c = col
                fl = flag
                if color_fn is not None:
                    res = color_fn(t, a, wp, n)
                    if res is None:
                        continue
                    if len(res) == 4:
                        c, fl = (res[0], res[1], res[2]), res[3]
                    else:
                        c = res
                self.add_splat(bone, wp, r, n, c, fl)

        if cap0 and r0 > r * 0.5:
            self.ellipsoid(bone, p0, (r0 * sx, r0 * 0.85, r0 * sz), col, rad=r, density=density * 0.8, flag=flag,
                           color_fn=(lambda ux, uy, uz, wp: color_fn(0.0, math.atan2(uz, ux), wp, (ux, uy, uz))) if color_fn else None)
        if cap1 and r1 > r * 0.5:
            self.ellipsoid(bone, p1, (r1 * sx, r1 * 0.85, r1 * sz), col, rad=r, density=density * 0.8, flag=flag,
                           color_fn=(lambda ux, uy, uz, wp: color_fn(1.0, math.atan2(uz, ux), wp, (ux, uy, uz))) if color_fn else None)

    def tube_path(self, bone, pts, radii, col, rad=None, density=1.0, flag=0, color_fn=None, cap_end=True):
        """Smooth multi-segment curved 3D tube (tails, horns, antlers, broom, vines, hair curls, tentacles!)."""
        r = rad if rad is not None else self.base_rad
        n_pts = len(pts)
        if n_pts < 2:
            return
        total_segs = n_pts - 1
        for i in range(total_segs):
            p0, p1 = pts[i], pts[i + 1]
            r0, r1 = radii[i], radii[i + 1]
            t0 = i / float(total_segs)
            t1 = (i + 1) / float(total_segs)
            def seg_cfn(local_t, a, wp, n, _t0=t0, _t1=t1):
                if color_fn is None:
                    return col
                return color_fn(lerp(_t0, _t1, local_t), a, wp, n)
            self.capsule(bone, p0, p1, r0, r1, col, rad=r, density=density, flag=flag,
                         color_fn=seg_cfn if color_fn else None, cap0=(i == 0), cap1=(cap_end and i == total_segs - 1))

    def box(self, bone, center, half_size, col, rad=None, density=1.0, flag=0, color_fn=None):
        """Crisp dense 6-face sculpted box (lantern frames, belts, buckles, boots, wood planks, saddle!)."""
        r = rad if rad is not None else self.base_rad
        hx, hy, hz = half_size
        step = r * 1.15 / max(0.5, density)
        nx = max(2, int(round((hx * 2.0) / step)) + 1)
        ny = max(2, int(round((hy * 2.0) / step)) + 1)
        nz = max(2, int(round((hz * 2.0) / step)) + 1)
        for ix in range(nx):
            fx = lerp(-hx, hx, ix / float(nx - 1))
            for iy in range(ny):
                fy = lerp(-hy, hy, iy / float(ny - 1))
                for iz in range(nz):
                    if 0 < ix < nx - 1 and 0 < iy < ny - 1 and 0 < iz < nz - 1:
                        continue
                    fz = lerp(-hz, hz, iz / float(nz - 1))
                    wp = (center[0] + fx, center[1] + fy, center[2] + fz)
                    n = v_norm((fx / max(hx, 1e-4), fy / max(hy, 1e-4), fz / max(hz, 1e-4)))
                    c = col
                    fl = flag
                    if color_fn is not None:
                        res = color_fn(fx / max(hx, 1e-4), fy / max(hy, 1e-4), fz / max(hz, 1e-4), wp)
                        if res is None:
                            continue
                        if len(res) == 4:
                            c, fl = (res[0], res[1], res[2]), res[3]
                        else:
                            c = res
                    self.add_splat(bone, wp, r, n, c, fl)

    def disc_ring(self, bone, center, axis, radius, col, rad=None, count=None, flag=0):
        """Crisp continuous ring (gears, collars, ropes, scarves, lantern rims, hat bands!)."""
        r = rad if rad is not None else self.base_rad
        up = v_norm(axis)
        ref = (0.0, 0.0, 1.0) if abs(up[2]) < 0.9 else (1.0, 0.0, 0.0)
        ax = v_norm(v_cross(up, ref))
        az = v_norm(v_cross(ax, up))
        min_n = max(14, int(math.ceil(2.0 * math.pi * radius / (r * 0.82))))
        n = max(min_n, count) if count is not None else min_n
        for i in range(n):
            a = (i / float(n)) * math.tau
            d = v_add(v_mul(ax, math.cos(a)), v_mul(az, math.sin(a)))
            wp = v_add(center, v_mul(d, radius))
            self.add_splat(bone, wp, r, v_norm(v_add(d, v_mul(up, 0.35))), col, flag)

    def line(self, bone, p0, p1, col, rad=None, flag=0, normal=(0.0, 0.2, 1.0)):
        """Crisp continuous 1D line of splats (thin sticks, lantern bars, bowstrings, smile lines, lashes!)."""
        r = rad if rad is not None else self.base_rad
        length = v_len(v_sub(p1, p0))
        steps = max(2, int(math.ceil(length / (r * 0.85))))
        for i in range(steps + 1):
            t = i / float(steps)
            wp = (lerp(p0[0], p1[0], t), lerp(p0[1], p1[1], t), lerp(p0[2], p1[2], t))
            self.add_splat(bone, wp, r, normal, col, flag)

    def wing_blade(self, bone, origin, span_vec, chord_vec, up_vec, col_top, col_tip, rad=None, layers=3, flag=0):
        """Sculpted feathered 3D bird/owl/spirit wing blade with layered feather rows!"""
        r = rad if rad is not None else self.base_rad
        span_len = v_len(span_vec)
        chord_len = v_len(chord_vec)
        n_u = max(4, int(math.ceil(span_len / (r * 1.15))))
        n_v = max(3, int(math.ceil(chord_len / (r * 1.15))))
        up_n = v_norm(up_vec)
        for iu in range(n_u + 1):
            u = iu / float(n_u)
            width_scale = math.sin(min(1.0, u * 0.85 + 0.15) * math.pi)
            arch = math.sin(u * math.pi) * (span_len * 0.12)
            for iv in range(n_v + 1):
                v = iv / float(n_v)
                if v > width_scale + 0.15:
                    continue
                pos = v_add(origin, v_mul(span_vec, u))
                pos = v_add(pos, v_mul(chord_vec, v))
                pos = v_add(pos, v_mul(up_n, arch))
                c = lerp_col(col_top, col_tip, clamp(u * 0.65 + v * 0.5, 0.0, 1.0))
                if (iu + iv) % 2 == 0 and v > 0.45:
                    c = lerp_col(c, col_tip, 0.35)
                self.add_splat(bone, pos, r * lerp(1.05, 0.82, u), up_n, c, flag)

    def paint_pixel_grid(self, bone, center, right_vec, up_vec, fwd_vec, rows, palette, px_size, rad=None, curve_r=0.0, push_out=0.026):
        """
        Stamps a RAZOR-SHARP 2D pixel-art sprite detail (anime eyes, cute face, bow,
        stitched grin, golden key, rune, emblem!) cleanly ON TOP of a curved 3D surface!
        """
        r = rad if rad is not None else px_size * 0.82
        H_rows = len(rows)
        W_cols = max(len(row) for row in rows)
        rv = v_norm(right_vec)
        uv = v_norm(up_vec)
        fv = v_norm(fwd_vec)
        for ry, row in enumerate(rows):
            for rx, ch in enumerate(row):
                if ch not in palette:
                    continue
                val = palette[ch]
                if len(val) == 4:
                    c, fl = (val[0], val[1], val[2]), val[3]
                else:
                    c, fl = val, 0
                dx = (rx - (W_cols - 1) * 0.5) * px_size
                dy = ((H_rows - 1) * 0.5 - ry) * px_size
                dz = push_out
                if curve_r > 1e-4:
                    d2 = dx * dx + dy * dy
                    dz += math.sqrt(max(0.0, curve_r * curve_r - d2)) - curve_r
                wp = v_add(center, v_add(v_mul(rv, dx), v_add(v_mul(uv, dy), v_mul(fv, dz))))
                n = v_norm(v_add(fv, v_add(v_mul(rv, dx * 0.5), v_mul(uv, dy * 0.5))))
                self.add_splat(bone, wp, r, n, c, fl)

    def total_splats(self):
        return sum(len(v) for v in self.parts.values())

    def export(self, out_dir=OUT_DIR):
        os.makedirs(out_dir, exist_ok=True)
        out_path = os.path.join(out_dir, f"{self.cid}.tsplat")
        non_empty = [(k, v) for k, v in self.parts.items() if len(v) > 0]
        with open(out_path, "wb") as f:
            f.write(b"TSPL")
            f.write(struct.pack("<H", len(non_empty)))
            for pname, splats in non_empty:
                pb = pname.encode("ascii")
                pv = self.pivots[pname]
                f.write(struct.pack("<B", len(pb)))
                f.write(pb)
                f.write(struct.pack("<fffI", pv[0], pv[1], pv[2], len(splats)))
                for s in splats:
                    lx, ly, lz, rad, nx, ny, nz, r, g, b, fl = s
                    f.write(struct.pack(
                        "<hhhBbbbBBBB",
                        int(clamp(round(lx * 1000.0), -32000, 32000)),
                        int(clamp(round(ly * 1000.0), -32000, 32000)),
                        int(clamp(round(lz * 1000.0), -32000, 32000)),
                        int(clamp(round(rad * 500.0), 1, 255)),
                        int(clamp(round(nx * 127.0), -127, 127)),
                        int(clamp(round(ny * 127.0), -127, 127)),
                        int(clamp(round(nz * 127.0), -127, 127)),
                        r, g, b, fl,
                    ))
        kb = os.path.getsize(out_path) / 1024.0
        print(f"SCULPTED {self.cid:20s}: splats={self.total_splats():4d} | bones={len(non_empty):2d} | size={kb:5.1f} KB")
        return out_path
