# PB-DEV-001 개발자 전용 캐릭터 체험 및 검수 모드

2026-12-08 (KST) · 기준 커밋 `f710b06`(PB-INTEGRATION-005) · 로컬 브랜치 `claude/pb-dev-001-character-lab`

## 1. 앙코르 연결 점검 결과

Android Build 25에서 기본형 타자만 보이는 원인은 연결 누락이 아니라 **보유·출전 조건**이다. 코드와 데이터의 연결은 아래처럼 끝까지 이어져 있다.

| 단계 | 위치 | 확인 내용 |
| --- | --- | --- |
| 선수 원본 ID | `data/players/signature_players.json` | `signature-crimson-blade` · 크림슨 블레이드 · 타자 1B · A등급 · 필살기 "화염 스윙" |
| 카탈로그 | `PlayerCatalog.enable_signatures()`(`main._ready`에서 호출) | `find_player`로 찾을 수 있다. 일반 선수 목록(`player_ids`)에는 없다 |
| 영입 | `RecruitPack`의 시그니처 풀 = `catalog.signature_ids()` | 시그니처 확률(`SIGNATURE_RATE` 1%)로만 나온다. 개발 프로필의 `dev_grant_signatures()`는 시그니처 6명을 지급한다 |
| 카드 | `catalog.create_card()` | 카드 인스턴스 ID는 무작위 16바이트, `player_id`는 원본 ID 그대로 |
| 경기 외형 | `data/characters/character_skins.json` `players` | `signature-crimson-blade` → `encore`. 중계 화면은 `MatchDirector.roster()`, 직접 타격은 `MatchDirector.direct_info()`의 원본 ID로 스킨을 고른다 |

- 앙코르 외형은 **카드를 보유하고 선발 라인업에 넣었을 때만** 경기에 나온다. 기기의 라인업에 앙코르가 없으면 모든 타자가 기본형 스킨을 입는다. 이것은 정상 동작이다.
- 카드 인스턴스 ID로는 스킨이 선택되지 않는다. `tests/character_lab_test.gd`가 이 점과 위 연결을 모두 검사한다.

## 2. 캐릭터 체험·검수 메뉴

- **위치**: 설정 → Developer tools → `DEV · 캐릭터 체험·검수`
- **구현**: `scripts/ui/dev/character_lab.gd`(코드로 만든 화면). `main.gd`의 `_open_character_lab()`이 연다.
- **캐릭터 목록**은 `character_skins.json`의 `players` 표에서 만든다.
  - 새 캐릭터는 이 표에 원본 ID와 스킨을 추가하면 코드 변경 없이 목록에 나온다.
  - 카탈로그에 없는 ID는 "체험할 수 없음"으로 표시한다.
  - 각 항목은 원본 ID, 스킨, 최종 아트 여부, 역할·포지션, 필살기 이름을 보여 준다.
- **보유 여부와 무관**: 체험용 카드는 메모리에서만 만든다. 플레이어 보관함에는 들어가지 않는다.

| 항목 | 내용 | 대상 |
| --- | --- | --- |
| 자동 관전 | 체험 구단(테스트 구단 + 캐릭터 1번 타자, 투수면 선발 투수) 대 Silver Ridge Owls 자동 경기 | 전체 |
| 직접 타격 | 같은 체험 경기를 직접 타격 모드로 진행한다. 실제 판정, 필살기 게이지와 개발용 즉시 충전 버튼 포함 | 타자 |
| 홈런 컷인 (실전) | 직접 타격 경기에서 Lab이 캐릭터 타석의 첫 스트라이크를 대신 친다. 엔진 판정이 홈런이 되는 난수 시드를 고른 뒤 정상 스윙 입력으로 친다(`tests/direct_batting_capture.gd`와 같은 방식). 세리머니와 전용 컷인을 실제 화면에서 확인한다. 다른 타자는 자동으로 진행한다 | 타자 |
| 주루 | 중계 무대: 안타로 1루 → 2루타 때 3루까지 → 안타 때 홈 득점 → 홈런 일주 | 타자 |
| 수비 | 중계 무대: 캐릭터 포지션으로 가는 타구만 재생한다(내야 땅볼·뜬공 아웃, 외야는 아웃과 안타 교대). 투수·포수는 투구·포구(삼진) | 무대에 서는 포지션 |
| 전용 이펙트 (근접) | 직접 타격 캐릭터 타자를 가까이 보여 준다. 접촉 이펙트 → 홈런 세리머니와 컷인 → 헛스윙 이펙트를 반복한다 | 타자 |

