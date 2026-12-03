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

## R3 적용 결과

와이드 돔의 베이스와 정적 수비 위치를 화면 비율에 맞춰 같은 이미지 좌표계에서 그린다. 주자 이동과 득점은 경기 스냅샷의 확정 이벤트를 사용한다. 정적 수비 아이콘은 위치 표시용이며 캐치·송구 애니메이션은 없다. 축약 타자·투수 카드를 구장 위에 나란히 배치하고 조작 영역과 스크롤을 분리했다.

개발자 도구의 **R3 동작 비교**에는 현재 타자 9프레임과 후보 4프레임을 1배속·¼배속으로 표시한다. 각 프레임은 제공 기준점에 맞춰 표시하고 전환 보간을 하지 않는다. 후보 타자의 접촉 자세에서 중심·배트 방향이 크게 바뀌며 발 디딤과 접촉점은 미측정 상태다. 투수는 포즈만 넘겨 표시하며 스트라이드, 오버핸드 릴리스, 검증된 손 좌표 및 연속 자세가 필요하다. 후보 아트는 실전 타격이나 투구 판정에 연결하지 않았다.

다음 후보 제출에는 후방 3/4 타자의 스윙 중간 자세, 투수의 스트라이드·릴리스 자세, 동일한 투구 손·글러브 방향, 측정한 발 앵커·배트 접촉점·투구 손 좌표가 필요하다. 자동 경기용 달리기·수비 자세, 독립 컬러 아이콘, 야외 와이드 구장은 이번 패키지에 없다.
