"""PB-ANIM-004-R1: process the approved common pitcher art into the front-view mesh-rig part sets.

Sources (art_source/pitcher/anim004_r1/, approved in the PB-ANIM-004 reviews):
  Pitcher_Sheet01_R1  A1-A3 heads (hair + skin), A4 nape hair, A5-A7 caps, A8-A10 faces (features only are used)
  Pitcher_Sheet02_R2  B1-B3 sleeveless torsos (front, 3/4, side)
  Pitcher_Sheet02_R1  the front lower body -> seat + both legs (B4-B6)
  Pitcher_Sheet03_R1  arm 1 -> C1 (right arm, two rigid pieces), arm 3 mirrored -> C2, C5 grip hand (ball drawn in),
                      the open hand (after the release), C6 glove A, C8 ball
  Pitcher_Sheet03_R2  C3 / C4 near (foreshortened) arms
  Pitcher_FaceB_R1    face B (front drawing only; the head twist covers the 3/4 turn)
  Pitcher_GloveB_R1   C7 glove B
  Pitcher_Design_Step00_R1 is the design reference (proportions, colours); nothing is cut from it.

Every part: its own opaque drawing is picked from the sheet (alpha 236+ component, then its soft edge), the alpha is
cleaned (the faint haze and glow below 16 goes, 236 and up is opaque, specks drop), the glow colour left in edge pixels
is replaced by the nearest opaque colour, colours are unified (navy, gold, white two-tone, skin, outline ink) and the
drawing is cut, turned and scaled onto the bind pose of prototypes/anim_004/rig_pitcher.json.
Splits (fixed in the reviews): the head into skin / features / hair / brows (+ cap) layers; the lower body into seat
and two vertical legs (hip, knee and ankle mapped onto the rig's joints); each arm into rigid upper and lower pieces
(round elbow, forearm undershirt navy to the wrist); the near arms compressed to the rig's 55 % arm share. The grey
armholes of the sleeveless torsos are filled with jersey white (their outline stays as a seam).

Output (prototypes/anim_004/skins/):
  final_atlas/atlas.png, atlas_mask.png (R main colour, G accent, B white cloth), parts/*.png (each part and mask),
              ball.png (the flying ball, same drawing as C8), process_report.json
  final_body, final_face_a, final_face_b, final_cap_a, final_glove_a, final_glove_b: part sets (atlas regions)
  final_a, final_b: loadouts (face A + glove A, face B + glove B), sharing the one atlas
Usage: python3 tools/build_anim004_final_parts.py [--preview PNG]
Deterministic: the same sources give byte-identical output.
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage, signal

import build_encore_skin as encore

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "art_source/pitcher/anim004_r1"
RIG = ROOT / "prototypes/anim_004/rig_pitcher.json"
SKINS = ROOT / "prototypes/anim_004/skins"
ATLAS_DIR = "final_atlas"
ATLAS_W = 2048

SHEETS = {
    "s01": "Pitcher_Sheet01_R1.png",
    "s02r1": "Pitcher_Sheet02_R1.png",
    "s02r2": "Pitcher_Sheet02_R2.png",
    "s03r1": "Pitcher_Sheet03_R1.png",
    "s03r2": "Pitcher_Sheet03_R2.png",
    "faceb": "Pitcher_FaceB_R1.png",
    "gloveb": "Pitcher_GloveB_R1.png",
}
# Part id -> sheet and the box holding the centre of its opaque drawing (sheet pixels x0, y0, x1, y1).
PICK = {
    "A1": ("s01", (205, 130, 460, 380)), "A2": ("s01", (462, 130, 700, 380)), "A3": ("s01", (700, 130, 936, 380)),
    "A4": ("s01", (936, 130, 1162, 380)), "A5": ("s01", (205, 437, 518, 625)), "A6": ("s01", (518, 437, 828, 625)),
    "A7": ("s01", (828, 437, 1162, 625)), "A8": ("s01", (205, 676, 522, 855)), "A9": ("s01", (522, 676, 837, 855)),
    "A10": ("s01", (837, 676, 1162, 855)),
    "B1": ("s02r2", (100, 40, 500, 450)), "B2": ("s02r2", (560, 40, 980, 450)), "B3": ("s02r2", (1080, 40, 1450, 450)),
    "B4": ("s02r1", (40, 480, 540, 1000)),
    "C1": ("s03r1", (40, 60, 360, 540)), "C2": ("s03r1", (740, 60, 1130, 540)),
    "C3": ("s03r2", (800, 100, 1030, 520)), "C4": ("s03r2", (1180, 100, 1420, 520)),
    "C5": ("s03r1", (390, 580, 660, 960)), "OPEN": ("s03r1", (740, 580, 1050, 960)),
    "C6": ("s03r1", (1090, 560, 1500, 960)), "C8": ("s03r1", (60, 640, 320, 880)),
    "FB": ("faceb", (0, 0, 1308, 1202)), "C7": ("gloveb", (0, 0, 1312, 1199)),
}
# Faint cell separators of sheet 01 (columns) that hair tips of A2 / A3 cross: painted over from both sides.
S01_SEPARATORS = [205, 206, 207, 461, 462, 518, 519, 522, 698, 699, 828, 836, 837, 936, 937]

# Unified colours (the reviews): team main navy, accent gold, white cloth lit / shade, one outline ink.
NAVY = (0x22, 0x2E, 0x4A)
GOLD = (0xFA, 0xC6, 0x42)
WHITE = (0xF4, 0xF4, 0xF8)
WHITE_SHADE = (0xCC, 0xD0, 0xE0)
INK = (0x14, 0x11, 0x18)
INK_VALUE = 0.13

PPU = 2.256          # rig art scale (px per unit) the part sheets were planned at
PPU_MAX = 2.0        # atlas resolution cap: parts drawn finer are scaled down to this (the screen needs at most ~1.7)


def load_rgba(path):
    data = np.array(Image.open(path).convert("RGBA")).astype(np.float64)
    return data[..., :3], data[..., 3] / 255.0


def hsv(rgb):
    return encore.hsv(rgb)


def rgb_hsv(c):
    h, s, v = hsv(np.array([[c]], float))
    return float(h[0, 0]), float(s[0, 0]), float(v[0, 0])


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


# ------------------------------------------------------------------------------------------------ picking, alpha
def inpaint_columns(rgb, alpha, cols, origin):
    """Sheet 01 separators: each listed column inside the crop takes the colour and alpha interpolated from the
    nearest columns either side that are not separators (so hair tips crossing a line lose it, and the line itself
    goes where nothing is drawn)."""
    x0 = origin[0]
    local = sorted({c - x0 for c in cols if 0 <= c - x0 < alpha.shape[1]})
    bad = set(local)
    for c in local:
        left = c - 1
        while left in bad:
            left -= 1
        right = c + 1
        while right in bad:
            right += 1
        if left < 0 or right >= alpha.shape[1]:
            alpha[:, c] = 0.0
            continue
        k = (c - left) / float(right - left)
        rgb[:, c] = rgb[:, left] * (1 - k) + rgb[:, right] * k
        alpha[:, c] = np.minimum(alpha[:, left], alpha[:, right])
    return len(local)


def pick(sheets, pid):
    """The part's drawing: the largest alpha-236 component centred in its box, grown by its soft edge (3 px)."""
    sheet, rect = PICK[pid]
    rgb, alpha = sheets[sheet]
    solid = alpha >= 236 / 255.0
    labels, count = ndimage.label(solid, structure=np.ones((3, 3)))
    index = range(1, count + 1)
    centres = ndimage.center_of_mass(solid, labels, index)
    sizes = ndimage.sum(solid, labels, index)
    boxes = ndimage.find_objects(labels)
    # the drawing's centre in the box, and the drawing itself inside the box give or take 24 px (not a sheet panel)
    keep = [(s, i + 1) for i, (c, s) in enumerate(zip(centres, sizes))
            if s > 2000 and rect[0] <= c[1] < rect[2] and rect[1] <= c[0] < rect[3]
            and boxes[i][1].start >= rect[0] - 24 and boxes[i][1].stop <= rect[2] + 24
            and boxes[i][0].start >= rect[1] - 24 and boxes[i][0].stop <= rect[3] + 24]
    if not keep:
        raise SystemExit(f"{pid}: no drawing in {rect}")
    keep.sort(reverse=True)
    mask = labels == keep[0][1]
    mask = ndimage.binary_fill_holes(mask)
    mask = ndimage.binary_dilation(mask, iterations=3)
    ys, xs = np.nonzero(mask)
    pad = 8
    y0, y1 = max(0, ys.min() - pad), min(alpha.shape[0], ys.max() + pad + 1)
    x0, x1 = max(0, xs.min() - pad), min(alpha.shape[1], xs.max() + pad + 1)
    raw = alpha[y0:y1, x0:x1] * mask[y0:y1, x0:x1]
    crop_rgb = rgb[y0:y1, x0:x1].copy()
    info = {"sheet": SHEETS[sheet], "sheet_box": [int(x0), int(y0), int(x1), int(y1)]}
    if sheet == "s01":
        info["separator_columns_inpainted"] = inpaint_columns(crop_rgb, raw, S01_SEPARATORS, (x0, y0))
    return crop_rgb, raw, info


