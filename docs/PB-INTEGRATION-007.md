# PB-INTEGRATION-007 Build 27 신규 2.5D 타격·투구 시스템 통합

2026-12-09 · 로컬 브랜치 `pb-integration-007`, 기준 `f573533`(PB-ANIM-004-R1). Build 26은 `422b6d05`.

PB-ANIM-003-R2(앙코르 최종 리그 `d8b50c5`)와 PB-ANIM-004-R1(공통 투수 최종 리그 `f573533`)의 시각 검수가 조건부 승인됐다(사용자, 2026-12-09). 추가 원화 없이 두 리그를 실제 직접 타격·연습 화면에 넣었다. 3D 로봇 투수는 2.5D 공통 투수로 바꿨다. 결과별 햅틱을 게임에 연결하고, versionCode 27 빌드로 준비했다.

바꾸지 않은 것:
- 판정 엔진, 확률, 투구 준비 시간, 타이밍 창, 입력 처리, 다음 투구 대기 시간
- 자동 경기 진행·속도·결과
- 저장 구조(`schema_version` 1), 선수 카드·구단·리그 기록·보상
- 패키지 ID `com.junsoo1957arch.projectbaseball`, 고정 서명 단계, ARM64
- 자동 경기 중계 무대(2D 리그 클립)와 근접 포수
- 세계관·스토리·육성·드래프트·FA(범위 밖)

## 1. 결과 요약

| 요구사항 | 결과 |
| --- | --- |
| 1. 앙코르 최종 2.5D 타격 리그 | 앙코르 카드(`test-cinder-01` 등 스테이지 스킨 `encore`) → `encore_r2` 아틀라스. 직접 타격·연습·체험 메뉴 |
| 2. 일반 타자 공통 애니메이션 | 그 밖의 모든 타자는 공통 타자 외형 `generic`(임시 절차 생성 외형, 4절)과 같은 스윙 `swing.json` |
| 3. 3D 로봇 투수 교체 | `diamond_actors`(SubViewport 3D) 제거 → `MeshPitcher`(2.5D 공통 투수, 외형 A/B). 3D 랩 자료는 APK에서 뺐다 |
| 4. 투구 애니메이션 ↔ 경기 진행 | 판정 시계에서 투구 시각을 계산한다. 준비 시간 끝 = 릴리스 키. 리드인 와인드업, 팔로스루, 세트 복귀 |
| 5. 릴리스 위치 ↔ 궤적 | 비행 공의 시작점 = 릴리스 순간 쥔 손의 공 위치, 시작 크기 = 손 공 크기. 공은 언제나 하나(2.2절) |
| 6. 입력 타이밍·판정 유지 | 직접 타격 판정 다이제스트 5종이 Build 26과 같다(6.1절) |
| 7. 연습·실전 | 연습은 고른 투수, 실전은 수비 로스터의 P. 두 화면 모두 같은 필드 코드 |
| 8. 체험·검수 모드 | `투구·타격 반복`: 타자는 새 타자 리그, 투수를 고르면 그 투수의 외형·시그니처 동작 |
| 9. 구단 색·외형 | 투수 = 수비 구단 색, 타자 = 공격 구단 색(팀 마스크 셰이더). 투수 외형은 선수 ID로 고정. 시그니처 투수 3명은 `high_kick` |
| 10~12. 햅틱 | 결과별 진동, 설정 OFF면 0, 직접·연습 ON, 자동 경기 OFF, 같은 투구 1회(3절) |
| 13. 모바일 성능 | 5절 |
| 14~15. Build 26 저장 호환 | `tests/build26_save_test.gd` PASS(6.2절) |

## 2. 경기 화면 통합

### 2.1 구조

| 파일 | 역할 |
| --- | --- |
| `scripts/ui/characters/mesh/mesh_rig.gd` | 2.5D 메시 리그(프로토타입에서 이동). 이미지 픽셀로 Polygon2D 메시를 만든다. 아틀라스는 정적 캐시로 공유 |
| `scripts/ui/characters/mesh/swing_driver.gd`, `pitch_driver.gd` | 동작 드라이버. 게임에서는 `continuous`(시간이 뒤로 가도 2차 동작이 끊기지 않음) |
| `scripts/ui/characters/mesh/team_mask.gdshader` | 구단 색 마스크(R 주색, G 보조색) |
| `scripts/ui/characters/mesh/mesh_cast.gd` | 선수 원본 ID → 타자 외형, 투수 외형·동작. `data/characters/mesh_characters.json`을 읽는다 |
| `scripts/ui/characters/mesh_pitcher.gd` | 직접 타격 투수. 판정 시계 → 동작 시간, 릴리스 점·크기, 손 공 |
| `scripts/ui/characters/direct_batter.gd` | 직접 타격 타자. 메시 리그로 다시 썼다 |
| `assets/characters/mesh/` | 리그·동작 JSON, 아틀라스·마스크·부품 PNG(가져오기 `image`) |
| `tools/sync_mesh_assets.py` | 프로토타입 원본 → 게임 사본 복사·`--check` |

