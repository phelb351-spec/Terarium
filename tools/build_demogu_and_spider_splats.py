#!/usr/bin/env python3
"""
TERARIUM v0.22 — 4-VIEW ORTHOGRAPHIC DEMOGU MOBS + CAVE SPIDER .TSPLAT BUILDER
Reconstructs the 3 user-provided Demogu turnaround sheets faithfully into binary .tsplat:
  1) demogu_sentry.tsplat    (from photo-20270101-065208-8b0xpq.jpg)
  2) demogu_skulker.tsplat   (from photo-20270101-065208-5zujac.jpg)
  3) demogu_screecher.tsplat (from photo-20270101-065208-kl47at.jpg)
And sculpts a crisp, articulated 3D pixel-art Gaussian Splat:
  4) cave_spider.tsplat      (8-legged subterranean cave spider w/ 6 crimson eyes & venom markings)

Also renders a 4-angle verification contact sheet (Original | Front | 3/4 | Side | Back)
so every single mob is visually audited BEFORE running in Godot!
"""

import os
import math
import struct
from collections import deque
from PIL import Image, ImageDraw

OUT_DIR = "/home/antigravity/phelb351-spec/Terarium/assets/splats"
PREVIEW_PATH = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/eacb6097-1c73-40c4-b18d-3931d54c0e11/scratch/demogu_spider_preview.png"

DEMOGU_SPECS = [
    {
        "id": "demogu_sentry",
        "path": "/home/antigravity/upload/218341d5-5764-4d9f-a706-2035db58aa17/photo-20270101-065208-8b0xpq.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(18, 108, 266, 520), (266, 108, 504, 520), (506, 108, 762, 520), (764, 190, 1002, 515)],
        "side_faces_left": True,
        "top_front_is_bottom": True,
        "target_height": 2.90,
        "grid_h": 54,
        "splat_scale": 1.24,
        "depth_scale": 0.90,
    },
    {
        "id": "demogu_skulker",
        "path": "/home/antigravity/upload/218341d5-5764-4d9f-a706-2035db58aa17/photo-20270101-065208-5zujac.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(28, 148, 262, 500), (262, 148, 524, 500), (528, 148, 756, 500), (756, 128, 996, 500)],
        "side_faces_left": True,
        "top_front_is_bottom": False,
        "target_height": 1.75,
        "grid_h": 48,
        "splat_scale": 1.26,
        "depth_scale": 0.94,
    },
    {
        "id": "demogu_screecher",
        "path": "/home/antigravity/upload/218341d5-5764-4d9f-a706-2035db58aa17/photo-20270101-065208-kl47at.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(18, 152, 294, 492), (296, 152, 502, 492), (502, 152, 754, 492), (752, 210, 1006, 492)],
        "side_faces_left": True,
        "top_front_is_bottom": False,
        "target_height": 2.25,
        "grid_h": 50,
        "splat_scale": 1.24,
        "depth_scale": 0.90,
    },
]


def is_bg_pixel(r, g, b):
    mn = min(r, g, b)
    mx = max(r, g, b)
    if mn >= 228:
        return True
    # Strip faint dashed cyan-grey guide lines & pale lavender aura wisps outside the silhouette
    if mn >= 186 and (mx - mn) <= 48 and (r + g + b) >= 600:
        return True
    if r >= 205 and b >= 205 and g >= 180 and (r + g + b) >= 605:
        return True
    return False


