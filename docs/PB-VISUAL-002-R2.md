# PB-VISUAL-002-R2 · 실제 경기 비주얼 완성도 개선

- 기준: PB-VISUAL-002 1단계 로컬 커밋 `f5f3690`
- 로컬 브랜치: `claude/main-lobby-redesign-xm8i05` (로컬 커밋만)
- 하지 않은 것: 원격 푸시, main 병합, 통합 빌드, Android 버전 변경(별도 승인), 전체 캐릭터 양산, 선수 카드·스토리 캐릭터 교체(이번 그래픽 검수 이후)
- 바꾸지 않은 것: 경기 판정·확률 엔진, 성장, 스토리, 저장 데이터와 구조, 구단·선수 ID, 메인 로비, 커리어 화면, 1단계에서 승인된 캐릭터 구조·카메라 구도·모션 캡처·경기장 배치
- 승인 시안 이미지는 비교 기준으로만 썼다. 게임과 저장소에는 넣지 않았다.

## 1. 요청 항목과 변경

| # | 요청 | 변경 |
| --- | --- | --- |
| 1 | 경기장을 화면 전체에 배치하고 HUD를 중첩 | 직접 타격: 경기장 노드를 화면 전체(안전 영역 포함)로 펼치고, 점수판·버튼을 `Overlay`(z 30) 층에 올렸다. 자동 경기: 중계 경기장을 화면 전체로 펼치고 점수판·해설·조작을 그 위에 겹쳤다 |
| 2 | 직접 타격 버튼을 우측 하단 스윙 버튼으로 | 지름 156 px(화면에 따라 96–156 px) 원형 `스윙` 버튼, 네이비 95% 불투명 바탕과 흰 테두리 3 px. 오른쪽 아래 엄지 위치. 문구 `타격` → `스윙` |
| 3 | 점수판·조작 버튼 크기와 배치 | 위쪽 가운데 네이비 유리 점수판(최대 폭 520 px, 직접 / 560 px, 자동), 왼쪽 위 뒤로·오른쪽 위 일시정지 60 px 원형 아이콘 버튼, 보조 조작은 높이 56–60 px 알약 버튼 |
| 4 | 잔디·흙·관중석·하늘 질감과 조명 | 잔디: 큰 얼룩, 잎 반점, 깎은 줄무늬 대비, 약한 광택. 흙: 덩어리·입자·요철. 관중: 채도를 낮춘 옷 색, 빈자리 줄임. 하늘: 분홍·보라 노을 색, 구름 입체 음영. 노출 +0.15 |
| 5 | 헬멧·유니폼 플라스틱 느낌 제거 | 헬멧 거칠기 0.22 → 0.52, 코팅 1.0 → 0.12(무광). 유니폼·바지: 거칠기 0.9, 천 광택(sheen), 능직 무늬 범프와 주름 범프 |
| 6 | 타자 체형과 준비 자세 | 가슴 폭 최대 +8%, 몸통 두께 ×1.1, 팔·소매·다리 굵게. 준비 자세에서 배트를 헬멧 뒤 왼쪽 위로 세우고 손을 조금 올렸다(시안 자세) |
| 7 | 자동 경기도 같은 디자인·중계형 HUD | 같은 유리 점수판·원형 일시정지 버튼·알약 버튼, 상단 `오토 매치` 제목, 하단 마이크 아이콘 해설 띠(상황 한 줄 + 해설 두 줄), 배속 `배속 ×1.0` |

## 2. 구현

### 2.1 HUD (`scripts/ui/match/match_overlay.gd`, 신규)

두 경기 화면이 함께 쓰는 스타일 함수만 담았다(화면 노드는 각 화면이 소유한다).

- `glass()`: 네이비 86% 유리 패널, 흰 18% 테두리, 그림자.
- `round_button()`: 원형 버튼(보통·누름·비활성·포커스). 아이콘 버튼은 아이콘만 보이고 글자는 툴팁과 접근성 이름으로 옮긴다.
- `pill()`: 알약 버튼. `MenuButton`(작전 변경)은 기본이 평면이라 `flat = false`로 바탕을 그린다.
- `inning_caption()`: `▲1회 초` / `▼1회 말`.
- 새 아이콘 4개(`assets/ui/match/back.svg`, `pause.svg`, `play.svg`, `mic.svg`)는 직접 그린 SVG다.

