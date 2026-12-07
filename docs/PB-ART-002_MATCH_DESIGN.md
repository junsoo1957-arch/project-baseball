# PB-ART-002 경기 화면 및 캐릭터 적용 사전 설계

기준: `pb-integration-003` / `9ca1da2ec915197bbbf8ddd84dfffe75f35af8a6`. 작업 브랜치: `claude/pb-art-002-match-design`(로컬).
범위: 분석과 설계만 다룬다. 게임 로직, 기존 에셋, 기존 캐릭터 시안, PB-ART-001 문서는 바꾸지 않았다. 원격 푸시와 main 병합은 하지 않았다.

## 결론

1. 자동 관전은 **세로 중계 무대 + 결정구 컷** 구조로 바꾼다. 지금은 가로 구장을 세로 화면에 넣어 무대가 화면 높이의 약 42%이고, 수비 9명이 같은 머리 아이콘이며 타석에 타자가 없다.
2. 직접 타격은 승인된 **포수 뒤 3/4 시점을 유지**한다. 포수 전경, 큰 HUD, 타구 추적 컷, 결과별 연출을 보강한다.
3. 모든 연출은 엔진이 확정한 결과를 읽기만 하는 UI 전용 `MatchDirector`가 맡는다. **Codex 소유 로직 파일 수정은 0건**이다. 공유 UI 파일 세 곳에만 작은 연결부를 둔다.
4. PB-ART-001 캐릭터는 아직 승인 전이다. 기존 3D 타자·투수를 기본값으로 유지하고, 승인 후 스킨 등록표로 교체한다. 기존 시안은 폐기하거나 수정하지 않는다.

## 1. 현재 경기 화면과 소스 구조

### 1.1 화면 흐름

```text
로비 %Lobby (route: auto / manual / match)
  └ main.gd _on_play_match_pressed(mode)
      └ PlayMatchScreen  scenes/match/play_match_screen.tscn + scripts/ui/play_match_screen.gd
          ├ 자동 관전: %Spectator = SpectatorView (spectator_view.tscn/.gd)
          │     ├ %Situation, %EventBadge/%PlayHighlight
          │     ├ %RunnerField = runner_field.gd (stadium_view, immersive)  ← 구장·수비·주자·공
          │     ├ %BatterCard / %PitcherCard (player_card_view.gd)
          │     └ %LogToggle / %LogPanel
          ├ %LiveControls(%Auto %PauseResume %Speed %Next %Finish %ChangeTactics), %Offer, %Start, %Back
          ├ 종료: %Body/%BoxScore(%ResultRibbon %Result %FinalScore %MatchGold %MatchGrowth %Records)
          └ 직접 타격: _take_control() → AutoMatch.begin_direct() → DirectMatch
                scenes/batting/direct_match.tscn + batting_screen.gd (live_only)
                ├ %Dashboard(%AwayScore %HomeScore %MatchContext %Players %Count %LiveRunners)
                ├ %Field = batting_field.gd
                │     ├ 구장 텍스처 (stadium_art.gd, outdoor_sunset)
                │     ├ DiamondActors (SubViewport 3D: cobalt_batter.glb, crimson_pitcher.glb)
                │     ├ 스트라이크 존·공·타구 (batted_trajectory.gd)
                │     └ BattingEffect (batting_effect.gd, data/ui/batting_effects.json)
                └ %ActionDeck(%Signature %AbilityAction %Charge %Swing %Next %Pause %AutoContinue %Back)
                결과: appearance_completed → AutoMatch.submit_direct() → 경기 화면 복귀
```

### 1.2 파일 역할과 소유

| 파일 | 줄 수 | 역할 | 소유 |
| --- | ---: | --- | --- |
| `scripts/services/auto_match.gd` | 542 | 경기 진행, 이벤트 기록, 직접 타격 티켓 | Codex |
| `scripts/domain/match_state.gd`, `plate_appearance_engine.gd` | - | 규칙, 확률, 주자 전이 | Codex |
| `scripts/domain/batting_practice.gd` | 314 | 투구·스윙 판정, 카운트 | Codex |
| `data/config/*.json` | - | 경기·타격·확률 밸런스 | Codex |
| `scripts/ui/play_match_screen.gd` + `.tscn` | 673 / 317 | 경기 화면 조정, 타이머, 오퍼, 결과 | 공유 (연결부만) |
| `scripts/ui/spectator_view.gd` + `.tscn` | 52 | 관전 표시 | 아트/UI |
| `scripts/ui/runner_field.gd` | 218 | 구장, 수비, 주자, 공 그리기 | 아트/UI |
| `scripts/ui/batting_screen.gd` + `direct_match.tscn` | 526 | 직접 타격 화면, 시계, 입력 | 공유 (연결부만) |
| `scripts/ui/batting_field.gd` | 333 | 타격 필드 렌더링, 카메라 | 아트/UI |
| `scripts/ui/diamond_actors.gd` + `.tscn` | 103 | 3D 타자·투수 합성 | 아트/UI |
| `scripts/ui/batting_effect.gd`, `batted_trajectory.gd`, `motion_track.gd`, `stadium_art.gd` | 124 / 35 / 82 / 26 | 효과, 타구, 프레임, 구장 좌표 | 아트/UI |
| `data/ui/*.json` | - | 연출 전용 수치 | 아트/UI |

### 1.3 화면이 받는 데이터

화면은 아래 값만 읽는다. 새 설계도 이 값만 사용한다.

