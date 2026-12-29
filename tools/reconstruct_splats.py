#!/usr/bin/env python3
"""
TERARIUM v0.12 — PRO 4-VIEW ORTHOGRAPHIC 3D PIXEL-ART GAUSSIAN SPLAT RECONSTRUCTOR
Reconstructs faithful, clean, anatomically separated 3D rigged Gaussian Splat clouds
directly from the user's 4-view orthographic turnaround sheets (FRONT / SIDE / BACK / TOP):
  - Clean tight crops with ZERO text labels ("FRONT/SIDE/BACK/TOP" stripped 100%)
  - Dashed horizontal blue-grey guide-line removal & inpainting
  - Part-aware 3D volume sculpting (cylindrical arms/legs/broom/lantern, round boiler/head,
    wide conical hat/skirt, flowing rear tail, thin ribbon horns/fins — ZERO merged blocks!)
  - Artifact-free directional view projection (FRONT/BACK/SIDE/TOP never bleed across parts!)
  - Internal translucent-core splats (flag=2) for Zelda Slime golden orb & Seelie pearl core!

Binary format (.tsplat):
  4 bytes magic: b"TSPL"
  uint16 num_parts
  For each part:
    uint8 name_len + ascii name
    float32 pivot_x, pivot_y, pivot_z
    uint32 num_splats
    For each splat (14 bytes, little-endian <hhhBbbbBBBB):
      int16  lx, ly, lz  (meters * 1000 relative to part pivot)
      uint8  rad         (meters * 500)
      int8   nx, ny, nz  (normal * 127)
      uint8  r, g, b, flags (0=shaded, 1=emissive, 2=internal_core)
"""

import os
import struct
import math
from collections import deque
from PIL import Image, ImageDraw

OUT_DIR = "/home/antigravity/phelb351-spec/Terarium/assets/splats"
PREVIEW_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/48b3afba-128c-4716-9309-7a24e6de8826/scratch/v12_recon"

SPECS = [
    {
        "id": "mech_golem",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-loexo0.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(18, 110, 292, 508), (295, 110, 498, 508), (502, 110, 772, 508), (772, 110, 1006, 508)],
        "top_front_is_bottom": True,
        "target_height": 3.85,
        "grid_h": 48,
        "splat_scale": 1.48,
        "depth_scale": 0.92,
    },
    {
        "id": "fox_witch",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-dz13n3.jpg",
        "order": ["front", "back", "side", "top"],
        "boxes": [(20, 72, 272, 514), (274, 72, 518, 514), (520, 72, 762, 514), (762, 72, 1005, 514)],
        "top_front_is_bottom": True,
        "target_height": 2.35,
        "grid_h": 50,
        "splat_scale": 1.44,
        "depth_scale": 0.88,
    },
    {
        "id": "zelda_slime",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-zgrbjb.jpg",
        "order": ["front", "side", "back", "top"],
        # Crop ABOVE the black "FRONT / SIDE / BACK / TOP" text labels!
        "boxes": [(28, 150, 260, 438), (275, 150, 505, 438), (520, 150, 752, 438), (765, 150, 998, 438)],
        "top_front_is_bottom": True,
        "target_height": 1.60,
        "grid_h": 40,
        "splat_scale": 1.50,
        "depth_scale": 1.0,
    },
    {
        "id": "floating_scarecrow",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-bphclb.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(22, 95, 296, 476), (298, 95, 478, 476), (484, 95, 752, 476), (750, 95, 1002, 476)],
        "top_front_is_bottom": True,
        "target_height": 3.05,
        "grid_h": 46,
        "splat_scale": 1.46,
        "depth_scale": 0.90,
    },
    {
        "id": "seelie_spirit",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-hzipnq.jpg",
        "order": ["front", "side", "back", "top"],
        # Crop ABOVE the black "FRONT / SIDE / BACK / TOP" text labels!
        "boxes": [(30, 110, 260, 482), (275, 110, 508, 482), (520, 110, 752, 482), (760, 110, 998, 482)],
        "top_front_is_bottom": False,
        "target_height": 1.65,
        "grid_h": 42,
        "splat_scale": 1.48,
        "depth_scale": 0.92,
    },
]


def is_bg_pixel(r, g, b):
    mn = min(r, g, b)
    mx = max(r, g, b)
    if mn >= 230:
        return True
    if mn >= 180 and (mx - mn) <= 46 and (r + g + b) >= 600:
        return True
    if mn >= 214 and (mx - mn) <= 30:
        return True
    return False


