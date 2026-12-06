# PROJECT BASEBALL

Android용 오프라인 세로형 야구 감독·구단 육성 게임입니다. 현재 버전은 `0.0.23-dev`이며 Godot 4.7.2와 GDScript를 사용합니다. PB-001 화면에서 **SYSTEM CHECK**를 누르면 **System check passed.**가 표시됩니다.

## 실행

Godot 프로젝트 관리자에서 `project.godot`을 가져온 뒤 F6 대신 프로젝트 실행 버튼(F5)을 눌러 메인 화면을 엽니다. 터미널에서 확인하려면 저장소 루트에서 실행합니다.

```sh
godot --headless --path . --editor --import
godot --headless --path . --quit-after 3
godot --headless --path . --script res://tests/smoke_test.gd
godot --headless --path . --script res://tests/player_catalog_test.gd
godot --headless --path . --script res://tests/club_test.gd
godot --headless --path . --script res://tests/match_state_test.gd
godot --headless --path . --script res://tests/plate_appearance_test.gd
godot --headless --path . --script res://tests/match_rules_test.gd
godot --headless --path . --script res://tests/auto_match_test.gd
godot --headless --path . --script res://tests/balance_report.gd
godot --headless --path . --script res://tests/profile_store_test.gd
godot --headless --path . --script res://tests/player_growth_test.gd
godot --headless --path . --script res://tests/recruit_test.gd
godot --headless --path . --script res://tests/tactics_test.gd
godot --headless --path . --script res://tests/tactics_report.gd
godot --headless --path . --script res://tests/economy_test.gd
godot --headless --path . --script res://tests/batting_test.gd
godot --headless --path . --script res://tests/match_intervention_test.gd
godot --headless --path . --script res://tests/match_intervention_report.gd
godot --headless --path . --script res://tests/presentation_test.gd
python3 tests/check_project.py
git diff --cached --check
```

[개발 순서](docs/TASKS.md) · [게임 기획](docs/GDD.md) · [기술 설계](docs/TECH_SPEC.md) · [밸런스](docs/BALANCE.md) · [검증 기록](docs/TEST_PLAN.md) · [변경 이력](docs/CHANGELOG.md)

## Android에서 확인하기

0.0.18에서는 **타격 연습**에서 개선된 투구·스윙과 정타 효과를 확인할 수 있습니다. [동작 검수 및 추가 원화 요구사항](docs/PB-017C_MOTION_REVIEW.md)

**설정** 상단에서 개발 버전, Android 빌드 번호, GitHub 실행 및 커밋을 확인하세요. Actions의 Artifact ZIP은 일반 파일 앱에서 압축을 풀고 내부의 단일 APK를 Android 기본 패키지 설치 프로그램으로 엽니다. 기존 앱 위에 업데이트해 저장 데이터를 유지하세요. [PB-017B 설치 조사](docs/PB-017B_ANDROID_DIAGNOSIS.md)


0.0.17에서는 **타격 연습**에서 야외 구장과 9프레임 스윙을 확인할 수 있습니다. 실내 구장은 **설정 → 개발 도구 → 타격 효과 미리보기**에서 선택하세요. **경기**에서 주자가 타순 번호가 붙은 아이콘으로 표시되며 각 이닝의 잔루도 확인할 수 있습니다.


0.0.17의 한국어 로비에서는 아래 **홈 · 경기 · 내 구단 · 선수 영입 · 선수 성장** 메뉴를 사용하세요. **설정**에서 효과음, 진동, 화면 흔들림, 강한 시각 효과를 각각 끌 수 있습니다. **설정 → 개발 도구 → 타격 효과 미리보기**에서는 6개 프리셋의 정타와 홈런 표현을 확인할 수 있습니다. 이 메뉴의 효과 재생은 경기 결과나 보상에 영향을 주지 않습니다. [리소스 및 글꼴 라이선스](docs/ASSET_LICENSES.md)

아래 영문 버튼 설명은 기존 빌드와 회귀 검증용 명칭을 함께 제공합니다.


**PLAY MATCH**에서 **AUTO**, **SEMI AUTO**, **MANUAL BATTING** 중 하나를 선택한 뒤 **START MATCH → AUTO PLAY**로 시작하세요. 기본값 **SEMI AUTO**는 득점권이나 후반 접전에서 최대 세 번 선택을 표시합니다. **MANUAL BATTING**은 홈팀 공격 타석마다 선택할 수 있습니다. 제안 화면의 **TAKE CONTROL**로 직접 타격하거나 **AUTO CONTINUE**로 그 타석을 자동 처리하세요. **FINISH MATCH**는 이후 타석을 모두 자동 처리합니다.

