# PB-ART-003 경기 화면 재구성 및 시각적 연출 시스템

2026-12-07 · 기준 `pb-integration-003` `9ca1da2`, 설계 `2d0dd2e`(PB-ART-002) · Godot 4.7.2

## 결론

- 자동 관전 화면을 세로 중계 화면으로 다시 짰다. 점수 바(HUD), 확대된 구장, 중계 자막, 매치업 카드, 조작부 순서다. 기존 노드 이름과 메서드는 모두 유지했다.
- UI 전용 `MatchDirector`가 확정된 타석 결과를 연출 계획(cue)으로 바꾼다. 주요 타석만 길게 보여 준다(장타, 득점, 득점권 삼진, 홈런, 끝내기). 일반 타석은 엔진 틱과 같은 길이다.
- 실측 경기 시간(시드 11·12·13, 실제 타이머)은 다음과 같다.
  - 1배속: 평균 **69.7초**(63.9–79.4초). 목표 60–90초.
  - 2배속: 평균 **34.8초**(32.0–39.7초). 목표 30–45초.
  - 4배속: 평균 12.7초로 이전과 같다.
  - 즉시 완료는 연출 없이 바로 끝난다.
- 같은 시드의 경기 결과(타석 수, 점수, 양 팀 전체 기록)는 연출 적용 전과 1·2·4배속 모두에서 다이제스트가 일치했다. 엔진, 확률, 능력치, 보상, 저장 구조는 바꾸지 않았다.
- 수비는 수비 팀 색, 타자와 주자는 공격 팀 색으로 입는다. 직접 타격은 관전과 같은 돔 구장을 쓰고, 구단 색과 포수 전경을 적용했다.
- 기존 회귀 49개와 신규 연출 테스트 1개가 모두 통과했다(총 50개).

![구현 전후 자동 관전](pb-art-003/before-after-auto.jpg)

![구현 후 주요 순간](pb-art-003/after-moments.jpg)

## 1. 구현 내용

### 1.1 MatchDirector (`scripts/ui/match/match_director.gd`)

| 구성 | 내용 |
| --- | --- |
| `plan(event, context, settings)` | 순수 함수다. 같은 입력이면 같은 cue를 낸다. 종류는 `routine`, `hit`, `extra_base`, `scoring`, `key_strikeout`(2·3루 주자 상황 삼진), `home_run`, `walk_off`(경기 종료, 말 공격 득점, 홈 리드) 7가지다. |
| cue 필드 | `hold`(다음 틱까지 기다릴 시간), `motion`(재생 시간), `cut_in`, `banner{size,color}`, `lead_change`, `runs`, `half_ended` |
| `observe(game, live)` | 최신 확정 타석을 읽는다. 연속 타석이고 화면이 살아 있을 때만 cue를 낸다. 즉시 완료, 직접 타격 결과, 여러 타석을 건너뛴 경우에는 cue를 내지 않는다. |
| `hold_seconds()` / `skip()` / `motion_left()` | 경기 화면 타이머가 도는 동안만 남은 시간이 줄어든다. 일시 정지하면 멈춘다. 무대를 탭하면 0.25초 이후부터 건너뛸 수 있다. |
| 난수 | 엔진 RNG와 전역 `randf()`를 쓰지 않는다. 연출용 변화(타구 방향, 수비수, 불꽃)는 `hash(match_id:타석)`에서 고른다. |

`data/ui/match_presentation.json`의 시간값(초, [1배속, 2배속])은 다음과 같다.

| 종류 | 1배속 | 2배속 | 컷인 |
| --- | ---: | ---: | --- |
| 일반(아웃, 볼넷, 일반 삼진) | 0.7 | 0.35 | 없음 |
| 1루타 | 1.0 | 0.5 | 없음 |
| 2·3루타 | 1.6 | 0.8 | 없음 |
| 득점 | 1.8 | 0.9 | 2점 이상이거나 역전일 때 |
| 득점권 삼진 | 1.2 | 0.6 | 없음 |
| 홈런·끝내기 | 3.0 | 1.5 | 있음 |
| 공수 교대 추가 | 0.4 | 0.2 | 띠 배너 |

규칙은 다음과 같다.

- 4배속은 항상 엔진 틱 0.175초만 쓰고 재생하지 않는다.
- 효과를 끄면 시간이 ×0.6(최소는 일반 타석 시간)이 되고, 재생과 컷인 없이 배너만 남는다.
- 모든 값은 `valid_settings()`로 검증한다. 검증에 실패하면 연출 없이 기존 틱으로 돈다.

