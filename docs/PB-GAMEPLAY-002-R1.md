# PB-GAMEPLAY-002-R1 타격 플레이 품질 개선·기술 결함 수정 (Build 28)

2026-12-10 · 로컬 브랜치 `claude/pb-gameplay-002-r1`, 구현 커밋 `f2e80ad`(이 문서의 검증 결과는 그 위 문서 커밋). 기준은 실기기에 설치한 Build 27 통합 커밋 `388784c`(`.import` 끝 빈 줄 수정 포함, `57c629c` 위)와 분석 문서 커밋(PB-GAMEPLAY-001-R2, 이 브랜치에서 `1fac3ae`). 원격 푸시·main 병합은 하지 않았다.

버전: `versionCode` 27 → 28, `versionName` `0.0.24-dev` → `0.0.25-dev`. 패키지 ID·고정 서명·ARM64는 그대로다(업데이트 설치).

판정·확률·보상·저장 구조·팀/선수/리그 이름·타이틀은 바꾸지 않았다. 직접 타격 판정 다이제스트 5종과 자동 경기 1·4배속 결과가 Build 27과 같다(5절).

## 1. 하체 미표시 수정 (경기장·World 레이어 순서)

**원인(분석과 같음).** Godot의 `z_index`는 부모 기준 상대값이지만, 같은 CanvasLayer 안에서는 절대 z로 정렬된다. 필드(`batting_field.gd`)가 자기 `_draw()`에서 경기장을 z 0에 그렸고, 리그의 음수 z 부품(다리 −5/−2, 엉덩이 −6/−3, 왼팔 −4, 뒷머리 −7, 코트 자락 −1)이 그 경기장 뒤로 숨었다. 일반 타자·앙코르·공통 투수 모두 같은 원인이다.

**수정(구조 변경 없음).**
- 실전 화면(`live_framing`)에서 필드 자체를 `z_index = LIFT(16)`로 올리고, 경기장은 새 자식 `Backdrop`(z −16, 마우스 무시, 전체 영역)이 같은 월드 변환으로 그린다. 절대 z: 경기장 0, 필드 16, 리그 부품 9~16 이상.
- 필드 안의 상대 순서(World, 앞쪽 공 레이어 Front, 포수, 이펙트, 컷인, 배지 z 2, 배너 z 10)는 그대로다. 모든 오버레이가 필드의 자식이라 함께 올라간다. 직접 타격 화면은 `play_match_screen`에 마지막으로 붙고 `$Layout`을 숨기므로 화면 단위에서 겹치는 노드가 없다.
- 연습·이펙트 검사 등 `live_framing`이 아닌 화면은 예전처럼 필드가 경기장을 그린다.

**검증.** 새 `tests/full_body_visibility_test.gd`가 일반 타자 + 일반 투수, 앙코르 + 다른 투수, 시그니처 투수(`signature-frost-ace`)의 10개 순간(대기, 와인드업, 릴리스, 스트라이드, 컨택, 임팩트, 팔로스루, 피니시, 회복, 복귀)마다 그려진 부품 수(>20), 가장 낮은 부품 z > 경기장 z, 공 레이어·배지·오버레이 순서를 검사한다: `moments=30 failures=0`. 경기장 z를 0으로 되돌린 임시 사본은 FAIL을 냈다(검사가 실제로 잡는지 확인, 임시 파일은 삭제).

비교 이미지(같은 시드·같은 각도, 위 Build 27 / 아래 Build 28): `docs/pb-gameplay-002-r1/generic-before-after.jpg`, `encore-before-after.jpg`, `pitcher-before-after.jpg`.

## 2. 스윙 애니메이션

스윙 클립(`assets/characters/mesh/batter/swing.json`)은 프로토타입과 동기화 검사(`tools/sync_mesh_assets.py --check`) 대상이라 바꾸지 않았다. 클립에는 이미 하체 → 골반 → 몸통 → 어깨 → 팔 → 배트 지연이 들어 있다(load 0.80, coil 0.92, plant 1.04, launch 1.12, contact 1.165, finish 1.37). 문제는 게임 쪽 재생 방식이었다.