| 출처 | 값 |
| --- | --- |
| `AutoMatch.state()` | `match_id, status, inning, half, outs, bases[3], batter_id, pitcher_id` |
| `AutoMatch.recent_events()[0]` | `outcome, batter_id, pitcher_id, inning, half, runs, scorers, bases_before, bases_after, half_ended, signature_abilities?, source?` |
| `AutoMatch.team_state(side)` | `name, batting_order, pitcher_id, inning_runs, records[card_id]` |
| `records[card_id]` (타자) | `plate_appearances, at_bats, hits, home_runs, runs_batted_in, runs, walks, strikeouts` |
| `records[pitcher_id]` (투수) | `batters_faced, outs_recorded, hits_allowed, home_runs_allowed, runs_allowed, strikeouts` |
| `AutoMatch` 기타 | `phase, speed, tick_seconds(), plate_appearances, score(side), player_name(id), result(), pending_offer()` |
| `BattingPractice.pitch` | `type, speed_kmh, flight, target` |
| `BattingPractice.last` | `kind(ball·called_strike·swinging_strike·foul·ball_in_play), timing(perfect·early·late), outcome, contact_at, flight_time` |

결과 종류는 `strikeout, walk, out, single, double, triple, home_run` 7개다. 엔진에는 타구 방향·비거리·타구 속도·투구 수·좌우 타석 정보가 없다. 화면에 이런 수치를 기록처럼 표시하지 않는다.

### 1.4 현재 화면

실제 Godot 4.7.2 실행 화면이다 (`tests/match_capture.gd`, 720×1280).

![자동 관전: 시작, 2루타, 기록 펼침, 종료](pb-art-002/current-sheet-auto.jpg)

![직접 타격: 준비, 투구, 접촉, 결과](pb-art-002/current-sheet-direct.jpg)

![360×800·폴더블 펼침 화면](pb-art-002/current-sheet-sizes.jpg)

| ID | 화면 | 문제 |
| --- | --- | --- |
| S1 | 관전 | 무대가 화면 높이의 약 42%(약 535px). 가로 원본 1672×941을 넣어 외야가 좁고, 360×800에서는 흐린 배경이 위아래로 겹쳐 보인다. |
| S2 | 관전 | 수비 9명이 모두 `sd_pitcher_head.svg`(빨간 모자)라 공수 팀을 구분할 수 없다. 타석의 타자는 그리지 않는다. |
| S3 | 관전 | 점수판은 두 줄 텍스트와 16px 이닝 표다. 아웃은 `%Situation` 문장에만 있고, `%Phase`("경기 중")와 중복된다. |
| S4 | 관전 | 결과 배지는 모든 결과가 같은 크기이고, 볼넷·일반 아웃은 표시하지 않는다. 배지가 전광판을 가린다. |
| S5 | 관전 | 조작 버튼 6개가 세로로 쌓이고, 비활성 `전술 변경`은 버튼 테두리 없이 글자만 남는다. |
| S6 | 종료 | 선수 기록이 한 줄 텍스트 나열이다. |
| D1 | 직접 | 포수 뒤 시점과 투수·타자 배치는 승인 레퍼런스(`art-reference-r2/02-gameplay-camera`)와 맞는다. 유지한다. |
| D2 | 직접 | 포수·심판이 없어 홈 플레이트 앞이 비고, 공이 들어가는 곳이 없다. |
| D3 | 직접 | 360×800에서 타자가 왼쪽 가장자리에서 잘린다. |
| D4 | 직접 | 접촉 효과는 가는 원과 글자뿐이고, 안타·홈런 뒤 공이 어디로 갔는지 보이지 않는다. |
| D5 | 직접 | BSO 램프가 21px 글꼴 안의 문자 원이라 작다. |
| D6 | 공통 | 관전은 실내 와이드, 직접 타격은 노을 야외 구장이라 같은 경기 안에서 구장이 바뀐다. |

## 2. 타자·투수·포수와 야구장 배치

![배치 좌표와 현재 문제](pb-art-002/wf-05-placement.jpg)

### 2.1 좌표 기준

| 요소 | 중계 시점 (구장 원본 정규화) | 포수 뒤 시점 (필드 영역 정규화) | 크기 |
| --- | --- | --- | --- |
| 홈 플레이트 | (0.500, 0.868) 기존 | (0.50, 0.86) 신규, 현재 0.924 | - |
| 투수판 | (0.500, 0.723) 기존 | 구장별 `mound` 좌표 | 직접: 필드 높이 17% |
| 타자 발 기준 | (0.468, 0.862) 신규 | (0.27, 0.95) | 직접: 필드 높이 42%, 관전: 너비 6.5% |
| 포수 | (0.500, 0.935) 기존, 웅크린 자세로 교체 | (0.50, 1.00) 전경, 헬멧 상단 0.89 | 직접: 타자의 1.25배 축척 |
| 심판 | (0.505, 0.985) 신규 | 표시하지 않음 (존을 가림) | 관전: 너비 5% |
| 수비 7명·주자 | 기존 `auto_dome_layout.json` | - | 너비 4.9% |
| 스트라이크 존 | - | 중심 (0.50, 0.73), 크기는 엔진 `zone_half()` | - |

### 2.2 배치 규칙

- 직접 타격에서 타자 배트 끝과 몸은 존 왼쪽 경계보다 2% 이상 왼쪽에 둔다. 360×800에서도 발 기준점이 화면 안(0.20 이상)에 있도록 축척을 `min(높이, 너비×1.42)`로 계산한다. 현재 `batting_field.gd`의 2D 계산과 같은 방식이다.
- 포수는 헬멧과 어깨만 보이게 화면 하단에 붙인다. 플레이트 앞쪽 절반은 보이게 둔다. 미트는 릴리스 후 비행 시간의 40% 시점부터 `pitch.target`으로 이동한다.
- 관전 화면에서 수비는 수비 팀 색, 타자와 주자는 공격 팀 색을 쓴다. 투수·포수·타자는 다른 수비수보다 1.3배 크게 그린다.
- 엔진에 좌우 타석 정보가 없으므로 모든 타자를 우타로 그린다. Codex가 `bats` 값을 추가하면 좌우 반전 좌표를 같은 표에 넣는다.
- 구장은 경기마다 하나로 고정한다. 관전과 직접 타격이 같은 구장의 두 시점을 쓰도록 `data/ui/stadiums/<id>.json`에 두 시점 좌표를 함께 둔다. 첫 구장은 기존 `indoor_wide`(중계)와 신규 돔 포수 뒤 시점 배경을 짝으로 한다.

