"""Draw the temporary SD body parts for the 2D bone rig (PB-ART-004-R1).

The parts follow data/characters/rig_spec.json: every canvas and pivot comes from the spec, so the
temporary set and the final artwork share one template. Each part is written as:

  <out>/<view>/<part>.png       colour art; uniform areas are painted neutral grey (158) with shading
  <out>/<view>/<part>_mask.png  kit mask: R = main colour, G = accent, B = pants, black = keep

The design follows the PB-ART-003 temporary SD figure. It is not a final character design.
Usage: python3 tools/build_temp_rig_parts.py [--scale 0.5] [--out assets/characters/rig/temp_sd]
"""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SPEC = ROOT / "data/characters/rig_spec.json"
SUPERSAMPLE = 4
OUTLINE = 5.0

UNI = (158, 158, 158)
SKIN = (240, 181, 131)
HAIR = (58, 40, 32)
INK = (16, 26, 49)
SHOE = (30, 36, 52)
SOLE = (228, 228, 222)
LEATHER = (156, 92, 46)
LEATHER_DARK = (104, 58, 28)
LACE = (70, 38, 18)
WOOD = (217, 166, 107)
GRIP = (44, 52, 68)
BELT = (28, 34, 48)
BUCKLE = (200, 200, 190)
WHITE = (255, 255, 255)
EYE = (30, 30, 48)
GUARD = (46, 50, 62)
MAIN, ACCENT, PANTS = "R", "G", "B"


class Part:
    """Layered drawing in rig pixels. Shapes get one shared ink outline; details are drawn on top."""

    def __init__(self, size, scale):
        self.k = scale * SUPERSAMPLE
        self.size = (int(round(size[0] * self.k)), int(round(size[1] * self.k)))
        self.out_size = (max(1, int(round(size[0] * scale))), max(1, int(round(size[1] * scale))))
        self.shapes = []
        self.details = []

    def _mask(self, kind, geometry, width=0.0):
        layer = Image.new("L", self.size, 0)
        draw = ImageDraw.Draw(layer)
        k = self.k
        if kind == "ellipse":
            cx, cy, rx, ry = geometry
            draw.ellipse([(cx - rx) * k, (cy - ry) * k, (cx + rx) * k, (cy + ry) * k], fill=255)
        elif kind == "poly":
            draw.polygon([(x * k, y * k) for x, y in geometry], fill=255)
        elif kind == "rrect":
            x0, y0, x1, y1, radius = geometry
            draw.rounded_rectangle([x0 * k, y0 * k, x1 * k, y1 * k], radius=radius * k, fill=255)
        elif kind == "capsule":
            (x0, y0), (x1, y1), radius = geometry
            draw.line([x0 * k, y0 * k, x1 * k, y1 * k], fill=255, width=int(radius * 2 * k))
            for x, y in ((x0, y0), (x1, y1)):
                draw.ellipse([(x - radius) * k, (y - radius) * k, (x + radius) * k, (y + radius) * k], fill=255)
        elif kind == "line":
            draw.line([(x * k, y * k) for x, y in geometry], fill=255, width=max(1, int(width * k)), joint="curve")
        elif kind == "half":
            cx, cy, rx, ry = geometry
            points = [(cx + rx * np.cos(a), cy + ry * np.sin(a)) for a in np.linspace(np.pi, 2 * np.pi, 33)]
            draw.polygon([(x * k, y * k) for x, y in points], fill=255)
        return np.asarray(layer, dtype=np.float32) / 255.0

    def shape(self, kind, geometry, color, channel=None, shade=1.0):
        self.shapes.append((self._mask(kind, geometry), color, channel, shade))

    def detail(self, kind, geometry, color, channel=None, width=0.0, shade=1.0):
        self.details.append((self._mask(kind, geometry, width), color, channel, shade))

    def render(self):
        h, w = self.size[1], self.size[0]
        rgb = np.zeros((h, w, 3), np.float32)
        alpha = np.zeros((h, w), np.float32)
        kit = np.zeros((h, w, 3), np.float32)
        union = np.zeros((h, w), np.float32)
        for mask, *_ in self.shapes:
            union = np.maximum(union, mask)
        size = int(OUTLINE * self.k) * 2 + 1
        outline = Image.fromarray((union * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(size))
        outline = np.asarray(outline, np.float32) / 255.0
        rgb[:] = INK
        alpha = outline.copy()
        ys = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
        xs = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :]
        for mask, color, channel, shade in self.shapes + self.details:
            rows = np.where(mask.any(axis=1))[0]
            cols = np.where(mask.any(axis=0))[0]
            if rows.size == 0:
                continue
            top, bottom = ys[rows[0], 0], ys[rows[-1], 0]
            left, right = xs[0, cols[0]], xs[0, cols[-1]]
            v = np.clip((ys - top) / max(bottom - top, 1e-3), 0, 1)
            u = np.clip((xs - left) / max(right - left, 1e-3), 0, 1)
            light = (1.12 - 0.26 * v) * (1.03 - 0.06 * u) * shade
            fill = np.clip(np.array(color, np.float32)[None, None, :] * light[..., None], 0, 255)
            m = mask[..., None]
            rgb = rgb * (1 - m) + fill * m
            alpha = np.maximum(alpha, mask)
            weights = np.zeros(3, np.float32)
            if channel:
                weights["RGB".index(channel)] = 1.0
            kit = kit * (1 - m) + weights[None, None, :] * m
        kit *= union[..., None] if not self.details else np.maximum(union, self._details_union())[..., None]
        return self._downsample(rgb, alpha, kit)

    def _details_union(self):
        union = np.zeros((self.size[1], self.size[0]), np.float32)
        for mask, *_ in self.details:
            union = np.maximum(union, mask)
        return union

    def _downsample(self, rgb, alpha, kit):
        premultiplied = np.dstack([rgb * alpha[..., None], alpha * 255.0])
        image = Image.fromarray(np.clip(premultiplied, 0, 255).astype(np.uint8), "RGBA")
        small = np.asarray(image.resize(self.out_size, Image.Resampling.BOX), np.float32)
        a = small[..., 3:4] / 255.0
        color = np.where(a > 0, small[..., :3] / np.maximum(a, 1e-4), 0)
        out = np.dstack([np.clip(color, 0, 255), small[..., 3:4]]).astype(np.uint8)
        kit_small = Image.fromarray((kit * 255).astype(np.uint8), "RGB").resize(self.out_size, Image.Resampling.BOX)
        return Image.fromarray(out, "RGBA"), kit_small