| 문제(Build 27) | 원인 | 수정(`direct_batter.gd`, `swing_driver.gd`) |
| --- | --- | --- |
| 준비 → 컨택 1프레임 점프 | 접근 중 시계가 load~plant에 머물다 입력 프레임에 contact로 바로 이동 | 공이 홈에 오기 0.2초 전(`PLANT_AHEAD`)부터 plant → launch로 가속(`u²(2−u)`). 입력 시점에는 이미 launch 근처라 남은 거리가 짧다. 입력 프레임에 컨택 포즈를 보이는 규칙(지연 0)은 그대로 |
| 가속 구간이 보이지 않음 | 한 프레임에 배트가 수십 도 이동 | 컨택 첫 0.11초 동안 입력 시점 → 컨택의 배트 경로 7개 샘플을 반투명 궤적(스미어)으로 그린다. 이펙트 OFF에서도 0.6 강도로 보인다. 헛스윙은 스미어 없이 0.08초 ease-in 블렌드 |
| 되감기·빨리감기 복귀 | 결과 뒤 `move_toward`로 시계를 되돌려 스윙을 거꾸로 재생 | 피니시 포즈 → 대기 포즈를 0.25~0.55초 블렌드(`pose_between`, 보조 사슬은 블렌드된 상태로 계속 시뮬레이션) |
| 지켜보기 되감기 | 같은 방식 | 0.5초 블렌드 |
| 기계적 대기 | 단일 주기 왕복 | 주기 2.9초와 1.27초 두 파형 합(비주기), 0~IDLE_END 안 |

입력 판정 시점·결과는 바뀌지 않는다(판정은 `batting_practice`가 하고 타자는 그 결과를 읽기만 한다). 입력 → 컨택 표시 지연은 0프레임으로 유지했다(5절).

## 3. 실전 히트스톱

| 결과 | Build 27 | Build 28 |
| --- | --- | --- |
| 헛스윙 | 0 | 0 |
| 파울(타이밍 무관) | 퍼펙트 타이밍이면 45ms | 30ms |
| 안타·아웃(일반 타구) | 0 | 45ms |
| 퍼펙트 타이밍 타구 | 45ms | 65ms |
| 홈런 | 45ms(퍼펙트일 때) | 90ms |

- 값은 `data/ui/hit_feedback.json`(`hitstop_ms`), 코드에서 0~90ms로 제한한다. 필드 `hitstop_ms` 기본값 −1 = 결과별, 0 = 끔, 양수 = 예전 방식(퍼펙트만).
- 멈추는 것은 표시뿐이다: 스윙 재생 시간, 타구 궤적, 월드 변환(추적·줌)이 그 시간만큼 컨택 프레임에 머문다. 판정 엔진의 시계, 입력 처리, 결과 기록, 이펙트 발송은 같은 프레임에 끝난다(`pitch_motion_r1_test`가 히트스톱 0·45·결과별에서 결과가 같은지 확인).
- 자동 경기는 이 필드를 쓰지 않아 영향이 없다(1·4배속 다이제스트 동일).
- 연습 화면의 히트스톱 선택은 `타격 멈춤: 결과별` / `타격 멈춤: 끔` 두 가지다.

## 4. 진동

설정 OFF/ON → **OFF / 약 / 보통 / 강**(`설정 → 진동` 선택 상자).

| 결과 | 약 | 보통(기본) | 강 |
| --- | --- | --- | --- |
| 헛스윙 | 없음 | 12ms · 0.30 | 18ms · 0.40 |
| 파울 | 20 · 0.35 | 30 · 0.50 | 35, 쉼 45, 20 · 0.70 |
| 안타 | 35 · 0.50 | 45 · 0.70 | 55, 쉼 45, 25 · 0.90 |
| 퍼펙트 | 45 · 0.60 | 60, 쉼 45, 30 · 0.85 | 70, 쉼 45, 40 · 1.00 |
| 홈런 | 60 · 0.70 | 80, 50, 40, 50, 60 · 0.90 | 100, 50, 60, 50, 120 · 1.00 |
| 시그니처 | 30, 45, 30 · 0.60 | 30, 45, 30, 45, 50 · 0.85 | 40, 45, 40, 45, 70 · 1.00 |

(패턴은 켬, 쉼, 켬… ms, 뒤 숫자는 진폭 0~1.)