## 3. PB-ART-001 캐릭터 아트 디렉션 확인

Claude 문서 「PB-ART-001 대표 타자 캐릭터 시안 3종 아트 디렉션」(2026-12-06)을 읽기만 했다. 이 문서는 이미지가 아니라 생성 프롬프트와 규칙이며, 승인 전까지 게임 코드·에셋 교체·애니메이션을 진행하지 않는다고 적혀 있다.

| 시안 | 역할 | 체형 | 색 | 대표 자세 | 이펙트 층 |
| --- | --- | --- | --- | --- | --- |
| A 강태양 (BLAZE) | 4번 슬러거 | 2.5등신, 가장 다부짐 | 크림슨·화이트·오렌지 골드, 55번 | 풀스윙 폴로스루 | 붉은 충격파·불티 |
| B 한별 (NOVA) | 대표 마스코트 | 2.3등신 표준 | 네이비·화이트·골드, 1번 | 타격 준비 | 골드 별가루 |
| C 서이현 (ECLIPSE) | 교타 천재, 시그니처 | 2.2등신, 가장 날렵 | 블랙·골드·화이트, 0번 | 한 손 폴로스루 | 검은 잔상·골드 번개 |

### 3.1 경기 화면에 그대로 가져오는 규칙

- 비율 2.2~2.5등신, 머리+헬멧 45%, 손·신발 1.3~1.5배.
- 바깥 외곽선 두껍게(1024px 기준 8~10px), 안쪽은 절반. 512px 프레임은 4~5px.
- 셀 셰이딩 3단(기본·그림자 2·하이라이트 1), 그림자는 남보라 쪽으로 이동.
- 헬멧 뒷면에 엠블럼과 등번호. 경기 시점은 포수 뒤 3/4라 이 면이 가장 많이 보인다.
- 이펙트는 몸 뒤 별도 층. 배트 궤적은 배트 뒤쪽으로 흐른다.
- 팔이 얼굴과 등번호를 완전히 가리지 않는 본 애니메이션용 기본 시트.
- 표정 4종(기합, 이 악물기, 윙크 미소, 놀람)은 홈런·삼진 컷인에 쓴다.

### 3.2 현재 게임 에셋과의 차이 (결정 필요)

| 항목 | 현재 실전 | PB-ART-001 | 제안 |
| --- | --- | --- | --- |
| 애니메이션 방식 | 3D glb 리그 (`cobalt_batter`, `crimson_pitcher`), 연습은 2D 9프레임 | 2D 본 애니메이션 전제, 부위 분리 | 승인 후 Godot 기본 `Skeleton2D` + `AnimationPlayer` 컷아웃으로 전환. 승인 전에는 3D 유지 |
| 유니폼 색 | 타자 남색·민트, 투수 보르도·크림 (PB-017A) | 캐릭터별 고정 색 | 경기에서는 구단 색 팔레트(기본·보조·포인트 마스크)로 칠하고, 얼굴·헤어·헬멧 엠블럼·배트·이펙트는 캐릭터 고유값 유지. 컷인에서만 고유 유니폼 허용 |
| 시점 | 3D 모델 후방 | 원화는 정면 3/4 | 승인 후 확장 단계의 "타격 시점 뒷모습"을 실전 필수 에셋으로 지정 |
| 데이터 연결 | 시그니처 선수 6명 (fire·gold·wind·ice·lightning·shadow) | 신규 캐릭터 3명 | 선수 데이터는 바꾸지 않는다. 스킨 등록표에서 `player_id`로 연결하며 대상은 사용자가 고른다 |
| 이펙트 | `batting_effects.json` 6종 | 캐릭터별 3종 | 기존 6종 유지, `BLAZE`·`NOVA`·`ECLIPSE` 프리셋을 추가만 한다 |

R3 후보 프레임(`art-assets-r3`)과 R2 스프라이트 띠는 문서상 미승인이다. 이번 설계도 실전 교체 대상으로 쓰지 않는다.

## 4. 경기 연출 설계

### 4.1 원칙

- 연출은 엔진이 결과를 확정한 뒤 재생한다. 판정, 기록, 난수, 저장에 관여하지 않는다.
- 연출용 변화(방향, 수비 반응, 불꽃 위치)는 `hash(match_id, plate_appearances)` 시드로 고른다. 엔진 RNG와 전역 `randf()`를 쓰지 않는다. 같은 경기는 같은 연출이 나온다.
- 자동 관전 컷에는 구종·구속·볼카운트를 표시하지 않는다. 엔진에 없는 값이다. 직접 타격에서만 실제 `pitch` 값을 표시한다.
- 기존 설정을 따른다. `effects` 끔: 섬광·입자·카메라 이동 없이 배너만, 시간 ×0.6. `shake` 끔: 흔들림만 제거. `vibration` 끔: 진동 제거.
- 컷은 0.6초 이후 무대를 탭하면 건너뛴다. 4배속과 즉시 완료는 지금처럼 동작 없이 확정 스냅샷만 보여 준다.

### 4.2 투구 (직접 타격, 관전 결정구 컷 공통)

| 구간 | 시간 | 연출 | 기존 값 |
| --- | --- | --- | --- |
| 세트 | 0–150ms | 투수 세트, 포수 미트 정면 | `preparation` 0.65s 중 |
| 무릎 들기·스트라이드 | 150–490ms | 앞발 착지 76% 시점 | PB-017C 규칙 유지 |
| 릴리스 | 490–650ms | 손 위치 흰 섬광 60ms | 릴리스 앵커 유지 |
| 비행 | `pitch.flight` (0.45–0.80s) | 공 지름 0.007h→0.020h, 바닥 그림자, 직구 잔상 2개 | 기존 |
| 미트 이동 | 비행 40% 이후 | 포수 미트가 `target`으로 이동 | 신규 |
| 포구 | 도착 | 미트 반동 6px, 먼지 1회, 소리 `mitt` (신규 합성음) | 신규 |
| 판정 표시 | +120ms | 스트라이크·볼 글자 도장, BSO 램프 180ms 맥동 | 램프는 기존 색 |

