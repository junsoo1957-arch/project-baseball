"""PB-ANIM-003-R1: guide sheets for the extra Encore rig parts drawn in GPT.

Three 1536x1024 sheets (head, torso and hands, arms and cello). Every part has a fixed cell, pivot, bone lines,
angle and size in the rig's own scale (2.256 px per rig unit, the B01 R5 scale), so a drawn sheet can be cut and
bound to rig_back.json without resizing. Ghost silhouettes come from the current Encore skin parts.

Outputs in docs/pb-anim-003-r1/:
  sheetN_guide.png   clean guide to attach to the image prompt (no text)
  sheetN_layout.jpg  the same guide with part IDs, pivots and sizes for people
  part_sheets.json   cells, pivots, bone end points and sizes in sheet pixels and rig units
  reference_board.jpg B01 R5 and the official sheets the parts must match
  palette.png        B01 R5 colours measured per material

Run: python3 tools/build_anim003_art_guides.py
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from scipy import ndimage
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import build_anim003_parts as parts_tool  # noqa: E402  (shares B01 loading and colour classes)

RIG = json.loads((ROOT / "prototypes/anim_003/rig_back.json").read_text())
SKIN_DIR = ROOT / "prototypes/anim_003/skins/encore"
SKIN = json.loads((SKIN_DIR / "skin.json").read_text())
OUT = ROOT / "docs/pb-anim-003-r1"
FONT = str(ROOT / "assets/fonts/diamond_sans_korean.otf")
PPU = parts_tool.PPU
SIZE = (1536, 1024)
BONES = {b[0]: {"parent": b[1], "head": b[2], "tail": b[3]} for b in RIG["bones"]}

GUIDE_BG = (236, 236, 236)
GHOST = (196, 200, 210)
BOX = (150, 156, 170)
BONE = (64, 132, 220)
PIVOT = (220, 40, 40)

# Cells. "bind": drawn in the B01 R5 bind pose, `at` = sheet pixel of the rig-unit point `unit`.
# "chain": bones laid straight down from `pivot`, lengths from the rig times `scale` (foreshortening).
# "prop": the cello standing upright, grip at `pivot`, length and width factors as in rig_back.json.
SHEETS = [
    {"id": "sheet1", "title": "시트 1 · 머리", "cells": [
        {"id": "A1", "part": "hair_back", "title": "리본 없는 뒷머리 (B01 시점)", "kind": "bind",
         "box": [40, 120, 580, 800], "unit": [-36.4, -284.1], "at": [423, 563], "pivot_bone": "head",
         "bones": ["head", "hair_1", "hair_2", "hair_3"], "ghost": "hair", "replaces": "hair",
         "note": "리본 자리는 머리카락으로 채운다. 리본은 별도 부품(skin ribbon)으로 위에 얹는다."},
        {"id": "A2", "part": "head_side34", "title": "측면 3/4 머리 (얼굴 오른쪽)", "kind": "bind",
         "box": [660, 120, 560, 800], "unit": [-36.4, -284.1], "at": [940, 563], "pivot_bone": "head",
         "bones": ["head", "hair_1", "hair_2", "hair_3"], "ghost": "head_r2", "skull": True, "slot": "side",
         "note": "몸통 측면 슬롯(turn 48°~140°)에서 쓴다. 얼굴은 화면 오른쪽(투수 쪽)을 보고 뺨과 코끝만 보인다. 리본 없음."},
        {"id": "A3", "part": "ribbon_side34", "title": "측면 3/4 리본", "kind": "bind",
         "box": [1250, 120, 260, 340], "unit": [-96.4, -342.6], "at": [1380, 250], "pivot_bone": "ribbon_1",
         "bones": ["ribbon_1", "ribbon_2"], "ghost": "ribbon", "slot": "side",
         "note": "A2 머리 뒤통수에 얹는 리본. 매듭이 피벗, 높은음자리표 장식이 아래로 늘어진다."},
    ]},
    {"id": "sheet2", "title": "시트 2 · 몸통·자락·손", "cells": [
        {"id": "B1", "part": "torso_back", "title": "후면 몸통 (자락 없음, B01 시점)", "kind": "bind",
         "box": [40, 50, 400, 480], "unit": [-32.0, -153.4], "at": [281, 400], "pivot_bone": "pelvis",
         "bones": ["pelvis", "chest"], "ghost": "coat_back", "cut_y": -150.0, "slot": "back", "replaces": "coat_back",
         "note": "허리 아래 자락을 뺀 코트 등판. 자락은 B3·B4를 따로 붙인다. 등판의 높은음자리표와 금색 테두리 유지."},
        {"id": "B2", "part": "torso_back34", "title": "후면 3/4 몸통 (자락 없음)", "kind": "bind",
         "box": [480, 50, 400, 480], "unit": [-32.0, -153.4], "at": [721, 400], "pivot_bone": "pelvis",
         "bones": ["pelvis", "chest"], "ghost": "coat_back", "cut_y": -150.0, "turned": 45, "slot": "back34",
         "note": "B01보다 몸통이 약 45° 더 돌아 오른쪽 옆구리가 보이는 각도. 등판 중앙선이 왼쪽으로 옮겨 간다. 슬롯 전환 중간 그림."},
        {"id": "B3", "part": "tail_left", "title": "연미복 왼쪽 자락", "kind": "chain",
         "box": [920, 50, 260, 480], "pivot": [1050, 90], "bones": ["tail_l1", "tail_l2"], "width": 48,
         "ghost": "tail_l",
         "note": "곧게 아래로 늘어뜨린 상태. 위 가운데(허리 이음부)가 피벗. 끝에 흰색·금색 테두리와 작은 금색 별."},
        {"id": "B4", "part": "tail_center", "title": "연미복 가운데 자락", "kind": "chain",
         "box": [1220, 50, 260, 480], "pivot": [1350, 90], "bones": ["tail_c1"], "width": 40, "ghost": "tail_c",
         "note": "B3과 같은 규칙. 두 자락이 겹치는 위쪽 15단위는 코트 안감(네이비)으로 이어지게 그린다."},
        {"id": "B5", "part": "hand_r_grip", "title": "첼로 손잡이를 쥔 오른손 (위)", "kind": "grip",
         "box": [40, 570, 420, 420], "pivot": [250, 780], "side": "r", "ghost": "hand_r",
         "note": "세로 손잡이를 감싼 주먹. 손잡이는 그리지 않는다. 손등이 카메라 쪽, 엄지는 손잡이 앞."},
        {"id": "B6", "part": "hand_l_grip", "title": "첼로 손잡이를 쥔 왼손 (아래)", "kind": "grip",
         "box": [500, 570, 420, 420], "pivot": [710, 780], "side": "l", "ghost": "hand_l",
         "note": "B5 바로 아래(24단위)에서 같은 손잡이를 쥔다. 맨손, 장갑 없음."},
    ]},
    {"id": "sheet3", "title": "시트 3 · 팔·첼로 원근", "cells": [
        {"id": "C1", "part": "arm_upper_r", "title": "오른 위팔", "kind": "chain", "box": [40, 40, 190, 300],
         "pivot": [135, 80], "bones": ["arm_upper_r"], "width": 36, "cap": 10, "overlap": 8, "ghost": "upper_r"},
        {"id": "C2", "part": "arm_upper_l", "title": "왼 위팔", "kind": "chain", "box": [245, 40, 190, 300],
         "pivot": [340, 80], "bones": ["arm_upper_l"], "width": 36, "cap": 10, "overlap": 8, "ghost": "upper_l"},
        {"id": "C3", "part": "arm_lower_r", "title": "오른 아래팔", "kind": "chain", "box": [450, 40, 190, 300],
         "pivot": [545, 80], "bones": ["arm_lower_r"], "width": 30, "cap": 8, "overlap": 4, "ghost": "lower_r"},
        {"id": "C4", "part": "arm_lower_l", "title": "왼 아래팔", "kind": "chain", "box": [655, 40, 190, 300],
         "pivot": [750, 80], "bones": ["arm_lower_l"], "width": 30, "cap": 8, "overlap": 4, "ghost": "lower_l"},
        {"id": "C5", "part": "arm_upper_r_near", "title": "오른 위팔 원근 단축", "kind": "chain",
         "box": [40, 370, 190, 240], "pivot": [135, 410], "bones": ["arm_upper_r"], "width": 36, "cap": 10,
         "overlap": 8, "scale": 0.55, "near": 1.1, "ghost": "upper_r",
         "note": "팔꿈치가 카메라 쪽으로 나온 위팔. 길이 55%, 굵기 110%, 소매 끝 단면이 보인다."},
        {"id": "C6", "part": "arm_upper_l_near", "title": "왼 위팔 원근 단축", "kind": "chain",
         "box": [245, 370, 190, 240], "pivot": [340, 410], "bones": ["arm_upper_l"], "width": 36, "cap": 10,
         "overlap": 8, "scale": 0.55, "near": 1.1, "ghost": "upper_l"},
        {"id": "C7", "part": "arm_lower_r_near", "title": "오른 아래팔 원근 단축", "kind": "chain",
         "box": [450, 370, 190, 240], "pivot": [545, 410], "bones": ["arm_lower_r"], "width": 30, "cap": 8,
         "overlap": 4, "scale": 0.55, "near": 1.1, "ghost": "lower_r",
         "note": "손목이 카메라 쪽으로 나온 아래팔. 금색 띠 소맷부리 단면이 타원으로 보인다."},
        {"id": "C8", "part": "arm_lower_l_near", "title": "왼 아래팔 원근 단축", "kind": "chain",
         "box": [655, 370, 190, 240], "pivot": [750, 410], "bones": ["arm_lower_l"], "width": 30, "cap": 8,
         "overlap": 4, "scale": 0.55, "near": 1.1, "ghost": "lower_l"},
        {"id": "C9", "part": "cello_near70", "title": "첼로 원근 단축 70%", "kind": "prop",
         "box": [870, 40, 320, 950], "pivot": [1030, 880], "len": 0.7, "ghost": "cello",
         "note": "몸통 앞면이 카메라 쪽으로 기운 첼로. 손잡이 쪽이 가깝고 스크롤 쪽이 멀다. 길이 70%, 폭 약 110%."},
        {"id": "C10", "part": "cello_near45", "title": "첼로 원근 단축 45%", "kind": "prop",
         "box": [1196, 40, 320, 950], "pivot": [1356, 880], "len": 0.45, "ghost": "cello",
         "note": "거의 카메라를 향한 첼로. 길이 45%, 폭 약 119%. f홀과 줄이 짧게 겹쳐 보이고 스크롤이 몸통 뒤로 숨는다."},
    ]},
]


def to_px(cell, unit):
    """Rig-unit point to sheet pixels for a bind-pose cell."""
    return [cell["at"][0] + (unit[0] - cell["unit"][0]) * PPU, cell["at"][1] + (unit[1] - cell["unit"][1]) * PPU]


def bone_length(name):
    head, tail = BONES[name]["head"], BONES[name]["tail"]
    return math.hypot(tail[0] - head[0], tail[1] - head[1])


def texture(name):
    return Image.open(SKIN_DIR / SKIN["parts"][name]["texture"]).convert("RGBA")


def ghost_alpha(image, keep=None):
    """A flat ghost from a part's coverage; `keep` masks rows (numpy bool per pixel)."""
    a = np.array(image)[..., 3] > 40
    if keep is not None:
        a &= keep
    labels, count = ndimage.label(a)
    if count > 1:
        sizes = ndimage.sum(a, labels, range(1, count + 1))
        a = np.isin(labels, 1 + np.nonzero(sizes >= sizes.max() * 0.02)[0])
    out = np.zeros(a.shape + (4,), np.uint8)
    out[a] = GHOST + (255,)
    return Image.fromarray(out, "RGBA")


