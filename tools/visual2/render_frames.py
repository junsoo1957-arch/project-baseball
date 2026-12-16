"""PB-VISUAL-002 character frames: the common player rendered through the ballpark cameras under the same lights.

Each frame is a beauty render (transparent film, the ground as a shadow catcher, so the frame carries its own soft
tower shadow) and a half-size mask render (R team colour, G skin, B hair). Frames are cropped to their pixels and
packed into one atlas per clip set with a JSON of rectangles, offsets and projected anchors.

  python tools/visual2/render_frames.py --config tools/visual2/visual2.json --work <dir> --out <dir>
      [--only batter,pitcher,broadcast] [--samples 48] [--step 1] [--clips front/run,...] [--times 0,1.165]

Direct sets (batter, pitcher) are in plate pixels of the direct camera at --scale (offsets and anchors in full
plate pixels). Broadcast sets are figures at a canonical spot, stored relative to the feet in units of the
standing height.
"""
import argparse
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from bpy_extras.object_utils import world_to_camera_view  # noqa: E402
from mathutils import Vector  # noqa: E402
from PIL import Image  # noqa: E402

import ballpark  # noqa: E402
import character  # noqa: E402
import poses  # noqa: E402
import sdrig  # noqa: E402

LOOKS = {
    "batter": {"headwear": "helmet", "bat": True, "glove": False, "elbow_guard": True},
    "pitcher": {"headwear": "cap", "bat": False, "glove": True, "elbow_guard": False},
    "fielder": {"headwear": "cap", "bat": False, "glove": True, "elbow_guard": False},
    "catcher": {"headwear": "helmet", "flap": "none", "bat": False, "glove": True, "elbow_guard": False,
                "catcher_gear": True},
    "runner": {"headwear": "helmet", "bat": False, "glove": False, "elbow_guard": True},
    "umpire": {"headwear": "cap", "bat": False, "glove": False, "elbow_guard": False, "uniform": "umpire",
               "hair_style": "short"},
}
# Broadcast sets: role -> (view, clips). Views: front faces the camera, back faces centre field, side faces right.
BROADCAST = {
    "fielder": ("front", ["front/idle", "front/ready", "front/catch", "front/throw", "front/run"]),
    "pitcher": ("front", ["front/set", "front/pitch", "front/catch", "front/throw", "front/run"]),
    "batter": ("back", ["back/stance", "back/swing", "back/slump"]),
    "catcher": ("back", ["back/crouch", "back/catch"]),
    "umpire": ("back", ["back/umpire"]),
    "runner": ("side", ["side/run", "side/lead"]),
}
VIEW_YAW = {"front": 0.0, "back": 180.0, "side": 90.0}


def stage(cfg, work, samples):
    scene = ballpark.reset()
    field = cfg["field"]
    shading = ballpark.Shading(cfg)
    boards = os.path.join(work, "boards")
    ballpark.paint_boards(boards)
    lights = ballpark.collection("Lights")
    ballpark.light_towers(field, shading, lights, boards, cfg)
    ballpark.fill_lights(cfg, lights)
    ballpark.sky(cfg)
    tex = os.path.join(work, "field")
    bounds = json.load(open(os.path.join(tex, "field_bounds.json")))
    ground = ballpark.ground(shading, {"far": os.path.join(tex, "field_far.png"),
                                       "near": os.path.join(tex, "field_near.png")}, bounds, None)
    mound = ballpark.mound(field, ground.data.materials[0], None)
    for obj in (ground, mound):
        obj.is_shadow_catcher = True
    for obj in scene.objects:
        if obj.type == "MESH" and not obj.is_shadow_catcher:
            obj.visible_camera = False
    ballpark.render_settings(cfg, samples)
    scene.render.film_transparent = True
    # Only the character changes between frames: keep the rest of the scene's render data.
    scene.render.use_persistent_data = True
    cams = {name: ballpark.camera(name, spec, None) for name, spec in cfg["cameras"].items()}
    return scene, cams


def projected_box(scene, cam, player, size, margin=0.04):
    pts = []
    for entry in player.objects:
        obj = entry["obj"]
        if obj.hide_render:
            continue
        co = np.empty(len(obj.data.vertices) * 3, np.float32)
        obj.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)[::7]
        pts.append(co)
    pts = np.concatenate(pts)
    lo, hi = pts.min(axis=0), pts.max(axis=0)
    # The shadow falls on the ground around the feet.
    lo[:2] -= 0.6
    hi[:2] += 0.6
    corners = [(x, y, z) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (max(lo[2], 0.0), hi[2])]
    proj = [world_to_camera_view(scene, cam, Vector(c)) for c in corners]
    xs = [p.x for p in proj]
    ys = [1 - p.y for p in proj]
    return (max(0.0, min(xs) - margin), max(0.0, min(ys) - margin), min(1.0, max(xs) + margin),
            min(1.0, max(ys) + margin))