프로토타입(`prototypes/anim_003`, `anim_004`)의 리그·드라이버·햅틱 스크립트는 게임 파일을 상속하는 얇은 래퍼가 됐다. 프로토타입 검수 화면과 테스트는 그대로 돈다.

### 2.2 투구 시계와 공

- 판정 엔진은 그대로 준비 시간(0.65초) 뒤 공을 던진다. 필드는 `since_release = elapsed − 준비 시간`으로 투수 동작 시간을 정한다.
  - 릴리스 전: `windup_time(남은 시간, 와인드업 구간)`. 구간이 리그의 세트 끝 → 릴리스(공통 0.72초, `high_kick` 0.88초)보다 길면 세트를 유지하고 실제 속도로 던진다. 짧으면 앞부분만 가속한다(`release − (x + a·x²)`). 릴리스 순간은 항상 판정의 릴리스와 같다.
  - 릴리스 뒤: `follow_time` = 릴리스 + 실제 경과. 릴리스 뒤의 유지 키는 건너뛰어 1.04초 뒤 세트로 돌아온다.
  - 다음 투구가 예정돼 있으면(`next_pitch_in`) 세트로 돌아온 뒤, 릴리스까지 준비 시간 + 0.45초 이내일 때 와인드업을 미리 시작한다(PB-ANIM-001 규칙 그대로).
- 공
  - 핸드 브레이크 전: 글러브 안(`ball_states` glove, 그리지 않음).
  - 핸드 브레이크 → 릴리스: 쥔 손 그림이 공을 그린다(`ball_in_hand`).
  - 릴리스부터: 편 손으로 바뀌고 필드가 비행 공을 그린다. 시작점은 `release_point()`(손 공 위치), 반지름은 `release_radius()`에서 홈플레이트 크기로 커진다.
  - `pitch_motion_test`가 1/60초 간격으로 손 공과 비행 공이 동시에 보이지 않는지, 릴리스 프레임에서 손 공 → 비행 공의 거리가 키의 1.2% 미만인지 확인한다.
- 판정 시계는 읽기만 한다. 필드는 결과를 바꾸지 않는다.

### 2.3 타자

- 스윙 클립(`swing.json`: load 0.8, launch 1.12, contact 1.165, finish 1.37)을 판정 시계에 맞춘다.
  - 대기: 스탠스 ↔ 왜글(0~0.46초) 왕복
  - 준비: 투수 팔이 핸드 브레이크 → 릴리스로 가는 비율만큼 load까지
  - 스트라이드: 공이 홈에 오기 0.45초 전부터 load → launch
  - 입력: 재생 0 = 컨택 자세. 이후 실제 속도로 팔로스루·회복
  - 헛스윙: 입력 자세에서 컨택 자세까지 0.095초 블렌드
  - 홈런: 피니시 유지 키에서 세리머니 동안 멈춘다
  - 지켜보기: 대기 자세로 되돌아간다
  - 다음 투구가 스윙 중에 시작되면 2.5배 속도로 끝까지 재생한 뒤 대기로 간다
- 컨택 위치: 배트 스위트 스폿을 판정 컨택 지점에 놓는다. 손잡이를 축으로 배트 각도·길이(0.8~1.25배)를 맞추고, 남는 거리는 발을 기준으로 상체를 기울인다(키의 14% 이내). 그래도 남으면 몸을 옮긴다.
- 이펙트(스트리크, 컨택 플래시, 스킨 전용 효과)와 홈런 컷인은 PB-CHAR-ASSET-002 그대로다.

### 2.4 연속성

결과 표시 뒤 화면이 다음 투구를 기다리며 필드 렌더를 멈출 수 있다. 이때 필드가 스스로 시간을 진행해 팔로스루와 스윙을 끝까지 재생한다(`_rendered`). 판정 시계는 건드리지 않는다.