def cello_upright():
    """The skin's cello turned so the handle points straight down; returns image and grip pixel."""
    spec = SKIN["parts"]["cello"]
    image = texture("cello")
    axis = spec["axis"]  # grip -> scroll, image coordinates
    theta = math.degrees(math.atan2(axis[1], axis[0])) + 90.0  # PIL turns counter-clockwise by theta
    w, h = image.size
    rotated = image.rotate(theta, resample=Image.BICUBIC, expand=True)
    gx, gy = spec["grip_px"][0] - w / 2.0, spec["grip_px"][1] - h / 2.0
    rad = math.radians(theta)
    rx = gx * math.cos(rad) + gy * math.sin(rad)
    ry = -gx * math.sin(rad) + gy * math.cos(rad)
    return rotated, [rotated.width / 2.0 + rx, rotated.height / 2.0 + ry]


def arm_ghost(side, segment):
    """Upper or lower half of the skin's hanging arm, plus the pixel of the segment's start joint."""
    spec = SKIN["parts"][f"arm_{side}"]
    image = texture(f"arm_{side}")
    shoulder = spec["anchor_px"]
    elbow_y = shoulder[1] + 64.0 * PPU
    rows = np.arange(image.height)[:, None].repeat(image.width, axis=1)
    if segment == "upper":
        return ghost_alpha(image, rows < elbow_y + 8 * PPU), shoulder
    return ghost_alpha(image, (rows > elbow_y + 12 * PPU) & (rows < elbow_y + 52 * PPU)), [shoulder[0], elbow_y]