def eyes(p, x, y, spacing):
    for cx in (x - spacing, x + spacing):
        p.detail("ellipse", (cx, y, 15, 21), EYE)
        p.detail("ellipse", (cx - 5, y - 8, 6, 6), WHITE)
        p.detail("ellipse", (cx + 4, y + 7, 3, 3), (120, 150, 210))


CHEEK = (246, 150, 128)
MOUTH = (150, 70, 60)
MOUTH_OPEN = (128, 44, 48)
TONGUE = (236, 122, 122)
SWEAT = (150, 205, 245)
# PB-CHAR-002 temporary expression heads (head_<name>.png). The back view has no face, so only front and side.
EXPRESSIONS = ("focus", "joy", "upset")


def lower_half(cx, cy, rx, ry):
    return [(cx + rx * np.cos(a), cy + ry * np.sin(a)) for a in np.linspace(0.0, np.pi, 25)]


def face_front(p, expression):
    if expression == "joy":
        for cx in (100, 180):
            p.detail("line", ((cx - 17, 182), (cx, 164), (cx + 17, 182)), EYE, width=7)
        p.detail("line", ((84, 134), (112, 129)), INK, width=5)
        p.detail("line", ((168, 129), (196, 134)), INK, width=5)
        for x in (84, 196):
            p.detail("ellipse", (x, 202, 16, 8), CHEEK)
        p.detail("ellipse", (140, 192, 3, 3), (205, 140, 105))
        p.detail("poly", lower_half(140, 206, 22, 20), MOUTH_OPEN)
        p.detail("ellipse", (140, 219, 10, 5), TONGUE)
    elif expression == "focus":
        eyes(p, 140, 172, 40)
        p.detail("poly", ((80, 146), (120, 146), (120, 166), (80, 156)), SKIN)
        p.detail("poly", ((160, 146), (200, 146), (200, 156), (160, 166)), SKIN)
        p.detail("line", ((82, 140), (116, 154)), INK, width=7)
        p.detail("line", ((164, 154), (198, 140)), INK, width=7)
        p.detail("ellipse", (140, 196, 3, 3), (205, 140, 105))
        p.detail("line", ((128, 218), (152, 218)), MOUTH, width=5)
    elif expression == "upset":
        eyes(p, 140, 174, 40)
        p.detail("line", ((84, 146), (114, 132)), INK, width=5)
        p.detail("line", ((166, 132), (196, 146)), INK, width=5)
        for x in (84, 196):
            p.detail("ellipse", (x, 204, 12, 5), CHEEK)
        p.detail("ellipse", (140, 196, 3, 3), (205, 140, 105))
        p.detail("line", ((126, 224), (140, 214), (154, 224)), MOUTH, width=5)
        p.detail("ellipse", (228, 136, 9, 12), SWEAT)
        p.detail("poly", ((220, 132), (228, 112), (236, 132)), SWEAT)
    else:
        raise ValueError(expression)