def clean_alpha(raw):
    """Haze and glow under 16 go, 236 and up is opaque, specks and pinholes are dropped."""
    counts = {"haze_1_15": int(((raw > 0) & (raw < 16 / 255.0)).sum()),
              "soft_16_235": int(((raw >= 16 / 255.0) & (raw < 236 / 255.0)).sum())}
    alpha = encore.matte(raw * 255.0, 16, 236)
    solid = alpha > 0.5
    labels, count = ndimage.label(solid)
    if count > 1:
        sizes = ndimage.sum(solid, labels, range(1, count + 1))
        main = int(np.argmax(sizes)) + 1
        small = np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s < 0.01 * sizes.max()])
        alpha[ndimage.binary_dilation(small, iterations=2) & (labels != main)] = 0.0
    holes = ndimage.binary_fill_holes(alpha > 0.5) & ~(alpha > 0.5)
    labels, count = ndimage.label(holes)
    if count:
        sizes = ndimage.sum(holes, labels, range(1, count + 1))
        alpha[np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s < 30])] = 1.0
    counts["dropped_pixels"] = int(((raw >= 16 / 255.0) & (alpha <= 0.0)).sum())
    return alpha, counts


def decontaminate(rgb, alpha):
    """Edge pixels take the nearest opaque colour: the glow painted under the soft edge goes."""
    return encore.bleed(rgb, alpha, steps=8)


# ------------------------------------------------------------------------------------------------ colour
def classes(rgb):
    hue, sat, val = hsv(rgb)
    return {
        "ink": val < INK_VALUE,
        "gold": (hue >= 24) & (hue <= 56) & (sat >= 0.5) & (val >= 0.55),
        "skin": (hue >= 4) & (hue <= 40) & (sat >= 0.07) & (sat <= 0.5) & (val >= 0.7),
        "white": (sat < 0.2) & (val >= 0.6),
        "navy": (hue >= 200) & (hue <= 320) & (sat >= 0.1) & (val >= 0.1) & (val < 0.62),
        "brown": ((hue <= 40) | (hue >= 340)) & (sat >= 0.25) & (val >= INK_VALUE) & (val < 0.72),
        "dark": (val >= INK_VALUE) & (val < 0.5) & (sat < 0.45),
        "red": ((hue <= 12) | (hue >= 340)) & (sat >= 0.45) & (val >= 0.45),
    }


def labels_of(rgb, alpha, order):
    """Exclusive material labels in priority order (index into order, -1 none)."""
    cls = classes(rgb)
    out = np.full(alpha.shape, -1)
    taken = alpha < 0.5
    for i, name in enumerate(order):
        hit = cls[name] & ~taken
        out[hit] = i
        taken |= hit
    return out


def stats(rgb, mask):
    hue, sat, val = hsv(rgb[mask])
    angle = np.deg2rad(hue)
    mean_h = math.degrees(math.atan2(np.mean(np.sin(angle) * sat), np.mean(np.cos(angle) * sat))) % 360.0
    return mean_h, float(np.median(sat)), float(np.median(val))


def unify(rgb, alpha, order, report, skin_target=None):
    """Each material of `order` moves onto its unified colour (shading kept); the change is feathered across
    material borders. navy / gold / skin: hue shifted, saturation and value scaled so the median lands on the target.
    white: a two-tone map (lit and shade levels of this part onto WHITE / WHITE_SHADE). ink: always unified."""
    lab = labels_of(rgb, alpha, order)
    hue, sat, val = hsv(rgb)
    total = np.zeros(alpha.shape)
    acc = np.zeros(rgb.shape)
    shifts = {}
    targets = {"navy": rgb_hsv(NAVY), "gold": rgb_hsv(GOLD)}
    if skin_target is not None:
        targets["skin"] = skin_target
    for i, name in enumerate(order):
        mask = lab == i
        if mask.sum() < 30 or (name not in targets and name != "white"):
            continue
        h, s, v = stats(rgb, mask)
        if name == "white":
            lit = float(np.percentile(val[mask], 85))
            shade = float(np.percentile(val[mask], 12))
            if lit - shade < 0.04:
                shade = lit - 0.04
            t = (val - shade) / (lit - shade)
            lo = np.array(WHITE_SHADE, float)
            hi = np.array(WHITE, float)
            mapped = lo[None, None] + (hi - lo)[None, None] * np.clip(t, 0, 1)[..., None]
            deeper = np.clip(val / max(shade, 1e-3), 0, 1)[..., None]
            shifted = np.where((t < 0)[..., None], lo[None, None] * deeper, mapped)
            shifts[name] = {"pixels": int(mask.sum()), "lit_value": round(lit, 3), "shade_value": round(shade, 3)}
        else:
            th, ts, tv = targets[name]
            dh = ((th - h + 180.0) % 360.0) - 180.0
            ks = float(np.clip(ts / max(s, 1e-3), 0.4, 2.5))
            kv = float(np.clip(tv / max(v, 1e-3), 0.5, 2.0))
            shifted = hsv_to_rgb(hue + dh, np.clip(sat * ks, 0, 1), np.clip(val * kv, 0, 1))
            shifts[name] = {"pixels": int(mask.sum()), "hue_shift": round(dh, 1), "sat_scale": round(ks, 3),
                            "val_scale": round(kv, 3), "from_hsv": [round(h, 1), round(s, 3), round(v, 3)],
                            "to_hsv": [round(th, 1), round(ts, 3), round(tv, 3)]}
        weight = ndimage.gaussian_filter(mask.astype(float), 1.0)
        acc += shifted * weight[..., None]
        total += weight
    blend = np.clip(total, 0, 1)[..., None]
    out = np.where(total[..., None] > 1e-6, acc / np.maximum(total[..., None], 1e-6), rgb) * blend + rgb * (1 - blend)
    # Outline ink: every near-black pixel takes the one ink colour (anti-aliased toward it).
    _, _, v2 = hsv(out)
    w = np.clip((INK_VALUE - v2) / 0.06, 0, 1)[..., None]
    out = out * (1 - w) + np.array(INK, float)[None, None] * w
    shifts["ink_pixels"] = int((w[..., 0] > 0.5).sum())
    report["colour"] = shifts
    return out.clip(0, 255)


def recolour_to(rgb, mask, target):
    """Pixels of `mask` take the target colour with their own shading (value relative to the region's median)."""
    _, _, val = hsv(rgb)
    th, ts, tv = rgb_hsv(target)
    med = float(np.median(val[mask])) if mask.any() else 1.0
    shaded = hsv_to_rgb(np.full(val.shape, th), np.full(val.shape, ts), np.clip(val / med * tv, 0, 1))
    out = rgb.copy()
    out[mask] = shaded[mask]
    return out


# ------------------------------------------------------------------------------------------------ geometry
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


def affine(sx, sy, src, dst, rot=0.0):
    """Matrix: scale (sx, sy) in the source frame, then rotate `rot` degrees, source point src landing on dst."""
    c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    a = np.array([[c * sx, -s * sy], [s * sx, c * sy]])
    t = np.asarray(dst, float) - a @ np.asarray(src, float)
    return np.hstack([a, t[:, None]])


def apply(m, p):
    return np.asarray(m, float)[:, :2] @ np.asarray(p, float) + np.asarray(m, float)[:, 2]


def fit_canvas(rgb, alpha, matrix, pad=6):
    """Warp onto a canvas just holding the result; returns colour, alpha and the canvas offset (output pixels)."""
    h, w = alpha.shape
    corners = np.array([[0, 0], [w, 0], [0, h], [w, h]], float)
    pts = np.array([apply(matrix, c) for c in corners])
    lo = np.floor(pts.min(0)) - pad
    hi = np.ceil(pts.max(0)) + pad
    m = np.asarray(matrix, float).copy()
    m[:, 2] -= lo
    c, a = warp(rgb, alpha, m, hi - lo)
    return c, a, lo


def crop(rgb, alpha, pad=3):
    ys, xs = np.nonzero(alpha > 0.004)
    y0, y1 = max(0, ys.min() - pad), min(alpha.shape[0], ys.max() + pad + 1)
    x0, x1 = max(0, xs.min() - pad), min(alpha.shape[1], xs.max() + pad + 1)
    return rgb[y0:y1, x0:x1], alpha[y0:y1, x0:x1], np.array([x0, y0], float)


def register(src, tgt, scales, window=None):
    """Best uniform scale and shift placing mask `src` on mask `tgt` (IoU at quarter resolution, only inside the
    target `window`). Returns scale, shift (target pixels of source pixel 0, 0) and the IoU."""
    q = 4
    t = tgt[::q, ::q].astype(float)
    win = np.ones_like(t) if window is None else window[::q, ::q].astype(float)
    t = t * win
    best = (0.0, None, None)
    for s in scales:
        h, w = src.shape
        small = np.array(Image.fromarray((src * 255).astype(np.uint8)).resize(
            (max(1, round(w * s / q)), max(1, round(h * s / q))), Image.BILINEAR)) / 255.0 > 0.5
        sm = small.astype(float)[::-1, ::-1]
        overlap = signal.fftconvolve(t, sm, mode="full")
        inside = signal.fftconvolve(win, sm, mode="full")
        iou = overlap / np.maximum(inside + t.sum() - overlap, 1.0)
        k = np.unravel_index(np.argmax(iou), iou.shape)
        if iou[k] > best[0]:
            dy, dx = k[0] - (sm.shape[0] - 1), k[1] - (sm.shape[1] - 1)
            best = (float(iou[k]), float(s), np.array([dx * q, dy * q], float))
    return best[1], best[2], best[0]


def paste(canvas_shape, rgb, alpha, offset):
    """A part pasted onto a larger canvas at an integer offset (colour, alpha)."""
    c = np.zeros(canvas_shape + (3,))
    a = np.zeros(canvas_shape)
    x0, y0 = int(round(offset[0])), int(round(offset[1]))
    h, w = alpha.shape
    ys, xs = slice(max(0, y0), min(canvas_shape[0], y0 + h)), slice(max(0, x0), min(canvas_shape[1], x0 + w))
    sy, sx = slice(ys.start - y0, ys.stop - y0), slice(xs.start - x0, xs.stop - x0)
    c[ys, xs] = rgb[sy, sx]
    a[ys, xs] = alpha[sy, sx]
    return c, a


