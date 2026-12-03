# PB-018A — isolated league ledger candidate
Base: pb-ux-002 / b028182c46f285ae848d3d9d08f6818ca081f208.
Additive files only. No changes to existing engine, UI, profile, economy, signing.

## Contract
`setup(season_id, {club_id: display_name}, cycles)` creates a double round robin per cycle (2–32 clubs; odd clubs have a bye). `next_fixture()` returns the next pending fixture; results must be committed in schedule order. `record_match(fixture_id, AutoMatch)` accepts FINAL only, using actual engine team snapshots. `record_result` is a trusted adapter/test interface, not a security boundary; it checks basic shape and duplicate IDs, not full scorebook reconciliation. `standings()` excludes draws from win percentage; ties use wins then club ID, not final baseball tiebreak rules. Games back uses the usual wins/losses formula and may be negative with unequal games played. `player_records()` aggregates by club/card instance, not original player ID; RA9 is not ERA. `export_data()` and `restore()` support JSON snapshot round trip. The schedule is regenerated during restore. No file persistence or reward issuance is implemented.

## Integration decisions pending
Existing AutoMatch direct intervention is HOME-only. Do not silently make user club away in manual mode; implement side-aware intervention or an explicitly documented temporary auto-only away fixture policy. AI club lineups must be valid and card instance IDs distinct across opposing teams. Existing catalog capacity and AI roster construction require inspection before selecting league size. Suggested initial test league: four clubs, two cycles = 12 games per club; not approved production balance. NPC simulation must use existing AutoMatch, not arbitrary random scores. Save season and existing match reward/profile state in one atomic transaction, with old-save migration and duplicate reward tests. Do not modify profile until integration review. No postseason, promotion, rewards, UI or full schedule runner yet.

## Verification
Godot command (from repository root): `godot --headless --path . -s tests/league_season_test.gd`.
Status: NOT RUN (Godot unavailable in ChatGPT container). Existing regression suite also NOT RUN. Review GDScript parser/type inference and add real AutoMatch integration, malformed snapshot tests, scorebook reconciliation, roster identity tests and persistence failure tests before approval. Synthetic fixtures in test are not full engine scorebooks. No APK build. No main merge. Update TEST_PLAN and CHANGELOG with actual execution results during integration.
