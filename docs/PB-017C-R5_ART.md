# PB-017C-R5 — UI integration
Base: pb-017c-r4 / 496f91f6ef15bdaa2fee89ed5f56508de09fb0d8. Target pb-017c-r5, 0.0.22-dev, versionCode 23.

## Assets
All PNG in art/r5 are standalone RGBA. Icons 256x256 (original vector-style illustrations); buttons 512x128 (blank, use nine-patch margins ~30 px); cards 320x440 (blank C/B/A, portrait overlay above y=318, stats native); result ribbons 640x180 (blank); logo and lobby hero separate. Hero derived from prior approved art, decorative only, not a live sprite. Existing R4 stadiums and player portraits remain usable. No new animation or audio asset included.

## Implementation
Fetch art-assets-r5; copy art/r5 and this document onto R4-derived development branch. Do not merge main. Read approved reference art-reference-r2 for composition only. Create reusable Godot Theme and responsive scene layouts; not just recoloring old controls. Portrait first, safe margins, no horizontal overflow, full and popup modes. Lobby: use separate logo, hero, existing stadium backdrop, actual gold and club data, two primary match actions, compact icon navigation, reward claim. No fake currency, league, shop, or unavailable feature buttons. Cards: C/B/A actual grade only, existing player portrait, name, position, stats and XP. Recruitment: actual result only, short reveal animation with skip; no extra RNG or spending. Growth: XP progress and stat delta based on real state. Result: actual win/loss/draw, score and earned rewards, no invented MVP if not computed. Preserve existing navigation and accessible labels. All Korean text native, not baked into imagery. Preserve R4 direct/auto gameplay, save schema, economy, fixed signature and package ID. No new permissions. No new audio required.

## Acceptance
Verify original 20 regression/analysis checks; new UI smoke tests, save compatibility and reward idempotence, recruit/growth actions, portrait 720x1280 and narrow/popup layouts. No clipping, no invisible or fake buttons. Capture lobby, roster, recruit, growth, match result at full resolution. Verify signed CI APK later; one local build only if useful. Provide bundle and SHA, no main merge. Animation candidates remain unapproved; do not promote to live gameplay.

## Provenance
Icons, frames, buttons, ribbons and logo generated programmatically for this project. Lobby hero uses prior AI-generated concept artwork with white edge background removed; inspect outline at runtime. No external font binaries distributed. Commercial rights of AI artwork not independently audited.