### 2.2 직접 타격 (`scenes/batting/direct_match.tscn`, `scripts/ui/batting_screen.gd`)

- `Play` 아래에 `Field`(화면 전체)와 `Overlay`(위 바·점수판·아래 조작)를 겹쳤다. 고유 노드 이름(`%Swing`, `%Next`, `%Back`, `%Pause`, `%Dashboard` 등)은 그대로라 판정·진행 코드는 바뀌지 않았다.
- `_fit_overlay()`: 화면 크기에 맞춰 점수판 폭과 스윙 버튼 지름(폭 34%·높이 30% 중 작은 값, 96–156 px)을 정한다.
- 구종 배지는 스윙 버튼 위, 결과 배지는 화면 25% 높이.

### 2.3 자동 경기 (`scenes/match/play_match_screen.tscn`, `spectator_view.tscn`, `scripts/ui/play_match_screen.gd`, `spectator_view.gd`)

- `Layout` 아래 `Spectator`(화면 전체 중계)와 `Chrome`(제목·점수판·조작)을 겹쳤다.
- 중계 해설 띠(`Commentary`)와 선수 카드·기록은 `Lower` 묶음으로 화면 아래에 붙고, 조작 버튼 높이만큼 자동으로 올라간다(`set_bottom_inset`).
- 선수 카드는 `경기 기록 펼치기`를 눌렀을 때 기록과 함께 보인다(중계 화면을 가리지 않도록).
- `중계 구장 dusk_v2`의 표시 범위를 `[0.62, 0.86]` → `[0.48, 0.86]`으로 바꿔 720x1280 전체를 채운다.

### 2.4 아트 (`tools/visual2/`)

| 파일 | 변경 |
| --- | --- |
| `ballpark.py` | 잔디·흙 셰이더(얼룩, 잎 반점, 흙 덩어리, 입자, 요철 범프, 약한 광택), 관중 옷 색·밀도, 구름 입체 음영 |
| `visual2.json` | 하늘 색(천정 `#2c4a9e` → 지평선 `#ffa774`), 구름 색·양, 노출 0.15 |
| `character.py` | `_principled`에 `coat_roughness`, `cloth`(능직·주름 범프) 매개변수. 헬멧·유니폼·바지·언더셔츠·벨트·배트 재질, 몸통·팔·다리 굵기 |
| `poses.py` | `STANCE_BAT`, `STANCE_GRIP_LIFT`: 준비 자세의 배트 방향과 손 높이 |
| `render_frames.py` | `--times`(미리보기용 특정 시각만 렌더) |
| `venue_v2.json` | 중계 표시 범위 |

다시 렌더링한 것: 구장 배경 2장(64 샘플), 직접 타격 타자 57프레임, 직접 타격 투수 75프레임, 중계 인물 전체. `tools/visual2/export_game.py`로 `assets/characters/v2/`, `data/ui/v2_park.json`, `data/ui/stadium_venues.json`의 `dusk_v2`를 다시 썼다. VRAM 압축 설정(`compress/mode=2`)은 유지했다.

## 3. 승인 시안·1단계와 비교

비교 이미지는 `docs/pb-visual-002-r2/`에 있다. 수정 전은 1단계 `f5f3690` 캡처(같은 도구·시드 11), 승인 시안은 원본 시트에서 해당 칸만 잘라 비교 열에만 넣었다.

