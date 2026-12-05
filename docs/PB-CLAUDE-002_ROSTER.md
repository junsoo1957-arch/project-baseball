# PB-CLAUDE-002 선수 관리 UI 재설계

기준은 `pb-018-league`의 `de043a5`(PB-CLAUDE-001 로비 채택본)다. 선수 보관함, 선수단, 선수 상세, 선수 성장 화면을 PB-CLAUDE-001 로비와 같은 네이비·블루·골드 디자인 토큰(`lobby_tokens.gd`)과 승인 에셋(`assets/ui/approved`)으로 다시 구성했다. 성장 규칙, 라인업 규칙, 재화, 저장 구조, 경기 엔진, 리그와 영입 로직은 바꾸지 않았다.

## 화면 구성

| 화면 | 이전 | 이후 |
| --- | --- | --- |
| 선수 보관함 | `ItemList` 텍스트 목록과 하단 상세 텍스트 | 수집형 카드 그리드(폭에 따라 4~7열). 등급 칩(전체·C·B·A·S·시그니처, 보유 수 표시), 포지션 선택, 정렬(능력치·등급·레벨·최근 영입·이름), 중복 카드 토글, 100장 단위 페이지. 요약 줄에 보유 카드·수집 선수·수집률·중복 장수 |
| 선수 카드 | 텍스트 한 줄 + 작은 아이콘 | 카드 면적 대부분을 차지하는 초상화, 등급색 테두리·배경 광원, 좌상단 등급 배지, 우상단 OVR, 하단 이름·포지션·레벨 판, 중복 `×N` 칩, 타순·선발 표식 칩. 한 장의 그리기 표면이며 카드 안에 다른 카드나 버튼을 넣지 않는다 |
| 선수단 | 2열 텍스트 버튼(선발·보유 카드 혼합), 스포트라이트 카드 | 상단 **선발 라인업** 5×2 카드(1~9번 타순 + 선발투수), 아래 **후보** 카드 그리드(선발 제외, 등급·포지션·정렬 필터, 24장 페이지). 슬롯을 고르면 그 포지션 후보가 앞에 오고 나머지는 흐리게 표시. 하단 고정 바: 상태, 타순 ▲·▼, 선수 정보, 자동 배치 |
| 선수 상세 | 없음(목록 옆 텍스트) | 승인 등급 프레임 초상화, 등급·포지션·타자/투수·선발 칩, 큰 OVR, 레벨·XP 게이지, 보유 장수와 카드 ID. 능력치별 그리기 게이지(기본값 파랑 + 성장·특성·장비 보너스 금색, `기본 +보너스` 수치). 성장 미리보기(다음 레벨·최대 레벨에서 오르는 능력치), 특수 능력·시그니처 스킬, 장착 장비(데이터가 있을 때만). 하단 고정 **선발 배치**·**훈련하기**와 훈련 비용·보유 골드 |
| 선수 성장 | 프레임 카드 + 텍스트 상세, `ItemList` | 상단 골드 칩, 가로 카드 스트립(선발 먼저, 30장 페이지), 상세 화면 본문 내장, 하단 훈련 바(레벨·XP 게이지, 훈련 후 예상 레벨·XP, 비용·보유 골드, 결과). 훈련 직후 변경 전후 레벨·XP와 바뀐 능력치(`72 → 73`)를 표시하고 레벨이 오르면 금색 **레벨 업** 배너, 초상화 확대 효과, `level` 효과음을 낸다(효과 설정을 따른다) |

OVR은 적용 능력치(`PlayerGrowth.effective_skills`, 성장·특성·장비 포함)의 반올림 평균으로 표시와 비교에만 쓴다. 등급은 C 동색, B 은색, A 보라, S 금색, 시그니처(`signature-` 선수, 데이터 등급 A) 하늘색이다. 현재 데이터에 S 등급 선수는 없지만 칩과 카드 스타일은 준비되어 있고 칩에는 `S 0`으로 표시한다.

## 구현