def extract_clean_view(img_rgb, box, strip_guide_lines=False):
    """Border flood-fill silhouette mask so pure white interior details stay 100% solid!"""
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
        try_push(x, 0)
        try_push(x, h - 1)
    for y in range(h):
        try_push(0, y)
        try_push(w - 1, y)

    while q:
        cx, cy = q.popleft()
        if cx > 0: try_push(cx - 1, cy)
        if cx < w - 1: try_push(cx + 1, cy)
        if cy > 0: try_push(cx, cy - 1)
        if cy < h - 1: try_push(cx, cy + 1)

    mask = bytearray(w * h)
    for i in range(w * h):
        mask[i] = 0 if ext[i] else 1

    # Remove tiny disconnected floating noise islands (< 22 pixels) and thin horizontal dashes
    visited = bytearray(w * h)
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
                ys = [p[1] for p in comp]
                if len(comp) < 20 or (max(ys) - min(ys) <= 3 and len(comp) < 100):
                    for ux, uy in comp:
                        mask[uy * w + ux] = 0

    # Tight bounding box
    x0, y0, x1, y1 = w, h, 0, 0
    for y in range(h):
        row = y * w
        for x in range(w):
            if mask[row + x]:
                if x < x0: x0 = x
                if x > x1: x1 = x
                if y < y0: y0 = y
                if y > y1: y1 = y

    out = Image.new("RGBA", (x1 - x0 + 1, y1 - y0 + 1), (0, 0, 0, 0))
    opx = out.load()
    for y in range(y0, y1 + 1):
        row = y * w
        for x in range(x0, x1 + 1):
            if mask[row + x]:
                r, g, b = px[x, y]
                opx[x - x0, y - y0] = (r, g, b, 255)

    # Optionally heal thin horizontal grey-blue dashed construction lines inside translucent Slime
    if strip_guide_lines:
        ow, oh = out.size
        for y in range(2, oh - 2):
            for x in range(2, ow - 2):
                r, g, b, a = opx[x, y]
                if a < 128:
                    continue
                # Faint dashed horizontal guide line on Slime is darker/desaturated grey-cyan in a 1-2px row
                above = opx[x, y - 2]
                below = opx[x, y + 2]
                if above[3] > 128 and below[3] > 128:
                    # Check if above & below are bright aqua jelly while current pixel is grey-ish
                    sat = max(r, g, b) - min(r, g, b)
                    ab_sat = max(above[0], above[1], above[2]) - min(above[0], above[1], above[2])
                    bl_sat = max(below[0], below[1], below[2]) - min(below[0], below[1], below[2])
                    if sat < 55 and ab_sat > 60 and bl_sat > 60 and y > int(oh * 0.30) and y < int(oh * 0.56):
                        # Only replace if NOT the dark curved mouth (mouth is much darker: r+g+b < 320)
                        if (r + g + b) > 360:
                            opx[x, y] = (
                                (above[0] + below[0]) // 2,
                                (above[1] + below[1]) // 2,
                                (above[2] + below[2]) // 2,
                                255,
                            )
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
    """Samples crisp turnaround RGB, stepping inward 2px ONLY if on a dark 1px silhouette ink outline."""
    w, h = img.size
    cx = min(w - 1, max(0, int(u * (w - 1) + 0.5)))
    cy = min(h - 1, max(0, int(v * (h - 1) + 0.5)))
    c = img.getpixel((cx, cy))
    if c[3] > 128:
        if avoid_dark_edge and (c[0] + c[1] + c[2]) < 155:
            # Check if right on exterior silhouette border
            is_border = False
            for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2)):
                nx, ny = cx + dx, cy + dy
                if nx < 0 or nx >= w or ny < 0 or ny >= h or img.getpixel((nx, ny))[3] < 128:
                    is_border = True
                    break
            if is_border:
                best = c
                best_l = c[0] + c[1] + c[2]
                for rad in (2, 4):
                    for dx, dy in ((-rad, 0), (rad, 0), (0, -rad), (0, rad)):
                        nx, ny = cx + dx, cy + dy
                        if 0 <= nx < w and 0 <= ny < h:
                            nc = img.getpixel((nx, ny))
                            if nc[3] > 128 and (nc[0] + nc[1] + nc[2]) > best_l:
                                best = nc
                                best_l = nc[0] + nc[1] + nc[2]
                return best
        return c
    for rad in (1, 2, 4, 6):
        for dx, dy in ((-rad, 0), (rad, 0), (0, -rad), (0, rad)):
            nx, ny = cx + dx, cy + dy
            if 0 <= nx < w and 0 <= ny < h:
                nc = img.getpixel((nx, ny))
                if nc[3] > 128:
                    return nc
    return (128, 128, 128, 0)


def row_x_span(img, v, x_min_u=0.0, x_max_u=1.0):
    """Returns (u_left, u_right) of solid pixels in img at row v within [x_min_u, x_max_u]."""
    w, h = img.size
    iy = min(h - 1, max(0, int(v * (h - 1) + 0.5)))
    i0 = max(0, int(x_min_u * (w - 1)))
    i1 = min(w - 1, int(x_max_u * (w - 1)))
    left = -1
    right = -1
    for ix in range(i0, i1 + 1):
        if img.getpixel((ix, iy))[3] > 128:
            if left < 0:
                left = ix
            right = ix
    if left < 0:
        return None
    return (left / float(w - 1), right / float(w - 1))