def mask_of(rgb, alpha, materials):
    """Team-colour mask: R main (navy), G accent (gold), B white cloth; only the materials the part lists."""
    lab = labels_of(rgb, alpha, ["ink"] + materials)
    out = np.zeros(rgb.shape)
    for channel, name in ((0, "navy"), (1, "gold"), (2, "white")):
        if name in materials:
            hit = lab == materials.index(name) + 1
            # Soft: the ink-adjacent anti-aliased edge keeps its share of the colour.
            out[..., channel] = np.where(hit, 255.0, 0.0)
    return out * (alpha[..., None] > 0.5)


def boundary_band(alpha, width):
    """Pixels of the drawing within `width` px of its outer silhouette edge."""
    solid = ndimage.binary_fill_holes(alpha > 0.5)
    return solid & ~ndimage.binary_erosion(solid, iterations=width)


def landmarks(mask):
    """Chin (lowest row), ear span (left / right extremes over the lower 60 %) and centre of a head mask."""
    ys, xs = np.nonzero(mask)
    top, bottom = ys.min(), ys.max()
    rows = mask[int(top + 0.4 * (bottom - top)):bottom + 1]
    cols = np.nonzero(rows.any(0))[0]
    return {"chin": float(bottom), "left": float(cols.min()), "right": float(cols.max()),
            "cx": float((cols.min() + cols.max()) / 2.0), "top": float(top)}


def keep_component(alpha, point):
    """The connected piece of a drawing holding `point` (or the largest), with its soft edge; the rest goes."""
    solid = alpha > 0.5
    labels, count = ndimage.label(solid)
    if count <= 1:
        return alpha
    x, y = int(round(point[0])), int(round(point[1]))
    pick = labels[y, x] if 0 <= y < alpha.shape[0] and 0 <= x < alpha.shape[1] else 0
    if pick == 0:
        pick = int(np.argmax(ndimage.sum(solid, labels, range(1, count + 1)))) + 1
    keep = ndimage.binary_dilation(labels == pick, iterations=2)
    return alpha * keep


def drop_specks(alpha, share=0.02):
    """Loose bits under `share` of the largest piece go (hair tips cut off by the cap clip)."""
    solid = alpha > 0.5
    labels, count = ndimage.label(solid)
    if count <= 1:
        return alpha, 0
    sizes = ndimage.sum(solid, labels, range(1, count + 1))
    small = np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s < share * sizes.max()])
    grown = ndimage.binary_dilation(small, iterations=2) & ~np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s >= share * sizes.max()])
    out = alpha.copy()
    out[grown] = 0.0
    return out, int(small.sum())