def project(scene, cam, point, size):
    p = world_to_camera_view(scene, cam, Vector(point))
    return [float(p.x * size[0]), float((1 - p.y) * size[1])]


def render(scene, player, path, box, size):
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.use_border = True
    scene.render.use_crop_to_border = True
    scene.render.border_min_x, scene.render.border_max_x = box[0], box[2]
    scene.render.border_min_y, scene.render.border_max_y = 1 - box[3], 1 - box[1]
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    player.render_mask(scene, path.replace(".png", "_mask.png"))


def contact_shadow(scene, cam, size, box, img, mask, feet, radius=0.6):
    """Keeps the rendered shadow only near the feet: the tower shadows run long in every direction and would make
    every frame several times the character's size. Character pixels (the mask render's alpha) stay whole; shadow
    pixels fade out over an ellipse of `radius` metres on the ground around the feet."""
    rgba = np.array(img).astype(np.float32)
    body = np.array(mask.convert("RGBA").resize(img.size, Image.BILINEAR))[..., 3].astype(np.float32) / 255.0
    ground = [project(scene, cam, (feet[0] + dx, feet[1] + dy, feet[2]), size)
              for dx, dy in ((-radius, 0), (radius, 0), (0, -radius), (0, radius))]
    xs = [g[0] for g in ground]
    ys = [g[1] for g in ground]
    centre = project(scene, cam, feet, size)
    rx = max((max(xs) - min(xs)) / 2, 1.0)
    ry = max((max(ys) - min(ys)) / 2, 1.0)
    yy, xx = np.mgrid[0:img.height, 0:img.width]
    d = np.sqrt(((xx + box[0] * size[0] - centre[0]) / rx) ** 2 + ((yy + box[1] * size[1] - centre[1]) / ry) ** 2)
    keep = np.clip((1.0 - d) / 0.45, 0.0, 1.0)
    keep = keep * keep * (3 - 2 * keep)
    alpha = rgba[..., 3] / 255.0
    rgba[..., 3] = np.maximum(alpha * np.maximum(keep, body), np.minimum(alpha, body)) * 255.0
    return Image.fromarray(np.clip(rgba + 0.5, 0, 255).astype(np.uint8), "RGBA")


def trim(img, mask):
    """Crops a frame to its visible pixels. Returns (image, mask, left, top)."""
    a = np.array(img)[..., 3]
    ys, xs = np.nonzero(a > 6)
    if len(xs) == 0:
        return img.crop((0, 0, 1, 1)), mask.crop((0, 0, 1, 1)), 0, 0
    x0, y0, x1, y1 = max(xs.min() - 1, 0), max(ys.min() - 1, 0), min(xs.max() + 2, img.width), min(ys.max() + 2,
                                                                                                    img.height)
    return img.crop((x0, y0, x1, y1)), mask.crop((x0, y0, x1, y1)), x0, y0


def pack(frames, out_png, out_mask, max_width=4096, pad=2, mask_scale=0.5):
    """Shelf packing; returns rectangles [x, y, w, h] in atlas pixels."""
    order = sorted(range(len(frames)), key=lambda i: -frames[i]["image"].height)
    x = y = shelf = 0
    rects = [None] * len(frames)
    width = 0
    for i in order:
        w, h = frames[i]["image"].size
        if x + w + pad > max_width:
            x, y, shelf = 0, y + shelf + pad, 0
        rects[i] = [x, y, w, h]
        x += w + pad
        width = max(width, x)
        shelf = max(shelf, h)
    height = y + shelf
    width = int(math.ceil(width / 4) * 4)
    height = int(math.ceil(height / 4) * 4)
    atlas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    masks = Image.new("RGB", (max(1, int(width * mask_scale)), max(1, int(height * mask_scale))), (0, 0, 0))
    for frame, (fx, fy, fw, fh) in zip(frames, rects):
        atlas.paste(frame["image"], (fx, fy))
        m = frame["mask"].convert("RGB").resize((max(1, int(fw * mask_scale)), max(1, int(fh * mask_scale))),
                                                Image.BILINEAR)
        masks.paste(m, (int(fx * mask_scale), int(fy * mask_scale)))
    atlas.save(out_png, optimize=True)
    masks.save(out_mask, optimize=True)
    return rects, atlas.size