def face_side(p, expression):
    if expression == "joy":
        p.detail("line", ((198, 178), (210, 162), (222, 178)), EYE, width=6)
        p.detail("line", ((196, 130), (222, 127)), INK, width=5)
        p.detail("ellipse", (196, 202, 14, 7), CHEEK)
        p.detail("poly", lower_half(226, 210, 12, 12), MOUTH_OPEN)
    elif expression == "focus":
        p.detail("ellipse", (210, 172, 10, 16), EYE)
        p.detail("poly", ((194, 148), (228, 148), (228, 164), (194, 158)), SKIN)
        p.detail("line", ((194, 140), (224, 152)), INK, width=7)
        p.detail("line", ((222, 218), (238, 218)), MOUTH, width=5)
    elif expression == "upset":
        p.detail("ellipse", (210, 172, 11, 19), EYE)
        p.detail("ellipse", (206, 164, 4, 5), WHITE)
        p.detail("line", ((196, 146), (222, 134)), INK, width=5)
        p.detail("ellipse", (196, 204, 10, 4), CHEEK)
        p.detail("line", ((220, 222), (228, 215), (238, 222)), MOUTH, width=4)
        p.detail("ellipse", (164, 128, 8, 11), SWEAT)
        p.detail("poly", ((157, 124), (164, 106), (171, 124)), SWEAT)
    else:
        raise ValueError(expression)


def head(view, p, expression=""):
    if view == "front":
        p.shape("rrect", (122, 205, 158, 266, 10), SKIN, shade=0.9)
        for x in (38, 242):
            p.shape("ellipse", (x, 162, 18, 24), SKIN)
        p.shape("ellipse", (140, 132, 106, 94), HAIR)
        p.shape("ellipse", (140, 160, 100, 92), SKIN)
        for x0 in (70, 104, 140, 176):
            p.detail("poly", ((x0, 92), (x0 + 40, 92), (x0 + 12, 128)), HAIR)
        if expression:
            face_front(p, expression)
        else:
            eyes(p, 140, 172, 40)
            p.detail("line", ((84, 140), (112, 135)), INK, width=5)
            p.detail("line", ((168, 135), (196, 140)), INK, width=5)
            for x in (84, 196):
                p.detail("ellipse", (x, 202, 13, 6), (246, 150, 128))
            p.detail("ellipse", (140, 196, 3, 3), (205, 140, 105))
            p.detail("line", ((128, 216), (140, 220), (152, 216)), (150, 70, 60), width=4)
    elif view == "back":
        p.shape("rrect", (122, 205, 158, 266, 10), SKIN, shade=0.85)
        for x in (38, 242):
            p.shape("ellipse", (x, 162, 18, 24), SKIN, shade=0.9)
        p.shape("ellipse", (140, 154, 104, 100), SKIN, shade=0.9)
        p.shape("ellipse", (140, 142, 104, 96), HAIR)
        for x in (100, 140, 180):
            p.detail("line", ((x, 90), (x - 8, 210)), (78, 56, 44), width=4)
    else:
        p.shape("rrect", (116, 205, 154, 266, 10), SKIN, shade=0.88)
        p.shape("ellipse", (140, 156, 104, 100), SKIN)
        p.shape("ellipse", (112, 138, 92, 92), HAIR)
        p.shape("ellipse", (176, 166, 70, 76), SKIN)
        p.shape("ellipse", (246, 186, 10, 9), SKIN)
        p.shape("ellipse", (128, 170, 16, 20), SKIN, shade=0.92)
        p.detail("line", ((124, 162), (130, 178)), (196, 130, 96), width=3)
        if expression:
            face_side(p, expression)
        else:
            p.detail("ellipse", (210, 170, 11, 19), EYE)
            p.detail("ellipse", (206, 162, 4, 5), WHITE)
            p.detail("line", ((196, 140), (222, 138)), INK, width=5)
            p.detail("ellipse", (196, 202, 11, 5), (246, 150, 128))
            p.detail("line", ((222, 218), (236, 216)), (150, 70, 60), width=4)


