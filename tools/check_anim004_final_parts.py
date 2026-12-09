"""PB-ANIM-004-R1: check the processed common pitcher parts (prototypes/anim_004/skins/final_*).

Checks, per part of the shared atlas:
  alpha     no faint haze or glow left (alpha 1..15) and no half-opaque pixels inside the drawing
  outline   the drawing's edge ring is the unified dark ink (no light glow rim)
  colour    navy / gold areas of the team mask sit on the unified targets (median within tolerance)
  mask      mask pixels only where the drawing is (R main, G accent never outside the alpha)
  near arm  the near (foreshortened) throwing arm matches the normal forearm in navy colour and in width
            (about 1.1x: the near arm is a little nearer the camera)
  loadouts  final_a / final_b include every part set, share the one atlas, every region lies inside it
Usage: python3 tools/check_anim004_final_parts.py [--json OUT]
Exit 1 on any failure.
"""
import argparse
import colorsys
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
SKINS = ROOT / "prototypes/anim_004/skins"
NAVY = (0x22, 0x2E, 0x4A)
GOLD = (0xFA, 0xC6, 0x42)
SETS = ["final_body", "final_face_a", "final_face_b", "final_cap_a", "final_glove_a", "final_glove_b"]
LOADOUT_SETS = {"final_a": ["final_body", "final_face_a", "final_cap_a", "final_glove_a"],
                "final_b": ["final_body", "final_face_b", "final_cap_a", "final_glove_b"]}


def hsv(rgb):
    return colorsys.rgb_to_hsv(*(np.asarray(rgb, float) / 255.0))


def hue_gap(a, b):
    d = abs(a - b) % 1.0
    return min(d, 1.0 - d) * 360.0