## 3. 햅틱

- 모듈 `scripts/ui/haptic_feedback.gd`(PB-ANIM-003-R1 프로토타입을 게임으로 이동), 값 `data/ui/haptic_feedback.json`
- 결과별 진동: 헛스윙 0, 파울 15ms, 안타 25ms, 퍼펙트 40ms, 홈런 60ms, 시그니처 30·45·30·45·50ms 패턴(펄스 3회)
- 제한: 펄스 뒤 40ms 간격, 1초에 최대 6펄스, 펄스 최대 120ms, 같은 이벤트 ID(투구) 1회
- 조건
  - 설정 화면의 진동 OFF → 0(기존 `presentation.cfg`의 `vibration` 값 그대로 사용)
  - 화면 문맥: 직접 타격·연습 ON, 자동 경기 OFF
  - Android·iOS에서만 모터를 부른다. 데스크톱·테스트는 기록만 한다
- 연결
  - `batting_effect.gd`: 컨택 결과 → `Presentation.haptic(결과, 문맥, "pitch-<시작 시각>")`. 시그니처 연출(퍼펙트·홈런)은 시그니처 패턴
  - `spectator_view.gd`: 자동 경기 홈런·끝내기 배너의 진동 호출을 `haptic("homerun", "auto", …)`로 바꿨다. 자동 경기 문맥은 OFF라 진동하지 않는다
  - 리그 시즌 종료·영입 연출의 기존 진동(`vibrate`)은 그대로다. 설정 OFF를 따른다
- 판정·입력과 무관하다. 결과가 정해진 뒤에만 부른다.

## 4. 외형·구단 색

| 대상 | 규칙 |
| --- | --- |
| 앙코르 | 스테이지 스킨 `encore`(`character_skins.json`) → `encore_r2`. 승인된 R2 외형 그대로 |
| 그 밖의 타자 | `generic`: PB-ANIM-003-POC의 절차 생성 임시 외형(`tools/build_anim003_parts.py`). 승인된 일반 타자 원화가 없어 그대로 썼고, 구단 색 마스크만 더했다 |
| 투수 | 외형 `final_a`(얼굴 A·글러브 A)·`final_b`(얼굴 B·글러브 B) 중 선수 원본 ID 해시로 고른다. 같은 투수는 늘 같은 외형 |
| 시그니처 투수 | `signature-frost-ace`·`signature-thunder-volt`·`signature-dark-raven` → `high_kick` 동작(PB-ANIM-004 시그니처 예시) |
| 구단 색 | 실전: 공격 구단 → 타자, 수비 구단 → 투수·포수. 연습: 내 구단 → 타자, 연습 상대 → 투수 |

선수 원본 ID로만 고른다. 카드 인스턴스 ID는 쓰지 않는다.

## 5. 성능

- 통합 중 `live_batting_motion_test`: 화면 갱신 중앙값 1,537µs, p95 2,841µs. `direct_batter_test`: 타자 갱신 중앙값 약 1.5~2.7ms, 컨택 중심 오차 0px.
- Build 26 대비(PB-INTEGRATION-007-FINAL, 2026-12-09): `xvfb-run godot --rendering-driver opengl3 --script res://tests/direct_batting_capture.gd -- --size=720x1280 --perf --appearances=4 --offsets=-0.12,0,take,0.04,-0.03,0.09,0.01 [--player-skin=test-cinder-01:encore]`, 트리마다 2회, 591프레임. 소프트웨어 렌더링(xvfb) 수치라 실기기 값이 아니다.

| 구성 | 프레임 중앙값 | p95 | 최대 텍스처 메모리 | 최대 정적 메모리 | 노드 |
| --- | --- | --- | --- | --- | --- |
| Build 26 일반 타자 | 18.69~19.55ms | 24.95~25.72ms | 83.5MB | 69.9MB | 1,110 |
| Build 27 일반 타자 | 14.82~17.41ms | 20.62~22.45ms | 102.6MB | 84.6MB | 1,110 |
| Build 26 앙코르 | 16.97~17.82ms | 22.03~23.39ms | 90.7MB | 72.5MB | 1,110 |
| Build 27 앙코르 | 16.20~18.24ms | 22.54~22.78ms | 141.8MB | 111.2MB | 1,120 |