def times_for(name, args):
    if args.times:
        return [round(float(v), 4) for v in args.times.split(",")]
    # Denser frames where the motion is fast (stride to finish; leg lift to follow-through).
    if name == "batter":
        # The stance barely moves (0.09 s); the swing and follow-through move the head fastest (1/32 s up to 1.7 s),
        # the recovery to the stance (poses.RECOVER) at 1/24 s while it is quick, then a few frames as it settles.
        t = list(np.arange(0.0, 0.74, 0.09)) + list(np.arange(0.74, 1.7, 1 / 32)) \
            + list(np.arange(1.7, 2.2, 1 / 24)) + [2.25, 2.32, 2.4, 2.5]
    elif name == "pitcher":
        t = list(np.arange(0.0, 1.75, 0.25)) + list(np.arange(1.75, 2.8, 1 / 20)) + list(np.arange(2.8, 3.45, 1 / 32)) \
            + list(np.arange(3.45, 5.961, 0.1))
    else:
        raise ValueError(name)
    t = [round(float(v), 4) for v in t][:: args.step]
    return t


def direct_set(name, cfg, args, scene, cams):
    cam = cams["direct"]
    scene.camera = cam
    spec = cfg["cameras"]["direct"]
    full = spec["size"]
    size = (int(full[0] * args.scale), int(full[1] * args.scale))
    look = dict(LOOKS[name])
    player = character.Character(look, args.work, name="V2" + name.title())
    placement = cfg["players"][name]
    player.place(placement["position"], placement["yaw"], placement.get("scale", 1.0))
    sample = poses.swing_game if name == "batter" else poses.pitch_game
    times = times_for(name, args)
    solved = [(t,) + tuple(sdrig.solve(sample(t))) for t in times]
    frames = []
    tmp = os.path.join(args.work, "frames_" + name)
    os.makedirs(tmp, exist_ok=True)
    for index, (t, g, anchors) in enumerate(solved):
        player.pose(g, anchors)
        # Each frame renders only its own projected bounds (with room for the shadow).
        union = projected_box(scene, cam, player, size)
        path = os.path.join(tmp, "t%05d.png" % round(t * 10000))  # keyed by time, so --reuse survives new times
        if not (args.reuse and os.path.exists(path)):
            render(scene, player, path, union, size)
        img = Image.open(path).convert("RGBA")
        mask = Image.open(path.replace(".png", "_mask.png"))
        feet = (player.to_world(anchors["ankle_l"]) + player.to_world(anchors["ankle_r"])) / 2
        feet[2] = placement["position"][2]
        img = contact_shadow(scene, cam, size, union, img, mask, tuple(feet))
        img, mask, left, top = trim(img, mask)
        origin = [union[0] * size[0] + left, union[1] * size[1] + top]
        marks = {}
        for key in ("sweet", "tip", "knob", "hand_l", "hand_r", "head", "pelvis", "ankle_l", "ankle_r"):
            if key in ("sweet", "tip", "knob") and not anchors.get("bat"):
                continue
            marks[key] = [v / args.scale for v in project(scene, cam, player.to_world(anchors[key]), size)]
        feet = (player.to_world(anchors["ankle_l"]) + player.to_world(anchors["ankle_r"])) / 2
        feet[2] = placement["position"][2]
        marks["feet"] = [v / args.scale for v in project(scene, cam, feet, size)]
        frames.append({"t": t, "image": img, "mask": mask, "origin": [o / args.scale for o in origin],
                       "anchors": marks})
    write_set(name, frames, args, {"camera": "direct", "scale": args.scale, "plate_size": full})


def write_set(name, frames, args, meta):
    os.makedirs(args.out, exist_ok=True)
    png = os.path.join(args.out, name + ".png")
    mask_png = os.path.join(args.out, name + "_mask.png")
    rects, atlas_size = pack(frames, png, mask_png)
    data = dict(meta)
    data.update({"atlas": os.path.basename(png), "mask": os.path.basename(mask_png), "atlas_size": list(atlas_size),
                 "mask_scale": 0.5, "frames": []})
    for frame, rect in zip(frames, rects):
        entry = {"t": frame["t"], "rect": rect, "origin": [round(v, 2) for v in frame["origin"]],
                 "anchors": {k: [round(v, 2) for v in p] for k, p in frame["anchors"].items()}}
        if "clip" in frame:
            entry["clip"] = frame["clip"]
        data["frames"].append(entry)
    for key, value in meta.items():
        data[key] = value
    json.dump(data, open(os.path.join(args.out, name + ".json"), "w"), indent=1)
    print("wrote", name, len(frames), "frames, atlas", atlas_size)