def extract_main_view(img_rgb, box, keep_largest_only=True):
    crop = img_rgb.crop(box)
    w, h = crop.size
    px = crop.load()

    ext = bytearray(w * h)
    q = deque()

    def try_push(x, y):
        idx = y * w + x
        if ext[idx]:
            return
        r, g, b = px[x, y]
        if is_bg_pixel(r, g, b):
            ext[idx] = 1
            q.append((x, y))

    for x in range(w):
        try_push(x, 0); try_push(x, h - 1)
    for y in range(h):
        try_push(0, y); try_push(w - 1, y)

    while q:
        cx, cy = q.popleft()
        if cx > 0: try_push(cx - 1, cy)
        if cx < w - 1: try_push(cx + 1, cy)
        if cy > 0: try_push(cx, cy - 1)
        if cy < h - 1: try_push(cx, cy + 1)

    mask = bytearray(w * h)
    for i in range(w * h):
        mask[i] = 0 if ext[i] else 1

    # Connected-component cleanup (removes sonic rings "(((", floating wisps & dashed guide fragments!)
    visited = bytearray(w * h)
    comps = []
    for y in range(h):
        for x in range(w):
            i = y * w + x
            if mask[i] and not visited[i]:
                comp = []
                cq = deque([(x, y)])
                visited[i] = 1
                while cq:
                    ux, uy = cq.popleft()
                    comp.append((ux, uy))
                    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                        nx, ny = ux + dx, uy + dy
                        if 0 <= nx < w and 0 <= ny < h:
                            ni = ny * w + nx
                            if mask[ni] and not visited[ni]:
                                visited[ni] = 1
                                cq.append((nx, ny))
                comps.append(comp)

    if comps:
        comps.sort(key=len, reverse=True)
        main_len = len(comps[0])
        for ci, comp in enumerate(comps):
            if keep_largest_only:
                # Keep main body + any large connected limb/spear component (>= 14% of main)
                if ci > 0 and len(comp) < main_len * 0.14:
                    for ux, uy in comp:
                        mask[uy * w + ux] = 0
            else:
                if len(comp) < 40:
                    for ux, uy in comp:
                        mask[uy * w + ux] = 0

    x0, y0, x1, y1 = w, h, 0, 0
    for y in range(h):
        row = y * w
        for x in range(w):
            if mask[row + x]:
                if x < x0: x0 = x
                if x > x1: x1 = x
                if y < y0: y0 = y
                if y > y1: y1 = y

    out = Image.new("RGBA", (max(1, x1 - x0 + 1), max(1, y1 - y0 + 1)), (0, 0, 0, 0))
    opx = out.load()
    for y in range(y0, y1 + 1):
        row = y * w
        for x in range(x0, x1 + 1):
            if mask[row + x]:
                r, g, b = px[x, y]
                opx[x - x0, y - y0] = (r, g, b, 255)
    return out


def sample_mask(img, u, v, pad_px=0):
    w, h = img.size
    if u < -0.01 or u > 1.01 or v < -0.01 or v > 1.01:
        return False
    cx = min(w - 1, max(0, int(u * (w - 1) + 0.5)))
    cy = min(h - 1, max(0, int(v * (h - 1) + 0.5)))
    if img.getpixel((cx, cy))[3] > 128:
        return True
    if pad_px > 0:
        for dy in range(-pad_px, pad_px + 1):
            ny = cy + dy
            if ny < 0 or ny >= h: continue
            for dx in range(-pad_px, pad_px + 1):
                nx = cx + dx
                if 0 <= nx < w and img.getpixel((nx, ny))[3] > 128:
                    return True
    return False


def sample_rgb(img, u, v, avoid_dark_edge=True):
    w, h = img.size
    cx = min(w - 1, max(0, int(u * (w - 1) + 0.5)))
    cy = min(h - 1, max(0, int(v * (h - 1) + 0.5)))
    c = img.getpixel((cx, cy))
    if c[3] > 128:
        if avoid_dark_edge and (c[0] + c[1] + c[2]) < 140:
            is_border = False
            for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2)):
                nx, ny = cx + dx, cy + dy
                if nx < 0 or nx >= w or ny < 0 or ny >= h or img.getpixel((nx, ny))[3] < 128:
                    is_border = True
                    break
            if is_border:
                best = c; best_l = c[0] + c[1] + c[2]
                for rad in (2, 4):
                    for dx, dy in ((-rad, 0), (rad, 0), (0, -rad), (0, rad)):
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < w and 0 <= ny < h:
                            nc = img.getpixel((nx, ny))
                            if nc[3] > 128 and (nc[0] + nc[1] + nc[2]) > best_l:
                                best = nc; best_l = nc[0] + nc[1] + nc[2]
                return best
        return c
    for rad in (1, 2, 4, 6):
        for dx, dy in ((-rad, 0), (rad, 0), (0, -rad), (0, rad)):
            nx, ny = cx + dx, cy + dy
            if 0 <= nx < w and 0 <= ny < h:
                nc = img.getpixel((nx, ny))
                if nc[3] > 128:
                    return nc
    return (90, 82, 100, 0)


def row_x_span(img, v, x_min_u=0.0, x_max_u=1.0):
    w, h = img.size
    iy = min(h - 1, max(0, int(v * (h - 1) + 0.5)))
    i0 = max(0, int(x_min_u * (w - 1)))
    i1 = min(w - 1, int(x_max_u * (w - 1)))
    left = -1; right = -1
    for ix in range(i0, i1 + 1):
        if img.getpixel((ix, iy))[3] > 128:
            if left < 0: left = ix
            right = ix
    if left < 0:
        return None
    return (left / float(w - 1), right / float(w - 1))


def add_line_splats(buf, pivot, p0, p1, steps, rad, rgb, emissive=False):
    fl = 1 if emissive else 0
    for i in range(steps + 1):
        t = i / float(max(1, steps))
        x = p0[0] + (p1[0] - p0[0]) * t
        y = p0[1] + (p1[1] - p0[1]) * t
        z = p0[2] + (p1[2] - p0[2]) * t
        buf.append((x - pivot[0], y - pivot[1], z - pivot[2], rad, 0.0, 0.25, 0.96, rgb[0], rgb[1], rgb[2], fl))


