"""Stamp CI build provenance and verify the actual signed Android export."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
INFO = "data/ui/android_build.json"
PACKAGE = "com.junsoo1957arch.projectbaseball"
LOBBY_TEXTURES = re.findall(
    r'type="Texture2D" path="res://([^"]+)"',
    (ROOT / "scenes/lobby/lobby.tscn").read_text(encoding="utf-8"),
)
ART = [*LOBBY_TEXTURES,
    *(path.relative_to(ROOT).as_posix() for path in sorted((ROOT / "art/r5").rglob("*.png"))),
    "assets/characters/sd_diamond_runner.svg",
    "assets/ui/club_crest_away.svg",
    *(f"assets/characters/batter_review/{name}.png" for name in (
        "batter_ready_composite", "batter_contact_composite", "acceleration",
        "followthrough", "finish_left_candidate", "return_candidate",
    )),
    *(f"assets/characters/r3/{role}/{pose}.png"
      for role, poses in (
          ("batter", ("ready", "load_candidate", "contact_candidate", "follow_candidate")),
          ("pitcher", ("set", "leg_lift", "follow_candidate", "recover")),
      ) for pose in poses),
    *(f"assets/characters/pb017b/swing_{number:02}.png" for number in range(1, 10)),
    *(f"assets/stadiums/{name}.webp" for name in ("outdoor_sunset", "indoor_dome", "indoor_wide", "lobby_r2")),
    "assets/stadiums/auto_field_r2.svg",
    *(f"assets/stadiums/v2/{name}.webp" for name in ("direct", "broadcast")),
    *(f"assets/ui/match/{name}.svg" for name in ("back", "mic", "pause", "play")),
    *(f"assets/ui/arcade/{name}.svg" for name in ("bat", "blue", "cards", "field", "gold", "growth", "home",
                                                 "navy", "pack", "settings", "tactics", "team", "violet")),
]

# PB-ART-004-R1 ~ PB-CHAR-ASSET-002 character content (PB-DEV-001: and the debug character lab), listed from the checkout so new skins are covered.
CHARACTER_JSON = sorted(
    path.relative_to(ROOT).as_posix()
    for path in [*(ROOT / "data/characters").glob("*.json"), *(ROOT / "data/audio").glob("*.json"),
                 *(ROOT / "assets/characters/rig").rglob("*.json"), *(ROOT / "assets/characters/mesh").rglob("*.json"),
                 *(ROOT / "assets/characters/v2").glob("*.json")])
CHARACTER_ART = sorted(
    path.relative_to(ROOT).as_posix()
    for folder in ("assets/characters/rig", "assets/characters/fx", "assets/characters/v2")
    for pattern in ("*.png", "*.jpg", "*.webp") for path in (ROOT / folder).rglob(pattern))
# PB-INTEGRATION-007: the 2.5D mesh rig images are imported as Image resources (mesh_rig.gd reads their pixels).
MESH_IMAGES = sorted(path.relative_to(ROOT).as_posix() for path in (ROOT / "assets/characters/mesh").rglob("*.png"))
CHARACTER_SCRIPTS = sorted(
    path.relative_to(ROOT).with_suffix("").as_posix()
    for path in [*(ROOT / "scripts/ui/characters").rglob("*.gd"), *(ROOT / "scripts/ui/match").glob("*.gd"),
                 *(ROOT / "scripts/ui/dev").glob("*.gd"),
                 ROOT / "scripts/ui/sound_events.gd", ROOT / "scripts/ui/batting_screen.gd",
                 ROOT / "scripts/ui/haptic_feedback.gd"])
CHARACTER_SHADERS = sorted(path.relative_to(ROOT).as_posix() for path in (ROOT / "scripts/ui/characters").rglob("*.gdshader"))
# Source art, tools, tests (with the demo skins) and docs stay out of the APK; since PB-INTEGRATION-007 so do the
# 3D motion-lab robots and their lab, which no game screen uses any more.
EXCLUDED = ("art_source/", "tools/", "tests/", "docs/", "prototypes/", "scenes/lab/", "scripts/lab/",
            "assets/characters/motion_lab/", "scenes/batting/diamond_actors", "scripts/ui/diamond_actors")


def match(pattern, source):
    found = re.search(pattern, source, re.MULTILINE)
    if found is None:
        raise SystemExit(f"Missing expected value: {pattern}")
    return found.group(1)


def build_info():
    preset = (ROOT / "export_presets.cfg").read_text()
    version = match(r'^version/name="([^"]+)"$', preset)
    project = match(r'^config/version="([^"]+)"$', (ROOT / "project.godot").read_text())
    if project != version:
        raise SystemExit("Godot and Android preset version names differ")
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    if os.environ.get("GITHUB_SHA", commit) != commit:
        raise SystemExit("Checked out git SHA differs from workflow SHA")
    return {
        "version": version,
        "version_code": int(match(r"^version/code=(\d+)$", preset)),
        "commit": commit,
        "run_id": os.environ.get("GITHUB_RUN_ID", ""),
        "run_number": os.environ.get("GITHUB_RUN_NUMBER", ""),
        "run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT", ""),
    }


def verify(apk, aapt):
    expected = build_info()
    manifest = subprocess.check_output([aapt, "dump", "badging", apk], text=True)
    if (match(r"^package: name='([^']+)'", manifest) != PACKAGE
        or int(match(r"versionCode='(\d+)'", manifest)) != expected["version_code"]
        or match(r"versionName='([^']+)'", manifest) != expected["version"]):
        raise SystemExit("Manifest package or version differs from source")
    with ZipFile(apk) as archive:
        if json.loads(archive.read("assets/" + INFO)) != expected:
            raise SystemExit("Embedded build provenance differs from checkout")
        for resource in sorted(set(ART)):
            descriptor = archive.read("assets/" + resource + ".import").decode("utf-8")
            target = match(r'^path="res://([^"]+\.ctex)"$', descriptor)
            if archive.open("assets/" + target).read(4) != b"GST2":
                raise SystemExit(f"Invalid compiled texture: {resource}")
        for config in ("data/ui/auto_dome_layout.json", "data/ui/r3_batter_preview.json",
                       "data/ui/r3_pitcher_preview.json", "data/ui/match_presentation.json",
                       "data/config/free_recruit_config.json", "data/ui/batted_trajectories.json", "data/ui/ko.json",
                       "data/characters/batter_review_anchors.json", "data/characters/batter_review_candidates.json",
                       "data/config/career_review.json", "data/config/career_growth_review.json",
                       "data/config/career_tournament_review.json", "data/config/career_draft_review.json",
                       "data/config/career_pro_review.json", "data/config/career_season_review.json",
                       "data/ui/career_presentation.json", "data/ui/v2_park.json", "data/ui/stadium_venues.json",
                       "data/config/coach_feedback.json"):
            packaged = json.loads(archive.read("assets/" + config))
            if packaged != json.loads((ROOT / config).read_text(encoding="utf-8")):
                raise SystemExit(f"Packaged settings differ from checkout: {config}")
        for script in ("scripts/services/free_recruitment", "scripts/ui/match/match_director",
                       "scripts/domain/career_growth", "scripts/domain/career_tournament",
                       "scripts/domain/career_draft", "scripts/domain/career_pro", "scripts/domain/career_season",
                       "scripts/services/career_league", "scripts/ui/play_match_screen",
                       "scripts/infrastructure/career_store", "scripts/services/career_setup",
                       "scripts/ui/career_opening", "scripts/ui/career_screen",
                       "scripts/ui/career_style", "scripts/ui/career_story_player", "scripts/ui/growth_report"):
            if archive.getinfo(f"assets/{script}.gdc").file_size <= 0:
                raise SystemExit(f"Compiled script missing or empty: {script}")
        for script in ("batter_sprite", "batting_field", "pitch_view", "batted_trajectory", "stadium_art",
                       "arcade_ui", "runner_field", "r3_art_preview", "clubhouse_theme",
                       "lobby", "lobby_action", "lobby_theme", "lobby_button", "touch_scroll", "ui_action"):
            if archive.getinfo(f"assets/scripts/ui/{script}.gdc").file_size <= 0:
                raise SystemExit(f"Compiled script missing or empty: {script}")
        for scene in ("scenes/lobby/lobby", "scenes/career/career_screen",
                      "scenes/match/play_match_screen", "scenes/batting/batting_screen", "scenes/batting/direct_match"):
            remap = archive.read(f"assets/{scene}.tscn.remap").decode("utf-8")
            compiled = match(r'^path="res://([^"]+\.scn)"$', remap)
            if archive.getinfo("assets/" + compiled).file_size <= 0:
                raise SystemExit(f"Compiled scene missing or empty: {scene}")
        verify_characters(archive, "assets/")
    print(f"Verified {expected['version']} ({expected['version_code']}), {expected['commit']}, {len(set(ART))} art resources, "
          f"{len(CHARACTER_JSON)} character settings, {len(CHARACTER_ART)} character images, "
          f"{len(MESH_IMAGES)} mesh rig images, {len(CHARACTER_SCRIPTS)} character scripts")


def verify_characters(archive, prefix):
    """Character rig settings, compiled art, scripts and shaders are packaged; source art and tools are not."""
    names = set(archive.namelist())
    for config in CHARACTER_JSON:
        if prefix + config not in names:
            raise SystemExit(f"Character settings missing: {config}")
        if json.loads(archive.read(prefix + config)) != json.loads((ROOT / config).read_text(encoding="utf-8")):
            raise SystemExit(f"Packaged character settings differ from checkout: {config}")
    for resource in CHARACTER_ART:
        descriptor = archive.read(prefix + resource + ".import").decode("utf-8")
        target = match(r'^path(?:\.etc2)?="res://([^"]+\.ctex)"$', descriptor)
        if archive.open(prefix + target).read(4) != b"GST2":
            raise SystemExit(f"Invalid compiled character texture: {resource}")
    for resource in MESH_IMAGES:
        descriptor = archive.read(prefix + resource + ".import").decode("utf-8")
        if 'importer="image"' not in descriptor:
            raise SystemExit(f"Mesh rig image not imported as an Image: {resource}")
        target = match(r'^path="res://([^"]+\.image)"$', descriptor)
        if prefix + target not in names or archive.getinfo(prefix + target).file_size <= 0:
            raise SystemExit(f"Mesh rig image missing: {resource}")
    for script in CHARACTER_SCRIPTS:
        if prefix + script + ".gdc" not in names or archive.getinfo(prefix + script + ".gdc").file_size <= 0:
            raise SystemExit(f"Compiled character script missing or empty: {script}")
    for shader in CHARACTER_SHADERS:
        if not any(name.startswith(prefix + shader) for name in names):
            raise SystemExit(f"Character shader missing: {shader}")
    leaked = sorted(name for name in names if name.startswith(prefix) and name[len(prefix):].startswith(EXCLUDED))
    if leaked:
        raise SystemExit(f"Excluded content packaged: {leaked[:5]}")


parser = argparse.ArgumentParser()
parser.add_argument("--apk")
parser.add_argument("--aapt")
args = parser.parse_args()
if args.apk:
    if not args.aapt:
        parser.error("--apk requires --aapt")
    verify(args.apk, args.aapt)
else:
    (ROOT / INFO).write_text(json.dumps(build_info(), indent=2) + "\n", encoding="utf-8")
