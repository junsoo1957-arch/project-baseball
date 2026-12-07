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
ART = [
    *(path.relative_to(ROOT).as_posix() for path in sorted((ROOT / "art/r5").rglob("*.png"))),
    "assets/characters/sd_diamond_runner.svg",
    "assets/ui/club_crest_away.svg",
    *(f"assets/characters/r3/{role}/{pose}.png"
      for role, poses in (
          ("batter", ("ready", "load_candidate", "contact_candidate", "follow_candidate")),
          ("pitcher", ("set", "leg_lift", "follow_candidate", "recover")),
      ) for pose in poses),
    *(f"assets/characters/pb017b/swing_{number:02}.png" for number in range(1, 10)),
    *(f"assets/stadiums/{name}.webp" for name in ("outdoor_sunset", "indoor_dome", "indoor_wide", "lobby_r2")),
    "assets/stadiums/auto_field_r2.svg",
    *(f"assets/ui/arcade/{name}.svg" for name in ("bat", "blue", "cards", "field", "gold", "growth", "home",
                                                 "navy", "pack", "settings", "tactics", "team", "violet")),
]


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
        for resource in ART:
            descriptor = archive.read("assets/" + resource + ".import").decode("utf-8")
            target = match(r'^path="res://([^"]+\.ctex)"$', descriptor)
            if archive.open("assets/" + target).read(4) != b"GST2":
                raise SystemExit(f"Invalid compiled texture: {resource}")
        for role in ("cobalt_batter", "crimson_pitcher"):
            resource = f"assets/characters/motion_lab/{role}.glb"
            descriptor = archive.read("assets/" + resource + ".import").decode("utf-8")
            scene = match(r'^path="res://([^"]+\.scn)"$', descriptor)
            with archive.open("assets/" + scene) as compiled:
                if compiled.read(4) not in (b"RSRC", b"RSCC"):
                    raise SystemExit(f"Invalid compiled character scene: {role}")
        for config in ("data/ui/auto_dome_layout.json", "data/ui/r3_batter_preview.json",
                       "data/ui/r3_pitcher_preview.json", "data/ui/match_presentation.json",
                       "data/config/free_recruit_config.json"):
            packaged = json.loads(archive.read("assets/" + config))
            if packaged != json.loads((ROOT / config).read_text(encoding="utf-8")):
                raise SystemExit(f"Packaged settings differ from checkout: {config}")
        for script in ("scripts/services/free_recruitment", "scripts/ui/match/match_director"):
            if archive.getinfo(f"assets/{script}.gdc").file_size <= 0:
                raise SystemExit(f"Compiled script missing or empty: {script}")
        for script in ("batter_sprite", "batting_field", "diamond_actors", "stadium_art", "arcade_ui", "runner_field", "r3_art_preview", "clubhouse_theme"):
            if archive.getinfo(f"assets/scripts/ui/{script}.gdc").file_size <= 0:
                raise SystemExit(f"Compiled script missing or empty: {script}")
    print(f"Verified {expected['version']} ({expected['version_code']}), {expected['commit']}, {len(ART)} art resources")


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
