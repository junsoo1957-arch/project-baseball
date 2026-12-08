#!/usr/bin/env python3
"""PB-ANIM-002-R1 art spec: Encore part atlas diagrams (pivot and tip per part, 2x) per view.

Usage: python3 tools/encore_part_atlas.py /abs/out_dir   (writes parts_encore_<back|front|side>.png)
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
root = os.path.join(REPO, "assets/characters/rig/encore")
skin = json.load(open(root + "/skin.json"))
font = ImageFont.truetype(os.path.join(REPO, "assets/fonts/diamond_sans_korean.otf"), 20)
big = ImageFont.truetype(os.path.join(REPO, "assets/fonts/diamond_sans_korean.otf"), 30)
out = sys.argv[1]
for view in ["back", "front", "side"]:
    names = sorted(k.split("/")[1] for k in skin["pivots"] if k.startswith(view + "/"))
    cells = []
    for name in names:
        im = Image.open(f"{root}/{view}/{name}.png").convert("RGBA")
        im = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
        cells.append((name, im))
    cols, cw, ch = 5, 400, 470
    rows = (len(cells) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cw, 90 + rows * ch), (244, 241, 234, 255))
    d = ImageDraw.Draw(sheet)
    d.text((20, 20), f"앙코르 {view} 부품 · 원본 픽셀 2배 확대 · 빨강 + = 피벗(회전 중심), 파랑 o = 끝점(tip) · 좌표는 부품 PNG 픽셀 · 회색 = 구단 색 교체 영역", font=big, fill=(0, 0, 0))
    for i, (name, im) in enumerate(cells):
        x0, y0 = (i % cols) * cw, 90 + (i // cols) * ch
        scale = min(1.0, 360 / im.width, 360 / im.height)
        if scale < 1:
            im = im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
        k = 2 * scale
        ox, oy = x0 + (cw - im.width) // 2, y0 + 64 + (380 - im.height) // 2
        d.rectangle([ox - 1, oy - 1, ox + im.width, oy + im.height], outline=(180, 180, 180))
        sheet.alpha_composite(im, (ox, oy))
        pv = skin["pivots"][f"{view}/{name}"]
        px, py = ox + pv[0] * k, oy + pv[1] * k
        d.line([px - 12, py, px + 12, py], fill=(220, 30, 30), width=4)
        d.line([px, py - 12, px, py + 12], fill=(220, 30, 30), width=4)
        label = f"{name}  {im.width*1/k:.0f}x{im.height*1/k:.0f}px\n피벗 ({pv[0]}, {pv[1]})"
        tip = skin["tips"].get(f"{view}/{name}")
        if tip:
            tx, ty = ox + tip[0] * k, oy + tip[1] * k
            d.ellipse([tx - 9, ty - 9, tx + 9, ty + 9], outline=(30, 90, 220), width=4)
            label += f"  끝 ({tip[0]}, {tip[1]})"
        d.multiline_text((x0 + 10, y0 + 4), label, font=font, fill=(0, 0, 0), spacing=2)
    sheet.convert("RGB").save(f"{out}/parts_encore_{view}.png")
    print(view, len(cells), sheet.size)