def add_sphere_splats(buf, pivot, center, radius, count, splat_rad, color_fn, flag=0):
    golden = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(count):
        y = 1.0 - (i / float(max(1, count - 1))) * 2.0
        r_ring = math.sqrt(max(0.0, 1.0 - y * y))
        theta = golden * i
        ux = math.cos(theta) * r_ring
        uz = math.sin(theta) * r_ring
        wx = center[0] + ux * radius
        wy = center[1] + y * radius
        wz = center[2] + uz * radius
        rgb = color_fn(ux, y, uz)
        buf.append((wx - pivot[0], wy - pivot[1], wz - pivot[2], splat_rad, ux, y, uz, rgb[0], rgb[1], rgb[2], flag))


def carve_demogu(cid, ix, iy, iz, gw, gh, gd, vf, vs, vb, vt, aspect_x, aspect_z, side_faces_left, top_front_is_bottom):
    u_f = (ix + 0.5) / float(gw)
    u_b = 1.0 - u_f
    v = 1.0 - (iy + 0.5) / float(gh)
    nz_01 = (iz + 0.5) / float(gd)
    u_s = (1.0 - nz_01) if side_faces_left else nz_01

    nx = u_f - 0.5
    ny = (iy + 0.5) / float(gh)
    nz = nz_01 - 0.5

    in_front = sample_mask(vf, u_f, v, 0)
    in_back = sample_mask(vb, u_b, v, 0)
    in_side = sample_mask(vs, u_s, v, 1)

    if cid == "demogu_sentry":
        # Exclude thin vertical spear on far-left of FRONT view -> rebuilt cleanly as crisp 3D articulated spear!
        if nx < -0.33:
            return False
        if not (in_front or in_back):
            return False
        # Arms (shoulders/bracers)
        if abs(nx) > 0.21 and ny > 0.30 and ny < 0.72:
            span = row_x_span(vf, v, 0.16, 0.34) if nx < 0.0 else row_x_span(vf, v, 0.68, 1.0)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.032, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            rz = max(0.08, (rx_u * aspect_x / aspect_z) * 1.15)
            z_off = 0.10 if (nx < 0.0 and ny < 0.52) else 0.02
            return (dx_n * dx_n + ((nz - z_off) / rz) ** 2) <= 1.06
        # Legs
        if ny < 0.32:
            span = row_x_span(vf, v, 0.16, 0.50) if nx < 0.0 else row_x_span(vf, v, 0.50, 0.90)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.034, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            rz = 0.18 if ny < 0.08 else max(0.09, (rx_u * aspect_x / aspect_z) * 1.12)
            zc = 0.06 if ny < 0.08 else 0.0
            return (dx_n * dx_n + ((nz - zc) / rz) ** 2) <= 1.06
        # Torso + armored head + crystal back spikes!
        if not in_side:
            return False
        span_x = row_x_span(vf, v, 0.16, 0.92)
        span_z = row_x_span(vs, v, 0.05, 0.96)
        if span_x is None or span_z is None:
            return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.045, 0.5 * (span_x[1] - span_x[0]))
        z_max = 0.5 - span_z[0]; z_min = 0.5 - span_z[1]
        cz = 0.5 * (z_min + z_max); rz = max(0.08, 0.5 * (z_max - z_min))
        dx_n = (u_f - cx_u) / rx_u
        dz_n = (nz - cz) / rz
        return (dx_n * dx_n + dz_n * dz_n) <= 1.12

    if cid == "demogu_skulker":
        if not (in_front or in_back):
            return False
        # Giant glowing mutated claw arm on right side of image (nx > 0.24)
        if nx > 0.24 and ny < 0.62:
            span = row_x_span(vf, v, 0.72, 1.0)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.036, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            rz = max(0.11, (rx_u * aspect_x / aspect_z) * 1.10)
            zc = 0.18 if ny < 0.36 else 0.06
            return (dx_n * dx_n + ((nz - zc) / rz) ** 2) <= 1.08
        # Left clawed feet/legs
        if ny < 0.22:
            span = row_x_span(vf, v, 0.04, 0.50) if nx < 0.0 else row_x_span(vf, v, 0.50, 0.94)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.036, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            return (dx_n * dx_n + ((nz - 0.06) / 0.18) ** 2) <= 1.08
        # Main hunched hooded body + skull + back crystal spikes + held orb
        if not in_side:
            return False
        span_x = row_x_span(vf, v, 0.02, 0.98)
        span_z = row_x_span(vs, v, 0.02, 0.98)
        if span_x is None or span_z is None:
            return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.05, 0.5 * (span_x[1] - span_x[0]))
        z_max = 0.5 - span_z[0]; z_min = 0.5 - span_z[1]
        cz = 0.5 * (z_min + z_max); rz = max(0.10, 0.5 * (z_max - z_min))
        dx_n = (u_f - cx_u) / rx_u
        dz_n = (nz - cz) / rz
        return (dx_n * dx_n + dz_n * dz_n) <= 1.14

    if cid == "demogu_screecher":
        if not (in_front or in_back):
            return False
        # Wide leathery tattered bat wings (nx < -0.17 or nx > 0.17): thin sculpted membrane!
        if abs(nx) > 0.17:
            # Wing sweeps gently backward with subtle rib thickness
            wing_z = -0.06 - abs(nx) * 0.22 + math.sin(ny * math.pi) * 0.08
            wing_thick = 0.068 if ny > 0.62 else 0.048
            return abs(nz - wing_z) <= wing_thick
        # Central bat torso, huge ears, exposed ribcage & spiked tail
        if not in_side:
            return False
        span_x = row_x_span(vf, v, 0.30, 0.70)
        span_z = row_x_span(vs, v, 0.02, 0.96)
        if span_x is None or span_z is None:
            return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.04, 0.5 * (span_x[1] - span_x[0]))
        z_max = 0.5 - span_z[0]; z_min = 0.5 - span_z[1]
        cz = 0.5 * (z_min + z_max); rz = max(0.09, 0.5 * (z_max - z_min))
        dx_n = (u_f - cx_u) / rx_u
        dz_n = (nz - cz) / rz
        return (dx_n * dx_n + dz_n * dz_n) <= 1.12

    return False