### 4.3 타격

| 접촉 | 정지 | 섬광 | 링·입자 | 카메라 | 진동 | 소리 |
| --- | --- | --- | --- | --- | --- | --- |
| 정타 (perfect) | 45ms (기존 설정) | 흰색 α0.35, 1프레임 | 링 + 16개 | 1.045배 펀치 | 38ms | `perfect` |
| 빠름·늦음 (early·late) | 없음 | 없음 | 링 + 8개 | 없음 | 22ms | `good` |
| 파울 | 없음 | 없음 | 작은 불꽃 5개 | 타구 방향 0.1h 추적 | 22ms | `contact` |
| 헛스윙 | 없음 | 없음 | 배트 바람 잔상 | 없음 | 없음 | `miss` |

입력은 즉시 판정하고, 화면 속 배트·공·효과는 스윙 시작 45ms 뒤 만난다 (PB-017A 규칙 유지).

### 4.4 결과별 연출과 시간

| 결과 | 컷 구성 | 1배속 | 2배속 | 배너 | 색 |
| --- | --- | ---: | ---: | --- | --- |
| 삼진 | 결정구 → 포구 → "삼진" 도장, 타자 고개 숙임 | 1.6s | 0.8s | 중 | `#ff8990` |
| 볼넷 | 결정구(볼) → 타자 1루로 걷기 | 2.0s | 0.8s | 소 | `#cfe3ff` |
| 일반 아웃 | 결정구 → 중계 시점, 수비수 포구 자세 | 2.4s | 0.9s | 소 | `#ffffff` |
| 안타 | 결정구 → 중계 시점 땅볼·라인드라이브, 주자 진루 | 2.6s | 1.0s | 중 | `#8fedc8` |
| 2루타·3루타 | 결정구 → 중계 시점 외야 사이, 주자 2·3루 | 3.0 / 3.3s | 1.4s | 대 | `#8fedc8` |
| 홈런 | 4.5 시퀀스 | 3.2s | 1.6s | 특대 | `#ffd679` |

`플레이트 그룹`의 타자는 결과가 나온 뒤 주자로 바뀐다. 주자 이동은 기존 `bases_before → bases_after`, `scorers` 경로를 그대로 쓴다.

예상 경기 길이는 PB-009 관측값(경기당 80.3타석, 삼진 22.0%·볼넷 8.1%·아웃 44.9%·1루타 14.9%·2루타 5.4%·3루타 0.5%·홈런 4.2%)으로 계산했다. 1배속은 타석당 평균 2.29초, 공수 교대 포함 약 3분 20초다. 현재는 약 1분(0.7초 × 80타석)이다. 2배속은 결정구 컷을 주요 타석(득점권 주자, 장타, 홈런, 9회 이후, 동점·역전 상황)에만 넣어 약 1분 30초를 목표로 한다.

### 4.5 홈런 시퀀스

![홈런 연출 스토리보드](pb-art-002/wf-03-homerun.jpg)

| 시간 (1배속) | 연출 |
| --- | --- |
| 0–120ms | 정타 정지 45ms, 흰 섬광, 카메라 펀치, 진동 38ms |
| 120–700ms | 포수 뒤 시점에서 카메라가 공을 따라 올라가며 0.92배 줌아웃, 금색 잔상 3개 |
| 700–1300ms | 중계 시점으로 전환, 담장 통과 섬광, 전광판 영역에 홈런 화면, 불꽃(공격 팀 색) |
| 1300–2400ms | 타자 컷인(기합 표정)이 왼쪽에서 들어오고, 하단 배너에 "홈런!", 선수 이름, 실제 득점, 이번 경기 n호(`records.home_runs`) |
| 2400–3200ms | 중계 시점에서 주자들이 홈인, 점수판 숫자 올림 |

비거리, 타구 속도, 시즌 n호는 엔진·기록에 없으므로 표시하지 않는다.

### 4.6 기타 순간

- 득점: 주자가 홈을 밟을 때 "+1"이 떠오르고 점수판 숫자가 0.3초 동안 굴러 바뀐다.
- 공수 교대 (`half_ended`): 0.9초 띠 배너 "3회 초 종료", 수비·공격 색 교체.
- 끝내기: 경기 종료이고 마지막 이벤트가 말 공격 득점이면 "끝내기" 배너와 결과 화면 칩.
- 필살기: 기존 `SignatureBanner`를 유지하고, 승인된 캐릭터면 캐릭터 이펙트 층을 컷인 뒤에 깐다.

## 5. 세로 모바일 UI 구성

### 5.1 자동 관전

![자동 관전 와이어프레임](pb-art-002/wf-01-spectator.jpg)

| 영역 | 720×1280 위치 | 내용 | 기존 노드 |
| --- | --- | --- | --- |
| 점수 바 | 0–104px | 엠블럼, 약칭, 점수, 이닝, 아웃 점. 탭하면 이닝별 점수판 | `%ScoreBoard %Score %Innings` |
| 무대 | 114–842px (57%) | 세로 중계 배경, 수비·타석·주자, 결정구 컷이 같은 영역에서 교차 전환 | `%Spectator %RunnerField` |
| 결과 배너 | 무대 상단 0.36 | 결과별 크기·색, 한 타석에 한 번 | `%EventBadge %PlayHighlight` |
| 중계 자막 | 852–922px | 최근 1건. 탭하면 기록 시트 | `%Log %LogToggle %LogPanel` |
| 매치업 | 932–1046px | 타자 오늘 기록, 투수 상대 타자·삼진 | `%BatterCard %PitcherCard` |
| 주 조작 | 1060–1150px | 일시 정지, 배속, 즉시 완료 | `%PauseResume %Speed %Finish` |
| 보조 조작 | 1162–1226px | 전술, 경기 기록, 나가기 | `%ChangeTactics %Back` |