직접 타격 화면에서는 **SWING**과 **NEXT PITCH**를 사용합니다. 결과가 나오면 **RETURN TO MATCH**를 누르세요. **CANCEL BATTING**은 점수와 기록을 유지한 채 선택 화면으로 돌아갑니다. 취소한 타석은 **AUTO CONTINUE**나 **FINISH MATCH**로 이어갑니다.


**BATTING PRACTICE**에서 보유 타자, 테스트 투수, 투구 유형과 난이도를 선택하고 **START PRACTICE**를 누르세요. 투수가 던진 공이 스트라이크존에 가까워질 때 **SWING**을 한 번 누릅니다. 결과를 확인한 뒤 **NEXT PITCH** 또는 **NEXT AT BAT**로 이어갈 수 있습니다. 홈 화면으로 나갔다 돌아오면 **RESUME**을 눌러 같은 투구를 이어가세요. 연습 결과는 화면에서 확인할 수 있습니다.


GitHub Actions의 APK를 기존 앱 위에 **업데이트**로 설치하세요. PB-013에서 업데이트하면 1,000 GOLD로 시작합니다. Android 홈 화면으로 나가 1분 이상 기다린 뒤 **OFFLINE REWARDS → CLAIM REWARDS**를 누르세요. GOLD가 증가하는지와 같은 시간을 다시 청구할 수 없는지 확인합니다. **PLAY MATCH**를 완료하면 GOLD, XP 및 전적이 함께 저장됩니다. 기존 타순, 전술, 선수 카드와 성장 정보도 확인하세요.


메인에서 **TEAM TACTICS**를 열어 설명과 확률 예시를 비교하고 **APPLY TACTICS**를 누르세요. 다음 **PLAY MATCH**가 저장된 기본 전술로 시작합니다. **AUTO PLAY → PAUSE → CHANGE TACTICS → RESUME** 순서로 경기 중 전술을 바꿀 수 있습니다. 변경은 해당 경기의 다음 공격 타석부터 적용됩니다. 결과 화면에 시작 전술·종료 전술·변경 횟수를 표시합니다. **MATCH TEST**의 전술 선택은 시험 확률만 바꿉니다.

메인 화면을 아래로 스크롤해 **RECRUIT PLAYERS**를 열면 GOLD 카드팩 가격과 확률을 볼 수 있습니다. **OPEN 1 PACK** 또는 **OPEN 5 PACKS**를 누르면 저장 완료 후 결과가 표시됩니다. 저장 실패 시 **RETRY SAVE**는 이전에 뽑힌 같은 카드만 저장합니다. **PLAYER COLLECTION**에서 카드와 기본·성장 능력치를 보고, 등급·레벨·이름·최근순 정렬과 포지션·중복 필터를 사용할 수 있습니다. 새 카드는 후보로 추가되며 **MY TEAM**에서 수동 배치하거나 **PLAYER GROWTH**에서 훈련할 수 있습니다.

**PLAY MATCH**에서 경기를 완료하면 결과 화면에 출전 카드별 XP와 레벨업 결과가 표시됩니다. **PLAYER GROWTH**에서 카드를 선택해 기본 능력치, 성장 보너스, 적용 능력치와 다음 레벨에 필요한 XP를 보세요. **TRAIN**은 100 GOLD로 30 XP를 지급하고 자동 저장합니다. 같은 선수 카드도 뒤쪽의 카드 ID 일부로 구별할 수 있습니다. **MY TEAM**에는 현재 레벨이 표시됩니다.

**SAVE DATA**에서 구단, 보유 카드 수, 누적 전적, 최근 경기, 마지막 저장 시간과 스키마 버전을 확인합니다. **SAVE NOW**는 현재 상태를 저장하고 **RELOAD DATA**는 저장본을 다시 불러옵니다. **RESET SAVE DATA**는 확인을 누른 뒤에만 새 프로필로 교체합니다.

스마트폰에서 **MY TEAM**의 타순을 바꾸고 **PLAY MATCH**에서 경기를 하나 끝낸 뒤 **SAVE DATA**를 확인하세요. 앱을 완전히 닫고 다시 열거나 스마트폰을 재부팅한 후에도 변경된 타순과 경기 수가 같은지 확인합니다. 같은 패키지 ID와 서명으로 빌드된 다음 APK는 기존 앱을 삭제하지 않고 **업데이트**로 설치해서 같은 항목을 확인합니다.

**BALANCE TEST → RUN 100 / RUN 1,000**에서 현재 구단을 기준으로 대량 경기를 실행합니다. 진행률, 시간과 요약 통계가 갱신되며 **CANCEL**로 현재 결과를 남기고 정지할 수 있습니다. 분석 도구의 10,000경기 실행과 수치 해석은 [PB-009 밸런스 분석](docs/PB-009_BALANCE_REPORT.md)을 참고하세요.