def broadcast_set(role, cfg, args, scene, cams):
    """Figures through the broadcast camera at a canonical spot; offsets relative to the feet over standing height."""
    view, clips = BROADCAST[role]
    if args.clips:
        clips = [c for c in clips if c in args.clips.split(",")]
    cam = cams["broadcast"]
    scene.camera = cam
    full = cfg["cameras"]["broadcast"]["size"]
    spot = cfg["players"]["broadcast_near" if view == "back" else "broadcast_mid"]
    player = character.Character(dict(LOOKS[role]), args.work, name="V2B" + role.title())
    player.place(spot, VIEW_YAW[view])
    # Standing height in pixels (rest pose) is the unit of every offset; the render is scaled so that it is
    # --figure-px pixels (the figure is drawn much larger than the plate's own scale in the game).
    g, anchors = sdrig.solve(poses.idle(0))
    player.pose(g, anchors)
    stand = lambda sz: project(scene, cam, spot, sz)[1] - project(
        scene, cam, (spot[0], spot[1], 2.0 * character.SCALE * 0.99), sz)[1]
    factor = args.figure_px / stand(full) if args.figure_px > 0 else args.figure_scale
    size = (int(full[0] * factor), int(full[1] * factor))
    foot = project(scene, cam, spot, size)
    unit = stand(size)
    frames = []
    tmp = os.path.join(args.work, "frames_b_" + role)
    os.makedirs(tmp, exist_ok=True)
    for clip in clips:
        function, length, loop = poses.CLIPS[clip]
        count = max(3, int(round(length * args.fps)))
        times = [length * i / count for i in range(count)] if loop else \
            [length * i / (count - 1) for i in range(count)]
        solved = [(t,) + tuple(sdrig.solve(function(t))) for t in times]
        for index, (t, g, anchors) in enumerate(solved):
            player.pose(g, anchors)
            union = projected_box(scene, cam, player, size, margin=0.01)
            path = os.path.join(tmp, "%s_%02d.png" % (clip.replace("/", "_"), index))
            if not (args.reuse and os.path.exists(path)):
                render(scene, player, path, union, size)
            img = Image.open(path).convert("RGBA")
            mask = Image.open(path.replace(".png", "_mask.png"))
            feet = (player.to_world(anchors["ankle_l"]) + player.to_world(anchors["ankle_r"])) / 2
            feet[2] = spot[2]
            img = contact_shadow(scene, cam, size, union, img, mask, tuple(feet))
            img, mask, left, top_px = trim(img, mask)
            origin = [union[0] * size[0] + left, union[1] * size[1] + top_px]
            rel = lambda p: [(p[0] - foot[0]) / unit, (p[1] - foot[1]) / unit]
            marks = {k: rel(project(scene, cam, player.to_world(anchors[k]), size)) for k in ("hand_l", "hand_r", "head")}
            frames.append({"t": round(t, 4), "clip": clip, "image": img, "mask": mask,
                           "origin": rel(origin), "anchors": marks})
    write_set("b_" + role, frames, args, {"camera": "broadcast", "view": view, "unit_px": unit,
                                         "clips": {c: {"length": poses.CLIPS[c][1], "loop": poses.CLIPS[c][2]}
                                                   for c in clips}})


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", required=True)
    ap.add_argument("--work", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", default="batter,pitcher,broadcast")
    ap.add_argument("--roles", default=",".join(BROADCAST))
    ap.add_argument("--clips", default="")
    ap.add_argument("--samples", type=int, default=48)
    ap.add_argument("--scale", type=float, default=0.7)
    ap.add_argument("--figure-scale", type=float, default=1.6)
    ap.add_argument("--figure-px", type=float, default=128.0)
    ap.add_argument("--fps", type=float, default=20.0)
    ap.add_argument("--step", type=int, default=1)
    ap.add_argument("--reuse", action="store_true")
    ap.add_argument("--times", default="", help="comma-separated clip times (previews); default: the full set")
    args = ap.parse_args(argv)
    cfg = json.load(open(args.config))
    scene, cams = stage(cfg, args.work, args.samples)
    only = args.only.split(",")
    for name in ("batter", "pitcher"):
        if name in only:
            direct_set(name, cfg, args, scene, cams)
            bpy.data.collections.remove(bpy.data.collections["V2" + name.title()])
    if "broadcast" in only:
        for role in args.roles.split(","):
            broadcast_set(role, cfg, args, scene, cams)
            bpy.data.collections.remove(bpy.data.collections["V2B" + role.title()])


if __name__ == "__main__":
    main()