def head_r2():
    """Profile head from the parts sheet R2 (first expression), scaled to the B01 skull."""
    sheet = Image.open(parts_tool.SHEET).convert("RGBA").crop((20, 0, 400, 440))
    a = np.array(sheet)[..., 3] > 40
    ys, xs = np.nonzero(a)
    crop = sheet.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
    target_h = 600  # about the B01 hair height (672 px) less the long back strands
    scale = target_h / crop.height
    return ghost_alpha(crop.resize((round(crop.width * scale), round(crop.height * scale)), Image.LANCZOS))


def paste_clipped(canvas, image, at, box):
    layer = Image.new("RGBA", canvas.size)
    layer.paste(image, (round(at[0]), round(at[1])), image)
    clip = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(clip).rectangle([box[0], box[1], box[0] + box[2], box[1] + box[3]], fill=255)
    layer.putalpha(Image.fromarray(np.minimum(np.array(layer)[..., 3], np.array(clip))))
    canvas.alpha_composite(layer)


def cross(draw, p, r=11, colour=PIVOT, width=3):
    x, y = p
    draw.line([x - r, y, x + r, y], fill=colour, width=width)
    draw.line([x, y - r, x, y + r], fill=colour, width=width)
    draw.ellipse([x - r * 0.55, y - r * 0.55, x + r * 0.55, y + r * 0.55], outline=colour, width=2)