def get_pivots(cid, H, Wx, Wz):
    if cid == "demogu_sentry":
        return {
            "torso": (0.0, H * 0.50, 0.0),
            "head": (0.0, H * 0.72, 0.04 * Wz),
            "arm_spear": (-Wx * 0.28, H * 0.60, 0.02 * Wz),
            "spear": (-Wx * 0.36, H * 0.48, 0.14 * Wz),
            "arm_l": (Wx * 0.28, H * 0.60, 0.02 * Wz),
            "leg_l": (-Wx * 0.12, H * 0.32, 0.0),
            "leg_r": (Wx * 0.12, H * 0.32, 0.0),
        }
    if cid == "demogu_skulker":
        return {
            "torso": (0.0, H * 0.48, 0.0),
            "head": (0.0, H * 0.68, 0.12 * Wz),
            "orb": (-Wx * 0.04, H * 0.40, 0.28 * Wz),
            "arm_claw": (Wx * 0.26, H * 0.52, 0.10 * Wz),
            "leg_l": (-Wx * 0.16, H * 0.24, 0.0),
            "leg_r": (Wx * 0.16, H * 0.24, 0.0),
        }
    if cid == "demogu_screecher":
        return {
            "body": (0.0, H * 0.46, 0.0),
            "head": (0.0, H * 0.62, 0.10 * Wz),
            "wing_l": (-Wx * 0.16, H * 0.56, -0.04 * Wz),
            "wing_r": (Wx * 0.16, H * 0.56, -0.04 * Wz),
            "tail": (0.0, H * 0.22, -0.10 * Wz),
        }
    return {"body": (0.0, H * 0.5, 0.0)}


def assign_part(cid, nx, ny, nz):
    if cid == "demogu_sentry":
        if ny > 0.69: return "head"
        if nx < -0.21 and ny > 0.30: return "arm_spear"
        if nx > 0.21 and ny > 0.30: return "arm_l"
        if ny < 0.32: return "leg_l" if nx < 0.0 else "leg_r"
        return "torso"
    if cid == "demogu_skulker":
        if ny > 0.62: return "head"
        if nx > 0.22 and ny < 0.62: return "arm_claw"
        if ny < 0.22: return "leg_l" if nx < 0.0 else "leg_r"
        return "torso"
    if cid == "demogu_screecher":
        if nx < -0.16: return "wing_l"
        if nx > 0.16: return "wing_r"
        if ny > 0.56: return "head"
        if ny < 0.22: return "tail"
        return "body"
    return "body"


def is_emissive_demogu(r, g, b):
    # Vivid Demogu neon-magenta / glowing radioactive violet crystals & eyes!
    return (r >= 165 and b >= 175 and (r + b - 2 * g) >= 105) or (r >= 225 and b >= 225 and g >= 130 and g < 210)