- 프레임 시간은 같거나 짧다(3D 투수 SubViewport 제거).
- 메모리는 늘었다. 앙코르 타석에서 텍스처 +51.1MB, 정적 +38.7MB다. 원인은 앙코르 2048×1536 아틀라스·마스크와 투수 2048×768 아틀라스·마스크 텍스처, 그리고 메시를 만들려고 읽어 둔 원본 이미지 캐시(`MeshRig._images`)다. 오류가 아니라서 이번에는 고치지 않았다(9절).
- 실기기 프레임 시간·메모리·발열: NOT RUN

## 6. 검증

### 6.1 판정·입력·자동 경기 회귀

| 검사 | Build 26 | Build 27 |
| --- | --- | --- |
| c1 오프셋 7종 6타석 | 9fb12c1578a5621b | 9fb12c1578a5621b |
| c1 앙코르 | 9fb12c1578a5621b | 9fb12c1578a5621b |
| c2 시드 12 | 43a7b733734c8f4e | 43a7b733734c8f4e |
| c3 시드 12 | 3d91665ad459976d | 3d91665ad459976d |
| c4 홈런 탐색 | 31186dbe2f8b0d43 | 31186dbe2f8b0d43 |

자동 경기(최종 커밋 `e13459e`, `match_timing.gd --speed=<1|4> --seeds=11,12,13`, Build 26과 점수·타석·다이제스트·평균 시간 같음): timing1 exit=0 seed=11 speed=1x pa=80 score=7:1 seconds=79.3 digest=1bbc33c45bb047c4 seed=12 speed=1x pa=69 score=5:0 seconds=65.7 digest=38b05bd41970ea83 seed=13 speed=1x pa=65 score=1:5 seconds=63.8 digest=73fb08dd2e7a4781 average_seconds=69.6  timing4 exit=0 seed=11 speed=4x pa=80 score=7:1 seconds=14.2 digest=1bbc33c45bb047c4 seed=12 speed=4x pa=69 score=5:0 seconds=12.4 digest=38b05bd41970ea83 seed=13 speed=4x pa=65 score=1:5 seconds=11.6 digest=73fb08dd2e7a4781 average_seconds=12.7

### 6.2 Build 26 저장 호환

- 고정 자료: `tests/fixtures/build26/`(`profile.json`, `profile.backup.json`, `presentation.cfg`, `expected.json`)
  - Build 26 커밋 `422b6d05`의 작업 트리에서 `tests/build26_save_fixture.gd`를 실행해 만들었다(고정 시계 1,800,000,000, 고정 시드).
  - 내용: 최초·일일 무료 팩, 영입 1회, 카드 훈련(레벨 2·XP 90), 경기 3회(1승 1패 1무), 기본 전술 `power`, 리그 1시즌 진행·정산(2위, 1,200 GOLD, 장비 8개), 오프라인 3시간 보상 수령, 진동 OFF 설정
- `tests/build26_save_test.gd`(Build 27 코드로 실행)
  - 열기: 구단 ID, GOLD 2,485, 카드 16장(인스턴스 ID·원본 ID·레벨·XP), 전술, 경기 기록, 리그 보상 영수증, 장비 8개, 리그 이력
  - 중복 보상 없음: 정산된 시즌을 다시 저장, 오프라인 보상 다시 수령 → GOLD 불변
  - Build 27로 저장 → 다시 열기 → 같은 값
  - 기본 파일 손상 → Build 26 백업으로 복구(구단·카드 유지)
  - 설정: Build 26의 `presentation.cfg`를 읽어 진동 OFF → 햅틱 0. 진동 ON이면 직접 타격 진동, 같은 투구 재호출 0, 자동 경기 0
  - 결과: `BUILD26_SAVE cards=16 gold=2485 failures=0`

### 6.3 자동 테스트

- 통합 중 `run_all.sh`: `TOTAL pass=61 fail=1`(project.godot `config/version` 0.0.23-dev 누락 → 수정)
- 최종(커밋 `e13459e`, PB-INTEGRATION-007-FINAL): `run_all.sh`(check_project + `tests/*_test.gd` 62개, `--check-only` 포함) `TOTAL pass=62 fail=0`, check-only 실패 0

## 7. Android 내보내기