| 파일 | 내용 |
| --- | --- |
| `scripts/ui/roster_kit.gd` (신규) | 등급 팔레트·순위, OVR 계산, 유리 패널·칩·선택 상자 스타일, 헤더(뒤로·제목), 골드 칩, 배경, 상세 오버레이, 섹션 제목, 능력치 게이지(`StatBar`) |
| `scripts/ui/player_card_tile.gd` (신규) | 카드 타일 Button. 초상화 TextureRect 위에 오버레이를 그린다. 선택·흐림 상태, 접근성 이름 `이름 · 포지션 · 등급[ · SIG] · Lv · OVR[ · xN]` |
| `scripts/ui/player_detail.gd` (신규) | 상세 본문(오버레이·내장 모드). 훈련은 `ProfileStore.train_card`, 선발 배치는 소유 화면에 요청 신호를 보낸다 |
| `scripts/ui/collection_screen.gd`, `scenes/roster/collection_screen.tscn` | 카드 그리드 보관함과 상세 오버레이. 상세에서 훈련·선발 배치 후 `save_status_changed` 발생 |
| `scripts/ui/team_screen.gd`, `scenes/roster/team_screen.tscn` | 선발/후보 분리 카드 화면. `_choose_card`, `_auto_lineup`, `_lineup_score`, `_move_order`와 상태 문구는 기존 그대로 사용 |
| `scripts/ui/growth_screen.gd`, `scenes/training/growth_screen.tscn` | 카드 스트립·내장 상세·훈련 바. `_ids`, `_selected`, 같은 프레임 중복 탭 방지(`_training`)와 상태 문구를 유지 |
| `scripts/ui/lobby_action.gd` | `action` 레이아웃(아이콘 + 굵은 제목 한 줄)과 `set_title()` 추가. 기존 레이아웃은 그대로 |
| `scripts/ui/lobby_tokens.gd` | `draw_card`의 그리기를 색을 직접 받는 `draw_surface`로 분리하고 외곽선 함수를 `rounded`로 공개. 로비 결과 화면은 동일(아래 확인) |
| `data/ui/ko.json` | 신규 문구 46개를 파일 끝에 추가. 기존 키는 변경하지 않음 |
| `tests/roster_ui_test.gd` (신규) | 아래 테스트 항목 |
| `tests/roster_capture.gd` (신규) | 실제 메인 씬으로 4개 해상도 캡처(메모리 시드, 저장 안 함) |

### 공통·타 영역 파일 변경 기록

Codex 병렬 작업(리그 입력 최적화, 선수 영입)과의 충돌을 줄이기 위해 아래 변경만 했다.

| 파일 | 영역 | 변경 | 이유 |
| --- | --- | --- | --- |
| `scripts/ui/main.gd` | 공통 메인 | 2줄. `_team_screen.show_club(...)`에 `_store` 인자 추가, 보관함의 `save_status_changed`를 `_update_save_status`에 연결 | 선수단 상세에서 훈련하려면 저장소가 필요하고, 보관함에서 훈련·선발 변경 후 로비 골드·전력이 30초 하트비트까지 늦게 갱신되는 것을 막는다. 인자는 선택이라 기존 3인자 호출도 동작 |
| `tests/recruit_test.gd` | 영입(Codex) | 4줄(156~176행 보관함 검사만). `ItemList`의 `item_count`/`get_item_text` → 그리드의 `get_child_count()`/`accessibility_name` | 보관함 위젯 교체. 페이지 100장·`1019 cards`·SP 필터 3장·등급순 A 검사 기준은 같다 |
| `tests/profile_store_test.gd` | 저장 | 1줄. 재시작 후 라인업 검사를 `.text` → `.accessibility_name` | 슬롯 버튼이 텍스트 대신 카드 그림을 그린다. 확인 문자열 `9 · SS · Thorn Lark`는 같다 |
| `tests/smoke_test.gd` | 공통 | 선수단·성장·보관함 구간. 텍스트 → `accessibility_name`, 후보 수 13 → 3(선발 제외), 이미 선발인 카드 오류 경로는 `_choose_card` 직접 호출, 성장 카드 선택은 타일 누름, 중복 필터 확인은 카드의 `x2` | 같은 동작(타순 이동, 잘못된 선택 오류, 교체, 재진입 유지, 훈련 레벨업·중복 탭 방지, 중복 필터)을 계속 검사 |
| `tests/presentation_test.gd` | 공통 | 선수단·보관함·성장 구간. 아이콘/`ItemList`/승인 Theme 변형 검사를 카드 초상화·승인 프레임·로비 액션 스타일 검사로 교체, 터치 대상에 `%Inspect`, `%AutoLineup`과 보관함 필터 추가 | 위젯 교체 |