| 파일 | 내용 |
| --- | --- |
| `01_direct_prepare.jpg` | 직접 타격 대기: 승인 시안 / 1단계 / R2 |
| `02_direct_flight_contact.jpg` | 직접 타격 투구 비행·타격 순간, 1단계와 R2 |
| `03_auto_pitch.jpg` | 자동 경기 투구: 승인 시안 / 1단계 / R2 |
| `04_auto_moments.jpg` | 자동 경기 안타·득점 장면 |
| `05_direct_phone_fold.jpg` | 직접 타격 360x800 휴대폰, 1068x1280 폴드 펼침 |
| `06_auto_fold.jpg` | 자동 경기 720x1840 폴드 접힘, 1068x1280 폴드 펼침 |
| `07_direct_swings.jpg` | 실제 경기 녹화 중 스윙 장면(아웃 타격·팔로스루·안타 타격), 1단계와 R2 |
| `08_material_closeup.jpg` | 헬멧·유니폼 재질 확대: 승인 시안 / 1단계 / R2 |
| `09_park_texture.jpg` | 직접 타격 배경 원본 확대: 하늘·관중석, 잔디·흙 |

시안에 가까워진 점

- 화면 구성: 두 화면 모두 경기장이 화면 전체이고 HUD가 위에 떠 있다. 직접 타격은 타자가 화면 높이의 약 70%를 차지해 시안과 같은 크기가 되었고(1단계 약 50%), 오른쪽 아래 원형 `스윙` 버튼, 위쪽 가운데 점수판, 왼쪽·오른쪽 위 원형 뒤로·일시정지 버튼이 시안 위치다.
- 자동 경기: `오토 매치` 제목과 원형 일시정지, 유리 점수판, 마이크 아이콘 해설 띠, 하단 알약 버튼이 시안의 중계 화면 구성이다.
- 재질: 헬멧 반사가 넓고 부드러운 무광으로 바뀌었고, 유니폼과 바지에 천 주름과 결이 보인다.
- 구장: 잔디에 깎은 줄무늬와 얼룩, 흙에 입자와 요철이 생겼다. 하늘은 분홍·보라 노을과 입체 구름, 관중석은 채도를 낮춰 경기장이 먼저 보인다.
- 타자: 몸통·팔·다리가 굵어져 시안의 단단한 SD 체형에 가까워졌고, 준비 자세에서 배트가 헬멧 뒤쪽 왼쪽 위로 선다.

아직 다른 점(검수 의견 요청)

- 시안의 헬멧은 네이비, 이번 화면은 구단색(예: 실버 리지 주황)으로 칠한다. 구단색 규칙은 1단계 승인 사항이라 바꾸지 않았다.
- 시안의 배트는 헬멧 뒤로 지나가고, 이번 준비 자세는 배트가 얼굴 앞쪽을 지나 헬멧 위로 올라간다. 손 위치를 더 뒤로 옮기려면 모션 캡처 스윙 시작 구간과 함께 다시 맞춰야 한다.
- 시안 점수판의 `PB 3 ▲5회초 1 WS` 한 줄형과 달리 PB-UI-008 점수판 내용(구단 문장, 점수, 이닝, B·S·O, 미니 다이아몬드, 타자·투수 이름)을 그대로 유리 패널에 넣었다.
- 자동 경기 배속은 시안의 `×1.0 / ×2.0 / ×4.0` 세 칩이 아니라 한 버튼을 누를 때마다 바뀐다(`smoke_test`, `presentation_test`가 이 동작을 검사).
- 폴드 접힘(720x1840)처럼 아주 긴 화면은 중계 구장이 폭에 맞춰져 아래쪽 일부가 남색 배경이다. 높이까지 채우면 좌·우익수가 화면 밖으로 잘린다.
- 타격 직후 `정타`·`안타` 글자가 결과 배지 바로 위에 나타나 팔로스루 중인 헬멧에 일부 가려진다(판정 후 연출, 조작 영향 없음).

정상 속도 영상(720x1280, 30fps, 임시 `override.cfg` + `--fixed-fps 30 --write-movie`로 실제 게임 진행을 기록, 배속 없음)

| 파일 | 내용 |
| --- | --- |
| `after_direct.mp4` | R2 직접 타격 3타석(28.6초) |
| `after_auto.mp4` | R2 자동 경기 1배속 40초(시드 11) |
| `side_direct.mp4`, `side_auto.mp4` | 1단계(왼쪽)·R2(오른쪽) 나란히 |

## 4. 성능