# ------------------------------------------------------------------------------------------------ the builder
class Builder:
    def __init__(self):
        self.rig = json.loads(RIG.read_text())
        self.bones = {b[0]: b for b in self.rig["bones"]}
        self.sheets = {k: load_rgba(SRC / v) for k, v in SHEETS.items()}
        self.parts = {}     # name -> {"rgb", "alpha", "entry", "materials", "set"}
        self.report = {"sources": SHEETS, "targets": {"navy": "#%02X%02X%02X" % NAVY, "gold": "#%02X%02X%02X" % GOLD,
                       "white": "#%02X%02X%02X" % WHITE, "white_shade": "#%02X%02X%02X" % WHITE_SHADE,
                       "ink": "#%02X%02X%02X" % INK}, "parts": {}}
        self.skin_target = None
        self.extra = {}

    # -- sources -----------------------------------------------------------------------------------------
    def source(self, pid, materials, mirror=False):
        rgb, raw, info = pick(self.sheets, pid)
        alpha, counts = clean_alpha(raw)
        rgb = decontaminate(rgb, alpha)
        if mirror:
            rgb, alpha = rgb[:, ::-1].copy(), alpha[:, ::-1].copy()
            info["mirrored"] = True
        rep = dict(info, alpha=counts)
        rgb = unify(rgb, alpha, materials, rep, self.skin_target)
        self.report["parts"][pid] = rep
        return rgb, alpha, rep

    def add(self, name, part_set, rgb, alpha, units, ppu, entry, materials=(), pid=None):
        """Places a drawing: `units` maps its pixels to rig units (2x3); it is resampled at `ppu` px per unit and
        cropped; entry gets anchor_px [0, 0] at the crop's corner in rig units."""
        m = np.asarray(units, float) * ppu
        c, a, lo = fit_canvas(rgb, alpha, m)
        c, a, off = crop(c, a)
        # Resampling leaves faint specks off thin tips (hair strands): alpha under 16 not right on the drawing goes.
        a = np.where((a < 16 / 255.0) & ~ndimage.binary_dilation(a >= 0.5, iterations=2), 0.0, a)
        if not name.startswith("brows"):
            # Half-opaque gaps well inside the drawing (between glove web straps, along new cut lines) go opaque;
            # the brows are a soft darkness matte on purpose.
            inner = ndimage.binary_erosion(a > 0, iterations=4)
            a = np.where(inner & (a < 1.0), 1.0, a)
        corner = (lo + off) / ppu
        e = {"anchor_px": [0, 0], "anchor_unit": [round(float(corner[0]), 3), round(float(corner[1]), 3)],
             "px_per_unit": round(float(ppu), 4)}
        e.update(entry)
        e["size"] = [int(a.shape[1]), int(a.shape[0])]
        self.parts[part_set + "/" + name] = {"rgb": c, "alpha": a, "entry": e, "materials": list(materials),
                                             "set": part_set, "name": name}
        if pid:
            self.report["parts"].setdefault(pid, {}).setdefault("outputs", []).append(name)
        return corner

    def unit_point(self, key, px):
        """Rig units of a pixel of an added part (key: set/name)."""
        e = self.parts[key]["entry"]
        return [e["anchor_unit"][0] + px[0] / e["px_per_unit"], e["anchor_unit"][1] + px[1] / e["px_per_unit"]]

    # -- heads ---------------------------------------------------------------------------------------------
    def split_head(self, rgb, alpha, hair_class):
        """Hair and skin of a head drawing. Hair: the largest region of the hair colour, its strand lines and its
        outline (ink nearer the hair than the skin, biased to the hair, so the fringe edge line stays on the hair).
        Skin: the rest of the silhouette; under the hair it is filled with the skin colour, and pulled in from the
        silhouette edge where the hair forms it (no skin rim around the hair)."""
        cls = classes(rgb)
        solid = alpha > 0.5
        hair = cls[hair_class] & solid
        labels, count = ndimage.label(hair)
        if count > 1:
            sizes = ndimage.sum(hair, labels, range(1, count + 1))
            big = [i + 1 for i, s in enumerate(sizes) if s >= 0.05 * sizes.max()]
            hair = np.isin(labels, big)
        skin = cls["skin"] & solid & ~hair
        d_h = ndimage.distance_transform_edt(~hair)
        d_s = ndimage.distance_transform_edt(~skin)
        other = solid & ~hair & ~skin
        hair_all = hair | (other & (d_h <= d_s + 1.5))
        # soft edge pixels (alpha < 0.5) go with the nearer of the two
        soft = (alpha > 0) & ~solid
        hair_all |= soft & (ndimage.distance_transform_edt(~hair_all) <= ndimage.distance_transform_edt(~(solid & ~hair_all)))
        hair_all = ndimage.binary_closing(hair_all, iterations=1) & (alpha > 0)
        skin_med = np.median(rgb[skin], axis=0)
        skin_rgb = rgb.copy()
        # under the hair: plain skin (the hair's own lines and the fringe edge stay on the hair layer only)
        under = hair_all | (cls["ink"] & ndimage.binary_dilation(hair_all, iterations=3)) | \
            (~skin & ndimage.binary_dilation(hair_all, iterations=2))
        skin_rgb[under] = skin_med
        filled = ndimage.binary_fill_holes(alpha > 0.5)
        rim = (filled & ~ndimage.binary_erosion(filled, iterations=6)) & ndimage.binary_dilation(hair_all, iterations=6)
        skin_alpha = np.where(under, 1.0, alpha) * filled
        skin_alpha[rim & under] = 0.0
        return {"hair_rgb": rgb, "hair_alpha": alpha * hair_all, "skin_rgb": skin_rgb, "skin_alpha": skin_alpha,
                "hair_mask": hair_all, "skin_mask": skin, "skin_median": skin_med}

    # Horizontal span (share of the face width either side of its centre) where face marks are kept: the ears
    # (one on each side in front, the right one in 3/4 and side views) hold lines that are not features.
    FEATURE_SPAN = {"A8": (-0.3, 0.3), "A9": (-0.45, 0.28), "A10": (-0.5, 0.15), "FB": (-0.3, 0.3)}

    def features(self, rgb, alpha, hair_mask=None, span_rule=(-0.3, 0.3)):
        """Eyes, nose, mouth and brows of a face drawing: the non-skin marks inside the face, off the outline and
        the ears. Brows: marks with no eye white whose centre is above the eyes. Returns (features, brows) masks."""
        cls = classes(rgb)
        solid = alpha > 0.5
        filled = ndimage.binary_fill_holes(solid)
        if hair_mask is not None:
            # a drawing with its hair: only the face below the hair counts (its outline and the fringe edge are not
            # features)
            filled = ndimage.binary_fill_holes(ndimage.binary_opening(filled & ~hair_mask, iterations=2))
            labels0, n0 = ndimage.label(filled)
            if n0 > 1:
                filled = labels0 == int(np.argmax(ndimage.sum(filled, labels0, range(1, n0 + 1)))) + 1
        # the outline is drawn about 3 % of the face width thick: that much (at least 7 px) is the rim, not marks
        fx = np.nonzero(filled.any(0))[0]
        rim = max(7, int(round(0.03 * (fx.max() - fx.min()))))
        inner = ndimage.binary_erosion(filled, iterations=rim)
        marks = solid & ~cls["skin"] & inner
        if hair_mask is not None:
            marks &= ~ndimage.binary_dilation(hair_mask, iterations=2)
        labels, count = ndimage.label(marks, structure=np.ones((3, 3)))
        edge = inner & ~ndimage.binary_erosion(filled, iterations=rim + max(4, rim // 2))
        ys, xs = np.nonzero(filled)
        cx = (xs.min() + xs.max()) / 2.0
        span = xs.max() - xs.min()
        comps = []
        for i in range(1, count + 1):
            m = labels == i
            n = int(m.sum())
            if n < 12 * (rim / 7.0) ** 2:
                continue
            yy, xx = np.nonzero(m)
            c = (float(yy.mean()), float(xx.mean()))
            if not span_rule[0] * span <= c[1] - cx <= span_rule[1] * span:
                continue  # ear lines
            if (m & edge).sum() > 0.4 * n:
                continue  # outline pieces
            comps.append({"mask": m, "centre": c, "n": n, "white": int((m & cls["white"]).sum()),
                          "top": int(yy.min()), "bottom": int(yy.max())})
        for k, c in enumerate(comps):
            c["id"] = k
        eyes = [c for c in comps if c["white"] > 0.08 * c["n"] and c["n"] > 80 * (rim / 7.0) ** 2]
        eye_ids = {c["id"] for c in eyes}
        eye_top = min(c["top"] for c in eyes) if eyes else 1e9
        eye_mid = float(np.mean([c["centre"][0] for c in eyes])) if eyes else 1e9
        feats = np.zeros(alpha.shape, bool)
        brows = np.zeros(alpha.shape, bool)
        for c in comps:
            if c["id"] not in eye_ids and c["centre"][0] < eye_top + 0.15 * (eye_mid - eye_top) and c["white"] < 0.05 * c["n"]:
                brows |= c["mask"]
            else:
                feats |= c["mask"]
        # the anti-aliased rim of each mark (it blends into the same skin underneath)
        grow = lambda m: ndimage.binary_dilation(m, iterations=2) & solid & ~cls["skin"] | m
        feats = (ndimage.binary_dilation(feats, iterations=1) & solid) | grow(feats)
        brows = (ndimage.binary_dilation(brows, iterations=1) & solid) | grow(brows)
        feats &= ~brows
        # the brows draw over the hair: a darkness matte of the brow line in its own dark colour (no skin rim)
        _, _, val = hsv(rgb)
        core = brows & (val < 0.45)
        brow_rgb = np.median(rgb[core], axis=0) if core.any() else np.array(INK, float)
        light = float(np.median(val[ndimage.binary_dilation(brows, iterations=4) & cls["skin"]])) \
            if (ndimage.binary_dilation(brows, iterations=4) & cls["skin"]).any() else 0.9
        dark = float(np.percentile(val[brows], 10)) if brows.any() else 0.1
        brow_alpha = np.clip((light - val) / max(0.05, light - dark), 0, 1) * brows
        return feats, brow_alpha, brow_rgb, {"marks": len(comps), "eyes": len(eyes),
                              "brow_marks": int(sum(1 for c in comps if (c["mask"] & brows).any()))}

    # Head geometry (rig units, from the Step 00 design front view scaled to the rig's 455-unit height).
    HEAD_W = 191.0      # head width with hair
    CHIN_Y = -268.0     # chin, a little below the neck joint (it overlaps the collar)
    CAP_TOP = -455.0
    HEAD_Z = {"skin": 6, "features": 7, "hair": 8, "brows": 9, "cap": 11}
    VIEWS = {"front": ("A1", "A8", "A5"), "front34": ("A2", "A9", "A6"), "side": ("A3", "A10", "A7")}

    def head_entry(self, layer, slots, bones=("head",), fill=False):
        e = {"bones": list(bones), "kind": "mesh", "cell": 12.0, "slot_set": "head", "slots": list(slots),
             "z": self.HEAD_Z[layer], "layer": self.HEAD_Z[layer]}
        if fill:
            e["fill"] = True
        return e

    def register_face(self, face_mask, head_face, scale_guess):
        """Places a face drawing's silhouette (features sheet) on the head's face region below the hair: IoU fit over
        the lower part of the head (cheeks, ears, chin), scale searched around the ear-span estimate."""
        ys = np.nonzero(head_face.any(1))[0]
        window = np.zeros(head_face.shape, bool)
        window[int(ys.max() - 0.5 * (ys.max() - ys.min())):] = True
        scales = np.arange(scale_guess * 0.9, scale_guess * 1.1, 0.01)
        return register(face_mask.astype(float), head_face, scales, window)

    def faces_a(self):
        materials = ["skin", "brown"]
        rgb1, a1, rep1 = self.source("A1", [])
        split = self.split_head(rgb1, a1, "brown")
        self.skin_target = stats(rgb1, split["skin_mask"])
        self.report["skin_target_hsv"] = [round(v, 3) for v in self.skin_target]
        filled1 = ndimage.binary_fill_holes(a1 > 0.5)
        cols = np.nonzero(filled1.any(0))[0]
        s = self.HEAD_W / float(cols.max() - cols.min())
        self.head_scale = s           # units per sheet-01 pixel
        ppu = min(1.0 / s, PPU_MAX)
        self.face_ppu = ppu
        first = None
        for view, (hid, fid, cid) in self.VIEWS.items():
            if hid == "A1":
                rgb, alpha, sp = rgb1, a1, split
            else:
                rgb, alpha, _ = self.source(hid, [])
                sp = self.split_head(rgb, alpha, "brown")
            lm = landmarks(ndimage.binary_fill_holes(alpha > 0.5))
            ys = np.nonzero((alpha > 0.5).any(1))[0]
            chin = float(ys.max())
            # x: the front head centred on the spine; the turned heads keep the skull's back edge where the front
            # head's is, less the turn (as drawn on the sheet, the face side reaches further left)
            cx = lm["cx"] if view == "front" else (lm["right"] - 0.5 * (cols.max() - cols.min()))
            units = affine(s, s, [cx, chin], [0.0, self.CHIN_Y])
            head_face = ndimage.binary_fill_holes(alpha > 0.5) & ~sp["hair_mask"]
            if view == "front":
                hl0 = landmarks(head_face)
                self.face_a_ear_span = (hl0["right"] - hl0["left"]) * s
            # features: the face drawing fitted onto this head
            frgb, falpha, frep = self.source(fid, ["skin"])
            fmask = ndimage.binary_fill_holes(falpha > 0.5)
            flm = landmarks(fmask)
            hl = landmarks(head_face)
            guess = (hl["right"] - hl["left"]) / max(1.0, flm["right"] - flm["left"])
            fs, shift, iou = self.register_face(fmask, head_face, guess)
            frep.update({"fit_scale": round(fs, 3), "fit_iou": round(iou, 3), "fit_to": hid + " face below the hair"})
            f_units = np.asarray(units) @ np.vstack([affine(fs, fs, [0, 0], shift), [0, 0, 1]])
            feats, brows, brow_rgb, info = self.features(frgb, falpha, span_rule=self.FEATURE_SPAN[fid])
            frep["features"] = info
            if not brows.any():
                raise SystemExit("%s: no brows found %s" % (fid, info))
            slots = [view]
            self.add("skin_" + view, "final_face_a", sp["skin_rgb"], sp["skin_alpha"], units, ppu,
                     self.head_entry("skin", slots, fill=True), ["skin"], hid)
            self.add("features_" + view, "final_face_a", frgb, falpha * feats, f_units, ppu,
                     self.head_entry("features", slots), [], fid)
            self.add("hair_" + view, "final_face_a", sp["hair_rgb"], sp["hair_alpha"], units, ppu,
                     self.head_entry("hair", slots), [], hid)
            self.add("brows_" + view, "final_face_a", np.broadcast_to(brow_rgb, frgb.shape).copy(), falpha * brows, f_units, ppu,
                     self.head_entry("brows", slots), [], fid)
            # cap: same sheet scale; its top on the rig's cap top, centred (front) or its back edge over the skull's
            crgb, calpha, crep = self.source(cid, ["navy", "gold"])
            clm = landmarks(calpha > 0.5)
            cys = np.nonzero((calpha > 0.5).any(1))[0]
            head_back = apply(units, [lm["right"], 0])[0]
            if view == "front":
                c_units = affine(s, s, [clm["cx"], cys.min()], [0.0, self.CAP_TOP])
            else:
                c_cols = np.nonzero((calpha > 0.5).any(0))[0]
                c_units = affine(s, s, [c_cols.max(), cys.min()], [head_back + 6.0, self.CAP_TOP])
            self.add("cap_" + view, "final_cap_a", crgb, calpha, c_units, ppu,
                     self.head_entry("cap", slots), ["navy", "gold"], cid)
            self.report["parts"][hid]["hair_above_cap_cleared_px"] = self.clip_under_cap(
                "final_face_a/hair_" + view, "final_cap_a/cap_" + view)
            self.clip_under_cap("final_face_a/skin_" + view, "final_cap_a/cap_" + view, margin=10.0)
            self.report["parts"][hid]["placement"] = {"units_per_px": round(s, 4), "ppu": round(ppu, 4),
                                                      "chin_y": self.CHIN_Y}
        # nape hair: behind the head on the hair springs, its top at ear level
        rgb4, a4, _ = self.source("A4", [])
        lm4 = landmarks(a4 > 0.5)
        units4 = affine(s, s, [lm4["cx"], lm4["top"]], [0.0, -322.0])
        self.add("hair_back", "final_face_a", rgb4, a4, units4, ppu,
                 {"bones": ["head", "hair_1", "hair_2"], "kind": "mesh", "cell": 10.0, "layer": -7, "z": -7}, [], "A4")

    def clip_under_cap(self, hair_key, cap_key, margin=7.0):
        """Hair poking out above the cap's top edge goes: per column (rig units) everything higher than the cap's
        top profile plus `margin` (inside the cap) is cleared; columns the cap does not reach keep their hair."""
        cap = self.parts[cap_key]
        ce = cap["entry"]
        cpp = ce["px_per_unit"]
        cmask = cap["alpha"] > 0.5
        hair = self.parts[hair_key]
        he = hair["entry"]
        hpp = he["px_per_unit"]
        h, w = hair["alpha"].shape
        cleared = 0
        for x in range(w):
            ux = he["anchor_unit"][0] + (x + 0.5) / hpp
            cx = int((ux - ce["anchor_unit"][0]) * cpp)
            if not 0 <= cx < cmask.shape[1] or not cmask[:, cx].any():
                continue
            top = ce["anchor_unit"][1] + np.nonzero(cmask[:, cx])[0].min() / cpp + margin
            y_cut = int(math.floor((top - he["anchor_unit"][1]) * hpp))
            if y_cut > 0:
                cleared += int((hair["alpha"][:min(y_cut, h), x] > 0.5).sum())
                hair["alpha"][:min(y_cut, h), x] = 0.0
        hair["alpha"], specks = drop_specks(hair["alpha"])
        return cleared + specks

    def face_b(self):
        rgb, alpha, rep = self.source("FB", ["skin"])
        sp = self.split_head(rgb, alpha, "dark")
        face = ndimage.binary_fill_holes(alpha > 0.5) & ~sp["hair_mask"]
        lm = landmarks(face)
        ys = np.nonzero((alpha > 0.5).any(1))[0]
        # scaled to face A by the ears and placed by the chin
        span_a = self.face_a_ear_span
        s = span_a / (lm["right"] - lm["left"])
        units = affine(s, s, [lm["cx"], float(ys.max())], [0.0, self.CHIN_Y])
        ppu = self.face_ppu         # the same texture density as face A (a swap keeps the same sharpness)
        feats, brows, brow_rgb, info = self.features(rgb, alpha, sp["hair_mask"], self.FEATURE_SPAN["FB"])
        rep.update({"features": info, "units_per_px": round(s, 4), "ppu": round(ppu, 4),
                    "fit_to": "face A ear span %.1f units, chin %.0f" % (span_a, self.CHIN_Y)})
        slots = ["front", "front34", "side"]
        # the skin layer without the marks (they are their own layers above the hair or under it)
        marks = ndimage.binary_dilation(feats | (brows > 0.05), iterations=2) & ~sp["hair_mask"]
        sp["skin_rgb"][marks] = sp["skin_median"]
        self.add("skin_front", "final_face_b", sp["skin_rgb"], sp["skin_alpha"], units, ppu,
                 self.head_entry("skin", slots, fill=True), ["skin"], "FB")
        self.add("features_front", "final_face_b", rgb, alpha * feats, units, ppu, self.head_entry("features", slots), [], "FB")
        self.add("hair_front", "final_face_b", sp["hair_rgb"], sp["hair_alpha"], units, ppu, self.head_entry("hair", slots), [], "FB")
        cleared = self.clip_under_cap("final_face_b/hair_front", "final_cap_a/cap_front")
        self.clip_under_cap("final_face_b/skin_front", "final_cap_a/cap_front", margin=10.0)
        rep["hair_above_cap_cleared_px"] = cleared
        self.add("brows_front", "final_face_b", np.broadcast_to(brow_rgb, rgb.shape).copy(), alpha * brows, units, ppu, self.head_entry("brows", slots), [], "FB")

    # -- body -------------------------------------------------------------------------------------------------
    BODY_K = 0.34           # rig units per sheet-02 pixel across (the torso's armhole centres land on the shoulders)
    LEG_KY = 0.395          # rig units per sheet-02 pixel down the legs (waist -164 to sole 0)
    BELT_Y = -164.0
    TORSO_Z = {"front": 0, "front34": 0, "side": 0}
    ARMHOLE_FILL = 0.45     # share of the lit white in the armhole fill (the rest is the shade)

    def bone(self, name):
        b = self.bones[name]
        return np.array(b[2], float), np.array(b[3], float)

    def fill_armholes(self, rgb, alpha, rep):
        """The grey armholes of the sleeveless torsos take the jersey white (between lit and shade); their outline stays
        as the sleeve seam."""
        hue, sat, val = hsv(rgb)
        grey = (alpha > 0.5) & (sat < 0.2) & (val >= 0.2) & (val < 0.52)
        labels, count = ndimage.label(grey)
        sizes = ndimage.sum(grey, labels, range(1, count + 1)) if count else []
        holes = np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s > 300])
        holes = ndimage.binary_dilation(holes, iterations=1) & (alpha > 0.5) & ~classes(rgb)["ink"]
        fill = np.array(WHITE, float) * self.ARMHOLE_FILL + np.array(WHITE_SHADE, float) * (1 - self.ARMHOLE_FILL)
        out = rgb.copy()
        # a soft shade toward the seam so the fill reads as cloth, not a flat patch
        d = ndimage.distance_transform_edt(holes)
        k = np.clip(d / 10.0, 0, 1)[..., None]
        out[holes] = (np.array(WHITE_SHADE, float) * (1 - k) + fill * k)[holes]
        rep["armhole_filled_px"] = int(holes.sum())
        return out

    def torsos(self):
        mats = ["navy", "gold", "white"]
        for view, pid in (("front", "B1"), ("front34", "B2"), ("side", "B3")):
            rgb, alpha, rep = self.source(pid, mats)
            rgb = self.fill_armholes(rgb, alpha, rep)
            # The undershirt seen in the armholes (the side view's shoulder oval is drawn greyer than the collar
            # and belt): every navy pixel takes the target with its own shading, one navy for the whole torso.
            navy = labels_of(rgb, alpha, ["ink"] + mats) == 1
            rgb = recolour_to(rgb, navy, NAVY)
            solid = alpha > 0.5
            ys = np.nonzero(solid.any(1))[0]
            bottom = float(ys.max())
            belt_row = solid[int(bottom - 20)]
            xs = np.nonzero(belt_row)[0]
            cx = (xs.min() + xs.max()) / 2.0
            k = self.BODY_K
            units = affine(k, k, [cx, bottom], [0.0, self.BELT_Y])
            rep.update({"units_per_px": k, "belt_bottom": self.BELT_Y, "centre_px": [round(cx, 1), bottom]})
            self.add("torso_" + view, "final_body", rgb, alpha, units, PPU_MAX,
                     {"bones": ["pelvis", "chest"], "kind": "twist", "cell": 12.0, "layer": 0, "slot_set": "torso",
                      "slots": [view], "fill": True}, mats, pid)

    SHOE_TOP_Y = -45.0      # rig y of the sock / cleat line on the legs (B4 drawn), just above the ankle

    def legs(self):
        mats = ["navy", "gold", "white"]
        rgb, alpha, rep = self.source("B4", mats)
        solid = alpha > 0.5
        ys = np.nonzero(solid.any(1))[0]
        waist, sole = float(ys.min()), float(ys.max())
        ky = (0.0 - self.BELT_Y) / (sole - waist)
        kx = self.BODY_K
        # the crotch: the highest row where the two legs part (a gap in the middle third)
        h, w = solid.shape
        mid = slice(int(w * 0.35), int(w * 0.65))
        crotch_y = None
        for y in range(int(waist + 20), int(sole)):
            row = solid[y, mid]
            if not row.all():
                crotch_y = y
                break
        gap = np.nonzero(~solid[crotch_y + 6, mid])[0]
        crotch_x = int(w * 0.35) + float(gap.mean())
        rep.update({"waist_px": waist, "sole_px": sole, "crotch_px": [round(crotch_x, 1), crotch_y],
                    "units_per_px": [kx, round(ky, 4)]})
        hip_y_px = waist + (-150.0 - self.BELT_Y) / ky
        # Cleats are not team cloth: the socks above them take the navy target by themselves (the shoes' dark grey
        # would pull a shared shift off), and the cleat rows get no team mask (no_team_below, rig units).
        shoe_px = waist + (self.SHOE_TOP_Y - self.BELT_Y) / ky
        socks = (labels_of(rgb, alpha, ["ink"] + mats) == 1) & (np.arange(h)[:, None] < shoe_px)
        rgb = recolour_to(rgb, socks, NAVY)
        rep["socks_recoloured_px"] = int(socks.sum())
        rig_hips = {"r": self.bone("leg_upper_r")[0], "l": self.bone("leg_upper_l")[0]}
        legs_rep = {}
        for side, sel in (("r", np.arange(w) < crotch_x), ("l", np.arange(w) >= crotch_x)):
            part = alpha * sel[None, :]
            prgb = rgb.copy()
            # the leg's axis: centres of its rows over the thigh and the sock
            cy, cxs = [], []
            for y in range(crotch_y + 15, int(sole - 0.12 * (sole - waist))):
                xs = np.nonzero(part[y] > 0.5)[0]
                if len(xs):
                    cy.append(y)
                    cxs.append((xs.min() + xs.max()) / 2.0)
            slope, icpt = np.polyfit(cy, cxs, 1)
            hip = np.array([slope * hip_y_px + icpt, hip_y_px])
            tilt = math.degrees(math.atan(slope))       # leg leaning out from the hip (x per y)
            # leg top extended up (copies of its top rows) so the cut hides under the belt after the turn
            top = int(np.nonzero((part > 0.5).any(1))[0].min())
            ext = 28
            canvas_a = np.zeros((h + ext, w))
            canvas_c = np.zeros((h + ext, w, 3))
            canvas_a[ext:] = part
            canvas_c[ext:] = prgb
            src_row = top + 14          # below the waistband outline: plain cloth with the side outlines
            for k in range(ext + 14):
                canvas_a[top + k] = part[src_row]
                canvas_c[top + k] = prgb[src_row]
            hip_c = hip + [0, ext]
            # turned upright about the hip, then scaled (across kx, down ky) onto the rig's hip
            m = affine(1.0, 1.0, hip_c, [0, 0], rot=tilt)
            m = np.diag([kx, ky]) @ m
            m[:, 2] += rig_hips[side]
            self.add("leg_" + side, "final_body", canvas_c, canvas_a, m, PPU_MAX,
                     {"bones": ["leg_upper_" + side, "leg_lower_" + side, "foot_" + side], "kind": "mesh",
                      "cell": 10.0, "layer": -2}, mats, "B4")
            self.parts["final_body/leg_" + side]["no_team_below"] = self.SHOE_TOP_Y
            legs_rep[side] = {"hip_px": [round(float(hip[0]), 1), round(float(hip[1]), 1)],
                              "turned_upright_deg": round(-tilt, 2), "top_extended_px": ext}
        rep["legs"] = legs_rep
        # seat: the pants above the crotch between the hips (the legs draw over it; it fills the crotch)
        hip_l = legs_rep["l"]["hip_px"][0]
        hip_r = legs_rep["r"]["hip_px"][0]
        seat = np.zeros_like(alpha)
        y1 = int(crotch_y + 0.25 * (crotch_y - waist))
        x0, x1 = int(hip_r - 30), int(hip_l + 30)
        seat[int(waist):y1, x0:x1] = alpha[int(waist):y1, x0:x1]
        m = affine(kx, ky, [crotch_x, waist], [0.0, self.BELT_Y])
        self.add("seat", "final_body", rgb, seat, m, PPU_MAX,
                 {"bones": ["pelvis", "leg_upper_r", "leg_upper_l"], "kind": "mesh", "cell": 10.0, "layer": -3},
                 ["gold", "white"], "B4")

    # -- arms ---------------------------------------------------------------------------------------------------
    ARM_K = 0.24            # rig units per sheet-03 pixel across the arms (the forearm 18 units wide, as Step 00)
    # Joints of the bent arms as drawn (sheet pixels): the forearm and upper-arm centre lines meet at the elbow;
    # the wrist is where the hand (or glove) meets the forearm; the shoulder pivot sits just inside the sleeve
    # opening. Arm 3 is a right arm on the sheet: these are its own pixels, before it is mirrored into C2.
    ARM_JOINTS = {"C1": {"shoulder": (285, 412), "elbow": (107, 395), "wrist": (107, 232)},
                  "C2": {"shoulder": (1062, 425), "elbow": (877, 397), "wrist": (877, 286)}}
    ELBOW_INK = 5.0         # outline width (sheet px) drawn round the new elbow cap and the wrist cut

    def arm_pieces(self, pid, side):
        """One bent arm drawing -> rigid upper (sleeve, undershirt, round elbow) and lower (forearm to the wrist)
        pieces, each turned onto its bone. The forearm's skin becomes the navy undershirt to the wrist; the hand is
        cut off at the wrist (the hand parts draw over the cut). The elbow end of the upper piece is a full circle
        about the joint (the inner crease filled with navy); the forearm's elbow end is rounded under it. Every new
        edge (cap arc, crease, wrist cut) gets the ink outline."""
        mats = ["navy", "gold", "white", "skin"]
        mirror = pid == "C2"
        rgb, alpha, rep = self.source(pid, mats, mirror=mirror)
        box = rep["sheet_box"]
        j = {}
        for key, (x, y) in self.ARM_JOINTS[pid].items():
            px = x - box[0]
            if mirror:
                px = alpha.shape[1] - 1 - px
            j[key] = np.array([px, y - box[1]], float)
        cls = classes(rgb)
        solid = alpha > 0.5
        h, w = alpha.shape
        yy, xx = np.mgrid[0:h, 0:w]
        elbow, wrist, shoulder = j["elbow"], j["wrist"], j["shoulder"]
        up_dir = (shoulder - elbow) / np.linalg.norm(shoulder - elbow)
        fore_len = np.linalg.norm(wrist - elbow)
        fore_dir = (wrist - elbow) / fore_len
        rel = np.dstack([xx - elbow[0], yy - elbow[1]])
        along_up = rel @ up_dir
        along_fore = rel @ fore_dir
        perp_fore = np.abs(rel[..., 0] * fore_dir[1] - rel[..., 1] * fore_dir[0])
        dist = np.hypot(rel[..., 0], rel[..., 1])
        radius = self._half_width(alpha, elbow + up_dir * 40, up_dir)
        if pid == "C1":
            fore_half = self._half_width(alpha, elbow + fore_dir * 0.5 * fore_len, fore_dir)
            self.fore_half_px = fore_half
        else:
            # The sheet-03 arms are drawn at one scale. Arm 3's short forearm meets its bent upper arm at mid-length
            # (a cross-section there runs on into the upper arm), so it takes arm 1's forearm width.
            fore_half = self.fore_half_px
        self.fore_half_units = fore_half * self.ARM_K
        band = (perp_fore <= fore_half + 8) & (along_fore > 0)
        cap = dist <= radius
        # the cap runs on up the arm as a capsule, so the inner crease between it and the upper arm fills too
        along_c = np.clip(along_up, 0, 1.6 * radius)
        capsule = np.hypot(rel[..., 0] - along_c * up_dir[0], rel[..., 1] - along_c * up_dir[1]) <= radius
        cap = cap | (capsule & (along_up >= 0))
        # lower: the forearm band up to the wrist, its elbow end a disc of its own width
        lower = (solid & band & (along_fore <= fore_len)) | (dist <= fore_half)
        lower_rgb = recolour_to(rgb, lower & cls["skin"], NAVY)
        lower_rgb = recolour_to(lower_rgb, lower & cls["navy"], NAVY)
        fill = lower & ~(solid & band)
        lower_rgb[fill] = np.array(NAVY, float)
        lower_a = np.where(lower, np.where(fill, 1.0, alpha), 0.0)
        # upper: the shoulder side of the elbow without the forearm, plus the cap disc (its forearm half and the
        # crease filled navy; the drawn outer elbow kept)
        upper = (solid & (along_up >= 0) & ~(band & ~cap)) | cap
        upper_rgb = rgb.copy()
        navy_fill = cap & (((along_fore > 0) & (dist <= radius)) | ~solid)
        upper_rgb[navy_fill] = np.array(NAVY, float)
        upper_a = np.where(upper, np.where(navy_fill, 1.0, alpha), 0.0)
        # only the piece itself: hand and glove bits left beside the cut forearm go
        lower_a = keep_component(lower_a, elbow)
        upper_a = keep_component(upper_a, shoulder)
        lower_a, lower_rgb = self._ink_new_edges(lower_a, lower_rgb, alpha)
        upper_a, upper_rgb = self._ink_new_edges(upper_a, upper_rgb, alpha)
        rep.update({"joints_px": {k: [round(float(v[0]), 1), round(float(v[1]), 1)] for k, v in j.items()},
                    "elbow_cap_radius_px": round(radius, 1), "forearm_half_width_px": round(fore_half, 1),
                    "forearm_skin_to_navy_px": int((lower & cls["skin"]).sum())})
        for piece, a, c in (("lower", lower_a, lower_rgb), ("upper", upper_a, upper_rgb)):
            bone = "arm_%s_%s" % (piece, side)
            head, tail = self.bone(bone)
            src_a, src_b = (shoulder, elbow) if piece == "upper" else (elbow, wrist)
            drawn = np.linalg.norm(src_b - src_a)
            rig_len = np.linalg.norm(tail - head)
            along = rig_len / drawn                                  # units per px along the bone
            a0 = math.atan2((src_b - src_a)[1], (src_b - src_a)[0])
            a1 = math.atan2((tail - head)[1], (tail - head)[0])
            r0 = np.array([[math.cos(-a0), -math.sin(-a0)], [math.sin(-a0), math.cos(-a0)]])
            r1 = np.array([[math.cos(a1), -math.sin(a1)], [math.sin(a1), math.cos(a1)]])
            m2 = r1 @ np.diag([along, self.ARM_K]) @ r0
            m = np.hstack([m2, (head - m2 @ src_a)[:, None]])
            self.add("arm_%s_%s" % (side, piece), "final_body", c, a, m, PPU_MAX,
                     {"bones": [bone], "kind": "mesh", "cell": 9.0, "layer": 2}, ["navy", "gold", "white"], pid)
            rep.setdefault("pieces", {})[piece] = {"drawn_len_px": round(float(drawn), 1),
                                                   "rig_len": round(float(rig_len), 2),
                                                   "length_vs_width_scale": round(float(along / self.ARM_K), 3)}
        return rep

    def _ink_new_edges(self, a, c, original):
        """Ink (ELBOW_INK px) along silhouette edges that the original drawing did not have (cuts, added discs)."""
        solid = a > 0.5
        edge = solid & ~ndimage.binary_erosion(solid, iterations=int(self.ELBOW_INK))
        old = original > 0.5
        old_edge = old & ~ndimage.binary_erosion(old, iterations=int(self.ELBOW_INK) + 2)
        outside = ~ndimage.binary_dilation(old, iterations=2)
        cut = edge & ~old_edge
        # an edge is new where the outside of the piece next to it was inside the original drawing (a cut), or
        # where the piece grew beyond the drawing (a filled disc)
        near_cut = ndimage.binary_dilation(~solid & old, iterations=int(self.ELBOW_INK) + 1)
        near_grow = ndimage.binary_dilation(solid & outside, iterations=int(self.ELBOW_INK) + 1)
        line = edge & (near_cut | near_grow) | cut & near_cut
        c = c.copy()
        c[line] = np.array(INK, float)
        a = np.where(line, 1.0, a)
        return a, c

    def _half_width(self, alpha, at, direction):
        n = np.array([-direction[1], direction[0]])
        h, w = alpha.shape
        hits = [t for t in range(-100, 101) if 0 <= int(at[1] + n[1] * t) < h and 0 <= int(at[0] + n[0] * t) < w
                and alpha[int(at[1] + n[1] * t), int(at[0] + n[0] * t)] > 0.5]
        return (max(hits) - min(hits)) / 2.0 if hits else 30.0

    def near_arms(self):
        """C3 / C4: arms pointing at the camera. Their tube is drawn 110 % of the forearm width; the drawing is then
        compressed down its length so shoulder to wrist is the rig's near share (55 %) of the arm."""
        mats = ["navy", "gold", "white"]
        share = float(self.rig["arm_near_share"])
        arm_len = sum(np.linalg.norm(np.subtract(*self.bone(b))) for b in ("arm_upper_r", "arm_lower_r"))
        forearm_w = 2.0 * self.fore_half_units
        out = {}
        for pid, side in (("C3", "r"), ("C4", "l")):
            rgb, alpha, rep = self.source(pid, mats)
            solid = alpha > 0.5
            ys = np.nonzero(solid.any(1))[0]
            top, bottom = float(ys.min()), float(ys.max())
            # the tube: the navy rows of the lower half; its width and the wrist opening's centre
            navy = labels_of(rgb, alpha, ["ink", "navy"]) == 1
            rows = [y for y in range(int(top + 0.6 * (bottom - top)), int(bottom - 0.1 * (bottom - top)))]
            widths = []
            for y in rows:
                xs = np.nonzero(solid[y])[0]
                widths.append(xs.max() - xs.min())
            tube_px = float(np.median(widths))
            kx = 1.1 * forearm_w / tube_px
            opening = np.nonzero(navy[int(bottom - 0.12 * (bottom - top)):int(bottom)].any(0))[0]
            wrist = np.array([(opening.min() + opening.max()) / 2.0, bottom - 0.06 * (bottom - top)])
            sleeve_xs = np.nonzero(solid[int(top + 0.25 * (bottom - top))])[0]
            shoulder = np.array([(sleeve_xs.min() + sleeve_xs.max()) / 2.0, top + 0.25 * (bottom - top)])
            natural = np.linalg.norm(wrist - shoulder) * kx
            ky = share * arm_len / (wrist[1] - shoulder[1])        # on screen, units per px down the drawing
            # bind space: the bones are drawn full length and scaled by the share at the release, so the drawing is
            # stored stretched by 1 / share down its length
            head = self.bone("arm_upper_" + side)[0]
            units = affine(kx, ky, shoulder, head)
            corner = self.add("arm_%s_near" % side, "final_body", rgb, alpha, units, PPU_MAX,
                              {"bones": ["arm_upper_" + side, "arm_lower_" + side], "kind": "mesh", "cell": 9.0,
                               "layer": 2, "near": share}, mats, pid)
            # the texture keeps its on-screen size; in bind space (bones at full length, scaled by the share when the
            # arm points at the camera) it spans 1 / share as much down its length: px_per_unit [x, x * share]
            e = self.parts["final_body/arm_%s_near" % side]["entry"]
            e["anchor_px"] = [round(float((head[0] - corner[0]) * PPU_MAX), 2), round(float((head[1] - corner[1]) * PPU_MAX), 2)]
            e["anchor_unit"] = [float(head[0]), float(head[1])]
            e["px_per_unit"] = [round(PPU_MAX, 4), round(PPU_MAX * share, 4)]
            rep.update({"tube_px": round(tube_px, 1), "tube_units": round(tube_px * kx, 2),
                        "forearm_units": round(forearm_w, 2), "width_scale": round(kx, 4),
                        "natural_len_share": round(natural / arm_len, 3), "len_share": share,
                        "shoulder_px": [round(float(v), 1) for v in shoulder], "wrist_px": [round(float(v), 1) for v in wrist]})

    # -- hands, gloves, ball ---------------------------------------------------------------------------------------
    BALL_UNITS = 19.0       # drawn ball diameter in rig units (the flying ball is the same size at the release)
    GLOVE_W = 64.0          # glove width in rig units (Step 00: about a third wider than the head is tall... 0.33 head)
    HAND_INSET = 0.08       # the wrist pivot sits this share of the hand's height inside it (it covers the cut)
    GLOVE_INSET = 0.1

    @staticmethod
    def fit_circle(mask):
        """Least-squares circle through a mask's boundary, refitted without the points that lie well inside it (the
        fingers over the ball). Returns centre (x, y) and radius in pixels."""
        edge = mask & ~ndimage.binary_erosion(mask)
        ys, xs = np.nonzero(edge)
        pts = np.column_stack([xs, ys]).astype(float)
        keep = np.ones(len(pts), bool)
        for _ in range(6):
            p = pts[keep]
            a = np.column_stack([2 * p[:, 0], 2 * p[:, 1], np.ones(len(p))])
            b = (p ** 2).sum(1)
            cx, cy, c = np.linalg.lstsq(a, b, rcond=None)[0]
            r = math.sqrt(c + cx * cx + cy * cy)
            d = np.hypot(pts[:, 0] - cx, pts[:, 1] - cy)
            keep = d > r - 3.0
        return np.array([cx, cy]), r

    def hand_units(self, alpha, scale, inset, side):
        """Units matrix of a hand drawn fingers up: turned over (fingers down the hanging forearm), the wrist pivot
        (bottom centre, `inset` inside) on the forearm bone's end."""
        solid = alpha > 0.5
        ys = np.nonzero(solid.any(1))[0]
        top, bottom = ys.min(), ys.max()
        y = bottom - inset * (bottom - top)
        xs = np.nonzero(solid[int(bottom - 4)])[0]
        wrist = np.array([(xs.min() + xs.max()) / 2.0, y])
        head, tail = self.bone("arm_lower_" + side)
        bone_deg = math.degrees(math.atan2(tail[1] - head[1], tail[0] - head[0]))
        return affine(scale, scale, wrist, tail, rot=180.0 + bone_deg - 90.0), wrist

    def hands(self):
        rgb, alpha, rep = self.source("C5", ["skin"])
        cls = classes(rgb)
        ball = (alpha > 0.5) & (cls["white"] | cls["red"]) & ~cls["skin"]
        labels, count = ndimage.label(ball)
        sizes = ndimage.sum(ball, labels, range(1, count + 1))
        ball = ndimage.binary_closing(labels == int(np.argmax(sizes)) + 1, iterations=3)
        centre, radius = self.fit_circle(ball)
        scale = self.BALL_UNITS / (2.0 * radius)
        units, wrist = self.hand_units(alpha, scale, self.HAND_INSET, "r")
        corner = self.add("hand_r", "final_body", rgb, alpha, units, PPU_MAX,
                          {"bones": ["arm_lower_r"], "kind": "hand", "cell": 10.0, "layer": 7,
                           "ball_states": ["glove", "hand"]}, [], "C5")
        # the drawn ball: its centre and radius in the part's texture pixels (the release point and the flight size)
        e = self.parts["final_body/hand_r"]["entry"]
        c_units = apply(units, centre)
        e["ball_px"] = [round(float((c_units[0] - corner[0]) * PPU_MAX), 2), round(float((c_units[1] - corner[1]) * PPU_MAX), 2)]
        e["ball_radius_px"] = round(float(radius * scale * PPU_MAX), 2)
        rep.update({"ball_centre_px": [round(float(v), 1) for v in centre], "ball_radius_px": round(radius, 1),
                    "units_per_px": round(scale, 4), "wrist_px": [round(float(v), 1) for v in wrist]})
        self.hand_scale = scale
        rgb2, alpha2, rep2 = self.source("OPEN", ["skin"])
        units2, wrist2 = self.hand_units(alpha2, scale, self.HAND_INSET, "r")
        self.add("hand_r_open", "final_body", rgb2, alpha2, units2, PPU_MAX,
                 {"bones": ["arm_lower_r"], "kind": "hand", "cell": 10.0, "layer": 7, "ball_states": ["free"]}, [], "OPEN")
        rep2.update({"units_per_px": round(scale, 4), "wrist_px": [round(float(v), 1) for v in wrist2],
                     "fit_to": "C5 (same hand scale)"})
        # the flying ball: C8 at the drawn ball's size
        rgb8, alpha8, rep8 = self.source("C8", [])
        c8, r8 = self.fit_circle(ndimage.binary_fill_holes(alpha8 > 0.5))
        size = 128
        k = (size / 2.0 - 2.0) / r8
        m = affine(k, k, c8, [size / 2.0, size / 2.0])
        c, a = warp(rgb8, alpha8, m, (size, size))
        self.extra["ball.png"] = (c, a)
        rep8.update({"radius_px": round(r8, 1), "texture": "%dx%d, ball radius %.0f px" % (size, size, size / 2.0 - 2.0)})
        self.ball_texture_radius = size / 2.0 - 2.0

    def gloves(self):
        for pid, part_set in (("C6", "final_glove_a"), ("C7", "final_glove_b")):
            rgb, alpha, rep = self.source(pid, [])
            solid = alpha > 0.5
            xs = np.nonzero(solid.any(0))[0]
            scale = self.GLOVE_W / float(xs.max() - xs.min())
            units, wrist = self.hand_units(alpha, scale, self.GLOVE_INSET, "l")
            self.add("hand_l", part_set, rgb, alpha, units, PPU_MAX,
                     {"bones": ["arm_lower_l"], "kind": "hand", "cell": 10.0, "layer": 7}, [], pid)
            rep.update({"units_per_px": round(scale, 5), "wrist_px": [round(float(v), 1) for v in wrist],
                        "width_units": self.GLOVE_W})

    # -- output --------------------------------------------------------------------------------------------------
    def pack(self):
        order = sorted(self.parts, key=lambda k: (-self.parts[k]["alpha"].shape[0], k))
        x = y = shelf = 0
        pad = 4
        for key in order:
            h, w = self.parts[key]["alpha"].shape
            if x + w > ATLAS_W:
                x, y, shelf = 0, y + shelf + pad, 0
            self.parts[key]["entry"]["region"] = [x, y, w, h]
            x += w + pad
            shelf = max(shelf, h)
        return ATLAS_W, int(math.ceil((y + shelf) / 256.0) * 256)

    SETS = {
        "final_body": "R1 투수 몸통 (공통 부품: 상의 3방향, 엉덩이, 다리, 2분할 팔, 원근 팔, 공 쥔 손, 편 손)",
        "final_face_a": "R1 얼굴 A (피부, 이목구비, 머리카락, 눈썹 3방향 + 목덜미 머리)",
        "final_face_b": "R1 얼굴 B (정면 원화 1장, 3/4는 머리 회전 변형)",
        "final_cap_a": "R1 모자 A (팀 색 마스크, 3방향)",
        "final_glove_a": "R1 글러브 A (짙은 갈색)",
        "final_glove_b": "R1 글러브 B (검정, 금색 끈)",
    }
    TORSO_SLOTS = {"side": [-140.0, -62.0], "front34": [-62.0, -22.0], "front": [-22.0, 140.0]}
    HEAD_SLOTS = {"side": [-180.0, -67.5], "front34": [-67.5, -22.5], "front": [-22.5, 180.0]}
    SLOT_BASE = {"side": -90.0, "front34": -45.0, "front": 0.0}
    PART_ORDER = ["torso_front", "torso_front34", "torso_side", "seat", "leg_r", "leg_l", "arm_r_lower", "arm_r_upper",
                  "arm_r_near", "arm_l_lower", "arm_l_upper", "arm_l_near", "hand_r", "hand_r_open", "hand_l",
                  "hair_back"]

    def write(self, root):
        atlas_dir = root / ATLAS_DIR
        (atlas_dir / "parts").mkdir(parents=True, exist_ok=True)
        w, h = self.pack()
        atlas = np.zeros((h, w, 4))
        atlas_mask = np.zeros((h, w, 4))
        outputs = {}
        for key in sorted(self.parts):
            part = self.parts[key]
            rgb = encore.bleed(part["rgb"], part["alpha"], steps=6)
            alpha = part["alpha"].copy()
            alpha[alpha >= 236 / 255.0] = 1.0
            alpha[alpha < 4 / 255.0] = 0.0
            rgba = np.dstack([rgb, alpha * 255.0]).clip(0, 255).round().astype(np.uint8)
            mask = mask_of(part["rgb"], part["alpha"], part["materials"])
            if "no_team_below" in part:
                e = part["entry"]
                row = int(math.ceil((part["no_team_below"] - e["anchor_unit"][1]) * e["px_per_unit"]))
                mask[max(row, 0):] = 0.0
            mrgba = np.dstack([mask, (part["alpha"] > 0.5) * 255.0]).astype(np.uint8)
            fname = key.replace("/", "__")
            Image.fromarray(rgba, "RGBA").save(atlas_dir / "parts" / f"{fname}.png", optimize=True)
            if part["materials"]:
                Image.fromarray(mrgba, "RGBA").save(atlas_dir / "parts" / f"{fname}_mask.png", optimize=True)
            x, y, pw, ph = part["entry"]["region"]
            atlas[y:y + ph, x:x + pw] = rgba
            atlas_mask[y:y + ph, x:x + pw] = mrgba
            solid = part["alpha"] > 0.5
            outputs[key] = {"size": [pw, ph], "region": part["entry"]["region"],
                            "px_per_unit": part["entry"]["px_per_unit"],
                            "mask_share": {ch: round(float((mask[..., i] > 0).sum()) / max(1, solid.sum()), 3)
                                           for i, ch in enumerate(("main", "accent", "white"))},
                            "alpha_partial": int(((alpha > 0) & (alpha < 1)).sum())}
        Image.fromarray(atlas.astype(np.uint8), "RGBA").save(atlas_dir / "atlas.png", optimize=True)
        Image.fromarray(atlas_mask.astype(np.uint8), "RGBA").save(atlas_dir / "atlas_mask.png", optimize=True)
        c, a = self.extra["ball.png"]
        Image.fromarray(np.dstack([encore.bleed(c, a, steps=6), a * 255]).clip(0, 255).round().astype(np.uint8),
                        "RGBA").save(atlas_dir / "ball.png", optimize=True)
        self.report["atlas"] = {"size": [w, h], "parts": len(self.parts)}
        self.report["outputs"] = outputs
        about = ("Built by tools/build_anim004_final_parts.py from the approved PB-ANIM-004 common pitcher art. Parts "
                 "live in the shared atlas (atlas_dir/atlas, mask R main / G accent / B white); region [x, y, w, h]; "
                 "anchor_px (texture px) sits at anchor_unit (rig units, bind pose of rig_pitcher.json).")
        for part_set, title in self.SETS.items():
            keys = [k for k in self.parts if self.parts[k]["set"] == part_set]
            order = {n: i for i, n in enumerate(self.PART_ORDER)}
            layer_rank = {"skin": 0, "features": 1, "hair": 2, "brows": 3, "cap": 4}
            keys.sort(key=lambda k: (order.get(self.parts[k]["name"], 100),
                                     layer_rank.get(self.parts[k]["name"].split("_")[0], 9), self.parts[k]["name"]))
            parts = {}
            for k in keys:
                e = dict(self.parts[k]["entry"])
                e["texture"] = "atlas.png"
                parts[self.parts[k]["name"]] = e
            skin = {"id": part_set, "name": title, "_about": about, "atlas_dir": ATLAS_DIR, "atlas": "atlas.png",
                    "mask": "atlas_mask.png", "parts": parts}
            (root / part_set).mkdir(exist_ok=True)
            (root / part_set / "skin.json").write_text(json.dumps(skin, ensure_ascii=False, indent=1) + "\n")
        slot_sets = {"torso": {"source": "turn", "slots": self.TORSO_SLOTS, "base": self.SLOT_BASE, "blend": 8.0,
                               "swap": True},
                     "head": {"source": "head_turn", "slots": self.HEAD_SLOTS, "base": self.SLOT_BASE, "blend": 6.0,
                              "swap": True}}
        ball = {"texture": ATLAS_DIR + "/ball.png", "radius_px": self.ball_texture_radius,
                "radius_units": self.BALL_UNITS / 2.0}
        for loadout, title, include in (
                ("final_a", "R1 공통 투수 A (얼굴 A · 글러브 A)", ["final_body", "final_face_a", "final_cap_a", "final_glove_a"]),
                ("final_b", "R1 공통 투수 B (얼굴 B · 글러브 B)", ["final_body", "final_face_b", "final_cap_a", "final_glove_b"])):
            skin = {"id": loadout, "name": title,
                    "_about": "Loadout of the R1 part sets (later sets replace parts of the same name); all share the "
                              "one atlas, so a face, glove or team colour swap keeps a single texture and material.",
                    "include": include, "atlas_dir": ATLAS_DIR, "atlas": "atlas.png", "mask": "atlas_mask.png",
                    "slot_sets": slot_sets, "arm_near": {"from": 0.86, "to": 0.7}, "ball": ball}
            (root / loadout).mkdir(exist_ok=True)
            (root / loadout / "skin.json").write_text(json.dumps(skin, ensure_ascii=False, indent=1) + "\n")
        (atlas_dir / "process_report.json").write_text(json.dumps(self.report, ensure_ascii=False, indent=1) + "\n")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(SKINS))
    args = parser.parse_args()
    b = Builder()
    b.faces_a()
    b.face_b()
    b.torsos()
    b.legs()
    b.arm_pieces("C1", "r")
    b.arm_pieces("C2", "l")
    b.near_arms()
    b.hands()
    b.gloves()
    b.write(Path(args.out))
    print("final pitcher: %d parts, atlas %s" % (len(b.parts), b.report["atlas"]["size"]))


if __name__ == "__main__":
    main()
