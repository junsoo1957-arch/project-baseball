"""PB-ANIM-003-R2: process the approved Encore part sheets into the mesh-rig skin `encore_r2`.

Sources (art_source/encore/anim003_r2/, approved in the PB-ANIM-003-R1 reviews):
  sheet1 R1: A1 back hair, A3 ribbon        sheet1 R2: A2 side head
  sheet2 R1: B3 B4 coat tails, B5 B6 fists  sheet2 R2: B1 back torso, B2 back 3/4 torso
  sheet3 R1: C1-C8 arms, its right cello -> C9 (70 %)
  sheet3 R2: its right cello -> C10 (45 %)
B01 R5 and the parts already cut from it (prototypes/anim_003/skins/encore: legs, seat, back ribbon, full-length
cello, and the hair and coat used as fitting targets) are the design and colour reference.

Per part: the part's own connected drawing is picked from its sheet; the alpha is cleaned (the faint haze below 16
goes, 236 and up is opaque, specks are dropped) and edge pixels lose the glow colour (they take the nearest opaque
colour, and fully transparent pixels get the same colour bled out); each material (hair, red, gold, navy, white,
skin, wood) is moved in hue, saturation and value onto the median B01 R5 colour of that material; the part is
scaled and placed on the rig's bind pose (fitted to the B01 part it replaces, or sized from rig_back.json bone
lengths), and a team-colour mask is written (R navy coat, G gold trim, B white).

Output (prototypes/anim_003/skins/encore_r2/): parts/<part>.png and parts/<part>_mask.png, atlas.png and
atlas_mask.png (every part packed once), skin.json (atlas regions, anchors, bones, slots, cello stages) and
process_report.json (scales, placements, colour shifts, alpha counts).
Usage: python3 tools/build_anim003_final_parts.py [--out DIR] [--preview PNG]
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage, signal

import build_encore_skin as encore
import build_anim003_parts as base

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "art_source/encore/anim003_r2"
B01 = ROOT / "art_source/encore/encore_b01_r5.png"
OLD = ROOT / "prototypes/anim_003/skins/encore"
RIG = ROOT / "prototypes/anim_003/rig_back.json"
OUT = ROOT / "prototypes/anim_003/skins/encore_r2"
PPU = base.PPU
HAND_PPU = PPU * 1.5
ORIGIN = np.array([572.2, 1463.0])  # rig origin in B01 pixels
INK = np.array([29.0, 18.0, 16.0])  # B01 outline #1D1210
ATLAS_W = 2048

SHEETS = {
    "sheet1_r1": "encore_sheet1_head_r1.png",
    "sheet1_r2": "encore_sheet1_head_r2.png",
    "sheet2_r1": "encore_sheet2_torso_hands_r1.png",
    "sheet2_r2": "encore_sheet2_torso_hands_r2.png",
    "sheet3_r1": "encore_sheet3_arms_cello_r1.png",
    "sheet3_r2": "encore_sheet3_arms_cello_r2.png",
}
# id: sheet and a rectangle holding the centre of the part's drawing (sheet pixels).
PICK = {
    "A1": ("sheet1_r1", [0, 100, 620, 1000]),
    "A3": ("sheet1_r1", [1200, 150, 1536, 600]),
    "A2": ("sheet1_r2", [600, 100, 1200, 1000]),
    "B1": ("sheet2_r2", [0, 0, 500, 620]),
    "B2": ("sheet2_r2", [500, 0, 900, 620]),
    "B3": ("sheet2_r1", [900, 50, 1250, 700]),
    "B4": ("sheet2_r1", [1260, 50, 1536, 700]),
    "B5": ("sheet2_r1", [0, 600, 480, 1024]),
    "B6": ("sheet2_r1", [480, 600, 960, 1024]),
    "C1": ("sheet3_r1", [0, 80, 230, 640]),
    "C2": ("sheet3_r1", [230, 80, 470, 640]),
    "C3": ("sheet3_r1", [470, 80, 680, 640]),
    "C4": ("sheet3_r1", [680, 80, 880, 640]),
    "C5": ("sheet3_r1", [0, 660, 230, 1000]),
    "C6": ("sheet3_r1", [230, 660, 470, 1000]),
    "C7": ("sheet3_r1", [470, 660, 680, 1000]),
    "C8": ("sheet3_r1", [680, 660, 880, 1000]),
    "C9": ("sheet3_r1", [1200, 100, 1536, 1000]),
    "C10": ("sheet3_r2", [1210, 200, 1536, 840]),
}
# Materials each part is recoloured on (onto the B01 R5 medians), in label priority order.
MATERIALS = {
    "A1": ["hair"], "A2": ["skin", "hair"], "A3": ["gold", "red"],
    "B1": ["white", "gold", "navy"], "B2": ["white", "gold", "navy"], "B3": ["white", "gold", "navy"],
    "B4": ["white", "gold", "navy"], "B5": ["skin"], "B6": ["skin"],
    "C1": ["navy"], "C2": ["navy"], "C3": ["gold", "navy"], "C4": ["gold", "navy"],
    "C5": ["navy"], "C6": ["navy"], "C7": ["gold", "navy"], "C8": ["gold", "navy"],
    "C9": ["wood"], "C10": ["wood"],
}
# Cello stage swap band (+- cello_len): the driver's length moves up to ~0.07 per 1/120 s through the swing, so a
# band of 0.05 keeps at least one blended frame at every swap.
STAGE_BLEND = 0.05
ARM = {"upper_width": 36.0, "lower_width": 30.0, "upper_cap": 10.0, "lower_top": 8.0, "cuff_end": 45.0,
       "near_share": 0.55, "near_width": 1.1}
# Spec PB-ANIM-003-R1 §5: the 3/4 torso slot sits between the back and side drawings.
TORSO_SLOTS = {"back": [-60.0, 22.5], "back34": [22.5, 67.5], "side": [67.5, 140.0]}
TORSO_BASE = {"back": 0.0, "back34": 45.0, "side": 90.0}
HEAD_SLOTS = {"back": [-90.0, 32.0], "side": [32.0, 180.0]}
HEAD_BASE = {"back": 0.0, "side": 58.0}
CELLO_LEN = 742.0  # grip to scroll tip of the full-length cello (B01 pixels)


# ---------------------------------------------------------------------------------------------------- helpers
def load_rgba(path):
    data = np.array(Image.open(path).convert("RGBA")).astype(np.float64)
    return data[..., :3], data[..., 3] / 255.0


def pick(sheets, pid):
    sheet, rect = PICK[pid]
    rgb, alpha = sheets[sheet]
    solid = alpha >= 16 / 255.0
    labels, count = ndimage.label(solid, structure=np.ones((3, 3)))
    centres = ndimage.center_of_mass(solid, labels, range(1, count + 1))
    sizes = ndimage.sum(solid, labels, range(1, count + 1))
    keep = [i + 1 for i, (c, s) in enumerate(zip(centres, sizes))
            if s > 300 and rect[0] <= c[1] < rect[2] and rect[1] <= c[0] < rect[3]]
    if len(keep) != 1:
        raise SystemExit(f"{pid}: expected one drawing in {rect}, found {len(keep)}")
    mask = labels == keep[0]
    mask = ndimage.binary_dilation(mask, iterations=2)  # the soft edge just outside alpha 16
    ys, xs = np.nonzero(mask)
    pad = 6
    y0, y1 = max(0, ys.min() - pad), min(alpha.shape[0], ys.max() + pad + 1)
    x0, x1 = max(0, xs.min() - pad), min(alpha.shape[1], xs.max() + pad + 1)
    raw = alpha[y0:y1, x0:x1] * mask[y0:y1, x0:x1]
    return rgb[y0:y1, x0:x1].copy(), raw, [int(x0), int(y0)]


def clean_alpha(raw):
    """Haze under 16 goes, 236 and up is opaque (sheets top out at 254), specks and pinholes are dropped."""
    counts = {"haze_1_15": int(((raw > 0) & (raw < 16 / 255.0)).sum()), "alpha_254": int((np.round(raw * 255) == 254).sum())}
    alpha = encore.matte(raw * 255.0, 16, 236)
    solid = alpha > 0.5
    labels, count = ndimage.label(solid)
    if count > 1:
        sizes = ndimage.sum(solid, labels, range(1, count + 1))
        small = np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s < 0.002 * sizes.max()])
        alpha[ndimage.binary_dilation(small, iterations=2) & ~np.isin(labels, [int(np.argmax(sizes)) + 1])] = 0.0
    holes = ndimage.binary_fill_holes(solid) & ~solid
    labels, count = ndimage.label(holes)
    if count:
        sizes = ndimage.sum(holes, labels, range(1, count + 1))
        pin = np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s < 30])
        alpha[pin] = 1.0
    counts["dropped_pixels"] = int(((raw >= 16 / 255.0) & (alpha <= 0.0)).sum())
    return alpha, counts


# Loose pixels dropped from each reused R1 part (old_part), for the report.
REUSED_DROPPED = {}


def drop_islands(alpha, share=0.01):
    """Reused R1 parts: loose bits (under `share` of the main shape) cut from B01 go."""
    solid = alpha > 8 / 255.0
    labels, count = ndimage.label(solid)
    if count < 2:
        return alpha, 0
    sizes = ndimage.sum(solid, labels, range(1, count + 1))
    loose = np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s < share * sizes.max()])
    loose = ndimage.binary_dilation(loose, iterations=1) & ~np.isin(labels, [int(np.argmax(sizes)) + 1])
    out = alpha.copy()
    out[loose] = 0.0
    return out, int((alpha[loose] > 0).sum())


def decontaminate(rgb, alpha):
    """Edge pixels take the nearest opaque colour (the glow painted under them goes)."""
    return encore.bleed(rgb, alpha, steps=8)


def labels_of(rgb, alpha, order):
    """Exclusive material labels in priority order (index into order, -1 none); ink never recolours."""
    cls = base.classes(rgb)
    hue, sat, val = encore.hsv(rgb)
    cls["skin"] = (hue >= 5) & (hue <= 42) & (sat > 0.06) & (sat < 0.45) & (val > 0.74)
    cls["navy"] = (hue >= 200) & (hue <= 310) & (sat > 0.08) & (val > 0.06) & (val < 0.75)
    cls["white"] = (sat < 0.2) & (val > 0.7)
    cls["wood"] = (hue >= 8) & (hue <= 50) & (sat >= 0.55) & (val > 0.2)
    out = np.full(alpha.shape, -1)
    taken = (alpha < 0.5) | (val < 0.2)
    for i, name in enumerate(order):
        hit = cls[name] & ~taken
        out[hit] = i
        taken |= hit
    return out


def stats(rgb, mask):
    hue, sat, val = encore.hsv(rgb[mask])
    angle = np.deg2rad(hue)
    mean_h = math.degrees(math.atan2(np.mean(np.sin(angle) * sat), np.mean(np.cos(angle) * sat))) % 360.0
    return mean_h, float(np.median(sat)), float(np.median(val))


def b01_palette():
    """Median hue, saturation and value of each material over the B01 R5 drawing (the colour target): measured on
    the parts already cut from it, and on its fists for skin."""
    sources = {"hair": "hair", "red": "ribbon", "gold": "coat_back", "navy": "coat_back", "white": "leg_r",
               "wood": "cello"}
    out = {}
    for name, part in sources.items():
        rgb, alpha, _, _ = old_part(part)
        out[name] = stats(rgb, labels_of(rgb, alpha, [name]) == 0)
    rgb, alpha = load_rgba(B01)
    box = (slice(760, 900), slice(675, 790))
    out["skin"] = stats(rgb[box], labels_of(rgb[box], alpha[box], ["skin"]) == 0)
    return out


def hsv_to_rgb(h, s, v):
    h = (h % 360.0) / 60.0
    c = v * s
    x = c * (1 - np.abs(h % 2 - 1))
    z = np.zeros_like(h)
    seg = np.floor(h).astype(int) % 6
    r = np.choose(seg, [c, x, z, z, x, c])
    g = np.choose(seg, [x, c, c, x, z, z])
    b = np.choose(seg, [z, z, x, c, c, x])
    m = v - c
    return np.dstack([r + m, g + m, b + m]) * 255.0


def recolour(rgb, alpha, order, palette, report):
    """Each material moves onto the B01 median: hue shifted, saturation and value scaled (shading kept); the change
    is feathered over 1.5 px across material borders."""
    lab = labels_of(rgb, alpha, order)
    hue, sat, val = encore.hsv(rgb)
    out = rgb.copy()
    total = np.zeros(alpha.shape)
    acc = np.zeros(rgb.shape)
    shifts = {}
    for i, name in enumerate(order):
        mask = lab == i
        if mask.sum() < 0.01 * (alpha > 0.5).sum():
            continue
        h, s, v = stats(rgb, mask)
        th, ts, tv = palette[name]
        dh = ((th - h + 180.0) % 360.0) - 180.0
        ks = float(np.clip(ts / max(s, 1e-3), 0.6, 1.6))
        kv = float(np.clip(tv / max(v, 1e-3), 0.7, 1.35))
        if name == "white":
            dh, ks = 0.0, min(ks, 1.0)
        shifted = hsv_to_rgb(hue + dh, np.clip(sat * ks, 0, 1), np.clip(val * kv, 0, 1))
        weight = ndimage.gaussian_filter(mask.astype(float), 1.5)
        acc += shifted * weight[..., None]
        total += weight
        shifts[name] = {"pixels": int(mask.sum()), "hue_shift": round(dh, 1), "sat_scale": round(ks, 3),
                        "val_scale": round(kv, 3), "from_hsv": [round(h, 1), round(s, 3), round(v, 3)],
                        "to_hsv": [round(th, 1), round(ts, 3), round(tv, 3)]}
    blend = np.clip(total, 0, 1)[..., None]
    out = np.where(total[..., None] > 1e-6, acc / np.maximum(total[..., None], 1e-6), rgb) * blend + rgb * (1 - blend)
    report["colour"] = shifts
    return out.clip(0, 255)


def warp(rgb, alpha, matrix, size):
    """Affine resample (premultiplied, bicubic): matrix maps source pixels to output pixels (2x3)."""
    full = np.vstack([np.asarray(matrix, float), [0, 0, 1]])
    inv = np.linalg.inv(full)
    data = np.dstack([rgb * alpha[..., None], alpha * 255.0]).clip(0, 255).astype(np.uint8)
    image = Image.fromarray(data, "RGBA").transform((int(size[0]), int(size[1])), Image.AFFINE,
                                                    tuple(inv[:2].ravel()), resample=Image.BICUBIC)
    out = np.array(image).astype(np.float64)
    a = out[..., 3] / 255.0
    c = np.where(a[..., None] > 0.004, out[..., :3] / np.maximum(a[..., None], 0.004), 0.0)
    return c.clip(0, 255), a


def scale_about(s_x, s_y, src, dst, rot=0.0):
    """Matrix: scale (s_x, s_y) and rotate `rot` degrees about source point src, landing on dst."""
    c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    a = np.array([[c * s_x, -s * s_y], [s * s_x, c * s_y]])
    t = np.asarray(dst, float) - a @ np.asarray(src, float)
    return np.hstack([a, t[:, None]])


def fit_canvas(rgb, alpha, matrix, src_shape, pad=8):
    """Output canvas just holding the warped part; returns colour, alpha and the canvas offset in matrix space."""
    h, w = src_shape
    corners = np.array([[0, 0, 1], [w, 0, 1], [0, h, 1], [w, h, 1]], float)
    pts = corners @ np.asarray(matrix, float).T
    lo = np.floor(pts.min(0)) - pad
    hi = np.ceil(pts.max(0)) + pad
    m = np.asarray(matrix, float).copy()
    m[:, 2] -= lo
    c, a = warp(rgb, alpha, m, hi - lo)
    return c, a, lo


def crop(rgb, alpha, pad=4):
    ys, xs = np.nonzero(alpha > 0.004)
    y0, y1 = max(0, ys.min() - pad), min(alpha.shape[0], ys.max() + pad + 1)
    x0, x1 = max(0, xs.min() - pad), min(alpha.shape[1], xs.max() + pad + 1)
    return rgb[y0:y1, x0:x1], alpha[y0:y1, x0:x1], np.array([x0, y0], float)


def register(src, tgt, scales, rows=None):
    """Best uniform scale and shift placing mask `src` on mask `tgt` (IoU, at quarter resolution).
    rows: only target rows above this count (parts the source does not have below). Returns scale, shift (x, y)
    in target pixels for source pixel (0, 0), and the IoU."""
    q = 4
    t = tgt[::q, ::q].astype(float)
    window = np.ones_like(t)
    if rows is not None:
        window[int(rows / q):] = 0.0
        t = t * window
    best = (0.0, None, None)
    for s in scales:
        h, w = src.shape
        small = np.array(Image.fromarray((src * 255).astype(np.uint8)).resize(
            (max(1, round(w * s / q)), max(1, round(h * s / q))), Image.BILINEAR)) / 255.0 > 0.5
        sm = small.astype(float)
        overlap = signal.fftconvolve(t, sm[::-1, ::-1], mode="full")
        inside = signal.fftconvolve(window, sm[::-1, ::-1], mode="full")
        iou = overlap / np.maximum(inside + t.sum() - overlap, 1.0)
        k = np.unravel_index(np.argmax(iou), iou.shape)
        if iou[k] > best[0]:
            dy, dx = k[0] - (sm.shape[0] - 1), k[1] - (sm.shape[1] - 1)
            best = (float(iou[k]), s, np.array([dx * q, dy * q], float))
    return best[1], best[2], best[0]


def old_part(name):
    skin = json.loads((OLD / "skin.json").read_text())
    info = skin["parts"][name]
    rgb, alpha = load_rgba(OLD / info["texture"])
    alpha, REUSED_DROPPED[name] = drop_islands(alpha)
    offset = ORIGIN + np.array(info.get("anchor_unit", [0, 0])) * PPU - np.array(info.get("anchor_px", [0, 0]))
    return rgb, alpha, offset, info


def b01_canvas(rgb, alpha, offset, shape=(1536, 1024)):
    """Paste a part into a B01-sized mask (for fitting)."""
    out = np.zeros(shape)
    x0, y0 = int(round(offset[0])), int(round(offset[1]))
    h, w = alpha.shape
    out[max(0, y0):y0 + h, max(0, x0):x0 + w] = alpha[max(0, -y0):, max(0, -x0):][:shape[0] - max(0, y0), :shape[1] - max(0, x0)]
    return out > 0.5


def width_at(alpha, frac):
    """Opaque width of the row at `frac` of the part's height."""
    ys = np.nonzero((alpha > 0.5).any(1))[0]
    y = int(ys.min() + frac * (ys.max() - ys.min()))
    xs = np.nonzero(alpha[y] > 0.5)[0]
    return float(xs.max() - xs.min() + 1), float((xs.max() + xs.min()) / 2.0), y


