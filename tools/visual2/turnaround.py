"""PB-VISUAL-002 model sheet: the common player from four sides (rest stance and a key pose) under dusk park light.

    bpyenv/bin/python tools/visual2/turnaround.py --config tools/visual2/visual2.json --work <dir> --out sheet.png
"""
import argparse
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402
from PIL import Image  # noqa: E402

import ballpark  # noqa: E402
import character  # noqa: E402
import sdrig  # noqa: E402
import tint  # noqa: E402


def stage(cfg, samples):
    scene = ballpark.reset()
    ballpark.sky(cfg)
    lights = ballpark.collection("Lights")
    ballpark.fill_lights(cfg, lights)
    key = bpy.data.lights.new("Key", "AREA")
    key.energy = 900
    key.size = 4
    key.color = ballpark.srgb(cfg["lights"]["tower_colour"])[:3]
    obj = bpy.data.objects.new("Key", key)
    obj.location = (-5, -6, 9)
    obj.rotation_euler = Vector((0, 0, -1)).rotation_difference(Vector((5, 6, -8)).normalized()).to_euler()
    ballpark.link(obj, lights)
    ground = bpy.data.meshes.new("Ground")
    ground.from_pydata([(-20, -20, 0), (20, -20, 0), (20, 20, 0), (-20, 20, 0)], [], [(0, 1, 2, 3)])
    g = bpy.data.objects.new("Ground", ground)
    g.is_shadow_catcher = True
    ballpark.link(g)
    mat = bpy.data.materials.new("GroundGreen")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = ballpark.srgb("#4f9a3a")
    ground.materials.append(mat)
    ballpark.render_settings(cfg, samples)
    scene.render.film_transparent = True
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 1.9
    cam = bpy.data.objects.new("Cam", cam_data)
    cam.location = (0, -10, 0.8)
    cam.rotation_euler = (math.radians(90), 0, 0)
    ballpark.link(cam)
    scene.camera = cam
    return scene, cam


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", required=True)
    ap.add_argument("--work", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--samples", type=int, default=48)
    ap.add_argument("--size", type=int, default=520)
    ap.add_argument("--look", default="{}")
    ap.add_argument("--keys", default="")
    ap.add_argument("--time", type=float, default=0.0)
    ap.add_argument("--head", action="store_true")
    ap.add_argument("--team", default="#1d2c52")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
    cfg = json.load(open(args.config))
    scene, cam = stage(cfg, args.samples)
    player = character.Character(json.loads(args.look), args.work, name="Sheet")
    if args.keys:
        import poses
        pose = poses.swing_game(args.time) if args.keys == "swing" else sdrig.Keys(args.keys).sample(args.time)
        g, anchors = sdrig.solve(pose)
    else:
        g, anchors = sdrig.rest_pose(), {"bat": False}
    scene.render.resolution_x = args.size
    scene.render.resolution_y = int(args.size * 1.25)
    cam.data.ortho_scale = 1.95
    if args.head:
        cam.data.ortho_scale = 0.62
        cam.location = (0, -10, 1.27)
    tiles = []
    for yaw in (0, 45, 90, 180):
        player.place((0, 0, 0), yaw)
        player.pose(g, anchors)
        path = os.path.join(args.work, "turn_%d.png" % yaw)
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        mask_path = path.replace(".png", "_mask.png")
        player.render_mask(scene, mask_path)
        beauty = np.array(Image.open(path).convert("RGBA"))
        tinted = tint.tint(beauty, np.array(Image.open(mask_path).convert("RGB")), team=args.team)
        tiles.append(Image.fromarray(tinted))
    w, h = tiles[0].size
    sheet = Image.new("RGBA", (w * len(tiles), h), (58, 66, 96, 255))
    for i, t in enumerate(tiles):
        sheet.alpha_composite(t, (i * w, 0))
    sheet.convert("RGB").save(args.out)
    print("wrote", args.out)


if __name__ == "__main__":
    main()
