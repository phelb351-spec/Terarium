#!/usr/bin/env python3
"""
TERARIUM v0.16 — PRO ARTICULATED 3D PIXEL-ART MESH & UV ATLAS LIBRARY (.tmesh)

Builds clean, articulated 3D character meshes with crisp nearest-neighbor
pixel-art UV atlases extracted directly from 4-view turnaround artwork:
  - ZERO Gaussian splat Z-fighting / salt-and-pepper chuvisco
  - ZERO background white-halo bleed (morphological RGB dilation padding!)
  - 100% separated anatomical bones & smooth full-body animation
  - Embedded lossless PNG atlas inside a single compact .tmesh binary!
"""

import io
import os
import math
import struct
from PIL import Image, ImageDraw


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


def dilate_rgba_colors(img, iterations=6, preserve_alpha=True):
    """
    Morphologically dilates opaque RGB colors into adjacent transparent pixels.
    Eliminates white/black halo bleeding across UV borders while optionally
    keeping the crisp original alpha mask for alpha-cutout shapes!
    """
    w, h = img.size
    orig = img.convert("RGBA")
    work = orig.copy()
    for _ in range(iterations):
        src = work.load()
        nxt = work.copy()
        dst = nxt.load()
        changed = False
        for y in range(h):
            for x in range(w):
                r, g, b, a = src[x, y]
                if a >= 128:
                    continue
                sr = sg = sb = cnt = 0
                for dy in (-1, 0, 1):
                    ny = y + dy
                    if 0 <= ny < h:
                        for dx in (-1, 0, 1):
                            nx = x + dx
                            if 0 <= nx < w and (dx != 0 or dy != 0):
                                nr, ng, nb, na = src[nx, ny]
                                if na >= 128:
                                    sr += nr; sg += ng; sb += nb; cnt += 1
                if cnt > 0:
                    dst[x, y] = (sr // cnt, sg // cnt, sb // cnt, 255)
                    changed = True
        work = nxt
        if not changed:
            break
    if preserve_alpha:
        wpx = work.load()
        opx = orig.load()
        for y in range(h):
            for x in range(w):
                r, g, b, _ = wpx[x, y]
                wpx[x, y] = (r, g, b, opx[x, y][3])
    return work


def strip_dark_exterior_outline(rgba_img, lum_thresh=140):
    """
    Replaces 1px very-dark exterior silhouette outline pixels with their
    brightest opaque interior neighbor, because EnemyPixelViewport already
    draws a crisp 1px screen-space pixel-art ink outline around every creature.
    """
    w, h = rgba_img.size
    out = rgba_img.copy()
    src = rgba_img.load()
    dst = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = src[x, y]
            if a < 128 or (r + g + b) >= lum_thresh:
                continue
            on_edge = False
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if nx < 0 or nx >= w or ny < 0 or ny >= h or src[nx, ny][3] < 128:
                    on_edge = True
                    break
            if on_edge:
                best = (r, g, b)
                best_l = r + g + b
                for dy in (-2, -1, 0, 1, 2):
                    ny = clamp(y + dy, 0, h - 1)
                    for dx in (-2, -1, 0, 1, 2):
                        nx = clamp(x + dx, 0, w - 1)
                        nr, ng, nb, na = src[nx, ny]
                        if na >= 128 and (nr + ng + nb) > best_l:
                            best = (nr, ng, nb)
                            best_l = nr + ng + nb
                dst[x, y] = (best[0], best[1], best[2], a)
    return out


class AtlasBuilder:
    """Packs named crisp pixel-art RGBA patches into a single power-of-two PNG atlas."""

    def __init__(self, width=512, height=512):
        self.w = width
        self.h = height
        self.img = Image.new("RGBA", (width, height), (0, 0, 0, 0))
        self.rects = {}

    def put_patch(self, name, patch_img, x, y, w, h, bleed_pad=2, keep_alpha=False):
        """
        Resizes `patch_img` with NEAREST/LANCZOS cleanly into (x, y, w, h)
        and fills a `bleed_pad` border around it to prevent UV edge seam bleeding.
        Returns normalized UV rect (u0, v0, u1, v1).
        """
        p = patch_img.convert("RGBA")
        if p.size != (w, h):
            # Nearest-neighbor when upscaling, LANCZOS when downscaling moderately
            resample = Image.Resampling.NEAREST if (w >= p.size[0] and h >= p.size[1]) else Image.Resampling.BILINEAR
            p = p.resize((w, h), resample)
            # Re-crisp alpha to hard 0 / 255
            px = p.load()
            for py in range(h):
                for pxx in range(w):
                    r, g, b, a = px[pxx, py]
                    px[pxx, py] = (r, g, b, 255 if a >= 110 else 0)
        if keep_alpha:
            p = dilate_rgba_colors(p, iterations=4, preserve_alpha=True)
        else:
            p = dilate_rgba_colors(p, iterations=12, preserve_alpha=False)

        # Paste main patch
        self.img.paste(p, (x, y))

        # Copy edge pixels into bleed_pad border (safe UV clamp)
        dst = self.img.load()
        src = p.load()
        for pad in range(1, bleed_pad + 1):
            for px_i in range(w):
                if y - pad >= 0:
                    dst[x + px_i, y - pad] = src[px_i, 0]
                if y + h - 1 + pad < self.h:
                    dst[x + px_i, y + h - 1 + pad] = src[px_i, h - 1]
            for py_i in range(h):
                if x - pad >= 0:
                    dst[x - pad, y + py_i] = src[0, py_i]
                if x + w - 1 + pad < self.w:
                    dst[x + w - 1 + pad, y + py_i] = src[w - 1, py_i]

        # Inset UVs by half a texel so filter_nearest never samples outside the patch
        u0 = (x + 0.5) / float(self.w)
        v0 = (y + 0.5) / float(self.h)
        u1 = (x + w - 0.5) / float(self.w)
        v1 = (y + h - 0.5) / float(self.h)
        self.rects[name] = (u0, v0, u1, v1)
        return self.rects[name]

    def uv_of(self, rect, lu, lv):
        u0, v0, u1, v1 = rect
        return (u0 + clamp(lu, 0.0, 1.0) * (u1 - u0), v0 + clamp(lv, 0.0, 1.0) * (v1 - v0))


class MeshRig:
    """Articulated 3D pixel-art character mesh builder & .tmesh binary exporter."""

    def __init__(self, cid):
        self.cid = cid
        self.pivots = {}
        self.parts = {}  # bone -> {"verts": [...], "tris": [...]}

    def add_bone(self, name, pivot):
        self.pivots[name] = (float(pivot[0]), float(pivot[1]), float(pivot[2]))
        if name not in self.parts:
            self.parts[name] = {"verts": [], "tris": []}

    def _add_vert(self, bone, wp, n, uv, emissive=0):
        pv = self.pivots[bone]
        lx = wp[0] - pv[0]
        ly = wp[1] - pv[1]
        lz = wp[2] - pv[2]
        nn = v_norm(n)
        verts = self.parts[bone]["verts"]
        idx = len(verts)
        verts.append((lx, ly, lz, nn[0], nn[1], nn[2], float(uv[0]), float(uv[1]), 1 if emissive else 0))
        return idx

    def _add_tri(self, bone, a, b, c):
        self.parts[bone]["tris"].append((a, b, c))

    def _add_quad(self, bone, a, b, c, d):
        self._add_tri(bone, a, b, c)
        self._add_tri(bone, a, c, d)

    def add_grid(self, bone, pts_grid, uv_grid, norms_grid=None, wrap_u=False, emissive=0, flip_winding=False):
        """
        Adds a structured (rows x cols) quad-mesh grid with smooth computed normals.
        `pts_grid[r][c] = (x, y, z)`, `uv_grid[r][c] = (u, v)`.
        """
        rows = len(pts_grid)
        cols = len(pts_grid[0])
        if norms_grid is None:
            norms_grid = []
            for r in range(rows):
                nrow = []
                for c in range(cols):
                    r0 = max(0, r - 1); r1 = min(rows - 1, r + 1)
                    if wrap_u:
                        c0 = (c - 1) % (cols - 1) if cols > 1 else 0
                        c1 = (c + 1) % (cols - 1) if cols > 1 else 0
                    else:
                        c0 = max(0, c - 1); c1 = min(cols - 1, c + 1)
                    du = v_sub(pts_grid[r][c1], pts_grid[r][c0])
                    dv = v_sub(pts_grid[r1][c], pts_grid[r0][c])
                    n = v_cross(du, dv)
                    if flip_winding:
                        n = v_mul(n, -1.0)
                    nrow.append(v_norm(n))
                norms_grid.append(nrow)

        v_idx = []
        for r in range(rows):
            irow = []
            for c in range(cols):
                irow.append(self._add_vert(bone, pts_grid[r][c], norms_grid[r][c], uv_grid[r][c], emissive))
            v_idx.append(irow)

        for r in range(rows - 1):
            for c in range(cols - 1):
                a = v_idx[r][c]
                b = v_idx[r][c + 1]
                cc = v_idx[r + 1][c + 1]
                d = v_idx[r + 1][c]
                if flip_winding:
                    self._add_quad(bone, a, d, cc, b)
                else:
                    self._add_quad(bone, a, b, cc, d)

    def ellipsoid(self, bone, center, radii, uv_fn, segs_u=28, segs_v=18, deform_fn=None, emissive=0):
        """
        Smooth 3D ellipsoid parameterized by:
          - theta in [-pi, +pi] (theta=0 is FRONT +Z, +pi/2 is RIGHT +X, -pi/2 is LEFT -X, +-pi is BACK -Z!)
          - phi in [0, pi] (phi=0 is TOP +Y, phi=pi is BOTTOM -Y!)
        `uv_fn(theta, phi, wp, normal)` -> `(u, v)`.
        """
        cx, cy, cz = center
        rx, ry, rz = radii
        pts_grid = []
        uv_grid = []
        norms_grid = []
        for iv in range(segs_v + 1):
            phi = (iv / float(segs_v)) * math.pi
            sp = math.sin(phi)
            cp = math.cos(phi)
            prow, urow, nrow = [], [], []
            for iu in range(segs_u + 1):
                theta = -math.pi + (iu / float(segs_u)) * (2.0 * math.pi)
                st = math.sin(theta)
                ct = math.cos(theta)
                ux = sp * st
                uy = cp
                uz = sp * ct
                wx = cx + ux * rx
                wy = cy + uy * ry
                wz = cz + uz * rz
                if deform_fn is not None:
                    wx, wy, wz = deform_fn(theta, phi, (wx, wy, wz))
                n = v_norm((ux / max(rx, 1e-4), uy / max(ry, 1e-4), uz / max(rz, 1e-4)))
                prow.append((wx, wy, wz))
                nrow.append(n)
                urow.append(uv_fn(theta, phi, (wx, wy, wz), n))
            pts_grid.append(prow)
            norms_grid.append(nrow)
            uv_grid.append(urow)
        self.add_grid(bone, pts_grid, uv_grid, norms_grid=norms_grid, wrap_u=True, emissive=emissive)

    def lathe(self, bone, profile, uv_fn, center_xz=(0.0, 0.0), segs=24, pleat_amp=0.0, pleat_freq=10, cap_top=False, cap_bot=False, emissive=0):
        """
        Revolved 3D body around Y axis (great for flared skirts, torsos, boots, collars!).
        `profile`: list of `(y, rad_x, rad_z, z_shift)` ordered TOP-to-BOTTOM.
        `uv_fn(theta, t_y, wp, normal)` -> `(u, v)`.
        """
        cx, cz = center_xz
        pts_grid, uv_grid, norms_grid = [], [], []
        n_rings = len(profile)
        for ri, row_p in enumerate(profile):
            y = row_p[0]
            rx = row_p[1]
            rz = row_p[2]
            zsh = row_p[3] if len(row_p) > 3 else 0.0
            ty = ri / float(max(n_rings - 1, 1))
            prow, urow, nrow = [], [], []
            for iu in range(segs + 1):
                theta = -math.pi + (iu / float(segs)) * (2.0 * math.pi)
                st = math.sin(theta)
                ct = math.cos(theta)
                pleat = 1.0 + pleat_amp * ty * math.cos(theta * pleat_freq)
                wx = cx + st * rx * pleat
                wz = cz + zsh + ct * rz * pleat
                # Approximate smooth outward normal
                wy_n = 0.0
                if ri > 0 and ri < n_rings - 1:
                    dy = profile[ri - 1][0] - profile[ri + 1][0]
                    dr = profile[ri + 1][1] - profile[ri - 1][1]
                    wy_n = dr / max(abs(dy), 1e-4)
                n = v_norm((st / max(rx, 1e-4), wy_n * 0.5, ct / max(rz, 1e-4)))
                prow.append((wx, y, wz))
                nrow.append(n)
                urow.append(uv_fn(theta, ty, (wx, y, wz), n))
            pts_grid.append(prow)
            norms_grid.append(nrow)
            uv_grid.append(urow)
        self.add_grid(bone, pts_grid, uv_grid, norms_grid=norms_grid, wrap_u=True, emissive=emissive)

        if cap_top and n_rings >= 1:
            y0, _, _, zsh0 = (profile[0] + (0.0,))[:4] if len(profile[0]) == 3 else profile[0]
            c_wp = (cx, y0, cz + zsh0)
            c_idx = self._add_vert(bone, c_wp, (0.0, 1.0, 0.0), uv_fn(0.0, 0.0, c_wp, (0.0, 1.0, 0.0)), emissive)
            ring_ids = [self._add_vert(bone, pts_grid[0][iu], (0.0, 1.0, 0.0), uv_grid[0][iu], emissive) for iu in range(segs + 1)]
            for iu in range(segs):
                self._add_tri(bone, c_idx, ring_ids[iu + 1], ring_ids[iu])

        if cap_bot and n_rings >= 1:
            y1, _, _, zsh1 = (profile[-1] + (0.0,))[:4] if len(profile[-1]) == 3 else profile[-1]
            c_wp = (cx, y1, cz + zsh1)
            c_idx = self._add_vert(bone, c_wp, (0.0, -1.0, 0.0), uv_fn(0.0, 1.0, c_wp, (0.0, -1.0, 0.0)), emissive)
            ring_ids = [self._add_vert(bone, pts_grid[-1][iu], (0.0, -1.0, 0.0), uv_grid[-1][iu], emissive) for iu in range(segs + 1)]
            for iu in range(segs):
                self._add_tri(bone, c_idx, ring_ids[iu], ring_ids[iu + 1])

    def loft_tube(self, bone, path_pts, radii, uv_fn, segs=14, cap0=True, cap1=True, emissive=0):
        """
        Smoothly sweeps an elliptical cross-section along a 3D spine path!
        `radii`: list of `r` or `(rx, rz)` per path point.
        `uv_fn(theta, t_along, wp, normal)` -> `(u, v)`.
        """
        n_pts = len(path_pts)
        if n_pts < 2:
            return
        # Build stable parallel-transport frames along curve
        tangents = []
        for i in range(n_pts):
            if i == 0:
                t = v_sub(path_pts[1], path_pts[0])
            elif i == n_pts - 1:
                t = v_sub(path_pts[-1], path_pts[-2])
            else:
                t = v_sub(path_pts[i + 1], path_pts[i - 1])
            tangents.append(v_norm(t))

        ref = (0.0, 0.0, 1.0) if abs(v_dot(tangents[0], (0.0, 0.0, 1.0))) < 0.85 else (1.0, 0.0, 0.0)
        ax = v_norm(v_cross(tangents[0], ref))
        az = v_norm(v_cross(tangents[0], ax))

        pts_grid, uv_grid, norms_grid = [], [], []
        for i in range(n_pts):
            ti = tangents[i]
            # Parallel transport ax
            ax = v_sub(ax, v_mul(ti, v_dot(ax, ti)))
            ax = v_norm(ax)
            az = v_norm(v_cross(ti, ax))

            r_entry = radii[i]
            rx, rz = (r_entry[0], r_entry[1]) if isinstance(r_entry, (tuple, list)) else (r_entry, r_entry)
            t_along = i / float(n_pts - 1)
            cp = path_pts[i]
            prow, urow, nrow = [], [], []
            for iu in range(segs + 1):
                theta = (iu / float(segs)) * (2.0 * math.pi)
                ct, st = math.cos(theta), math.sin(theta)
                offset = v_add(v_mul(ax, ct * rx), v_mul(az, st * rz))
                wp = v_add(cp, offset)
                n = v_norm(v_add(v_mul(ax, ct / max(rx, 1e-4)), v_mul(az, st / max(rz, 1e-4))))
                prow.append(wp)
                nrow.append(n)
                urow.append(uv_fn(theta, t_along, wp, n))
            pts_grid.append(prow)
            norms_grid.append(nrow)
            uv_grid.append(urow)

        self.add_grid(bone, pts_grid, uv_grid, norms_grid=norms_grid, wrap_u=True, emissive=emissive)

        if cap0:
            n0 = v_mul(tangents[0], -1.0)
            c0 = self._add_vert(bone, path_pts[0], n0, uv_fn(0.0, 0.0, path_pts[0], n0), emissive)
            r0 = [self._add_vert(bone, pts_grid[0][iu], n0, uv_grid[0][iu], emissive) for iu in range(segs + 1)]
            for iu in range(segs):
                self._add_tri(bone, c0, r0[iu + 1], r0[iu])

        if cap1:
            n1 = tangents[-1]
            c1 = self._add_vert(bone, path_pts[-1], n1, uv_fn(0.0, 1.0, path_pts[-1], n1), emissive)
            r1 = [self._add_vert(bone, pts_grid[-1][iu], n1, uv_grid[-1][iu], emissive) for iu in range(segs + 1)]
            for iu in range(segs):
                self._add_tri(bone, c1, r1[iu], r1[iu + 1])

    def export(self, out_dir, atlas_img):
        os.makedirs(out_dir, exist_ok=True)
        out_path = os.path.join(out_dir, f"{self.cid}.tmesh")

        buf = io.BytesIO()
        atlas_img.save(buf, format="PNG", optimize=True)
        png_bytes = buf.getvalue()

        active_parts = [(name, data) for name, data in self.parts.items() if len(data["verts"]) > 0 and len(data["tris"]) > 0]
        total_v = sum(len(d["verts"]) for _, d in active_parts)
        total_t = sum(len(d["tris"]) for _, d in active_parts)

        with open(out_path, "wb") as f:
            f.write(b"TMSH")
            f.write(struct.pack("<I", len(png_bytes)))
            f.write(png_bytes)
            f.write(struct.pack("<H", len(active_parts)))
            for name, data in active_parts:
                nb = name.encode("utf-8")
                px, py, pz = self.pivots[name]
                verts = data["verts"]
                tris = data["tris"]
                f.write(struct.pack("<B", len(nb)))
                f.write(nb)
                f.write(struct.pack("<fffII", px, py, pz, len(verts), len(tris) * 3))
                for vx, vy, vz, nx, ny, nz, u, v, em in verts:
                    f.write(struct.pack("<ffffffffB", vx, vy, vz, nx, ny, nz, u, v, em))
                for a, b, c in tris:
                    f.write(struct.pack("<HHH", a, b, c))

        kb = os.path.getsize(out_path) / 1024.0
        print(f"Exported {out_path}: {len(active_parts)} bones, {total_v} verts, {total_t} tris, atlas={len(png_bytes)/1024:.1f}KB, total={kb:.1f}KB")
        return out_path