리그·영입·경기 엔진·저장 시스템 코드와 데이터, 로비 화면(`lobby.gd`, `lobby.tscn`)은 수정하지 않았다.

## 테스트

`tests/roster_ui_test.gd`는 실제 메인 씬(임시 저장 폴더)에 A·시그니처·중복 카드를 메모리로 추가하고 다음을 확인한다.

- 보관함: 모든 보유 카드가 타일로 표시, 타일의 OVR·레벨·포지션이 실제 카드 값과 일치, 카드 안 중첩 카드·버튼 없음, 중복 `×2`, 시그니처 구분, 능력치순·등급순 정렬, 등급 칩(A·시그니처·C) 필터, 중복 필터
- 상세: OVR 일치, 능력치 게이지 3행, 훈련 1회 골드 차감·XP 증가(같은 프레임 두 번 탭은 1회), 결과 문구, 레벨 업 배너, 후보 카드 선발 배치와 버튼 비활성화, 닫기
- 선수단: 선발 10장/후보 분리, 슬롯 선택 강조, 해당 포지션 후보 우선·나머지 흐림, 타순 ▲·▼, 선수 정보 열기, 자동 배치 두 번째 실행 시 "이미 최적" 유지
- 성장: 스트립 선택, 훈련 예상 XP·비용 표시, 중복 탭 방지, 훈련 전후 레벨·XP, 골드 칩 갱신
- 레이아웃: 세 화면을 720×1280, 720×1600, 720×1840(폴드 커버), 1068×1280(폴드 펼침), 360×800 창에서 화면 밖 넘침, 주요 버튼 56px 이상·화면 안, 콘텐츠 폭, 카드 최소 크기 확인

## 캡처

```sh
xvfb-run -a -s "-screen 0 1100x1900x24" godot --path . --rendering-driver opengl3 \
  --script res://tests/roster_capture.gd -- --capture-dir=/abs/output --prefix=after
```

- [보관함 전후와 상세](pb-claude-002/compare-collection-720x1280.jpg)
- [선수단 전후, 슬롯 선택, 상세](pb-claude-002/compare-team-720x1280.jpg)
- [성장 전후와 훈련 직후](pb-claude-002/compare-growth-720x1280.jpg)
- 폴드 펼침 1068×1280 전후: [선수단](pb-claude-002/compare-team-fold-open-1068x1280.jpg) · [보관함](pb-claude-002/compare-collection-fold-open-1068x1280.jpg) · [성장](pb-claude-002/compare-growth-fold-open-1068x1280.jpg)
- 긴 화면 720×1600·폴드 커버 720×1840: [선수단](pb-claude-002/after-team-tall.jpg) · [보관함](pb-claude-002/after-collection-tall.jpg) · [성장](pb-claude-002/after-growth-tall.jpg)

## 남은 차이와 제한

- 초상화는 기존 6종(`assets/cards/portrait_0..5.webp`, 150px)을 선수 ID로 고르는 방식 그대로다. 선수별 원화가 생기면 `PlayerCardView.portrait()`만 바꾸면 모든 카드에 반영된다. 원본 해상도가 낮아 큰 상세 프레임에서는 약간 부드럽게 보인다.
- 장비 패널은 해당 카드에 장착된 장비가 있을 때만 나온다. 장착·강화는 기존 장비 관리 화면에서 한다.
- 보관함 1,019장 첫 페이지 구성은 recruit_test 기준 약 40ms다(100장 표시 제한 유지).
- Android 실기기 설치와 터치 확인은 NOT RUN이다.