def add_demogu_props(cid, parts_splats, pivots, H, Wx, Wz, splat_rad):
    added = 0
    if cid == "demogu_sentry":
        # Crisp 3D Corroded Iron Spear held forward in right hand (matches Photo 8!)
        pv = pivots["spear"]
        buf = parts_splats["spear"]
        sx = -Wx * 0.36
        sz = Wz * 0.16
        # Solid weathered oak-iron spear shaft (3-strand thick stave + iron binding rings!)
        for dx_s, dz_s in ((-0.024, 0.0), (0.024, 0.0), (0.0, 0.022), (0.0, -0.022)):
            add_line_splats(buf, pv, (sx + dx_s, H * 0.04, sz + dz_s), (sx + dx_s, H * 0.85, sz + Wz * 0.05 + dz_s), 44, splat_rad * 1.12, (112, 74, 48), False)
        for ry in (0.24, 0.48, 0.72, 0.83):
            for ang_i in range(6):
                aa = ang_i * (math.pi / 3.0)
                buf.append((sx + math.cos(aa) * 0.036 - pv[0], H * ry - pv[1], sz + Wz * 0.05 * (ry / 0.85) + math.sin(aa) * 0.036 - pv[2], splat_rad * 1.05, 0.0, 0.2, 0.98, 128, 134, 148, 0))
        # Barbed rusted-iron diamond spearhead + tattered cloth ribbon (exact Photo 8!)
        for k in range(13):
            u = k / 12.0
            sy = H * (0.84 + u * 0.22)
            bw = (0.088 * (0.45 + u * 1.25) if u < 0.42 else 0.088 * (1.0 - (u - 0.42) / 0.58))
            xs = (-bw, -bw * 0.48, 0.0, bw * 0.48, bw) if bw > 0.04 else ((-bw, 0.0, bw) if bw > 0.018 else (0.0,))
            for dx in xs:
                rgb = (164, 92, 58) if ((k + int(abs(dx) * 40)) % 2 == 0) else (130, 138, 152)
                buf.append((sx + dx - pv[0], sy - pv[1], sz + Wz * 0.055 - pv[2], splat_rad * 1.08, 0.0, 0.2, 0.98, rgb[0], rgb[1], rgb[2], 0))
        # Curved iron barbs at spear collar + cloth streamer
        add_line_splats(buf, pv, (sx - 0.12, H * 0.84, sz + Wz * 0.05), (sx + 0.12, H * 0.84, sz + Wz * 0.05), 8, splat_rad * 1.02, (144, 150, 164), False)
        add_line_splats(buf, pv, (sx - 0.05, H * 0.82, sz + Wz * 0.04), (sx - 0.09, H * 0.69, sz + Wz * 0.02), 6, splat_rad * 0.92, (166, 128, 84), False)
        buf.append((sx - pv[0], H * 1.07 - pv[1], sz + Wz * 0.055 - pv[2], splat_rad * 1.05, 0.0, 1.0, 0.0, 240, 88, 255, 1))
        # Glowing violet eyes + crystal spikes on helm & shoulders!
        pvh = pivots["head"]
        for ex in (-Wx * 0.045, Wx * 0.045):
            parts_splats["head"].append((ex - pvh[0], H * 0.775 - pvh[1], Wz * 0.18 - pvh[2], splat_rad * 0.95, 0.0, 0.0, 1.0, 248, 92, 255, 1))
        # Back dorsal crystal spikes
        pvt = pivots["torso"]
        for ang, dx, dy in ((-0.5, -0.14, 0.62), (0.0, 0.0, 0.66), (0.5, 0.14, 0.62)):
            add_line_splats(parts_splats["torso"], pvt, (dx, H * dy, -Wz * 0.16), (dx + math.sin(ang) * 0.18, H * (dy + 0.10), -Wz * 0.34), 6, splat_rad * 0.95, (232, 72, 255), True)
        added += 72
    elif cid == "demogu_skulker":
        # Glowing Demogu Crystal Orb clutched in chest + glowing violet skull eyes!
        pv = pivots["orb"]
        add_sphere_splats(
            parts_splats["orb"], pv, pv, H * 0.105, 48, splat_rad * 1.32,
            lambda ux, uy, uz: (255, 210, 255) if (uy + uz) > 0.6 else ((238, 74, 255) if (uy + uz) > -0.2 else (146, 36, 214)),
            flag=1
        )
        pvh = pivots["head"]
        for ex in (-Wx * 0.06, Wx * 0.06):
            parts_splats["head"].append((ex - pvh[0], H * 0.72 - pvh[1], Wz * 0.24 - pvh[2], splat_rad * 0.92, 0.0, 0.0, 1.0, 252, 108, 255, 1))
        added += 50
    elif cid == "demogu_screecher":
        # Glowing exposed purple heart core inside ribcage + glowing wingtip claws!
        pvb = pivots["body"]
        add_sphere_splats(
            parts_splats["body"], pvb, (0.0, H * 0.42, Wz * 0.15), H * 0.065, 28, splat_rad * 1.25,
            lambda ux, uy, uz: (255, 175, 255) if uz > 0.3 else (228, 66, 255),
            flag=1
        )
        added += 28
    return added


