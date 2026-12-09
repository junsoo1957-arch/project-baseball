"""PB-ANIM-003 PoC: cut the mesh-rig parts for the back-view batter and draw a temporary generic player.

Encore (skins/encore): the approved B01 R5 key pose is the bind pose. Hair, ribbon, coat, legs and the cello are cut
from it where they are drawn; what another part hides there (hair behind the cello, coat behind the hair, the top of
the legs behind the coat tails) is filled from the same drawing (mirrored hair, nearest cloth colour) so a part can
move without opening a hole. Arms and the side-angle coat come from the approved parts sheet R2 (the B01 arms are
bent around the grip and cannot be reused straight). Nothing new is drawn by hand.

Generic (skins/generic): a temporary plain player (helmet, jersey, grey pants, socks, bat) drawn here with flat
shapes on the same bind pose, to check that one motion drives another body's art unchanged.

Output per skin: <part>.png and skin.json (texture, anchor in texture pixels and rig units, pixels per unit, bones the
mesh may follow, drawing slot, layer). Usage: python3 tools/build_anim003_parts.py [--out DIR]
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

import build_encore_skin as encore

ROOT = Path(__file__).resolve().parents[1]
B01 = ROOT / "art_source/encore/encore_b01_r5.png"
SHEET = ROOT / "art_source/encore/encore_parts_sheet_r2.png"
RIG = ROOT / "prototypes/anim_003/rig_back.json"
OUT = ROOT / "prototypes/anim_003/skins"
PPU = 2.256  # B01 pixels per rig unit; every Encore part is resampled to it
INK = (34, 26, 38)

# B01 R5 pixel polygons (1024x1536 canvas).
CELLO_HULL = [(500, 20), (565, 30), (600, 70), (650, 85), (668, 140), (668, 200), (700, 240), (730, 290),
              (735, 380), (775, 440), (795, 520), (790, 590), (755, 640), (735, 660), (790, 860), (790, 930),
              (735, 935), (700, 790), (672, 690), (640, 655), (585, 640), (528, 590), (497, 520), (500, 470),
              (478, 420), (468, 330), (492, 280), (515, 250), (470, 235), (440, 205), (440, 150), (470, 120),
              (492, 100)]
HAND_BOX = [(675, 760), (790, 760), (790, 900), (675, 900)]
HEAD_AREA = [(470, 430), (560, 440), (600, 470), (680, 560), (690, 700), (660, 790), (630, 840), (600, 845),
             (560, 822), (505, 812), (486, 830), (482, 900), (476, 980), (456, 1060), (420, 1110),
             (300, 1110), (150, 1090), (130, 980), (150, 830), (200, 700), (250, 560), (330, 470)]
RIBBON_AREA = [(205, 600), (360, 595), (500, 610), (500, 700), (470, 760), (500, 870), (380, 870), (330, 780),
               (260, 880), (190, 870), (200, 760), (215, 700)]
COAT_AREA = [(395, 845), (470, 818), (520, 811), (562, 818), (598, 848), (603, 868), (573, 985), (586, 1000),
             (612, 1048), (626, 1084), (614, 1097), (575, 1104), (545, 1114), (500, 1180), (462, 1228),
             (440, 1260), (428, 1172), (380, 1210), (330, 1240), (290, 1268), (300, 1238), (330, 1180),
             (360, 1120), (386, 1068), (394, 1000), (391, 900)]
EPAULETTE_AREA = [(480, 812), (600, 812), (612, 870), (580, 900), (480, 900)]
LEG_R = [(512, 1088), (562, 1080), (616, 1092), (642, 1150), (656, 1220), (673, 1282), (692, 1312),
         (702, 1390), (722, 1418), (752, 1438), (755, 1472), (596, 1474), (586, 1440), (583, 1332),
         (573, 1292), (544, 1236), (503, 1180), (498, 1120)]
LEG_L = [(408, 1092), (474, 1096), (478, 1160), (448, 1240), (432, 1288), (420, 1322), (412, 1380),
         (420, 1420), (420, 1468), (286, 1470), (286, 1440), (298, 1400), (305, 1300), (328, 1250),
         (344, 1190), (378, 1118)]
SEAT = [(446, 1066), (566, 1066), (566, 1140), (508, 1172), (470, 1182), (436, 1150)]
MIRROR_X = 470.0  # hair parting: hidden hair is mirrored across it
SKULL = (470.0, 650.0, 205.0)  # x, y, radius: hidden hair is only rebuilt inside the head's round

# Parts sheet R2 pieces (same selection rules as the shipping Encore skin recipe).
SHEET_PARTS = {
    "sleeve": {"rect": [470, 478, 596, 648], "seeds": [[530, 560]]},
    "forearm_r": {"rect": [636, 500, 752, 702], "seeds": [[690, 590]]},
    "forearm_l": {"rect": [816, 504, 934, 696], "seeds": [[868, 590]]},
    "coat_side": {"rect": [36, 446, 274, 802], "seeds": [[190, 540]], "pivot": [169, 614], "collar_y": 452},
}


def hsv(rgb):
    return encore.hsv(rgb)


def poly_mask(size, poly, origin=(0, 0)):
    return encore.polygon_mask(size, [poly], origin)


def load_b01():
    data = np.array(Image.open(B01).convert("RGBA")).astype(np.float64)
    return data[..., :3], data[..., 3] / 255.0


def classes(rgb):
    hue, sat, val = hsv(rgb)
    return {
        "hair": ((hue < 24) | (hue > 330)) & (sat > 0.16) & (sat < 0.72) & (val > 0.18),
        "wood": (hue >= 14) & (hue <= 48) & (sat >= 0.70) & (val > 0.22),
        "red": ((hue < 12) | (hue > 335)) & (sat > 0.55) & (val > 0.45),
        "gold": (hue >= 32) & (hue <= 58) & (sat > 0.45) & (val > 0.55),
        "skin": (hue >= 8) & (hue <= 40) & (sat > 0.08) & (sat < 0.42) & (val > 0.78),
        "navy": (hue >= 205) & (hue <= 300) & (sat > 0.12) & (val > 0.08) & (val < 0.72),
        "white": (sat < 0.22) & (val > 0.72),
        "ink": val < 0.24,
    }


def nearest_fill(rgb, have, holes):
    """Colours of `holes` from the nearest pixel in `have`."""
    _, (iy, ix) = ndimage.distance_transform_edt(~have, return_indices=True)
    out = rgb.copy()
    out[holes] = rgb[iy[holes], ix[holes]]
    return out


def strands(rgb, have, holes):
    """Hidden hair: each column blends the nearest drawn hair above and below, so strands run through."""
    h, w = have.shape
    rows = np.arange(h)[:, None].repeat(w, axis=1)
    above = np.where(have, rows, -1)
    above = np.maximum.accumulate(above, axis=0)
    below = np.where(have, rows, h)
    below = np.minimum.accumulate(below[::-1], axis=0)[::-1]
    out = rgb.copy()
    cols = np.arange(w)[None, :].repeat(h, axis=0)
    ok = holes & (above >= 0) & (below < h)
    ua = np.clip(above, 0, h - 1)
    ub = np.clip(below, 0, h - 1)
    u = np.where(ok, (rows - above) / np.maximum(below - above, 1), 0.0)
    blend = rgb[ua, cols] * (1 - u[..., None]) + rgb[ub, cols] * u[..., None]
    out[ok] = blend[ok]
    rest = holes & ~ok
    if rest.any():
        out = nearest_fill(out, have | ok, rest)
    return soften(out, holes, 2.0)


def soften(rgb, area, radius=2.0):
    """Blurs the colour inside `area` only (filled regions lose their nearest-pixel streaks)."""
    blurred = np.dstack([ndimage.gaussian_filter(rgb[..., c], radius) for c in range(3)])
    out = rgb.copy()
    out[area] = blurred[area]
    return out


def outline(rgb, alpha, region, width=3):
    """Ink line along the edge of `region` (only where the part's own pixels were filled, not drawn)."""
    inner = ndimage.binary_erosion(alpha > 0.5, iterations=width)
    edge = (alpha > 0.5) & ~inner & region
    rgb = rgb.copy()
    rgb[edge] = INK
    return rgb


def bleed(rgb, alpha):
    return encore.bleed(rgb, alpha, steps=6)


def save_part(name, rgb, alpha, out_dir, pad=4):
    """Crops to the coverage, writes the PNG and returns the crop's top-left in source pixels."""
    ys, xs = np.nonzero(alpha > 0.01)
    x0, x1 = max(0, xs.min() - pad), min(alpha.shape[1], xs.max() + pad + 1)
    y0, y1 = max(0, ys.min() - pad), min(alpha.shape[0], ys.max() + pad + 1)
    rgb = bleed(rgb, alpha)
    image = np.dstack([rgb, alpha * 255.0])[y0:y1, x0:x1]
    Image.fromarray(image.clip(0, 255).round().astype(np.uint8), "RGBA").save(out_dir / f"{name}.png", optimize=True)
    return [int(x0), int(y0)], [int(x1 - x0), int(y1 - y0)]


def b01_entry(name, offset, size, bones, layer, slot="", kind="mesh", cell=11.0):
    """A part drawn in the B01 bind pose: texture pixel (0,0) sits at B01 pixel `offset`."""
    origin = [572.2, 1463.0]
    return {"texture": f"{name}.png", "size": size, "anchor_px": [0, 0],
            "anchor_unit": [round((offset[0] - origin[0]) / PPU, 3), round((offset[1] - origin[1]) / PPU, 3)],
            "px_per_unit": PPU, "bones": bones, "layer": layer, "slot": slot, "kind": kind, "cell": cell}


def build_encore(out_dir, rig):
    out_dir.mkdir(parents=True, exist_ok=True)
    rgb, alpha = load_b01()
    h, w = alpha.shape
    size = (w, h)
    alpha = encore.matte(alpha * 255.0, 40, 200)
    cls = classes(rgb)
    solid = alpha > 0.02
    parts = {}

    # Cello: everything in its hull that is not hair, ribbon or a hand; the grip hidden by the fists is rebuilt
    # along the neck's axis from the rows just above and below.
    hull = poly_mask(size, CELLO_HULL)
    hands = poly_mask(size, HAND_BOX) & cls["skin"]
    hands = ndimage.binary_dilation(hands, iterations=3)
    cello = hull & solid & ~cls["hair"] & ~cls["red"] & ~hands
    cello = ndimage.binary_opening(cello, iterations=1)
    labels, count = ndimage.label(cello)
    sizes = ndimage.sum(cello, labels, range(1, count + 1))
    cello = np.isin(labels, [i + 1 for i, s in enumerate(sizes) if s > 400])
    # Hair outline caught inside the hull: keep ink only near wood or the pegs.
    wood = ndimage.binary_dilation(cls["wood"] & cello, iterations=7)
    pegs = poly_mask(size, [(430, 90), (680, 90), (680, 240), (430, 240)])
    cello &= wood | pegs | ~cls["ink"]
    cello = ndimage.binary_fill_holes(cello)
    c_rgb, c_alpha = rgb.copy(), alpha * cello
    ys, xs = np.nonzero(c_alpha > 0.5)
    axis_a = np.array([np.mean(xs[ys > 880]), np.mean(ys[ys > 880])])  # end cap
    axis_b = np.array([np.mean(xs[ys < 120]), np.mean(ys[ys < 120])])  # scroll
    c_rgb, c_alpha = rebuild_grip(c_rgb, c_alpha, axis_a, axis_b, 200)
    offset, tex = save_part("cello", c_rgb, c_alpha, out_dir)
    grip_r = np.array([722.0, 812.0])  # top fist centre on the handle (B01 R5 right hand)
    direction = (axis_b - axis_a) / np.linalg.norm(axis_b - axis_a)
    tip = axis_b
    parts["cello"] = {"texture": "cello.png", "size": tex, "kind": "prop", "px_per_unit": PPU,
                      "grip_px": [round(grip_r[0] - offset[0], 1), round(grip_r[1] - offset[1], 1)],
                      "axis": [round(direction[0], 4), round(direction[1], 4)],
                      "tip_px": [round(tip[0] - offset[0], 1), round(tip[1] - offset[1], 1)],
                      "sweet_px": [round(640 - offset[0], 1), round(470 - offset[1], 1)], "layer": 6}

    # Ribbon.
    ribbon_area = poly_mask(size, RIBBON_AREA)
    keep = (cls["red"] | cls["gold"]) & ribbon_area
    near = ndimage.binary_dilation(keep, iterations=4)
    ribbon = ribbon_area & solid & near & ~(cls["hair"] & ~ndimage.binary_dilation(keep, iterations=2))
    ribbon = ndimage.binary_fill_holes(ribbon) & ribbon_area
    ribbon = ndimage.binary_opening(ribbon, iterations=1)
    r_alpha = alpha * ribbon
    offset, tex = save_part("ribbon", rgb, r_alpha, out_dir)
    parts["ribbon"] = b01_entry("ribbon", offset, tex, ["head", "ribbon_1", "ribbon_2"], 5, cell=10.0)

    # Hair (with the face that peeks out at the right): the head area minus cello, ribbon, coat and hands.
    head_area = poly_mask(size, HEAD_AREA)
    coat_colours = cls["navy"] | (cls["gold"] & ~ribbon_area)
    trim = ndimage.binary_dilation((cls["red"] | cls["gold"]) & head_area, iterations=2)
    hair = head_area & solid & ~cello & ~ribbon & ~coat_colours & ~trim & ~poly_mask(size, HAND_BOX)
    hair = ndimage.binary_opening(hair, iterations=1)
    labels, count = ndimage.label(hair)
    sizes = ndimage.sum(hair, labels, range(1, count + 1))
    hair = np.isin(labels, [int(np.argmax(sizes)) + 1] + [i + 1 for i, s in enumerate(sizes) if s > 3000])
    # Only inside the hair's own silhouette (closed over the ribbon), so the ribbon's overhang stays empty.
    hair_shape = ndimage.binary_fill_holes(ndimage.binary_closing(hair, iterations=24))
    hole = ndimage.binary_fill_holes(hair | ribbon | trim) & ~hair & hair_shape
    _, _, value = hsv(rgb)
    hair_rgb = strands(rgb, hair & cls["hair"] & (value > 0.45), hole)
    hair_alpha = np.where(hair, alpha, 0.0)
    hair_alpha[hole] = 1.0
    # Behind the cello: the mirror image of the other side of the head.
    yy, xx = np.mgrid[0:h, 0:w]
    skull = (xx - SKULL[0]) ** 2 + (yy - SKULL[1]) ** 2 <= SKULL[2] ** 2
    hidden = ndimage.binary_dilation(cello, iterations=6) & head_area & skull
    xs_m = np.clip(np.round(2 * MIRROR_X - np.arange(w)).astype(int), 0, w - 1)
    mirrored_rgb = hair_rgb[:, xs_m]
    mirrored_alpha = hair_alpha[:, xs_m]
    take = hidden & (mirrored_alpha > 0.5)
    hair_rgb[take] = mirrored_rgb[take]
    hair_alpha[take] = mirrored_alpha[take]
    rim = skull & ~ndimage.binary_erosion(skull, iterations=4) & take
    hair_rgb[rim] = INK
    labels, count = ndimage.label(hair_alpha > 0.05)
    sizes = ndimage.sum(hair_alpha > 0.05, labels, range(1, count + 1))
    hair_alpha *= np.isin(labels, [i + 1 for i, n in enumerate(sizes) if n > 1500])
    hair_rgb = outline(hair_rgb, hair_alpha, hole)
    offset, tex = save_part("hair", hair_rgb, hair_alpha, out_dir)
    parts["hair"] = b01_entry("hair", offset, tex, ["head", "hair_1", "hair_2", "hair_3"], 4, cell=12.0)

    # Coat (back angle): drawn coat pixels, and navy where the hair covers it.
    coat_area = poly_mask(size, COAT_AREA)
    drawn = coat_area & solid & ~hair & ~ribbon & ~cello & (cls["navy"] | cls["gold"] | cls["white"] | cls["ink"])
    drawn = ndimage.binary_opening(drawn, iterations=1)
    covered = coat_area & ~drawn & (hair_alpha > 0.5) | (coat_area & ~drawn & (ribbon | cello))
    covered |= coat_area & ~drawn & ndimage.binary_fill_holes(drawn | covered)
    coat_rgb = nearest_fill(rgb, drawn & cls["navy"], covered)
    coat_rgb = soften(coat_rgb, covered, 3.0)
    coat_alpha = np.where(drawn, alpha, 0.0)
    coat_alpha[covered] = 1.0
    coat_rgb = outline(coat_rgb, coat_alpha, covered)
    offset, tex = save_part("coat_back", coat_rgb, coat_alpha, out_dir)
    parts["coat_back"] = b01_entry("coat_back", offset, tex, ["pelvis", "chest", "tail_l1", "tail_l2", "tail_c1"],
                                   0, slot="back", kind="twist", cell=12.0)

    epaulette_area = poly_mask(size, EPAULETTE_AREA)
    gold = cls["gold"] & epaulette_area
    epaulette = epaulette_area & solid & ndimage.binary_dilation(gold, iterations=3) & (gold | cls["ink"])
    epaulette = ndimage.binary_fill_holes(epaulette)
    offset, tex = save_part("epaulette_r", rgb, alpha * epaulette, out_dir)
    parts["epaulette_r"] = b01_entry("epaulette_r", offset, tex, ["chest"], 3, slot="back", kind="sprite")

    # Legs: pants and boot from hip to sole; their tops behind the coat tails filled with pants white.
    seat_area = poly_mask(size, SEAT)
    for name, poly, bones in (("leg_r", LEG_R, ["leg_upper_r", "leg_lower_r", "foot_r"]),
                              ("leg_l", LEG_L, ["leg_upper_l", "leg_lower_l", "foot_l"])):
        area = poly_mask(size, poly)
        leg = area & solid & ~drawn & ~hair
        # Coat trim and shadow that bled onto the pants top along the coat edge become pants as well (R1: they
        # showed as yellow, jagged slivers when the coat turns away).
        stray = leg & ndimage.binary_dilation(drawn | (hair_alpha > 0.5), iterations=6) & ~cls["white"] & ~cls["ink"]
        leg &= ~stray
        leg = ndimage.binary_opening(leg, iterations=1)
        covered_leg = area & ~leg & (drawn | (hair_alpha > 0.5) | seat_area)
        covered_leg |= area & ~leg & ndimage.binary_fill_holes(leg | covered_leg)
        # Round off notches where the drawn pants edge meets the filled top.
        covered_leg |= area & ~leg & ndimage.binary_closing(leg | covered_leg, iterations=10)
        covered_leg &= ndimage.binary_opening(leg | covered_leg, iterations=6) | leg
        # One flat pants tone (the median drawn pants white, a little shaded), softened into the drawn edge.
        pants = np.median(rgb[leg & cls["white"]], axis=0) * 0.94
        leg_rgb = rgb.copy()
        leg_rgb[covered_leg] = pants
        leg_rgb = soften(leg_rgb, ndimage.binary_dilation(covered_leg, iterations=3) & area, 3.0)
        leg_alpha = np.where(leg, alpha, 0.0)
        leg_alpha[covered_leg] = 1.0
        leg_rgb = outline(leg_rgb, leg_alpha, covered_leg)
        offset, tex = save_part(name, leg_rgb, leg_alpha, out_dir)
        parts[name] = b01_entry(name, offset, tex, bones, -2, cell=10.0)

    seat = poly_mask(size, SEAT)
    seat_rgb = np.zeros_like(rgb)
    seat_rgb[...] = (226, 222, 236)
    seat_rgb = outline(seat_rgb, seat.astype(float), seat)
    offset, tex = save_part("seat", seat_rgb, seat.astype(float), out_dir)
    parts["seat"] = b01_entry("seat", offset, tex, ["pelvis", "leg_upper_r", "leg_upper_l"], -3, cell=12.0)

    # Arms and the side-angle coat from the parts sheet R2.
    sheet = encore.Sheet(SHEET, {"matte": [48, 200]})
    bones = {b[0]: b for b in rig["bones"]}
    for side, forearm in (("r", "forearm_r"), ("l", "forearm_l")):
        rgb_a, alpha_a, anchor, rgb_h, alpha_h = compose_arm(sheet, forearm, flip=(side == "l"))
        offset, tex = save_part(f"hand_{side}", rgb_h, alpha_h, out_dir)
        parts[f"hand_{side}"] = {"texture": f"hand_{side}.png", "size": tex,
                                 "anchor_px": [anchor[0] - offset[0], anchor[1] - offset[1]],
                                 "anchor_unit": bones[f"arm_upper_{side}"][2], "px_per_unit": PPU,
                                 "bones": [f"arm_lower_{side}"], "layer": 7, "slot": "", "kind": "hand", "cell": 9.0}
        name = f"arm_{side}"
        offset, tex = save_part(name, rgb_a, alpha_a, out_dir)
        head = bones[f"arm_upper_{side}"][2]
        parts[name] = {"texture": f"{name}.png", "size": tex, "anchor_px": [anchor[0] - offset[0], anchor[1] - offset[1]],
                       "anchor_unit": head, "px_per_unit": PPU, "bones": [f"arm_upper_{side}", f"arm_lower_{side}"],
                       "layer": 2, "slot": "", "kind": "mesh", "cell": 9.0}

    spec = SHEET_PARTS["coat_side"]
    rgb_s, alpha_s = encore.select(sheet, spec)
    rgb_s, alpha_s = rgb_s[:, ::-1], alpha_s[:, ::-1]  # face screen-left: the turned-away batter's left side
    pivot = [spec["rect"][2] - spec["pivot"][0], spec["pivot"][1] - spec["rect"][1]]
    scale_side = PPU * (bones["chest"][3][1] - bones["chest"][2][1]) / (spec["collar_y"] - spec["pivot"][1])
    rgb_s, alpha_s, pivot = resample(rgb_s, alpha_s, pivot, scale_side)
    offset, tex = save_part("coat_side", rgb_s, alpha_s, out_dir)
    parts["coat_side"] = {"texture": "coat_side.png", "size": tex,
                          "anchor_px": [pivot[0] - offset[0], pivot[1] - offset[1]], "anchor_unit": bones["chest"][2],
                          "px_per_unit": PPU, "bones": ["pelvis", "chest", "tail_l1", "tail_l2", "tail_c1"],
                          "layer": 0, "slot": "side", "kind": "twist", "cell": 12.0}
    return {"id": "encore", "name": "앙코르 (B01 R5 + 부품 시트 R2)", "parts": parts}


def rebuild_grip(rgb, alpha, end, scroll, gap_y):
    """Fills the handle rows hidden by the fists: in the neck's own frame, each missing row up to `gap_y` pixels
    above the end cap blends the nearest drawn rows above and below."""
    angle = math.degrees(math.atan2(scroll[0] - end[0], end[1] - scroll[1]))
    image = Image.fromarray(np.dstack([rgb, alpha * 255]).clip(0, 255).astype(np.uint8), "RGBA")
    centre = tuple(end)
    upright = np.array(image.rotate(angle, resample=Image.BICUBIC, center=centre)).astype(np.float64)
    cx = int(round(end[0]))
    band = slice(cx - 26, cx + 27)
    rows = upright[:, band]
    y_end = int(round(end[1]))
    lo = max(0, y_end - gap_y)
    hi = y_end - 5
    filled = rows.copy()
    good = rows[..., 3].sum(axis=1) > 255 * 14
    for y in range(lo, hi):
        if good[y]:
            continue
        above = next((y2 for y2 in range(y - 1, 0, -1) if good[y2]), None)
        below = next((y2 for y2 in range(y + 1, rows.shape[0]) if good[y2]), None)
        if above is None or below is None:
            continue
        u = (y - above) / float(below - above)
        filled[y] = rows[above] * (1 - u) + rows[below] * u
    upright[:, band] = np.where(upright[:, band, 3:4] > 200, upright[:, band], filled)
    back = Image.fromarray(upright.clip(0, 255).astype(np.uint8), "RGBA").rotate(-angle, resample=Image.BICUBIC,
                                                                                  center=centre)
    back = np.array(back).astype(np.float64)
    a = back[..., 3] / 255.0
    a = np.maximum(a, alpha)
    out_rgb = np.where((alpha > 0.5)[..., None], rgb, back[..., :3])
    return out_rgb, a


def resample(rgb, alpha, point, scale):
    h, w = alpha.shape
    size = (max(1, round(w * scale)), max(1, round(h * scale)))
    rgba = Image.fromarray(np.dstack([rgb * alpha[..., None], alpha * 255]).clip(0, 255).astype(np.uint8), "RGBA")
    rgba = rgba.resize(size, Image.LANCZOS)
    data = np.array(rgba).astype(np.float64)
    a = data[..., 3] / 255.0
    c = np.where(a[..., None] > 0.003, data[..., :3] / np.maximum(a[..., None], 0.003), 0)
    return c.clip(0, 255), a, [point[0] * scale, point[1] * scale]


def compose_arm(sheet, forearm, flip):
    """Sleeve over forearm-with-fist, hanging straight down: shoulder at the top, elbow 64 units below, the fist's
    grip 58 units under the elbow. Returns colour, coverage and the shoulder point in the composed image."""
    upper_rgb, upper_a = encore.select(sheet, SHEET_PARTS["sleeve"])
    lower_rgb, lower_a = encore.select(sheet, SHEET_PARTS[forearm])
    if flip:
        upper_rgb, upper_a = upper_rgb[:, ::-1], upper_a[:, ::-1]
    ys, xs = np.nonzero(upper_a > 0.5)
    u_top, u_bot = ys.min(), ys.max()
    u_cx = xs[ys < u_top + 20].mean()
    scale_u = (64.0 + 16.0) * PPU / (u_bot - u_top)
    ys2, xs2 = np.nonzero(lower_a > 0.5)
    l_top, l_bot = ys2.min(), ys2.max()
    l_cx = xs2.mean()
    fist_y = l_bot - 0.24 * (l_bot - l_top)
    scale_l = (58.0 + 8.0) * PPU / (fist_y - l_top)
    up_rgb, up_a, up_pt = resample(upper_rgb, upper_a, [u_cx, u_top], scale_u)
    lo_rgb, lo_a, lo_pt = resample(lower_rgb, lower_a, [l_cx, l_top], scale_l)
    width = int(max(up_rgb.shape[1], lo_rgb.shape[1]) + 40)
    height = int(64 * PPU + 58 * PPU + 80 * PPU)
    canvas_rgb = np.zeros((height, width, 3))
    canvas_a = np.zeros((height, width))
    shoulder = np.array([width / 2.0, 10.0 * PPU])
    elbow = shoulder + [0, 64.0 * PPU]

    def paste(c_rgb, c_a, pt, at):
        x0 = int(round(at[0] - pt[0]))
        y0 = int(round(at[1] - pt[1]))
        hh, ww = c_a.shape
        ys_, xs_ = slice(max(0, y0), min(height, y0 + hh)), slice(max(0, x0), min(width, x0 + ww))
        src = (slice(ys_.start - y0, ys_.stop - y0), slice(xs_.start - x0, xs_.stop - x0))
        a = c_a[src]
        canvas_rgb[ys_, xs_] = canvas_rgb[ys_, xs_] * (1 - a[..., None]) + c_rgb[src] * a[..., None]
        canvas_a[ys_, xs_] = a + canvas_a[ys_, xs_] * (1 - a)

    paste(lo_rgb, lo_a, lo_pt, elbow - [0, 8.0 * PPU])
    hand_a = canvas_a.copy()
    cuff = int(round(elbow[1] + 40.0 * PPU))  # the cuff ends about here; below is the fist
    hand_a[:cuff] = 0.0
    hand_rgb = canvas_rgb.copy()
    paste(up_rgb, up_a, up_pt, shoulder - [0, 8.0 * PPU])
    return canvas_rgb, canvas_a, shoulder, hand_rgb, hand_a


# ---------------------------------------------------------------------------------------------- generic player

GEN = {"helmet": (34, 66, 140), "helmet_hi": (82, 120, 200), "jersey": (236, 238, 244), "jersey_sh": (196, 202, 216),
       "team": (34, 66, 140), "pants": (214, 216, 224), "pants_sh": (178, 182, 196), "sock": (34, 66, 140),
       "shoe": (30, 30, 36), "skin": (240, 200, 168), "skin_sh": (214, 168, 138), "hair": (60, 42, 34),
       "bat": (214, 160, 92), "bat_sh": (168, 112, 58), "glove": (236, 236, 240)}


class Canvas:
    """Draws in rig units at PPU pixels per unit on a canvas covering the bind-pose body."""
    box = (-200.0, -480.0, 140.0, 10.0)

    def __init__(self):
        self.w = int((self.box[2] - self.box[0]) * PPU)
        self.h = int((self.box[3] - self.box[1]) * PPU)
        self.image = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)

    def px(self, p):
        return ((p[0] - self.box[0]) * PPU, (p[1] - self.box[1]) * PPU)

    def poly(self, points, fill, ink=0):
        pts = [self.px(p) for p in points]
        self.draw.polygon(pts, fill=fill + (255,))
        if ink:
            self.draw.line(pts + [pts[0]], fill=INK + (255,), width=ink, joint="curve")

    def limb(self, a, b, width_a, width_b, fill, ink=0):
        a, b = np.array(a, float), np.array(b, float)
        d = (b - a) / np.linalg.norm(b - a)
        n = np.array([-d[1], d[0]])
        pts = [a + n * width_a / 2, b + n * width_b / 2, b - n * width_b / 2, a - n * width_a / 2]
        self.poly([tuple(p) for p in pts], fill, 0)
        for p, r in ((a, width_a / 2), (b, width_b / 2)):
            x, y = self.px(p)
            rr = r * PPU
            self.draw.ellipse((x - rr, y - rr, x + rr, y + rr), fill=fill + (255,))

    def ellipse(self, centre, rx, ry, fill, ink=0):
        x, y = self.px(centre)
        self.draw.ellipse((x - rx * PPU, y - ry * PPU, x + rx * PPU, y + ry * PPU), fill=fill + (255,),
                          outline=INK + (255,) if ink else None, width=ink)

    def entry(self, name, out_dir, bones, layer, slot="", kind="mesh", cell=11.0):
        """One outline around the whole silhouette (no seams between the shapes a limb is built from)."""
        data = np.array(self.image).astype(np.float64)
        solid = data[..., 3] > 127
        ring = ndimage.binary_dilation(solid, iterations=6) & ~solid
        data[ring] = INK + (255,)
        offset, tex = save_part(name, data[..., :3], data[..., 3] / 255.0, out_dir)
        return {"texture": f"{name}.png", "size": tex, "anchor_px": [0, 0],
                "anchor_unit": [round(self.box[0] + offset[0] / PPU, 3), round(self.box[1] + offset[1] / PPU, 3)],
                "px_per_unit": PPU, "bones": bones, "layer": layer, "slot": slot, "kind": kind, "cell": cell}


