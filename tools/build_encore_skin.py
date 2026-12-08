"""Cut Encore's rig parts from her approved art sheets (PB-CHAR-ASSET-001).

Sources (kept out of the Godot import by art_source/encore/.gdignore):
  art_source/encore/encore_parts_sheet.png   parts sheet, RGBA with a real alpha matte (the recipe's "sheet")
  art_source/encore/encore_parts_sheet_r2.png  additional parts (side body, limbs, side heads, hair, coat tails;
                                               PB-CHAR-ASSET-001-R2), named by a part's own "sheet" key
  art_source/encore/encore_design_sheet.png  approved design sheet (reference only)
Recipe: art_source/encore/encore_recipe.json. Every part names a rectangle of a parts sheet, how to select its
pixels (connected piece, keep/cut polygons, colour classes), optional overlays (the expression faces), its pivot and
tip in sheet pixels and its size in rig pixels per sheet pixel. Nothing is drawn by hand: pixels are only selected,
rotated, resampled down and, for kit areas, turned to neutral grey with their shading.

Output: assets/characters/rig/encore/<view>/<part>.png, <part>_mask.png (R main, G accent, B pants) and skin.json
(pivots and tips in PNG pixels, show rules, rig layering and partial-swing settings). Usage:
  python3 tools/build_encore_skin.py [--out DIR] [--report FILE] [--source-map FILE]
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art_source/encore"
RECIPE = SOURCE / "encore_recipe.json"
NEUTRAL = 158  # grey that the kit shader turns into the kit colour itself (0.62)


def luminance(rgb):
    return rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114


def hsv(rgb):
    """Hue in degrees, saturation and value in 0..1 of an (h, w, 3) array in 0..255."""
    high = rgb.max(axis=-1)
    low = rgb.min(axis=-1)
    span = np.where(high - low > 0, high - low, 1.0)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    hue = np.where(high == r, ((g - b) / span) % 6.0, np.where(high == g, (b - r) / span + 2.0, (r - g) / span + 4.0))
    hue = np.where(high - low > 0, hue * 60.0, 0.0)
    sat = np.where(high > 0, (high - low) / np.where(high > 0, high, 1.0), 0.0)
    return hue, sat, high / 255.0


def classes(rgb):
    """Boolean colour classes of an (h, w, 3) array in 0..255, tuned on the Encore sheet's palette."""
    hue, sat, val = hsv(rgb)
    reddish = (hue >= 325.0) | (hue <= 4.0)
    red = reddish & (sat >= 0.5) & (val >= 0.45)
    gold = (hue >= 24.0) & (hue <= 58.0) & (sat >= 0.45) & (val >= 0.45)
    return {
        "navy": (hue >= 220.0) & (hue <= 305.0) & (sat >= 0.1) & (sat <= 0.62) & (val >= 0.1) & (val <= 0.7),
        "white": (sat <= 0.22) & (val >= 0.72),
        "gold": gold,
        "red": red,
        "hair": ((hue >= 335.0) | (hue <= 22.0)) & (sat >= 0.3) & (val <= 0.92) & ~red,
        "skin": (hue >= 8.0) & (hue <= 40.0) & (sat >= 0.06) & (sat <= 0.4) & (val >= 0.78),
        "ink": val < 0.2,
    }


def matte(alpha, low, high):
    """Hardens the sheet's soft matte: the faint halo below `low` goes, `high` and up is opaque."""
    return np.clip((alpha - low) / float(high - low), 0.0, 1.0)


def polygon_mask(size, polygons, origin):
    layer = Image.new("L", size, 0)
    draw = ImageDraw.Draw(layer)
    for poly in polygons:
        draw.polygon([(x - origin[0], y - origin[1]) for x, y in poly], fill=255)
    return np.array(layer) > 127


def component(alpha, seeds, origin):
    """Pixels 8-connected (alpha > 0) to any seed point."""
    keep = np.zeros(alpha.shape, bool)
    solid = alpha > 0
    h, w = alpha.shape
    stack = []
    for x, y in seeds:
        px, py = int(x - origin[0]), int(y - origin[1])
        if 0 <= px < w and 0 <= py < h and solid[py, px]:
            stack.append((py, px))
    while stack:
        y, x = stack.pop()
        if keep[y, x]:
            continue
        keep[y, x] = True
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                ny, nx = y + dy, x + dx
                if 0 <= ny < h and 0 <= nx < w and solid[ny, nx] and not keep[ny, nx]:
                    stack.append((ny, nx))
    return keep