def dashed_rect(draw, box, colour=BOX, dash=14):
    x0, y0, w, h = box
    x1, y1 = x0 + w, y0 + h
    for x in range(x0, x1, dash * 2):
        draw.line([x, y0, min(x + dash, x1), y0], fill=colour, width=2)
        draw.line([x, y1, min(x + dash, x1), y1], fill=colour, width=2)
    for y in range(y0, y1, dash * 2):
        draw.line([x0, y, x0, min(y + dash, y1)], fill=colour, width=2)
        draw.line([x1, y, x1, min(y + dash, y1)], fill=colour, width=2)


def build_cell(canvas, draw, cell):
    """Draws ghost, bones and pivot; returns the cell's JSON record."""
    box = cell["box"]
    record = {k: cell[k] for k in ("id", "part", "title", "kind", "box") if k in cell}
    record["note"] = cell.get("note", "")
    record["slot"] = cell.get("slot", "")
    record["replaces"] = cell.get("replaces", "")
    bones = []
    if cell["kind"] == "bind":
        part_spec = SKIN["parts"].get(cell["ghost"])
        if cell["ghost"] == "head_r2":
            ghost = head_r2()
            neck = to_px(cell, BONES["head"]["head"])
            paste_clipped(canvas, ghost, [neck[0] - ghost.width * 0.55, neck[1] - ghost.height * 0.6], box)
        else:
            image = texture(cell["ghost"])
            if cell["ghost"] == "hair":
                ribbon = SKIN["parts"]["ribbon"]
                offset = [(ribbon["anchor_unit"][i] - part_spec["anchor_unit"][i]) * PPU for i in (0, 1)]
                image = image.copy()
                image.alpha_composite(texture("ribbon"), (round(offset[0]), round(offset[1])))
            keep = None
            if "cut_y" in cell:
                rows = np.arange(image.height)[:, None].repeat(image.width, axis=1)
                keep = rows < (cell["cut_y"] - part_spec["anchor_unit"][1]) * PPU
            ghost = ghost_alpha(image, keep)
            if cell.get("turned"):
                squeeze = math.cos(math.radians(cell["turned"])) * 0.35 + 0.65
                ghost = ghost.resize((round(ghost.width * squeeze), ghost.height), Image.LANCZOS)
            at = to_px(cell, part_spec["anchor_unit"])
            if cell.get("turned"):
                centre = to_px(cell, [-36.4, 0])[0]
                at[0] = centre - (centre - at[0]) * (ghost.width / image.width)
            paste_clipped(canvas, ghost, at, box)
        for name in cell["bones"]:
            a, b = to_px(cell, BONES[name]["head"]), to_px(cell, BONES[name]["tail"])
            bones.append({"bone": name, "from": [round(a[0], 1), round(a[1], 1)], "to": [round(b[0], 1), round(b[1], 1)],
                          "from_unit": BONES[name]["head"], "to_unit": BONES[name]["tail"]})
        pivot = to_px(cell, BONES[cell["pivot_bone"]]["head"])
        if cell.get("skull"):
            c = to_px(cell, [-41.0, -372.0])
            r = RIG["head_radius"] * PPU
            draw.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], outline=BONE, width=2)
            draw.line([c[0], c[1], c[0] + r * 1.15, c[1] + 10], fill=BONE, width=3)  # face direction
        if cell["part"].startswith("torso"):
            turned = math.radians(cell.get("turned", 0))
            half = RIG["shoulder_half_width"] * math.cos(turned * 0.6)
            mid = to_px(cell, [-36.4, -262.0])
            for sx in (-1, 1):
                p = [mid[0] + sx * half * PPU, mid[1]]
                draw.ellipse([p[0] - 6, p[1] - 6, p[0] + 6, p[1] + 6], fill=BONE)
            draw.line([mid[0] - half * PPU, mid[1], mid[0] + half * PPU, mid[1]], fill=BONE, width=2)
            cut = to_px(cell, [0, cell["cut_y"]])[1]
            draw.line([box[0] + 10, cut, box[0] + box[2] - 10, cut], fill=PIVOT, width=2)
            spine = mid[0] - math.sin(turned) * RIG["torso_radius"] * PPU * 0.8
            for yy in range(round(mid[1]) - 40, round(cut), 16):
                draw.line([spine, yy, spine, yy + 8], fill=BONE, width=2)
            record["back_centre_x_px"] = round(spine, 1)
            record["hem_y_px"] = round(cut, 1)
            record["shoulders_px"] = [[round(mid[0] - half * PPU, 1), round(mid[1], 1)],
                                      [round(mid[0] + half * PPU, 1), round(mid[1], 1)]]
        record["pivot_px"] = [round(pivot[0], 1), round(pivot[1], 1)]
        record["pivot_unit"] = BONES[cell["pivot_bone"]]["head"]
        record["bind"] = "B01 R5 바인드 자세 그대로(회전 없음)"
    elif cell["kind"] == "chain":
        scale = cell.get("scale", 1.0)
        near = cell.get("near", 1.0)
        pivot = cell["pivot"]
        y = pivot[1]
        width = cell["width"] * near * PPU
        cap = cell.get("cap", 0) * PPU * near
        total = sum(bone_length(n) for n in cell["bones"]) * scale * PPU
        over = cell.get("overlap", 0) * PPU
        x0, x1 = pivot[0] - width / 2, pivot[0] + width / 2
        if cell["ghost"].startswith(("upper", "lower")):
            segment, side = cell["ghost"].split("_")
            ghost, joint = arm_ghost(side, segment)
            if scale != 1.0:
                ghost = ghost.resize((round(ghost.width * near), round(ghost.height * scale)), Image.LANCZOS)
                joint = [joint[0] * near, joint[1] * scale]
            paste_clipped(canvas, ghost, [pivot[0] - joint[0], pivot[1] - joint[1]], box)
        else:
            draw.rounded_rectangle([x0, y - cap, x1, y + total + over], radius=width * 0.3, fill=GHOST)
        for name in cell["bones"]:
            length = bone_length(name) * scale * PPU
            bones.append({"bone": name, "from": [pivot[0], round(y, 1)], "to": [pivot[0], round(y + length, 1)],
                          "length_unit": round(bone_length(name) * scale, 1)})
            draw.ellipse([pivot[0] - 5, y + length - 5, pivot[0] + 5, y + length + 5], fill=BONE)
            y += length
        record.update({"pivot_px": pivot, "angle_deg": 0, "direction": "아래로 수직",
                       "length_px": round(total, 1), "width_px": round(width, 1), "cap_px": round(cap, 1),
                       "overlap_px": round(over, 1), "length_scale": scale, "width_scale": near})
        draw.rectangle([x0, pivot[1] - cap, x1, pivot[1] + total + over], outline=BONE, width=1)
    elif cell["kind"] == "grip":
        spec = SKIN["parts"][f"hand_{cell['side']}"]
        image = texture(f"hand_{cell['side']}")
        grip = [spec["anchor_px"][0], spec["anchor_px"][1] + 122.0 * PPU]
        scale = 1.5  # drawn 1.5x larger than the rig, the rig scales it down: fingers stay readable
        ghost = ghost_alpha(image).resize((round(image.width * scale), round(image.height * scale)), Image.LANCZOS)
        pivot = cell["pivot"]
        handle = 13.0 * PPU * scale
        draw.rectangle([pivot[0] - handle / 2, box[1] + 20, pivot[0] + handle / 2, box[1] + box[3] - 20],
                       outline=BONE, width=2)
        paste_clipped(canvas, ghost, [pivot[0] - grip[0] * scale, pivot[1] - grip[1] * scale], box)
        draw.line([pivot[0], pivot[1] - 150, pivot[0], pivot[1] - 40], fill=BONE, width=3)  # forearm direction
        record.update({"pivot_px": pivot, "draw_scale": scale, "px_per_unit": round(PPU * scale, 3),
                       "handle_width_px": round(handle, 1), "handle_axis": "세로(위쪽이 첼로 몸통)",
                       "fist_size_px": [round(image.width * scale), round(image.height * scale)]})
    elif cell["kind"] == "prop":
        image, grip = cello_upright()
        length, width = cell["len"], 1.0 + RIG["prop_near_gain"] * (1.0 - cell["len"])
        ghost = ghost_alpha(image).resize((round(image.width * width), round(image.height * length)), Image.LANCZOS)
        pivot = cell["pivot"]
        paste_clipped(canvas, ghost, [pivot[0] - grip[0] * width, pivot[1] - grip[1] * length], box)
        full = math.dist(SKIN["parts"]["cello"]["grip_px"], SKIN["parts"]["cello"]["tip_px"])
        tip = [pivot[0], pivot[1] - full * length]
        draw.line([pivot, tip], fill=BONE, width=3)
        draw.ellipse([tip[0] - 6, tip[1] - 6, tip[0] + 6, tip[1] + 6], fill=BONE)
        record.update({"pivot_px": pivot, "tip_px": [tip[0], round(tip[1], 1)], "axis": [0, -1],
                       "length_scale": length, "width_scale": round(width, 3),
                       "grip_to_tip_px": round(full * length, 1)})
    cross(draw, record["pivot_px"])
    record["bones"] = bones
    record["px_per_unit"] = record.get("px_per_unit", PPU)
    return record