def cap(view, p, helmet=False, catcher=False):
    if catcher:
        p.shape("half", (140, 132, 118, 102), UNI, MAIN, shade=0.72)
        p.shape("rrect", (22, 118, 52, 236, 12), GUARD)
        p.shape("rrect", (228, 118, 258, 236, 12), GUARD)
        if view == "front":
            p.shape("rrect", (60, 108, 220, 254, 26), GUARD)
            for y in (138, 172, 206, 236):
                p.detail("line", ((70, y), (210, y)), (120, 126, 140), width=6)
            for x in (112, 168):
                p.detail("line", ((x, 112), (x, 250)), (120, 126, 140), width=6)
            p.detail("ellipse", (140, 74, 20, 14), UNI, ACCENT)
        elif view == "back":
            p.detail("line", ((30, 150), (250, 150)), BELT, width=12)
            p.detail("line", ((140, 40), (140, 150)), BELT, width=10)
            p.detail("rrect", (128, 142, 152, 160, 4), BUCKLE)
        else:
            p.shape("poly", ((196, 112), (262, 120), (258, 246), (204, 254), (186, 200)), GUARD)
            for y in (150, 190, 228):
                p.detail("line", ((200, y), (256, y)), (120, 126, 140), width=6)
        return
    if view == "side":
        p.shape("half", (130, 124, 106 if not helmet else 114, 96 if not helmet else 104), UNI, MAIN)
        if helmet:
            p.shape("ellipse", (126, 170, 32, 40), UNI, MAIN)
            p.detail("ellipse", (126, 170, 12, 14), INK)
        p.shape("poly", ((196, 118), (276, 130), (270, 146), (192, 140)), UNI, MAIN, shade=0.78)
        p.detail("ellipse", (190, 86, 18, 18), UNI, ACCENT)
        if helmet:
            p.detail("ellipse", (96, 64, 24, 9), (236, 236, 236))
        return
    p.shape("half", (140, 130 if helmet else 122, 122 if helmet else 112, 104 if helmet else 94), UNI, MAIN)
    if helmet:
        # A right-handed batter's single ear flap faces the pitcher: the left ear.
        flaps = (30,) if view == "back" else (250,)
        for x in flaps:
            p.shape("ellipse", (x, 166, 26, 36), UNI, MAIN)
            p.detail("ellipse", (x, 166, 9, 11), INK)
    if view == "front":
        p.shape("ellipse", (140, 140 if helmet else 130, 118 if helmet else 112, 22), UNI, MAIN, shade=0.78)
        p.detail("ellipse", (140, 84 if helmet else 80, 24, 22), UNI, ACCENT)
    else:
        p.detail("line", ((140, 30), (140, 122)), INK, width=3)
        if not helmet:
            p.detail("half", (140, 126, 22, 16), HAIR)
            p.detail("line", ((118, 126), (162, 126)), UNI, ACCENT, width=5)
    if helmet:
        p.detail("ellipse", (100, 62, 30, 12), (236, 236, 236))


