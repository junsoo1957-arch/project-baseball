"""PB-VISUAL-002 top-down field layout masks for the ballpark.

Paints signed-distance masks (anti-aliased at any resolution) for the ground shader:
  R = infield clay, G = chalk and plate lines, B = warning track. Grass is what is left.
Two images: `field_far.png` for the whole park and `field_near.png` for home plate and the mound.

Usage: python3 tools/visual2/paint_field.py --config tools/visual2/visual2.json --out <dir>
"""
import argparse
import json
import math
import os

import numpy as np
from PIL import Image

FAR = (-100.0, 100.0, -30.0, 150.0)   # x0, x1, y0, y1 in metres
NEAR = (-12.0, 12.0, -10.0, 26.0)
FAR_STEP = 0.04
NEAR_STEP = 0.006


def grid(bounds, step):
    x0, x1, y0, y1 = bounds
    xs = np.arange(x0 + step / 2, x1, step, dtype=np.float32)
    ys = np.arange(y1 - step / 2, y0, -step, dtype=np.float32)  # image rows go from +y (top) down
    return np.meshgrid(xs, ys)


def cover(distance, step):
    """Signed distance (negative inside) to coverage 0..1, one pixel wide edge."""
    return np.clip(0.5 - distance / step, 0.0, 1.0)


def segment(x, y, a, b):
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    t = np.clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0.0, 1.0)
    return np.hypot(x - ax - t * dx, y - ay - t * dy)


def circle(x, y, centre, radius):
    return np.hypot(x - centre[0], y - centre[1]) - radius


def rect_outline(x, y, x0, y0, x1, y1, width):
    d = np.minimum.reduce([segment(x, y, (x0, y0), (x1, y0)), segment(x, y, (x1, y0), (x1, y1)),
                           segment(x, y, (x1, y1), (x0, y1)), segment(x, y, (x0, y1), (x0, y0))])
    return d - width / 2


def fence_radius(theta_deg, field):
    """Distance from home to the playing-field wall at an angle from the centre-field axis (degrees)."""
    t = np.radians(np.abs(theta_deg))
    fair = field["fence_line"] + (field["fence_centre"] - field["fence_line"]) * np.cos(2 * np.minimum(t, math.pi / 4))
    side = 14.0
    phi = t - math.pi / 4
    beyond = np.where(phi > 0, side / np.maximum(np.sin(phi), 1e-4), 1e9)
    back = np.where(np.cos(t) < 0, -field["backstop_y"] / np.maximum(-np.cos(t), 1e-4), 1e9)
    return np.minimum.reduce([np.where(t <= math.pi / 4, fair, field["fence_line"]), beyond, back])


def paint(bounds, step, field):
    x, y = grid(bounds, step)
    base = field["base_distance"] / math.sqrt(2.0)
    home, first, second, third = (0.0, 0.0), (base, base), (0.0, 2 * base), (-base, base)
    rubber = (0.0, field["rubber_y"])
    mound = (0.0, field["rubber_y"] - 0.46)
    theta = np.degrees(np.arctan2(x, y))
    radius = np.hypot(x, y)
    wall = fence_radius(theta, field)

    # Infield grass: the diamond pulled in from the base paths, minus the base cut-outs, home circle and mound.
    path = 0.95
    lines = [(home, first), (first, second), (second, third), (third, home)]
    inside = np.ones_like(x, dtype=bool)
    edge = np.full_like(x, 1e9)
    for a, b in lines:
        nx, ny = -(b[1] - a[1]), b[0] - a[0]
        length = math.hypot(nx, ny)
        nx, ny = nx / length, ny / length
        signed = (x - a[0]) * nx + (y - a[1]) * ny
        inside &= signed >= 0  # the diamond lies left of each edge walked anticlockwise from home
        edge = np.minimum(edge, np.abs(signed))
    grass_in = np.where(inside, -(edge - path), edge + path)
    for corner, r in ((first, 3.9), (second, 3.4), (third, 3.9)):
        grass_in = np.maximum(grass_in, -circle(x, y, corner, r))
    grass_in = np.maximum(grass_in, -circle(x, y, home, 3.96))
    grass_in = np.maximum(grass_in, -circle(x, y, mound, field["mound_radius"]))

    # Clay: the arc behind the bases inside the foul lines (a little past them), the home circle and the mound.
    arc = circle(x, y, rubber, field["infield_arc"])
    fair_ish = np.abs(theta) - 47.5
    clay = np.maximum(arc, fair_ish * 0.25)
    clay = np.minimum(clay, circle(x, y, home, 3.96))
    clay = np.minimum(clay, circle(x, y, mound, field["mound_radius"]))
    for a, b in ((home, first), (home, third)):
        clay = np.minimum(clay, segment(x, y, a, b) - 0.92)
    clay = np.maximum(clay, -grass_in)
    # A dirt strip along the backstop; the rest of foul territory behind the plate is grass.
    clay = np.minimum(clay, y - (field["backstop_y"] + 3.0))

    # Warning track inside the wall.
    track = np.maximum(radius - wall, wall - field["warning_track"] - radius)
    track = np.maximum(track, -y - 0.0)  # only beyond the plate
    track = np.minimum(track, np.where(radius > wall, -1.0, 1e9))  # beyond the wall reads as track too

    # Chalk: foul lines, batter's and catcher's boxes, coach boxes.
    width = 0.076
    chalk = np.full_like(x, 1e9)
    for direction in (1.0, -1.0):
        far = fence_radius(np.array([45.0]), field)[0]
        start = (0.0, -0.216)
        end = (direction * far / math.sqrt(2), far / math.sqrt(2) - 0.216)
        line = segment(x, y, start, end) - width / 2
        # The foul lines are not drawn inside the batter's boxes or over the plate.
        line = np.where((y < 0.95) & (np.abs(x) < 1.65), 1e9, line)
        chalk = np.minimum(chalk, line)
        # Batter's box: 4 ft by 6 ft, 6 in from the plate, centred on the plate front.
        inner = 0.216 + 0.152
        chalk = np.minimum(chalk, rect_outline(x, y, direction * inner, -0.95, direction * (inner + 1.22), 0.88, width))
        # Coach's boxes.
        cx = direction * 22.0
        chalk = np.minimum(chalk, rect_outline(x, y, cx - direction * 0.0, 10.0, cx + direction * 1.0, 16.0, width))
    # Catcher's box behind the plate.
    for a, b in (((-0.55, -0.95), (-0.55, -3.2)), ((0.55, -0.95), (0.55, -3.2)), ((-0.55, -3.2), (0.55, -3.2))):
        chalk = np.minimum(chalk, segment(x, y, a, b) - width / 2)

    r = cover(clay, step)
    b = cover(track, step) * (1 - r)
    g = cover(chalk, step) * (radius < wall - 0.2)
    return np.dstack([r, g, b])


def save(array, path):
    Image.fromarray((np.clip(array, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").save(path, optimize=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    field = json.load(open(args.config))["field"]
    os.makedirs(args.out, exist_ok=True)
    save(paint(FAR, FAR_STEP, field), os.path.join(args.out, "field_far.png"))
    save(paint(NEAR, NEAR_STEP, field), os.path.join(args.out, "field_near.png"))
    json.dump({"far": FAR, "near": NEAR}, open(os.path.join(args.out, "field_bounds.json"), "w"))
    print("field masks written to", args.out)


if __name__ == "__main__":
    main()
