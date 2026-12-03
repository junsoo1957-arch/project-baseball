# PB-017C-R3 — candidate art integration

Base: `18481d09131d6e1f8bd5f315e4178cc21251911e` (`pb-017c-r2`). Work on `pb-017c-r3`, version 0.0.20-dev / Android code 21 (verify unused). Do not merge main.

## Assets and limits
- `art/r3/batter`: four 512×512 RGBA candidate poses extracted from Gemini images 7576, 7578, 7580, 7581. The contact pose had a baked ball/spark; approximate masking removed it, but inspect edges and remnants. The camera and body rotation are imperfect. Nominal anchor is not a measured foot pivot. No interpolation, motion validation or event coordinates are certified.
- `art/r3/pitcher`: four candidate poses from 7588 (cells 1, 2, 5, 6). Cells 3/4 were rejected (missing glove/wrong hand). Stride and overhand release are missing. Do not use a fake release or replace a working pitcher with an incomplete animation. Preview only until corrected. Check grip/handedness.
- `art/r3/stadiums`: existing PB-017B outdoor_sunset and indoor_wide art. Wide dome is a candidate for auto view; confirm base mapping/visibility before using, do not use batting camera for auto. No new outdoor overhead background provided.
- `art/r3/reference`: visual references, not runtime textures; do not paste entire reference board into UI. New colored icon assets and defensive/run sprites are not supplied. Existing assets may be reused, or request missing art. No fake feature buttons.
- Source images generated with Gemini or ChatGPT during this project. Track provenance in existing asset documentation. This package does not establish third-party rights clearance.

## Integration priorities
1. Fix portrait safe areas, scroll/overlap and card clipping. Test full-screen 720×1280 and narrower/taller viewports; retain popup compatibility.
2. Improve auto match using suitable existing stadium art (wide dome if anchors are valid), data-driven base and fielder placement, clear compact scoreboard, player card not obscured by controls. Use existing validated sprites where appropriate; don't fabricate an animated defensive play disconnected from the engine. Ensure runner occupancy and score match actual state at all speeds. Preserve next plate appearance, pause, speed and instant finish.
3. Improve lobby layout and hierarchy using approved R2 design in `docs/design-references` (from existing art-reference-r2 branch if needed). Existing working functions only. Reuse independent icons; report missing assets rather than pretending reference sheets are ready.
4. Add a development-only comparison of new batter poses and current sprites. Validate alignment and visually check normal/slow motion. Do not enable candidate pitcher in normal play. No artificial crossfade to hide broken poses. Keep the R1 flight and contact logic. Determine measured contact/release anchors only from approved art. Do not regress direct batting behavior.
5. Preserve save format, IDs, balance, fixed signing, package ID and CI checks. Compare regression suite to R1 (20 reported) and R2 (17 reported); explain missing/renamed tests. Run targeted tests and one integration build; report unresolved issues. Supply commit SHA, bundle and screenshots/video. Main remains unchanged.

Do not claim visual approval based on automated tests. This pack is intentionally partial so UI/auto improvements can proceed without waiting for final motion art.