def torso(view, p, catcher=False):
    if view == "side":
        p.shape("poly", ((30, 24), (80, 14), (106, 30), (116, 70), (112, 126), (26, 126), (16, 64)), UNI, MAIN)
        p.detail("line", ((100, 40), (104, 126)), UNI, ACCENT, width=6)
        p.detail("poly", ((76, 14), (96, 18), (90, 36)), UNI, MAIN, shade=0.6)
        if catcher:
            p.shape("poly", ((86, 22), (118, 40), (124, 120), (94, 126)), GUARD)
        return
    p.shape("poly", ((14, 36), (38, 16), (122, 16), (146, 36), (136, 126), (24, 126)), UNI, MAIN)
    if view == "front":
        p.detail("poly", ((62, 16), (98, 16), (80, 46)), UNI, MAIN, shade=0.55)
        p.detail("line", ((62, 16), (80, 46), (98, 16)), UNI, ACCENT, width=5)
        p.detail("line", ((80, 46), (80, 126)), UNI, ACCENT, width=6)
        p.detail("rrect", (40, 56, 120, 74, 8), UNI, ACCENT)
        if catcher:
            p.shape("rrect", (34, 22, 126, 124, 22), GUARD)
            for y in (52, 80, 106):
                p.detail("line", ((40, y), (120, y)), (78, 84, 100), width=4)
    else:
        p.detail("half", (80, 20, 20, 10), UNI, MAIN, shade=0.55)
        p.detail("rrect", (50, 26, 110, 36, 4), UNI, ACCENT)
        p.detail("rrect", (54, 44, 106, 104, 12), UNI, ACCENT)
        p.detail("rrect", (66, 56, 94, 92, 6), UNI, MAIN, shade=0.9)
        if catcher:
            p.detail("line", ((28, 30), (132, 114)), BELT, width=10)
            p.detail("line", ((132, 30), (28, 114)), BELT, width=10)
            p.detail("rrect", (70, 62, 90, 82, 4), BUCKLE)


def pelvis(view, p):
    if view == "side":
        p.shape("poly", ((14, 14), (96, 14), (100, 76), (10, 76)), UNI, PANTS)
        p.shape("rrect", (10, 8, 100, 24, 4), BELT)
        p.detail("rrect", (28, 9, 38, 23, 2), (60, 66, 80))
        return
    p.shape("poly", ((10, 14), (110, 14), (114, 76), (6, 76)), UNI, PANTS)
    p.shape("rrect", (8, 8, 112, 24, 4), BELT)
    if view == "front":
        p.detail("rrect", (52, 9, 68, 23, 3), BUCKLE)
        p.detail("line", ((60, 30), (60, 76)), INK, width=3)
    else:
        for x in (30, 90):
            p.detail("line", ((x - 14, 40), (x + 14, 40)), INK, width=3)
        p.detail("line", ((60, 30), (60, 76)), INK, width=3)


def arm_upper(view, p):
    p.shape("capsule", ((24, 50), (24, 76), 15), SKIN)
    p.shape("capsule", ((24, 16), (24, 44), 21), UNI, MAIN)
    p.detail("rrect", (5, 44, 43, 53, 4), UNI, ACCENT)


def arm_lower(view, p):
    p.shape("capsule", ((22, 14), (22, 60), 14), SKIN)
    p.shape("ellipse", (22, 70, 17, 15), SKIN)
    p.detail("rrect", (7, 50, 37, 61, 4), UNI, ACCENT)
    p.detail("line", ((14, 76), (30, 76)), (205, 140, 105), width=3)


def leg_upper(view, p, outer_left):
    p.shape("capsule", ((29, 16), (29, 84), 24), UNI, PANTS)
    x = 9 if outer_left else 49
    if view == "side":
        x = 29
    p.detail("line", ((x, 22), (x, 86)), UNI, ACCENT, width=5)


def leg_lower(view, p, catcher=False):
    if catcher:
        p.shape("rrect", (6, 6, 46, 88, 14), UNI, MAIN, shade=0.82)
        p.shape("ellipse", (26, 18, 21, 17), UNI, MAIN, shade=1.05)
        for y in (44, 70):
            p.detail("line", ((6, y), (46, y)), BELT, width=6)
        return
    p.shape("capsule", ((26, 46), (26, 82), 17), UNI, MAIN)
    p.shape("capsule", ((26, 14), (26, 46), 21), UNI, PANTS)
    p.detail("rrect", (8, 54, 44, 61, 3), UNI, ACCENT)