def carve_voxel_clean(cid, ix, iy, iz, gw, gh, gd, vf, vs, vb, vt, aspect_x, aspect_z):
    """
    PART-AWARE 3D VISUAL HULL CARVING!
    Instead of naively intersecting FRONT x SIDE globally (which smears arms across torso depth,
    brooms across fox tails, and thin spirit wings into blocks), each anatomical region gets
    its TRUE 3D cross-section while staying 100% faithful to FRONT, SIDE, BACK, and TOP!
    """
    u_f = (ix + 0.5) / float(gw)
    u_b = 1.0 - u_f
    v = 1.0 - (iy + 0.5) / float(gh)
    u_s = 1.0 - (iz + 0.5) / float(gd)  # +Z front is LEFT (u_s=0) of SIDE view; -Z back is RIGHT (u_s=1)

    nx = u_f - 0.5          # [-0.5, +0.5]
    ny = (iy + 0.5) / float(gh)  # [0, 1]
    nz = (iz + 0.5) / float(gd) - 0.5  # [-0.5, +0.5], +0.5 = FRONT, -0.5 = BACK

    in_front = sample_mask(vf, u_f, v, 0)
    in_back = sample_mask(vb, u_b, v, 0)
    in_side = sample_mask(vs, u_s, v, 1)

    # ------------------------------------------------------------------
    # 1. ANCIENT MECHANICAL GOLEM (loexo0.jpg)
    # ------------------------------------------------------------------
    if cid == "mech_golem":
        if not (in_front or in_back):
            return False

        # Heavy piston arm (viewer-LEFT: nx < -0.25) -> clean cylindrical 3D arm!
        if nx < -0.25:
            span = row_x_span(vf, v, 0.0, 0.26)
            if span is None:
                return False
            cx_u = 0.5 * (span[0] + span[1])
            rx_u = max(0.035, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            # Arm leans slightly forward toward gauntlet (matching SIDE view!)
            z_center = 0.02 + max(0.0, 0.52 - ny) * 0.42
            rz = (rx_u * aspect_x / aspect_z) * 0.96
            dz_n = (nz - z_center) / max(0.06, rz)
            return (dx_n * dx_n + dz_n * dz_n) <= 1.05

        # Slender lantern arm (viewer-RIGHT: nx > 0.25) -> clean cylindrical arm + round lantern!
        if nx > 0.25:
            span = row_x_span(vf, v, 0.74, 1.0)
            if span is None:
                return False
            cx_u = 0.5 * (span[0] + span[1])
            rx_u = max(0.030, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            z_center = 0.02
            rz = (rx_u * aspect_x / aspect_z) * 0.95
            dz_n = (nz - z_center) / max(0.055, rz)
            return (dx_n * dx_n + dz_n * dz_n) <= 1.05

        # Legs (ny < 0.34, |nx| <= 0.25) -> two clean cylindrical mechanical legs + forward feet!
        if ny < 0.34:
            if nx < 0.0:
                span = row_x_span(vf, v, 0.24, 0.50)
            else:
                span = row_x_span(vf, v, 0.50, 0.76)
            if span is None:
                return False
            cx_u = 0.5 * (span[0] + span[1])
            rx_u = max(0.035, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            # Feet extend forward matching SIDE view
            z_center = 0.08 if ny < 0.07 else -0.02
            rz = 0.22 if ny < 0.07 else (rx_u * aspect_x / aspect_z) * 1.10
            dz_n = (nz - z_center) / max(0.08, rz)
            return (dx_n * dx_n + dz_n * dz_n) <= 1.05

        # Lantern turret head (ny > 0.74, nx < 0.13) -> sticks forward on neck!
        if ny > 0.74 and nx < 0.13:
            if not in_side:
                return False
            v_top = (iz + 0.5) / float(gd)
            # Round lantern housing & conical roof centered around z = +0.26
            span = row_x_span(vf, v, 0.24, 0.64)
            if span is None:
                return False
            cx_u = 0.5 * (span[0] + span[1])
            rx_u = max(0.04, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            z_center = 0.22
            rz = max(0.14, (rx_u * aspect_x / aspect_z) * 0.95)
            dz_n = (nz - z_center) / rz
            return (dx_n * dx_n + dz_n * dz_n) <= 1.08

        # Dangling shoulder bell (ny > 0.74, nx >= 0.13) -> delicate bell at z = -0.02
        if ny > 0.74 and nx >= 0.13:
            span = row_x_span(vf, v, 0.58, 0.86)
            if span is None:
                return False
            cx_u = 0.5 * (span[0] + span[1])
            rx_u = max(0.03, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            dz_n = (nz + 0.02) / max(0.08, (rx_u * aspect_x / aspect_z) * 1.0)
            return (dx_n * dx_n + dz_n * dz_n) <= 1.05

        # Round boiler torso (middle region) -> TRUE visual hull with smooth circular boiler bulge!
        if not in_side:
            return False
        span_x = row_x_span(vf, v, 0.22, 0.78)
        span_z = row_x_span(vs, v, 0.08, 0.98)
        if span_x is None or span_z is None:
            return False
        cx_u = 0.5 * (span_x[0] + span_x[1])
        rx_u = max(0.05, 0.5 * (span_x[1] - span_x[0]))
        # SIDE u_s maps to nz = 0.5 - u_s
        z_max = 0.5 - span_z[0]
        z_min = 0.5 - span_z[1]
        # Clamp torso front so forward arm/lantern in SIDE doesn't bloat torso belly forward
        z_max = min(z_max, 0.26)
        cz = 0.5 * (z_min + z_max)
        rz = max(0.10, 0.5 * (z_max - z_min))
        dx_n = (u_f - cx_u) / rx_u
        dz_n = (nz - cz) / rz
        return (dx_n * dx_n + dz_n * dz_n) <= 1.08

    # ------------------------------------------------------------------
    # 2. CHIBI FOX WITCH (dz13n3.jpg)
    # ------------------------------------------------------------------
    elif cid == "fox_witch":
        # Broomstick + orange flower brush (viewer-RIGHT: nx > 0.23)
        if nx > 0.23 and ny < 0.74:
            if not in_front:
                return False
            span = row_x_span(vf, v, 0.72, 1.0)
            if span is None:
                return False
            cx_u = 0.5 * (span[0] + span[1])
            rx_u = max(0.025, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            z_center = 0.08
            rz = max(0.055, (rx_u * aspect_x / aspect_z) * 0.95)
            dz_n = (nz - z_center) / rz
            return (dx_n * dx_n + dz_n * dz_n) <= 1.06

        # Fluffy fox tail sticking out BEHIND (-Z) and curving slightly to viewer-LEFT (-X)
        if nz < -0.14 and ny < 0.36:
            if not in_side:
                return False
            # Tail width tapers nicely from base (nx=-0.05) toward curling left tip (nx=-0.32)
            t_back = min(1.0, max(0.0, (-nz - 0.14) / 0.36))
            tail_cx = -0.04 - t_back * 0.20
            tail_rx = 0.16 * (1.0 - 0.35 * t_back)
            if abs(nx - tail_cx) <= tail_rx:
                return True
            return False

        if not (in_front or in_back):
            return False

        # Tall triangular fox ears (ny > 0.76) -> clean thin pointed ears!
        if ny > 0.76:
            if nx < 0.0:
                span = row_x_span(vf, v, 0.15, 0.50)
            else:
                span = row_x_span(vf, v, 0.50, 0.85)
            if span is None:
                return False
            cx_u = 0.5 * (span[0] + span[1])
            rx_u = max(0.025, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            dz_n = (nz - 0.04) / 0.11
            return (dx_n * dx_n + dz_n * dz_n) <= 1.04

        # Cute slender legs & brown boots (ny < 0.20, excluding broom & left tail tip)
        if ny < 0.20:
            if nx < -0.22:
                # Left tip of fluffy fox tail visible in FRONT view!
                span = row_x_span(vf, v, 0.0, 0.28)
                if span is None:
                    return False
                cx_u = 0.5 * (span[0] + span[1])
                rx_u = max(0.03, 0.5 * (span[1] - span[0]))
                dx_n = (u_f - cx_u) / rx_u
                dz_n = (nz + 0.18) / 0.14
                return (dx_n * dx_n + dz_n * dz_n) <= 1.06
            # Legs
            if nx < 0.0:
                span = row_x_span(vf, v, 0.28, 0.50)
            else:
                span = row_x_span(vf, v, 0.50, 0.72)
            if span is None:
                return False
            cx_u = 0.5 * (span[0] + span[1])
            rx_u = max(0.03, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            dz_n = (nz - 0.03) / 0.11
            return (dx_n * dx_n + dz_n * dz_n) <= 1.05

        # Chibi head + wavy orange hair + blouse + flared dark star skirt!
        span_x = row_x_span(vf, v, 0.04, 0.74)
        if span_x is None:
            return False
        cx_u = 0.5 * (span_x[0] + span_x[1])
        rx_u = max(0.06, 0.5 * (span_x[1] - span_x[0]))
        dx_n = (u_f - cx_u) / rx_u
        # Rounded elliptical depth: chibi head is round (rz ~ 0.24), skirt is round flared bell (rz ~ 0.26)
        if ny >= 0.52:
            # Head + back hair volume (hair puffs slightly back to -Z!)
            z_center = -0.02
            rz = min(0.27, max(0.16, (rx_u * aspect_x / aspect_z) * 0.78))
        else:
            # Blouse + flared skirt
            z_center = 0.01
            rz = min(0.28, max(0.16, (rx_u * aspect_x / aspect_z) * 0.80))
        dz_n = (nz - z_center) / rz
        return (dx_n * dx_n + dz_n * dz_n) <= 1.04

    # ------------------------------------------------------------------
    # 3. ZELDA-STYLE SLIME (zgrbjb.jpg)
    # ------------------------------------------------------------------
    elif cid == "zelda_slime":
        if not (in_front or in_back):
            return False
        if not in_side:
            return False
        # Top curved droplet tendril (ny > 0.77)
        if ny > 0.77:
            span_x = row_x_span(vf, v, 0.20, 0.80)
            span_z = row_x_span(vs, v, 0.20, 0.80)
            if span_x is None or span_z is None:
                return False
            cx_u = 0.5 * (span_x[0] + span_x[1])
            rx_u = max(0.03, 0.5 * (span_x[1] - span_x[0]))
            cz = 0.5 * ((0.5 - span_z[0]) + (0.5 - span_z[1]))
            rz = max(0.04, 0.5 * (span_z[1] - span_z[0]))
            dx_n = (u_f - cx_u) / rx_u
            dz_n = (nz - cz) / rz
            return (dx_n * dx_n + dz_n * dz_n) <= 1.10

        # Smooth axially-symmetric glossy ChuChu dome with scalloped bottom puddles!
        span_x = row_x_span(vf, v, 0.0, 1.0)
        if span_x is None:
            return False
        cx_u = 0.5 * (span_x[0] + span_x[1])
        rx_u = max(0.06, 0.5 * (span_x[1] - span_x[0]))
        dx_n = (u_f - cx_u) / rx_u
        dz_n = nz / max(0.06, rx_u)
        # Subtle wavy bottom puddle skirt matching TOP view
        ang = math.atan2(dz_n, dx_n)
        wave = 1.0 + (0.045 * math.cos(ang * 7.0) if ny < 0.14 else 0.0)
        return (dx_n * dx_n + dz_n * dz_n) <= (wave * wave)

    # ------------------------------------------------------------------
    # 4. MAGICAL FLOATING SCARECROW (bphclb.jpg)
    # ------------------------------------------------------------------
    elif cid == "floating_scarecrow":
        if not (in_front or in_back):
            return False

        # Hanging brass lantern on viewer-LEFT (nx < -0.22, ny in [0.22, 0.56])
        if nx < -0.22 and ny < 0.56:
            span = row_x_span(vf, v, 0.0, 0.28)
            if span is None:
                return False
            cx_u = 0.5 * (span[0] + span[1])
            rx_u = max(0.03, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            dz_n = (nz - 0.10) / max(0.09, (rx_u * aspect_x / aspect_z) * 0.95)
            return (dx_n * dx_n + dz_n * dz_n) <= 1.06

        # Outstretched T-pose sleeves & straw hands (|nx| > 0.20, ny >= 0.48 and ny <= 0.68)
        if abs(nx) > 0.20 and 0.48 <= ny <= 0.68:
            dz_n = nz / 0.13
            return abs(dz_n) <= 1.0

        # Pointy witch hat & burlap sack head (ny > 0.65)
        if ny > 0.65:
            if not in_side:
                return False
            span_x = row_x_span(vf, v, 0.18, 0.82)
            span_z = row_x_span(vs, v, 0.0, 1.0)
            if span_x is None or span_z is None:
                return False
            cx_u = 0.5 * (span_x[0] + span_x[1])
            rx_u = max(0.04, 0.5 * (span_x[1] - span_x[0]))
            z_max = 0.5 - span_z[0]
            z_min = 0.5 - span_z[1]
            cz = 0.5 * (z_min + z_max)
            rz = max(0.08, 0.5 * (z_max - z_min))
            dx_n = (u_f - cx_u) / rx_u
            dz_n = (nz - cz) / rz
            return (dx_n * dx_n + dz_n * dz_n) <= 1.08

        # Tattered dark-blue scarecrow coat + wooden stake (center body, ny <= 0.65)
        if not in_side:
            return False
        span_x = row_x_span(vf, v, 0.20, 0.80)
        span_z = row_x_span(vs, v, 0.20, 0.96)
        if span_x is None or span_z is None:
            return False
        cx_u = 0.5 * (span_x[0] + span_x[1])
        rx_u = max(0.04, 0.5 * (span_x[1] - span_x[0]))
        z_max = min(0.24, 0.5 - span_z[0])
        z_min = 0.5 - span_z[1]
        cz = 0.5 * (z_min + z_max)
        rz = max(0.09, 0.5 * (z_max - z_min))
        dx_n = (u_f - cx_u) / rx_u
        dz_n = (nz - cz) / rz
        return (dx_n * dx_n + dz_n * dz_n) <= 1.08

    # ------------------------------------------------------------------
    # 5. SEELIE SPIRIT (hzipnq.jpg)
    # ------------------------------------------------------------------
    elif cid == "seelie_spirit":
        if not (in_front or in_back):
            return False
        # Sweeping ribbon horns (ny > 0.68) -> graceful thin curved ribbons sweeping slightly back!
        if ny > 0.68:
            t_up = (ny - 0.68) / 0.32
            z_center = 0.02 - t_up * 0.22
            return abs(nz - z_center) <= 0.07

        # Delicate side wing-fins (|nx| > 0.24, ny in [0.28, 0.68]) -> thin translucent fins!
        if abs(nx) > 0.24:
            t_out = (abs(nx) - 0.24) / 0.26
            z_center = 0.0 - t_out * 0.14
            return abs(nz - z_center) <= 0.065

        # Ethereal comet tail (ny < 0.38) -> tapers & sweeps gently back!
        if ny < 0.38:
            t_dn = (0.38 - ny) / 0.38
            z_center = -0.02 - t_dn * 0.22
            return abs(nz - z_center) <= (0.12 * (1.0 - 0.50 * t_dn))

        # Luminous spherical cyan orb body (center!)
        span_x = row_x_span(vf, v, 0.20, 0.80)
        if span_x is None:
            return False
        cx_u = 0.5 * (span_x[0] + span_x[1])
        rx_u = max(0.06, 0.5 * (span_x[1] - span_x[0]))
        dx_n = (u_f - cx_u) / rx_u
        dz_n = (nz - 0.04) / max(0.10, (rx_u * aspect_x / aspect_z) * 0.95)
        return (dx_n * dx_n + dz_n * dz_n) <= 1.04

    return in_front and in_side


def assign_part(cid, nx_pos, ny_pos, nz_pos):
    if cid == "mech_golem":
        if ny_pos > 0.74 and nx_pos < 0.13: return "head"
        if ny_pos > 0.74 and nx_pos >= 0.13: return "bell"
        if nx_pos < -0.25: return "arm_heavy"
        if nx_pos > 0.25: return "arm_lantern"
        if ny_pos < 0.34: return "leg_l" if nx_pos < 0.0 else "leg_r"
        return "torso"
    elif cid == "fox_witch":
        if ny_pos > 0.76: return "ear_l" if nx_pos < 0.0 else "ear_r"
        if nx_pos > 0.23 and ny_pos < 0.74: return "broom"
        if (nz_pos < -0.14 and ny_pos < 0.36) or (nx_pos < -0.22 and ny_pos < 0.22): return "tail"
        if ny_pos > 0.53: return "head"
        if ny_pos < 0.20: return "leg_l" if nx_pos < 0.0 else "leg_r"
        return "body"
    elif cid == "zelda_slime":
        return "tendril" if ny_pos > 0.77 else "body"
    elif cid == "floating_scarecrow":
        if ny_pos > 0.65: return "head"
        if nx_pos < -0.22 and ny_pos < 0.56: return "lantern"
        if abs(nx_pos) > 0.20 and ny_pos >= 0.48: return "arms"
        return "cloak"
    elif cid == "seelie_spirit":
        if ny_pos > 0.68: return "horn_l" if nx_pos < 0.0 else "horn_r"
        if ny_pos < 0.36: return "tail"
        if nx_pos < -0.24: return "fin_l"
        if nx_pos > 0.24: return "fin_r"
        return "body"
    return "body"


def get_part_pivots(cid, H, Wx, Wz):
    if cid == "mech_golem":
        return {
            "torso":       (0.0, H * 0.54, 0.0),
            "head":        (-Wx * 0.12, H * 0.76, Wz * 0.18),
            "bell":        (Wx * 0.20, H * 0.86, -Wz * 0.02),
            "arm_heavy":   (-Wx * 0.28, H * 0.66, 0.04),
            "arm_lantern": (Wx * 0.28, H * 0.66, 0.02),
            "leg_l":       (-Wx * 0.13, H * 0.34, 0.0),
            "leg_r":       (Wx * 0.13, H * 0.34, 0.0),
        }
    elif cid == "fox_witch":
        return {
            "body":  (0.0, H * 0.40, 0.0),
            "head":  (0.0, H * 0.55, 0.0),
            "ear_l": (-Wx * 0.14, H * 0.76, 0.04),
            "ear_r": (Wx * 0.14, H * 0.76, 0.04),
            "tail":  (0.0, H * 0.22, -Wz * 0.14),
            "broom": (Wx * 0.28, H * 0.42, Wz * 0.08),
            "leg_l": (-Wx * 0.08, H * 0.20, 0.03),
            "leg_r": (Wx * 0.08, H * 0.20, 0.03),
        }
    elif cid == "zelda_slime":
        return {
            "body":    (0.0, 0.0, 0.0),
            "core":    (0.0, H * 0.34, 0.0),
            "tendril": (0.0, H * 0.77, 0.0),
        }
    elif cid == "floating_scarecrow":
        return {
            "cloak":   (0.0, H * 0.50, 0.0),
            "head":    (0.0, H * 0.66, 0.0),
            "arms":    (0.0, H * 0.58, 0.0),
            "lantern": (-Wx * 0.32, H * 0.54, Wz * 0.10),
        }
    elif cid == "seelie_spirit":
        return {
            "body":   (0.0, H * 0.52, 0.0),
            "core":   (0.0, H * 0.52, 0.02),
            "horn_l": (-Wx * 0.14, H * 0.68, 0.02),
            "horn_r": (Wx * 0.14, H * 0.68, 0.02),
            "fin_l":  (-Wx * 0.24, H * 0.48, 0.0),
            "fin_r":  (Wx * 0.24, H * 0.48, 0.0),
            "tail":   (0.0, H * 0.36, -Wz * 0.04),
        }
    return {"body": (0.0, 0.0, 0.0)}


def is_emissive_pixel(cid, r, g, b, nx_pos, ny_pos):
    if cid == "mech_golem":
        if g > 205 and b > 195 and r < 210: return True
        if nx_pos > 0.25 and ny_pos < 0.26 and g > 195 and r > 180: return True
    elif cid == "zelda_slime":
        if r > 210 and g > 140 and b < 110: return True
    elif cid == "floating_scarecrow":
        if r > 220 and g > 155 and b < 115: return True
        if b > 215 and g > 185 and r < 170: return True
    elif cid == "seelie_spirit":
        if r > 210 and g > 238 and b > 240: return True
    elif cid == "fox_witch":
        if ny_pos < 0.42 and abs(nx_pos) < 0.24 and r > 220 and g > 190 and b < 130: return True
    return False


def reconstruct_creature(spec):
    cid = spec["id"]
    img = Image.open(spec["path"]).convert("RGB")
    views = {}
    for name, box in zip(spec["order"], spec["boxes"]):
        views[name] = extract_clean_view(img, box, strip_guide_lines=(cid == "zelda_slime"))

    vf, vs, vb, vt = views["front"], views["side"], views["back"], views["top"]

    H = spec["target_height"]
    aspect_x = vf.size[0] / float(vf.size[1])
    aspect_z = (vs.size[0] / float(vs.size[1])) * spec["depth_scale"]
    Wx = H * aspect_x
    Wz = H * aspect_z

    gh = spec["grid_h"]
    gw = max(14, int(round(gh * aspect_x)))
    gd = max(14, int(round(gh * aspect_z)))
    voxel_sz = H / float(gh)

    grid = bytearray(gw * gh * gd)
    def gidx(x, y, z): return (y * gd + z) * gw + x

    for iy in range(gh):
        for iz in range(gd):
            for ix in range(gw):
                if carve_voxel_clean(cid, ix, iy, iz, gw, gh, gd, vf, vs, vb, vt, aspect_x, aspect_z):
                    grid[gidx(ix, iy, iz)] = 1

    pivots = get_part_pivots(cid, H, Wx, Wz)
    parts_splats = {k: [] for k in pivots.keys()}
    splat_rad = voxel_sz * 0.5 * spec["splat_scale"]
    total_splats = 0

    for iy in range(gh):
        v_img = 1.0 - (iy + 0.5) / float(gh)
        wy = (iy + 0.5) * voxel_sz
        ny_pos = (iy + 0.5) / float(gh)
        for iz in range(gd):
            u_side = 1.0 - (iz + 0.5) / float(gd)
            wz = ((iz + 0.5) / float(gd) - 0.5) * Wz
            nz_pos = (iz + 0.5) / float(gd) - 0.5
            for ix in range(gw):
                if not grid[gidx(ix, iy, iz)]:
                    continue
                is_surf = (
                    ix == 0 or ix == gw - 1 or
                    iy == 0 or iy == gh - 1 or
                    iz == 0 or iz == gd - 1 or
                    not grid[gidx(ix - 1, iy, iz)] or
                    not grid[gidx(ix + 1, iy, iz)] or
                    not grid[gidx(ix, iy - 1, iz)] or
                    not grid[gidx(ix, iy + 1, iz)] or
                    not grid[gidx(ix, iy, iz - 1)] or
                    not grid[gidx(ix, iy, iz + 1)]
                )
                if not is_surf:
                    continue

                # Smooth 3x3x3 outward normal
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
                part_name = assign_part(cid, nx_pos, ny_pos, nz_pos)

                # --- CLEAN DIRECTIONAL PROJECTION (ZERO CROSS-PART COLOR BLEED!) ---
                # Slender appendages (arms, legs, broom, lantern, ears, horns, fins, bell) ALWAYS
                # project from FRONT/BACK so they NEVER pick up torso/hair/broom stripes from SIDE!
                slender_parts = ("arm_heavy", "arm_lantern", "leg_l", "leg_r", "bell", "broom", "ear_l", "ear_r", "arms", "lantern", "horn_l", "horn_r", "fin_l", "fin_r", "tendril")
                if part_name in slender_parts:
                    if nz >= -0.05 and sample_mask(vf, u_front, v_img, 1):
                        col = sample_rgb(vf, u_front, v_img)
                    elif sample_mask(vb, u_back, v_img, 1):
                        col = sample_rgb(vb, u_back, v_img)
                    else:
                        col = sample_rgb(vf, u_front, v_img)
                elif cid == "fox_witch" and part_name == "tail":
                    # Fox tail: sample rich orange + white tip from SIDE (rear) or BACK!
                    if abs(nx) > abs(nz) and sample_mask(vs, u_side, v_img, 1):
                        col = sample_rgb(vs, u_side, v_img)
                    elif sample_mask(vb, u_back, v_img, 1):
                        col = sample_rgb(vb, u_back, v_img)
                    else:
                        col = sample_rgb(vs, u_side, v_img)
                elif cid == "zelda_slime":
                    # Outer translucent aqua jelly skin!
                    # Preserve crisp dark smile ONLY in front face box; avoid dark silhouette ink on sides!
                    in_smile_box = (nz > 0.32 and abs(nx_pos) < 0.16 and 0.42 < ny_pos < 0.62)
                    if nz >= 0.0:
                        col = sample_rgb(vf, u_front, v_img, avoid_dark_edge=(not in_smile_box))
                    else:
                        col = sample_rgb(vb, u_back, v_img, avoid_dark_edge=True)
                    # Replace baked orange core pixels on outer skin with glossy translucent aqua!
                    if col[0] > 140 and (col[0] - col[2]) > 25:
                        col = (98, 214, 238, 255)
                    # Also clean any lingering dark-blue silhouette edge pixels on side flanks (|nz| < 0.35)
                    if abs(nz) < 0.38 and (col[0] + col[1] + col[2]) < 290:
                        col = (84, 198, 228, 255)
                elif cid == "seelie_spirit":
                    # Outer ethereal glowing aqua body + fins + tail
                    if nz >= 0.0 and sample_mask(vf, u_front, v_img, 1):
                        col = sample_rgb(vf, u_front, v_img)
                    elif sample_mask(vb, u_back, v_img, 1):
                        col = sample_rgb(vb, u_back, v_img)
                    else:
                        col = sample_rgb(vf, u_front, v_img)
                else:
                    # Torso / Head / Cloak: FRONT for nz >= 0.15, BACK for nz <= -0.15,
                    # TOP only on genuine upward-facing crown (ny > 0.80 & ny_pos > 0.65), SIDE on true flanks!
                    v_top = ((iz + 0.5) / float(gd)) if spec["top_front_is_bottom"] else (1.0 - (iz + 0.5) / float(gd))
                    if nz >= 0.15:
                        col = sample_rgb(vf, u_front, v_img)
                    elif nz <= -0.15:
                        col = sample_rgb(vb, u_back, v_img)
                    elif ny > 0.80 and ny_pos > 0.68 and sample_mask(vt, u_front, v_top, 0):
                        col = sample_rgb(vt, u_front, v_top)
                    elif sample_mask(vs, u_side, v_img, 0):
                        col = sample_rgb(vs, u_side, v_img)
                    else:
                        col = sample_rgb(vf if nz >= 0.0 else vb, u_front if nz >= 0.0 else u_back, v_img)

                emissive = is_emissive_pixel(cid, col[0], col[1], col[2], nx_pos, ny_pos)
                pv = pivots[part_name]
                lx, ly, lz = wx - pv[0], wy - pv[1], wz - pv[2]
                parts_splats[part_name].append((lx, ly, lz, splat_rad, nx, ny, nz, col[0], col[1], col[2], 1 if emissive else 0))
                total_splats += 1

    # --- ADD TRUE 3D INTERNAL CORES FOR TRANSLUCENT CREATURES (SLIME & SEELIE!) ---
    if cid == "zelda_slime":
        # Crisp cute curved dark-teal smile on front jelly surface (+Z) right above the golden orb!
        for si in range(9):
            u_s = (si / 8.0) * 2.0 - 1.0  # [-1, +1]
            sx = u_s * (Wx * 0.135)
            sy = H * (0.485 + 0.032 * (u_s * u_s))
            sz = Wz * 0.365
            parts_splats["body"].append((sx, sy, sz, splat_rad * 0.62, 0.0, 0.1, 1.0, 22, 84, 118, 0))
            total_splats += 1
        # Smooth luminous golden pearl floating INSIDE the lower-middle ChuChu belly!
        pivots["core"] = (0.0, H * 0.29, 0.0)
        core_r = H * 0.118
        for i in range(72):
            t_f = (i + 0.5) / 72.0
            yy = 1.0 - 2.0 * t_f
            rr = math.sqrt(max(0.0, 1.0 - yy * yy))
            th = math.pi * (3.0 - math.sqrt(5.0)) * i
            ux, uy, uz = math.cos(th) * rr, yy, math.sin(th) * rr
            # Single clean spherical shading across the whole golden orb (bright cream-yellow top-left -> rich gold -> warm orange rim!)
            hl = max(0.0, -ux * 0.45 + uy * 0.65 + uz * 0.60)
            if hl > 0.72:
                cr, cg, cb = 255, 252, 206
            elif hl > 0.35:
                cr, cg, cb = 255, 212, 74
            elif hl > -0.15:
                cr, cg, cb = 244, 168, 42
            else:
                cr, cg, cb = 214, 118, 28
            parts_splats["core"].append((ux * core_r, uy * core_r, uz * core_r, splat_rad * 1.65, ux, uy, uz, cr, cg, cb, 2))
            total_splats += 1
    elif cid == "seelie_spirit":
        # Radiant pure white-cyan pearl core floating inside Seelie orb!
        core_r = H * 0.082
        for i in range(56):
            t_f = (i + 0.5) / 56.0
            yy = 1.0 - 2.0 * t_f
            rr = math.sqrt(max(0.0, 1.0 - yy * yy))
            th = math.pi * (3.0 - math.sqrt(5.0)) * i
            ux, uy, uz = math.cos(th) * rr, yy, math.sin(th) * rr
            hl = max(0.0, uy * 0.5 + uz * 0.7)
            if hl > 0.35:
                cr, cg, cb = 248, 255, 255
            else:
                cr, cg, cb = 198, 248, 255
            parts_splats["core"].append((ux * core_r, uy * core_r, uz * core_r, splat_rad * 1.60, ux, uy, uz, cr, cg, cb, 2))
            total_splats += 1

    # Write compact binary .tsplat
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, f"{cid}.tsplat")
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
    kb = os.path.getsize(out_path) / 1024.0
    print(f"BUILT {cid:20s}: grid={gw}x{gh}x{gd} | splats={total_splats:4d} | parts={len(non_empty)} | size={kb:.1f} KB")
    return vf, vs, vb, parts_splats, pivots, H, Wx, Wz


def render_4angle_preview(all_results):
    """Renders Original FRONT vs Reconstructed FRONT / 3/4 / SIDE / BACK side-by-side!"""
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    W_cell, H_cell = 200, 200
    sheet = Image.new("RGB", (W_cell * 5, H_cell * len(all_results)), (236, 245, 250))

    for row_i, (cid, vf, vs, vb, parts_splats, pivots, H, Wx, Wz) in enumerate(all_results):
        orig = vf.copy()
        orig.thumbnail((W_cell - 16, H_cell - 16), Image.Resampling.NEAREST)
        sheet.paste(orig, ((W_cell - orig.size[0]) // 2, row_i * H_cell + (H_cell - orig.size[1]) // 2), orig)

        world_pts = []
        for pname, splats in parts_splats.items():
            pv = pivots[pname]
            for s in splats:
                world_pts.append((s[0] + pv[0], s[1] + pv[1], s[2] + pv[2], s[3], s[7], s[8], s[9], s[10]))

        for col_i, yaw_deg in [(1, 0.0), (2, 36.0), (3, 90.0), (4, 180.0)]:
            cy = math.cos(math.radians(yaw_deg))
            sy = math.sin(math.radians(yaw_deg))
            scale_px = (H_cell - 22) / max(H, Wx * 1.05, Wz * 1.05)
            cx0 = col_i * W_cell + W_cell // 2
            cy0 = row_i * H_cell + H_cell - 11

            proj = []
            for x, y, z, rad, r, g, b, fl in world_pts:
                rx = x * cy + z * sy
                rz = -x * sy + z * cy
                # Pull internal_core (fl==2) softly forward toward camera just like GPU shader!
                if fl == 2:
                    rz += H * 0.42
                proj.append((rz, rx, y, rad, r, g, b))
            proj.sort(key=lambda t: t[0])

            draw = ImageDraw.Draw(sheet)
            for rz, rx, y, rad, r, g, b in proj:
                px_x = cx0 + rx * scale_px
                px_y = cy0 - y * scale_px
                pr = max(1.6, rad * scale_px)
                draw.ellipse((px_x - pr, px_y - pr, px_x + pr, px_y + pr), fill=(r, g, b))

    out_img = os.path.join(PREVIEW_DIR, "recon_preview_all5_v2.png")
    sheet.save(out_img)
    print("PREVIEW_SAVED:", out_img)


if __name__ == "__main__":
    results = []
    for sp in SPECS:
        vf, vs, vb, parts_splats, pivots, H, Wx, Wz = reconstruct_creature(sp)
        results.append((sp["id"], vf, vs, vb, parts_splats, pivots, H, Wx, Wz))
    render_4angle_preview(results)