- 데이터: `data/ui/haptic_feedback.json`의 결과별 `pattern`/`amplitude`(보통)와 `levels.weak`/`levels.strong`. 모든 쉼은 최소 간격 40ms 이상, 펄스 한 번 최대 120ms, 초당 최대 6펄스, 같은 투구(이벤트 ID)에는 한 번만 울린다.
- 호환: 저장 파일 `user://presentation.cfg`의 `options/vibration`(bool)은 그대로 쓰고 `options/vibration_level`(0~3)을 추가했다. Build 27의 ON(레벨 키 없음) → 보통, OFF → 끔. 레벨을 바꾸면 bool도 함께 저장해 Build 27로 되돌아가도 ON/OFF가 맞다. 잘못된 값은 보통으로 읽는다.
- 자동 경기(관전)는 계속 진동하지 않는다. 직접 타격·연습만 울린다. 헛스윙(스윙 스트라이크)도 이제 약하게 울린다(약 단계는 무음).
- 설정에서 단계를 바꾸면 그 단계의 `안타` 진동을 한 번 미리 들려준다.

**Android 진폭 제어의 한계.** Godot `Input.vibrate_handheld(ms, amplitude)`는 Android 8.0(API 26) 이상이면서 진폭 제어를 지원하는 모터(`Vibrator.hasAmplitudeControl()`)에서만 진폭을 적용한다. 지원하지 않는 기기에서는 진폭이 무시되고 기본 세기로 울려, 약/보통/강의 차이는 **길이와 펄스 수**로만 난다. 기기별 모터(LRA/ERM) 반응 시간 때문에 20ms 이하 펄스는 거의 느껴지지 않을 수 있다. 기기·제조사 설정(진동·햅틱 끔, 절전, 방해 금지)에 따라 앱 진동이 약해지거나 막힐 수 있다. 실기기 체감은 NOT RUN이다(7절).

## 5. 결과 문구·시각 피드백

| 상황 | Build 27 | Build 28 |
| --- | --- | --- |
| 하단 결과 줄 | 판정 이름 나열(`정타 · 인플레이 · 아웃`, `늦음 · 헛스윙`) | `아웃  ·  타이밍 완벽`, `안타  ·  조금 늦음`, `홈런!`, `파울`, `헛스윙`, `헛스윙 삼진`, `루킹 삼진`, `스트라이크`, `볼`, `볼넷` |
| 중앙 큰 글자 | 여러 단어(`정타  ·  1루타`, `FOUL`류 영문 대문자 키) | 한 단어: `홈런!`, `안타`, `2루타`, `3루타`, `정타`(아웃 타구). 파울은 큰 글자 없음 |

타이밍 단어: 타이밍 완벽 / 조금 빠름 / 조금 늦음 / 너무 빠름 / 너무 늦음. 판정 이름·확률은 그대로이고 표시 문구만 바꿨다(`batting_screen.gd` `result_line`, `batting_effect.gd`, `data/ui/ko.json`).

## 6. 다음 단계 구조 검토 (문서만, 새 디자인·외부 음원 결정 없음)

**사운드 재생·외부 음원 교체.**
- 이벤트 표: `data/audio/sound_events.json`(`channels`: sfx 6음, crowd 2음, ambience·bgm 반복 / `events`: `files`, `fallback`, `volume_db`, `pitch_jitter`, `mute`). 해석: `scripts/ui/sound_events.gd` `resolve(cue, seed)`.
- 재생: `Presentation.play(cue)`(타격 결과 큐) → 파일이 있으면 파일, 없으면 합성 대체음. `Presentation.play_event(name)`(bat_contact, mitt_catch, crowd_roar, bgm_match…).
- 교체 절차: 음원을 `res://assets/audio/...`(.ogg 권장, 짧은 효과음은 .wav)에 넣고 해당 이벤트 `files`에 경로를 적는다. 여러 개면 무작위 선택. 라이선스는 `docs/ASSET_LICENSES.md`에 기록. 코드 수정 없음.
- 필요한 보완: 히트스톱·진동과 같은 결과 분류(whiff/foul/hit/perfect/homerun)로 이벤트 이름을 맞추면 한 표에서 소리·진동·멈춤을 조정할 수 있다. 채널 볼륨용 오디오 버스(현재 모두 Master) 분리 필요.

**타구 추적 카메라.**
- 현재: `batting_field._world_transform()`이 `track_ball()`로 타구 위치의 27%를 따라가고(화면 10% 이내), 그만큼 확대한다. 궤적은 `batted_trajectory.gd`(`choose` → `data/ui/batted_trajectories.json` 프로필 foul/ground/line/fly/home_run) `sample()`.
- 확장 지점: 프로필별 추적 비율·확대·지속 시간을 JSON으로 옮기고, 홈런 컷인 전 카메라 패닝을 같은 변환에 더하면 된다. 경기장(`Backdrop`)·World·Front가 같은 변환을 쓰므로 레이어 어긋남이 없다. 큰 화면 이동(외야 추적)은 경기장 원화가 화면 밖 영역을 가져야 한다(아래 원화 사양).

