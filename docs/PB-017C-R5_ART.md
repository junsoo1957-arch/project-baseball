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

## R5 적용 결과

- 로비는 실제 구단 정보와 골드, 분리된 로고·캐릭터, 두 경기 진입점, 방치 보상 버튼과 기능 아이콘으로 구성한다.
- 선수단은 선택 포지션의 실제 카드 상세와 타순·보유 카드 격자를 표시한다. 포지션 선택, 선수 교체 및 타순 저장은 기존 코드를 사용한다.
- 영입은 기존 저장이 성공한 결과를 실제 등급 프레임으로 공개한다. 한 장은 중앙, 여러 장은 두 열로 표시한다. 건너뛰기에서 카드 및 골드를 다시 변경하지 않는다.
- 성장은 실제 카드·XP 진행률, 기본 능력치와 보너스, 훈련 비용을 표시한다.
- 경기 결과에는 실제 결과별 리본, 원정·홈 점수와 저장된 경험치·골드를 표시한다.

공통 버튼 테마는 제공 텍스처에 30px 나인패치 여백을 적용한다. 한국어 UI는 기존 번역과 글꼴을 사용한다. R4 타격 모션, 경기 판정과 저장 스키마는 유지한다.