### 1.2 화면 구성

| 영역 | 노드 | 변경 |
| --- | --- | --- |
| 점수 바 | `%ScoreBoard` › 신규 `%Hud` (`match_hud.gd`) | 엠블럼, 구단명, 점수, `3회 말`과 ▲▼, 아웃 점, 주자 다이아, 공격 팀 표시줄. 탭하면 이닝별 점수판(`%Innings`)이 펼쳐진다. 결과 숫자는 재생이 끝난 뒤 갱신한다. 기존 `%Score` 줄은 숨기고 값은 계속 갱신한다. |
| 상태 줄 | `%Phase` | 자동 진행 중에는 숨긴다. 일시 정지, 선택 대기, 즉시 완료, 종료, 오류 때만 보인다. |
| 무대 | `%Spectator` › `%RunnerField` (`broadcast_field.gd`) | 구장 원본 가로 50%를 화면 폭에 맞춘다(기존 82%보다 크게 확대). 9개 수비 위치 모두를 화면 안에 둔다. |
| 결과 배너 | `%EventBadge` `%PlayHighlight` | 결과별 크기 4단계와 색을 쓴다. 타격 순간에 튀어나오고, 컷인이 시작되면 물러난다. |
| 컷인·공수 교대 | 신규 `%Highlight` (`highlight_overlay.gd`) | 카드 초상화, 선수명, 실제 득점, 이번 경기 홈런 수(`records.home_runs`), 역전 여부를 보인다. 비거리·구속·시즌 기록은 엔진에 없어 표시하지 않는다. |
| 중계 자막 | 신규 `%Ticker` + `%LogToggle` (한 줄) | 최근 1건을 보인다. 재생이 끝난 뒤 갱신한다. |
| 매치업 | `%Participants` | 역할 글자를 줄이고 카드는 유지했다. |
| 조작부 | `%Pace` = Auto·Next·PauseResume·Speed·Finish, 신규 `Footer` = Start·ChangeTactics·Back | 터치 높이는 64px를 유지했다. 로비 진입 시에는 일시 정지·배속·즉시 완료 / 전술 변경·로비로 2줄이다. |

마지막 타석에 연출이 있으면(예: 끝내기 홈런) 무대에서 끝까지 보여 준 뒤 결과 화면으로 넘어간다. 저장과 보상은 이전처럼 경기 종료 즉시 처리한다.

### 1.3 중계 무대 (`broadcast_field.gd`, `runner_field.gd` 상속)

등장 인물은 기존 에셋(돔 배경)에 코드로 그린 임시 SD 인물을 얹었다. 최종 캐릭터가 아니며, PB-ART-004에서 2D 본 캐릭터로 바꾼다.

| 인물 | 위치(원본 정규화) | 색 | 자세 |
| --- | --- | --- | --- |
| 수비 7명 | `auto_dome_layout.json`, 세로 화면용으로 외야·코너 보정 | 수비 팀 | 준비, 타구 쫓기 |
| 투수 | (0.5, 0.716), ×1.22 | 수비 팀 | 와인드업 → 투구 |
| 포수 | (0.5, 0.94), ×1.3 | 수비 팀 | 웅크림, 마스크 |
| 타자 | (0.468, 0.866), 우타 | 공격 팀 | 준비 → 스윙 → 아웃이면 고개 숙임 |
| 주자 | 베이스 | 공격 팀 | 달리기, 타순 번호 배지 |
| 심판 | (0.514, 0.985) | 남색 | 웅크림 |

재생 순서(재생 시간 대비 비율)는 다음과 같다.

| 구간 | 비율 |
| --- | --- |
| 와인드업 | 0–0.10 |
| 투구 | 0.10–0.20 |
| 스윙·타격 | 0.20 |
| 타구 비행 | 0.20–0.58 |
| 수비 반응 | 0.22–0.58 |
| 송구 | 0.66–0.80 |
| 주자 이동 | 0.25 이후, 베이스 수에 비례 |
| 홈인 "+1" | 주자 도착 시 |

결과별 타구 처리:

- 삼진·볼넷: 공이 포수 미트로 들어간다.
- 땅볼: 1루로 송구한다.
- 안타: 2루로 송구한다.
- 홈런: 담장 너머로 사라지며 공격 팀 색 불꽃이 터진다.

공수 교대 타석은 이전 이닝의 공격·수비 색으로 재생한 뒤 새 이닝 색으로 바꾼다.

### 1.4 직접 타격