`tools/visual2/measure_screens.gd`로 실제 메인 씬을 720x1280 창에서 로비 → 자동 경기 → 직접 타격 순서로 열고 화면마다 300프레임을 측정했다. 1단계(`f5f3690` 작업 트리, 새로 가져오기)와 R2를 번갈아 두 번씩 실행해 평균을 냈다. 클라우드 컨테이너의 소프트웨어 OpenGL(xvfb)이라 프레임 시간은 상대 비교용이며 휴대폰 수치가 아니다. 바뀌지 않은 로비가 실행마다 19.1–21.9 ms로 흔들려, 차이 약 10% 이내는 측정 오차 범위다.

| 화면 | 프레임 평균 / p95 (ms) 1단계 → R2 | 드로 콜 | 프리미티브 | 텍스처 MB(누적) |
| --- | --- | --- | --- | --- |
| 로비(변경 없음) | 21.81 / 26.30 → 20.21 / 24.74 | 71 → 71 | 4376 → 4376 | 55.8 → 55.9 |
| 자동 경기 | 22.08 / 27.93 → 25.24 / 30.99 | 84.7 → 77.6 | 3047 → 4933 | 87.7 → 87.5 |
| 직접 타격 | 16.07 / 19.87 → 18.04 / 22.11 | 45.1 → 43.2 | 1438 → 2937 | 150.2 → 150.1 (R2 기록 기준) |

- 경기장이 화면 전체를 채워 그리는 화소가 늘었고(직접 타격 경기장 영역 약 45% → 100%), 둥근 버튼·유리 패널·그림자가 프리미티브를 늘렸다. 드로 콜은 줄었다. 소프트웨어 렌더러는 화소 수에 민감해 자동 경기 +3.2 ms, 직접 타격 +2.0 ms였다. 휴대폰 GPU 수치는 통합 빌드에서 확인해야 한다.
- 텍스처 메모리는 1단계 기록(직접 타격 150.2 MB)과 같다. 프레임 수와 아틀라스 크기가 같고 VRAM 압축 설정(`compress/mode=2`)을 유지했다. 1단계 작업 트리를 새로 가져온 측정에서는 직접 타격이 170–174 MB로 나와, 표의 1단계 값은 1단계 문서의 측정값(같은 도구)을 썼다.

## 5. 검증

