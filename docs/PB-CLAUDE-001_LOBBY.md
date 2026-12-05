# PB-CLAUDE-001 메인 로비 재설계

기준은 `pb-018-league`의 `2a91380`이다. 목표 화면은 `art-reference-r2`의 `docs/design-references/01-portrait-lobby.jpg`(세로 로비 설계도)와 `03-sd-ui-style.jpg`(SD 아트·UI 스타일)다. 설계도 이미지를 UI 텍스처로 사용하지 않았다. 기존 경기장·캐릭터·로고 원화와 `assets/ui/approved`의 승인 아이콘을 독립 Control로 조합했다.

## 화면 구성

| 영역 | 구성 | 사용 에셋 |
| --- | --- | --- |
| 상단 바 | 로고, 골드 알약(천 단위 구분), 설정 톱니 | `art/r5/logo.png`, 승인 `gold`·`settings` |
| 구단 띠 | 엠블럼·구단명·선발 전력과 게이지, 누적 전적 | `club_crest.svg`, 승인 XP 게이지, 승인 `direct` |
| 무대 | 경기장 전체 폭 배경, 전광판 로고, 후방 SD 타자, 상·하단 음영 | `lobby_ux_r1.webp`, `lobby_batter_ux_r1.webp` |
| 무대 배지 | 왼쪽 방치 보상(수령 가능 시 `+금액` 알림)·신인 가이드, 오른쪽 타격 연습 | R5 `reward`·`practice`, 승인 `management` |
| 경기 버튼 | 직접 경기(파랑), 자동 경기(보라). 150px 높이, 일러스트가 상단으로 돌출 | `art/r5/lobby_hero.png`, 승인 `home` |
| 아이콘 메뉴 | 공격 전술 · 선수 보관함 · 장비 관리 · 구단 시설 · 미션 | 승인 `tactics`·`equipment`·`home`·`mission`, `lobby_collection.svg` |
| 하단 고정 탭 | 홈 · 경기 · 선수단 · 영입 · 성장 · 리그 | R5 `home`·`roster`·`growth`, 승인 `direct`·`recruit`·`league` |

모든 목적지는 로비에서 한 번만 노출한다. 이전의 숨김 중복 타일 3개, 번역되지 않은 `LEAGUE SEASON` 텍스트 버튼, 평면 텍스트 관리 버튼 4개와 대형 방치 보상 카드를 제거했다. 리그는 하단 탭으로, 관리 메뉴는 아이콘 타일로, 방치 보상과 가이드는 무대 배지로 옮겼다. 설계도의 다이아·에너지·우편·상점·시즌패스·이벤트 배너는 게임에 없는 기능이라 배치하지 않았다.

## 구현

- `scenes/lobby/lobby.tscn`: 무대(Stage)와 본문(Body)을 하나의 스크롤 페이지로 구성하고 하단 탭을 스크롤 밖에 고정했다. 경기장은 `AspectRatioContainer` 커버 배치로 비율과 전광판 로고 위치를 유지한다.
- `scripts/ui/lobby_action.gd`: 대형 경기 버튼(`feature`), 메뉴 타일(`menu`), 무대 배지(`badge`), 하단 탭(`navigation`)을 같은 Button 컴포넌트로 그린다. 눌림·호버·비활성·포커스 상태와 접근성 이름, 알림 칩을 제공한다.
- `scripts/ui/lobby_tokens.gd`: 로비 색상 스킨과 둥근 그라데이션 카드 그리기(`draw_card`), 천 단위 구분(`grouped`)을 추가했다. 다른 화면이 쓰는 `INK`, `BORDER`, `GOLD`, `panel`, `title_font`는 그대로다.
- `scripts/ui/lobby.gd`: 화면 값 표시와 경로 요청만 담당한다. 경로 표는 `BUTTON_ROUTES` 하나로 관리하며 `main.gd`의 기존 경로를 그대로 사용한다. 키가 큰 화면에서는 경기 버튼·메뉴를 최대 40·28px 키운 뒤 남는 높이를 무대에 준다. 낮은 창에서는 무대 최소 600px를 유지하고 본문을 스크롤한다.
- `data/ui/ko.json`: 로비 신규 문구 15개를 추가했다.

경기 엔진, 선수·재화·저장 데이터, `main.gd`의 화면 전환과 다른 화면은 변경하지 않았다.

## 캡처

`tests/lobby_capture.gd`는 실제 메인 씬을 Xvfb·OpenGL로 렌더링해 저장한다. 마지막 캡처는 지정한 값으로 독립 로비를 띄운 알림 상태 미리보기다.

```sh
xvfb-run -a -s "-screen 0 1440x2560x24" godot --path . --rendering-driver opengl3 \
  --script res://tests/lobby_capture.gd -- --capture-dir=/abs/output --prefix=after
```

- [720×1280 전후 비교](pb-claude-001/compare-720x1280.jpg)
- [360×800(논리 720×1600) 좁고 긴 화면 전후 비교](pb-claude-001/compare-360x800-tall.jpg)
- [540×720(논리 960×1280) 넓은 창 전후 비교](pb-claude-001/compare-540x720-wide.jpg)
- [개편 후 해상도별 화면과 보상 알림 상태](pb-claude-001/after-resolutions.jpg)

## 남은 차이

- 설계도의 공 궤적과 타자 등번호 같은 세부 그림은 기존 원화 범위 안에서 표현했다. 전용 원화가 생기면 `Mascot`과 경기 버튼 `artwork`만 교체하면 된다.
- 자동 경기 버튼은 128px 승인 경기장 아이콘을 약 1.2배로 표시한다. 전용 640×260 RGBA 원화가 있으면 더 선명해진다.
- 미션·장비의 수령 가능 알림은 로비에 표시하지 않는다. 현재 로비 계약(`present`)이 해당 값을 받지 않으며 방치 보상만 실제 값으로 표시한다.
- Android 실기기 설치와 터치 확인은 NOT RUN이다.
