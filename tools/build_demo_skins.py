"""Draw the PB-CHAR-002 demo skins that check unusual props on the 2D bone rig.

These are test fixtures, not character designs: a cellist batter (a cello for a bat, tailcoat tails, a bow tie in
the team accent colour, floating notes), a dice pitcher (a die for a ball, a die held in the set position only, a
dotted glove, a die on the head), a chef batter (a frying pan for a bat, a toque, an apron with back ties and a
pre-made low-resolution "stage" folder) and a fox prankster (ears and a tail). Each skin only draws what differs
from the temporary set; every other part comes from its base skin through the skin chain.

Output: tests/fixtures/character_demo/<skin>/<view>/<part>.png (+ _mask.png) at scale 1.0, a skin.json per skin
for pivots, tips and show rules, and skins.json, the manifest fragment tests register with CharacterSkins.
Usage: python3 tools/build_demo_skins.py, then python3 tools/make_stage_skin.py for the chef's stage folder.
"""
import json
from pathlib import Path

from build_temp_rig_parts import ACCENT, INK, UNI, WHITE, Part

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "tests/fixtures/character_demo"
SCALE = 1.0
VIEWS = ("front", "back", "side")

WOOD_RED = (178, 92, 44)
WOOD_DARK = (112, 54, 26)
STRING = (236, 226, 200)
GOLD = (244, 200, 84)
TAILCOAT = (44, 44, 58)
IVORY = (244, 242, 232)
PIP = (206, 44, 56)
IRON = (74, 78, 90)
IRON_LIGHT = (112, 118, 132)
YOLK = (250, 190, 40)
FUR = (232, 124, 52)
FUR_DARK = (184, 84, 34)
FUR_LIGHT = (252, 236, 216)


def tilted_cube(p, cx, cy, size, pips=True):
    """A die seen from above at an angle: top, left and right faces with pips."""
    h = size / 2
    q = size / 4
    top = ((cx, cy - h), (cx + h, cy - q), (cx, cy), (cx - h, cy - q))
    left = ((cx - h, cy - q), (cx, cy), (cx, cy + h + q), (cx - h, cy + h - q / 2))
    right = ((cx, cy), (cx + h, cy - q), (cx + h, cy + h - q / 2), (cx, cy + h + q))
    p.shape("poly", top, IVORY, shade=1.08)
    p.shape("poly", left, IVORY, shade=0.94)
    p.shape("poly", right, IVORY, shade=0.8)
    if not pips:
        return
    r = max(2.0, size / 14)
    p.detail("ellipse", (cx, cy - q, r * 1.2, r * 0.7), PIP)
    for fx, fy in ((-0.66, 0.12), (-0.34, 0.62)):
        p.detail("ellipse", (cx + fx * h, cy + fy * h, r * 0.8, r), PIP)
    for fx, fy in ((0.3, 0.05), (0.5, 0.4), (0.7, 0.75)):
        p.detail("ellipse", (cx + fx * h, cy + fy * h, r * 0.8, r), PIP)


def note(p, x, y, color=GOLD):
    p.shape("ellipse", (x, y, 13, 10), color)
    p.shape("rrect", (x + 8, y - 46, x + 14, y, 2), color)
    p.shape("poly", ((x + 8, y - 46), (x + 30, y - 32), (x + 28, y - 22), (x + 12, y - 32)), color)


# --- cellist -------------------------------------------------------------------------------------------------------

def cello(view, p):
    # Held by the neck like a bat: the scroll sits at the grip, the body is the barrel.
    p.shape("rrect", (68, 2, 72, 26, 2), INK)
    p.shape("ellipse", (70, 84, 62, 60), WOOD_RED)
    p.shape("poly", ((26, 120), (114, 120), (102, 154), (38, 154)), WOOD_RED)
    p.shape("ellipse", (70, 186, 52, 44), WOOD_RED)
    p.shape("rrect", (62, 214, 78, 340, 4), WOOD_DARK)
    p.shape("ellipse", (70, 348, 11, 11), WOOD_DARK)
    for x in (44, 96):
        p.detail("line", ((x - 4, 122), (x + 4, 138), (x - 4, 154)), INK, width=4)
    p.detail("rrect", (50, 136, 90, 144, 2), (226, 196, 150))
    for x in (63, 68, 73, 78):
        p.detail("line", ((x, 36), (x, 330)), STRING, width=1.5)
    p.detail("ellipse", (46, 62, 13, 22), (214, 132, 80))


