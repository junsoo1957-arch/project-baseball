"""PB-VISUAL-002: copies the ballpark plates and character frame sets into the game and writes their anchors.

  python3 tools/visual2/export_game.py --plates <render_plates out> --frames <render_frames out> [--root .]

Writes
  assets/stadiums/v2/direct.webp, broadcast.webp     the plates (direct downscaled to --direct-width)
  assets/characters/v2/<set>.webp, <set>_mask.png, <set>.json   frame atlases (lossless) and their data
  data/ui/v2_park.json                                the direct park: image size and anchors as image shares
  data/ui/stadium_venues.json                         the dusk_v2 broadcast venue (anchors as shares)
Anchor shares are relative to the plate's own render size, so a downscaled plate keeps them.
"""
import argparse
import json
import os
import shutil

import numpy as np
from PIL import Image

DIRECT_KEYS = ("plate", "plate_front", "rubber", "zone_top_left", "zone_top_right", "zone_bottom_left",
               "zone_bottom_right", "zone_centre", "batter_feet", "batter_head", "pitcher_feet", "pitcher_head",
               "catcher", "fence_centre")
POSITIONS = {"1B": "fielder_1B", "2B": "fielder_2B", "SS": "fielder_SS", "3B": "fielder_3B", "LF": "fielder_LF",
             "CF": "fielder_CF", "RF": "fielder_RF", "P": "pitcher_feet", "C": "catcher"}


def share(anchor, size, crop=(0.0, 1.0)):
    """Anchor as a share of the image, after a vertical crop to the shares crop[0]..crop[1]."""
    y = (anchor[1] / size[1] - crop[0]) / (crop[1] - crop[0])
    return [round(anchor[0] / size[0], 4), round(y, 4)]


def grade(img, saturation, hue_range=(0.17, 0.45)):
    """Raises the saturation of the grass hues (the dusk light greys them) without touching sky, clay or crowd."""
    if saturation == 1.0:
        return img
    hsv = np.array(img.convert("HSV")).astype(float)
    hue = hsv[..., 0] / 255.0
    weight = np.clip(1.0 - np.abs(hue - sum(hue_range) / 2) / ((hue_range[1] - hue_range[0]) / 2), 0, 1)
    hsv[..., 1] = np.clip(hsv[..., 1] * (1.0 + (saturation - 1.0) * np.minimum(weight * 2.0, 1.0)), 0, 255)
    return Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGB")


def write_venue(path, venue, default=None, name="dusk_v2"):
    """Adds (or replaces) one venue as the last entry of stadium_venues.json and leaves the other lines as they are
    (the file is hand formatted). Each key of the venue goes on its own line with its value inline."""
    text = open(path, encoding="utf-8").read()
    close = text.rindex("\n  }\n}")
    start = text.find(',\n    "%s": ' % name)
    if start >= 0:
        text = text[:start] + text[close:]
        close = start
    lines = ['    "%s": {' % name]
    keys = list(venue)
    for i, key in enumerate(keys):
        value = json.dumps(venue[key], ensure_ascii=False, separators=(", ", ": "))
        lines.append('      "%s": %s%s' % (key, value, "," if i < len(keys) - 1 else ""))
    lines.append("    }")
    text = text[:close] + ",\n" + "\n".join(lines) + text[close:]
    if default:
        text = text.replace(json.dumps(json.loads(text)["broadcast"]), json.dumps(default), 1)
    data = json.loads(text)
    assert data["venues"][name] == json.loads(json.dumps(venue)) and (not default or data["broadcast"] == default)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--plates", required=True)
    ap.add_argument("--frames", required=True)
    ap.add_argument("--root", default=".")
    ap.add_argument("--direct-width", type=int, default=2048)
    ap.add_argument("--broadcast-width", type=int, default=1800)
    ap.add_argument("--venue", default="tools/visual2/venue_v2.json")
    args = ap.parse_args()
    root = args.root
    plates = json.load(open(os.path.join(args.plates, "plates.json")))
    stadium_dir = os.path.join(root, "assets/stadiums/v2")
    os.makedirs(stadium_dir, exist_ok=True)
    venue_cfg = json.load(open(os.path.join(root, args.venue)))
    for name, width in (("direct", args.direct_width), ("broadcast", args.broadcast_width)):
        img = Image.open(os.path.join(args.plates, "plate_%s.png" % name)).convert("RGB")
        crop = venue_cfg[name].get("crop_y", [0.0, 1.0])
        img = img.crop((0, round(crop[0] * img.height), img.width, round(crop[1] * img.height)))
        img = grade(img, float(venue_cfg.get("grass_saturation", 1.0)))
        if img.width != width:
            img = img.resize((width, round(img.height * width / img.width)), Image.LANCZOS)
        img.save(os.path.join(stadium_dir, name + ".webp"), quality=90, method=6)
        print("plate", name, img.size)

    direct = plates["direct"]
    park = {"schema_version": 1,
            "_about": "PB-VISUAL-002 direct batting park (tools/visual2/export_game.py). size is the render size the "
                      "character frames are in; anchors are shares of the image. The image covers the screen height "
                      "and shows at least min_visible_x of its width around focus_x; zone_half_units is the batting "
                      "config's zone half size, so the drawn zone is the rendered one.",
            "texture": "res://assets/stadiums/v2/direct.webp", "size": direct["size"]}
    park.update({k: v for k, v in venue_cfg["direct"].items() if k != "crop_y"})
    park["anchors"] = {k: share(direct["anchors"][k], direct["size"]) for k in DIRECT_KEYS}
    with open(os.path.join(root, "data/ui/v2_park.json"), "w") as f:
        json.dump(park, f, indent=1)
        f.write("\n")

    broadcast = plates["broadcast"]
    a, size = broadcast["anchors"], broadcast["size"]
    crop = venue_cfg["broadcast"].get("crop_y", [0.0, 1.0])
    venue = {"label": "Dusk ballpark (PB-VISUAL-002 render)", "texture": "res://assets/stadiums/v2/broadcast.webp"}
    venue.update({k: v for k, v in venue_cfg["broadcast"].items() if k != "crop_y"})
    venue["bases"] = [share(a[k], size, crop) for k in ("first", "second", "third", "plate")]
    venue["fielders"] = {pos: share(a[key], size, crop) for pos, key in POSITIONS.items()}
    venue["batter_box"] = share(a["batter_feet"], size, crop)
    venue["umpire"] = share(a["umpire"], size, crop)
    venue["fence_y"] = share(a["fence_centre"], size, crop)[1]
    write_venue(os.path.join(root, "data/ui/stadium_venues.json"), venue, venue_cfg.get("broadcast_default"))

    char_dir = os.path.join(root, "assets/characters/v2")
    os.makedirs(char_dir, exist_ok=True)
    for entry in sorted(os.listdir(args.frames)):
        if not entry.endswith(".json"):
            continue
        name = entry[:-5]
        data = json.load(open(os.path.join(args.frames, entry)))
        atlas = Image.open(os.path.join(args.frames, data["atlas"]))
        atlas.save(os.path.join(char_dir, name + ".webp"), lossless=True, method=6)
        shutil.copy(os.path.join(args.frames, data["mask"]), os.path.join(char_dir, name + "_mask.png"))
        data["atlas"] = name + ".webp"
        data["mask"] = name + "_mask.png"
        with open(os.path.join(char_dir, entry), "w") as f:
            json.dump(data, f, separators=(",", ":"))
        print("frames", name, len(data["frames"]), atlas.size)


if __name__ == "__main__":
    main()