`%Phase`와 `%Situation`은 테스트가 읽으므로 노드를 남기고, 화면에서는 점수 바 안의 작은 상태 줄로 옮긴다.

### 5.2 직접 타격

![직접 타격 와이어프레임](pb-art-002/wf-02-direct.jpg)

| 영역 | 720×1280 위치 | 내용 |
| --- | --- | --- |
| HUD | 0–104px | 점수, 이닝, BSO 램프(지름 20px 이상), 아웃, 주자 다이아 (`%LiveRunners`) |
| 필드 | 112–1000px | 포수 뒤 시점, 구종·구속 배지 오른쪽 위, 결과 토스트 y 0.20–0.27 |
| 존 금지 영역 | 존 주변 0.05h | 배지·토스트·효과 글자를 두지 않는다 |
| 조작부 | 1010–1270px | 왼쪽 필살기와 게이지(192×148), 오른쪽 타격(456×148), 아래 보조 3개(64px) |

타격 버튼은 지금처럼 누르는 순간 반응(`ACTION_MODE_BUTTON_PRESS`)을 유지한다. 오른손 엄지 영역으로 옮기고 높이를 105px에서 148px로 늘린다.

### 5.3 경기 결과

![경기 결과 와이어프레임](pb-art-002/wf-04-result.jpg)

결과 리본은 `art/r5/results`를 재사용하고 글자는 글꼴로 넣는다. 선수 기록은 텍스트 나열 대신 `타자 기록 / 투수 기록` 탭과 표로 바꾼다. 강조 선수는 실제 기록(안타, 타점) 순으로 고르고 기준을 표에 적는다. 보상은 저장 성공 후에만 보인다 (기존 규칙).

### 5.4 화면 크기별 규칙

| 화면 | 규칙 |
| --- | --- |
| 360×800 | 720 기준 0.5배 축척, 무대 최소 55%. 매치업은 한 줄 요약으로 접는다 |
| 720×1280 | 기준 |
| 폴더블 커버 720×1840 | 남는 높이는 무대에 준다(최대 65%). 자막 2줄 |
| 폴더블 펼침 1068×1280 | 중앙 열 최대 820px (`Tokens.MAX_WIDTH`), 양옆은 구장 흐림 배경 |

모든 터치 대상은 64px 이상(`Tokens.TARGET`)이고, 비활성 버튼도 버튼 모양을 유지한다. 하단 제스처 바 영역은 비운다.

## 6. 필요한 캐릭터·배경 에셋

우선순위: P0은 1차 구현에 필요하고, 없으면 기존 에셋으로 임시 대체한다. 모든 이미지는 RGBA PNG, 투명 배경이고, 글자는 이미지에 넣지 않는다.

### 6.1 캐릭터

| ID | 에셋 | 내용 | 규격 | 우선 | 현재 대체 |
| --- | --- | --- | --- | --- | --- |
| C1 | 타자 후방 3/4 컷아웃 | 헬멧(뒷면 엠블럼·등번호), 헤어 3종, 몸통, 위·아래팔 좌우, 장갑 손, 골반, 허벅지·정강이 좌우, 스파이크, 배트 | 부위별 PNG, 1024 캔버스, 공통 원점 | P1 (승인 후) | 3D `cobalt_batter.glb` |
| C2 | 타자 동작 | 대기(2.25s 반복), 로드, 스트라이드, 가속, 접촉, 팔로스루, 복귀, 헛스윙 휘청, 1루 출발 | 키 프레임 + `bat_contact`, `rear_shoe` 좌표 | P1 | 3D 타임라인 |
| C3 | 투수 정면 3/4 동작 | 세트, 무릎 들기, 스트라이드, 팔 회전, 릴리스, 팔로스루, 복귀, 삼진 주먹, 피홈런 고개 숙임 | `pitch_hand` 좌표 | P1 | 3D `crimson_pitcher.glb` |
| C4 | 포수 후방 | 웅크림 대기, 미트 9방향(또는 미트 IK), 포구 반동 | 512 캔버스, `mitt` 좌표 | P0 | 없음 (신규 필수) |
| C5 | 심판 (중계용) | 대기, 스트라이크 콜 | 96 캔버스 | P2 | 없음 |
| C6 | 중계용 미니 SD | 수비 대기·준비·달리기 4프레임·포구(뜬공·땅볼)·송구, 주자 달리기 4프레임·슬라이딩, 타석 타자 대기·스윙 3프레임, 포수 웅크림, 투수 와인드업 3프레임 | 128 캔버스, 발 기준점 | P0 | `sd_pitcher_head.svg`, `sd_diamond_runner.svg` |
| C7 | 팀 색 마스크 | C1–C6 유니폼·헬멧의 기본·보조·포인트 채널 | 원본과 같은 크기 | P0 | 없음 |
| C8 | 컷인 전신·표정 | 대표 캐릭터 전신 + 표정 4종 | 1024×1280 | P1 (PB-ART-001 승인 후) | 선수 카드 초상 `assets/cards` |

### 6.2 배경·구장

