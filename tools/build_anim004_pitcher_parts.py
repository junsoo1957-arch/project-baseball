"""PB-ANIM-004 PoC: draw the temporary SD pitcher parts (flat shapes, no source art) for the front-view rig.

The final pitcher art comes later from the GPT part sheets (docs/PB-ANIM-004-POC_ART_SPEC.md); these parts only stand
in for it so the motion, the layering and the swap structure can be checked. They are drawn here, in rig units on the
bind pose of prototypes/anim_004/rig_pitcher_poc.json (the PoC skeleton; R1 renamed it), at the Encore scale
(2.256 px per unit), with an ink outline and one cel shade like the approved Encore art. The final art (R1) is built by
tools/build_anim004_final_parts.py.

Part sets (each a folder with skin.json and PNGs; a loadout's skin.json lists the sets it includes):
  body_a   torso (front / front34 / side drawings, wrapped on the torso cylinder), seat, legs, arms and their near
           (foreshortened) drawings, throwing hand, the nape hair on the spring
  face_a/b head (skin, ears, hair under the cap) and face (eyes, mouth) at three head angles; b is another face
  cap_a    the cap at three head angles
  glove_a/b the glove on the left hand
Team colour masks (part.mask, same size as the texture): R main (navy), G accent (gold), B white cloth; the shader
(prototypes/anim_003/team_mask.gdshader) recolours R and G keeping the drawn shade.
Loadouts: pitcher_a (body_a, face_a, cap_a, glove_a) and pitcher_b (body_a, face_b, cap_a, glove_b).
Also ball.png (the ball drawn by the stage). Usage: python3 tools/build_anim004_pitcher_parts.py [--out DIR]
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
RIG = ROOT / "prototypes/anim_004/rig_pitcher_poc.json"
OUT = ROOT / "prototypes/anim_004/skins"
PPU = 2.256
SS = 3  # supersampling of the drawing
INK = (34, 26, 38)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

# Main colours keep the value the team shader expects (navy 0.29, gold 0.98).
C = {"navy": (34, 46, 74), "navy_sh": (22, 30, 50), "gold": (250, 198, 66), "gold_sh": (210, 150, 40),
     "white": (244, 244, 248), "white_sh": (204, 208, 224), "pants": (234, 234, 240), "pants_sh": (196, 198, 214),
     "skin": (250, 216, 190), "skin_sh": (226, 178, 150), "blush": (246, 168, 160), "shoe": (38, 36, 44),
     "shoe_sh": (22, 20, 26), "sole": (232, 232, 236), "eye": (46, 34, 44), "iris": (78, 64, 120),
     "mouth": (150, 70, 70)}
ROLE = {"navy": 0, "gold": 1, "white": 2}
FACES = {"a": {"hair": (74, 48, 38), "hair_sh": (50, 32, 26), "skin": C["skin"], "skin_sh": C["skin_sh"],
               "iris": (78, 64, 120), "eyes": "round"},
         "b": {"hair": (32, 32, 40), "hair_sh": (18, 18, 24), "skin": (236, 194, 160), "skin_sh": (206, 156, 124),
               "iris": (60, 40, 30), "eyes": "sharp"}}
GLOVES = {"a": {"leather": (178, 106, 54), "leather_sh": (134, 76, 36), "lace": (96, 56, 30)},
          "b": {"leather": (50, 46, 52), "leather_sh": (30, 28, 34), "lace": (196, 150, 90)}}
HEAD_ANGLES = {"front": 0.0, "front34": -45.0, "side": -90.0}
TORSO_ANGLES = {"front": 0.0, "front34": -45.0, "side": -90.0}
HEAD_C = (0.0, -368.0)
HEAD_R = (72.0, 70.0)


class Canvas:
    """Draws in rig units (box x0, y0, x1, y1) at PPU x SS; keeps a colour layer and a team mask layer."""

    def __init__(self, box):
        self.box = box
        self.w = int(math.ceil((box[2] - box[0]) * PPU)) * SS
        self.h = int(math.ceil((box[3] - box[1]) * PPU)) * SS
        self.rgb = np.zeros((self.h, self.w, 3))
        self.alpha = np.zeros((self.h, self.w))
        self.mask = np.zeros((self.h, self.w, 3))

    def px(self, p):
        return ((p[0] - self.box[0]) * PPU * SS, (p[1] - self.box[1]) * PPU * SS)

    def _shape(self, draw_fn):
        image = Image.new("L", (self.w, self.h), 0)
        draw_fn(ImageDraw.Draw(image))
        return np.array(image) > 127

    def poly_region(self, points):
        return self._shape(lambda d: d.polygon([self.px(p) for p in points], fill=255))

    def ellipse_region(self, centre, rx, ry):
        x, y = self.px(centre)
        return self._shape(lambda d: d.ellipse((x - rx * PPU * SS, y - ry * PPU * SS, x + rx * PPU * SS,
                                                y + ry * PPU * SS), fill=255))

    def limb_region(self, a, b, wa, wb):
        a, b = np.array(a, float), np.array(b, float)
        d = (b - a) / max(1e-6, np.linalg.norm(b - a))
        n = np.array([-d[1], d[0]])
        region = self.poly_region([tuple(a + n * wa / 2), tuple(b + n * wb / 2), tuple(b - n * wb / 2),
                                   tuple(a - n * wa / 2)])
        return region | self.ellipse_region(a, wa / 2, wa / 2) | self.ellipse_region(b, wb / 2, wb / 2)

    def fill(self, region, colour, role=None, ink=0.0, shade=None, shade_w=7.0, clip=None):
        """Paints a region (optionally clipped), with a cel shade band on its lower right and an ink edge."""
        if clip is not None:
            region = region & clip
        self.rgb[region] = colour
        self.alpha[region] = 1.0
        self.mask[region] = 0.0
        if role is not None:
            self.mask[region, ROLE[role]] = 255.0
        if shade is not None:
            k = max(1, int(shade_w * PPU * SS))
            inside = np.zeros_like(region)
            ky = k // 2
            inside[:region.shape[0] - ky, :region.shape[1] - k] = region[ky:, k:]
            band = region & ~inside
            self.rgb[band] = shade
        if ink > 0:
            r = max(1, int(ink * SS))
            edge = region & ~ndimage.binary_erosion(region, iterations=r, border_value=0)
            self.rgb[edge] = INK
            self.mask[edge] = 0.0
        return region

    def line(self, points, width, colour=INK, role=None):
        image = Image.new("L", (self.w, self.h), 0)
        ImageDraw.Draw(image).line([self.px(p) for p in points], fill=255, width=max(1, int(width * SS)),
                                   joint="curve")
        region = np.array(image) > 127
        self.rgb[region] = colour
        self.alpha[region] = 1.0
        self.mask[region] = 0.0
        if role is not None:
            self.mask[region, ROLE[role]] = 255.0
        return region

    def text(self, centre, label, size, colour, role=None, squeeze=1.0):
        image = Image.new("L", (self.w, self.h), 0)
        font = ImageFont.truetype(FONT, int(size * PPU * SS))
        ImageDraw.Draw(image).text(self.px(centre), label, font=font, fill=255, anchor="mm")
        region = np.array(image) > 127
        if squeeze < 0.999:
            x, _ = self.px(centre)
            cols = np.arange(self.w)
            src = np.clip(np.round(x + (cols - x) / max(squeeze, 0.05)).astype(int), 0, self.w - 1)
            region = region[:, src]
        self.rgb[region] = colour
        self.alpha[region] = 1.0
        self.mask[region] = 0.0
        if role is not None:
            self.mask[region, ROLE[role]] = 255.0

    def save(self, name, out_dir, bones, kind="mesh", cell=10.0, outline=3.0, near=None, extra=None):
        """Outline around the whole silhouette, downsample, crop; returns the skin.json entry."""
        solid = self.alpha > 0.5
        ring = (ndimage.binary_dilation(solid, iterations=int(outline * SS)) & ~solid) if outline > 0 else \
            np.zeros_like(solid)
        rgb, alpha, mask = self.rgb.copy(), self.alpha.copy(), self.mask.copy()
        rgb[ring] = INK
        alpha[ring] = 1.0
        h, w = self.h // SS, self.w // SS
        a = alpha.reshape(h, SS, w, SS).mean(axis=(1, 3))
        premul = (rgb * alpha[..., None]).reshape(h, SS, w, SS, 3).sum(axis=(1, 3))
        weight = alpha.reshape(h, SS, w, SS).sum(axis=(1, 3))[..., None]
        colour = np.where(weight > 0, premul / np.maximum(weight, 1e-6), 0.0)
        m = mask.reshape(h, SS, w, SS, 3).mean(axis=(1, 3))
        m = np.where(m >= 128.0, 255.0, 0.0)
        ys, xs = np.nonzero(a > 0.01)
        pad = 3
        x0, x1 = max(0, xs.min() - pad), min(w, xs.max() + pad + 1)
        y0, y1 = max(0, ys.min() - pad), min(h, ys.max() + pad + 1)
        colour = bleed(colour, a)
        tex = np.dstack([colour, a * 255.0])[y0:y1, x0:x1]
        Image.fromarray(tex.clip(0, 255).round().astype(np.uint8), "RGBA").save(out_dir / f"{name}.png", optimize=True)
        entry = {"texture": f"{name}.png", "size": [int(x1 - x0), int(y1 - y0)], "anchor_px": [0, 0],
                 "anchor_unit": [round(self.box[0] + x0 / PPU, 3), round(self.box[1] + y0 / PPU, 3)],
                 "px_per_unit": PPU, "bones": bones, "kind": kind, "cell": cell}
        if m[y0:y1, x0:x1].any():
            mrgba = np.dstack([m[y0:y1, x0:x1], (a[y0:y1, x0:x1] > 0.5) * 255.0]).astype(np.uint8)
            Image.fromarray(mrgba, "RGBA").save(out_dir / f"{name}_mask.png", optimize=True)
            entry["mask"] = f"{name}_mask.png"
        if near is not None:
            # Drawn shortened along y about `near["about"]` (rig units): stretched back to the bind length here, so
            # the bone's own length share brings it to the drawn length again.
            about, share = near["about"], near["share"]
            entry["anchor_px"] = [round((about[0] - self.box[0]) * PPU - x0, 2),
                                  round((about[1] - self.box[1]) * PPU - y0, 2)]
            entry["anchor_unit"] = [about[0], about[1]]
            entry["px_per_unit"] = [PPU, round(PPU * share, 4)]
            entry["near"] = share
        entry.update(extra or {})
        return entry


def bleed(rgb, alpha, steps=6):
    known = alpha >= 0.999
    rgb = rgb.copy()
    for _ in range(steps):
        if known.all():
            break
        grown = ndimage.binary_dilation(known) & ~known
        if not grown.any():
            break
        total = np.zeros_like(rgb)
        count = np.zeros(alpha.shape)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                shifted = np.roll(np.roll(known, dy, 0), dx, 1)
                total += np.roll(np.roll(rgb, dy, 0), dx, 1) * shifted[..., None]
                count += shifted
        fill = grown & (count > 0)
        rgb[fill] = total[fill] / count[fill][:, None]
        known = known | fill
    return rgb


def wrap(xr, angle, radius):
    """Screen x of a point xr across a cylinder turned by angle (degrees; + toward screen right), and its facing."""
    theta = math.asin(max(-1.0, min(1.0, xr / radius))) + math.radians(angle)
    return radius * math.sin(theta), math.cos(theta)


# ---------------------------------------------------------------------------------------------------- body set

def torso(angle):
    """Torso silhouette at a drawing angle (front 0, front34 -45, side -90): left and right edge per height."""
    rows = [(-280, 30, 30), (-274, 44, 44), (-262, 52, 52), (-244, 54, 54), (-215, 50, 50), (-190, 47, 47),
            (-172, 48, 48), (-150, 49, 49), (-142, 48, 48)]
    side = [(-280, 22, 18), (-274, 34, 28), (-262, 40, 34), (-244, 42, 36), (-215, 38, 32), (-190, 36, 30),
            (-172, 37, 34), (-150, 38, 38), (-142, 37, 37)]
    s = min(1.0, abs(angle) / 90.0)
    left = [(-(l * (1 - s) + sl * s), y) for (y, l, _), (_, sl, _) in zip(rows, side)]
    right = [((r * (1 - s) + sr * s), y) for (y, _, r), (_, _, sr) in zip(rows, side)]
    return left + right[::-1]


def build_body(out, rig):
    b = {bone[0]: bone for bone in rig["bones"]}
    parts = {}
    for slot, angle in TORSO_ANGLES.items():
        c = Canvas((-80, -300, 80, -130))
        shape = c.poly_region(torso(angle))
        c.fill(shape, C["white"], "white", shade=C["white_sh"], shade_w=9)
        r = rig["torso_radius"]

        def at(xr, y):
            return (wrap(xr, angle, r)[0], y)

        # Pants top below the belt, the belt and buckle.
        c.fill(c.poly_region([(-60, -160), (60, -160), (60, -130), (-60, -130)]), C["pants"], "white",
               shade=C["pants_sh"], clip=shape)
        c.fill(c.poly_region([(-60, -174), (60, -174), (60, -160), (-60, -160)]), C["navy"], "navy", ink=1.0,
               clip=shape)
        bx, facing = wrap(0, angle, r)
        if facing > 0.2:
            c.fill(c.poly_region([(bx - 7 * facing, -176), (bx + 7 * facing, -176), (bx + 7 * facing, -158),
                                  (bx - 7 * facing, -158)]), C["gold"], "gold", ink=1.0)
        # V collar with accent piping, placket and buttons along the front centre.
        collar = [at(-20, -282), at(20, -282), at(0, -252)]
        if wrap(0, angle, r)[1] > 0.1:
            c.fill(c.poly_region([at(-24, -284), at(24, -284), at(0, -246)]), C["gold"], "gold", clip=shape)
            c.fill(c.poly_region(collar), C["navy"], "navy", clip=shape)
            c.fill(c.poly_region([at(-12, -284), at(12, -284), at(0, -262)]), C["skin"], clip=shape)
            c.line([at(0, -250), at(0, -176)], 1.6)
            for y in (-236, -212, -188):
                c.fill(c.ellipse_region(at(-4, y), 2.2, 2.2), C["white_sh"], ink=0.6)
        # Chest emblem on the wearer's left (screen right) and a gold side seam stripe.
        ex, ef = wrap(26, angle, r)
        if ef > 0.15:
            c.fill(c.ellipse_region((ex, -232), 14 * ef, 14), C["gold"], "gold", ink=1.0)
            c.text((ex, -232), "P", 17, C["navy"], "navy", squeeze=ef)
        for xr in (-52, 52):
            sx, sf = wrap(xr * 0.999, angle, r)
            if sf > 0.05:
                c.line([(sx, -268), (sx * 0.96, -176)], 2.4, C["navy"], "navy")
        parts[f"torso_{slot}"] = c.save(f"torso_{slot}", out, ["pelvis", "chest"], kind="twist", cell=12.0,
                                        extra={"layer": 0, "slot_set": "torso", "slots": [slot],
                                               "fill": True})

    c = Canvas((-70, -175, 70, -100))  # seat: pants between the legs
    c.fill(c.poly_region([(-50, -164), (50, -164), (46, -130), (20, -112), (0, -116), (-20, -112), (-46, -130)]),
           C["pants"], "white", shade=C["pants_sh"])
    parts["seat"] = c.save("seat", out, ["pelvis", "leg_upper_r", "leg_upper_l"], cell=10.0, extra={"layer": -3})

    for side in ("r", "l"):
        s = -1.0 if side == "r" else 1.0
        hip, knee, ankle, toe = (b[f"leg_upper_{side}"][2], b[f"leg_lower_{side}"][2], b[f"foot_{side}"][2],
                                 b[f"foot_{side}"][3])
        c = Canvas((-90, -170, 90, 8))
        k = np.array(knee, float)
        a = np.array(ankle, float)
        calf_end = tuple(k + (a - k) * 0.52)
        c.fill(c.limb_region(calf_end, ankle, 27, 23), C["navy"], "navy", ink=1.0, shade=C["navy_sh"])
        c.fill(c.poly_region([(ankle[0] - 13, ankle[1] - 18), (ankle[0] + 13, ankle[1] - 18),
                              (ankle[0] + 13, ankle[1] - 12), (ankle[0] - 13, ankle[1] - 12)]), C["gold"], "gold")
        c.fill(c.limb_region(hip, knee, 46, 38) | c.limb_region(knee, calf_end, 38, 33), C["pants"], "white",
               shade=C["pants_sh"], shade_w=8)
        c.line([(hip[0] + s * 20, hip[1] + 6), (knee[0] + s * 18, knee[1]), (calf_end[0] + s * 15, calf_end[1] - 4)],
               2.6, C["navy"], "navy")
        c.line([(calf_end[0] - 15, calf_end[1] - 2), (calf_end[0] + 15, calf_end[1] - 2)], 1.4)
        shoe = c.ellipse_region((toe[0] + s * 3, -11), 19, 12) | c.poly_region(
            [(ankle[0] - 13, ankle[1] - 6), (ankle[0] + 13, ankle[1] - 6), (toe[0] + s * 3 + 17, -10),
             (toe[0] + s * 3 - 17, -10)])
        c.fill(shoe, C["shoe"], ink=1.0, shade=C["shoe_sh"])
        c.fill(c.poly_region([(toe[0] - 19, -5), (toe[0] + 19, -5), (toe[0] + 17, 1), (toe[0] - 17, 1)]), C["sole"],
               ink=0.8, clip=shoe)
        parts[f"leg_{side}"] = c.save(f"leg_{side}", out, [f"leg_upper_{side}", f"leg_lower_{side}", f"foot_{side}"],
                                      extra={"layer": -2})

        sh, el, wr = b[f"arm_upper_{side}"][2], b[f"arm_lower_{side}"][2], b[f"arm_lower_{side}"][3]
        for near in (False, True):
            share = rig["arm_near_share"] if near else 1.0

            def squash(p):
                return (p[0], sh[1] + (p[1] - sh[1]) * share)

            c = Canvas((-110, -300, 110, -110))
            sleeve_end = squash(tuple(np.array(sh) + (np.array(el) - np.array(sh)) * 0.55))
            # Navy undershirt sleeve to the wrist; nearer end wider when the arm points at the camera.
            c.fill(c.limb_region(squash(sh), squash(el), 27, 25 + (5 if near else 0)) |
                   c.limb_region(squash(el), squash(wr), 25 + (5 if near else 0), 21 + (10 if near else 0)),
                   C["navy"], "navy", ink=1.0, shade=C["navy_sh"], shade_w=6)
            if near:
                c.fill(c.ellipse_region(squash(wr), 15, 8), C["navy_sh"], ink=1.0)
            sleeve = c.limb_region(squash(sh), sleeve_end, 42, 38 + (6 if near else 0))
            c.fill(sleeve, C["white"], "white", shade=C["white_sh"], shade_w=8)
            inner_end = (sleeve_end[0], sleeve_end[1] - 5 * share)
            c.fill(sleeve & ~c.limb_region(squash(sh), inner_end, 42, 38 + (6 if near else 0)), C["gold"], "gold")
            name = f"arm_{side}_near" if near else f"arm_{side}"
            parts[name] = c.save(name, out, [f"arm_upper_{side}", f"arm_lower_{side}"], cell=9.0,
                                 near={"about": [sh[0], sh[1]], "share": share} if near else None,
                                 extra={"layer": 2})

    # Throwing hand (bare): palm below the wrist, thumb on the inner side, finger lines.
    wr = b["arm_lower_r"][3]
    c = Canvas((-90, -160, -10, -90))
    hand = c.ellipse_region((wr[0], wr[1] + 13), 13, 15) | c.limb_region((wr[0], wr[1] - 2), (wr[0], wr[1] + 6), 18, 20)
    c.fill(hand, C["skin"], shade=C["skin_sh"], shade_w=4)
    c.fill(c.ellipse_region((wr[0] + 11, wr[1] + 9), 6, 8), C["skin"], ink=1.0, shade=C["skin_sh"], shade_w=3)
    for dx in (-5, 0, 5):
        c.line([(wr[0] + dx, wr[1] + 18), (wr[0] + dx * 1.1, wr[1] + 26)], 1.3)
    parts["hand_r"] = c.save("hand_r", out, ["arm_lower_r"], kind="hand", extra={"layer": 7})

    # Nape hair on the spring chain (behind the head and the body, shows when it swings out).
    c = Canvas((-50, -340, 50, -250))
    tuft = c.poly_region([(-34, -332), (34, -332), (30, -300), (16, -266), (4, -258), (-8, -268), (-26, -298)])
    c.fill(tuft, FACES["a"]["hair"], ink=1.0, shade=FACES["a"]["hair_sh"], shade_w=6)
    for x0, x1 in ((-14, -6), (0, 4), (14, 10)):
        c.line([(x0, -326), (x1, -276)], 1.2, FACES["a"]["hair_sh"])
    parts["hair_back"] = c.save("hair_back", out, ["head", "hair_1", "hair_2"], extra={"layer": -7, "z": -7})
    return {"id": "body_a", "name": "임시 투수 몸통 세트", "parts": parts}


# ------------------------------------------------------------------------------------------- face, cap, glove

def head_rows(angle):
    """Head silhouette: an SD round head, with a small chin and nose on the facing side."""
    cx, cy = HEAD_C
    rx, ry = HEAD_R
    pts = [(cx + rx * math.cos(t), cy + ry * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 72, endpoint=False)]
    return pts


def build_face(out, key):
    f = FACES[key]
    parts = {}
    rx = HEAD_R[0]
    for slot, angle in HEAD_ANGLES.items():
        c = Canvas((-110, -460, 110, -270))
        c.fill(c.limb_region((0, -276), (0, -312), 30, 30), f["skin"], ink=1.0, shade=f["skin_sh"], shade_w=6)
        ears = []
        for xr in (-rx, rx):
            x, facing = wrap(xr * 0.999, angle, rx)
            ears.append((x, facing))
        for x, facing in ears:  # ears at the silhouette edge stick out behind the head
            if abs(facing) < 0.35:
                c.fill(c.ellipse_region((x + math.copysign(4, x), -342), 11, 15), f["skin"], ink=1.0,
                       shade=f["skin_sh"], shade_w=4)
        head = c.poly_region(head_rows(angle))
        if angle <= -60:  # profile: nose and chin on the facing (left) side
            head |= c.poly_region([(-66, -344), (-77, -333), (-68, -327)])
        c.fill(head, f["skin"], ink=0, shade=f["skin_sh"], shade_w=9)
        # Hair under the cap: the back of the head, bounded by the meridians 68 degrees either side of the face.
        cols = (np.arange(c.w) / (PPU * SS)) + c.box[0]
        rows = (np.arange(c.h) / (PPU * SS)) + c.box[1]
        hw = rx * np.sqrt(np.clip(1.0 - ((rows - HEAD_C[1]) / HEAD_R[1]) ** 2, 0.0, 1.0))[:, None]
        sector = np.zeros_like(head)
        if 68 + angle < 90:
            sector |= cols[None, :] > hw * math.sin(math.radians(68 + angle))
        if -68 + angle > -90:
            sector |= cols[None, :] < hw * math.sin(math.radians(-68 + angle))
        sector &= rows[:, None] < (-318 if angle <= -60 else -334)
        # Fringe under the brim across the face, with locks pointing down.
        fringe = (rows[:, None] < -374) & (rows[:, None] > -400) & ~sector
        for xr in (-34, -14, 6, 26):
            x, facing = wrap(xr, angle, 84)
            if facing > 0.25:
                fringe |= c.poly_region([(x - 11 * facing, -376), (x + 11 * facing, -376), (x + 3 * facing, -362)])
        c.fill(head & (sector | fringe), f["hair"], ink=0, shade=f["hair_sh"], shade_w=5)
        for x, facing in ears:  # an ear facing the camera sits on the head (over the hair at the side)
            if facing >= 0.35 and abs(x) < rx * 0.9:
                c.fill(c.ellipse_region((x, -342), 9 * max(0.5, facing), 14), f["skin"], ink=1.0, shade=f["skin_sh"],
                       shade_w=3)
        solid = c.alpha > 0.5
        edge = solid & ~ndimage.binary_erosion(solid, iterations=int(1.0 * SS))
        c.rgb[edge] = INK
        parts[f"head_{slot}"] = c.save(f"head_{key}_{slot}", out, ["head", "hair_1", "hair_2"], cell=12.0,
                                       extra={"layer": 4, "z": 7, "slot_set": "head", "slots": [slot],
                                              "weights_lock": ["head", -330.0, -300.0], "fill": True})
        # Face: eyes, brows under the fringe, blush, mouth (a separate part so a face can be swapped alone).
        c = Canvas((-110, -460, 110, -270))
        for xr in (-25, 25):
            x, facing = wrap(xr, angle * 0.85, 66)
            if facing < 0.2:
                continue
            w = 10 * facing
            if f["eyes"] == "round":
                c.fill(c.ellipse_region((x, -346), w, 14), C["eye"])
                c.fill(c.ellipse_region((x, -343), w * 0.75, 10), f["iris"])
                c.fill(c.ellipse_region((x - 3 * facing, -351), 3.5 * facing, 4), (255, 255, 255))
            else:
                c.fill(c.poly_region([(x - w * 1.1, -348), (x + w * 1.1, -352), (x + w, -340), (x - w, -338)]),
                       C["eye"])
                c.fill(c.ellipse_region((x, -345), w * 0.55, 5), f["iris"])
                c.fill(c.ellipse_region((x - 2 * facing, -347), 2.2 * facing, 2.2), (255, 255, 255))
            c.line([(x - w, -364 - (2 if xr < 0 else 0)), (x + w, -364 - (0 if xr < 0 else 2))], 2.0, f["hair_sh"])
            c.fill(c.ellipse_region((x + (-6 if xr < 0 else 6) * facing, -324), 8 * facing, 4), C["blush"])
        mx, mf = wrap(0, angle * 0.85, 66)
        if mf > 0.2:
            c.line([(mx - 7 * mf, -316), (mx, -312), (mx + 7 * mf, -316)], 1.8, C["mouth"])
        if c.alpha.any():
            parts[f"face_{slot}"] = c.save(f"face_{key}_{slot}", out, ["head"], cell=14.0, outline=0.0,
                                           extra={"layer": 5, "z": 9, "slot_set": "head", "slots": [slot]})
    return {"id": f"face_{key}", "name": f"임시 얼굴 {key.upper()}", "parts": parts}


def build_cap(out):
    parts = {}
    for slot, angle in HEAD_ANGLES.items():
        c = Canvas((-150, -470, 110, -330))
        a = math.radians(angle)
        crown = c.ellipse_region((0, -376), 76, 74) & c.poly_region([(-200, -600), (200, -600), (200, -384),
                                                                    (-200, -384)])
        c.fill(crown, C["navy"], "navy", ink=0, shade=C["navy_sh"], shade_w=10)
        # Panel seams and the top button.
        for xr in (-38, 38):
            x, facing = wrap(xr, angle, 76)
            if facing > 0.0:
                c.line([(x, -386), (x * 0.4, -446)], 1.3, C["navy_sh"])
        c.fill(c.ellipse_region((wrap(0, angle, 76)[0] * 0.1, -450), 6, 3), C["navy"], "navy", ink=1.0)
        lx, lf = wrap(0, angle, 76)
        if lf > 0.15:
            c.fill(c.ellipse_region((lx, -414), 15 * lf, 15), C["gold"], "gold", ink=1.0)
            c.text((lx, -414), "P", 19, C["navy"], "navy", squeeze=lf)
        # Brim in head space (x across, z toward the face), projected with the head angle; nearer is lower.
        pts = []
        for phi in np.linspace(0, math.pi, 25):
            pts.append((78 * math.cos(phi), 122 * math.sin(phi), 1))
        for phi in np.linspace(math.pi, 0, 25):
            pts.append((74 * math.cos(phi), 70 * math.sin(phi), 0))
        screen = []
        for x, z, outer in pts:
            sx = x * math.cos(a) + z * math.sin(a)
            depth = z * math.cos(a) - x * math.sin(a)
            screen.append((sx, -384 + 0.16 * depth + 8 * outer * (z / 122)))
        brim = c.poly_region(screen)
        c.fill(brim, C["navy"], "navy", ink=1.2, shade=C["navy_sh"], shade_w=5)
        c.line(screen[25:], 1.6, C["navy_sh"])
        parts[f"cap_{slot}"] = c.save(f"cap_{slot}", out, ["head", "hair_1", "hair_2"], cell=12.0,
                                      extra={"layer": 6, "z": 11, "slot_set": "head", "slots": [slot],
                                             "weights_lock": ["head", -330.0, -300.0]})
    return {"id": "cap_a", "name": "임시 모자 A (팀 색상)", "parts": parts}


def build_glove(out, rig, key):
    g = GLOVES[key]
    wr = {bone[0]: bone for bone in rig["bones"]}["arm_lower_l"][3]
    c = Canvas((0, -170, 110, -70))
    cx, cy = wr[0], wr[1] + 22
    body = c.ellipse_region((cx, cy), 25, 29) | c.ellipse_region((cx + 4, cy + 18), 20, 18)
    c.fill(body, g["leather"], ink=0, shade=g["leather_sh"], shade_w=7)
    c.fill(c.ellipse_region((cx - 20, cy - 4), 9, 13), g["leather"], ink=1.0, shade=g["leather_sh"], shade_w=3)
    for dx in (-8, 4, 15):
        c.line([(cx + dx, cy - 22), (cx + dx * 0.8, cy + 18)], 1.3, g["leather_sh"])
    c.fill(c.ellipse_region((cx, cy - 2), 9, 7), g["leather_sh"])
    for i in range(4):
        c.fill(c.ellipse_region((cx - 18 + i * 3, cy - 24 + i * 9), 2.4, 2.4), g["lace"])
    c.fill(c.limb_region((wr[0], wr[1] - 2), (wr[0], wr[1] + 6), 22, 24), g["leather_sh"], ink=1.0)
    entry = c.save(f"glove_{key}", out, ["arm_lower_l"], kind="hand", extra={"layer": 7})
    return {"id": f"glove_{key}", "name": f"임시 글러브 {key.upper()}", "parts": {"hand_l": entry}}


def build_ball(out):
    size = 64
    s = size * SS
    image = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    d.ellipse((4 * SS, 4 * SS, s - 4 * SS, s - 4 * SS), fill=(248, 248, 244, 255), outline=INK + (255,), width=3 * SS)
    d.ellipse((s * 0.55, s * 0.55, s - 9 * SS, s - 9 * SS), fill=(214, 214, 214, 255))
    for flip in (1, -1):
        cx = s / 2 + flip * s * 0.62
        d.arc((cx - s * 0.5, s * 0.1, cx + s * 0.5, s * 0.9), 90 + (90 * (flip > 0)) - 36, 90 + (90 * (flip > 0)) + 36,
              fill=(206, 40, 48, 255), width=2 * SS)
    d.ellipse((s * 0.28, s * 0.22, s * 0.42, s * 0.34), fill=(255, 255, 255, 255))
    image.resize((size, size), Image.LANCZOS).save(out / "ball.png", optimize=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(OUT))
    args = parser.parse_args()
    rig = json.loads(RIG.read_text())
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / ".gdignore").write_text("")
    about = ("Built by tools/build_anim004_pitcher_parts.py (temporary pitcher art, flat shapes). anchor_px (texture "
             "pixels) sits at anchor_unit (rig units, bind pose of rig_pitcher_poc.json). mask: R main colour, G accent, B "
             "white cloth.")
    for name in ("body_a", "face_a", "face_b", "cap_a", "glove_a", "glove_b"):
        (out / name).mkdir(exist_ok=True)
    sets = [build_body(out / "body_a", rig), build_face(out / "face_a", "a"), build_face(out / "face_b", "b"),
            build_cap(out / "cap_a"), build_glove(out / "glove_a", rig, "a"), build_glove(out / "glove_b", rig, "b")]
    for part_set in sets:
        part_set["_about"] = about
        (out / part_set["id"] / "skin.json").write_text(json.dumps(part_set, ensure_ascii=False, indent=1) + "\n")
        print(part_set["id"], {k: v["size"] for k, v in part_set["parts"].items()})
    head_set = {"source": "head_turn", "slots": {"side": [-180.0, -67.5], "front34": [-67.5, -22.5],
                                                 "front": [-22.5, 180.0]},
                "base": {"side": -90.0, "front34": -45.0, "front": 0.0}, "blend": 6.0, "swap": True}
    torso_set = {"source": "turn", "slots": rig["slots"], "base": rig["slot_base"], "blend": rig["slot_blend"],
                 "swap": True}
    for loadout, face, glove, name in (("pitcher_a", "face_a", "glove_a", "임시 투수 A"),
                                       ("pitcher_b", "face_b", "glove_b", "임시 투수 B (얼굴·글러브 교체)")):
        (out / loadout).mkdir(exist_ok=True)
        skin = {"id": loadout, "name": name, "_about": "Loadout: the part sets it includes (later sets override "
                "earlier ones by part name), the drawing slot sets and the near arm cross-fade.",
                "include": ["body_a", face, "cap_a", glove], "slot_sets": {"torso": torso_set, "head": head_set},
                "arm_near": {"from": 0.86, "to": 0.7}}
        (out / loadout / "skin.json").write_text(json.dumps(skin, ensure_ascii=False, indent=1) + "\n")
    build_ball(out)


if __name__ == "__main__":
    main()
