"""Extract runtime artwork from the approved handoff's 01_UI directory."""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

BUTTONS = ("primary", "secondary", "inactive", "skill")
PANELS = {
    "general": (82, 52, 706, 270), "key": (833, 52, 1455, 270),
    "details": (82, 316, 706, 535), "confirmation": (929, 315, 1360, 535),
    "rare": (85, 580, 703, 788), "result": (835, 578, 1451, 788),
}
CARDS = {
    "c": (59, 221, 326, 599), "b": (344, 221, 616, 599),
    "a": (629, 211, 905, 599), "s": (905, 177, 1200, 599),
    "signature": (1204, 167, 1490, 610),
}
ICONS = ("home", "direct", "auto", "roster", "recruit", "growth", "league",
         "management", "shop", "tactics", "equipment", "mission", "settings",
         "gold", "diamond", "skill")


def components(mask, minimum):
    labels, _ = ndimage.label(mask)
    counts = np.bincount(labels.ravel())
    counts[0] = 0
    return (counts >= minimum)[labels]


def strip_header(im, left, right, top, bottom):
    """Use the unlettered edge of the same embossed nameplate as the donor."""
    pixels = np.asarray(im).copy()
    donor = np.median(pixels[top:bottom, left-8:left, :3], axis=1).astype(np.uint8)
    pixels[top:bottom, left:right, :3] = donor[:, None]
    return Image.fromarray(pixels)


def export(source, target):
    def sheet(name):
        return Image.open(source / name).convert("RGB")

    def isolate(image, rect, background, holes=False, checker=False):
        rgb = np.asarray(image.crop(rect)).astype(float)
        gray = rgb.mean(axis=-1)
        chroma = np.ptp(rgb, axis=-1)
        if checker:
            # Remove both checker tones, including dark squares inside handles/letters.
            background_like = (chroma < 12) & (gray > 62) & (gray < 153)
            solid = components(~background_like, 34)
            # Keep small neutral islands inside artwork, while preserving larger cut-outs.
            holes_mask = ndimage.binary_fill_holes(solid) & ~solid
            solid |= holes_mask & ~components(holes_mask, 95)
            opacity = np.where(solid, 255, 0).astype(np.uint8)
        else:
            distance = np.max(np.abs(rgb - np.asarray(background)), axis=-1)
            solid = components(distance >= (11 if holes else 17), 40)
            if not holes:
                labels, _ = ndimage.label(solid)
                sizes = np.bincount(labels.ravel())
                sizes[0] = 0
                solid = ndimage.binary_fill_holes(labels == sizes.argmax())
            opacity = (ndimage.gaussian_filter(solid.astype(float), .49) * 255).round().astype(np.uint8)
        return Image.fromarray(np.dstack((rgb.astype(np.uint8), opacity)))

    def save(im, group, name, dims=None, padding=3):
        im = im.crop(im.getbbox())
        if dims is None:
            dims = (im.width + padding * 2, im.height + padding * 2)
        if group == "cards":
            im = im.resize((dims[0] - 16, dims[1] - 16), Image.Resampling.LANCZOS)
        else:
            im.thumbnail((dims[0] - padding * 2, dims[1] - padding * 2), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", dims)
        position = ((dims[0] - im.width) // 2, (dims[1] - im.height) // 2)
        canvas.paste(im, position)
        folder = target / group
        folder.mkdir(parents=True, exist_ok=True)
        canvas.save(folder / (name + ".png"), optimize=True)

    for name, y in zip(BUTTONS, (62, 251, 444, 637)):
        isolated = isolate(sheet("02_buttons.png"), (362,y,1170,y+145), (147,147,147))
        save(isolated, "buttons", name, (384, 68), 1)
    for name, y in zip(("xp_track", "xp_fill", "skill_track", "skill_fill"), (64,252,444,636)):
        isolated = isolate(sheet("03_gauges.png"), (361,y,1172,y+147), (146,146,146))
        save(isolated, "gauges", name, (256, 44), 1)
    for name, rect in PANELS.items():
        isolated = isolate(sheet("05_panels.png"), rect, (120,120,121))
        save(isolated, "panels", name, (384,144), 2)
    for name, rect in CARDS.items():
        isolated = isolate(sheet("04_card_frames.png"), rect, (144,144,144), holes=True)
        if name in ("c", "b"):
            start = (117 if name == "c" else 406) - rect[0]
            end = (260 if name == "c" else 551) - rect[0]
            isolated = strip_header(isolated, start, end, 235 - rect[1], 254 - rect[1])
        if name == "signature":
            # Preserve surrounding metallic trim and the center gem.
            x1, x2 = 1295 - rect[0], 1395 - rect[0]
            rgba = np.asarray(isolated).copy()
            for y in range(541 - rect[1], 569 - rect[1]):
                donor = rgba[y, x1-6, :3].astype(float)
                right = rgba[y, x2+5, :3].astype(float)
                for x in range(x1, x2):
                    r, g, b = map(int, rgba[y, x, :3])
                    if r > b + 10 or max(r,g,b) < 65:
                        rgba[y, x, :3] = donor * (1 - (x-x1)/(x2-x1)) + right * ((x-x1)/(x2-x1))
            isolated = Image.fromarray(rgba)
        save(isolated, "cards", name, (192, 256), 8)
    for index, name in enumerate(ICONS):
        left, right = ((56,369), (430,730), (808,1097), (1162,1472))[index % 4]
        top, bottom = ((55,312), (416,689), (789,1065), (1166,1437))[index // 4]
        isolated = isolate(sheet("06_icons.png"), (left,top,right,bottom), None, checker=True)
        if name == "skill":
            # The source bakes the checker through the glow. Retain the ball,
            # lightning and flame core, and drop the contaminated outer halo.
            rgb = np.asarray(sheet("06_icons.png").crop((left,top,right,bottom))).astype(float)
            y, x = np.ogrid[top:bottom, left:right]
            core = ((x-1308)/80)**2 + ((y-1301)/80)**2 < 1.08
            rgb_range = np.ptp(rgb, axis=-1)
            keep = components(core | (rgb_range > 77), 40)
            rgba = np.asarray(isolated).copy()
            rgba[:,:,3] = np.minimum(rgba[:,:,3],
                (255 * ndimage.gaussian_filter(keep.astype(float), .65)).astype(np.uint8))
            isolated = Image.fromarray(rgba)
        save(isolated, "icons", name, (128,128), 5)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Extracted ZIP's 01_UI directory")
    parser.add_argument("--target", type=Path, default=Path("assets/ui/approved"))
    options = parser.parse_args()
    export(options.source, options.target)
