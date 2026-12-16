"""Renders the PB-VISUAL-002 ballpark plates and projects their anchors.

Usage (Blender's Python module, `pip install bpy==5.3.1 pillow`):
  python tools/visual2/render_plates.py --config tools/visual2/visual2.json --work <dir> --out <dir>
      [--only direct,broadcast] [--scale 0.25] [--samples 16]
"""
import argparse
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ballpark  # noqa: E402
import bpy  # noqa: E402


def glow(path):
    """A soft bloom around the lamps and boards, as a phone camera would see them."""
    from PIL import Image, ImageChops, ImageFilter
    img = Image.open(path).convert("RGBA")
    rgb = img.convert("RGB")
    lum = rgb.convert("L").point(lambda v: max(0, v - 246) * 28)
    bright = Image.composite(rgb, Image.new("RGB", rgb.size), lum)
    halo = bright.filter(ImageFilter.GaussianBlur(max(2, rgb.width // 160)))
    wide = bright.filter(ImageFilter.GaussianBlur(max(6, rgb.width // 40)))
    out = ImageChops.add(rgb, ImageChops.multiply(halo, Image.new("RGB", rgb.size, (150, 140, 120))))
    out = ImageChops.add(out, ImageChops.multiply(wide, Image.new("RGB", rgb.size, (70, 60, 70))))
    out.putalpha(img.getchannel("A"))
    out.save(path)


def anchors(scene, cam, size, cfg):
    field = cfg["field"]
    base = field["base_distance"] / math.sqrt(2.0)
    low, high = field["zone"]  # the strike zone's bottom and top (metres), scaled to the SD batter
    bx, by = cfg["players"]["batter"]["position"][:2]
    points = {
        "plate": (0.0, 0.0, 0.0),
        "plate_front": (0.0, 0.216, 0.0),
        "rubber": (0.0, field["rubber_y"], field["mound_height"]),
        "first": (base, base, 0.0), "second": (0.0, 2 * base, 0.0), "third": (-base, base, 0.0),
        "zone_top_left": (-0.216, 0.0, high), "zone_top_right": (0.216, 0.0, high),
        "zone_bottom_left": (-0.216, 0.0, low), "zone_bottom_right": (0.216, 0.0, low),
        "zone_centre": (0.0, 0.0, (low + high) / 2),
        "batter_feet": (bx, by, 0.0), "batter_head": (bx, by, 1.55),
        "pitcher_feet": (0.0, field["rubber_y"] - 0.2, field["mound_height"]),
        "pitcher_head": (0.0, field["rubber_y"] - 0.2, field["mound_height"] + 1.5),
        "catcher": (0.0, -1.1, 0.0), "umpire": (0.0, -2.1, 0.0),
        "fielder_1B": (16.5, 25.0, 0.0), "fielder_2B": (7.5, 36.0, 0.0), "fielder_SS": (-7.5, 36.0, 0.0),
        "fielder_3B": (-16.5, 25.0, 0.0), "fielder_LF": (-30.0, 76.0, 0.0), "fielder_CF": (0.0, 92.0, 0.0),
        "fielder_RF": (30.0, 76.0, 0.0), "fence_centre": (0.0, field["fence_centre"], 0.0),
    }
    return {k: ballpark.project(scene, cam, v, size) for k, v in points.items()}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True)
    parser.add_argument("--work", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--only", default="")
    parser.add_argument("--scale", type=float, default=1.0)
    parser.add_argument("--samples", type=int, default=0)
    args = parser.parse_args(argv)
    cfg = json.load(open(args.config))
    os.makedirs(args.out, exist_ok=True)
    park = ballpark.build(cfg, args.work, args.samples or None)
    scene = park["scene"]
    listing = os.path.join(args.out, "plates.json")
    # Keep the other camera's entry when only one plate is rendered again.
    result = json.load(open(listing)) if args.only and os.path.exists(listing) else {}
    for name, cam in park["cameras"].items():
        if args.only and name not in args.only.split(","):
            continue
        size = cfg["cameras"][name]["size"]
        scene.camera = cam
        scene.render.resolution_x = int(size[0] * args.scale)
        scene.render.resolution_y = int(size[1] * args.scale)
        scene.render.resolution_percentage = 100
        path = os.path.join(args.out, "plate_%s.png" % name)
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        glow(path)
        result[name] = {"size": size, "anchors": anchors(scene, cam, size, cfg)}
        print("rendered", path)
    json.dump(result, open(listing, "w"), indent=1)


if __name__ == "__main__":
    main()