def write_tsplat(out_path, parts_splats, pivots):
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(b"TSPL")
        non_empty = [(k, v) for k, v in parts_splats.items() if len(v) > 0]
        f.write(struct.pack("<H", len(non_empty)))
        for pname, splats in non_empty:
            pb = pname.encode("ascii")
            pv = pivots[pname]
            f.write(struct.pack("<B", len(pb)))
            f.write(pb)
            f.write(struct.pack("<fffI", pv[0], pv[1], pv[2], len(splats)))
            for s in splats:
                lx, ly, lz, rad, nx, ny, nz, r, g, b, fl = s
                f.write(struct.pack(
                    "<hhhBbbbBBBB",
                    max(-32000, min(32000, int(round(lx * 1000.0)))),
                    max(-32000, min(32000, int(round(ly * 1000.0)))),
                    max(-32000, min(32000, int(round(lz * 1000.0)))),
                    max(1, min(255, int(round(rad * 500.0)))),
                    max(-127, min(127, int(round(nx * 127.0)))),
                    max(-127, min(127, int(round(ny * 127.0)))),
                    max(-127, min(127, int(round(nz * 127.0)))),
                    r, g, b, fl
                ))
    return os.path.getsize(out_path) / 1024.0


def build_demogu_mob(spec):
    cid = spec["id"]
    img = Image.open(spec["path"]).convert("RGB")
    views = {}
    for name, box in zip(spec["order"], spec["boxes"]):
        views[name] = extract_main_view(img, box, keep_largest_only=True)

    vf, vs, vb, vt = views["front"], views["side"], views["back"], views["top"]
    H = spec["target_height"]
    aspect_x = vf.size[0] / float(max(1, vf.size[1]))
    aspect_z = (vs.size[0] / float(max(1, vs.size[1]))) * spec["depth_scale"]
    Wx = H * aspect_x
    Wz = H * aspect_z

    gh = spec["grid_h"]
    gw = max(16, int(round(gh * aspect_x)))
    gd = max(14, int(round(gh * aspect_z)))
    voxel_sz = H / float(gh)
    side_faces_left = spec["side_faces_left"]
    top_front_is_bottom = spec["top_front_is_bottom"]

    grid = bytearray(gw * gh * gd)
    def gidx(x, y, z): return (y * gd + z) * gw + x

    for iy in range(gh):
        for iz in range(gd):
            for ix in range(gw):
                if carve_demogu(cid, ix, iy, iz, gw, gh, gd, vf, vs, vb, vt, aspect_x, aspect_z, side_faces_left, top_front_is_bottom):
                    grid[gidx(ix, iy, iz)] = 1

    pivots = get_pivots(cid, H, Wx, Wz)
    parts_splats = {k: [] for k in pivots.keys()}
    splat_rad = voxel_sz * 0.5 * spec["splat_scale"]
    total = 0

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
                    ix == 0 or ix == gw - 1 or iy == 0 or iy == gh - 1 or iz == 0 or iz == gd - 1 or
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
                pname = assign_part(cid, nx_pos, ny_pos, nz_pos)
                v_top = nz_01 if top_front_is_bottom else (1.0 - nz_01)
                is_face = (nz > 0.25 and abs(nx_pos) < 0.24 and ny_pos > 0.45)

                if cid == "demogu_screecher" and abs(nx_pos) > 0.17:
                    col = sample_rgb(vf, u_front, v_img) if nz >= 0.0 else sample_rgb(vb, u_back, v_img)
                elif nz >= 0.16 and sample_mask(vf, u_front, v_img, 1):
                    col = sample_rgb(vf, u_front, v_img, avoid_dark_edge=(not is_face))
                elif nz <= -0.16 and sample_mask(vb, u_back, v_img, 1):
                    col = sample_rgb(vb, u_back, v_img)
                elif ny > 0.78 and ny_pos > 0.62 and sample_mask(vt, u_front, v_top, 0):
                    col = sample_rgb(vt, u_front, v_top)
                elif sample_mask(vs, u_side, v_img, 0):
                    col = sample_rgb(vs, u_side, v_img)
                else:
                    col = sample_rgb(vf if nz >= 0.0 else vb, u_front if nz >= 0.0 else u_back, v_img)

                em = is_emissive_demogu(col[0], col[1], col[2])
                pv = pivots[pname]
                parts_splats[pname].append((wx - pv[0], wy - pv[1], wz - pv[2], splat_rad, nx, ny, nz, col[0], col[1], col[2], 1 if em else 0))
                total += 1

    total += add_demogu_props(cid, parts_splats, pivots, H, Wx, Wz, splat_rad)
    kb = write_tsplat(os.path.join(OUT_DIR, f"{cid}.tsplat"), parts_splats, pivots)
    print(f"BUILT {cid:18s}: grid={gw}x{gh}x{gd} | splats={total:4d} | size={kb:.1f} KB")
    return (cid, vf, parts_splats, pivots, H, Wx, Wz)