| ID | 에셋 | 내용 | 규격 | 우선 | 현재 대체 |
| --- | --- | --- | --- | --- | --- |
| B1 | 세로 중계 시점 배경 | 다이아몬드와 외야 전체가 세로 무대에 들어가는 높은 시점. 하늘·관중·전광판·담장·그라운드·전경 관중 층 분리 | 1080×1150, 층별 PNG + 좌표 JSON | P0 | `indoor_wide.webp` 가로 크롭 |
| B2 | 포수 뒤 시점 배경 | B1과 같은 구장. 플레이트가 0.86 높이에 오는 구도. 하늘·관중·전광판·담장·그라운드 분리 | 1080×1350 | P0 | `outdoor_sunset.webp` |
| B3 | 전광판 화면 | 홈런·삼진·득점용 화면 텍스처 (글자 없음, 문양만) | 전광판 영역 비율 | P1 | 없음 |
| B4 | 관중 반복 | 2프레임 응원 루프 띠 | 구장 너비 | P2 | 없음 |
| B5 | 두 번째 구장 | 야외 노을 구장의 B1·B2 짝 | B1·B2와 같음 | P2 | `outdoor_sunset.webp` |

### 6.3 UI·이펙트

| ID | 에셋 | 내용 | 우선 | 현재 대체 |
| --- | --- | --- | --- | --- |
| U1 | 점수 바·HUD 패널 | 9분할 패널, BSO 램프, 아웃 점, 주자 다이아 | P0 | `assets/ui/approved` 패널, 코드 그리기 |
| U2 | 결과 배너 판 | 소·중·대·특대 4단, 글자 없음 | P0 | `Tokens.panel` |
| U3 | 판정 도장 판 | 스트라이크·볼·삼진·볼넷용 판 | P1 | 코드 그리기 |
| U4 | 엠블럼 | 리그 화면의 `league_art.gd` Emblem 재사용 | P0 | 있음 |
| E1 | 타격 이펙트 시트 | 섬광, 충격 링, 불꽃 8·16개, 먼지, 공 잔상 | P1 | `batting_effect.gd` 코드 그리기 |
| E2 | 불꽃놀이·꽃가루 | 3색 팔레트 교체 가능 | P1 | 없음 |
| E3 | 캐릭터 이펙트 | BLAZE 충격파·불티, NOVA 별가루, ECLIPSE 잔상·번개 | P1 (승인 후) | 기존 6 프리셋 |
| A1 | 합성음 | `mitt`, `crowd`, `fanfare` 큐를 `Presentation.SoundBank`에 추가 | P2 | 기존 합성음 |

### 6.4 제작 공통 규격

- 외곽선·셀 셰이딩·비율은 PB-ART-001 3.1을 따른다.
- 프레임 메타데이터는 기존 `data/ui/motion_tracks.json` 형식(`texture, duration_ms, ground_anchor, event, bat_contact, pitch_hand, rear_shoe`)을 확장하고, 포수용 `catcher` 역할과 `mitt` 좌표를 추가한다.
- 구장 좌표는 이미지 픽셀이 아니라 0–1 정규화 좌표로 기록한다.
- 출처와 사용권은 `docs/ASSET_LICENSES.md`에 에셋별로 기록한다. AI 생성 원화는 상용 사용권 확인 전 배포 빌드에 넣지 않는다.

## 7. 수정 대상 파일과 인터페이스

### 7.1 소유 경계

| 구분 | 파일 | 규칙 |
| --- | --- | --- |
| Codex 전용 (수정 금지) | `scripts/domain/*`, `scripts/services/*`, `scripts/infrastructure/*`, `data/config/*`, `data/players/*`, 저장 코덱, 로직 테스트 | 읽기만 한다 |
| 아트/UI 신규 | `scripts/ui/match/*`, `data/ui/match_presentation.json`, `data/ui/stadiums/*.json`, `data/ui/character_skins.json`, `assets/characters/match/*`, `assets/stadiums/<venue>/*`, `tests/match_presentation_test.gd`, `tests/match_capture.gd` | Codex는 수정하지 않는다 |
| 아트/UI 기존 | `spectator_view.*`, `runner_field.gd`, `batting_field.gd`, `diamond_actors.*`, `batting_effect.gd`, `batted_trajectory.gd`, `stadium_art.gd`, `data/ui/batting_effects.json` | 공개 메서드와 노드 이름 유지 |
| 공유 (연결부만) | `play_match_screen.gd/.tscn`, `batting_screen.gd`, `direct_match.tscn` | 아래 7.3의 연결부 외에는 바꾸지 않는다. 같은 시기 Codex 수정이 있으면 먼저 병합 순서를 정한다 |

### 7.2 신규 모듈

```gdscript
# scripts/ui/match/match_director.gd — 확정 이벤트를 연출 계획으로 바꾸고 재생 시간을 관리한다.
extends Node
signal cue_started(cue: Dictionary)
signal cue_finished(cue: Dictionary)

func configure(settings: Dictionary, options: Dictionary) -> void   # match_presentation.json, Presentation.options
static func plan(event: Dictionary, snapshot: Dictionary, records: Dictionary,
		speed: int, settings: Dictionary) -> Dictionary                # 순수 함수, 같은 입력이면 같은 결과
func play(cue: Dictionary) -> void
func skip() -> void
func is_playing() -> bool
func hold_seconds() -> float                                           # 남은 재생 시간, 0이면 다음 타석 진행 가능
```

`plan()`이 돌려주는 계획:

```json
{
  "pa": 37, "seed": 1849201, "outcome": "double", "speed": 1,
  "shots": [
    {"kind": "pitch_cut", "seconds": 1.4, "result": "ball_in_play"},
    {"kind": "field", "seconds": 1.6, "destination": "LF", "trajectory": "line"}
  ],
  "banner": {"text_key": "DOUBLE", "size": "large", "color": "#8fedc8"},
  "scorers": ["card-…"], "runs": 1, "half_ended": false, "walk_off": false
}
```