**타이밍 피드백 표시.**
- 판정 값: `batting_practice.timing_at(flight_time)`와 `windows()`(퍼펙트 ±50ms, 빠름/늦음 ±110ms × 난이도·컨택 보정, 그 밖은 너무 빠름/늦음). 표시는 이 값을 **읽기만** 한다.
- 표시 후보: 결과 줄의 타이밍 단어(현재), 판정 오차(ms)를 막대 위 점으로 보이는 미터(`game.last`에 오차를 기록하는 필드 추가 필요, 판정 불변), 연습 모드 전용 표시. 결정은 다음 단계.

**경기장·타격 UI 원화 리뉴얼 기술 사양.**
- 기준 화면 720×1280(세로), 실전 필드 비율 그대로. 현재 경기장 원화는 1672×941(가로형, `assets/stadiums/*.webp`)을 잘라 쓴다(`data/ui/stadium_venues.json` `visible`, `top_bias`, 베이스·수비 위치 앵커).
- 새 원화: 세로형 최소 1440×2560(2배), 추적 카메라 여유 상하좌우 10% 이상, WebP(손실, 품질 85 내외) 장당 1.5MB 이하. 홈플레이트·투수판·베이스 앵커를 매니페스트에 0~1 비율로 기록.
- 레이어: 경기장(Backdrop) → World(투수·타자·포수 리그) → Front(공·이펙트) → UI(배지, 결과 줄). 경기장 원화에 선수와 겹치는 전경(그물, 기둥)이 필요하면 별도 PNG를 Front 아래에 둔다.
- 타격 UI: 스윙 버튼 최소 터치 영역 96×96(기준 해상도), 결과 줄 한 줄, 큰 글자 한 단어. 글꼴·색은 기존 테마.

## 7. 검증 결과

(실제 명령과 결과는 `docs/TEST_PLAN.md` PB-GAMEPLAY-002-R1 절.)

| 항목 | 결과 |
| --- | --- |
| 전체 회귀(`check_project.py` + `tests/*_test.gd` 64개, 각각 `--check-only` 포함) | PASS · `TOTAL pass=64 fail=0`, check-only 실패 0. 실행 중 바꾼 `presentation_test`(버전 28)·`pitch_motion_r1_test`·`batting_feel_test`는 따로 다시 돌려 PASS |
| 판정 비교: 직접 타격 다이제스트 5종(`direct_batting_capture --offsets`) | PASS · Build 27과 같다: `9fb12c1578a5621b`(일반·앙코르), `43a7b733734c8f4e`, `3d91665ad459976d`, `31186dbe2f8b0d43` |
| 자동 경기 1·4배속(`match_timing.gd --seeds=11,12,13`) | PASS · 시드 11 `7:1` 80타석 `1bbc33c45bb047c4`, 12 `5:0` 69타석 `38b05bd41970ea83`, 13 `1:5` 65타석 `73fb08dd2e7a4781`. 평균 1배속 69.6초, 4배속 12.7초(Build 27과 같음) |
| 입력 응답(`pitch_motion_r1_test`, 입력 콜백 → 렌더·이펙트 대기열, 270회 × 2회 실행) | PASS · 중앙값 Build 27 3,493~3,618µs → Build 28 3,307~3,405µs(히트스톱 0·45·결과별 모두). 결과는 히트스톱과 무관하게 같다. 컨택 포즈는 입력 프레임에 표시(`batting_feel_test`) |
| 전신 표시(`full_body_visibility_test`) | PASS · 3조합 × 10순간 `failures=0`(일반 타자·앙코르·공통/시그니처 투수) |
| 일반 대 앙코르 스윙, 공통 투수 동작 | 이미지·영상 비교(전달 ZIP). 같은 시드에서 결과 동일 |
| 진동 설정 호환(`batting_feel_test`, `presentation_test`) | PASS · Build 27 ON → 보통, OFF → 끔, 잘못된 값 → 보통, 단계 저장·복원, bool 동기화 |
| Build 27(=Build 26 픽스처) 저장 호환(`build26_save_test`) | PASS · `cards=16 gold=2485 failures=0`(저장 구조 변경 없음) |
| 성능(`direct_batting_capture --perf`, xvfb + 소프트웨어 렌더, 창 360×640, 4타석, 빌드별 4회) | 측정 · 프레임 중앙값 평균 일반 18.70 → 20.45ms, 앙코르 19.22 → 20.77ms(같은 빌드 안 편차 17.0~25.6ms로 큼, 한 회는 Build 28이 더 빠름). 드로콜 중앙값 85·최대 123 동일, 프리미티브 +0.3%(스미어), 헤드리스 CPU 프레임 평균 8.9ms 동일, 노드 +14, 메모리 +0.3MB. 실기기 프레임은 NOT RUN |
| `git diff --check`, `git show --format= --check HEAD` | PASS |
| GitHub Actions 사전 점검(`godot-test.yml` 전체 테스트, `android-build.yml` 테스트 단계 시간 제한) | PASS · `pitch_motion_r1_test` 6.0초(제한 30초), 새 테스트 2개를 Android 워크플로 테스트 단계에 추가(각 2초 내외, 제한 60초) |
| `tools/sync_mesh_assets.py --check`, Android 내보내기 패키지 검사 | PASS · `files=67 stale=0`. 패키지 `Verified 0.0.25-dev (28), f2e80ad…`, 895개 항목, 제외 폴더 0개 |
| 영상(일반·앙코르·공통 투수, 1배속·0.25배속, Build 27 대 28 좌우 비교) | PASS · 녹화 다이제스트 두 빌드 같음. 전달 ZIP `videos/` |
| 실기기: 진동 체감·진폭 제어, 프레임·발열, 터치 지연 체감, 실제 APK 서명 빌드 | NOT RUN · Android 실기기·GitHub Actions 필요 |