def build_cave_spider():
    """Sculpt a menacing, crisp 3D pixel-art Cave Spider with 8 articulated legs, bulbous patterned abdomen, fangs & 6 glowing crimson eyes!"""
    H = 1.05
    Wx = 2.15
    Wz = 2.10
    pivots = {
        "body": (0.0, 0.44, 0.0),
        "abdomen": (0.0, 0.50, -0.34),
        "head": (0.0, 0.44, 0.40),
        "legs_l1": (-0.30, 0.46, 0.16),
        "legs_l2": (-0.30, 0.46, -0.14),
        "legs_r1": (0.30, 0.46, 0.16),
        "legs_r2": (0.30, 0.46, -0.14),
    }
    parts = {k: [] for k in pivots.keys()}

    def add_ellipsoid(pname, cx, cy, cz, rx, ry, rz, n_theta, n_phi, rad, col_fn, flag_fn=None):
        pv = pivots[pname]
        buf = parts[pname]
        for ip in range(n_phi):
            phi = -math.pi * 0.48 + (ip / float(max(1, n_phi - 1))) * (math.pi * 0.96)
            cp = math.cos(phi); sp = math.sin(phi)
            ring_n = max(6, int(round(n_theta * cp)))
            for it in range(ring_n):
                th = (it / float(ring_n)) * math.tau
                ux = math.cos(th) * cp; uy = sp; uz = math.sin(th) * cp
                x = cx + ux * rx; y = cy + uy * ry; z = cz + uz * rz
                rgb = col_fn(ux, uy, uz)
                fl = flag_fn(ux, uy, uz) if flag_fn else 0
                buf.append((x - pv[0], y - pv[1], z - pv[2], rad, ux, uy, uz, rgb[0], rgb[1], rgb[2], fl))

    # 1. Bulbous obsidian-indigo Abdomen w/ glowing emerald-crimson widow markings!
    def abd_col(ux, uy, uz):
        if uy > 0.58 and abs(ux) < 0.24 and abs(uz) < 0.52:
            return (226, 48, 72) if abs(uz) < 0.22 else (94, 224, 92)
        if uy > 0.25 and abs(abs(ux) - 0.52) < 0.14:
            return (62, 54, 78)
        return (34, 30, 44) if uy < 0.1 else (48, 42, 62)

    def abd_em(ux, uy, uz):
        return 1 if (uy > 0.62 and abs(ux) < 0.22 and abs(uz) < 0.48) else 0

    add_ellipsoid("abdomen", 0.0, 0.56, -0.52, 0.44, 0.34, 0.52, 26, 15, 0.072, abd_col, abd_em)

    # 2. Armored Cephalothorax
    add_ellipsoid("body", 0.0, 0.44, 0.14, 0.34, 0.24, 0.36, 22, 12, 0.066,
                  lambda ux, uy, uz: (56, 52, 72) if uy > 0.4 else (36, 32, 48))

    # 3. Head + 6 Glowing Crimson Eyes + Curved Venom Fangs!
    add_ellipsoid("head", 0.0, 0.44, 0.48, 0.24, 0.18, 0.20, 16, 10, 0.058,
                  lambda ux, uy, uz: (44, 40, 58))
    pvh = pivots["head"]
    eye_coords = [
        (-0.08, 0.50, 0.66, 0.050), (0.08, 0.50, 0.66, 0.050),
        (-0.17, 0.48, 0.62, 0.040), (0.17, 0.48, 0.62, 0.040),
        (-0.05, 0.57, 0.63, 0.036), (0.05, 0.57, 0.63, 0.036),
    ]
    for ex, ey, ez, er in eye_coords:
        parts["head"].append((ex - pvh[0], ey - pvh[1], ez - pvh[2], er, 0.0, 0.1, 0.99, 255, 42, 62, 1))
    # Dual curved fangs dripping toxic green!
    for side in (-1.0, 1.0):
        add_line_splats(parts["head"], pvh, (side * 0.10, 0.38, 0.62), (side * 0.14, 0.27, 0.72), 5, 0.044, (86, 78, 96), False)
        add_line_splats(parts["head"], pvh, (side * 0.14, 0.27, 0.72), (side * 0.08, 0.20, 0.75), 3, 0.036, (104, 242, 92), True)

    # 4. 8 Articulated Angular Arachnid Legs (femur up -> knee -> tibia down -> claw!)
    leg_defs = [
        ("legs_l1", -1.0,  0.26,  0.54, 0.92),
        ("legs_l1", -1.0,  0.08,  0.14, 1.04),
        ("legs_l2", -1.0, -0.10, -0.26, 1.04),
        ("legs_l2", -1.0, -0.28, -0.66, 0.96),
        ("legs_r1",  1.0,  0.26,  0.54, 0.92),
        ("legs_r1",  1.0,  0.08,  0.14, 1.04),
        ("legs_r2",  1.0, -0.10, -0.26, 1.04),
        ("legs_r2",  1.0, -0.28, -0.66, 0.96),
    ]
    for pname, sgn, hip_z, foot_z, reach_x in leg_defs:
        pv = pivots[pname]
        p_hip = (sgn * 0.28, 0.44, hip_z)
        p_knee = (sgn * (reach_x * 0.66), 0.78, (hip_z + foot_z) * 0.52)
        p_foot = (sgn * reach_x, 0.05, foot_z)
        add_line_splats(parts[pname], pv, p_hip, p_knee, 10, 0.056, (50, 44, 66), False)
        add_line_splats(parts[pname], pv, p_knee, p_foot, 12, 0.048, (36, 32, 48), False)
        # Joint highlight stripe!
        parts[pname].append((p_knee[0] - pv[0], p_knee[1] - pv[1], p_knee[2] - pv[2], 0.062, 0.0, 1.0, 0.0, 96, 86, 124, 0))

    total = sum(len(v) for v in parts.values())
    kb = write_tsplat(os.path.join(OUT_DIR, "cave_spider.tsplat"), parts, pivots)
    print(f"BUILT {'cave_spider':18s}: sculpted | splats={total:4d} | size={kb:.1f} KB")
    return ("cave_spider", None, parts, pivots, H, Wx, Wz)


