"""Check required PB-001 documents and configuration without dependencies."""

import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
required = ("README.md", "AGENTS.md", "project.godot", "scenes/main/main.tscn")
documents = ("GDD", "TECH_SPEC", "TASKS", "BALANCE", "CHANGELOG", "TEST_PLAN")

for name in (*required, *(f"docs/{name}.md" for name in documents)):
    path = root / name
    if not path.is_file() or not path.read_text(encoding="utf-8").strip():
        raise SystemExit(f"Missing or empty required file: {name}")

for name in ("match", "recruit", "growth", "idle", "tactics", "batting"):
    path = root / "data" / "config" / f"{name}_config.json"
    with path.open(encoding="utf-8") as source:
        config = json.load(source)
    if (
        not isinstance(config, dict)
        or type(config.get("schema_version")) is not int
        or config["schema_version"] != 1
        or not isinstance(config.get("requirements"), dict)
        or not isinstance(config.get("test_defaults"), dict)
        or not isinstance(config.get("undecided"), list)
        or not all(isinstance(item, str) for item in config["undecided"])
    ):
        raise SystemExit(f"Invalid initial config structure: {path.name}")

with (root / "data/config/economy_config.json").open(encoding="utf-8") as source:
    economy = json.load(source)
if economy.get("schema_version") != 1 or not {
    "initial_gold", "match_gold", "recruit_cost", "training_cost"
} <= economy.keys():
    raise SystemExit("Invalid economy config structure")

with (root / "data/config/match_intervention_config.json").open(encoding="utf-8") as source:
    intervention = json.load(source)
if intervention.get("schema_version") != 1 or not isinstance(intervention.get("test_defaults"), dict):
    raise SystemExit("Invalid match intervention config structure")

print("Required files and eight JSON configs passed.")
