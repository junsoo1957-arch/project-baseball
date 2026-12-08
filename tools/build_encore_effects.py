"""Cut Encore's direct-batting effects and home-run cut-in art from her approved sheets (PB-CHAR-ASSET-002).

Sources (kept out of the Godot import by art_source/encore/.gdignore):
  art_source/encore/encore_direct_sheet.png  direct-batting sheet (sheet D): effects row at the bottom right
  art_source/encore/encore_design_sheet.png  approved design sheet: the portrait panel at the top left

Sheet D has no clean matte: every item sits in a light haze (alpha about 80-150) and the glows are baked into
that haze. Nothing is redrawn here; the pixels are only separated from the haze:
  * glow items (note trail, impact flash, note ring): the sheet is flattened over black, the haze around the item
    is estimated by normalised Gaussian filling from the pixels outside the item and removed with a screen unmix,
    e = (C - B) / (1 - B), then stored as straight alpha (alpha = max(e), colour = e / alpha). Drawn with the
    normal blend this is the same light as an additive glow plus a slight darkening under bright strokes, which
    keeps the strokes readable over a bright field.
  * the dust cloud: the sheet's own colour with its alpha hardened between the haze and the cloud levels.
The portrait panel is cropped as is (it is the approved art, background included).

Output: assets/characters/fx/encore/<name>.png (the portrait as <name>.jpg). Usage:
  python3 tools/build_encore_effects.py [--out DIR] [--report FILE]
"""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art_source/encore"
SHEET = SOURCE / "encore_direct_sheet.png"
DESIGN = SOURCE / "encore_design_sheet.png"
OUT = ROOT / "assets/characters/fx/encore"

# Rectangles in sheet D pixels: [left, top, right, bottom].
GLOWS = {
    "notes_trail": [762, 872, 998, 1010],
    "impact_flash": [1000, 872, 1152, 1010],
    "note_ring": [1166, 872, 1348, 1004],
}
DUST = {"dust_cloud": [1336, 884, 1528, 1002]}
# The approved portrait panel of the design sheet (its right and bottom edges are the sheet's white gutter).
PORTRAIT = {"cut_in_portrait": [0, 0, 398, 630]}
# The haze level (sheet alpha) under which a pixel is background, and the level an item reaches.
HAZE = 170
SOLID = 215
NOISE = 6.0


def flatten(rgba):
    return rgba[..., :3] * (rgba[..., 3:4] / 255.0)


def item_mask(alpha):
    """Pixels of the item and its glow (dilated), as 0/1."""
    core = alpha >= SOLID
    core = ndimage.binary_opening(core, iterations=1)
    labels, count = ndimage.label(core)
    if count == 0:
        return core
    sizes = ndimage.sum(core, labels, range(1, count + 1))
    keep = np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s >= 40])
    return ndimage.binary_dilation(keep, iterations=10)


def haze(flat, mask, sigma=18.0):
    """The haze under the item, filled in from the pixels around it."""
    weight = (~mask).astype(float)
    filled = np.empty_like(flat)
    norm = ndimage.gaussian_filter(weight, sigma) + 1e-6
    for c in range(3):
        filled[..., c] = ndimage.gaussian_filter(flat[..., c] * weight, sigma) / norm
    return filled


def glow(sheet, rect):
    pad = 24
    big = sheet[rect[1] - pad:rect[3] + pad, rect[0] - pad:rect[2] + pad].astype(float)
    flat = flatten(big)
    mask = item_mask(big[..., 3])
    base = haze(flat, mask)
    light = (flat - base) / np.maximum(1.0 - base / 255.0, 0.2)
    light = np.clip((light - NOISE) * 255.0 / (255.0 - NOISE), 0.0, 255.0)
    feather = ndimage.gaussian_filter(mask.astype(float), 4.0)
    light *= feather[..., None]
    light = light[pad:-pad, pad:-pad]
    alpha = light.max(axis=2)
    colour = np.where(alpha[..., None] > 0.5, light * 255.0 / np.maximum(alpha[..., None], 1e-6), 0.0)
    return np.dstack([colour, alpha]).clip(0, 255).astype(np.uint8)


def dust(sheet, rect):
    part = sheet[rect[1]:rect[3], rect[0]:rect[2]].astype(float)
    alpha = np.clip((part[..., 3] - HAZE) / (240.0 - HAZE), 0.0, 1.0)
    alpha = ndimage.gaussian_filter(alpha, 0.6)
    edge = np.ones_like(alpha)
    for axis in (0, 1):
        n = alpha.shape[axis]
        ramp = np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / 6.0, 0.0, 1.0)
        edge *= ramp[:, None] if axis == 0 else ramp[None, :]
    return np.dstack([part[..., :3], alpha * edge * 255.0]).clip(0, 255).astype(np.uint8)


def isolate(image, edge=14):
    """Drops pieces of the neighbouring items: pieces that lie wholly within `edge` pixels of the left or right side."""
    alpha = image[..., 3]
    labels, count = ndimage.label(ndimage.binary_dilation(alpha > 8, iterations=2))
    width = alpha.shape[1]
    for index, piece in enumerate(ndimage.find_objects(labels), start=1):
        if piece[1].stop <= edge or piece[1].start >= width - edge:
            image[labels == index] = 0
    return image


def trimmed(image):
    result = Image.fromarray(image)
    if image.shape[2] == 4:
        alpha = image[..., 3]
        ys, xs = np.nonzero(alpha > 2)
        if len(xs):
            result = result.crop((max(xs.min() - 2, 0), max(ys.min() - 2, 0),
                                  min(xs.max() + 3, image.shape[1]), min(ys.max() + 3, image.shape[0])))
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(OUT))
    parser.add_argument("--report", default="")
    args = parser.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    sheet = np.array(Image.open(SHEET).convert("RGBA"))
    report = {"sheet": {"size": [sheet.shape[1], sheet.shape[0]],
                        "alpha": [int(sheet[..., 3].min()), int(sheet[..., 3].max())]}, "files": {}}
    jobs = [(name, glow(sheet, rect), rect) for name, rect in GLOWS.items()]
    jobs += [(name, dust(sheet, rect), rect) for name, rect in DUST.items()]
    for name, data, rect in jobs:
        image = trimmed(isolate(data))
        image.save(out / f"{name}.png", optimize=True)
        report["files"][name] = {"source": rect, "size": list(image.size)}
    design = Image.open(DESIGN).convert("RGB")
    for name, rect in PORTRAIT.items():
        image = design.crop(tuple(rect))
        image.save(out / f"{name}.jpg", quality=90, optimize=True)
        report["files"][name] = {"source": rect, "size": list(image.size)}
    text = json.dumps(report, indent=2)
    if args.report:
        Path(args.report).write_text(text + "\n")
    print(text)


if __name__ == "__main__":
    main()