2026-12-16 UTC · Godot 4.7.2.stable.official.ed1daf0bf, 클라우드 Linux 컨테이너, xvfb + OpenGL3. Blender는 PyPI `bpy`(개발 도구 전용). 기준 `f5f3690`.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py` 및 `tests/*_test.gd` 전체(각각 `--check-only` 후 `godot --headless --path . --script res://tests/<name>.gd`), 최종 아트 반영 후 | PASS · 82개 통과, 0개 실패, check-only 실패 0건 |
| 같은 전체 회귀, 타자·투수·구장만 새 아트였을 때(중계 인물은 1단계) | PASS · 82개 통과, 0개 실패 |
| `presentation_test` 개발 중 실패와 수정 | 자동 경기 "Active card clipped in auto layout" 3건: 선수 카드를 기록 펼침 때만 보이도록 바꿨기 때문. 기록을 펼친 상태에서 카드가 보이고 화면 안에 들어오는지 검사하도록 바꿨다. 직접 타격 화면 비율 검사는 경기장이 화면 높이 99% 이상·폭 전체, 스윙 버튼이 정사각형이고 오른쪽 25%·아래 20% 안에 있는지로 바꿨다 |
| `visual_002_test`(구장 좌표·존 단위·타자 발·투수 발·임팩트 스위트 스폿·6개 창), `direct_batter_test`, `gameplay_004_test`, `pitch_005_test`, `pitch_motion_test`, `full_body_visibility_test`, `match_presentation_test`, `match_intervention_test`, `batting_test`, `smoke_test`, `pb_ui_007_test`, `pb_ui_008_test`, `save_compat_test` | PASS · 전체 회귀에 포함. 새 프레임에서도 임팩트 위치·릴리스 동기화·전신 화면 안 조건 유지 |
| 캡처: `xvfb-run -a -s "-screen 0 1440x2560x24" godot --path . --rendering-driver opengl3 --script res://tests/match_capture.gd -- --capture-dir=<dir> --prefix=r2 --seed=11` | PASS · 19장(자동 13, 직접 6). 개발 중 캡처에서 자동 경기 일시정지 버튼 늘어남, 기록 토글 글자 잘림, `작전 변경`(MenuButton 평면 기본값) 바탕 없음, 스윙 버튼이 흐림을 찾아 고쳤다 |
| 영상: 임시 `override.cfg`(720x1280, 녹화 후 삭제·커밋 안 함) + `godot --rendering-driver opengl3 --fixed-fps 30 --write-movie <file>.avi --script res://tests/direct_batting_capture.gd -- --appearances=3`, `tests/match_capture.gd -- --clip=40 --speed=1 --seed=11`, ffmpeg `libx264 -crf 22 -pix_fmt yuv420p` | PASS · 28.6초·40.1초 정상 속도, 1단계와 나란히 비교 2개 |
| 렌더: `tools/visual2/render_plates.py --samples 64`, `render_frames.py --only batter --samples 20 --scale 0.5`, `--only pitcher --scale 0.7`, `--only broadcast --fps 15`, `export_game.py`, `godot --headless --path . --import` | PASS · 13:58–15:54 UTC(약 2시간). 타자 57, 투수 75, 중계 수비수 73·투수 84·타자 51·포수 38·심판 30·주자 31프레임. `data/ui/v2_park.json` 변화 없음(같은 카메라). `stadium_venues.json`은 `visible`과 체형 변화로 `batter_box` 좌표 0.006 이동 |
| 성능: `xvfb-run ... godot --path . --rendering-driver opengl3 --script res://tools/visual2/measure_screens.gd -- --out=<json>`(1단계 작업 트리와 번갈아 2회) | PASS · 4장 표 |
| `git diff --check`, `f5f3690` 대비 보호 경로 차이 | PASS · 공백 오류 없음. `scripts/ui/lobby.gd lobby_button.gd lobby_action.gd lobby_theme.gd scenes/lobby scripts/ui/career_screen.gd career_style.gd league_art.gd scripts/domain scripts/services scripts/infrastructure project.godot export_presets.cfg data/characters` 차이 0줄. `data/`는 `ko.json`의 `SWING` 문구 1줄, `stadium_venues.json`의 `dusk_v2` 2줄만 바뀜 |
| 실제 Android 기기(일반 휴대폰, 갤럭시 폴드 접힘·펼침, 분할 화면), 기기 GPU 프레임 시간, 안전 영역(노치) 실기 확인 | NOT RUN · 통합 빌드 단계(별도 승인) |
| Android 내보내기·서명, APK 리소스 검사, Android CI 테스트 목록 | NOT RUN · 통합 빌드 범위(별도 승인) |

## 6. 제한과 남은 일

- 전체 캐릭터 양산, 선수 카드·스토리 캐릭터 교체는 이번 그래픽 검수 이후 진행한다(요청서).
- 실제 Android 기기에서 확인하지 않았다. 화면 크기는 창 크기로만 확인했다. HUD가 경기장 위에 겹치므로 노치·제스처 영역은 기존 `main.gd` 안전 영역 여백을 따른다.
- 3절 "아직 다른 점"의 항목(헬멧 색, 배트 위치, 점수판 한 줄형, 배속 칩, 긴 화면 아래 여백, 판정 글자 가림)은 검수 의견에 따라 다음 단계에서 고친다.
- 성능은 소프트웨어 렌더러 기준으로 자동 경기 약 +14%, 직접 타격 약 +12%다. 휴대폰 GPU에서는 화소 처리 비용 비율이 달라 통합 빌드 때 확인해야 한다.
- 다시 렌더링에는 CPU로 약 2시간이 걸린다(`tools/visual2`, Blender `bpy`). 카메라·구장·재질을 바꾸면 다시 렌더링해야 한다.
- 원격 푸시, main 병합, 통합 빌드, Android 버전 변경은 하지 않았다(별도 승인).