def cellist_bow_tie(view, p):
    # Just under the chin, which covers the top of the torso.
    if view == "side":
        p.shape("poly", ((152, 52), (132, 38), (132, 66)), UNI, ACCENT)
        p.shape("ellipse", (152, 52, 8, 8), UNI, ACCENT)
        return
    p.shape("poly", ((100, 52), (68, 34), (68, 70)), UNI, ACCENT)
    p.shape("poly", ((100, 52), (132, 34), (132, 70)), UNI, ACCENT)
    p.shape("ellipse", (100, 52, 10, 10), UNI, ACCENT, shade=0.85)


def cellist_tails(view, p):
    if view == "side":
        p.shape("poly", ((60, 96), (98, 96), (84, 232), (50, 216)), TAILCOAT)
        p.detail("line", ((78, 100), (68, 220)), (70, 70, 88), width=3)
        return
    for sign in (-1, 1):
        x = 120 + sign * 4
        far = 120 + sign * 40
        p.shape("poly", ((x, 96), (far, 96), (far + sign * 4, 232), (x + sign * 14, 256), (x, 236)), TAILCOAT)
    p.detail("line", ((120, 96), (120, 240)), (70, 70, 88), width=3)


def cellist_notes(view, p):
    note(p, 302, 176)
    note(p, 52, 236, (240, 170, 70))


# --- dice pitcher --------------------------------------------------------------------------------------------------

def die_ball(view, p):
    p.shape("rrect", (6, 6, 34, 34, 7), IVORY)
    for x, y in ((13, 13), (27, 13), (20, 20), (13, 27), (27, 27)):
        p.detail("ellipse", (x, y, 3, 3), PIP)


def held_die(view, p):
    tilted_cube(p, 60, 52, 76)


def dotted_glove(view, p):
    p.shape("ellipse", (12, 50, 12, 19), IVORY)
    p.shape("ellipse", (40, 34, 31, 33), IVORY)
    p.detail("ellipse", (42, 42, 18, 20), (220, 214, 200))
    for x, y in ((28, 18), (52, 18), (40, 34), (28, 50), (52, 50), (12, 50)):
        p.detail("ellipse", (x, y, 5, 5), PIP)
    p.detail("line", ((14, 64), (62, 64)), (150, 30, 40), width=4)


def dice_crown(view, p):
    x = 168 if view == "side" else 180
    tilted_cube(p, x, 120, 64)


# --- chef ----------------------------------------------------------------------------------------------------------

def frying_pan(view, p):
    p.shape("rrect", (57, 140, 73, 264, 7), (58, 50, 46))
    p.shape("ellipse", (65, 76, 58, 62), IRON)
    p.detail("ellipse", (65, 78, 48, 52), IRON_LIGHT)
    p.detail("ellipse", (58, 82, 28, 24), WHITE)
    p.detail("ellipse", (64, 78, 11, 10), YOLK)
    p.detail("ellipse", (61, 75, 4, 3), (255, 236, 170))
    p.detail("line", ((65, 150), (65, 250)), (96, 84, 76), width=3)


def toque(view, p):
    x = 172 if view == "side" else 180
    p.shape("rrect", (x - 62, 112, x + 62, 162, 10), IVORY, shade=0.92)
    for dx, dy, r in ((-40, 86, 40), (0, 64, 50), (40, 86, 40)):
        p.shape("ellipse", (x + dx, dy, r, r * 0.96), IVORY)
    for dx in (-30, 0, 30):
        p.detail("line", ((x + dx, 118), (x + dx, 156)), (214, 210, 198), width=3)


def apron(view, p):
    if view == "side":
        p.shape("poly", ((136, 56), (156, 56), (172, 232), (142, 232)), IVORY)
        p.detail("line", ((146, 20), (140, 58)), IVORY, width=4)
        return
    p.shape("poly", ((76, 46), (124, 46), (128, 128), (142, 234), (58, 234), (72, 128)), IVORY)
    p.detail("rrect", (80, 158, 120, 188, 6), (226, 222, 210))
    p.detail("line", ((80, 46), (90, 12)), IVORY, width=4)
    p.detail("line", ((120, 46), (110, 12)), IVORY, width=4)
    p.detail("line", ((66, 216), (134, 216)), UNI, ACCENT, width=5)


def apron_ties(view, p):
    p.shape("rrect", (54, 102, 186, 114, 5), IVORY, shade=0.92)
    for dx in (-22, 22):
        p.shape("ellipse", (120 + dx, 104, 20, 13), IVORY)
    p.shape("poly", ((116, 108), (104, 156), (114, 158), (120, 112)), IVORY, shade=0.9)
    p.shape("poly", ((124, 108), (136, 154), (126, 158), (120, 112)), IVORY, shade=0.9)
    p.shape("ellipse", (120, 106, 8, 8), IVORY, shade=0.85)


# --- fox prankster -------------------------------------------------------------------------------------------------