- `python3 tools/sync_mesh_assets.py --check`: `MESH_ASSETS files=67 stale=0 extra=0`
- `python3 tests/android_artifact.py` → `godot --headless --path . --export-pack "Android Debug" pack.zip` → 항목을 `assets/` 아래로 옮긴 ZIP과 `aapt` 대용 스크립트(저장소 밖, 프리셋의 패키지·버전 출력)로 `python3 tests/android_artifact.py --apk ... --aapt ...`(커밋 `e13459e`)
  - PASS: `Verified 0.0.24-dev (27), e13459e5ec265dca6a0301a27252dfc6af117abc, 61 art resources, 22 character settings, 171 character images, 26 mesh rig images, 20 character scripts`
  - 892개 항목, 19.6MB. `tests/`·`prototypes/`·`tools/`·`art_source/`·3D 모션 랩 0개. 메시 자원 41개
  - 검사 뒤 생성된 빌드 정보 파일은 지웠다.
- 실제 Android SDK 내보내기, 고정 서명, `aapt` 배지, 인증서 지문: NOT RUN(GitHub Actions 워크플로)

## 8. 영상·이미지

- 녹화: `direct_batting_capture.gd -- --appearances=2 --offsets=0,0,take,0.03 --seek-home-run --player-skin=test-cinder-01:encore`(시드 11), 1배속 `--fixed-fps 30`, 0.25배속 `--fixed-fps 120 --frame-usec=8333`을 30fps로 인코딩. 첫 타석은 앙코르, 둘째는 일반 타자.
- 전달 ZIP의 `videos/`: `Build27_direct_batting_1x.mp4`(13.6초), `Build27_direct_batting_0.25x.mp4`(53.2초), `Build26_direct_batting_1x.mp4`, `Build26_vs_Build27_1x.mp4`(나란히). 저장소에는 넣지 않았다.
- 두 빌드의 1배속 녹화 다이제스트가 같다(`93d223cbaf287ea6`). 0.25배속은 프레임 수(15 → 61)와 입력 시각의 반올림만 다르고 결과·컨택 위치·타이밍은 같다.
- 비교 이미지 [build26-vs-build27.jpg](pb-integration-007/build26-vs-build27.jpg): 프레임마다 왼쪽 Build 26, 오른쪽 Build 27. 위는 앙코르 홈런, 아래는 일반 타자 투구·홈런.
- 녹화 창이 360×640으로 잡혀 영상 해상도는 360×640이다.

## 9. 알려진 문제

- 공통 타자 외형 `generic`은 임시다(PB-ANIM-003-POC 절차 생성 외형). 승인된 일반 타자 원화가 없다. 정식 일반 타자 원화가 오면 `mesh_characters.json`의 `default`만 바꾸면 된다.
- 앙코르 외 시그니처 타자(`signature-crimson-blade`, `signature-golden-leon`, `signature-phantom-runner`)도 2.5D에서는 `generic`이다. 전용 2.5D 원화가 없다. 자동 경기 중계의 기존 스킨은 그대로다.
- 실전에서 결과 표시 직후 빠르게 탭해 다음 투구가 팔로스루 도중 시작되면 투수가 세트 자세로 바로 바뀔 수 있다(판정과 무관한 표시).
- 투구 뒤 다음 와인드업까지 투수는 공 없이 세트 자세로 서 있다(글러브 안 공은 그리지 않는다).
- `direct_batter_test`의 손잡이 검사는 구조 검사다(손이 곧 손잡이 점).
- 자동 경기 중계 무대는 기존 2D 리그 클립 그대로다(이번 범위는 직접 타격·연습).
- 메모리 증가: 앙코르 타석 기준 텍스처 약 +51MB, 정적 약 +39MB(5절). 저사양 기기에서 확인이 필요하다. 줄이려면 메시 생성 뒤 원본 이미지 캐시를 비우거나 아틀라스 해상도를 낮춘다(후속 작업 후보).
- 일반 타자 임시 외형은 영상에서 머리가 크고 단순하다(비교 이미지 아래 줄).
- 실기기 프레임 시간·메모리, 진동 세기, 업데이트 설치는 NOT RUN이다(GitHub Actions 빌드 뒤 확인).

## 10. 재현

```sh
python3 tools/sync_mesh_assets.py --check
godot --headless --path . --script res://tests/build26_save_test.gd
godot --headless --path . --script res://tests/pitch_motion_test.gd
xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 720x1280 --fixed-fps 30 --write-movie out.avi --script res://tests/direct_batting_capture.gd -- --size=720x1280 --player-skin=test-cinder-01:encore --appearances=2
# 0.25x: --fixed-fps 120 ... -- --frame-usec=8333, 30fps로 인코딩
```