def label(draw, cell, record, fonts):
    x, y = cell["box"][0], cell["box"][1]
    draw.rectangle([x, y - 34, x + cell["box"][2], y - 2], fill=(40, 46, 66))
    head = fonts[0] if cell["box"][2] >= 260 else fonts[2]
    draw.text((x + 6, y - 30), f"{cell['id']} {cell['part']}", font=head, fill=(255, 255, 255))
    lines = [cell["title"], f"피벗 {record['pivot_px'][0]:.0f},{record['pivot_px'][1]:.0f}"]
    if "length_px" in record:
        lines.append(f"길이 {record['length_px']:.0f} · 폭 {record['width_px']:.0f}px")
    yy = y + cell["box"][3] - 22 * len(lines) - 6
    for line in lines:
        draw.text((x + 8, yy), line, font=fonts[1], fill=(30, 34, 48))
        yy += 22


def build_sheet(sheet, fonts):
    canvas = Image.new("RGBA", SIZE, GUIDE_BG + (255,))
    draw = ImageDraw.Draw(canvas)
    records = []
    for cell in sheet["cells"]:
        dashed_rect(draw, cell["box"])
        records.append(build_cell(canvas, draw, cell))
        draw = ImageDraw.Draw(canvas)
    guide = canvas.copy()
    guide.convert("RGB").save(OUT / f"{sheet['id']}_guide.png", optimize=True)
    layout = canvas.copy()
    d = ImageDraw.Draw(layout)
    for cell, record in zip(sheet["cells"], records):
        label(d, cell, record, fonts)
    d.text((SIZE[0] - 360, SIZE[1] - 34), sheet["title"], font=fonts[0], fill=(30, 34, 48))
    layout.convert("RGB").save(OUT / f"{sheet['id']}_layout.jpg", quality=88)
    return records


