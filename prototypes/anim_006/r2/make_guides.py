"""PB-ANIM-006-R2 layout guides for the three key batter poses.

Draws reference guides (not art) on the delivery canvas: ground line, foot
centre, proportion bands, rig joints from keys_batter.json, the grip and bat
axis, and the proposed rear/lead arm paths. Usage:
    python3 prototypes/anim_006/r2/make_guides.py <out_dir>
"""
import json
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
FONT = os.path.join(ROOT, "assets", "fonts", "diamond_sans_korean.otf")
W, H = 1024, 1536
GROUND_Y = 1440
FOOT_X = 512
PX = 3.384  # px per rig unit (Encore density, 1.5x generic in-game skin)
# Target proportion bands in rig units above ground for the upright stance
# (2.8 heads, total ~366). Crouched poses sit lower; the helmet follows the head.
BANDS = [("헬멧 위", 366), ("목(헬멧 아래)", 235), ("벨트", 162), ("지면", 0)]
SPEC = json.load(open(os.path.join(HERE, "key_poses.json")))


def to_px(p, foot):
    return (FOOT_X + (p[0] - foot[0]) * PX, GROUND_Y + p[1] * PX)


def arrow_line(d, a, b, col, w):
    d.line([a, b], fill=col, width=w)


def guide(name, key, spec, out_dir):
    img = Image.new("RGB", (W, H), (236, 238, 242))
    d = ImageDraw.Draw(img, "RGBA")
    f = ImageFont.truetype(FONT, 26)
    fs = ImageFont.truetype(FONT, 21)
    foot = key["feet"]
    drop = SPEC["torso_drop"]
    key = dict(key)
    for k in ("chest", "head"):
        key[k] = [key[k][0], key[k][1] + drop]
    key["shoulders"] = {sd: [v[0], v[1] + drop] for sd, v in key["shoulders"].items()}
    # Safe margin and ground.
    d.rectangle([32, 32, W - 33, H - 33], outline=(150, 156, 170), width=2)
    d.line([(0, GROUND_Y), (W, GROUND_Y)], fill=(90, 70, 40), width=3)
    d.line([(FOOT_X, GROUND_Y - 30), (FOOT_X, GROUND_Y + 30)], fill=(90, 70, 40), width=3)
    d.text((FOOT_X + 10, GROUND_Y + 8), "양발 중심 (512, 1440)", font=fs, fill=(90, 70, 40))
    for label, u in BANDS[:-1]:
        y = GROUND_Y - u * PX
        for x in range(40, W - 40, 24):
            d.line([(x, y), (x + 12, y)], fill=(120, 130, 150), width=2)
        d.text((W - 250, y - 28), "%s y=%d" % (label, y), font=fs, fill=(90, 100, 120))
    # Rig body (grey): pelvis, chest, head, shoulders.
    pel, che, hea = (to_px(key[k], foot) for k in ("pelvis", "chest", "head"))
    sh = {s: to_px(v, foot) for s, v in key["shoulders"].items()}
    d.line([pel, che], fill=(150, 150, 160, 200), width=10)
    d.line([sh["l"], sh["r"]], fill=(150, 150, 160, 200), width=8)
    # Helmet centre follows the rig head (ready head -281.7 -> target -300).
    hc = (hea[0], GROUND_Y + (key["head"][1] - drop - 18.3) * PX)
    hr = 65.5 * PX
    d.ellipse([hc[0] - hr, hc[1] - hr, hc[0] + hr, hc[1] + hr], outline=(70, 80, 120, 200), width=4)
    d.text((hc[0] - 110, hc[1] - 20), "헬멧·머리 목표 크기", font=fs, fill=(70, 80, 120))
    for p in (pel, che):
        d.ellipse([p[0] - 7, p[1] - 7, p[0] + 7, p[1] + 7], fill=(110, 110, 120))
    d.text((pel[0] + 10, pel[1]), "골반", font=fs, fill=(80, 80, 90))
    d.text((che[0] + 10, che[1]), "가슴", font=fs, fill=(80, 80, 90))
    # Bat axis (not drawn by the artist).
    g = to_px(spec["grip"], foot)
    ang = math.radians(spec["bat_angle"])
    blen = 233.65 * 1.15 * spec["bat_len"] * PX
    tip = (g[0] + math.cos(ang) * blen, g[1] + math.sin(ang) * blen)
    d.line([g, tip], fill=(196, 150, 90, 150), width=16)
    # Arms: rear (right) blue, lead (left) orange; dashed when behind the torso.
    for side, col in (("rear", (40, 110, 220)), ("lead", (235, 120, 40))):
        a = spec[side]
        sh_side = key["shoulders"]["r" if side == "rear" else "l"]
        pts = [to_px(sh_side, foot), to_px(a["elbow"], foot), to_px(a["wrist"], foot)]
        width = 22 if a["layer"] == "front" else 12
        alpha = 230 if a["layer"] == "front" else 140
        d.line(pts, fill=col + (alpha,), width=width, joint="curve")
        for i, p in enumerate(pts):
            r = 9
            d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], outline=(20, 20, 30), width=3, fill=col)
        lab = {"rear": "오른팔(뒤팔·위손)", "lead": "왼팔(앞팔·아래손)"}[side]
        d.text((pts[1][0] + 14, pts[1][1] - 10), "%s · %s" % (lab, {"front": "몸통 앞", "back": "몸통 뒤"}[a["layer"]]), font=fs, fill=col)
    # Grip centre and glove order.
    d.ellipse([g[0] - 16, g[1] - 16, g[0] + 16, g[1] + 16], outline=(200, 30, 40), width=5)
    d.text((g[0] + 20, g[1] + 14), "그립 중심 (%d, %d)" % (round(g[0]), round(g[1])), font=fs, fill=(200, 30, 40))
    # Title and notes.
    notes = [n.strip() + "." for n in spec["note"].rstrip(".").split(". ")]
    top = GROUND_Y - 40 - (86 + 30 * len(notes))
    d.rectangle([32, top, W - 33, GROUND_Y - 30], fill=(20, 24, 40, 225))
    d.text((48, top + 10), "PB-ANIM-006-R2 가이드 · %s" % spec["title"], font=f, fill=(255, 220, 140))
    d.text((48, top + 48), "가이드 전용(원화 아님) · 1024×1536 · %.3f px/유닛 · 오른손 타자 · 갈색 선=배트(그리지 않음)" % PX, font=fs, fill=(230, 230, 240))
    for i, n in enumerate(notes):
        d.text((48, top + 78 + 30 * i), n, font=fs, fill=(230, 230, 240))
    path = os.path.join(out_dir, "guide_%s.png" % name)
    img.save(path)
    return {"grip_px": [round(g[0]), round(g[1])], **{
        "%s_%s_px" % (side, j): [round(v) for v in to_px(spec[side][j], foot)]
        for side in ("rear", "lead") for j in ("elbow", "wrist")},
        "shoulder_r_px": [round(v) for v in to_px(key["shoulders"]["r"], foot)],
        "shoulder_l_px": [round(v) for v in to_px(key["shoulders"]["l"], foot)],
        "chest_px": [round(v) for v in che], "pelvis_px": [round(v) for v in pel],
        "helmet_circle_px": [round(hc[0]), round(hc[1]), round(hr)]}


def main():
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    keys = json.load(open(os.path.join(HERE, "..", "keys_batter.json")))
    anchors = {}
    for name, spec in SPEC["poses"].items():
        anchors[name] = guide(name, keys[name], spec, out_dir)
    json.dump({"px_per_unit": PX, "canvas": [W, H], "ground_y": GROUND_Y, "foot_x": FOOT_X, "poses": anchors},
              open(os.path.join(out_dir, "guide_anchors.json"), "w"), indent=1, ensure_ascii=False)
    print("R2_GUIDES poses=%d out=%s" % (len(anchors), out_dir))


if __name__ == "__main__":
    main()