| 모듈 | 공개 함수 | 역할 |
| --- | --- | --- |
| `scripts/ui/match/match_hud.gd` | `show_state(state, away, home)`, `show_count(balls, strikes, outs)`, `roll_score(side, value)` | 점수 바, 아웃, BSO |
| `scripts/ui/match/broadcast_field.gd` | `show_snapshot(match_id, play, bases, labels, event, animate_seconds)`, `clear_motion()`, `static visual_destination(event)`, `play_shot(shot)` | `runner_field.gd`의 중계 시점 그리기를 대체. 기존 세 함수 이름과 인자 유지 |
| `scripts/ui/match/pitch_cut.gd` | `play(shot, batter_skin, pitcher_skin)` | 기존 `batting_field.gd`를 재생 전용 소스로 구동. 판정 객체를 만들지 않는다 |
| `scripts/ui/match/replay_pitch.gd` | `pitch, phase, last, paused`, `sample(t)`, `preparation()`, `zone_half()`, `strike_hint()`, `in_zone(p)` | `BattingPractice`와 같은 읽기 멤버를 가진 연출용 소스 |
| `scripts/ui/match/highlight_overlay.gd` | `play_banner(kind, text, size, color)`, `play_home_run(info)`, `play_inning_change(info)` | 배너, 홈런 컷인, 공수 교대 |
| `scripts/ui/match/character_skins.gd` | `skin_for(player_id, side) -> Dictionary` | `character_skins.json` 조회, 팀 색 적용. 카드 인스턴스 ID가 아니라 선수 원본 ID 기준 |
| `scripts/ui/match/match_result_view.gd` | `show_result(result, away, home, records)` | 결과 리본, 점수, 이닝 표, 기록 탭 |

### 7.3 공유 파일 연결부

| 파일 | 변경 | 규모 |
| --- | --- | --- |
| `play_match_screen.gd` | `_schedule()`의 대기 시간을 `maxf(_game.tick_seconds(), _director.hold_seconds())`로 바꾼다. `_refresh()`에서 최신 이벤트를 `_director`에 넘긴다. `_on_timeout()`에서 재생 중이면 다시 예약만 한다. 즉시 완료·4배속·숨김 처리 경로는 그대로 | 약 20줄 |
| `play_match_screen.tscn` | `%Spectator` 안의 배치와 하단 조작부 배치를 바꾼다. 기존 고유 노드 이름은 모두 유지 | 씬 배치 |
| `batting_field.gd` | `render(game: Practice, …)`의 형식을 읽기 멤버만 쓰는 `Object`로 넓히고, 포수 전경 그리기와 구장 JSON 좌표를 추가 | 약 40줄 |
| `batting_screen.gd` | `_show_contact()`에서 홈런이면 `highlight_overlay.play_home_run()` 호출. 판정·티켓·시계 코드는 수정하지 않는다 | 약 10줄 |

### 7.4 데이터 파일

```json
// data/ui/match_presentation.json
{
  "schema_version": 1,
  "skip_after_seconds": 0.6,
  "effects_off_scale": 0.6,
  "cut_rules": {"1": "all", "2": "key", "4": "none"},
  "outcomes": {
    "strikeout": {"seconds": [1.6, 0.8], "banner": "medium", "color": "#ff8990", "cue": "miss"},
    "walk":      {"seconds": [2.0, 0.8], "banner": "small",  "color": "#cfe3ff", "cue": "contact"},
    "out":       {"seconds": [2.4, 0.9], "banner": "small",  "color": "#ffffff", "cue": "contact"},
    "single":    {"seconds": [2.6, 1.0], "banner": "medium", "color": "#8fedc8", "cue": "hit"},
    "double":    {"seconds": [3.0, 1.4], "banner": "large",  "color": "#8fedc8", "cue": "hit"},
    "triple":    {"seconds": [3.3, 1.4], "banner": "large",  "color": "#8fedc8", "cue": "hit"},
    "home_run":  {"seconds": [3.2, 1.6], "banner": "huge",   "color": "#ffd679", "cue": "home_run"}
  },
  "inning_change_seconds": 0.9,
  "replay_pitch": {"speed_kmh": [140, 150], "flight": [0.55, 0.50]}
}
```

```json
// data/ui/stadiums/dome.json
{
  "schema_version": 1,
  "broadcast": {"texture": "res://assets/stadiums/dome/broadcast.png",
    "bases": [[0.729, 0.733], [0.5, 0.662], [0.274, 0.733], [0.5, 0.868]],
    "fielders": {"P": [0.5, 0.723], "C": [0.5, 0.935], "1B": [0.768, 0.694]},
    "batter_box": [0.468, 0.862], "umpire": [0.505, 0.985], "fence_y": 0.58, "scoreboard": [0.40, 0.20, 0.20, 0.10]},
  "plate_cam": {"texture": "res://assets/stadiums/dome/plate.png",
    "plate": [0.5, 0.86], "mound": [0.5, 0.50], "batter_foot": [0.27, 0.95], "catcher": [0.5, 1.0],
    "zone_center": [0.5, 0.73], "pitcher_height": 0.17, "batter_height": 0.42}
}
```

```json
// data/ui/character_skins.json
{
  "schema_version": 1,
  "default": {"batter": "cobalt_3d", "pitcher": "crimson_3d", "mini": "sd_mini_v1"},
  "players": {}
}
```

`players`는 PB-ART-001 승인 후 `{"<player_id>": {"batter": "nova_2d", "effect": "NOVA"}}` 형태로 채운다. 지금은 비워 두어 동작이 바뀌지 않는다. 기존 `auto_dome_layout.json`과 `stadium_art.gd` 상수는 새 구장 JSON이 검증될 때까지 남겨 둔다.

### 7.5 유지해야 하는 노드와 함수

기존 테스트(`smoke_test`, `presentation_test`, `match_intervention_test`, `live_batting_motion_test`)가 아래 이름을 사용한다. 배치는 바꾸되 이름·형식·의미는 유지한다.