def fox_ears(view, p):
    if view == "side":
        p.shape("poly", ((118, 196), (160, 168), (110, 92)), FUR_DARK, shade=0.85)
        p.shape("poly", ((150, 176), (206, 166), (166, 80)), FUR)
        p.detail("poly", ((162, 170), (194, 164), (170, 104)), FUR_LIGHT)
        return
    for sign in (-1, 1):
        base_in = 180 + sign * 26
        base_out = 180 + sign * 92
        tip = 180 + sign * 92
        p.shape("poly", ((base_in, 176), (base_out, 206), (tip, 84)), FUR)
        p.detail("poly", ((tip, 84), (tip - sign * 18, 112), (tip + sign * 3, 116)), INK)
        if view == "front":
            p.detail("poly", ((base_in + sign * 16, 178), (base_out - sign * 8, 198), (tip, 112)), FUR_LIGHT)


def fox_tail(view, p):
    # Front and side: the tail sweeps out to the screen's left; the back view mirrors it.
    def x(v):
        return 240 - v if view == "back" else v

    p.shape("capsule", ((x(118), 74), (x(84), 112), 20), FUR, shade=0.9)
    p.shape("capsule", ((x(84), 112), (x(44), 96), 30), FUR)
    p.shape("capsule", ((x(44), 96), (x(32), 52), 30), FUR)
    p.shape("ellipse", (x(32), 34, 24, 26), FUR_LIGHT)
    p.detail("line", ((x(70), 100), (x(46), 86)), FUR_DARK, width=4)


SKINS = {
    "cellist": {
        "label": "Demo cellist batter (cello bat, tails, bow tie, notes)",
        "parts": {"bat": cello, "front_deco": cellist_bow_tie, "back_deco": cellist_tails, "head_deco": cellist_notes},
        "views": {"front_deco": ("front", "side"), "back_deco": ("back", "side")},
        "sizes": {"bat": (140, 362)},
        "settings": {"pivots": {f"{v}/bat": [70, 340] for v in VIEWS}, "tips": {f"{v}/bat": [70, 60] for v in VIEWS}},
    },
    "dice": {
        "label": "Demo dice pitcher (die ball, held die in the set only, dotted glove, die crown)",
        "parts": {"ball": die_ball, "prop_r": held_die, "glove": dotted_glove, "head_deco": dice_crown},
        "views": {"ball": ("front",), "prop_r": ("front",)},
        "settings": {"show": {"prop_r": ["front/set", "front/idle"]}},
    },
    "chef": {
        "label": "Demo chef batter (frying-pan bat, toque, apron, explicit stage folder)",
        "parts": {"bat": frying_pan, "head_deco": toque, "front_deco": apron, "back_deco": apron_ties},
        "views": {"front_deco": ("front", "side"), "back_deco": ("back",)},
        "sizes": {"bat": (130, 270)},
        "settings": {"pivots": {f"{v}/bat": [65, 254] for v in VIEWS}, "tips": {f"{v}/bat": [65, 76] for v in VIEWS}},
        "stage": True,
    },
    "fox": {
        "label": "Demo fox prankster (ears, tail)",
        "parts": {"head_deco": fox_ears, "tail": fox_tail},
        "views": {},
    },
}


def main():
    spec = json.loads((ROOT / "data/characters/rig_spec.json").read_text(encoding="utf-8"))
    manifest = {"skins": {}, "players": {
        "test-rook": "demo_cellist", "test-flint-02": "demo_dice", "test-dune": "demo_chef", "test-cinder-01": "demo_fox"}}
    written = 0
    for skin, info in SKINS.items():
        root = OUT / skin
        for part, painter in info["parts"].items():
            size = info.get("sizes", {}).get(part, spec["parts"][part]["canvas"])
            for view in info["views"].get(part, VIEWS):
                p = Part(size, SCALE)
                painter(view, p)
                color, mask = p.render()
                folder = root / view
                folder.mkdir(parents=True, exist_ok=True)
                color.save(folder / f"{part}.png", optimize=True)
                mask.save(folder / f"{part}_mask.png", optimize=True)
                written += 2
        settings = info.get("settings", {})
        (root / "skin.json").write_text(json.dumps(settings, indent=2) + "\n", encoding="utf-8")
        entry = {"root": f"res://tests/fixtures/character_demo/{skin}", "scale": SCALE, "base": "temp_sd",
            "final": False, "label": info["label"]}
        if info.get("stage"):
            entry["stage"] = {"root": f"res://tests/fixtures/character_demo/{skin}/stage", "scale": 0.5}
        manifest["skins"]["demo_" + skin] = entry
    (OUT / "skins.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {written} images and {len(SKINS)} skins to {OUT}")


if __name__ == "__main__":
    main()