**PLAY MATCH → START MATCH**에서 MY TEAM의 현재 라인업으로 경기합니다. **AUTO PLAY**로 자동 진행을 시작하고 **PAUSE / RESUME** 및 **1× / 2× / 4×**로 진행을 조절하세요. **NEXT AT BAT**는 준비 또는 일시 정지 상태에서 한 타석을 처리하고, **FINISH MATCH**는 남은 경기를 빠르게 진행합니다. 종료 화면에서 승패, 이닝별 득점, 양 팀 타자·투수 기록을 확인하고 **PLAY AGAIN**으로 새 경기를 시작할 수 있습니다. **BACK TO MAIN**으로 나가면 해당 경기 세션이 종료됩니다. **MATCH TEST**의 규칙 및 확률 실험은 별도 화면입니다.

**MATCH TEST → PLAY NEXT AT BAT**는 확률 엔진으로 타석 결과를 뽑아 현재 경기에 적용합니다. **APPLY FORCED TEST RESULT**는 위 선택 목록의 결과를 적용합니다. 진행 로그의 **RANDOM**과 **FORCED TEST**로 구분할 수 있습니다. **LOAD SAMPLE STATE**에서 홈런을 강제 적용하면 1·3루 주자와 타자가 득점하는 것을 확인할 수 있습니다. **RESET MATCH**로 경기와 진행 로그를 초기화합니다.

**MATCH TEST**에서 **AT BAT TEST**까지 스크롤하면 현재 타자·투수 능력치와 예상 확률을 볼 수 있습니다. **SIMULATE AT BAT**는 단일 결과와 최근 기록을, **RUN 1000 TESTS**는 1,000회 발생 횟수와 비율을 보여 줍니다. **CLEAR TEST RESULTS**로 결과를 지우고 같은 시드에서 다시 시작할 수 있습니다. 두 테스트 모두 실제 경기 상태를 바꾸지 않습니다.

**MATCH TEST**에서 양 팀 점수, 이닝과 초·말, 아웃, 베이스 상태, 현재 타자·투수, 타순과 선수 기록을 확인할 수 있습니다. **LOAD SAMPLE STATE**를 누르면 2회 말 1아웃과 1·3루 주자가 표시됩니다. 아래로 스크롤하면 양 팀 타순과 현재 타자·투수 기록이 나옵니다. **RESET MATCH**로 초기화하고 **BACK TO MAIN**으로 돌아갑니다. 샘플 버튼은 고정된 테스트 데이터를 넣습니다.

**Development Build 0.0.17**에서 **MY TEAM**을 누르면 Ember Harbor Foxes의 타순과 선발투수를 볼 수 있습니다. 타순 행을 선택한 뒤 **MOVE UP** 또는 **MOVE DOWN**을 누르세요. 해당 포지션을 선택한 상태로 아래 **Owned cards**까지 스크롤해 같은 포지션의 후보 카드를 누르면 교체됩니다. 예를 들어 **SS**를 선택한 뒤 **Thorn Lark**를 누르면 유격수가 교체됩니다. **BACK TO MAIN**으로 돌아갈 수 있습니다. 편집 내용은 로컬 프로필에 자동 저장됩니다.

PB-003 APK에서는 환경 테스트 화면의 **TEST PLAYERS**를 누르면 Cinder Vale의 포지션, 등급과 타격 능력치가 표시됩니다. **NEXT PLAYER**를 누르면 Flint Wren의 투구 능력치와 다음 가상 선수 정보를 차례로 확인할 수 있습니다.

PB-002의 ARM64 테스트 APK는 Android 7.0(API 24) 이상을 대상으로 합니다. APK를 스마트폰의 다운로드 폴더에 저장하고 파일을 엽니다. Android가 요청하면 파일을 연 앱에 **이 출처 허용**을 켠 다음 **설치 → 열기**를 누릅니다. 앱이 세로로 열리고 **SYSTEM CHECK**를 누르면 **System check passed.**가 표시되는지 확인합니다. 기기 모델과 Android 버전, 실행 결과를 기록합니다.

빌드 환경에는 Godot 4.7.2와 일치하는 Android 내보내기 템플릿, JDK 21, Android SDK Build-Tools 및 Platform-Tools가 필요합니다. Godot 편집기의 Android 내보내기 설정에 로컬 JDK와 SDK 경로를 지정합니다. Gradle을 사용하지 않는 기본 템플릿 내보내기입니다.

```sh
mkdir -p build
godot --headless --path . --export-debug "Android Debug" build/project-baseball-PB-017C.apk
apksigner verify --verbose build/project-baseball-PB-017C.apk
```

