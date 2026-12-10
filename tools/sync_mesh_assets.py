"""PB-INTEGRATION-007: copy the approved 2.5D rig assets from the prototypes into the game (assets/characters/mesh).

The prototype folders stay the source (tools/build_anim003_final_parts.py, build_anim004_final_parts.py write
them); this copies only what the game draws, so the Android export never packs part sheets, process reports or
prototype skins:

  batter/rig.json                                 prototypes/anim_003/rig_back.json
  batter/skins/encore_r2/                         atlas.png, atlas_mask.png, skin.json (Encore, final)
  batter/skins/generic/                           the temporary common batter, plus a team mask per part
  pitcher/rig.json                                prototypes/anim_004/rig_pitcher.json
  pitcher/skins/final_*                           the final common pitcher sets, loadouts final_a / final_b, atlas

Generic batter team mask (no drawn mask exists): R = how blue a pixel is (the drawn team colour (34, 66, 140) is
1, white and skin 0), so helmet, sleeves, belt, number and socks take the club colour; skin.team_values tells the
shader the drawn value of that blue (0.549) so it maps to the club colour exactly.

PB-ANIM-005-R1: the game's motion files (batter/swing.json, pitcher/pitch.json, pitcher/signatures/high_kick.json)
are their own source from here on (constrained arms, re-keyed motion, swivel_bake written by
tools/bake_arm_swivels.gd); the prototype motions stay with the prototypes and are no longer copied.

Every PNG gets an "image" importer .import file (mesh_rig.gd load_image() reads the pixels to build its meshes).

  python3 tools/sync_mesh_assets.py           write the game copies
  python3 tools/sync_mesh_assets.py --check   exit 1 if a game copy differs from what this would write
"""
import argparse
import io
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
A3 = ROOT / "prototypes/anim_003"
A4 = ROOT / "prototypes/anim_004"
OUT = ROOT / "assets/characters/mesh"
TEAM_BLUE = np.array([34.0, 66.0, 140.0])
PITCHER_SETS = ["final_body", "final_face_a", "final_face_b", "final_cap_a", "final_glove_a", "final_glove_b",
                "final_a", "final_b"]
IMPORT = '[remap]\n\nimporter="image"\ntype="Image"\n'
# PB-ANIM-005-R1: game files with their own source (not written or flagged extra by this tool).
OWN = {"batter/swing.json", "pitcher/pitch.json", "pitcher/signatures/high_kick.json"}


def text_json(data):
    return (json.dumps(data, ensure_ascii=False, indent=1) + "\n").encode()


def png_bytes(image):
    buffer = io.BytesIO()
    image.save(buffer, format="PNG", optimize=True)
    return buffer.getvalue()


def generic_mask(path):
    rgba = np.array(Image.open(path).convert("RGBA")).astype(np.float64)
    r, b = rgba[..., 0], rgba[..., 2]
    blue = np.clip((b - r) / (TEAM_BLUE[2] - TEAM_BLUE[0]), 0.0, 1.0)
    blue[rgba[..., 3] < 1] = 0.0
    out = np.zeros(rgba.shape, np.uint8)
    out[..., 0] = np.round(blue * 255)
    out[..., 3] = rgba[..., 3].astype(np.uint8)
    return png_bytes(Image.fromarray(out, "RGBA"))


def plan():
    """{game path relative to OUT: bytes}"""
    files = {}

    def copy(src, dst):
        files[dst] = Path(src).read_bytes()

    copy(A3 / "rig_back.json", "batter/rig.json")
    for name in ("atlas.png", "atlas_mask.png", "skin.json"):
        copy(A3 / "skins/encore_r2" / name, f"batter/skins/encore_r2/{name}")
    generic = json.loads((A3 / "skins/generic/skin.json").read_text())
    for part, info in generic["parts"].items():
        texture = info["texture"]
        copy(A3 / "skins/generic" / texture, f"batter/skins/generic/{texture}")
        if part != "cello":
            mask = texture.replace(".png", "_mask.png")
            files[f"batter/skins/generic/{mask}"] = generic_mask(A3 / "skins/generic" / texture)
            info["mask"] = mask
    generic["team_values"] = [round(float(TEAM_BLUE.max()) / 255.0, 3), 1.0]
    generic["_about_integration"] = ("PB-INTEGRATION-007: part masks (R = drawn team blue) and team_values made by "
                                     "tools/sync_mesh_assets.py for the game copy.")
    files["batter/skins/generic/skin.json"] = text_json(generic)

    copy(A4 / "rig_pitcher.json", "pitcher/rig.json")
    for name in ("atlas.png", "atlas_mask.png", "ball.png"):
        copy(A4 / "skins/final_atlas" / name, f"pitcher/skins/final_atlas/{name}")
    for set_name in PITCHER_SETS:
        copy(A4 / "skins" / set_name / "skin.json", f"pitcher/skins/{set_name}/skin.json")
    for rel in list(files):
        if rel.endswith(".png"):
            files[rel + ".import"] = IMPORT.encode()
    return files


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    files = plan()
    stale = []
    for rel, data in sorted(files.items()):
        path = OUT / rel
        if rel.endswith(".import"):
            # Godot fills in uid and paths on import; only the importer must stay "image".
            same = path.exists() and 'importer="image"' in path.read_text()
        else:
            same = path.exists() and path.read_bytes() == data
        if same:
            continue
        stale.append(rel)
        if not args.check:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
    extra = [str(p.relative_to(OUT)) for p in OUT.rglob("*") if p.is_file() and str(p.relative_to(OUT)) not in files
             and str(p.relative_to(OUT)) not in OWN]
    if args.check:
        for rel in stale:
            print("STALE", rel)
        for rel in extra:
            print("EXTRA", rel)
        print(f"MESH_ASSETS files={len(files)} stale={len(stale)} extra={len(extra)}")
        sys.exit(1 if stale or extra else 0)
    print(f"MESH_ASSETS wrote={len(stale)} files={len(files)} extra={extra}")


if __name__ == "__main__":
    main()
