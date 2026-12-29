#!/usr/bin/env python3
"""
TERARIUM v0.13 — PRO 4-VIEW ORTHOGRAPHIC 3D PIXEL-ART GAUSSIAN SPLAT RECONSTRUCTOR
Reconstructs ALL 13 Terarium creatures (11 user turnaround sheets + 2 original sheets)
directly from their 4 orthographic views (FRONT / SIDE / BACK / TOP) with:
  - Higher-definition grids + tighter non-bloated splat radii (razor-sharp faces & details!)
  - Explicit SIDE orientation support (faces LEFT vs faces RIGHT — critical for Zombie!)
  - Part-aware 3D volume sculpting (quadrupeds, bipeds, winged birds, outstretched arms/claws)
  - Dedicated HIGH-CLARITY 3D PROP REINFORCEMENT:
      * Golem's glowing hanging glass lantern + cyan eye lens + 4-bar chest vent
      * Fox Witch's continuous wooden broomstick shaft + flower head
      * Scarecrow's glowing hanging brass lantern
      * Skeleton's wooden & steel crossbow + bolt + glowing red eyes
      * Retro Owl's gleaming golden key pendant
      * Retro Fox's emerald leaf collar pendant
      * Zelda Slime's smooth golden pearl core + crisp cute smile
      * Seelie Spirit's radiant white-cyan pearl core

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
PREVIEW_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/48b3afba-128c-4716-9309-7a24e6de8826/scratch/v13_recon"

SPECS = [
    # ==================== ORIGINAL 5 USER CREATURES (UPGRADED!) ====================
    {
        "id": "mech_golem",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-loexo0.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(18, 110, 292, 508), (295, 110, 498, 508), (502, 110, 772, 508), (772, 110, 1006, 508)],
        "side_faces_left": True,
        "top_front_is_bottom": True,
        "target_height": 3.85,
        "grid_h": 54,
        "splat_scale": 1.26,
        "depth_scale": 0.90,
    },
    {
        "id": "fox_witch",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-dz13n3.jpg",
        "order": ["front", "back", "side", "top"],
        "boxes": [(20, 72, 272, 514), (274, 72, 518, 514), (520, 72, 762, 514), (762, 72, 1005, 514)],
        "side_faces_left": True,
        "top_front_is_bottom": True,
        "target_height": 2.35,
        "grid_h": 56,
        "splat_scale": 1.24,
        "depth_scale": 0.86,
    },
    {
        "id": "zelda_slime",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-zgrbjb.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(28, 150, 260, 438), (275, 150, 505, 438), (520, 150, 752, 438), (765, 150, 998, 438)],
        "side_faces_left": True,
        "top_front_is_bottom": True,
        "target_height": 1.60,
        "grid_h": 42,
        "splat_scale": 1.38,
        "depth_scale": 1.0,
    },
    {
        "id": "floating_scarecrow",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-bphclb.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(22, 95, 296, 476), (298, 95, 478, 476), (484, 95, 752, 476), (750, 95, 1002, 476)],
        "side_faces_left": True,
        "top_front_is_bottom": True,
        "target_height": 3.05,
        "grid_h": 52,
        "splat_scale": 1.28,
        "depth_scale": 0.88,
    },
    {
        "id": "seelie_spirit",
        "path": "/home/antigravity/upload/fd22a514-a173-4d57-8ff4-2543a3b9b0ec/photo-20261229-082925-hzipnq.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(30, 110, 260, 482), (275, 110, 508, 482), (520, 110, 752, 482), (760, 110, 998, 482)],
        "side_faces_left": True,
        "top_front_is_bottom": False,
        "target_height": 1.65,
        "grid_h": 44,
        "splat_scale": 1.36,
        "depth_scale": 0.90,
    },
    # ==================== 6 NEW USER CREATURES ====================
    {
        "id": "zelda_cow",
        "path": "/home/antigravity/upload/b2acf9cd-babd-4736-8db1-c2ac73714ace/photo-20261229-091711-wzb4y5.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(28, 98, 232, 486), (240, 98, 586, 486), (588, 98, 782, 486), (796, 98, 996, 492)],
        "side_faces_left": True,
        "top_front_is_bottom": False,
        "target_height": 2.15,
        "grid_h": 46,
        "splat_scale": 1.28,
        "depth_scale": 0.96,
    },
    {
        "id": "retro_zombie",
        "path": "/home/antigravity/upload/b2acf9cd-babd-4736-8db1-c2ac73714ace/photo-20261229-091710-3pwrjc.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(24, 126, 276, 492), (284, 126, 520, 492), (528, 126, 754, 492), (776, 126, 988, 492)],
        "side_faces_left": False, # CRITICAL: Zombie SIDE faces RIGHT!
        "top_front_is_bottom": False,
        "target_height": 2.25,
        "grid_h": 50,
        "splat_scale": 1.26,
        "depth_scale": 0.92,
    },
    {
        "id": "retro_fox",
        "path": "/home/antigravity/upload/b2acf9cd-babd-4736-8db1-c2ac73714ace/photo-20261229-091710-rsu4u2.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(58, 112, 244, 456), (246, 112, 602, 456), (628, 112, 768, 456), (826, 112, 962, 502)],
        "side_faces_left": True,
        "top_front_is_bottom": False,
        "target_height": 1.35,
        "grid_h": 44,
        "splat_scale": 1.28,
        "depth_scale": 0.96,
    },
    {
        "id": "skeleton_crossbow",
        "path": "/home/antigravity/upload/b2acf9cd-babd-4736-8db1-c2ac73714ace/photo-20261229-091711-92v120.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(34, 100, 268, 508), (274, 100, 498, 508), (510, 100, 746, 508), (756, 100, 990, 508)],
        "side_faces_left": True,
        "top_front_is_bottom": False,
        "target_height": 2.55,
        "grid_h": 56,
        "splat_scale": 1.24,
        "depth_scale": 0.92,
    },
    {
        "id": "cute_bird",
        "path": "/home/antigravity/upload/b2acf9cd-babd-4736-8db1-c2ac73714ace/photo-20261229-091818-5at3k9.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(32, 144, 248, 460), (260, 144, 532, 460), (540, 144, 752, 460), (776, 144, 992, 460)],
        "side_faces_left": True,
        "top_front_is_bottom": False,
        "target_height": 0.92,
        "grid_h": 40,
        "splat_scale": 1.32,
        "depth_scale": 0.94,
    },
    {
        "id": "retro_owl",
        "path": "/home/antigravity/upload/b2acf9cd-babd-4736-8db1-c2ac73714ace/photo-20261229-091858-snwx4c.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(32, 130, 252, 496), (276, 130, 516, 496), (524, 130, 750, 496), (772, 130, 992, 496)],
        "side_faces_left": True,
        "top_front_is_bottom": False,
        "target_height": 1.30,
        "grid_h": 46,
        "splat_scale": 1.28,
        "depth_scale": 0.94,
    },
    # ==================== 2 ORIGINAL TERARIUM CREATURES ====================
    {
        "id": "mushroom_sprite",
        "path": "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/48b3afba-128c-4716-9309-7a24e6de8826/turnaround_mushroom_sprite_1798546807954.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(64, 188, 332, 554), (382, 188, 648, 554), (696, 188, 968, 554), (1012, 188, 1282, 554)],
        "side_faces_left": True,
        "top_front_is_bottom": True,
        "target_height": 1.45,
        "grid_h": 46,
        "splat_scale": 1.30,
        "depth_scale": 0.96,
    },
    {
        "id": "crystal_crab",
        "path": "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/48b3afba-128c-4716-9309-7a24e6de8826/turnaround_crystal_crab_1798546811616.jpg",
        "order": ["front", "side", "back", "top"],
        "boxes": [(28, 188, 338, 552), (350, 188, 662, 552), (682, 188, 992, 552), (1006, 188, 1316, 552)],
        "side_faces_left": True,
        "top_front_is_bottom": False,
        "target_height": 1.75,
        "grid_h": 34,
        "splat_scale": 1.38,
        "depth_scale": 0.96,
    },
]


def is_bg_pixel(r, g, b):
    mn = min(r, g, b)
    mx = max(r, g, b)
    if mn >= 230:
        return True
    if mn >= 182 and (mx - mn) <= 44 and (r + g + b) >= 605:
        return True
    if mn >= 214 and (mx - mn) <= 28:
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

    # Remove tiny disconnected floating noise islands & stray dashed guide fragments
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
                if len(comp) < 20 or (max(ys) - min(ys) <= 3 and len(comp) < 110):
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

    out = Image.new("RGBA", (x1 - x0 + 1, y1 - y0 + 1), (0, 0, 0, 0))
    opx = out.load()
    for y in range(y0, y1 + 1):
        row = y * w
        for x in range(x0, x1 + 1):
            if mask[row + x]:
                r, g, b = px[x, y]
                opx[x - x0, y - y0] = (r, g, b, 255)

    if strip_guide_lines:
        ow, oh = out.size
        for y in range(2, oh - 2):
            for x in range(2, ow - 2):
                r, g, b, a = opx[x, y]
                if a < 128: continue
                above = opx[x, y - 2]
                below = opx[x, y + 2]
                if above[3] > 128 and below[3] > 128:
                    sat = max(r, g, b) - min(r, g, b)
                    ab_sat = max(above[0], above[1], above[2]) - min(above[0], above[1], above[2])
                    bl_sat = max(below[0], below[1], below[2]) - min(below[0], below[1], below[2])
                    if sat < 55 and ab_sat > 60 and bl_sat > 60 and int(oh * 0.30) < y < int(oh * 0.56):
                        if (r + g + b) > 360:
                            opx[x, y] = ((above[0] + below[0]) // 2, (above[1] + below[1]) // 2, (above[2] + below[2]) // 2, 255)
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
        if avoid_dark_edge and (c[0] + c[1] + c[2]) < 150:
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


def carve_voxel_clean(cid, ix, iy, iz, gw, gh, gd, vf, vs, vb, vt, aspect_x, aspect_z, side_faces_left, top_front_is_bottom):
    u_f = (ix + 0.5) / float(gw)
    u_b = 1.0 - u_f
    v = 1.0 - (iy + 0.5) / float(gh)
    nz_01 = (iz + 0.5) / float(gd) # 0 = BACK (-Z), 1 = FRONT (+Z)
    u_s = (1.0 - nz_01) if side_faces_left else nz_01
    v_top = nz_01 if top_front_is_bottom else (1.0 - nz_01)

    nx = u_f - 0.5
    ny = (iy + 0.5) / float(gh)
    nz = nz_01 - 0.5

    in_front = sample_mask(vf, u_f, v, 0)
    in_back = sample_mask(vb, u_b, v, 0)
    in_side = sample_mask(vs, u_s, v, 1)
    in_top = sample_mask(vt, u_f, v_top, 2)

    # ------------------------------------------------------------------
    # 1. ANCIENT MECHANICAL GOLEM
    # ------------------------------------------------------------------
    if cid == "mech_golem":
        if not (in_front or in_back): return False
        # Skip fuzzy lower lantern zone on right hand -> replaced by razor-sharp 3D prop!
        if nx > 0.25 and ny < 0.24:
            return False
        if nx < -0.25:
            span = row_x_span(vf, v, 0.0, 0.26)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.032, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            z_center = 0.02 + max(0.0, 0.52 - ny) * 0.40
            rz = max(0.055, (rx_u * aspect_x / aspect_z) * 0.94)
            return (dx_n * dx_n + ((nz - z_center) / rz) ** 2) <= 1.04
        if nx > 0.25:
            span = row_x_span(vf, v, 0.74, 1.0)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.028, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            rz = max(0.050, (rx_u * aspect_x / aspect_z) * 0.92)
            return (dx_n * dx_n + ((nz - 0.02) / rz) ** 2) <= 1.04
        if ny < 0.34:
            span = row_x_span(vf, v, 0.24, 0.50) if nx < 0.0 else row_x_span(vf, v, 0.50, 0.76)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.032, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            z_center = 0.08 if ny < 0.07 else -0.02
            rz = 0.21 if ny < 0.07 else max(0.075, (rx_u * aspect_x / aspect_z) * 1.06)
            return (dx_n * dx_n + ((nz - z_center) / rz) ** 2) <= 1.04
        if ny > 0.74 and nx < 0.13:
            if not in_side: return False
            span = row_x_span(vf, v, 0.24, 0.64)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.04, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            rz = max(0.14, (rx_u * aspect_x / aspect_z) * 0.95)
            return (dx_n * dx_n + ((nz - 0.22) / rz) ** 2) <= 1.06
        if ny > 0.74 and nx >= 0.13:
            span = row_x_span(vf, v, 0.58, 0.86)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.028, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            rz = max(0.075, (rx_u * aspect_x / aspect_z) * 1.0)
            return (dx_n * dx_n + ((nz + 0.02) / rz) ** 2) <= 1.04
        if not in_side: return False
        span_x = row_x_span(vf, v, 0.22, 0.78)
        span_z = row_x_span(vs, v, 0.08, 0.98)
        if span_x is None or span_z is None: return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.05, 0.5 * (span_x[1] - span_x[0]))
        z_max = min(0.26, 0.5 - span_z[0]); z_min = 0.5 - span_z[1]
        cz = 0.5 * (z_min + z_max); rz = max(0.10, 0.5 * (z_max - z_min))
        return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.06

    # ------------------------------------------------------------------
    # 2. CHIBI FOX WITCH (Broom stick built as razor-sharp dedicated prop!)
    # ------------------------------------------------------------------
    elif cid == "fox_witch":
        # Keep plump round flower broom head at bottom-right; replace fragmented upper shaft with clean 3D shaft prop!
        if nx > 0.24 and ny < 0.74:
            if ny >= 0.19:
                return False # Replaced by crisp wooden broomstick prop!
            if not in_front: return False
            span = row_x_span(vf, v, 0.72, 1.0)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.028, 0.5 * (span[1] - span[0]))
            dx_n = (u_f - cx_u) / rx_u
            rz = max(0.06, (rx_u * aspect_x / aspect_z) * 0.96)
            return (dx_n * dx_n + ((nz - 0.13) / rz) ** 2) <= 1.06
        if nz < -0.14 and ny < 0.36:
            if not in_side: return False
            t_back = min(1.0, max(0.0, (-nz - 0.14) / 0.36))
            tail_cx = -0.04 - t_back * 0.20; tail_rx = 0.16 * (1.0 - 0.35 * t_back)
            return abs(nx - tail_cx) <= tail_rx
        if not (in_front or in_back): return False
        if ny > 0.76:
            span = row_x_span(vf, v, 0.15, 0.50) if nx < 0.0 else row_x_span(vf, v, 0.50, 0.85)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.025, 0.5 * (span[1] - span[0]))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - 0.04) / 0.11) ** 2) <= 1.04
        if ny < 0.20:
            if nx < -0.22:
                span = row_x_span(vf, v, 0.0, 0.28)
                if span is None: return False
                cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.03, 0.5 * (span[1] - span[0]))
                return (((u_f - cx_u) / rx_u) ** 2 + ((nz + 0.18) / 0.14) ** 2) <= 1.05
            span = row_x_span(vf, v, 0.28, 0.50) if nx < 0.0 else row_x_span(vf, v, 0.50, 0.72)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.03, 0.5 * (span[1] - span[0]))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - 0.03) / 0.11) ** 2) <= 1.04
        span_x = row_x_span(vf, v, 0.04, 0.74)
        if span_x is None: return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.06, 0.5 * (span_x[1] - span_x[0]))
        z_center = -0.02 if ny >= 0.52 else 0.01
        rz = min(0.26, max(0.15, (rx_u * aspect_x / aspect_z) * 0.78))
        return (((u_f - cx_u) / rx_u) ** 2 + ((nz - z_center) / rz) ** 2) <= 1.04

    # ------------------------------------------------------------------
    # 3. ZELDA-STYLE SLIME
    # ------------------------------------------------------------------
    elif cid == "zelda_slime":
        if not (in_front or in_back) or not in_side: return False
        if ny > 0.77:
            span_x = row_x_span(vf, v, 0.20, 0.80); span_z = row_x_span(vs, v, 0.20, 0.80)
            if span_x is None or span_z is None: return False
            cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.03, 0.5 * (span_x[1] - span_x[0]))
            cz = 0.5 * ((0.5 - span_z[0]) + (0.5 - span_z[1])); rz = max(0.04, 0.5 * (span_z[1] - span_z[0]))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.10
        span_x = row_x_span(vf, v, 0.0, 1.0)
        if span_x is None: return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.06, 0.5 * (span_x[1] - span_x[0]))
        dx_n = (u_f - cx_u) / rx_u; dz_n = nz / max(0.06, rx_u)
        wave = 1.0 + (0.045 * math.cos(math.atan2(dz_n, dx_n) * 7.0) if ny < 0.14 else 0.0)
        return (dx_n * dx_n + dz_n * dz_n) <= (wave * wave)

    # ------------------------------------------------------------------
    # 4. MAGICAL FLOATING SCARECROW
    # ------------------------------------------------------------------
    elif cid == "floating_scarecrow":
        if not (in_front or in_back): return False
        if nx < -0.22 and ny < 0.54:
            return False # Replaced with razor-sharp glowing brass lantern prop!
        if abs(nx) > 0.20 and 0.48 <= ny <= 0.68:
            return abs(nz) <= 0.12
        if ny > 0.65:
            if not in_side: return False
            span_x = row_x_span(vf, v, 0.18, 0.82); span_z = row_x_span(vs, v, 0.0, 1.0)
            if span_x is None or span_z is None: return False
            cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.04, 0.5 * (span_x[1] - span_x[0]))
            cz = 0.5 * ((0.5 - span_z[1]) + (0.5 - span_z[0])); rz = max(0.08, 0.5 * (span_z[1] - span_z[0]))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.06
        if not in_side: return False
        span_x = row_x_span(vf, v, 0.20, 0.80); span_z = row_x_span(vs, v, 0.20, 0.96)
        if span_x is None or span_z is None: return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.04, 0.5 * (span_x[1] - span_x[0]))
        z_max = min(0.24, 0.5 - span_z[0]); z_min = 0.5 - span_z[1]
        cz = 0.5 * (z_min + z_max); rz = max(0.09, 0.5 * (z_max - z_min))
        return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.06

    # ------------------------------------------------------------------
    # 5. SEELIE SPIRIT
    # ------------------------------------------------------------------
    elif cid == "seelie_spirit":
        if not (in_front or in_back): return False
        if ny > 0.68:
            return abs(nz - (0.02 - ((ny - 0.68) / 0.32) * 0.22)) <= 0.065
        if abs(nx) > 0.24:
            return abs(nz + ((abs(nx) - 0.24) / 0.26) * 0.14) <= 0.06
        if ny < 0.38:
            t_dn = (0.38 - ny) / 0.38
            return abs(nz - (-0.02 - t_dn * 0.22)) <= (0.11 * (1.0 - 0.50 * t_dn))
        span_x = row_x_span(vf, v, 0.20, 0.80)
        if span_x is None: return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.06, 0.5 * (span_x[1] - span_x[0]))
        return (((u_f - cx_u) / rx_u) ** 2 + ((nz - 0.04) / max(0.10, (rx_u * aspect_x / aspect_z) * 0.95)) ** 2) <= 1.04

    # ------------------------------------------------------------------
    # 6. ZELDA-STYLE COW (Quadruped + crisp single horns + ears + cowbell + tail!)
    # ------------------------------------------------------------------
    elif cid == "zelda_cow":
        if not in_side: return False
        # Horns (ny > 0.72) -> crisp single curved golden horns centered at nz = +0.23!
        if ny > 0.72:
            if not (in_front or in_back): return False
            return abs(nz - 0.23) <= 0.055
        # Ears (ny in [0.58, 0.72], |nx| > 0.28) -> crisp single ear pair at nz = +0.19!
        if ny > 0.58 and abs(nx) > 0.28:
            if not (in_front or in_back): return False
            return abs(nz - 0.19) <= 0.048
        # Tail hanging off rear (nz < -0.34)
        if nz < -0.34:
            return abs(nx) <= 0.085
        # Hanging cowbell on chest (ny in [0.20, 0.42], nz in [0.24, 0.40], |nx| < 0.14)
        if ny < 0.42 and ny > 0.18 and nz > 0.22 and abs(nx) < 0.14:
            return (nx / 0.12) ** 2 + ((nz - 0.31) / 0.09) ** 2 <= 1.0
        # Four articulated legs (ny < 0.24) -> cleanly split left/right AND front/back via SIDE!
        if ny < 0.24:
            if not (in_front or in_back): return False
            if abs(nx) < 0.06 or abs(nx) > 0.36: return False
            return True
        if not (in_front or in_back): return False
        if nz > 0.12:
            head_rx = 0.28 if nz < 0.34 else 0.19
            return abs(nx) <= head_rx
        return abs(nx) <= 0.36 and in_top

    # ------------------------------------------------------------------
    # 7. RETRO GAME ZOMBIE (SIDE faces RIGHT -> outstretched arms reach +Z!)
    # ------------------------------------------------------------------
    elif cid == "retro_zombie":
        if not in_side: return False
        if nz > 0.14 and 0.38 <= ny <= 0.64:
            if abs(nx) < 0.20: return False
            span = row_x_span(vf, v, 0.0, 0.32) if nx < 0.0 else row_x_span(vf, v, 0.68, 1.0)
            if span is None: return False
            return span[0] <= u_f <= span[1]
        if not (in_front or in_back): return False
        if ny > 0.62:
            span_x = row_x_span(vf, v, 0.15, 0.85)
            span_z = row_x_span(vs, v, 0.0, 1.0)
            if span_x is None or span_z is None: return False
            cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.05, 0.5 * (span_x[1] - span_x[0]))
            z_min = span_z[0] - 0.5; z_max = span_z[1] - 0.5
            cz = 0.5 * (z_min + z_max); rz = max(0.10, 0.5 * (z_max - z_min))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.06
        if ny < 0.34:
            span = row_x_span(vf, v, 0.12, 0.50) if nx < 0.0 else row_x_span(vf, v, 0.50, 0.88)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.035, 0.5 * (span[1] - span[0]))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz + 0.08) / 0.18) ** 2) <= 1.06
        if abs(nx) > 0.28:
            return nz > -0.14 and nz < 0.20
        return nz > -0.22 and nz < 0.14

    # ------------------------------------------------------------------
    # 8. RETRO GAME FOX (Quadruped woodland fox + crisp single ears + wide cheeks + tail!)
    # ------------------------------------------------------------------
    elif cid == "retro_fox":
        if not in_side: return False
        # Big fluffy fox tail extending cleanly behind (-Z: nz < -0.20)!
        if nz < -0.20:
            t_b = min(1.0, max(0.0, (-nz - 0.20) / 0.30))
            return abs(nx) <= (0.20 * (1.0 - 0.32 * t_b))
        # Tall pointed dark-tipped ears (ny > 0.72) -> SINGLE crisp ear pair at nz = +0.20!
        if ny > 0.72:
            if not (in_front or in_back): return False
            return abs(nz - 0.20) <= 0.052
        # Slender dark-brown fox legs (ny < 0.28)
        if ny < 0.28:
            if abs(nx) < 0.06 or abs(nx) > 0.34: return False
            return True
        # Head & pointed snout (nz > 0.12) -> full fluffy fox cheeks matching FRONT!
        if nz > 0.12:
            if not (in_front or in_back): return False
            head_rx = 0.46 if nz < 0.29 else (0.24 if nz < 0.39 else 0.11)
            return abs(nx) <= head_rx
        # Slender orange fox body (nz in [-0.20, 0.12])
        return abs(nx) <= 0.32

    # ------------------------------------------------------------------
    # 9. RETRO SKELETON WITH CROSSBOW (Biped + forward crossbow + back quiver!)
    # ------------------------------------------------------------------
    elif cid == "skeleton_crossbow":
        if not in_side: return False
        # Crossbow sticking out front (+Z: nz > 0.14, ny in [0.28, 0.54]) -> carved cleanly + reinforced!
        if nz > 0.14 and 0.28 <= ny <= 0.56:
            return in_front and in_top
        # Quiver of arrows on back (-Z: nz < -0.14, ny in [0.46, 0.84])
        if nz < -0.14 and 0.46 <= ny <= 0.86:
            return in_back and abs(nx) < 0.30
        if not (in_front or in_back): return False
        # Skull (ny > 0.72) -> clean spherical skull!
        if ny > 0.72:
            span_x = row_x_span(vf, v, 0.20, 0.80); span_z = row_x_span(vs, v, 0.0, 0.78)
            if span_x is None or span_z is None: return False
            cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.04, 0.5 * (span_x[1] - span_x[0]))
            z_max = 0.5 - span_z[0]; z_min = 0.5 - span_z[1]
            cz = 0.5 * (z_min + z_max); rz = max(0.10, 0.5 * (z_max - z_min))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.06
        # Bony arms (|nx| > 0.22, ny in [0.38, 0.72])
        if abs(nx) > 0.22 and ny > 0.36:
            span = row_x_span(vf, v, 0.0, 0.30) if nx < 0.0 else row_x_span(vf, v, 0.70, 1.0)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.028, 0.5 * (span[1] - span[0]))
            z_c = 0.02 + max(0.0, 0.62 - ny) * 0.45
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - z_c) / 0.08) ** 2) <= 1.06
        # Bony legs (ny < 0.30)
        if ny < 0.30:
            span = row_x_span(vf, v, 0.14, 0.50) if nx < 0.0 else row_x_span(vf, v, 0.50, 0.86)
            if span is None: return False
            cx_u = 0.5 * (span[0] + span[1]); rx_u = max(0.028, 0.5 * (span[1] - span[0]))
            rz = 0.16 if ny < 0.07 else 0.085
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - 0.02) / rz) ** 2) <= 1.06
        # Ribcage + red tattered loincloth (center)
        span_x = row_x_span(vf, v, 0.20, 0.80)
        if span_x is None: return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.04, 0.5 * (span_x[1] - span_x[0]))
        return (((u_f - cx_u) / rx_u) ** 2 + ((nz + 0.02) / 0.16) ** 2) <= 1.06

    # ------------------------------------------------------------------
    # 10. CUTE BLUE BIRD (Plump songbird + beak + head flower + wings + tail!)
    # ------------------------------------------------------------------
    elif cid == "cute_bird":
        if not in_side: return False
        # Cute pointy tail sticking out behind (-Z: nz < -0.28)
        if nz < -0.28:
            return abs(nx) <= 0.14
        if not (in_front or in_back): return False
        # Tiny orange bird feet (ny < 0.15)
        if ny < 0.15:
            return abs(nx) >= 0.06 and abs(nx) <= 0.34 and abs(nz - 0.02) <= 0.16
        # Plump round songbird body + wings + head + beak!
        return in_top

    # ------------------------------------------------------------------
    # 11. RETRO GAME OWL (Horned owl + golden key pendant + wings + tail!)
    # ------------------------------------------------------------------
    elif cid == "retro_owl":
        if not in_side: return False
        if not (in_front or in_back): return False
        if ny < 0.14:
            return abs(nx) >= 0.06 and abs(nx) <= 0.36 and abs(nz - 0.06) <= 0.18
        if ny > 0.82:
            # Pointed feather ear tufts on head top
            return abs(nz - 0.08) <= 0.14
        return in_top

    # ------------------------------------------------------------------
    # 12. ORIGINAL #1: WALKING RED MUSHROOM SPRITE (Toadstool cap + scarf + leaf arms!)
    # ------------------------------------------------------------------
    elif cid == "mushroom_sprite":
        if not in_side or not (in_front or in_back): return False
        # Little leaf arms sticking out sides (|nx| > 0.30, ny in [0.22, 0.44])
        if abs(nx) > 0.30 and ny < 0.48:
            return abs(nz) <= 0.12
        # Big round red spotted toadstool cap (ny > 0.48) -> smooth circular dome!
        if ny > 0.48:
            span_x = row_x_span(vf, v, 0.0, 1.0); span_z = row_x_span(vs, v, 0.0, 1.0)
            if span_x is None or span_z is None: return False
            cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.05, 0.5 * (span_x[1] - span_x[0]))
            cz = 0.5 * ((0.5 - span_z[1]) + (0.5 - span_z[0])); rz = max(0.08, 0.5 * (span_z[1] - span_z[0]))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.06
        # Plump cream stem body + scarf + stubby feet
        span_x = row_x_span(vf, v, 0.18, 0.82); span_z = row_x_span(vs, v, 0.14, 0.88)
        if span_x is None or span_z is None: return False
        cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.04, 0.5 * (span_x[1] - span_x[0]))
        cz = 0.5 * ((0.5 - span_z[1]) + (0.5 - span_z[0])); rz = max(0.08, 0.5 * (span_z[1] - span_z[0]))
        return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.06

    # ------------------------------------------------------------------
    # 13. ORIGINAL #2: AMETHYST CRYSTAL ROCK CRAB (Rounded stone dome + crystals + crisp claws!)
    # ------------------------------------------------------------------
    elif cid == "crystal_crab":
        if not in_side or not (in_front or in_back): return False
        # Glowing amethyst crystal crown on top of shell (ny > 0.56)
        if ny > 0.56:
            span_x = row_x_span(vf, v, 0.14, 0.86); span_z = row_x_span(vs, v, 0.18, 0.86)
            if span_x is None or span_z is None: return False
            cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.03, 0.5 * (span_x[1] - span_x[0]))
            cz = 0.5 * ((0.5 - span_z[1]) + (0.5 - span_z[0])); rz = max(0.05, 0.5 * (span_z[1] - span_z[0]))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.06
        # Rounded elliptical mossy stone carapace dome (ny in [0.32, 0.56])!
        if ny >= 0.32:
            span_x = row_x_span(vf, v, 0.06, 0.94); span_z = row_x_span(vs, v, 0.08, 0.96)
            if span_x is None or span_z is None: return False
            cx_u = 0.5 * (span_x[0] + span_x[1]); rx_u = max(0.06, 0.5 * (span_x[1] - span_x[0]))
            z_max = min(0.32, 0.5 - span_z[0]); z_min = 0.5 - span_z[1]
            cz = 0.5 * (z_min + z_max); rz = max(0.10, 0.5 * (z_max - z_min))
            return (((u_f - cx_u) / rx_u) ** 2 + ((nz - cz) / rz) ** 2) <= 1.04
        # Forward pincer claws (ny < 0.32, nz > 0.14) -> cleanly separated left & right claws!
        if nz > 0.14:
            return in_top and abs(nx) > 0.08 and abs(nx) < 0.38
        # Side articulated crab legs (ny < 0.32, |nx| > 0.24) -> crisp leg silhouette!
        if abs(nx) > 0.24:
            return in_top and (abs(nz + 0.04) <= 0.34)
        # Underbelly core
        return (nx / 0.24) ** 2 + ((nz + 0.04) / 0.24) ** 2 <= 1.0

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
        if nx_pos > 0.24 and ny_pos < 0.74: return "broom"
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
    elif cid == "zelda_cow":
        if nz_pos < -0.34: return "tail"
        if ny_pos < 0.42 and ny_pos > 0.18 and nz_pos > 0.22 and abs(nx_pos) < 0.14: return "bell"
        if nz_pos > 0.12 and ny_pos > 0.36: return "head"
        if ny_pos < 0.24:
            if nz_pos >= 0.0: return "leg_fl" if nx_pos < 0.0 else "leg_fr"
            return "leg_bl" if nx_pos < 0.0 else "leg_br"
        return "body"
    elif cid == "retro_zombie":
        if ny_pos > 0.62: return "head"
        if ny_pos < 0.34: return "leg_l" if nx_pos < 0.0 else "leg_r"
        if nx_pos < -0.22 or (nz_pos > 0.14 and nx_pos < 0.0): return "arm_l"
        if nx_pos > 0.22 or (nz_pos > 0.14 and nx_pos >= 0.0): return "arm_r"
        return "torso"
    elif cid == "retro_fox":
        if nz_pos < -0.20: return "tail"
        if nz_pos > 0.14 and ny_pos > 0.34: return "head"
        if ny_pos < 0.28:
            if nz_pos >= 0.0: return "leg_fl" if nx_pos < 0.0 else "leg_fr"
            return "leg_bl" if nx_pos < 0.0 else "leg_br"
        return "body"
    elif cid == "skeleton_crossbow":
        if ny_pos > 0.72: return "head"
        if nz_pos > 0.12 and 0.28 <= ny_pos <= 0.56: return "crossbow"
        if ny_pos < 0.30: return "leg_l" if nx_pos < 0.0 else "leg_r"
        if abs(nx_pos) > 0.24 and ny_pos > 0.36: return "arm_l" if nx_pos < 0.0 else "arm_r"
        return "torso"
    elif cid == "cute_bird":
        if nz_pos < -0.28: return "tail"
        if nx_pos < -0.28 and 0.20 <= ny_pos <= 0.58: return "wing_l"
        if nx_pos > 0.28 and 0.20 <= ny_pos <= 0.58: return "wing_r"
        return "body"
    elif cid == "retro_owl":
        if ny_pos > 0.60: return "head"
        if nx_pos < -0.26 and 0.18 <= ny_pos <= 0.60: return "wing_l"
        if nx_pos > 0.26 and 0.18 <= ny_pos <= 0.60: return "wing_r"
        return "body"
    elif cid == "mushroom_sprite":
        if ny_pos > 0.48: return "cap"
        if nx_pos < -0.28 and ny_pos < 0.48: return "arm_l"
        if nx_pos > 0.28 and ny_pos < 0.48: return "arm_r"
        if ny_pos < 0.15: return "leg_l" if nx_pos < 0.0 else "leg_r"
        return "body"
    elif cid == "crystal_crab":
        if nz_pos > 0.18 and ny_pos < 0.44: return "claw_l" if nx_pos < 0.0 else "claw_r"
        if ny_pos < 0.32 and abs(nx_pos) > 0.26: return "legs_l" if nx_pos < 0.0 else "legs_r"
        return "shell"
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
            "broom": (Wx * 0.32, H * 0.42, Wz * 0.12),
            "leg_l": (-Wx * 0.08, H * 0.20, 0.03),
            "leg_r": (Wx * 0.08, H * 0.20, 0.03),
        }
    elif cid == "zelda_slime":
        return {"body": (0.0, 0.0, 0.0), "core": (0.0, H * 0.29, 0.0), "tendril": (0.0, H * 0.77, 0.0)}
    elif cid == "floating_scarecrow":
        return {
            "cloak":   (0.0, H * 0.50, 0.0),
            "head":    (0.0, H * 0.66, 0.0),
            "arms":    (0.0, H * 0.58, 0.0),
            "lantern": (-Wx * 0.34, H * 0.52, Wz * 0.10),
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
    elif cid == "zelda_cow":
        return {
            "body":   (0.0, H * 0.42, 0.0),
            "head":   (0.0, H * 0.54, Wz * 0.16),
            "bell":   (0.0, H * 0.40, Wz * 0.30),
            "tail":   (0.0, H * 0.48, -Wz * 0.34),
            "leg_fl": (-Wx * 0.20, H * 0.24, Wz * 0.14),
            "leg_fr": (Wx * 0.20, H * 0.24, Wz * 0.14),
            "leg_bl": (-Wx * 0.20, H * 0.24, -Wz * 0.22),
            "leg_br": (Wx * 0.20, H * 0.24, -Wz * 0.22),
        }
    elif cid == "retro_zombie":
        return {
            "torso": (0.0, H * 0.48, 0.0),
            "head":  (0.0, H * 0.64, 0.0),
            "arm_l": (-Wx * 0.26, H * 0.56, 0.0),
            "arm_r": (Wx * 0.26, H * 0.56, 0.0),
            "leg_l": (-Wx * 0.14, H * 0.34, 0.0),
            "leg_r": (Wx * 0.14, H * 0.34, 0.0),
        }
    elif cid == "retro_fox":
        return {
            "body":   (0.0, H * 0.40, 0.0),
            "head":   (0.0, H * 0.52, Wz * 0.16),
            "tail":   (0.0, H * 0.36, -Wz * 0.20),
            "leg_fl": (-Wx * 0.14, H * 0.28, Wz * 0.12),
            "leg_fr": (Wx * 0.14, H * 0.28, Wz * 0.12),
            "leg_bl": (-Wx * 0.14, H * 0.28, -Wz * 0.14),
            "leg_br": (Wx * 0.14, H * 0.28, -Wz * 0.14),
        }
    elif cid == "skeleton_crossbow":
        return {
            "torso":    (0.0, H * 0.52, 0.0),
            "head":     (0.0, H * 0.72, 0.02),
            "crossbow": (0.0, H * 0.42, Wz * 0.14),
            "arm_l":    (-Wx * 0.26, H * 0.64, 0.0),
            "arm_r":    (Wx * 0.26, H * 0.64, 0.0),
            "leg_l":    (-Wx * 0.14, H * 0.30, 0.0),
            "leg_r":    (Wx * 0.14, H * 0.30, 0.0),
        }
    elif cid == "cute_bird":
        return {
            "body":   (0.0, H * 0.45, 0.0),
            "wing_l": (-Wx * 0.28, H * 0.44, 0.0),
            "wing_r": (Wx * 0.28, H * 0.44, 0.0),
            "tail":   (0.0, H * 0.34, -Wz * 0.28),
        }
    elif cid == "retro_owl":
        return {
            "body":   (0.0, H * 0.44, 0.0),
            "head":   (0.0, H * 0.62, 0.02),
            "wing_l": (-Wx * 0.26, H * 0.48, 0.0),
            "wing_r": (Wx * 0.26, H * 0.48, 0.0),
        }
    elif cid == "mushroom_sprite":
        return {
            "body":  (0.0, H * 0.30, 0.0),
            "cap":   (0.0, H * 0.48, 0.0),
            "arm_l": (-Wx * 0.26, H * 0.34, 0.02),
            "arm_r": (Wx * 0.26, H * 0.34, 0.02),
            "leg_l": (-Wx * 0.12, H * 0.14, 0.0),
            "leg_r": (Wx * 0.12, H * 0.14, 0.0),
        }
    elif cid == "crystal_crab":
        return {
            "shell":  (0.0, H * 0.42, 0.0),
            "claw_l": (-Wx * 0.22, H * 0.26, Wz * 0.18),
            "claw_r": (Wx * 0.22, H * 0.26, Wz * 0.18),
            "legs_l": (-Wx * 0.28, H * 0.26, 0.0),
            "legs_r": (Wx * 0.28, H * 0.26, 0.0),
        }
    return {"body": (0.0, 0.0, 0.0)}


def is_emissive_pixel(cid, r, g, b, nx_pos, ny_pos):
    if cid == "mech_golem":
        if g > 200 and b > 190 and r < 215: return True
        if nx_pos > 0.25 and ny_pos < 0.26 and g > 195 and r > 180: return True
    elif cid == "floating_scarecrow":
        if r > 220 and g > 155 and b < 115: return True
        if b > 215 and g > 185 and r < 170: return True
    elif cid == "seelie_spirit":
        if r > 210 and g > 238 and b > 240: return True
    elif cid == "fox_witch":
        if ny_pos < 0.42 and abs(nx_pos) < 0.24 and r > 220 and g > 190 and b < 130: return True
    elif cid == "retro_zombie":
        # Glowing pale-yellow zombie eyes!
        if ny_pos > 0.68 and abs(nx_pos) < 0.20 and r > 210 and g > 225 and b < 175: return True
    elif cid == "skeleton_crossbow":
        # Glowing fiery red-orange skull eyes!
        if ny_pos > 0.78 and abs(nx_pos) < 0.18 and r > 190 and g < 130 and b < 90: return True
    elif cid == "mushroom_sprite":
        # Tiny glowing golden spore lantern on belt!
        if ny_pos < 0.32 and r > 225 and g > 185 and b < 120: return True
    elif cid == "crystal_crab":
        # Glowing cyan eyes + radiant violet-magenta crystal highlights!
        if ny_pos < 0.56 and abs(nx_pos) < 0.20 and g > 200 and b > 220: return True
        if ny_pos > 0.68 and r > 200 and b > 220: return True
    return False


def add_line_splats(buf, pv, p0, p1, steps, rad, col, emissive=False):
    for i in range(steps + 1):
        t = i / float(max(1, steps))
        wx = p0[0] + (p1[0] - p0[0]) * t
        wy = p0[1] + (p1[1] - p0[1]) * t
        wz = p0[2] + (p1[2] - p0[2]) * t
        buf.append((wx - pv[0], wy - pv[1], wz - pv[2], rad, 0.0, 0.3, 0.95, col[0], col[1], col[2], 1 if emissive else 0))


def add_sphere_splats(buf, pv, center, radius, count, splat_rad, color_fn, flag=1):
    for i in range(count):
        tf = (i + 0.5) / float(count)
        yy = 1.0 - 2.0 * tf
        rr = math.sqrt(max(0.0, 1.0 - yy * yy))
        th = math.pi * (3.0 - math.sqrt(5.0)) * i
        ux, uy, uz = math.cos(th) * rr, yy, math.sin(th) * rr
        r, g, b = color_fn(ux, uy, uz)
        buf.append((
            center[0] + ux * radius - pv[0],
            center[1] + uy * radius - pv[1],
            center[2] + uz * radius - pv[2],
            splat_rad, ux, uy, uz, r, g, b, flag
        ))


def add_prop_reinforcements(cid, parts_splats, pivots, H, Wx, Wz, splat_rad):
    """
    HIGH-CLARITY 3D PROP REINFORCEMENT!
    Makes iconic held props (Golem lantern, Fox Witch broomstick, Scarecrow lantern,
    Skeleton crossbow, Owl golden key, Fox leaf pendant, Slime core & smile, Seelie core)
    100% RAZOR-SHARP AND UNMISTAKABLE from every distance and angle!
    """
    added = 0

    if cid == "mech_golem":
        # 1) CRYSTAL-CLEAR GLOWING GLASS LANTERN hanging from Golem's right hand (arm_lantern)!
        pv = pivots["arm_lantern"]
        buf = parts_splats["arm_lantern"]
        lx = Wx * 0.405
        lz = 0.06
        # Dark iron chain/handle ring connecting hand (H*0.26) down to lantern roof (H*0.21)
        add_line_splats(buf, pv, (lx, H * 0.255, lz), (lx, H * 0.210, lz), 4, splat_rad * 0.85, (52, 54, 48), False)
        # Wide verdigris/brass lantern roof cap (H*0.195..0.215)
        for ang_i in range(12):
            a = (ang_i / 12.0) * math.tau
            buf.append((lx + math.cos(a) * 0.16 - pv[0], H * 0.198 - pv[1], lz + math.sin(a) * 0.16 - pv[2], splat_rad * 1.15, math.cos(a), 0.5, math.sin(a), 94, 128, 92, 0))
        buf.append((lx - pv[0], H * 0.212 - pv[1], lz - pv[2], splat_rad * 1.25, 0.0, 1.0, 0.0, 148, 124, 68, 0))
        # BRIGHT RADIANT GLOWING LANTERN GLASS FLAME CORE (unmistakable glowing lantern!)
        add_sphere_splats(
            buf, pv, (lx, H * 0.140, lz), 0.135, 36, splat_rad * 1.35,
            lambda ux, uy, uz: (255, 254, 210) if (uy > -0.1 and abs(ux) < 0.7) else (220, 248, 140),
            flag=1
        )
        # 4 distinct dark iron vertical lantern cage bars around the glowing glass
        for cx_s, cz_s in ((-0.14, -0.14), (0.14, -0.14), (-0.14, 0.14), (0.14, 0.14)):
            add_line_splats(buf, pv, (lx + cx_s, H * 0.092, lz + cz_s), (lx + cx_s, H * 0.192, lz + cz_s), 4, splat_rad * 0.72, (48, 44, 38), False)
        # Brass bottom lantern base plate
        for ang_i in range(10):
            a = (ang_i / 10.0) * math.tau
            buf.append((lx + math.cos(a) * 0.15 - pv[0], H * 0.088 - pv[1], lz + math.sin(a) * 0.15 - pv[2], splat_rad * 1.05, math.cos(a), -0.5, math.sin(a), 146, 114, 58, 0))
        # 2) Reinforce glowing cyan eye lens on Golem's lantern head!
        pvh = pivots["head"]
        add_sphere_splats(
            parts_splats["head"], pvh, (-Wx * 0.12, H * 0.845, Wz * 0.34), 0.11, 20, splat_rad * 1.15,
            lambda ux, uy, uz: (210, 255, 248) if uz > 0.3 else (102, 236, 216),
            flag=1
        )
        # 3) Reinforce glowing 4-bar cyan chest vent grille on torso!
        pvt = pivots["torso"]
        for gx in (-0.13, -0.045, 0.045, 0.13):
            add_line_splats(parts_splats["torso"], pvt, (gx, H * 0.495, Wz * 0.28), (gx, H * 0.565, Wz * 0.28), 3, splat_rad * 0.85, (145, 252, 232), True)
        added += 110

    elif cid == "fox_witch":
        # RAZOR-SHARP CONTINUOUS WOODEN WITCH BROOMSTICK SHAFT + ROPE COLLAR + FLOWER HEAD!
        pv = pivots["broom"]
        buf = parts_splats["broom"]
        # Passes cleanly right through her hand & extends above shoulder so hair NEVER hides it!
        top_p = (Wx * 0.335, H * 0.76, Wz * 0.13)
        bot_p = (Wx * 0.285, H * 0.15, Wz * 0.14)
        add_line_splats(buf, pv, bot_p, top_p, 26, splat_rad * 0.98, (118, 66, 36), False)
        add_line_splats(buf, pv, (bot_p[0] - 0.015, bot_p[1], bot_p[2] + 0.025), (top_p[0] - 0.015, top_p[1], top_p[2] + 0.025), 22, splat_rad * 0.65, (166, 104, 58), False)
        for ang_i in range(10):
            a = (ang_i / 10.0) * math.tau
            buf.append((bot_p[0] + math.cos(a) * 0.075 - pv[0], H * 0.175 - pv[1], bot_p[2] + math.sin(a) * 0.075 - pv[2], splat_rad * 0.95, math.cos(a), 0.2, math.sin(a), 192, 138, 68, 0))
        add_sphere_splats(
            buf, pv, (Wx * 0.285, H * 0.088, Wz * 0.14), H * 0.085, 42, splat_rad * 1.25,
            lambda ux, uy, uz: (248, 166, 48) if (uy > 0.2 or ((int((ux + 2) * 7) + int((uy + 2) * 7)) % 3 == 0)) else (218, 102, 28),
            flag=0
        )
        added += 100

    elif cid == "floating_scarecrow":
        # RAZOR-SHARP GLOWING BRASS LANTERN hanging on Scarecrow's left sleeve!
        pv = pivots["lantern"]
        buf = parts_splats["lantern"]
        lx = -Wx * 0.365
        lz = Wz * 0.12
        add_line_splats(buf, pv, (lx, H * 0.51, lz), (lx, H * 0.445, lz), 4, splat_rad * 0.80, (56, 48, 42), False)
        for ang_i in range(10):
            a = (ang_i / 10.0) * math.tau
            buf.append((lx + math.cos(a) * 0.14 - pv[0], H * 0.435 - pv[1], lz + math.sin(a) * 0.14 - pv[2], splat_rad * 1.05, math.cos(a), 0.5, math.sin(a), 178, 132, 54, 0))
        add_sphere_splats(
            buf, pv, (lx, H * 0.375, lz), 0.12, 32, splat_rad * 1.30,
            lambda ux, uy, uz: (255, 250, 195) if (uy > -0.1 and abs(ux) < 0.65) else (255, 196, 62),
            flag=1
        )
        for cx_s, cz_s in ((-0.12, -0.12), (0.12, -0.12), (-0.12, 0.12), (0.12, 0.12)):
            add_line_splats(buf, pv, (lx + cx_s, H * 0.325, lz + cz_s), (lx + cx_s, H * 0.430, lz + cz_s), 4, splat_rad * 0.68, (54, 44, 36), False)
        for ang_i in range(8):
            a = (ang_i / 8.0) * math.tau
            buf.append((lx + math.cos(a) * 0.13 - pv[0], H * 0.322 - pv[1], lz + math.sin(a) * 0.13 - pv[2], splat_rad * 1.0, math.cos(a), -0.5, math.sin(a), 162, 118, 48, 0))
        added += 80

    elif cid == "zelda_slime":
        for si in range(11):
            u_s = (si / 10.0) * 2.0 - 1.0
            sx = u_s * (Wx * 0.135)
            sy = H * (0.488 + 0.032 * (u_s * u_s))
            sz = Wz * 0.372
            parts_splats["body"].append((sx, sy, sz, splat_rad * 0.62, 0.0, 0.1, 1.0, 20, 82, 116, 0))
        pivots["core"] = (0.0, H * 0.29, 0.0)
        core_r = H * 0.118
        add_sphere_splats(
            parts_splats["core"], pivots["core"], pivots["core"], core_r, 76, splat_rad * 1.60,
            lambda ux, uy, uz: (255, 252, 206) if (-ux * 0.45 + uy * 0.65 + uz * 0.60) > 0.70 else (
                (255, 212, 74) if (-ux * 0.45 + uy * 0.65 + uz * 0.60) > 0.34 else (
                    (244, 168, 42) if (-ux * 0.45 + uy * 0.65 + uz * 0.60) > -0.15 else (214, 118, 28)
                )
            ),
            flag=2
        )
        added += 87

    elif cid == "seelie_spirit":
        add_sphere_splats(
            parts_splats["core"], pivots["core"], pivots["core"], H * 0.082, 58, splat_rad * 1.55,
            lambda ux, uy, uz: (248, 255, 255) if (uy * 0.5 + uz * 0.7) > 0.32 else (196, 248, 255),
            flag=2
        )
        added += 58

    elif cid == "skeleton_crossbow":
        pv = pivots["crossbow"]
        buf = parts_splats["crossbow"]
        add_line_splats(buf, pv, (-Wx * 0.12, H * 0.42, Wz * 0.14), (Wx * 0.18, H * 0.37, Wz * 0.44), 12, splat_rad * 1.05, (148, 86, 42), False)
        for i in range(15):
            u = (i / 14.0) * 2.0 - 1.0
            bx = Wx * 0.12 + u * (Wx * 0.26)
            by = H * 0.38 - abs(u) * 0.05
            bz = Wz * 0.42 - (u * u) * (Wz * 0.16)
            buf.append((bx - pv[0], by - pv[1], bz - pv[2], splat_rad * 0.95, 0.0, 0.3, 0.95, 168, 178, 188, 0))
        add_line_splats(buf, pv, (Wx * 0.10, H * 0.40, Wz * 0.34), (Wx * 0.22, H * 0.36, Wz * 0.50), 6, splat_rad * 0.80, (218, 224, 232), False)
        # Glowing fiery red-orange skull eyes tucked cleanly inside the skull sockets!
        pvh = pivots["head"]
        for ex in (-Wx * 0.070, Wx * 0.070):
            parts_splats["head"].append((ex - pvh[0], H * 0.835 - pvh[1], Wz * 0.095 - pvh[2], splat_rad * 0.95, 0.0, 0.0, 1.0, 255, 110, 42, 1))
        added += 36

    elif cid == "retro_owl":
        # Crisp gleaming golden key pendant hanging on Owl's chest!
        pv = pivots["body"]
        buf = parts_splats["body"]
        kz = Wz * 0.36
        # Key ring bow
        for a_i in range(6):
            a = (a_i / 6.0) * math.tau
            buf.append((math.cos(a) * 0.045 - pv[0], H * 0.545 + math.sin(a) * 0.04 - pv[1], kz - pv[2], splat_rad * 0.72, 0.0, 0.0, 1.0, 244, 198, 66, 0))
        # Key stem & teeth
        add_line_splats(buf, pv, (0.0, H * 0.51, kz), (0.0, H * 0.42, kz), 5, splat_rad * 0.70, (242, 192, 58), False)
        buf.append((0.045 - pv[0], H * 0.44 - pv[1], kz - pv[2], splat_rad * 0.68, 0.0, 0.0, 1.0, 242, 192, 58, 0))
        buf.append((0.040 - pv[0], H * 0.465 - pv[1], kz - pv[2], splat_rad * 0.65, 0.0, 0.0, 1.0, 242, 192, 58, 0))
        added += 14

    elif cid == "retro_fox":
        # Crisp emerald-green leaf pendant on Fox's white chest collar!
        pv = pivots["body"]
        buf = parts_splats["body"]
        add_line_splats(buf, pv, (0.0, H * 0.47, Wz * 0.24), (0.0, H * 0.39, Wz * 0.25), 4, splat_rad * 0.90, (78, 198, 64), False)
        added += 5

    return added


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
    side_faces_left = spec["side_faces_left"]
    top_front_is_bottom = spec["top_front_is_bottom"]

    grid = bytearray(gw * gh * gd)
    def gidx(x, y, z): return (y * gd + z) * gw + x

    for iy in range(gh):
        for iz in range(gd):
            for ix in range(gw):
                if carve_voxel_clean(cid, ix, iy, iz, gw, gh, gd, vf, vs, vb, vt, aspect_x, aspect_z, side_faces_left, top_front_is_bottom):
                    grid[gidx(ix, iy, iz)] = 1

    pivots = get_part_pivots(cid, H, Wx, Wz)
    parts_splats = {k: [] for k in pivots.keys()}
    splat_rad = voxel_sz * 0.5 * spec["splat_scale"]
    total_splats = 0

    slender_parts = (
        "arm_heavy", "arm_lantern", "leg_l", "leg_r", "bell", "broom",
        "ear_l", "ear_r", "arms", "lantern", "horn_l", "horn_r", "fin_l", "fin_r", "tendril",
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
                    not grid[gidx(ix - 1, iy, iz)] or
                    not grid[gidx(ix + 1, iy, iz)] or
                    not grid[gidx(ix, iy - 1, iz)] or
                    not grid[gidx(ix, iy + 1, iz)] or
                    not grid[gidx(ix, iy, iz - 1)] or
                    not grid[gidx(ix, iy, iz + 1)]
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
                part_name = assign_part(cid, nx_pos, ny_pos, nz_pos)
                if part_name not in parts_splats:
                    part_name = list(parts_splats.keys())[0]

                v_top = nz_01 if top_front_is_bottom else (1.0 - nz_01)

                # --- ARTIFACT-FREE DIRECTIONAL COLOR PROJECTION ---
                # Keep sharp facial details (eyes, mouths, lashes) crisp without dark-edge avoidance!
                is_face_front = (nz > 0.25 and abs(nx_pos) < 0.24 and ny_pos > 0.45)

                if cid == "zelda_slime":
                    in_smile_box = (nz > 0.32 and abs(nx_pos) < 0.16 and 0.42 < ny_pos < 0.62)
                    col = sample_rgb(vf, u_front, v_img, avoid_dark_edge=(not in_smile_box)) if nz >= 0.0 else sample_rgb(vb, u_back, v_img, avoid_dark_edge=True)
                    if col[0] > 140 and (col[0] - col[2]) > 25:
                        col = (98, 214, 238, 255)
                    if abs(nz) < 0.38 and (col[0] + col[1] + col[2]) < 290:
                        col = (84, 198, 228, 255)
                elif cid == "seelie_spirit":
                    if nz >= 0.0 and sample_mask(vf, u_front, v_img, 1): col = sample_rgb(vf, u_front, v_img)
                    elif sample_mask(vb, u_back, v_img, 1): col = sample_rgb(vb, u_back, v_img)
                    else: col = sample_rgb(vf, u_front, v_img)
                elif cid in ("zelda_cow", "retro_fox"):
                    # Quadrupeds: SIDE view has rich cow spots, woven saddle blanket & fox flanks!
                    if ny > 0.72 and sample_mask(vt, u_front, v_top, 0):
                        col = sample_rgb(vt, u_front, v_top)
                    elif abs(nx) > abs(nz) * 0.85 and sample_mask(vs, u_side, v_img, 0):
                        col = sample_rgb(vs, u_side, v_img)
                    elif nz >= 0.0 and sample_mask(vf, u_front, v_img, 1):
                        col = sample_rgb(vf, u_front, v_img, avoid_dark_edge=(not is_face_front))
                    elif sample_mask(vb, u_back, v_img, 1):
                        col = sample_rgb(vb, u_back, v_img)
                    else:
                        col = sample_rgb(vs, u_side, v_img)
                elif cid == "fox_witch" and part_name == "tail":
                    if abs(nx) > abs(nz) and sample_mask(vs, u_side, v_img, 1): col = sample_rgb(vs, u_side, v_img)
                    elif sample_mask(vb, u_back, v_img, 1): col = sample_rgb(vb, u_back, v_img)
                    else: col = sample_rgb(vs, u_side, v_img)
                elif part_name in slender_parts and cid not in ("retro_zombie", "skeleton_crossbow"):
                    if nz >= -0.05 and sample_mask(vf, u_front, v_img, 1): col = sample_rgb(vf, u_front, v_img)
                    elif sample_mask(vb, u_back, v_img, 1): col = sample_rgb(vb, u_back, v_img)
                    else: col = sample_rgb(vf, u_front, v_img)
                else:
                    if nz >= 0.16 and sample_mask(vf, u_front, v_img, 1):
                        col = sample_rgb(vf, u_front, v_img, avoid_dark_edge=(not is_face_front))
                    elif nz <= -0.16 and sample_mask(vb, u_back, v_img, 1):
                        col = sample_rgb(vb, u_back, v_img)
                    elif ny > 0.78 and ny_pos > 0.62 and sample_mask(vt, u_front, v_top, 0):
                        col = sample_rgb(vt, u_front, v_top)
                    elif sample_mask(vs, u_side, v_img, 0):
                        col = sample_rgb(vs, u_side, v_img)
                    else:
                        col = sample_rgb(vf if nz >= 0.0 else vb, u_front if nz >= 0.0 else u_back, v_img)

                if cid == "crystal_crab" and abs(nx_pos) > 0.22 and col[1] > 185 and col[2] > 205 and col[0] < 185:
                    col = (94, 106, 92, 255)

                emissive = is_emissive_pixel(cid, col[0], col[1], col[2], nx_pos, ny_pos)
                pv = pivots[part_name]
                lx, ly, lz = wx - pv[0], wy - pv[1], wz - pv[2]
                parts_splats[part_name].append((lx, ly, lz, splat_rad, nx, ny, nz, col[0], col[1], col[2], 1 if emissive else 0))
                total_splats += 1

    # Add dedicated high-clarity 3D props & internal cores!
    total_splats += add_prop_reinforcements(cid, parts_splats, pivots, H, Wx, Wz, splat_rad)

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


def render_preview_batches(all_results):
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    W_cell, H_cell = 190, 190
    # Split into 2 clean sheets: Sheet A (first 7 creatures), Sheet B (last 6 creatures)
    batches = [("recon_batch_a.png", all_results[:7]), ("recon_batch_b.png", all_results[7:])]
    for fname, batch in batches:
        sheet = Image.new("RGB", (W_cell * 5, H_cell * len(batch)), (236, 245, 250))
        for row_i, (cid, vf, vs, vb, parts_splats, pivots, H, Wx, Wz) in enumerate(batch):
            orig = vf.copy()
            orig.thumbnail((W_cell - 16, H_cell - 16), Image.Resampling.NEAREST)
            sheet.paste(orig, ((W_cell - orig.size[0]) // 2, row_i * H_cell + (H_cell - orig.size[1]) // 2), orig)

            world_pts = []
            for pname, splats in parts_splats.items():
                pv = pivots[pname]
                for s in splats:
                    world_pts.append((s[0] + pv[0], s[1] + pv[1], s[2] + pv[2], s[3], s[7], s[8], s[9], s[10]))

            for col_i, yaw_deg in [(1, 0.0), (2, 36.0), (3, 90.0), (4, 180.0)]:
                cy = math.cos(math.radians(yaw_deg)); sy = math.sin(math.radians(yaw_deg))
                scale_px = (H_cell - 20) / max(H, Wx * 1.05, Wz * 1.05)
                cx0 = col_i * W_cell + W_cell // 2; cy0 = row_i * H_cell + H_cell - 10
                proj = []
                for x, y, z, rad, r, g, b, fl in world_pts:
                    rx = x * cy + z * sy; rz = -x * sy + z * cy
                    if fl == 2: rz += H * 0.42
                    proj.append((rz, rx, y, rad, r, g, b))
                proj.sort(key=lambda t: t[0])
                draw = ImageDraw.Draw(sheet)
                for rz, rx, y, rad, r, g, b in proj:
                    px_x = cx0 + rx * scale_px; px_y = cy0 - y * scale_px; pr = max(1.4, rad * scale_px)
                    draw.ellipse((px_x - pr, px_y - pr, px_x + pr, px_y + pr), fill=(r, g, b))
        out_img = os.path.join(PREVIEW_DIR, fname)
        sheet.save(out_img)
        print("PREVIEW_SAVED:", out_img)


if __name__ == "__main__":
    results = []
    for sp in SPECS:
        vf, vs, vb, parts_splats, pivots, H, Wx, Wz = reconstruct_creature(sp)
        results.append((sp["id"], vf, vs, vb, parts_splats, pivots, H, Wx, Wz))
    render_preview_batches(results)