def foot(view, p):
    if view == "side":
        p.shape("ellipse", (48, 18, 40, 11), SHOE)
        p.shape("rrect", (8, 25, 90, 31, 3), SOLE)
        p.detail("line", ((54, 12), (66, 10)), WHITE, width=3)
        return
    p.shape("ellipse", (45, 18, 30, 12), SHOE)
    p.shape("rrect", (16, 24, 74, 31, 3), SOLE)
    if view == "front":
        for y in (12, 18):
            p.detail("line", ((36, y), (54, y)), WHITE, width=3)


def glove(view, p):
    p.shape("ellipse", (12, 50, 12, 19), LEATHER)
    p.shape("ellipse", (40, 34, 31, 33), LEATHER)
    p.detail("ellipse", (42, 42, 18, 20), LEATHER_DARK)
    for x in (26, 40, 54):
        p.detail("line", ((x, 6), (x, 22)), LACE, width=3)
    p.detail("line", ((14, 64), (62, 64)), LACE, width=4)


def bat(view, p):
    p.shape("poly", ((7, 24), (12, 10), (24, 10), (29, 24), (23, 204), (13, 204)), WOOD)
    p.shape("ellipse", (18, 222, 11, 8), WOOD, shade=0.85)
    p.detail("rrect", (13, 150, 23, 214, 3), GRIP)
    p.detail("line", ((12, 30), (14, 120)), (240, 206, 160), width=3)


def draw(view, name, size, scale):
    p = Part(size, scale)
    if name == "head":
        head(view, p)
    elif name.startswith("head_"):
        head(view, p, name[len("head_"):])
    elif name in ("cap", "helmet", "catcher_helmet"):
        cap(view, p, helmet=name == "helmet", catcher=name == "catcher_helmet")
    elif name in ("torso", "torso_catcher"):
        torso(view, p, catcher=name == "torso_catcher")
    elif name == "pelvis":
        pelvis(view, p)
    elif name == "arm_upper_r":
        arm_upper(view, p)
    elif name == "arm_lower_r":
        arm_lower(view, p)
    elif name == "leg_upper_r":
        # Front view: the right leg is on the screen's left, so its outer stripe is on the left.
        leg_upper(view, p, outer_left=view == "front")
    elif name in ("leg_lower_r", "leg_lower_r_catcher"):
        leg_lower(view, p, catcher=name.endswith("catcher"))
    elif name == "foot_r":
        foot(view, p)
    elif name == "glove":
        glove(view, p)
    elif name == "bat":
        bat(view, p)
    else:
        raise ValueError(name)
    return p.render()


FILES = {
    "head": "head", "cap": "headwear", "helmet": "headwear", "catcher_helmet": "headwear",
    "torso": "torso", "torso_catcher": "torso", "pelvis": "pelvis",
    "arm_upper_r": "arm_upper_r", "arm_lower_r": "arm_lower_r",
    "leg_upper_r": "leg_upper_r", "leg_lower_r": "leg_lower_r", "leg_lower_r_catcher": "leg_lower_r",
    "foot_r": "foot_r", "glove": "glove", "bat": "bat",
}


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--scale", type=float, default=0.5)
    parser.add_argument("--out", default="assets/characters/rig/temp_sd")
    args = parser.parse_args()
    spec = json.loads(SPEC.read_text(encoding="utf-8"))
    out = ROOT / args.out
    written = 0
    for view in spec["views"]:
        folder = out / view
        folder.mkdir(parents=True, exist_ok=True)
        for name, slot in FILES.items():
            template = dict(spec["parts"][slot])
            if view == "side":
                template.update(spec.get("side_parts", {}).get(slot, {}))
            color, mask = draw(view, name, template["canvas"], args.scale)
            color.save(folder / f"{name}.png", optimize=True)
            mask.save(folder / f"{name}_mask.png", optimize=True)
            written += 2
        if view == "back":
            continue
        template = dict(spec["parts"]["head"])
        if view == "side":
            template.update(spec.get("side_parts", {}).get("head", {}))
        for expression in EXPRESSIONS:
            color, mask = draw(view, "head_" + expression, template["canvas"], args.scale)
            color.save(folder / f"head_{expression}.png", optimize=True)
            mask.save(folder / f"head_{expression}_mask.png", optimize=True)
            written += 2
    print(f"Wrote {written} files to {out}")


if __name__ == "__main__":
    main()