위 로컬 내보내기 명령은 개발 환경의 디버그 키를 사용합니다. 저장 데이터를 유지하려면 아래 GitHub Actions에서 고정 테스트 키로 서명한 APK로 업데이트하세요. [Godot Android 내보내기 안내](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html)

## GitHub Actions에서 Android APK 받기

`Android APK` 워크플로는 `main` 업데이트 때 자동 실행됩니다. GitHub의 기본 브랜치에 워크플로가 등록되면 **Actions → Android APK → Run workflow**에서 수동으로 실행할 수 있습니다. 자동 빌드가 이미 실행 중이면 그 실행을 확인하세요. 같은 브랜치에 새 실행이 시작되면 이전 진행 중인 실행은 취소됩니다. 기본 브랜치가 `main`과 다르면 관리자가 설정을 확인해야 합니다. [수동 실행 조건](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)

1. 스마트폰 브라우저에서 GitHub에 로그인하고 저장소의 **Actions → Android APK**를 엽니다. 메뉴가 보이지 않으면 브라우저에서 **데스크톱 사이트**를 켭니다.
2. 해당 커밋의 녹색 체크 표시가 있는 실행을 열고 **Artifacts → project-baseball-android-arm64-debug**를 누릅니다. ZIP에는 APK, 파일 SHA-256과 서명 인증서 SHA-256이 들어 있고 보관 기간은 7일입니다. 실패한 실행에서는 **build**를 열고 실패한 단계의 로그를 확인합니다. [Artifact 다운로드 안내](https://docs.github.com/en/actions/managing-workflow-runs/downloading-workflow-artifacts)
3. ZIP을 풀고 APK를 위 설치 절차대로 엽니다. Termux에서 두 파일이 있는 폴더로 이동해 `sha256sum -c project-baseball-android-arm64-debug.apk.sha256`을 실행하면 다운로드한 APK를 확인할 수 있습니다.

### 무료 사용과 디버그 서명

공개 저장소의 표준 GitHub 호스팅 러너 `ubuntu-24.04`를 사용합니다. 저장소가 비공개로 바뀌면 빌드 작업을 건너뜁니다. APK와 체크섬만 업로드하며 GitHub의 Artifact 저장 한도는 계정 정책을 따릅니다. [GitHub Actions 요금](https://docs.github.com/en/billing/concepts/product-billing/github-actions)

GitHub Actions APK는 등록된 테스트 키로 서명합니다. APK ZIP에는 서명 인증서 SHA-256을 담은 `.cert-sha256` 파일도 포함됩니다. [Termux 키 생성·Secrets 등록 및 업데이트 테스트 절차](docs/ANDROID_SIGNING.md)

0.0.19에서는 새 로비의 **경기 시작**으로 경기 모드를 선택할 수 있고, **자동 경기**로 자동 모드를 미리 선택할 수 있습니다. 실전 직접 타격과 자동 경기 모두 새 전광판을 사용합니다. [디자인 반영 범위와 후속 원화 규격](docs/PB-017C-R2_UI.md)

0.0.20에서는 자동 경기의 와이드 돔과 두 선수 카드를 확인할 수 있습니다. **설정 → 개발자 도구 → R3 동작 비교**에서 타자 후보와 현재 타자를 비교할 수 있습니다.

PB-CLAUDE-001 로비에서는 아래 고정 탭 **홈 · 경기 · 선수단 · 영입 · 성장 · 리그**와 가운데 **직접 경기 / 자동 경기**, 그 아래 **공격 전술 · 선수 보관함 · 장비 관리 · 구단 시설 · 미션** 아이콘을 사용합니다. 경기장 왼쪽의 **방치 보상**에 금액 표시가 뜨면 수령할 수 있고, **신인 가이드**와 오른쪽 **타격 연습**도 경기장에서 엽니다. [로비 재설계 내용과 전후 비교](docs/PB-CLAUDE-001_LOBBY.md)

PB-CLAUDE-002부터 **선수 보관함**은 카드 그리드로 표시되며 위쪽 등급 칩과 포지션·정렬·중복 카드 필터로 찾을 수 있습니다. 카드를 누르면 **선수 정보**에서 능력치 게이지·성장 미리보기·스킬을 보고 바로 **선발 배치**나 **훈련하기**를 할 수 있습니다. **선수단**에서는 위쪽 선발 슬롯을 누른 뒤 아래 후보 카드를 눌러 교체하고, 같은 슬롯을 한 번 더 누르면 선수 정보가 열립니다. [선수 관리 화면 재설계 내용과 전후 비교](docs/PB-CLAUDE-002_ROSTER.md)
