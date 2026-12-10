#!/usr/bin/env python3
"""PB-ANIM-006-POC placeholder pose art (prototype only, not game art).

Draws, for every batter key pose of pose_art.json, one whole arm per side (shoulder -> elbow -> wrist as one
continuous drawn shape, no joint seam) and one two-fist grip unit (both batting gloves wrapped on the handle), in
the flat style and palette of the procedurally made generic batter skin (assets/characters/mesh/batter/skins/
generic: dark outline, white sleeve, team-blue undersleeve, white gloves), at its 2.256 px per rig unit.
The joint layout of each pose comes from pose_art.json (grip offset from the chest, elbow direction, cuff side)
and keys_batter.json (the rig's shoulders and bat at the key time, approach_stage.gd --mode=dump); the
arrangement follows the drawn references (Encore B01 stance, r3 back-view contact / follow), not the rig's
projected arm geometry. Writes art/batter_<key>_arm_r.png, _arm_l.png, _grip.png, art/meta.json (texture-pixel
anchors read by approach_stage.gd), plus art/pitcher_cocked_arm_r.png (an existing drawing, recoloured only).

  python3 prototypes/anim_006/make_pose_art.py
"""
import json
import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(HERE, "art")
PPU = 2.256
SS = 3  # supersampling for smooth edges
OUTLINE = (34, 26, 38, 255)
WHITE = (236, 238, 244, 255)
BLUE = (34, 66, 140, 255)
GLOVE = (236, 236, 240, 255)
GLOVE_SHADE = (196, 200, 214, 255)
SKIN = (240, 200, 168, 255)
LINE = 2.0  # outline width, rig units (the generic parts: about 4.5 px)
SWEET_UNITS = (625.344 - 98.24) / PPU  # generic bat: grip to sweet spot at full length
FIST = (15.0, 12.5)  # half width across the handle, half height along it (rig units)
HAND_GAP = 23.0  # centre to centre of the two fists along the handle


def v(a):
    return (float(a[0]), float(a[1]))


def add(a, b, s=1.0):
    return (a[0] + b[0] * s, a[1] + b[1] * s)


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def length(a):
    return math.hypot(a[0], a[1])


def norm(a):
    n = length(a) or 1.0
    return (a[0] / n, a[1] / n)


def rot(a, ang):
    c, s = math.cos(ang), math.sin(ang)
    return (a[0] * c - a[1] * s, a[0] * s + a[1] * c)


def key_layout(key, spec, ref):
    """Rig-unit layout of one key: shoulders, fist centres, handle axis, cuffs, elbows, bat."""
    chest = v(ref["chest"])
    mid = add(chest, v(spec["grip_offset"]))
    sweet = add(v(ref["grip"]), v(ref["axis"]), float(ref["len"]) * SWEET_UNITS)
    if spec.get("bat", "aim") == "aim":
        axis = norm(sub(sweet, mid))
        for _ in range(3):
            top = add(mid, axis, HAND_GAP * 0.5)
            axis = norm(sub(sweet, top))
        top = add(mid, axis, HAND_GAP * 0.5)
        bat_len = max(0.45, min(1.05, length(sub(sweet, top)) / SWEET_UNITS))
    else:
        angle, bat_len = math.radians(spec["bat"][0]), float(spec["bat"][1])
        axis = (math.cos(angle), math.sin(angle))
        top = add(mid, axis, HAND_GAP * 0.5)
        sweet = add(top, axis, bat_len * SWEET_UNITS)
    fists = {"r": top, "l": add(mid, axis, -HAND_GAP * 0.5)}
    shoulders = {s: v(ref["shoulders"][s]) for s in ("r", "l")}
    out = {"chest": chest, "mid": mid, "axis": axis, "fists": fists, "shoulders": shoulders, "sweet": sweet,
           "bat_len": bat_len, "cuffs": {}, "elbows": {}}
    for side in ("r", "l"):
        s = shoulders[side]
        along, side_share = spec["elbow_" + side]

        def elbow_for(w):
            line = sub(w, s)
            normal = (-line[1], line[0])  # screen-clockwise normal of shoulder -> wrist, as long as the line
            return add(add(s, line, along), normal, side_share)

        # The forearm enters the glove on the side facing its elbow, at the glove's edge.
        cuff_dir = norm(sub(elbow_for(fists[side]), fists[side]))
        cuff = add(fists[side], cuff_dir, FIST[0] * 0.92)
        out["cuffs"][side] = cuff
        out.setdefault("cuff_dirs", {})[side] = cuff_dir
        out["elbows"][side] = elbow_for(cuff)
    return out


