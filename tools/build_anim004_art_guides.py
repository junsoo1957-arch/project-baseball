"""PB-ANIM-004 PoC: guide sheets for the common pitcher parts to be drawn in GPT.

Three 1536x1024 sheets (head and cap, torso and legs, arms and hands). Every cell holds one part of the temporary
pitcher (prototypes/anim_004/skins) at its exact size in the rig's own scale (2.256 px per rig unit, the Encore
scale), so a drawn sheet can be cut and bound to rig_pitcher_poc.json (the PoC skeleton, renamed in R1) without
resizing: the ghost silhouette is the temporary part, the blue lines are the bones that bend it and the red dots their pivots.

Outputs in docs/pb-anim-004-poc/:
  sheetN_guide.png   clean guide to attach to the image prompt (cell boxes, ghosts, bones; no text)
  sheetN_layout.jpg  the same guide for people: part IDs, sizes, team colour areas (navy main, gold accent, white)
  part_sheets.json   cells, part ids, texture names, sheet pixel origin, size, anchor unit, bones in sheet pixels
  palette.png        the temporary palette and the team mask colours the parts must keep

Run: python3 tools/build_anim004_art_guides.py
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import build_anim004_pitcher_parts as parts_tool  # noqa: E402  (palette and team mask roles)

RIG = json.loads((ROOT / "prototypes/anim_004/rig_pitcher_poc.json").read_text())
SKINS = ROOT / "prototypes/anim_004/skins"
OUT = ROOT / "docs/pb-anim-004-poc"
FONT = str(ROOT / "assets/fonts/diamond_sans_korean.otf")
SIZE = (1536, 1024)
PAD = 22
BONES = {b[0]: {"parent": b[1], "head": b[2], "tail": b[3]} for b in RIG["bones"]}

GUIDE_BG = (236, 236, 236)
GHOST = (196, 200, 210)
BOX = (150, 156, 170)
BONE = (64, 132, 220)
PIVOT = (220, 40, 40)
MASK_TINT = {0: (34, 46, 74), 1: (250, 198, 66), 2: (255, 255, 255)}

# Cells per sheet: rows of [set, part]; cells are packed left to right at the parts' own size.
SHEETS = [
    {"id": "sheet1", "title": "시트 1 · 머리·모자·얼굴 (3방향)", "rows": [
        [["face_a", "head_front"], ["face_a", "head_front34"], ["face_a", "head_side"], ["body_a", "hair_back"]],
        [["cap_a", "cap_front"], ["cap_a", "cap_front34"], ["cap_a", "cap_side"]],
        [["face_a", "face_front"], ["face_a", "face_front34"], ["face_a", "face_side"]],
    ]},
    {"id": "sheet2", "title": "시트 2 · 몸통 3방향·골반·다리", "rows": [
        [["body_a", "torso_front"], ["body_a", "torso_front34"], ["body_a", "torso_side"], ["body_a", "leg_r"],
         ["body_a", "leg_l"], ["body_a", "seat"]],
    ]},
    {"id": "sheet3", "title": "시트 3 · 팔·원근 팔·손·글러브·공", "rows": [
        [["body_a", "arm_r"], ["body_a", "arm_l"], ["body_a", "arm_r_near"], ["body_a", "arm_l_near"],
         ["body_a", "hand_r"], ["glove_a", "hand_l"], ["glove_b", "hand_l"], ["", "ball"]],
    ]},
]

NOTES = {
    "head_front": "정면 머리(피부·귀·모자 아래 머리카락). 얼굴 이목구비는 그리지 않는다(face_front). 모자 챙 아래 이마 선까지.",
    "head_front34": "3/4 머리(얼굴이 화면 왼쪽, 투수 오른쪽을 본다). 왼쪽 귀가 보이고 오른쪽 귀는 숨는다.",
    "head_side": "측면 머리(세트 자세, 얼굴이 화면 왼쪽 = 포수 방향). 뒤통수와 귀가 크게 보인다.",
    "hair_back": "모자 뒤로 나온 뒷머리(스프링 2관절). 머리 피벗 아래로 늘어진다.",
    "cap_front": "정면 모자. 몸체=팀 주색(네이비), 챙·단추·로고 테두리=보조색(골드). 로고 자리는 비운다.",
    "cap_front34": "3/4 모자. 챙이 화면 왼쪽으로 돌아간다.",
    "cap_side": "측면 모자. 챙이 화면 왼쪽으로 길게 나온다.",
    "face_front": "정면 이목구비(눈·눈썹·입·볼). 투명 배경 위 얼굴 요소만. 표정은 집중(입 다묾).",
    "face_front34": "3/4 이목구비. 먼 쪽 눈은 좁게.",
    "face_side": "측면 이목구비. 눈 하나와 코끝·입 옆선.",
    "torso_front": "정면 상의(유니폼 상의, 허리 벨트까지). 몸통 원통에 감기는 그림이라 좌우 끝이 옆구리.",
    "torso_front34": "3/4 상의(가슴이 화면 왼쪽으로 45° 돌아감). 단추줄이 왼쪽으로 옮겨 간다.",
    "torso_side": "측면 상의(세트 자세). 왼쪽 어깨가 앞, 등번호 일부가 오른쪽에 보인다.",
    "seat": "골반·벨트 아래 바지 엉덩이. 두 다리 위를 덮는 이음 부품.",
    "leg_r": "오른다리(축발, 화면 왼쪽). 허벅지→무릎→스파이크. 무릎·발목에서 굽는다. 스타킹=팀 주색.",
    "leg_l": "왼다리(내딛는 발, 화면 오른쪽). leg_r과 같은 규칙.",
    "arm_r": "던지는 오른팔(화면 왼쪽). 반소매 언더셔츠=팀 주색, 팔꿈치에서 굽는다. 손은 그리지 않는다.",
    "arm_l": "글러브 쪽 왼팔. arm_r 거울.",
    "arm_r_near": "카메라 쪽으로 뻗은 오른팔 원근 단축(길이 55%, 릴리스 순간). 소매 단면 타원이 보인다.",
    "arm_l_near": "카메라 쪽으로 뻗은 왼팔 원근 단축.",
    "hand_r": "공을 쥐는 오른손(검지·중지를 공 위에). 공은 그리지 않는다(별도 ball).",
    "hand_l": "글러브. 장비 교체 단위(가죽색·끈색 자유, 팀색 없음).",
    "ball": "야구공(지름 20단위). 빨간 실밥 두 줄. 그림자 없이.",
}


def part_info(set_id, part):
    if part == "ball":
        return {"texture": "ball.png", "size": [45, 45], "anchor_px": [22.5, 22.5], "anchor_unit": [0.0, 0.0],
                "px_per_unit": 2.256, "bones": [], "set": "", "file": SKINS / "ball.png"}
    skin = json.loads((SKINS / set_id / "skin.json").read_text())
    info = dict(skin["parts"][part])
    info["set"] = set_id
    info["file"] = SKINS / set_id / info["texture"]
    if "mask" in info:
        info["mask_file"] = SKINS / set_id / info["mask"]
    return info


def unit_to_px(info, origin, unit):
    ppu = info["px_per_unit"]
    ppu = ppu if isinstance(ppu, list) else [ppu, ppu]
    return [origin[0] + info["anchor_px"][0] + (unit[0] - info["anchor_unit"][0]) * ppu[0],
            origin[1] + info["anchor_px"][1] + (unit[1] - info["anchor_unit"][1]) * ppu[1]]


def layout(sheet):
    """Packs each row left to right, rows top to bottom, centred; returns cells with their origin."""
    cells = []
    y = 70
    letter = "ABC"[SHEETS.index(sheet)]
    for row in sheet["rows"]:
        infos = [part_info(s, p) for s, p in row]
        width = sum(i["size"][0] for i in infos) + PAD * 2 * len(infos) + 12 * (len(infos) - 1)
        height = max(i["size"][1] for i in infos) + PAD * 2
        x = (SIZE[0] - width) // 2
        for (set_id, part), info in zip(row, infos):
            box = [x, y, info["size"][0] + PAD * 2, height]
            origin = [x + PAD, y + PAD + (height - PAD * 2 - info["size"][1]) // 2]
            cells.append({"id": "%s%d" % (letter, len(cells) + 1), "set": set_id, "part": part, "info": info,
                          "box": box, "origin": origin})
            x += box[2] + 12
        y += height + 18
    assert y <= SIZE[1], "%s overflows (%d)" % (sheet["id"], y)
    return cells


def draw_sheet(sheet, cells, labels):
    img = Image.new("RGB", SIZE, GUIDE_BG)
    draw = ImageDraw.Draw(img)
    font = ImageFont.truetype(FONT, 17)
    small = ImageFont.truetype(FONT, 14)
    if labels:
        draw.text((24, 18), "PB-ANIM-004 공통 투수 · " + sheet["title"] + " · 2.256 px/단위 · 투명 배경",
                  font=ImageFont.truetype(FONT, 24), fill=(40, 44, 56))
    for cell in cells:
        info = cell["info"]
        x, y, w, h = cell["box"]
        draw.rectangle([x, y, x + w, y + h], outline=BOX, width=2)
        part = Image.open(info["file"]).convert("RGBA")
        alpha = np.array(part)[:, :, 3]
        ghost = np.zeros((*alpha.shape, 4), np.uint8)
        ghost[:, :, :3] = GHOST
        ghost[:, :, 3] = (alpha > 24) * 255
        if labels and "mask_file" in info:
            mask = np.array(Image.open(info["mask_file"]).convert("RGB"))
            for role, tint in MASK_TINT.items():
                hit = (mask[:, :, role] > 128) & (alpha > 24)
                ghost[hit, :3] = (np.array(tint) * 0.55 + np.array(GHOST) * 0.45).astype(np.uint8)
        img.paste(Image.fromarray(ghost), tuple(cell["origin"]), Image.fromarray(ghost))
        # Bones and pivots, clipped to the cell; a hand hangs from the wrist (the end of the forearm bone).
        over = Image.new("RGBA", SIZE, (0, 0, 0, 0))
        odraw = ImageDraw.Draw(over)
        for bone in info.get("bones", []):
            a = unit_to_px(info, cell["origin"], BONES[bone]["head"])
            b = unit_to_px(info, cell["origin"], BONES[bone]["tail"])
            if info.get("kind") == "hand":
                a, b = b, [b[0] + (b[0] - a[0]) * 0.5, b[1] + (b[1] - a[1]) * 0.5]
            odraw.line([tuple(a), tuple(b)], fill=BONE, width=3)
            odraw.ellipse([a[0] - 5, a[1] - 5, a[0] + 5, a[1] + 5], fill=PIVOT)
        if cell["part"].startswith(("head_", "cap_", "face_")):
            # Head centre: heads, caps and faces of one angle overlap on this cross.
            c = unit_to_px(info, cell["origin"], list(parts_tool.HEAD_C))
            odraw.line([(c[0] - 14, c[1]), (c[0] + 14, c[1])], fill=PIVOT, width=2)
            odraw.line([(c[0], c[1] - 14), (c[0], c[1] + 14)], fill=PIVOT, width=2)
        if cell["part"] == "ball":
            c = cell["origin"][0] + 22.5, cell["origin"][1] + 22.5
            odraw.ellipse([c[0] - 5, c[1] - 5, c[0] + 5, c[1] + 5], fill=PIVOT)
        crop = (x + 1, y + 1, x + w, y + h)
        img.paste(over.crop(crop), crop[:2], over.crop(crop))
        if labels:
            draw.text((x + 6, y + 4), "%s %s" % (cell["id"], cell["part"]), font=font, fill=(20, 24, 36))
            draw.text((x + 6, y + h - 20), "%dx%d" % tuple(info["size"]), font=small, fill=(70, 76, 90))
    if labels:
        ly = SIZE[1] - 30
        lx = 24
        for text, colour in [("뼈", BONE), ("피벗(뼈 시작점)·머리 중심 +", PIVOT), ("팀 주색 영역", MASK_TINT[0]),
                             ("보조색 영역", MASK_TINT[1]), ("흰 천", (250, 250, 250)), ("유령=임시 부품 실루엣", GHOST)]:
            draw.rectangle([lx, ly, lx + 18, ly + 18], fill=colour, outline=(90, 90, 90))
            draw.text((lx + 24, ly - 1), text, font=small, fill=(40, 44, 56))
            lx += 34 + int(draw.textlength(text, font=small)) + 18
    return img


def palette():
    names = [("navy", "팀 주색 (마스크 R)"), ("gold", "팀 보조색 (마스크 G)"), ("white", "흰 천 (마스크 B)"),
             ("pants", "바지"), ("skin", "피부"), ("shoe", "스파이크"), ("eye", "눈"), ("mouth", "입")]
    font = ImageFont.truetype(FONT, 18)
    img = Image.new("RGB", (880, 70 + 64 * ((len(names) + 1) // 2) + 64), (248, 248, 250))
    draw = ImageDraw.Draw(img)
    draw.text((20, 16), "PB-ANIM-004 임시 팔레트 · 외곽선 #%02x%02x%02x · 셀 음영 1단" % parts_tool.INK,
              font=ImageFont.truetype(FONT, 22), fill=(30, 30, 40))
    for i, (key, label) in enumerate(names):
        x, y = 20 + (i % 2) * 430, 64 + (i // 2) * 64
        base, shade = parts_tool.C[key], parts_tool.C.get(key + "_sh", parts_tool.C[key])
        draw.rectangle([x, y, x + 48, y + 48], fill=base, outline=parts_tool.INK, width=2)
        draw.rectangle([x + 52, y, x + 100, y + 48], fill=shade, outline=parts_tool.INK, width=2)
        draw.text((x + 112, y + 2), label, font=font, fill=(30, 30, 40))
        draw.text((x + 112, y + 26), "#%02x%02x%02x / #%02x%02x%02x" % (*base, *shade), font=font, fill=(90, 90, 100))
    y = 64 + 64 * ((len(names) + 1) // 2)
    draw.text((20, y + 8), "팀 색은 그대로 그리고, 주색·보조색 영역이 다른 색과 섞이지 않게 평면 채색한다.", font=font,
              fill=(30, 30, 40))
    return img


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    spec = {"schema_version": 1, "task": "PB-ANIM-004-POC", "sheet_size": list(SIZE), "px_per_unit": 2.256,
            "rig": "prototypes/anim_004/rig_pitcher_poc.json", "temp_parts": "prototypes/anim_004/skins",
            "background": "투명 (RGBA, 부품 밖 alpha 0)",
            "mask_roles": {"R": "팀 주색 (임시 네이비 #222e4a)", "G": "팀 보조색 (임시 골드 #fac642)", "B": "흰 천"},
            "sheets": []}
    for sheet in SHEETS:
        cells = layout(sheet)
        draw_sheet(sheet, cells, False).save(OUT / ("%s_guide.png" % sheet["id"]))
        draw_sheet(sheet, cells, True).save(OUT / ("%s_layout.jpg" % sheet["id"]), quality=90)
        entries = []
        for cell in cells:
            info = cell["info"]
            entries.append({
                "id": cell["id"], "set": cell["set"], "part": cell["part"], "texture": info["texture"],
                "box": cell["box"], "origin_px": cell["origin"], "size": info["size"],
                "anchor_px": info["anchor_px"], "anchor_unit": info["anchor_unit"],
                "px_per_unit": info["px_per_unit"], "kind": info.get("kind", "sprite"),
                "slot": (info.get("slots") or [""])[0], "z": info.get("z", info.get("layer", 0)),
                "team_mask": "mask" in info, "note": NOTES.get(cell["part"], ""),
                "bones": [{"bone": b,
                           "from": [round(v, 1) for v in unit_to_px(info, cell["origin"], BONES[b]["head"])],
                           "to": [round(v, 1) for v in unit_to_px(info, cell["origin"], BONES[b]["tail"])],
                           "from_unit": BONES[b]["head"], "to_unit": BONES[b]["tail"]}
                          for b in info.get("bones", [])]})
        spec["sheets"].append({"id": sheet["id"], "title": sheet["title"], "guide": "%s_guide.png" % sheet["id"],
                               "cells": entries})
        print(sheet["id"], len(cells), "cells")
    (OUT / "part_sheets.json").write_text(json.dumps(spec, ensure_ascii=False, indent=1) + "\n")
    palette().save(OUT / "palette.png")


if __name__ == "__main__":
    main()