def palette():
    rgb, alpha = parts_tool.load_b01()
    solid = alpha > 0.95
    names = {"hair": "머리카락", "red": "리본·타이 빨강", "gold": "금색 장식", "skin": "피부",
             "navy": "연미복 네이비", "white": "바지·테두리 흰색", "wood": "첼로 나무", "ink": "외곽선"}
    found = {}
    masks = parts_tool.classes(rgb)
    masks["hair"] = masks["hair"] & ~masks["skin"] & ~masks["red"] & ~masks["wood"]
    for key, mask in masks.items():
        pick = mask & solid
        if pick.sum() < 200:
            continue
        values = rgb[pick]
        mid = np.median(values, axis=0)
        dark = np.percentile(values.mean(axis=1), 15)
        light = np.percentile(values.mean(axis=1), 85)
        shade = np.median(values[values.mean(axis=1) <= dark], axis=0)
        high = np.median(values[values.mean(axis=1) >= light], axis=0)
        found[key] = {"name": names[key], "base": hexc(mid), "shadow": hexc(shade), "light": hexc(high),
                      "pixels": int(pick.sum())}
    image = Image.new("RGB", (960, 80 + 70 * len(found)), (250, 250, 250))
    d = ImageDraw.Draw(image)
    font = ImageFont.truetype(FONT, 22)
    d.text((20, 24), "B01 R5 측정 색상 (그림자 · 기본 · 밝은 면)", font=font, fill=(20, 20, 30))
    y = 70
    for key, c in found.items():
        for i, tone in enumerate(("shadow", "base", "light")):
            d.rectangle([20 + i * 110, y, 120 + i * 110, y + 56], fill=c[tone], outline=(120, 120, 120))
        d.text((360, y + 14), f"{c['name']} ({key})  {c['shadow']} · {c['base']} · {c['light']}", font=font,
               fill=(20, 20, 30))
        y += 70
    image.save(OUT / "palette.png", optimize=True)
    return found