## 8. 남은 문제·실기기 확인 항목

- 공통 투수 팔로스루 끝의 작은 튐(리그 클립, 이번 범위 밖 — 클립은 프로토타입 동기화 대상).
- 앙코르 측면 일부 프레임에서 긴 뒷머리가 골반 위를 덮는다(원화 레이어 순서, 하체 미표시와 다른 원인).
- 스미어 강도·길이는 영상 기준으로 정했다. 실기기 120Hz 화면에서 재조정 필요할 수 있다.
- NOT RUN(실기기 필요): 진동 단계별 체감·진폭 제어 지원 여부, 실기기 프레임 시간·발열, 터치 입력 지연 체감, GitHub Actions의 실제 APK 빌드·서명.

## 9. 변경 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/ui/batting_field.gd` | 실전 필드 z 16 + `Backdrop`(경기장, z −16), 결과별 히트스톱(`result_hitstop`), 검사용 `stadium_z()` |
| `scripts/ui/characters/direct_batter.gd` | plant → launch 가속, 배트 스미어, 헛스윙 블렌드, 피니시·지켜보기 → 대기 포즈 블렌드, 두 파형 대기 |
| `scripts/ui/characters/mesh/swing_driver.gd` | `pose_between()`(두 시점 포즈 블렌드 + 보조 사슬) |
| `scripts/ui/haptic_feedback.gd`, `data/ui/haptic_feedback.json` | 진동 단계(`level`, `spec_for`), 결과·단계별 패턴·진폭 |
| `scripts/ui/presentation.gd` | `vibration_level` 저장·이전, 단계별 진동 |
| `scenes/main/main.tscn`, `scripts/ui/main.gd` | 진동 설정 선택 상자(끔/약/보통/강) |
| `scripts/ui/batting_screen.gd`, `scripts/ui/batting_effect.gd`, `data/ui/ko.json` | 결과 문구, 헛스윙 진동, 히트스톱 선택 |
| `data/ui/hit_feedback.json` (새 파일) | 결과별 히트스톱 ms |
| `tests/full_body_visibility_test.gd`, `tests/batting_feel_test.gd` (새 파일) | 전신 표시, 진동·히트스톱·문구·스윙 검사 |
| `tests/batting_pose_capture.gd` (새 파일) | 10순간 포즈 캡처 도구 |
| `tests/presentation_test.gd`, `tests/pitch_motion_r1_test.gd` | 진동 선택 상자·버전 28, 결과별 히트스톱 응답 |
| `.github/workflows/android-build.yml` | 새 테스트 2개를 테스트 단계에 추가 |
| `export_presets.cfg`, `project.godot` | versionCode 28, `0.0.25-dev` |
| `docs/PB-GAMEPLAY-002-R1.md`, `docs/pb-gameplay-002-r1/*.jpg`, `docs/CHANGELOG.md`, `docs/TEST_PLAN.md` | 문서·비교 이미지 |