def bezier(p0, p1, p2, n):
    pts = []
    for i in range(n + 1):
        t = i / n
        pts.append(((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
                    (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]))
    return pts


def arm_path(s, e, w):
    """Centre line shoulder -> wrist through the elbow: two curves meeting at the elbow, rounded there."""
    a = bezier(s, add(s, sub(e, s), 0.55), e, 24)
    b = bezier(e, add(e, sub(w, e), 0.45), w, 24)
    return a + b[1:]


def radius_at(t, bent):
    # Deltoid -> upper arm -> elbow -> forearm -> wrist (rig units); a bent elbow is drawn a little fuller.
    keys = [(0.0, 15.5), (0.18, 14.0), (0.45, 11.5), (0.5, 11.0 + 1.2 * bent), (0.6, 11.4), (0.85, 9.6),
            (1.0, 8.4)]
    for (t0, r0), (t1, r1) in zip(keys, keys[1:]):
        if t <= t1:
            u = (t - t0) / (t1 - t0)
            return r0 + (r1 - r0) * u
    return keys[-1][1]


def draw_arm(path, colours, bent, origin, size):
    img = Image.new("RGBA", (int(size[0] * PPU * SS), int(size[1] * PPU * SS)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def px(p):
        return ((p[0] - origin[0]) * PPU * SS, (p[1] - origin[1]) * PPU * SS)

    n = len(path) - 1
    for pass_no in (0, 1):
        for i, p in enumerate(path):
            t = i / n
            r = radius_at(t, bent) + (LINE if pass_no == 0 else 0.0)
            c = OUTLINE if pass_no == 0 else colours(t)
            x, y = px(p)
            rr = r * PPU * SS
            d.ellipse((x - rr, y - rr, x + rr, y + rr), fill=c)
    # Sleeve hem across the arm where the white jersey sleeve ends, and the elbow crease on the inner side.
    hem = 0.3
    i = int(hem * n)
    p, q = path[i], path[i + 1]
    tangent = norm(sub(q, p))
    normal = (-tangent[1], tangent[0])
    r = radius_at(hem, bent)
    d.line([px(add(p, normal, r)), px(add(p, normal, -r))], fill=OUTLINE, width=int(LINE * PPU * SS))
    if bent > 0.15:
        j = int(0.5 * n)
        e = path[j]
        before, after = norm(sub(path[j - 3], e)), norm(sub(path[j + 3], e))
        inner = norm(add(before, after))
        a = add(e, inner, radius_at(0.5, bent) * 0.35)
        d.line([px(add(a, before, 5.0)), px(a), px(add(a, after, 5.0))], fill=OUTLINE,
               width=int(LINE * 0.8 * PPU * SS))
    return img.resize((int(size[0] * PPU), int(size[1] * PPU)), Image.LANCZOS)


def arm_colours(t):
    return WHITE if t < 0.3 else BLUE


def fist_poly(centre, axis, flip):
    """Rounded glove outline around the handle: wider across the handle, knuckles toward `flip` side."""
    across = (-axis[1], axis[0])
    pts = []
    for i in range(48):
        a = 2 * math.pi * i / 48
        x = math.cos(a) * FIST[0]
        y = math.sin(a) * FIST[1]
        # A squarer knuckle side.
        if x * flip > 0:
            x *= 1.0 + 0.08 * (1 - abs(math.sin(a)))
        pts.append(add(add(centre, across, x), axis, y))
    return pts


def draw_grip(layout, view):
    """Two gloves on the handle in a frame whose texture up is the barrel end; returns image + anchors (px)."""
    w, h = 64.0, 80.0  # rig units
    img = Image.new("RGBA", (int(w * PPU * SS), int(h * PPU * SS)), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    centre = (w / 2, h / 2)
    up = (0.0, -1.0)

    def px(p):
        return (p[0] * PPU * SS, p[1] * PPU * SS)

    flip = 1.0 if view == "back" else -1.0
    # Handle stub (the bat sprite carries the real handle).
    d.line([px(add(centre, up, -h * 0.45)), px(add(centre, up, h * 0.45))], fill=OUTLINE,
           width=int(9.0 * PPU * SS))
    d.line([px(add(centre, up, -h * 0.45)), px(add(centre, up, h * 0.45))], fill=(214, 160, 92, 255),
           width=int(5.0 * PPU * SS))
    fists = {"r": add(centre, up, HAND_GAP * 0.5), "l": add(centre, up, -HAND_GAP * 0.5)}
    anchors = {"mid_px": [centre[0] * PPU, centre[1] * PPU], "h_units": HAND_GAP * 0.5}
    # The lower (lead) glove first, the top glove over it.
    for side in ("l", "r"):
        c = fists[side]
        cuff_dir = layout["cuff_local"][side]
        poly = fist_poly(c, up, flip)
        d.polygon([px(p) for p in fist_poly(c, up, flip)], fill=OUTLINE)
        inner = [add(c, norm(sub(p, c)), length(sub(p, c)) - LINE) for p in poly]
        d.polygon([px(p) for p in inner], fill=GLOVE)
        across = (1.0, 0.0)
        # Finger lines on the knuckle side, a thumb over the handle on the other.
        for k in (-1, 0, 1):
            a = add(add(c, across, flip * FIST[0] * 0.25), up, k * FIST[1] * 0.45)
            b = add(a, across, flip * FIST[0] * 0.62)
            d.line([px(a), px(b)], fill=OUTLINE, width=int(LINE * 0.7 * PPU * SS))
        thumb = add(add(c, across, -flip * FIST[0] * 0.55), up, FIST[1] * 0.15)
        d.line([px(add(thumb, up, FIST[1] * 0.5)), px(thumb), px(add(thumb, across, flip * FIST[0] * 0.5))],
               fill=OUTLINE, width=int(LINE * 0.7 * PPU * SS))
        # Glove cuff toward the forearm.
        cuff = add(c, cuff_dir, FIST[0] * 0.92)
        band = (-cuff_dir[1], cuff_dir[0])
        cpoly = [add(add(cuff, band, 9.2), cuff_dir, -3.5), add(add(cuff, band, 9.2), cuff_dir, 3.0),
                 add(add(cuff, band, -9.2), cuff_dir, 3.0), add(add(cuff, band, -9.2), cuff_dir, -3.5)]
        d.polygon([px(p) for p in cpoly], fill=GLOVE_SHADE, outline=OUTLINE, width=int(LINE * 0.8 * PPU * SS))
        anchors["cuff_%s_px" % side] = [cuff[0] * PPU, cuff[1] * PPU]
    out = img.resize((int(w * PPU), int(h * PPU)), Image.LANCZOS)
    return out, anchors


def main():
    spec_all = json.load(open(os.path.join(HERE, "pose_art.json")))
    keys = json.load(open(os.path.join(HERE, "keys_batter.json")))
    os.makedirs(ART, exist_ok=True)
    meta = {}
    for key, spec in spec_all["batter_keys"].items():
        ref = keys[key]
        lay = key_layout(key, spec, ref)
        axis = lay["axis"]
        # Cuff directions in the grip texture frame (texture up = barrel end): un-turn the world directions.
        turn = math.atan2(axis[1], axis[0]) + math.pi / 2
        lay["cuff_local"] = {s: rot(lay["cuff_dirs"][s], -turn) for s in ("r", "l")}
        grip_img, grip_anchor = draw_grip(lay, spec["grip_view"])
        grip_img.save(os.path.join(ART, "batter_%s_grip.png" % key))
        entry = {"grip": grip_anchor, "layout": {
            "chest": lay["chest"], "mid": lay["mid"], "axis": lay["axis"], "bat_len": lay["bat_len"],
            "sweet": lay["sweet"], "fists": lay["fists"], "cuffs": lay["cuffs"], "elbows": lay["elbows"],
            "shoulders": lay["shoulders"]}}
        for side in ("r", "l"):
            s, e, w = lay["shoulders"][side], lay["elbows"][side], lay["cuffs"][side]
            path = arm_path(s, e, w)
            pad = 20.0
            lo = (min(p[0] for p in path) - pad, min(p[1] for p in path) - pad)
            hi = (max(p[0] for p in path) + pad, max(p[1] for p in path) + pad)
            bent = abs(spec["elbow_" + side][1])
            img = draw_arm(path, arm_colours, bent, lo, sub(hi, lo))
            img.save(os.path.join(ART, "batter_%s_arm_%s.png" % (key, side)))
            entry["arm_" + side] = {"shoulder_px": [(s[0] - lo[0]) * PPU, (s[1] - lo[1]) * PPU],
                                    "wrist_px": [(w[0] - lo[0]) * PPU, (w[1] - lo[1]) * PPU],
                                    "elbow_px": [(e[0] - lo[0]) * PPU, (e[1] - lo[1]) * PPU],
                                    "size": list(img.size)}
        meta[key] = entry
    with open(os.path.join(ART, "meta.json"), "w") as f:
        json.dump(meta, f, indent=1)
        f.write("\n")
    make_pitcher_arm()
    print("ANIM006_ART keys=%d files=%d" % (len(meta), len(meta) * 3 + 2))



def make_pitcher_arm():
    """The existing cocked throwing arm of Pitcher_Sheet03_R2 (art_source, PB-ANIM-004 R1 art, unused by the final
    skin): cut out and recoloured to the away kit (navy undersleeve and gold trim -> team red), no redrawing."""
    src = os.path.join(HERE, "..", "..", "art_source", "pitcher", "anim004_r1", "Pitcher_Sheet03_R2.png")
    im = Image.open(src).convert("RGBA").crop((64, 92, 324, 498))
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            mx, mn = max(r, g, b), min(r, g, b)
            if b > r + 12 and mx < 120:  # navy undersleeve -> dark team red, shading kept
                k = mx / 110.0
                px[x, y] = (int(min(255, 150 * k + 25)), int(28 * k), int(36 * k), a)
            elif r > 180 and g > 120 and b < 90 and r - b > 120:  # gold trim -> team red
                px[x, y] = (int(r * 0.78), int(g * 0.2), int(b * 0.5 + 20), a)
    im.save(os.path.join(ART, "pitcher_cocked_arm_r.png"))


if __name__ == "__main__":
    main()
