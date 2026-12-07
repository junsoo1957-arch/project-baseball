"""Make the low-resolution broadcast ("stage") folder of a character skin (PB-CHAR-002).

The broadcast stage draws characters about 60-90 px tall, so it uses a half-resolution copy of each skin. Without a
stage folder the game shrinks the full art when it builds the sheet; a stage folder skips that work at run time
and is the place for hand-tuned small art (thicker outlines, fewer details) when the artist provides it.

Every <root>/<view>/<part>.png is reduced by --ratio (colour with premultiplied alpha, masks with box filtering)
into <out>/<view>/, and pivots and tips in <root>/skin.json are scaled into <out>/skin.json; show rules are kept.
Add the folder to the skin in the manifest:  "stage": {"root": "res://<out>", "scale": <skin scale * ratio>}.
Usage: python3 tools/make_stage_skin.py <root> [--out <root>/stage] [--ratio 0.5]
"""
import argparse
import json
from pathlib import Path

from PIL import Image

VIEWS = ("front", "back", "side")


def reduce(image, ratio, mask):
    size = (max(1, round(image.width * ratio)), max(1, round(image.height * ratio)))
    if mask:
        return image.convert("RGB").resize(size, Image.Resampling.BOX)
    return image.convert("RGBA").convert("RGBa").resize(size, Image.Resampling.LANCZOS).convert("RGBA")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("root")
    parser.add_argument("--out")
    parser.add_argument("--ratio", type=float, default=0.5)
    args = parser.parse_args()
    if not 0.0 < args.ratio < 1.0:
        parser.error("--ratio must be between 0 and 1")
    root = Path(args.root)
    out = Path(args.out) if args.out else root / "stage"
    count = 0
    for view in VIEWS:
        if not (root / view).is_dir():
            continue
        (out / view).mkdir(parents=True, exist_ok=True)
        for path in sorted((root / view).glob("*.png")):
            reduce(Image.open(path), args.ratio, path.stem.endswith("_mask")).save(out / view / path.name, optimize=True)
            count += 1
    settings_path = root / "skin.json"
    settings = json.loads(settings_path.read_text(encoding="utf-8")) if settings_path.exists() else {}
    for table in ("pivots", "tips"):
        if table in settings:
            settings[table] = {key: [round(v * args.ratio, 2) for v in point] for key, point in settings[table].items()}
    (out / "skin.json").write_text(json.dumps(settings, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {count} images and skin.json to {out}")


if __name__ == "__main__":
    main()