def unit(px_b01):
    return ((np.asarray(px_b01, float) - ORIGIN) / PPU).round(3).tolist()


def mask_of(rgb, alpha):
    """Team-colour mask: R navy coat, G gold trim, B white (pants, tails trim)."""
    lab = labels_of(rgb, alpha, ["white", "gold", "navy"])
    out = np.zeros(rgb.shape)
    for channel, index in ((0, 2), (1, 1), (2, 0)):
        out[..., channel] = np.where(lab == index, 255.0, 0.0)
    return out * (alpha[..., None] > 0.5)


# ------------------------------------------------------------------------------------------------- the parts
class Builder:
    def __init__(self):
        self.rig = json.loads(RIG.read_text())
        self.bones = {b[0]: b for b in self.rig["bones"]}
        self.sheets = {k: load_rgba(SRC / v) for k, v in SHEETS.items()}
        self.palette = b01_palette()
        self.parts = {}  # name -> dict(rgb, alpha, entry)
        self.report = {"palette_b01_hsv": {k: [round(v[0], 1), round(v[1], 3), round(v[2], 3)]
                                           for k, v in self.palette.items()}, "parts": {}}

    def source(self, pid):
        rgb, raw, origin = pick(self.sheets, pid)
        alpha, counts = clean_alpha(raw)
        rgb = decontaminate(rgb, alpha)
        rep = {"sheet": PICK[pid][0], "sheet_origin": origin, "alpha": counts}
        rgb = recolour(rgb, alpha, MATERIALS[pid], self.palette, rep)
        self.report["parts"][pid] = rep
        return rgb, alpha, rep

    def add(self, name, rgb, alpha, entry, pid=None):
        rgb, alpha, off = crop(rgb, alpha)
        for key in ("anchor_px", "grip_px", "tip_px", "sweet_px"):
            if key in entry:
                entry[key] = [round(entry[key][0] - off[0], 2), round(entry[key][1] - off[1], 2)]
        entry["size"] = [int(alpha.shape[1]), int(alpha.shape[0])]
        self.parts[name] = {"rgb": rgb, "alpha": alpha, "entry": entry}
        if pid:
            self.report["parts"].setdefault(pid, {}).setdefault("outputs", []).append(name)

    # -- A: heads ------------------------------------------------------------------------------------------
    def heads(self):
        o_rgb, o_alpha, o_off, _ = old_part("hair")
        target = b01_canvas(o_rgb, o_alpha, o_off)
        target = ndimage.binary_fill_holes(ndimage.binary_closing(target, iterations=20))
        rgb, alpha, rep = self.source("A1")
        s, shift, iou = register(alpha > 0.5, target, np.arange(0.78, 0.96, 0.01))
        m = scale_about(s, s, [0, 0], shift)
        c, a, lo = fit_canvas(rgb, alpha, m, alpha.shape)
        rep.update({"scale": round(s, 3), "fit_iou": round(iou, 3), "fit_to": "B01 hair (R1 skin hair.png)"})
        self.add("hair", c, a, {"anchor_px": [0, 0], "anchor_unit": unit(lo), "px_per_unit": PPU,
                                "bones": ["head", "hair_1", "hair_2", "hair_3"], "layer": 4, "kind": "mesh",
                                "cell": 12.0, "slot_set": "head", "slots": ["back"], "z": 2}, "A1")
        hair_box = self._box(a, lo)
        # A2 side head: same crown and hair-tip heights as A1, skull centred on the same x.
        rgb2, alpha2, rep2 = self.source("A2")
        ys, xs = np.nonzero(alpha2 > 0.5)
        h2 = ys.max() - ys.min()
        s2 = (hair_box["bottom"] - hair_box["top"]) / h2
        top_rows = alpha2[ys.min():ys.min() + int(0.3 * h2)] > 0.5
        cx2 = (np.nonzero(top_rows.any(0))[0].min() + np.nonzero(top_rows.any(0))[0].max()) / 2.0
        dst = [hair_box["skull_x"], hair_box["top"]]
        m2 = scale_about(s2, s2, [cx2, ys.min()], dst)
        c2, a2, lo2 = fit_canvas(rgb2, alpha2, m2, alpha2.shape)
        rep2.update({"scale": round(float(s2), 3), "fit_to": "A1 crown, tips and skull centre"})
        self.add("head_side", c2, a2, {"anchor_px": [0, 0], "anchor_unit": unit(lo2), "px_per_unit": PPU,
                                       "bones": ["head", "hair_1", "hair_2", "hair_3"], "layer": 4, "kind": "mesh",
                                       "cell": 12.0, "slot_set": "head", "slots": ["side"], "z": 3,
                                       "weights_lock": ["head", -330.0, -280.0]}, "A2")
        # A3 side ribbon: the B01 ribbon's width, squeezed to 3/4, knot on ribbon_1.
        r_rgb, r_alpha, r_off, _ = old_part("ribbon")
        rgb3, alpha3, rep3 = self.source("A3")
        ow = np.nonzero((r_alpha > 0.5).any(0))[0]
        nw = np.nonzero((alpha3 > 0.5).any(0))[0]
        s3 = (ow.max() - ow.min()) / float(nw.max() - nw.min()) * 0.92
        red = labels_of(rgb3, alpha3, ["gold", "red"]) == 1
        ys3, xs3 = np.nonzero(red)
        upper = ys3 < ys3.min() + 0.45 * (ys3.max() - ys3.min())
        knot = [float(np.median(xs3[upper])), float(np.median(ys3[upper]))]
        knot_b01 = ORIGIN + np.array(self.bones["ribbon_1"][2]) * PPU
        m3 = scale_about(s3 * 0.74, s3, knot, knot_b01)
        c3, a3, lo3 = fit_canvas(rgb3, alpha3, m3, alpha3.shape)
        rep3.update({"scale": round(float(s3), 3), "squeeze_x": 0.74, "fit_to": "B01 ribbon width, knot on ribbon_1"})
        self.add("ribbon_side", c3, a3, {"anchor_px": [0, 0], "anchor_unit": unit(lo3), "px_per_unit": PPU,
                                         "bones": ["head", "ribbon_1", "ribbon_2"], "layer": 5, "kind": "mesh",
                                         "cell": 10.0, "slot_set": "head", "slots": ["side"], "z": 5,
                                         "fade": True}, "A3")
        # The back ribbon stays the B01 one (A1 is drawn without it).
        self.add("ribbon", r_rgb, r_alpha, {"anchor_px": [0, 0], "anchor_unit": unit(r_off), "px_per_unit": PPU,
                                            "bones": ["head", "ribbon_1", "ribbon_2"], "layer": 5, "kind": "mesh",
                                            "cell": 10.0, "slot_set": "head", "slots": ["back"], "z": 4,
                                            "fade": True})

    def _box(self, alpha, lo):
        ys, xs = np.nonzero(alpha > 0.5)
        h = ys.max() - ys.min()
        top_rows = alpha[ys.min():ys.min() + int(0.3 * h)] > 0.5
        cols = np.nonzero(top_rows.any(0))[0]
        return {"top": ys.min() + lo[1], "bottom": ys.max() + lo[1], "skull_x": (cols.min() + cols.max()) / 2.0 + lo[0]}

    # -- B: torso, tails, fists ----------------------------------------------------------------------------
    def torso(self):
        o_rgb, o_alpha, o_off, _ = old_part("coat_back")
        target = b01_canvas(o_rgb, o_alpha, o_off)
        hem_rows = int(ORIGIN[1] + self.bones["pelvis"][2][1] * PPU)  # torso fit above the pelvis (no tails)
        rgb, alpha, rep = self.source("B1")
        ys, _ = np.nonzero(alpha > 0.5)
        src = alpha > 0.5
        src_top = src.copy()
        belt_src = int(ys.min() + 0.78 * (ys.max() - ys.min()))
        src_top[belt_src:] = False
        s, shift, iou = register(src_top, target, np.arange(0.56, 0.78, 0.01), rows=hem_rows)
        m = scale_about(s, s, [0, 0], shift)
        c, a, lo = fit_canvas(rgb, alpha, m, alpha.shape)
        rep.update({"scale": round(s, 3), "fit_iou": round(iou, 3), "fit_to": "B01 coat above the pelvis"})
        twist = {"anchor_px": [0, 0], "px_per_unit": PPU, "bones": ["pelvis", "chest"], "layer": 0, "kind": "twist",
                 "cell": 12.0, "slot_set": "torso"}
        self.add("torso_back", c, a, dict(twist, anchor_unit=unit(lo), slots=["back"]), "B1")
        b1 = {"top": np.nonzero((a > 0.5).any(1))[0].min() + lo[1]}
        # B2: same drawn scale (same sheet); collar on B1's collar, silhouette centred on the chest bone (the
        # twist cylinder's axis), so turning the 3/4 drawing does not walk sideways.
        rgb2, alpha2, rep2 = self.source("B2")
        ys2, _ = np.nonzero(alpha2 > 0.5)
        waist_w, waist_cx, waist_y = width_at(alpha2, 0.62)
        chest_x = ORIGIN[0] + self.bones["chest"][2][0] * PPU
        m2 = scale_about(s, s, [waist_cx, ys2.min()], [chest_x, b1["top"]])
        c2, a2, lo2 = fit_canvas(rgb2, alpha2, m2, alpha2.shape)
        rep2.update({"scale": round(s, 3), "fit_to": "B1 scale and collar, waist centre on the chest axis"})
        self.add("torso_back34", c2, a2, dict(twist, anchor_unit=unit(lo2), slots=["back34"]), "B2")
        # The side drawing (parts sheet R2, already cut in R1) stays for the side slot.
        s_rgb, s_alpha, _, s_info = old_part("coat_side")
        self.add("coat_side", s_rgb, s_alpha, {"anchor_px": s_info["anchor_px"], "anchor_unit": s_info["anchor_unit"],
                                               "px_per_unit": PPU, "bones": s_info["bones"], "layer": 0,
                                               "kind": "twist", "cell": 12.0, "slot_set": "torso", "slots": ["side"]})

    def tails(self):
        for pid, name, chain in (("B3", "tail_left", ["tail_l1", "tail_l2"]), ("B4", "tail_centre", ["tail_c1"])):
            rgb, alpha, rep = self.source(pid)
            ys, xs = np.nonzero(alpha > 0.5)
            top_row = alpha[ys.min():ys.min() + 6] > 0.5
            top = [float(np.nonzero(top_row.any(0))[0].mean()), float(ys.min())]
            drawn = float(ys.max() - ys.min())
            head = np.array(self.bones[chain[0]][2], float)
            tail = np.array(self.bones[chain[-1]][3], float)
            length = sum(np.linalg.norm(np.array(self.bones[b][3]) - np.array(self.bones[b][2])) for b in chain)
            tuck = 8.0  # units of the top hidden under the skirt
            s = (length + tuck) * PPU / drawn
            direction = (tail - head) / np.linalg.norm(tail - head)
            rot = math.degrees(math.atan2(direction[1], direction[0])) - 90.0
            start = ORIGIN + (head - direction * tuck) * PPU
            m = scale_about(s, s, top, start, rot)
            c, a, lo = fit_canvas(rgb, alpha, m, alpha.shape)
            rep.update({"scale": round(s, 3), "rotation_deg": round(rot, 1), "fit_to": f"{'+'.join(chain)} length"})
            self.add(name, c, a, {"anchor_px": [0, 0], "anchor_unit": unit(lo), "px_per_unit": PPU,
                                  "bones": ["pelvis"] + chain, "layer": -1, "kind": "twist", "cell": 10.0,
                                  "slot_set": "torso", "slots": ["back", "back34"], "twist_base": 0.0, "fade": True, "z": -1,
                                  "weights_lock": ["pelvis", float(head[1] - 10.0), float(head[1] + 8.0)]}, pid)

    def fists(self):
        _, o_alpha, _, _ = old_part("hand_r")
        o_rgb, _, _, _ = old_part("hand_r")
        o_skin = labels_of(o_rgb, o_alpha, ["skin"]) == 0
        o_w = np.ptp(np.nonzero(o_skin.any(0))[0]) + 1
        for pid, side in (("B5", "r"), ("B6", "l")):
            rgb, alpha, rep = self.source(pid)
            skin = labels_of(rgb, alpha, ["skin"]) == 0
            skin = ndimage.binary_opening(skin, iterations=2)
            lab, n = ndimage.label(skin)
            skin = lab == (int(np.argmax(ndimage.sum(skin, lab, range(1, n + 1)))) + 1)
            fist = ndimage.binary_fill_holes(ndimage.binary_closing(skin, iterations=8))
            keep = ndimage.binary_dilation(fist, iterations=5) & (alpha > 0.0)
            cut_edge = keep & ~ndimage.binary_erosion(keep, iterations=3) & ~ndimage.binary_dilation(
                (alpha < 0.5), iterations=3)
            rgb = rgb.copy()
            rgb[cut_edge] = INK  # the wrist where the cuff was cut off gets the outline back
            alpha = alpha * keep
            ys, xs = np.nonzero(fist)
            pivot = [float(xs.mean()), float(ys.mean())]
            s = (o_w * 1.5) / float(np.ptp(xs) + 1)
            m = scale_about(s, s, pivot, [0, 0])
            c, a, lo = fit_canvas(rgb, alpha, m, alpha.shape)
            rep.update({"scale": round(float(s), 3), "cuff": "cut at the wrist (the forearm's cuff shows)",
                        "fit_to": "B01 fist width x1.5 (3.384 px/unit)"})
            wrist = self.bones[f"arm_lower_{side}"][3]
            self.add(f"hand_{side}", c, a, {"anchor_px": [-lo[0], -lo[1]], "anchor_unit": wrist, "px_per_unit": HAND_PPU,
                                            "bones": [f"arm_lower_{side}"], "layer": 7, "kind": "hand", "cell": 9.0,
                                            "grip": True, "grip_turn": 0.0}, pid)

    # -- C: arms and cello stages --------------------------------------------------------------------------
    def arms(self):
        for side, (pu, pl), (nu, nl) in (("r", ("C1", "C3"), ("C5", "C7")), ("l", ("C2", "C4"), ("C6", "C8"))):
            for near, (up_id, low_id) in ((False, (pu, pl)), (True, (nu, nl))):
                share = ARM["near_share"] if near else 1.0
                widen = ARM["near_width"] if near else 1.0
                u_rgb, u_alpha, u_rep = self.source(up_id)
                l_rgb, l_alpha, l_rep = self.source(low_id)
                # Sizes in units of the drawn (projected) arm; the bind pose maps them back by 1/share along y.
                uw, ucx, _ = width_at(u_alpha, 0.55)
                lw, lcx, _ = width_at(l_alpha, 0.4)
                su = ARM["upper_width"] * widen * PPU / uw
                sl = ARM["lower_width"] * widen * PPU / lw
                uy = np.nonzero((u_alpha > 0.5).any(1))[0]
                ly = np.nonzero((l_alpha > 0.5).any(1))[0]
                width = int(max(u_alpha.shape[1] * su, l_alpha.shape[1] * sl) + 24)
                upper_len = 64.0 * share
                lower_len = 58.0 * share
                cap = ARM["upper_cap"] * share
                height = int((cap + upper_len + lower_len + 12.0) * PPU)
                shoulder = np.array([width / 2.0, cap * PPU])
                elbow = shoulder + [0.0, upper_len * PPU]
                cuff_end = elbow + [0.0, ARM["cuff_end"] * share * PPU]
                cu, au = warp(u_rgb, u_alpha, scale_about(su, su, [ucx, uy.min()], shoulder - [0, cap * PPU]),
                              (width, height))
                # Forearm: its cuff end on cuff_end; anything above the elbow's overlap is cut, its top feathered.
                cl, al = warp(l_rgb, l_alpha, scale_about(sl, sl, [lcx, ly.max()], cuff_end), (width, height))
                top = int(elbow[1] - ARM["lower_top"] * share * PPU)
                feather = np.clip((np.arange(height) - top) / (5.0 * PPU), 0.0, 1.0)[:, None]
                al = al * feather
                c = cl * al[..., None] + cu * au[..., None] * (1 - al[..., None])
                a = al + au * (1 - al)
                c = np.where(a[..., None] > 0.004, c / np.maximum(a[..., None], 0.004), 0.0)
                name = f"arm_{side}" + ("_near" if near else "")
                entry = {"anchor_px": shoulder.tolist(), "anchor_unit": self.bones[f"arm_upper_{side}"][2],
                         "px_per_unit": [PPU, PPU * share], "bones": [f"arm_upper_{side}", f"arm_lower_{side}"],
                         "layer": 2, "kind": "mesh", "cell": 9.0}
                if near:
                    entry["near"] = share
                for rep, pid in ((u_rep, up_id), (l_rep, low_id)):
                    rep.update({"scale": round(su if pid == up_id else sl, 3),
                                "fit_to": "spec width %s units%s" % ("36" if pid == up_id else "30",
                                                                    " x1.1, length 55 %" if near else "")})
                self.add(name, c, a, entry)
                self.report["parts"][up_id].setdefault("outputs", []).append(name)
                self.report["parts"][low_id].setdefault("outputs", []).append(name)

    def cellos(self):
        o_rgb, o_alpha, _, info = old_part("cello")
        axis = np.array(info["axis"])
        grip = np.array(info["grip_px"])
        tip = np.array(info["tip_px"])
        sweet = np.array(info["sweet_px"])
        # Full-length drawing, upright about its grip, to measure the body width and the handle.
        rot = -math.degrees(math.atan2(axis[0], -axis[1]))
        m = scale_about(1.0, 1.0, grip, [400, 900], rot)
        _, up_a = warp(o_rgb, o_alpha, m, (800, 1100))
        rows = (up_a > 0.5).sum(1)
        body_w = float(rows.max())
        along = lambda p: float(np.dot(p - grip, axis))  # noqa: E731
        sweet_share = along(sweet) / along(tip)
        self.add("cello", o_rgb, o_alpha, dict(info, len=1.0, width=1.0))
        # Spec PB-ANIM-003-R1 §5: the 70 % drawing below cello_len 0.85, the 45 % drawing below 0.55.
        stages = [{"part": "cello", "len": 1.0, "width": 1.0, "below": 9.0}]
        report = self.report.setdefault("cello_full", {})
        report.update({"body_width_px": body_w, "grip_to_tip_px": round(along(tip), 1)})
        ys_all = np.nonzero((up_a > 0.5).any(1))[0]
        # Handle: below the body's bottom (rows narrower than 30 % of the body); the grip sits this share down it.
        narrow = rows < 0.3 * body_w
        body_bottom = max(y for y in range(ys_all.min(), ys_all.max()) if not narrow[y] and y < 900 + 10)
        grip_share = (900 - body_bottom) / float(ys_all.max() - body_bottom)
        report["grip_share_of_handle"] = round(grip_share, 3)
        for pid, name, target_w, below in (("C9", "cello_70", 1.105, 0.85), ("C10", "cello_45", 1.192, 0.55)):
            rgb, alpha, rep = self.source(pid)
            # Gold collar and end cap on the handle become handle wood (B01: a plain wooden handle).
            gold = labels_of(rgb, alpha, ["gold"]) == 0
            hue, sat, val = encore.hsv(rgb)
            wood_h, wood_s, _ = self.palette["wood"]
            handle_rows = np.zeros(alpha.shape, bool)
            r = (alpha > 0.5).sum(1)
            ys = np.nonzero(r > 0)[0]
            bottom_body = max(y for y in ys if r[y] >= 0.3 * r.max())
            handle_rows[bottom_body - 12:] = True
            fix = gold & handle_rows
            rgb = np.where(fix[..., None], hsv_to_rgb(np.full(hue.shape, wood_h), np.full(sat.shape, wood_s), val * 0.95),
                           rgb)
            # Upright (PCA axis), body width to target_w of the full drawing's.
            ysa, xsa = np.nonzero(alpha > 0.5)
            cov = np.cov(np.vstack([xsa, ysa]))
            evals, evecs = np.linalg.eigh(cov)
            v = evecs[:, 1] if evecs[1, 1] < 0 else -evecs[:, 1]  # points up
            tilt = math.degrees(math.atan2(v[0], -v[1]))
            centre = [float(xsa.mean()), float(ysa.mean())]
            rows_w = (alpha > 0.5).sum(1)
            s = target_w * body_w / float(rows_w.max())
            m = scale_about(s, s, centre, [0, 0], -tilt)
            c, a, lo = fit_canvas(rgb, alpha, m, alpha.shape)
            rr = (a > 0.5).sum(1)
            yy = np.nonzero(rr > 0)[0]
            col = np.nonzero((a > 0.5).any(0))[0]
            top_y, end_y = yy.min(), yy.max()
            body_bot = max(y for y in yy if rr[y] >= 0.3 * rr.max())
            grip_y = body_bot + grip_share * (end_y - body_bot)
            xs_g = np.nonzero(a[int(grip_y)] > 0.5)[0]
            grip_px = [float((xs_g.min() + xs_g.max()) / 2.0), float(grip_y)]
            xs_t = np.nonzero(a[top_y + 2] > 0.5)[0]
            tip_px = [float((xs_t.min() + xs_t.max()) / 2.0), float(top_y)]
            native = (grip_y - top_y) / along(tip)
            sweet_px = [grip_px[0] + (tip_px[0] - grip_px[0]) * sweet_share,
                        grip_px[1] + (tip_px[1] - grip_px[1]) * sweet_share]
            rep.update({"scale": round(s, 3), "rotation_deg": round(-tilt, 2), "native_len": round(native, 3),
                        "width": target_w, "handle_gold_to_wood_px": int(fix.sum()),
                        "fit_to": "body width %.3f x full cello, grip at the same share of the handle" % target_w})
            ax = [tip_px[0] - grip_px[0], tip_px[1] - grip_px[1]]
            n = math.hypot(*ax)
            self.add(name, c, a, {"kind": "prop_stage", "px_per_unit": PPU, "grip_px": grip_px, "tip_px": tip_px,
                                  "sweet_px": sweet_px, "axis": [round(ax[0] / n, 4), round(ax[1] / n, 4)],
                                  "len": round(native, 3), "width": target_w}, pid)
            stages.append({"part": name, "len": round(native, 3), "width": target_w, "below": below})
        self.stages = stages

    def legs(self):
        for name in ("leg_r", "leg_l", "seat"):
            rgb, alpha, offset, info = old_part(name)
            self.add(name, rgb, alpha, {"anchor_px": [0, 0], "anchor_unit": info["anchor_unit"], "px_per_unit": PPU,
                                        "bones": info["bones"], "layer": info["layer"], "kind": "mesh",
                                        "cell": info["cell"]})

    # -- output --------------------------------------------------------------------------------------------
    def pack(self):
        order = sorted(self.parts, key=lambda k: (-self.parts[k]["alpha"].shape[0], k))
        x = y = shelf = 0
        pad = 4
        for name in order:
            h, w = self.parts[name]["alpha"].shape
            if x + w + pad > ATLAS_W:
                x, y, shelf = 0, y + shelf + pad, 0
            self.parts[name]["entry"]["region"] = [x, y, w, h]
            x += w + pad
            shelf = max(shelf, h)
        # Rounded up to 256 rows, not a power of two: 2048 x 1536 instead of 2048 x 2048 saves a quarter of the
        # texture memory (GLES3 / Compatibility take any size; mipmaps still build).
        height = int(math.ceil((y + shelf) / 256.0) * 256)
        return ATLAS_W, height

    def write(self, out):
        (out / "parts").mkdir(parents=True, exist_ok=True)
        w, h = self.pack()
        atlas = np.zeros((h, w, 4))
        atlas_mask = np.zeros((h, w, 4))
        for name, part in self.parts.items():
            rgb = encore.bleed(part["rgb"], part["alpha"], steps=6)
            alpha = part["alpha"].copy()
            alpha[alpha >= 236 / 255.0] = 1.0
            rgba = np.dstack([rgb, alpha * 255.0]).clip(0, 255).round().astype(np.uint8)
            mask = mask_of(part["rgb"], part["alpha"])
            mrgba = np.dstack([mask, (part["alpha"] > 0.5) * 255.0]).astype(np.uint8)
            Image.fromarray(rgba, "RGBA").save(out / "parts" / f"{name}.png", optimize=True)
            Image.fromarray(mrgba, "RGBA").save(out / "parts" / f"{name}_mask.png", optimize=True)
            x, y, pw, ph = part["entry"]["region"]
            atlas[y:y + ph, x:x + pw] = rgba
            atlas_mask[y:y + ph, x:x + pw] = mrgba
            navy = mask[..., 0] > 0
            coat = part["alpha"] > 0.5
            self.report.setdefault("outputs", {})[name] = {
                "size": [pw, ph], "region": part["entry"]["region"],
                "mask_share": {"navy": round(float(navy.sum()) / max(1, coat.sum()), 3),
                               "gold": round(float((mask[..., 1] > 0).sum()) / max(1, coat.sum()), 3),
                               "white": round(float((mask[..., 2] > 0).sum()) / max(1, coat.sum()), 3)},
                "alpha_partial": int(((alpha > 0) & (alpha < 1)).sum()), "alpha_254": int((rgba[..., 3] == 254).sum())}
        Image.fromarray(atlas.astype(np.uint8), "RGBA").save(out / "atlas.png", optimize=True)
        Image.fromarray(atlas_mask.astype(np.uint8), "RGBA").save(out / "atlas_mask.png", optimize=True)
        parts = {}
        for name, part in sorted(self.parts.items()):
            entry = dict(part["entry"])
            entry["texture"] = "atlas.png"
            parts[name] = entry
        skin = {"id": "encore_r2", "name": "앙코르 R2 (승인 원화 19부품)",
                "_about": "Built by tools/build_anim003_final_parts.py from the approved PB-ANIM-003-R1 part sheets. "
                          "One atlas (atlas.png, mask atlas_mask.png R navy / G gold / B white); each part's region "
                          "is [x, y, w, h] in it and its pixels map to rig units as in skins/encore. slot_set/slots: "
                          "the part shows in those drawing slots (torso by the turn, head by the head turn). "
                          "px_per_unit [x, y]: y differs for the foreshortened arms (drawn at 55 %).",
                "atlas": "atlas.png", "mask": "atlas_mask.png",
                "slot_sets": {"torso": {"source": "turn", "slots": TORSO_SLOTS, "base": TORSO_BASE},
                              "head": {"source": "head_turn", "slots": HEAD_SLOTS, "base": HEAD_BASE,
                                       "blend": 6.0}},
                "prop_stages": self.stages, "prop_stage_blend": STAGE_BLEND, "arm_near": {"from": 0.86, "to": 0.7},
                "parts": parts}
        (out / "skin.json").write_text(json.dumps(skin, ensure_ascii=False, indent=1) + "\n")
        self.report["reused_dropped_pixels"] = dict(sorted(REUSED_DROPPED.items()))
        (out / "process_report.json").write_text(json.dumps(self.report, ensure_ascii=False, indent=1) + "\n")
        return skin


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(OUT))
    args = parser.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    b = Builder()
    b.heads()
    b.torso()
    b.tails()
    b.fists()
    b.arms()
    b.cellos()
    b.legs()
    skin = b.write(out)
    print("encore_r2: %d parts, atlas %s" % (len(skin["parts"]), Image.open(out / "atlas.png").size))
    for pid, rep in b.report["parts"].items():
        print(pid, rep.get("scale"), rep.get("fit_iou", ""), rep.get("outputs"), rep["alpha"] if "alpha" in rep else "")


if __name__ == "__main__":
    main()