def render_contact_sheet(results):
    os.makedirs(os.path.dirname(PREVIEW_PATH), exist_ok=True)
    W_cell, H_cell = 220, 220
    sheet = Image.new("RGB", (W_cell * 5, H_cell * len(results)), (26, 22, 34))
    draw = ImageDraw.Draw(sheet)

    for row_i, (cid, vf, parts_splats, pivots, H, Wx, Wz) in enumerate(results):
        if vf is not None:
            orig = vf.copy()
            orig.thumbnail((W_cell - 18, H_cell - 18), Image.Resampling.NEAREST)
            sheet.paste(orig, ((W_cell - orig.size[0]) // 2, row_i * H_cell + (H_cell - orig.size[1]) // 2), orig)
        else:
            draw.text((24, row_i * H_cell + 96), "CAVE SPIDER\n(Procedural\nGaussian Splat)", fill=(235, 220, 255))

        world_pts = []
        for pname, splats in parts_splats.items():
            pv = pivots[pname]
            for s in splats:
                world_pts.append((s[0] + pv[0], s[1] + pv[1], s[2] + pv[2], s[3], s[7], s[8], s[9], s[10]))

        for col_i, yaw_deg in [(1, 0.0), (2, 35.0), (3, 90.0), (4, 180.0)]:
            cy = math.cos(math.radians(yaw_deg)); sy = math.sin(math.radians(yaw_deg))
            scale_px = (H_cell - 26) / max(H * 1.08, Wx * 1.05, Wz * 1.05)
            cx0 = col_i * W_cell + W_cell // 2
            cy0 = row_i * H_cell + H_cell - 14
            proj = []
            for x, y, z, rad, r, g, b, fl in world_pts:
                rx = x * cy + z * sy; rz = -x * sy + z * cy
                proj.append((rz, rx, y, rad, r, g, b))
            proj.sort(key=lambda t: t[0])
            for rz, rx, y, rad, r, g, b in proj:
                px_x = cx0 + rx * scale_px; px_y = cy0 - y * scale_px; pr = max(1.6, rad * scale_px)
                draw.ellipse((px_x - pr, px_y - pr, px_x + pr, px_y + pr), fill=(r, g, b))

    sheet.save(PREVIEW_PATH)
    print("PREVIEW_SAVED:", PREVIEW_PATH)


if __name__ == "__main__":
    all_res = []
    for sp in DEMOGU_SPECS:
        all_res.append(build_demogu_mob(sp))
    all_res.append(build_cave_spider())
    render_contact_sheet(all_res)