def hexc(c):
    return "#%02X%02X%02X" % tuple(int(round(v)) for v in c)


def reference_board(fonts):
    """B01 R5 with the official design and parts sheets, for people (the official files go in the ZIP)."""
    board = Image.new("RGB", (2048, 1024), (236, 236, 236))
    b01 = Image.open(parts_tool.B01).convert("RGBA")
    b01 = b01.resize((683, 1024), Image.LANCZOS)
    base = Image.new("RGBA", b01.size, (236, 236, 236, 255))
    base.alpha_composite(b01)
    board.paste(base.convert("RGB"), (0, 0))
    for i, name in enumerate(("encore_design_sheet.png", "encore_parts_sheet_r2.png")):
        image = Image.open(ROOT / "art_source/encore" / name).convert("RGBA").resize((1024, 683), Image.LANCZOS)
        image = image.crop((0, 0, 1024, 512)) if i else image.crop((0, 0, 1024, 512))
        bg = Image.new("RGBA", image.size, (236, 236, 236, 255))
        bg.alpha_composite(image)
        board.paste(bg.convert("RGB"), (720, i * 512))
    d = ImageDraw.Draw(board)
    d.text((20, 20), "B01 R5 (공식 기준)", font=fonts[0], fill=(20, 20, 30))
    d.text((1760, 20), "디자인 시트", font=fonts[0], fill=(20, 20, 30))
    d.text((1760, 532), "부품 시트 R2", font=fonts[0], fill=(20, 20, 30))
    board.save(OUT / "reference_board.jpg", quality=88)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    fonts = (ImageFont.truetype(FONT, 22), ImageFont.truetype(FONT, 17), ImageFont.truetype(FONT, 15))
    data = {"schema_version": 1, "task": "PB-ANIM-003-R1", "sheet_size": list(SIZE), "px_per_unit": PPU,
            "rig": "prototypes/anim_003/rig_back.json", "background": "투명 (RGBA, 부품 밖 alpha 0)",
            "sheets": []}
    for sheet in SHEETS:
        data["sheets"].append({"id": sheet["id"], "title": sheet["title"], "guide": f"{sheet['id']}_guide.png",
                               "cells": build_sheet(sheet, fonts)})
    data["palette"] = palette()
    reference_board(fonts)
    (OUT / "part_sheets.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n")
    print("cells", sum(len(s["cells"]) for s in data["sheets"]), "->", OUT)


if __name__ == "__main__":
    main()