- **속도**: 주루·수비·전용 이펙트는 `속도 1×`와 `속도 ¼×`로 볼 수 있다. 자동 관전과 직접 타격은 경기 화면의 배속 버튼을 쓴다.
- **홈런 시연**: 상대 공격(1회 초)은 4배속으로 넘어간다. 캐릭터 타석에서 스트라이크 존 밖 공은 치지 않으므로, 볼넷이 되면 다음 타석에서 다시 시도한다.
- 투수 캐릭터는 타격 항목(직접 타격, 홈런, 주루, 전용 이펙트)이 비활성화된다. 지명타자(DH)는 수비 항목이 비활성화된다.

![캐릭터 체험·검수 화면](pb-dev-001/character-lab.jpg)

## 3. 저장 데이터와의 분리

- 체험 구단은 `TestClubLoader`와 `create_card()`로 메모리에만 만든다. 프로필 저장소(`ProfileStore`)는 Lab에 전달하지 않는다.
- 체험 경기 화면의 `match_completed`(결과 저장·보상 경로)를 연결하지 않는다. 성장과 전술 모델도 넘기지 않는다.
  - 따라서 보관함, GOLD, XP, 시즌 기록, 미션, 영입 확률은 바뀌지 않는다.
- Lab은 스킨 목록을 읽기만 하고 등록(`register`)하지 않는다. 시그니처 풀도 바꾸지 않는다. `user://`에 파일을 쓰지 않는다.
- **검증**: 테스트가 Lab의 모든 항목을 실행하기 전과 후를 비교한다. 비교 대상은 프로필 폴더 파일 해시, 저장 데이터 전체, GOLD, 카드 목록, 시그니처 풀, 스킨 목록이다.
- **테스트 프로필**: 테스트는 `user://profile-dev/test-lab-*` 폴더를 쓰고 끝나면 지운다. 디버그 빌드의 실제 개발 프로필은 기존대로 `user://profile-dev`이다. 출시 빌드의 기본 프로필과는 처음부터 분리되어 있다.

## 4. 정식 출시 빌드에서 비활성화

- `main.gd`에 `developer_enabled := OS.is_debug_build()`를 두었다.
  - false면 `Developer tools` 버튼과 개발자 패널을 숨긴다.
  - 패널 토글과 Lab 열기 요청도 거절한다.
- `character_lab.gd`의 `setup()`도 디버그 빌드가 아니면 화면을 만들지 않는다.
- 기존 개발자 패널 항목(시스템 점검, 경기·밸런스 테스트, 효과 미리보기, R3 비교)도 출시 빌드에서 함께 숨겨진다.
- 현재 GitHub 워크플로의 APK는 디버그 빌드이므로 실기기 검수에서는 메뉴가 보인다.

## 5. 새 캐릭터 검수 절차

1. 스킨 폴더를 `assets/characters/rig/<skin>/`에 둔다. `character_skins.json`의 `skins`에 등록한다.
2. `players`에 `"<원본 ID>": "<skin>"`을 추가한다.
3. 디버그 빌드에서 `DEV · 캐릭터 체험·검수`를 연다. 목록에서 캐릭터를 고르고 여섯 항목을 차례로 확인한다.
4. 직접 타격 효과와 컷인은 `data/characters/batting_styles.json`의 스킨별 설정을 따른다. 설정이 없으면 기본 효과로 표시된다.

## 6. 파일

| 파일 | 내용 |
| --- | --- |
| `scripts/ui/dev/character_lab.gd` | 캐릭터 체험·검수 화면 |
| `scripts/ui/main.gd`, `scenes/main/main.tscn` | 개발자 패널 버튼, `developer_enabled` 출시 빌드 차단 |
| `tests/character_lab_test.gd` | 연결 점검, 목록, 체험 구단, 여섯 항목, 홈런 시연, 출시 차단, 저장 분리 |
| `tests/character_lab_capture.gd` | 항목별 화면 캡처(xvfb, 표시 확인용) |
| `.github/workflows/android-build.yml` | Android 테스트 단계에 `character_lab_test` 추가(90초 제한) |
| `tests/android_artifact.py` | APK 캐릭터 스크립트 검사에 `scripts/ui/dev/*.gd` 포함 |
