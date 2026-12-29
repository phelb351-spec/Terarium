#!/usr/bin/env python3
"""
TERARIUM v0.14 — BUILD ALL 13 ARTICULATED 3D GAUSSIAN SPLAT CREATURES
Exports all 13 compact rigged .tsplat files to assets/splats/ AND renders
4-angle (ORIG FRONT | SCULPT FRONT | SCULPT 3/4 | SCULPT SIDE | SCULPT BACK)
verification sheets so we inspect every single creature from all 360° angles!
"""

import os
import sys
import math
from PIL import Image, ImageDraw

sys.path.insert(0, "/home/antigravity/phelb351-spec/Terarium/tools")
sys.path.insert(0, "/home/antigravity/phelb351-spec/Terarium/tools/sculpt")

import reconstruct_splats as ref_tool
from creatures_a import (
    sculpt_fox_witch,
    sculpt_mech_golem,
    sculpt_zelda_slime,
    sculpt_floating_scarecrow,
    sculpt_seelie_spirit,
    sculpt_zelda_cow,
    sculpt_retro_zombie,
)
from creatures_b import (
    sculpt_retro_fox,
    sculpt_skeleton_crossbow,
    sculpt_cute_bird,
    sculpt_retro_owl,
    sculpt_mushroom_sprite,
    sculpt_crystal_crab,
)

PREVIEW_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/48b3afba-128c-4716-9309-7a24e6de8826/scratch/v14_sculpt"

BUILDERS = [
    sculpt_mech_golem,
    sculpt_fox_witch,
    sculpt_zelda_slime,
    sculpt_floating_scarecrow,
    sculpt_seelie_spirit,
    sculpt_zelda_cow,
    sculpt_retro_zombie,
    sculpt_retro_fox,
    sculpt_skeleton_crossbow,
    sculpt_cute_bird,
    sculpt_retro_owl,
    sculpt_mushroom_sprite,
    sculpt_crystal_crab,
]


def render_4angle_sheets(sculptors):
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    spec_by_id = {sp["id"]: sp for sp in ref_tool.SPECS}
    W_cell, H_cell = 190, 190

    batches = [("sculpt_4angle_a.png", sculptors[:7]), ("sculpt_4angle_b.png", sculptors[7:])]
    for fname, batch in batches:
        sheet = Image.new("RGB", (W_cell * 5, H_cell * len(batch)), (236, 245, 250))
        draw = ImageDraw.Draw(sheet)

        for row_i, sc in enumerate(batch):
            sp = spec_by_id[sc.cid]
            orig_img = Image.open(sp["path"]).convert("RGB")
            vf = ref_tool.extract_clean_view(orig_img, sp["boxes"][0], strip_guide_lines=False)
            vf.thumbnail((W_cell - 16, H_cell - 16), Image.Resampling.LANCZOS)
            sheet.paste(vf, ((W_cell - vf.size[0]) // 2, row_i * H_cell + (H_cell - vf.size[1]) // 2), vf)

            # Collect all world-space splats
            pts = []
            max_y = 0.1
            max_xz = 0.1
            for bname, slist in sc.parts.items():
                pv = sc.pivots[bname]
                for s in slist:
                    wx, wy, wz = s[0] + pv[0], s[1] + pv[1], s[2] + pv[2]
                    if wy > max_y: max_y = wy
                    if abs(wx) > max_xz: max_xz = abs(wx)
                    if abs(wz) > max_xz: max_xz = abs(wz)
                    pts.append((wx, wy, wz, s[3], s[7], s[8], s[9], s[10]))

            scale_px = (H_cell - 22) / max(max_y * 1.05, max_xz * 2.15)
            for col_i, yaw_deg in [(1, 0.0), (2, 36.0), (3, 90.0), (4, 180.0)]:
                cy = math.cos(math.radians(yaw_deg))
                sy = math.sin(math.radians(yaw_deg))
                cx0 = col_i * W_cell + W_cell // 2
                cy0 = row_i * H_cell + H_cell - 11
                proj = []
                for x, y, z, rad, r, g, b, fl in pts:
                    rx = x * cy + z * sy
                    rz = -x * sy + z * cy
                    if fl == 2:
                        rz += max_y * 0.45
                    proj.append((rz, rx, y, rad, r, g, b))
                proj.sort(key=lambda t: t[0])
                for rz, rx, y, rad, r, g, b in proj:
                    px = cx0 + rx * scale_px
                    py = cy0 - y * scale_px
                    pr = max(1.5, rad * scale_px)
                    draw.ellipse((px - pr, py - pr, px + pr, py + pr), fill=(r, g, b))

        out_path = os.path.join(PREVIEW_DIR, fname)
        sheet.save(out_path)
        print("PREVIEW_SAVED:", out_path)


if __name__ == "__main__":
    all_sc = []
    total_kb = 0.0
    for fn in BUILDERS:
        sc = fn()
        p = sc.export()
        total_kb += os.path.getsize(p) / 1024.0
        all_sc.append(sc)
    print(f"ALL 13 ARTICULATED 3D RIGS EXPORTED! Total size = {total_kb:.1f} KB")
    render_4angle_sheets(all_sc)