- `stadium_art.cover()`에 `zoom` 인자(기본 1.0, 기존 동작과 같음)를 추가했다. 실제 경기의 직접 타격은 관전과 같은 `indoor_wide` 돔을 홈플레이트 기준 1.75배로 쓴다. 연습 모드는 그대로다.
- `diamond_actors.dress()`: 타자와 투수 3D 모델의 `jersey`·`piping` 재질만 복제해 구단 색을 입힌다. 원본 재질은 공유 상태 그대로 둔다.
- 포수 전경(`catcher_foreground.gd`): 헬멧, 어깨, 프로텍터 끈을 수비 팀 색으로 그린다. 스트라이크 존보다 아래에 둔다.
- 홈런 판정이 기록된 뒤 컷인을 띄운다(효과 설정이 켜져 있을 때). 판정, 티켓, 시계 코드는 건드리지 않았다.

### 1.5 유니폼 색 (`team_palette.gd`)

- 내 구단은 골드(#c8740f)를 입는다.
- 리그 구단은 리그 엠블럼 색을 입는다.
- 그 밖의 구단은 엠블럼과 같은 규칙으로 id에서 색상을 정한다.
- 두 팀 색이 비슷하면(RGB 거리 0.32 미만) 원정 팀이 펄 원정복으로 바꿔 입는다.
- 표시 전용이며 저장하지 않는다.

## 2. 변경 파일

| 구분 | 파일 | 내용 |
| --- | --- | --- |
| 신규 | `scripts/ui/match/match_director.gd` | cue 계획, 대기 시간, 건너뛰기, 직접 타격용 정보 |
| 신규 | `scripts/ui/match/broadcast_field.gd` | 세로 중계 무대, 팀 색 임시 인물, 재생 |
| 신규 | `scripts/ui/match/match_hud.gd` | 점수 바 |
| 신규 | `scripts/ui/match/highlight_overlay.gd` | 컷인, 공수 교대 띠 |
| 신규 | `scripts/ui/match/team_palette.gd` | 구단 유니폼 색 |
| 신규 | `scripts/ui/match/catcher_foreground.gd` | 직접 타격 포수 전경 |
| 신규 | `data/ui/match_presentation.json` | 연출 시간과 배너 설정 |
| 신규 | `tests/match_presentation_test.gd` | 연출 회귀 테스트 (회귀 묶음 포함) |
| 신규 | `tests/match_timing.gd` | 실제 타이머 경기 시간 측정 도구 (회귀 묶음 제외) |
| 신규 | `docs/PB-ART-003_MATCH_SCREEN.md`, `docs/pb-art-003/*` | 이 문서, 전후 비교판 4장, A/B/C 비교 시안 |
| 아트/UI 기존 | `scenes/match/spectator_view.tscn`, `scripts/ui/spectator_view.gd` | 무대 스크립트 교체, `%Highlight` `%Ticker` 추가, `play_cue`·`skip_cue`·`set_kits` 추가. 기존 노드 이름과 `reset`·`clear_motion`·`present_events` 유지 |
| 아트/UI 기존 | `scripts/ui/batting_field.gd` | `stadium_zoom`, `set_venue()`, `dress()`, 포수 전경 노드 |
| 아트/UI 기존 | `scripts/ui/diamond_actors.gd` | `dress()` |
| 아트/UI 기존 | `scripts/ui/stadium_art.gd` | `cover(area, index, zoom := 1.0)` |
| 도구 | `tests/match_capture.gd` | 연출 순간 촬영, 화면 비율 2종 추가, `--seed`, 녹화용 `--clip`·`--speed` |
| 공유 | `scripts/ui/play_match_screen.gd`, `scenes/match/play_match_screen.tscn`, `scripts/ui/batting_screen.gd` | 아래 3장 |
| 기록 | `docs/CHANGELOG.md`, `docs/TEST_PLAN.md` | 이번 작업 기록 |

다음 영역은 바꾸지 않았다.

- 엔진·확률·보상: `scripts/domain/*`, `scripts/services/*`, `scripts/infrastructure/*`, `data/config/*`
- 저장 코덱과 Codex 영입 팩 영역
- `runner_field.gd`
- PB-ART-001 문서와 기존 캐릭터 시안

## 3. 공유 파일 변경 기록

### `scripts/ui/play_match_screen.gd` (+61 / −6줄)

| 위치 | 변경 | 이유 |
| --- | --- | --- |
| 상수·멤버 | `Palette` preload, `@onready _director = %MatchDirector` | 연결 |
| `setup()` 끝 | `_dress()` 호출 | 구단 색과 HUD 구단 정보 |
| `_ready()` | `_director.running = _cue_may_run`, `cue_finished` → `_on_cue_finished`, `_view.skip_requested` → `_skip_cue` | 연결 |
| `_start()` | `_director.reset()` | 새 경기 |
| `_set_speed()` | 4배속 전환 시 `_director.clear()` | 4배속은 연출 없음 |
| `_schedule()` | `_timer.start(_game.tick_seconds())` → `_timer.start(_pace_seconds())` | 1·2배속은 `max(틱, 남은 cue)`, 4배속은 틱 그대로 |
| `_finish()` | `_director.reset()`, `_view.clear_motion()` | 즉시 완료는 연출 없음 |
| `_refresh()` | `_refresh_runner_field` 앞에 `_present(state)` | cue 생성, HUD 갱신 |
| `_refresh()` 종료 분기 | `closing = final and _director.is_playing()`: 마지막 cue 동안 무대를 유지 | 끝내기 장면 |
| `_refresh_runner_field()` | 재생 시간 `minf(.39, tick×.85)`(효과 켬일 때) → cue의 `motion` | 재생과 대기 시간 일치 |
| `_update_controls()` | `%ChangeTactics.visible = active and not has_offer`, `%Phase.visible` 규칙 | 하단 줄 이동, 상태 줄 정리 |
| `_show_innings()` | `%Innings.show()` 제거 | 점수판을 접이식으로 |
| `_take_control()` | `screen.presentation = _director.direct_info(...)` | 직접 타격 구단 색과 컷인 |
| 신규 함수 | `_dress`, `_present`, `_pace_seconds`, `_cue_may_run`, `_on_cue_finished`, `_skip_cue` | 위 연결부 |

경기 엔진 호출(`tick`, `next_at_bat`, `prepare_fast_finish`, `begin_direct`, `submit_direct` 등)의 순서와 횟수는 바뀌지 않았다.

### `scenes/match/play_match_screen.tscn`

- 노드를 추가했다.
  - `MatchDirector`(Node, `%MatchDirector`)
  - `Hud`(`%Hud`, `drawer_path = ../Innings`)
  - `Footer`(HBox)
- 노드를 옮겼다.
  - `Next`·`Finish`: `LiveControls/Step` → `LiveControls/Pace`
  - `Start`·`Back`: `Layout` → `Layout/Footer`
  - `ChangeTactics`: `Step` → `Footer`
- 시그널 연결 경로 4개를 새 경로로 고쳤다(`Pace/Next`, `Pace/Finish`, `Footer/Start`, `Footer/Back`).
- `ScoreLine`과 `Innings`는 기본으로 숨겼다. 빈 `Step`은 숨겨 남겼다.
- 고유 이름 노드는 하나도 지우거나 이름을 바꾸지 않았다.

### `scripts/ui/batting_screen.gd` (+25줄)

- 상수 `CutIn`, `LIVE_STADIUM = 2`, `LIVE_ZOOM = 1.75`를 추가했다.
- 멤버 `presentation`, `_cut_in`을 추가했다.
- `setup_match()`의 `_next()` 앞에서 `_dress_venue()`를 호출한다. `presentation`이 비어 있으면(연습 모드) 아무것도 하지 않는다.
- `_show_contact()` 끝에 홈런 컷인을 붙였다. 판정이 기록된 뒤(`_recorded`)이고 효과 설정이 켜져 있을 때만 띄운다.

## 4. 검증

| 항목 | 결과 |
| --- | --- |
| 기존 회귀 + 신규 테스트 (`check_project.py`, `tests/*_test.gd` check-only·실행) | 50/50 PASS |
| `match_presentation_test.gd` | PASS. 7종 분류, 결정성, 1·2·4배속 시간, 효과 끔, 공수 교대, 설정 검증 5종, 건너뛰기·일시 정지, 유니폼 충돌, 무대 9인 화면 안 배치, 공수 교대 재생, 같은 시드 결과 3경기 일치, 자동·세미 자동·직접 타격 경기 완료와 직접 타격 돔·유니폼 적용 |
| 실제 타이머 1배속 (전 → 후) | 50.1초 → **69.7초** (63.9 / 65.8 / 79.4) |
| 실제 타이머 2배속 (전 → 후) | 25.1초 → **34.8초** (32.0 / 32.9 / 39.7) |
| 실제 타이머 4배속 (전 → 후) | 12.7초 → 12.7초 |
| 같은 시드 결과 다이제스트 (전·후, 1·2·4배속 공통) | 11: `1bbc33c45bb047c4`, 12: `38b05bd41970ea83`, 13: `73fb08dd2e7a4781`, 모두 일치 |
| 화면 비율 캡처 | 720×1280, 360×800, 폴더블 커버 720×1840, 폴더블 펼침 1068×1280, 340×400 (`docs/pb-art-003/before-after-sizes.jpg`) |
| 녹화 | 1배속 전후 나란히 45초, 구현 후 1배속 45초, 2배속 30초 (제출 ZIP의 `video/`) |
| Android 실기기, 실제 프레임률 | NOT RUN. 이번 범위 밖이며 원격 푸시와 APK 설치는 보류다 |

다이제스트는 양 팀 타순별·투수 기록과 이닝 점수의 SHA-256이다. 테스트 구단은 불러올 때마다 카드 인스턴스 ID를 새로 만들기 때문에 기록은 ID 대신 타순으로 묶었다.

![직접 타격 전후](pb-art-003/before-after-direct.jpg)

## 5. 제한과 알려진 점

- 경기 중 인물은 코드로 그린 임시 SD 인물이다. PB-ART-001 최종 캐릭터를 확정하지 않았다. 개성은 카드 초상화와 컷인에서만 드러난다.
- 돔 배경은 가로 원본이라 무대 위쪽 절반은 돔 지붕이다. 직접 타격 1.75배 확대는 원본을 늘려 써서 약간 흐리다. 세로 중계 배경과 포수 뒤 돔 배경은 PB-ART-004 에셋 항목이다.
- 엔진 이벤트에 볼카운트, 구종, 좌우 타석이 없다. 그래서 관전 재생은 결정구 하나만 보이고 모든 타자를 우타로 그린다(PB-ART-002 7.6 R1·R2 요청 유지).
- 340×400처럼 아주 작은 창은 논리 해상도 1088×1280으로 늘어나 글자가 작아진다. 기존과 같은 동작이다.
- 직접 타격 홈런 컷인의 실제 화면 확인은 시드에 홈런이 나와야 해서 자동 캡처에 포함하지 못했다. 코드 경로는 `_recorded` 이후에만 동작하며 판정에 관여하지 않는다.

## 6. 후속 계획 PB-ART-004~006

| 단계 | 내용 | 완료 조건 |
| --- | --- | --- |
| PB-ART-004 2D 본 캐릭터 파이프라인과 중계 배경 | 임시 SD 인물을 2D 본 리그로 교체한다(머리·헬멧, 몸통, 팔 2, 다리 2, 배트 분리). 팀 색은 팔레트 교체 셰이더(주색·보조색 마스크)로 입힌다. 수비 미니 인물, 포수와 심판, 세로 중계용 돔 배경과 포수 뒤 돔 배경 1쌍을 만든다. 주요 타석에만 쓰는 포수 뒤 결정구 컷(관전)을 추가한다. | 같은 시드 결과 일치. 4개 비율 캡처. 무대 1프레임 그리기 2ms 이하(데스크톱 측정). 리그 부위 분리 테스트 |
| PB-ART-005 장타·홈런 시퀀스와 결과 화면 | 홈런 카메라 추적, 담장 통과 섬광, 이펙트 시트(팀 색), 2·3루타 외야 사이 연출, 끝내기 결과 칩. 결과 화면 기록 탭(타자/투수). 소리·진동 조정. 효과 끔 경로를 정리한다. | 1·2·4배속, 효과 끔 녹화. 1배속 60–90초와 2배속 30–45초 유지. 실기기 프레임률(승인 시) |
| PB-ART-006 승인 캐릭터 적용 | PB-ART-001 A/B/C 중 승인안을 카드와 컷인 원화에 적용한다. `data/ui/character_skins.json`(선수 원본 ID 기준)에 등록하고 표정 4종을 넣는다. 승인 캐릭터의 2D 본 리그를 경기 타자로 쓰고, 미등록 선수는 기본 리그로 대체한다. | PB-ART-001 검수 체크리스트 통과. 미등록 선수 대체 확인. 저장 구조 무변경 |

선행 조건은 다음과 같다.

- PB-ART-004 전: 원화 생성 도구를 확보한다(현재 세션에는 이미지 생성 모델이 없다).
- PB-ART-006 전: 사용자가 A/B/C안 중 하나를 승인한다. 비교 시안은 `docs/pb-art-003/pb-art-001-abc-compare.jpg`에 있다. 구성 비교용이며 최종이 아니다.