def hair_over(parts, atlas, key, info):
    """Alpha (0..255) of the hair drawn over a skin layer, in the skin part's pixels (same set, same view)."""
    set_name, name = key.split("/")
    hair_key = f"{set_name}/hair_{name[len('skin_'):]}"
    x, y, w, h = info["region"]
    out = np.zeros((h, w))
    if hair_key not in parts:
        return out
    hinfo = parts[hair_key]
    hx, hy, hw, hh = hinfo["region"]
    ppu = float(info["px_per_unit"])
    dx = int(round((hinfo["anchor_unit"][0] - info["anchor_unit"][0]) * ppu))
    dy = int(round((hinfo["anchor_unit"][1] - info["anchor_unit"][1]) * ppu))
    ha = atlas[hy:hy + hh, hx:hx + hw, 3]
    x0, y0 = max(dx, 0), max(dy, 0)
    x1, y1 = min(dx + hw, w), min(dy + hh, h)
    if x1 > x0 and y1 > y0:
        out[y0:y1, x0:x1] = ha[y0 - dy:y1 - dy, x0 - dx:x1 - dx]
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json")
    args = ap.parse_args()
    fails = []
    report = {"parts": {}}
    atlas = np.asarray(Image.open(SKINS / "final_atlas/atlas.png").convert("RGBA")).astype(float)
    mask = np.asarray(Image.open(SKINS / "final_atlas/atlas_mask.png").convert("RGBA")).astype(float)
    report["atlas"] = list(atlas.shape[1::-1])
    parts = {}
    for set_name in SETS:
        skin = json.loads((SKINS / set_name / "skin.json").read_text())
        if skin.get("atlas_dir") != "final_atlas":
            fails.append(f"{set_name}: atlas_dir {skin.get('atlas_dir')}")
        for name, info in skin["parts"].items():
            parts[f"{set_name}/{name}"] = info
    for key, info in parts.items():
        x, y, w, h = info["region"]
        if x < 0 or y < 0 or x + w > atlas.shape[1] or y + h > atlas.shape[0]:
            fails.append(f"{key}: region outside the atlas")
            continue
        px = atlas[y:y + h, x:x + w]
        mk = mask[y:y + h, x:x + w]
        a = px[..., 3]
        # Haze / glow: faint pixels away from the drawing (the anti-aliased edge right on it is fine).
        near_edge = ndimage.binary_dilation(a >= 128, iterations=2)
        haze = int(((a > 0) & (a < 16) & ~near_edge).sum())
        solid = a >= 236
        inner = ndimage.binary_erosion(a > 0, iterations=4)
        half_inside = int((inner & ~solid).sum())
        ring = (a > 128) & ~ndimage.binary_erosion(a > 128, iterations=2)
        luma = px[..., :3] @ np.array([0.299, 0.587, 0.114]) / 255.0
        part_name = key.split("/")[1]
        if part_name.startswith("skin_"):
            # Under the hair the skin is filled to the hair's outline (the hair draws over it): judge the edge of the
            # skin and hair together; where that edge comes from the skin (chin, ears), it must be the dark outline.
            hair = hair_over(parts, atlas, key, info)
            both = np.maximum(a, hair)
            ring = (both > 128) & ~ndimage.binary_erosion(both > 128, iterations=2) & (hair < 128) & (a > 128)
            haze = int(((a > 0) & (a < 16) & ~near_edge & (hair < 128)).sum())
        ring_dark = float((luma[ring] < 0.35).mean()) if ring.any() else 1.0
        stray_mask = int(((mk[..., 0] > 0) | (mk[..., 1] > 0))[a == 0].sum())
        row = {"haze_px": haze, "half_inside_px": half_inside, "edge_dark_share": round(ring_dark, 3),
               "mask_outside_px": stray_mask}
        for label, ch, target, tol in (("navy", 0, NAVY, 0.05), ("gold", 1, GOLD, 0.06)):
            sel = (mk[..., ch] > 127) & solid
            if sel.sum() < 40:
                continue
            med = np.median(px[..., :3][sel], axis=0)
            h1, s1, v1 = hsv(med)
            h2, s2, v2 = hsv(target)
            row[label] = {"median": "#%02X%02X%02X" % tuple(int(round(c)) for c in med),
                          "hue_gap": round(hue_gap(h1, h2), 1), "value_gap": round(abs(v1 - v2), 3)}
            if hue_gap(h1, h2) > 8.0 or abs(v1 - v2) > tol:
                fails.append(f"{key}: {label} median {row[label]['median']} off the target")
        report["parts"][key] = row
        if haze:
            fails.append(f"{key}: {haze} haze pixels (alpha 1..15)")
        if half_inside > 0.002 * solid.sum() + 4 and not part_name.startswith("brows"):
            fails.append(f"{key}: {half_inside} half-opaque pixels inside the drawing")
        # Exempt: the face marks (lines, not silhouettes) and the seat, whose cut edges sit under the torso and legs.
        if ring_dark < 0.6 and not part_name.startswith(("features", "brows", "seat")):
            fails.append(f"{key}: edge ring only {ring_dark:.2f} dark (glow rim?)")
        if stray_mask:
            fails.append(f"{key}: {stray_mask} mask pixels outside the drawing")
    # The near throwing arm against the forearm it replaces.
    near_rows = {}
    for side in ("r", "l"):
        out = {}
        for piece in ("lower", "near"):
            info = parts[f"final_body/arm_{side}_{piece}"]
            x, y, w, h = info["region"]
            px = atlas[y:y + h, x:x + w]
            mk = mask[y:y + h, x:x + w]
            ppu = info["px_per_unit"]
            ppu_x = float(ppu[0] if isinstance(ppu, list) else ppu)
            solid = px[..., 3] >= 236
            navy = (mk[..., 0] > 127) & solid
            # Width of the navy undershirt tube (the sleeve above it is wider): rows in the middle of its run.
            widths = navy.sum(axis=1)
            rows = np.nonzero(widths > 0.5 * widths.max())[0]
            mid = widths[rows[len(rows) // 4]:rows[3 * len(rows) // 4] + 1]
            out[piece] = {"width_units": round(float(np.median(mid)) / ppu_x, 2),
                          "navy": np.median(px[..., :3][navy], axis=0).round(1).tolist()}
        ratio = out["near"]["width_units"] / out["lower"]["width_units"]
        gap = float(np.abs(np.array(out["near"]["navy"]) - np.array(out["lower"]["navy"])).max())
        out["width_ratio"] = round(ratio, 3)
        out["navy_gap"] = round(gap, 1)
        near_rows[side] = out
        if not 0.95 <= ratio <= 1.3:
            fails.append(f"arm_{side}: near arm width {ratio:.2f}x the forearm")
        if gap > 10.0:
            fails.append(f"arm_{side}: near arm navy differs by {gap:.0f}/255")
    report["near_arm"] = near_rows
    for loadout, sets in LOADOUT_SETS.items():
        skin = json.loads((SKINS / loadout / "skin.json").read_text())
        if skin.get("include") != sets:
            fails.append(f"{loadout}: include {skin.get('include')}")
        if skin.get("atlas_dir") != "final_atlas":
            fails.append(f"{loadout}: atlas_dir")
    report["failures"] = fails
    if args.json:
        Path(args.json).write_text(json.dumps(report, ensure_ascii=False, indent=1))
    print(f"parts {len(parts)} atlas {report['atlas']} near arm r {near_rows['r']['width_ratio']}x "
          f"navy gap {near_rows['r']['navy_gap']} / l {near_rows['l']['width_ratio']}x {near_rows['l']['navy_gap']}")
    for f in fails:
        print("FAIL", f)
    print("failures:", len(fails))
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