def bleed(rgb, alpha, steps=4):
    """Partly transparent pixels take the colour of the nearest opaque pixel (the matte left sheet colours there)."""
    known = alpha >= 0.999
    rgb = rgb.copy()
    for _ in range(steps):
        if known.all():
            break
        total = np.zeros_like(rgb)
        count = np.zeros(alpha.shape)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                shifted_known = np.roll(np.roll(known, dy, 0), dx, 1)
                shifted_rgb = np.roll(np.roll(rgb, dy, 0), dx, 1)
                total += shifted_rgb * shifted_known[..., None]
                count += shifted_known
        grow = ~known & (count > 0)
        rgb[grow] = total[grow] / count[grow][:, None]
        known = known | grow
    return rgb


class Sheet:
    def __init__(self, path, recipe):
        data = np.array(Image.open(path).convert("RGBA")).astype(np.float64)
        self.rgb = data[..., :3]
        self.alpha = matte(data[..., 3], *recipe["matte"])

    def crop(self, rect):
        x0, y0, x1, y1 = rect
        return self.rgb[y0:y1, x0:x1].copy(), self.alpha[y0:y1, x0:x1].copy()


def select(sheet, spec):
    """The part's pixels in its rectangle: colour (h, w, 3) and coverage (h, w) in 0..1."""
    rect = spec["rect"]
    origin = rect[:2]
    rgb, alpha = sheet.crop(rect)
    size = (rect[2] - rect[0], rect[3] - rect[1])
    if "seeds" in spec and not spec.get("seeds_last"):
        alpha *= component(alpha, spec["seeds"], origin)
    if "keep" in spec:
        keep = polygon_mask(size, spec["keep"], origin)
        if spec.get("keep_feather"):
            # Soft edge where the part overlaps a neighbour of the same cloth (hip, knee): no hard seam line.
            soft = Image.fromarray((keep * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(spec["keep_feather"]))
            alpha *= np.array(soft).astype(np.float64) / 255.0
        else:
            alpha *= keep
    if "cut" in spec:
        alpha *= ~polygon_mask(size, spec["cut"], origin)
    for rule in spec.get("drop", []):
        # In the rule's area, drop the listed colour classes, or with "keep" everything but the listed classes and
        # "near" classes within a radius of kept pixels (a ribbon's gold edge, outlines along the hair).
        found = classes(rgb)
        area = polygon_mask(size, rule["area"], origin) if "area" in rule else np.ones(alpha.shape, bool)
        if "keep" in rule:
            kept = np.zeros(alpha.shape, bool)
            for name in rule["keep"]:
                kept |= found[name]
            kept &= alpha > 0
            for name, others, radius in rule.get("near", []):
                anchor = np.zeros(alpha.shape, bool)
                for other in others:
                    anchor |= found[other] & (alpha > 0)
                grown = Image.fromarray((anchor * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(radius * 2 + 1))
                kept |= found[name] & (np.array(grown) > 0)
            alpha *= ~area | kept
        else:
            hit = np.zeros(alpha.shape, bool)
            for name in rule["classes"]:
                hit |= found[name]
            alpha *= ~(area & hit)
    if spec.get("seeds_last"):
        # After colour drops: keep only the pieces connected to the seeds (no stray outline bits).
        alpha *= component(alpha, spec["seeds"], origin)
    for layer in spec.get("overlays", []):
        rgb, alpha = overlay(sheet, rgb, alpha, layer, origin)
    rgb = bleed(rgb, alpha)
    return rgb, alpha


def overlay(sheet, rgb, alpha, layer, origin):
    """Pastes a scaled piece of another drawing (an expression face) into the part, inside a feathered area."""
    src_rgb, src_alpha = sheet.crop(layer["rect"])
    scale = float(layer["scale"])
    size = (max(1, round(src_rgb.shape[1] * scale)), max(1, round(src_rgb.shape[0] * scale)))
    image = Image.fromarray(np.dstack([src_rgb, src_alpha * 255]).clip(0, 255).astype(np.uint8), "RGBA")
    image = image.resize(size, Image.LANCZOS)
    piece = np.array(image).astype(np.float64)
    # Where the overlay's anchor (sheet pixels of its own rect) lands in this part (sheet pixels of the part).
    ax, ay = layer["anchor"]
    tx, ty = layer["to"]
    left = round(tx - origin[0] - (ax - layer["rect"][0]) * scale)
    top = round(ty - origin[1] - (ay - layer["rect"][1]) * scale)
    h, w = alpha.shape
    area = Image.fromarray((polygon_mask((w, h), layer["area"], origin) * 255).astype(np.uint8))
    feather = float(layer.get("feather", 1.5))
    weight = np.array(area.filter(ImageFilter.GaussianBlur(feather))).astype(np.float64) / 255.0
    placed_rgb = np.zeros_like(rgb)
    placed_alpha = np.zeros_like(alpha)
    y0, x0 = max(0, top), max(0, left)
    y1, x1 = min(h, top + piece.shape[0]), min(w, left + piece.shape[1])
    if y1 > y0 and x1 > x0:
        placed_rgb[y0:y1, x0:x1] = piece[y0 - top:y1 - top, x0 - left:x1 - left, :3]
        placed_alpha[y0:y1, x0:x1] = piece[y0 - top:y1 - top, x0 - left:x1 - left, 3] / 255.0
    weight *= placed_alpha
    rgb = rgb * (1.0 - weight[..., None]) + placed_rgb * weight[..., None]
    alpha = np.maximum(alpha, weight)
    return rgb, alpha


def kit_mask(rgb, alpha, spec, origin, recipe):
    """RGB mask (main, accent, pants) and the colour with kit areas turned to shaded neutral grey."""
    rules = spec.get("kit", {})
    mask = np.zeros(rgb.shape)
    if not rules:
        return rgb, mask
    found = classes(rgb)
    size = (rgb.shape[1], rgb.shape[0])
    out = rgb.copy()
    lum = luminance(rgb)
    for channel, name in enumerate(["main", "accent", "pants"]):
        if name not in rules:
            continue
        rule = rules[name]
        hit = np.zeros(alpha.shape, bool)
        for cls in rule["classes"]:
            hit |= found[cls]
        if "area" in rule:
            hit &= polygon_mask(size, rule["area"], origin)
        hit &= alpha > 0
        reference = float(recipe["kit_reference"][name])
        ratio = lum[hit] / reference
        # Shadows keep their ratio to the reference shade; highlights are softened (the shader lifts them to white).
        grey = np.where(ratio <= 1.0, NEUTRAL * ratio, NEUTRAL * (1.0 + (ratio - 1.0) * recipe["highlight"]))
        out[hit] = np.clip(grey, 0, 255)[:, None]
        mask[hit, channel] = 255
    return out, mask


def transform(rgb, alpha, mask, spec, out_scale):
    """Rotates about the pivot, then resamples to PNG pixels. Returns images and a point mapper."""
    rect = spec["rect"]
    origin = np.array(rect[:2], np.float64)
    color = Image.fromarray(np.dstack([rgb, alpha * 255]).clip(0, 255).astype(np.uint8), "RGBA")
    kit = Image.fromarray(mask.astype(np.uint8), "RGB")
    angle = float(spec.get("rotate", 0.0))
    w, h = color.size
    center = np.array([w / 2.0, h / 2.0])
    if angle:
        color = color.rotate(angle, Image.BICUBIC, expand=True)
        kit = kit.rotate(angle, Image.BILINEAR, expand=True)
    new_center = np.array([color.size[0] / 2.0, color.size[1] / 2.0])
    radians = math.radians(angle)
    k = spec["k"]
    kx, ky = (k, k) if not isinstance(k, list) else k
    fx, fy = kx * out_scale, ky * out_scale
    size = (max(1, round(color.size[0] * fx)), max(1, round(color.size[1] * fy)))
    if spec.get("flip"):
        color = color.transpose(Image.FLIP_LEFT_RIGHT)
        kit = kit.transpose(Image.FLIP_LEFT_RIGHT)
    color = color.resize(size, Image.LANCZOS)
    kit = kit.resize(size, Image.BILINEAR)
    sx, sy = size[0] / float(color.size[0] or 1), size[1] / float(color.size[1] or 1)

    def point(p):
        local = np.array(p, np.float64) - origin - center
        # PIL rotates counter-clockwise on screen (y down): x' = x cos + y sin, y' = -x sin + y cos.
        rotated = np.array([local[0] * math.cos(radians) + local[1] * math.sin(radians),
                            -local[0] * math.sin(radians) + local[1] * math.cos(radians)]) + new_center
        if spec.get("flip"):
            rotated[0] = (size[0] / fx) - rotated[0]
        return [round(float(rotated[0] * fx), 1), round(float(rotated[1] * fy), 1)]

    return color, kit, point, (fx, fy)


def build(recipe, out, report):
    sheets = {}
    scale = float(recipe["scale"])
    settings = {"pivots": {}, "tips": {}, "show": recipe.get("show", {})}
    if recipe.get("rig"):
        settings["rig"] = recipe["rig"]
    lines = []
    for name, spec in recipe["parts"].items():
        if name.startswith("_"):
            continue
        spec = dict(recipe["parts"][spec["like"]], **{k: v for k, v in spec.items() if k != "like"}) if "like" in spec else spec
        view, part = name.split("/")
        file = spec.get("sheet", recipe["sheet"])
        if file not in sheets:
            sheets[file] = Sheet(SOURCE / file, recipe)
        rgb, alpha = select(sheets[file], spec)
        rgb, mask = kit_mask(rgb, alpha, spec, spec["rect"][:2], recipe)
        color, kit, point, factor = transform(rgb, alpha, mask, spec, scale)
        folder = out / view
        folder.mkdir(parents=True, exist_ok=True)
        color.save(folder / f"{part}.png", optimize=True)
        if spec.get("kit"):
            kit.save(folder / f"{part}_mask.png", optimize=True)
        elif (folder / f"{part}_mask.png").exists():
            (folder / f"{part}_mask.png").unlink()
        settings["pivots"][name] = point(spec["pivot"])
        if "tip" in spec:
            settings["tips"][name] = point(spec["tip"])
        upscale = max(factor)
        lines.append(f"{name:28s} {color.size[0]:4d}x{color.size[1]:<4d} resample x{factor[0]:.2f}/{factor[1]:.2f}"
                     f"{'  UPSCALED' if upscale > 1.05 else ''}")
    # A part dropped from the recipe leaves no stale image behind (the folder is entirely generated here).
    built = {f"{name}.png" for name in settings["pivots"]} | {f"{name}_mask.png" for name in settings["pivots"]}
    for view in ("front", "back", "side"):
        for file in sorted((out / view).glob("*.png")) if (out / view).exists() else []:
            if f"{view}/{file.name}" not in built:
                file.unlink()
                Path(str(file) + ".import").unlink(missing_ok=True)
                lines.append(f"removed {view}/{file.name}")
    (out / "skin.json").write_text(json.dumps(settings, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    text = "\n".join(lines)
    print(text)
    if report:
        Path(report).write_text(text + "\n", encoding="utf-8")


def source_map(recipe, path, file=""):
    """A parts sheet with the rectangle and name of every part cut from it drawn on it, for art review."""
    file = file or recipe["sheet"]
    sheet = Image.open(SOURCE / file).convert("RGBA")
    back = Image.new("RGBA", sheet.size, (92, 112, 96, 255))
    back.alpha_composite(sheet)
    draw = ImageDraw.Draw(back)
    colors = {"front": (255, 214, 64, 255), "back": (96, 200, 255, 255), "side": (255, 120, 200, 255)}
    seen = {}
    for name, spec in recipe["parts"].items():
        if name.startswith("_") or "like" in spec or spec.get("sheet", recipe["sheet"]) != file:
            continue
        rect = tuple(spec["rect"])
        view = name.split("/")[0]
        offset = seen.get(rect, 0)
        seen[rect] = offset + 1
        draw.rectangle(rect, outline=colors[view], width=2)
        draw.text((rect[0] + 3, rect[1] + 2 + offset * 11), name, fill=colors[view], stroke_width=2, stroke_fill=(0, 0, 0, 255))
        for layer in spec.get("overlays", []):
            draw.rectangle(tuple(layer["rect"]), outline=(140, 255, 140, 255), width=2)
            draw.text((layer["rect"][0] + 3, layer["rect"][3] - 13), "face -> " + name, fill=(140, 255, 140, 255),
                      stroke_width=2, stroke_fill=(0, 0, 0, 255))
    back.convert("RGB").save(path, quality=90)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(ROOT / "assets/characters/rig/encore"))
    parser.add_argument("--report", default="")
    parser.add_argument("--source-map", default="")
    parser.add_argument("--sheet", default="", help="with --source-map: which parts sheet (default: the recipe's)")
    args = parser.parse_args()
    recipe = json.loads(RECIPE.read_text(encoding="utf-8"))
    if args.source_map:
        source_map(recipe, args.source_map, args.sheet)
        return
    build(recipe, Path(args.out), args.report)


if __name__ == "__main__":
    main()