- 경기 화면: `%PlayTimer %ScoreBoard %Score %Innings %Phase %Spectator %Body %Content %TacticsStatus %EarlierInnings %Stranded %BoxScore %ResultRibbon %Result %FinalScore %RewardPanel %MatchGold %MatchGrowth %Records %LiveControls %Auto %PauseResume %Speed %Next %Finish %ChangeTactics %Mode %Offer %OfferDetails %TakeControl %AutoContinue %OfferFinish %Start %Back`
- 관전: `%Situation %RunnerField %EventBadge %PlayHighlight %Participants %BatterCard %PitcherCard %LogToggle %LogPanel %Log %MatchDetails`
- 직접 타격: `%Play %Dashboard %AwayScore %HomeScore %MatchContext %Players %Count %LiveRunners %Field %PitchBadge %PitchReadout %ResultBadge %Message %ActionDeck %Signature %AbilityAction %Charge %Swing %Next %Pause %AutoContinue %Back`
- 함수: `PlayMatchScreen._refresh/_schedule/_on_timeout/_back/_take_control/launch_mode/select_mode/setup`, `BattingScreen._swing/_render/_process/_record/setup_match`, `BattingField.contact_position/render`, `BattingEffect.show_contact/shake/camera_scale`, `RunnerField.show_snapshot/clear_motion/visual_destination`

### 7.6 Codex 요청 사항

필수 요청은 없다. 아래는 있으면 연출 정확도가 오르는 선택 항목이며, 기존 키는 바꾸지 않는 추가만 요청한다.

| ID | 요청 | 용도 |
| --- | --- | --- |
| R1 | 이벤트에 `pa`(경기 내 타석 번호), `outs_after` 추가 | 이전 스냅샷 비교 없이 배너·아웃 점 갱신 |
| R2 | 선수 데이터에 `bats`·`throws`(R/L) 추가 | 좌타 배치·좌완 투구 반전 |
| R3 | 위 1.3의 키·함수 이름을 바꿀 때 사전 공지 | 연출 깨짐 방지 |

### 7.7 구현 단계 제안

| 단계 | 내용 | 완료 조건 |
| --- | --- | --- |
| PB-ART-003 | HUD·조작부·결과 화면 재배치, `MatchDirector` 골격, 배너 단계 (기존 에셋) | 기존 회귀 전체 통과, 4개 화면 크기 캡처 |
| PB-ART-004 | 중계 무대(팀 색 수비, 타석·포수·심판), 결정구 컷, 포수 전경 | 같은 시드에서 연출 켜기·끄기의 경기 결과·기록 동일 |
| PB-ART-005 | 홈런·장타 시퀀스, 이펙트 시트, 공수 교대·끝내기 | 1·2·4배속 영상, 효과 끄기 영상 |
| PB-ART-006 | PB-ART-001 승인 캐릭터 컷아웃 적용, 스킨 등록표 | 승인 체크리스트 통과, 기존 3D 대체 경로 유지 |

### 7.8 구현 단계 테스트

- `tests/match_presentation_test.gd` (headless): 같은 이벤트와 시드면 같은 계획, 결과 7종의 배속별 시간, 4배속 컷 없음, 효과 끄기 배율, 건너뛰기, 잘못된 JSON 거부.
- 같은 고정 시드 경기를 연출 켬·끔으로 끝까지 돌려 `recent_events`, 점수, 기록이 같은지 비교한다.
- 4개 화면 크기에서 무대·버튼이 겹치지 않고, 모든 버튼이 64px 이상인지 확인한다.
- `tests/match_capture.gd`로 전후 화면과 영상을 같은 조건에서 촬영한다.

## 8. 결정이 필요한 사항과 위험

| 항목 | 선택지 | 제안 |
| --- | --- | --- |
| 캐릭터 제작 방식 | 2D 컷아웃(`Skeleton2D`) / 3D glb 유지 | 2D 컷아웃. PB-ART-001의 두꺼운 외곽선·셀 셰이딩을 3D 툰 셰이더로 맞추기 어렵다 |
| 유니폼 색 | 구단 색 / 캐릭터 고유 색 | 경기 중 구단 색, 컷인만 고유 색 |
| 1배속 경기 길이 | 약 3분 20초(모든 타석 결정구 컷) / 약 2분(주요 타석만) | 사용자 실기기 체감으로 결정. 수치는 JSON 한 곳에서 조정 |
| PB-ART-001 승인 대상 | A·B·C 중 선택, 대상 선수 연결 | 사용자 결정 |
| 첫 구장 짝 | 돔(중계 원본 있음) / 야외 노을(포수 뒤 원본 있음) | 돔. 관전 시간이 더 길다 |

위험:
- 3D SubViewport와 2D 효과를 함께 쓰면 저사양 Android에서 프레임이 떨어질 수 있다. 실기기에서 60fps를 측정하고, 30fps 미만이면 입자 수를 줄인다.
- 결정구 컷이 길면 자동 경기 피로도가 오른다. 2배속을 기본값으로 둘지 실기기 검수에서 정한다.
- AI 생성 원화의 상용 사용권은 별도 확인이 필요하다 (PB-017C-R5 문서와 같다).

## 9. 이번 작업에서 실행한 것

| 항목 | 명령 | 결과 |
| --- | --- | --- |
| 현재 화면 캡처 | `xvfb-run -a -s "-screen 0 1200x1900x24" godot --path . --rendering-driver opengl3 --script res://tests/match_capture.gd -- --capture-dir=<dir> --prefix=current` | 12장 촬영 성공, 실패 0. 대표 3장은 `docs/pb-art-002/current-sheet-*.jpg` |
| 와이어프레임 | Pillow로 프로젝트 구장 텍스처 위에 그림 (생성 스크립트는 전달 ZIP에 포함) | `docs/pb-art-002/wf-01~05.jpg` |
| PB-ART-001 | Claude 문서 읽기 | 수정 없음 |

`tests/match_capture.gd`는 캡처 도구다. 메인 씬을 통해 자동 관전과 직접 타격을 플레이어처럼 조작해 촬영하며, 이름이 `_test.gd`로 끝나지 않아 회귀 묶음에서 실행되지 않는다.