def build_generic(out_dir, rig):
    out_dir.mkdir(parents=True, exist_ok=True)
    b = {bone[0]: bone for bone in rig["bones"]}
    parts = {}
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", int(46 * PPU))

    c = Canvas()  # head: helmet from behind, hair at the nape, neck
    neck = b["head"][2]
    c.limb((neck[0], neck[1] + 6), (neck[0], neck[1] - 30), 30, 30, GEN["skin"])
    c.ellipse((neck[0] - 4, neck[1] - 62), 58, 46, GEN["hair"])
    c.ellipse((neck[0] - 4, neck[1] - 96), 72, 68, GEN["helmet"])
    c.ellipse((neck[0] - 22, neck[1] - 128), 26, 16, GEN["helmet_hi"], ink=0)
    c.poly([(neck[0] + 40, neck[1] - 92), (neck[0] + 74, neck[1] - 84), (neck[0] + 70, neck[1] - 50),
            (neck[0] + 42, neck[1] - 58)], GEN["helmet"])
    parts["hair"] = c.entry("head", out_dir, ["head"], 4, cell=14.0)

    for slot in ("back", "side"):
        c = Canvas()
        chest, pelvis = b["chest"][2], b["pelvis"][2]
        top = b["chest"][3][1] + 8
        if slot == "back":
            pts = [(chest[0] - 40, top - 6), (chest[0] + 40, top - 6), (chest[0] + 58, top + 10), (chest[0] + 50, top + 40),
                   (chest[0] + 44, pelvis[1] - 4), (chest[0] - 44, pelvis[1] - 4), (chest[0] - 50, top + 40),
                   (chest[0] - 58, top + 10)]
        else:
            pts = [(chest[0] - 26, top - 6), (chest[0] + 24, top - 4), (chest[0] + 36, top + 16), (chest[0] + 32, pelvis[1] - 4),
                   (chest[0] - 30, pelvis[1] - 4), (chest[0] - 36, top + 20)]
        c.poly(pts, GEN["jersey"])
        c.poly([(chest[0] - 45, pelvis[1] - 18), (chest[0] + 45, pelvis[1] - 18), (chest[0] + 44, pelvis[1] - 4),
                (chest[0] - 44, pelvis[1] - 4)] if slot == "back" else
               [(chest[0] - 30, pelvis[1] - 18), (chest[0] + 32, pelvis[1] - 18), (chest[0] + 32, pelvis[1] - 4),
                (chest[0] - 30, pelvis[1] - 4)], GEN["team"], ink=4)
        if slot == "back":
            x, y = c.px((chest[0], (top + pelvis[1]) * 0.5 - 4))
            c.draw.text((x, y), "17", font=font, fill=GEN["team"] + (255,), anchor="mm", stroke_width=5,
                        stroke_fill=INK + (255,))
        else:
            c.draw.line([c.px((chest[0] - 18, top + 6)), c.px((chest[0] - 18, pelvis[1] - 20))], fill=GEN["team"] + (255,),
                        width=int(5 * PPU))
        parts[f"coat_{slot}"] = c.entry(f"jersey_{slot}", out_dir, ["pelvis", "chest"], 0, slot=slot, kind="twist")

    c = Canvas()  # seat
    pelvis = b["pelvis"][2]
    c.ellipse((pelvis[0], pelvis[1] + 8), 46, 26, GEN["pants"])
    parts["seat"] = c.entry("seat", out_dir, ["pelvis", "leg_upper_r", "leg_upper_l"], -3)

    for side in ("r", "l"):
        c = Canvas()
        hip, knee, ankle, toe = b[f"leg_upper_{side}"][2], b[f"leg_lower_{side}"][2], b[f"foot_{side}"][2], b[f"foot_{side}"][3]
        mid = (np.array(knee) * 0.35 + np.array(ankle) * 0.65)
        c.limb(knee, ankle, 24, 18, GEN["sock"])
        c.limb(hip, knee, 40, 32, GEN["pants"])
        c.limb(knee, tuple(mid), 32, 26, GEN["pants"])
        c.poly([(ankle[0] - 16, ankle[1] - 4), (toe[0] + 6, toe[1] - 4), (toe[0] + 8, 2), (ankle[0] - 18, 2)], GEN["shoe"])
        parts[f"leg_{side}"] = c.entry(f"leg_{side}", out_dir, [f"leg_upper_{side}", f"leg_lower_{side}", f"foot_{side}"], -2,
                                       cell=10.0)
        c = Canvas()
        sh = b[f"arm_upper_{side}"][2]
        el = b[f"arm_lower_{side}"][2]
        grip = b[f"arm_lower_{side}"][3]
        c.limb(el, grip, 20, 18, GEN["skin"])
        c.ellipse(grip, 13, 13, GEN["glove"])
        c.limb(sh, (el[0], el[1] - 20), 32, 28, GEN["jersey"])
        c.limb((el[0], el[1] - 34), (el[0], el[1] - 20), 30, 28, GEN["team"], ink=4)
        parts[f"arm_{side}"] = c.entry(f"arm_{side}", out_dir, [f"arm_upper_{side}", f"arm_lower_{side}"], 2, cell=9.0)
        c = Canvas()
        c.ellipse(grip, 13, 13, GEN["glove"])
        parts[f"hand_{side}"] = c.entry(f"hand_{side}", out_dir, [f"arm_lower_{side}"], 7, kind="hand")

    # Bat: a plain wooden bat, knob at the bottom, grip at the hands.
    length, width = 300.0, 22.0
    w_px, h_px = int(width * 2 * PPU + 16), int(length * PPU + 16)
    image = Image.new("RGBA", (w_px, h_px), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    cx = w_px / 2
    pts = [(cx - 5 * PPU, h_px - 8), (cx - 5 * PPU, h_px - 8 - 110 * PPU), (cx - width * PPU / 2, 8 + 50 * PPU),
           (cx - width * PPU / 2, 8 + 10 * PPU), (cx, 8), (cx + width * PPU / 2, 8 + 10 * PPU),
           (cx + width * PPU / 2, 8 + 50 * PPU), (cx + 5 * PPU, h_px - 8 - 110 * PPU), (cx + 5 * PPU, h_px - 8)]
    draw.polygon(pts, fill=GEN["bat"] + (255,), outline=INK + (255,), width=6)
    draw.line([(cx + 4 * PPU, 8 + 20 * PPU), (cx + 2 * PPU, h_px - 120 * PPU)], fill=(240, 200, 140, 255), width=int(3 * PPU))
    draw.ellipse((cx - 9 * PPU, h_px - 8 - 9 * PPU, cx + 9 * PPU, h_px - 8 + 4), fill=GEN["bat_sh"] + (255,),
                 outline=INK + (255,), width=5)
    image.save(out_dir / "bat.png", optimize=True)
    grip = [cx, h_px - 8 - 26 * PPU]
    parts["cello"] = {"texture": "bat.png", "size": [w_px, h_px], "kind": "prop", "px_per_unit": PPU,
                      "grip_px": grip, "axis": [0.0, -1.0], "tip_px": [cx, 8.0], "sweet_px": [cx, 8 + 40 * PPU], "layer": 6}
    return {"id": "generic", "name": "임시 일반 선수 (절차 생성)", "parts": parts}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(OUT))
    args = parser.parse_args()
    rig = json.loads(RIG.read_text())
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / ".gdignore").write_text("")
    for skin in (build_encore(out / "encore", rig), build_generic(out / "generic", rig)):
        skin["_about"] = "Built by tools/build_anim003_parts.py. anchor_px (texture pixels) sits at anchor_unit (rig units, bind pose); px_per_unit scales the rest. kind: mesh (Polygon2D skinned by the bones listed), twist (mesh deformed on the CPU with the torso turn), sprite (follows the near shoulder), hand (rigid on its bone, drawn just above the held prop), prop (held: grip_px on the hands, axis toward the tip)."
        (out / skin["id"] / "skin.json").write_text(json.dumps(skin, ensure_ascii=False, indent=1) + "\n")
        print(skin["id"], {k: v["size"] for k, v in skin["parts"].items()})


if __name__ == "__main__":
    main()
