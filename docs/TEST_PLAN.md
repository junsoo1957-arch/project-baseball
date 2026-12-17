# 테스트 계획 및 결과

## 기능 구현 후 검증할 항목

| 범위 | 검증 기준 |
| --- | --- |
| PB-002, PB-017, PB-018 Android | 실제 디버그 APK 설치, 여러 세로 화면 비율에서 레이아웃과 터치, 기기 재실행 및 오프라인 전체 순환 |
| PB-003~004 선수·라인업 | 원본과 카드 ID 분리, 다른 인스턴스 보관, 미소유 카드와 원본 중복 배치 거부 |
| PB-005~009 경기 | 같은 시드·입력의 결과 일치, 확률 유효성, 만루·득점·3아웃·끝내기·경기 종료, 배치 분포와 무한 진행 검사 |
| PB-010 저장·보상 | 정상·임시·백업·손상·구버전·미지원 버전, 쓰기 중단 및 지급 요청 재시도 |
| PB-011~013 성장·영입·전술 | 비용 부족, 레벨 경계, 골드·경험치 저장, 무료 팩 보상과 중복 카드, 세 성향별 확률 |
| PB-014 방치 | 단위 경계, 상한 초과, 시각 역행, 저장 실패와 재접속 반복 |
| PB-015~016 타격 | 이동 직구, 이른/정확/늦은 스윙, 중복 입력 억제, 공유 타석 기록, 자동 플레이의 필수 성장 보상 |

## PB-001 실행 기록

2026-12-01 UTC · Codex Cloud, Debian 13.7 x86_64. Godot 4.7.2.stable.official.ed1daf0bf, Git 2.56.1, Python 3.12.14. Godot 실행에는 쓰기 가능한 임시 XDG 캐시·데이터·설정 경로를 사용했다.

| 실제 명령 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import` | PASS · 파일 스캔, 스크립트 등록과 편집기 레이아웃 로드, 종료 코드 0. 샌드박스의 TCP 소켓 제한으로 편집기 리스너 초기화 오류가 출력됐다. |
| `godot --headless --path . --quit-after 3` | PASS · 초기 프로젝트 실행, 종료 코드 0 |
| `godot --headless --path . --script res://scripts/ui/main.gd --check-only` | PASS · 메인 스크립트 파싱 |
| `godot --headless --path . --script res://tests/smoke_test.gd --check-only` | PASS · 테스트 러너 파싱 |
| `timeout 30s godot --headless --path . --script res://tests/smoke_test.gd` | PASS · 메인 씬 로드와 버튼 신호에 따른 상태 텍스트 갱신 |
| `python3 tests/check_project.py` | PASS · 필수 파일과 여섯 JSON 파일의 문법 및 초기 구조 |
| `git diff --check` 및 `git diff --cached --check` | PASS · 작업 트리와 스테이징된 신규 파일의 공백 오류 검사 |
| 실제 Android APK 및 물리 터치, 화면 비율별 화면 확인 | NOT RUN · PB-002 범위. 현재 Java 런타임은 OpenJDK 21.0.13+9-1-deb13u2-Debian. javac 및 통상 경로의 Android SDK, adb, sdkmanager를 찾지 못했다. |
| PB-003 이후 게임 기능 | NOT RUN · 각 후속 작업에서 기능을 구현한 뒤 검증한다. |

기본 샌드박스에서는 외부 프록시에 대한 curl 연결이 실패했다. 승인된 읽기 전용 `git ls-remote`는 공개 GitHub 원격에서 성공했고 참조가 0개였다. 이 환경에서 Godot 추가 설치는 필요 없었다. 관리 패키지 설치 헬퍼는 발견되지 않았으며 Android 도구 설치는 시도하지 않았다.

## PB-002 실행 기록

2026-12-01 KST. GitHub `main`에서 가져온 PB-001 커밋 `740d0d7124a10bb4f859e02028024b213ed51d28`을 기반으로 `pb-002`에서 작업했다. Godot 4.7.2.stable.official.ed1daf0bf, 공식 4.7.2.stable Android 디버그 템플릿, Temurin JDK 21.0.13.1+2, Android Build-Tools 35.0.0, Platform-Tools 37.0.3을 사용했다.

| 검증 | 결과 |
| --- | --- |
| 기존 headless import, 시작, GDScript 파싱 2건, 버튼 신호 테스트, Python 검사 | PASS. 기존 PB-001 명령을 재실행했다. |
| `godot --headless --path . --export-debug "Android Debug" build/project-baseball-PB-002.apk` | PASS. 첫 시도는 ETC2/ASTC 가져오기 설정이 없어서 실패했다. 설정을 켠 뒤 정상 종료했다. |
| `apksigner verify --verbose --print-certs` | PASS. 별도 로컬 디버그 키로 최종 서명했다. 서명 v2와 v3 확인. |
| `unzip -tq`와 `zipalign -c -P 16 4` | PASS. ZIP CRC와 APK 정렬 확인. |
| `aapt dump badging`, `aapt dump xmltree`, APK 파일 목록 | PASS. ARM64, min API 24, target API 36, 디버그, 세로 방향, Compatibility, 메인 씬 리소스, 설정 JSON 6개 확인. |
| 실제 Android 설치, 시작, 세로 화면과 터치 | NOT RUN. 사용자의 ARM64 스마트폰에서 확인해야 한다. |

SDK의 별도 API 플랫폼과 Gradle은 사전 빌드 템플릿 내보내기에 필요하지 않았다. Godot은 대상 SDK와 버전이 같은 Build-Tools를 찾지 못해 35.0.0을 사용했다. 앱 아이콘 미지정으로 템플릿 아이콘을 사용했다. Cloud 샌드박스에서는 편집기 TCP 리스너와 ADB 데몬 시작이 제한됐으며 파일 내보내기와 APK 검증은 완료됐다.

APK SHA-256 `a0d802c3ed2b06248c73236d376f556a3bfc707eec43faf70ca375accfbe046d`.

## INFRA-001 실행 기록

2026-12-01 KST. 원격 main의 PB-002 커밋 `55fabdb299ba827dfd863c93eeb9f020d8330a28`을 기반으로 작성했다.

| 검증 | 결과 |
| --- | --- |
| `actionlint .github/workflows/android-build.yml` (1.7.7) | PASS. GitHub Actions 문법 및 표현식 검사. |
| Godot 및 템플릿 설치 단계 | PASS. 공식 다운로드 파일의 SHA-256, Godot 버전, Android 템플릿 버전 및 설정 경로 확인. 첫 로컬 실행에서 템플릿 경로의 상위 디렉터리가 없어 실패했고 디렉터리 생성 후 재검증했다. |
| 워크플로의 기존 프로젝트 및 headless 테스트 단계 | PASS. Cloud에서 JDK 21과 기존 Android SDK를 사용해 파일·JSON, import, 시작, GDScript 파싱, 버튼 동작을 검증했다. |
| 워크플로의 로컬 APK 빌드·검증 단계 | PASS. ARM64, 디버그 서명 v2/v3, ZIP CRC, 16KB 정렬 및 SHA-256을 확인했다. |
| GitHub 호스팅 러너 실행 및 Artifact 업로드·다운로드 | NOT RUN. 원격에 워크플로를 반영한 뒤 실제 실행에서 확인한다. |
| GitHub Actions APK의 스마트폰 설치 및 터치 | NOT RUN. 사용자는 별도 PB-002 APK에서 스마트폰 설치와 SYSTEM CHECK 성공을 보고했다. |

Cloud 검증 중 편집기 TCP 및 ADB 접근 제한과 기존 앱 아이콘 미지정 메시지가 출력됐다. 빌드와 검증 단계는 정상 종료했다. GitHub 러너의 SDK 설치와 Actions 업로드는 로컬 검증 범위에 포함되지 않는다.

## INFRA-001-FIX 실행 기록

2026-12-01 KST. GitHub main의 기준 커밋 `b84493abbfff15a95fb38f24ff32e9b08a6c8dfd`에서 시작했다. Ubuntu 24.04 러너 이미지 문서의 SDK 경로는 `/usr/local/lib/android/sdk`이며 `ANDROID_HOME`과 `ANDROID_SDK_ROOT`가 이 경로를 가리킨다.

| 검증 | 결과 |
| --- | --- |
| `actionlint .github/workflows/android-build.yml` | PASS. |
| 수정된 Prepare Android SDK 스크립트 | PASS. sdkmanager가 PATH에 없는 상태와 빈 SDK 경로에서 공식 도구 다운로드·SHA-256 검증, sdkmanager 12.0 실행, 라이선스 수락, Build-Tools 35.0.0과 Platform-Tools 37.0.3 설치 및 PATH 설정 확인. Cloud에서만 Java 프록시를 지정했다. |
| 기존 테스트와 APK 내보내기 | PASS. 새 SDK로 기존 headless 테스트, ARM64 APK 빌드, ZIP CRC, 정렬, 서명 및 SHA-256 검증을 수행했다. |
| GitHub Actions의 수정 워크플로 및 Artifact | NOT RUN. 원격 반영 후 실제 러너에서 성공을 확인해야 한다. |

## INFRA-002 실행 기록

2026-12-01 KST. GitHub main의 `9c16e05f2408ba48d528146f9d83f3997f0ffff2`에서 시작했다.

| 검증 | 결과 |
| --- | --- |
| `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. |
| 워크플로 서명 단계의 Secret 누락 및 잘못된 Base64 | PASS. 두 Secret을 각각 누락하고 잘못된 Base64를 입력해 검증했다. 각 입력에 해당하는 오류로 중단됐다. |
| 기존 프로젝트 검사와 Godot headless 테스트 | PASS. |
| 같은 로컬 테스트 키로 연속 2회 빌드 및 서명 | PASS. 두 APK에서 ARM64, 디버그, 기존 패키지 ID, ZIP 무결성, 16KB 정렬, APK SHA-256, 서명 검증을 통과했다. 서로 다른 APK 파일의 서명 인증서 SHA-256은 둘 다 `873b50ff8785ef9ac7fe15d5e67b2f6e306a133513492ef9ccd11e7b1cbb6536`이었다. |
| 임시 키 정리 | PASS. 서명 단계가 끝난 후 복원된 임시 키가 남아 있지 않았다. |
| GitHub Actions Secrets 주입 및 Artifact 생성 | NOT RUN. 운영 테스트 키 등록과 GitHub 워크플로 실행이 필요하다. |
| 스마트폰 업데이트 설치와 저장 데이터 유지 | NOT RUN. 업데이트는 고정 키 APK 두 개로 확인한다. 게임 저장 데이터 검증은 저장 기능 구현 후 진행한다. |

## PB-003 실행 기록

2026-12-01 KST. GitHub main의 `59560e6615915bab977dd934167f8d6116e2eb33`에서 분기했다. Cloud에서 Godot 4.7.2를 사용했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import`, `--quit-after 3`, GDScript `--check-only` | PASS. Cloud 편집기 TCP/ADB 제한 메시지는 기존과 동일했다. |
| `godot --headless --path . --script res://tests/player_catalog_test.gd` | PASS. JSON 로딩과 조회, 중복 카드의 구별과 독립 성장, 잘못된 포지션·능력치·등급·중복 선수 ID 거부, 실패 시 기존 카탈로그 보존 확인. |
| `godot --headless --path . --script res://tests/smoke_test.gd` | PASS. SYSTEM CHECK와 타자·투수 미리보기 표시 확인. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. |
| 로컬 `--export-debug "Android Debug"` | PASS. ZIP 무결성, ARM64 및 패키지 ID, 두 선수 JSON의 원본 일치 및 선수 스크립트 포함 확인. |
| GitHub Actions 고정 서명과 스마트폰 표시 | NOT RUN. 서명 단계는 INFRA-002 그대로이며, 실제 CI 및 스마트폰 동작은 원격 반영 후 확인한다. |

## PB-004 실행 기록

2026-12-01 KST. GitHub main의 `49acdb5a66ac5444091d7d9d7272e60a3d2a2ec7`을 기준으로 Godot 4.7.2에서 검증했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import`, `--quit-after 3` | PASS. 가져오기 및 정상 시작. Cloud 편집기 TCP와 ADB 제한은 기존과 동일했다. |
| `godot --headless --path . --script res://tests/player_catalog_test.gd` | PASS. 가상 선수 12명 로딩 및 기존 선수·카드 검증. |
| `godot --headless --path . --script res://tests/club_test.gd` | PASS. 구단 생성, 카드 등록, 9명 타순과 선발투수·후보, 타순 변경, 유격수·투수 교체, 미보유 카드·부적합 포지션·동일 카드·동일 선수 중복 차단. |
| `godot --headless --path . --script res://tests/smoke_test.gd` | PASS. SYSTEM CHECK, 선수 미리보기, 팀 화면 이동, 타순 변경, 오류 안내, 후보 교체, 복귀 후 세션 상태 확인. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. |
| 로컬 Android ARM64 내보내기 | PASS. APK ZIP 무결성, 패키지 ID, 버전 코드 2, 버전 이름 0.0.2-dev, 구단·선수 JSON과 화면 리소스 확인. |
| 실제 GitHub Actions 및 Android 스마트폰 조작 | NOT RUN. 원격 반영과 고정 서명 CI 빌드 후 확인한다. |

## PB-005 실행 기록

2026-12-01 KST. GitHub main의 `76ebb5494dd03f604123f2cbfffa83a057ecbd68`을 기준으로 Godot 4.7.2에서 검증했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import` 및 `--quit-after 3` | PASS. 가져오기와 시작 확인. Cloud 편집기 TCP 및 ADB 제한 메시지는 기존과 같았다. |
| `godot --headless --path . --script res://tests/match_state_test.gd` | PASS. 초기 상태, 팀 격리, 선발 스냅샷, 이닝·초말·아웃·주자·타순, 기록 초기화, 잘못된 상태·선수 참조 거부 및 종료 검증. |
| `godot --headless --path . --script res://tests/player_catalog_test.gd`, `res://tests/club_test.gd`, `res://tests/smoke_test.gd` | PASS. PB-003·004 및 SYSTEM CHECK 회귀, 편집된 라인업에서 경기 열기, 샘플 상태·초기화·복귀 검증. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. |
| 로컬 Android 디버그 내보내기 | PASS. ZIP 무결성, 경기 모델과 화면 포함, ARM64, 기존 패키지 ID, 버전 코드 3 및 버전명 0.0.3-dev 확인. |
| GitHub Actions 실행 및 실제 스마트폰 조작 | NOT RUN. 워크플로에 새 테스트를 추가했으며, 원격 반영 후 고정 서명 빌드로 확인한다. |

## PB-006 실행 기록

2026-12-01 KST. GitHub main의 `2c893f25c9e46d8bd80922a6c6f2307d2e698928`에서 분기했다. Godot 4.7.2를 사용했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import` | PASS. 스크립트 파싱 오류가 없었다. |
| `godot --headless --path . --script res://tests/plate_appearance_test.gd` | PASS. 확률 합, 고정 시드 1,000회 재현, 컨택·파워·제구 효과, 상황·피로도, 극단값, 잘못된 입력·설정, 100,000회 분포 검증. |
| `player_catalog_test.gd`, `club_test.gd`, `match_state_test.gd`, `smoke_test.gd` headless 실행 | PASS. PB-003~005 회귀, 타석 테스트 출력 및 경기 점수·주자·아웃·타순·기록 보존 검증. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. |
| 로컬 Android 디버그 내보내기 | PASS. ARM64, 기존 패키지 ID, 버전 코드 4, 버전명 0.0.4-dev, ZIP 무결성, 엔진 및 설정 JSON 포함 확인. |
| GitHub Actions 및 스마트폰 실행 | NOT RUN. 새 테스트를 워크플로에 추가했고 실제 원격 실행과 기기 조작은 남았다. |

고정 시드 6006, 능력치 전부 50, 0아웃·주자 없음·피로도 0인 조건에서 100,000회를 실행했다.

| 결과 | 횟수 | 관측 | 예상 |
| --- | ---: | ---: | ---: |
| 삼진 | 22,033 | 22.033% | 22.060% |
| 볼넷 | 8,019 | 8.019% | 8.010% |
| 일반 아웃 | 45,203 | 45.203% | 44.986% |
| 1루타 | 14,879 | 14.879% | 15.003% |
| 2루타 | 5,395 | 5.395% | 5.471% |
| 3루타 | 517 | 0.517% | 0.497% |
| 홈런 | 3,954 | 3.954% | 3.973% |

## PB-007 실행 기록

2026-12-01 KST. GitHub main의 `17c17f1682bdfcb45ac27b06f72d3144aaab7d23`에서 분기했다. Godot 4.7.2를 사용했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import` | PASS. 스크립트 파싱 오류가 없었다. |
| `godot --headless --path . --script res://tests/match_rules_test.gd` | PASS. 주자 점유 8종 × 타석 결과 7종, 만루·비강제 볼넷 및 만루 홈런, 타순 순환과 공수 교대, 9회 초·말 종료, 원정 승리, 연장 끝내기·무승부, 기록 정합성, 잘못된 입력과 종료 후 변경 차단. |
| `player_catalog_test.gd`, `club_test.gd`, `match_state_test.gd`, `plate_appearance_test.gd`, `smoke_test.gd` headless 실행 | PASS. PB-003~006 회귀, 테스트 버튼의 경기 상태 격리, 강제 홈런 득점, 확률 적용 로그 구분, 초기화. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. |
| 로컬 Android 디버그 내보내기 | PASS. ARM64, 기존 패키지 ID, 버전 코드 5, 버전명 0.0.5-dev, APK ZIP 무결성, 규칙 코드와 설정 포함 확인. |
| GitHub Actions 및 스마트폰 실행 | NOT RUN. 규칙 테스트를 워크플로에 등록했고 원격 반영 후 실제 실행을 확인한다. |

## PB-008 실행 기록

2026-12-01 KST. GitHub main의 `621d3553b978ca022335255be48f8acb199cf2bd`에서 분기했다. Godot 4.7.2를 사용했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import` | PASS. 스크립트 파싱 오류가 없었다. |
| `godot --headless --path . --script res://tests/auto_match_test.gd` | PASS. 전체 자동 경기, 승패·무승부, 새 시드·고정 시드, 라인업 복사, 속도·정지·재개, 빠른 종료, 연속 경기, 안전 한도와 종료 후 변경 거부, 최종 기록 정합성. |
| 고정 시드 8000~8099로 전체 100경기 | PASS. 홈팀 56승·43패·1무, 연장 14경기, 경기당 63~97타석, 정상 종료 100/100. |
| 기존 PB-003~007 headless 테스트와 `smoke_test.gd` | PASS. 기존 기능과 분리된 화면, 4배속 일회성 타이머의 실제 진행, 일시 정지·재개, 결과·재경기 및 화면 이탈 시 타이머 해제를 확인했다. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. |
| 로컬 Android 디버그 내보내기 | PASS. ARM64, 패키지 ID, 버전 코드 6, 버전명 0.0.6-dev, APK 무결성과 새 화면·서비스 포함을 확인했다. |
| 실제 GitHub Actions 및 스마트폰 조작 | NOT RUN. 원격 반영 이후 고정 서명 APK로 확인한다. |

## PB-009 실행 기록

GitHub main의 `32933faa9ab1977a460e7b60187d0f28a2fb962b`에서 분기했다. Godot 4.7.2로 검증했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import` | PASS. 스크립트 파싱 및 임포트. |
| `godot --headless --path . --script res://tests/balance_report.gd` | PASS. 기준 및 능력치 교차 축소 검사, 시드 재현, 안전 오류·시드·상태 격리 확인. GitHub Actions에 이 명령을 추가했다. |
| `godot --headless --path . --script res://tests/balance_report.gd -- --full --output=/tmp/pb009/balance.json` | PASS. [전체 분석 보고서](PB-009_BALANCE_REPORT.md) 및 [통계 JSON](pb-009-balance.json). |
| PB-003~008 headless 회귀 및 `smoke_test.gd` | PASS. 1,000경기 요청의 부분 진행과 취소, 다음 100경기 완료, 메인 복귀, 메뉴 타이머 및 분할 빠른 완료. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. |
| 로컬 Android 디버그 내보내기 | PASS. ARM64, 기존 패키지 ID, 버전 코드 7, 버전명 0.0.7-dev, APK ZIP 무결성 및 분석 화면 리소스 확인. |
| 실제 GitHub Actions 및 스마트폰 성능 검증 | NOT RUN. 기존 고정 서명 워크플로를 유지했다. |

## PB-010 실행 기록

GitHub main의 `c0264029def49f93ce843541ef3b06b01b4e579c`에서 분기했다. Godot 4.7.2로 검증했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import` | PASS. 스크립트 파싱 및 임포트. |
| `godot --headless --path . --script res://tests/profile_store_test.gd` | PASS. 새 프로필, 카드 ID·중복 선수·성장 기초값·교체·타순, 20건 제한, 경기 ID 중복 억제, 별도 Godot 프로세스에서 실제 화면 복원. |
| 저장 실패 및 복구 테스트 | PASS. 임시 쓰기·본문 교체 실패 시 기존 본문과 정상 백업 보호, 경기 집계 재시도, 손상 본문 복구, 잘못된 선수·카드 참조와 미래 본문·백업 거부, 두 저장본 손상 시 자동 초기화 방지. |
| PB-003~009 headless 회귀 및 `smoke_test.gd` | PASS. 라인업 자동 저장과 실제 완료 경기 1건, 테스트 경기 미집계, 수동 저장·불러오기, 확인 팝업 선행 및 사용자 확인 후 초기화. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. 저장 검증을 Android 워크플로에 추가했다. |
| 로컬 Android 디버그 내보내기 | PASS. ARM64, 기존 패키지 ID, 버전 코드 8, 버전명 0.0.8-dev, APK ZIP 무결성과 저장 코드 포함 확인. 사용자 저장 파일은 APK에 포함되지 않았다. |
| 실제 GitHub Actions 및 스마트폰 재부팅·같은 서명 업데이트 | NOT RUN. 기존 고정 서명 워크플로를 유지했다. |

테스트는 `user://test-profile-*`과 `user://test-smoke-*`를 사용했으며 전체 테스트 실행에는 별도 XDG 데이터 디렉터리를 사용했다.

## PB-011 실행 기록

GitHub main의 `7be534c6318bba5628c69bab600efe2370d64795`를 기준으로 Godot 4.7.2에서 검증했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --script res://tests/player_growth_test.gd` | PASS. 경기 종료 후 출전 스냅샷 기준 지급, 미완료·후보 제외, 독립 카드 성장, 파일 교체 실패 시 전적·XP 부분 반영 방지, 재시도와 중복 방지, 훈련 저장 및 별도 프로세스 복원 확인. |
| 성장 모델 및 적용 능력치 | PASS. 다중 레벨업, 상한, 이전 레벨 보존, 타자·투수 계수, 기본 능력치 불변, 현재 경기의 스냅샷 및 다음 경기의 확률 반영. |
| `godot --headless --path . --script res://tests/player_growth_test.gd -- --full` | PASS. 레벨 1→4 비교 총 2,000경기에서 정상 종료. [성장 실측](BALANCE.md#육성-전후-비교). |
| PB-003~010 headless 회귀 및 `smoke_test.gd` | PASS. PB-010 저장과 기존 전적 검증, 실제 경기 XP만 지급, 훈련 버튼 중복 입력 차단 및 레벨업 표시. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. CI에는 축소 비교를 포함하는 성장 테스트를 추가했다. |
| 로컬 Android 디버그 내보내기 | PASS. ARM64, 기존 패키지 ID, 버전 코드 9, 버전명 0.0.9-dev, APK 무결성과 성장 설정 및 화면 포함 확인. |
| 실제 GitHub Actions 및 스마트폰 검증 | NOT RUN. 기존 고정 서명 워크플로를 유지했다. |

## PB-012 실행 기록

GitHub main의 `d8a25e97f66c8135918cddf1088855c6c6286d68`를 기준으로 Godot 4.7.2에서 검증했다.

| 검증 | 결과 |
| --- | --- |
| 기존·신규 선수와 확률 | PASS. 기존 12명 JSON 객체 동일, 총 62명 및 10개 필수 포지션, 등급 확률 검증, 빈 풀 차단, 동일 시드 재현, 100,000회 등급 및 등급 내 분포. |
| `godot --headless --path . --script res://tests/recruit_test.gd` | PASS. 1·5장, 신규·중복 표시, 독립 카드 ID와 Lv.1·XP 0, 교체·훈련 연동, 저장 오류 시 부분 추가 차단, 별도 프로세스에서 실패 작업 복구, 반영 저널 중복 방지, 기존 형식과 전적·성장 보존. |
| 대량 카드 보관함 | PASS. 1,019장 중 페이지당 최대 100행, 다음 페이지, 포지션 필터 및 등급 정렬. Cloud headless 페이지 준비 약 8–10ms. |
| PB-003~011 headless 회귀 및 `smoke_test.gd` | PASS. 실제 메인 → 영입 → 5장 결과 → 보관함 → 중복 필터 → 복귀 및 동시 입력 차단. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. Android CI에 영입 테스트를 추가했다. |
| 로컬 Android 디버그 내보내기 | PASS. ARM64, 기존 패키지 ID, 코드 10, 버전명 0.0.10-dev, APK 무결성 및 영입 소재 포함. |
| 실제 GitHub Actions 및 스마트폰 검증 | NOT RUN. 기존 고정 서명 워크플로를 유지했다. |

## PB-013 실행 기록

GitHub main의 `ebad48b4079f99bc0864b776cebdb1ec01350faf`를 기준으로 Godot 4.7.2에서 검증했다.

| 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --script res://tests/tactics_test.gd` | PASS. BALANCED 정확 일치와 시드 재현, 전술별 방향·합계·극단값, 잘못된 설정 거부, 팀 독립성 및 일시 정지 변경·기존 타석 보존, 저장 실패와 v1 복원. |
| `godot --headless --path . --script res://tests/tactics_report.gd` | PASS. 축소된 24개 구성·대진의 홈·원정 비교. CI에서 같은 명령을 실행한다. |
| 전술 전체 비교 `--full` | 28,000경기, 네 결과 JSON의 24개 그룹과 모든 정상 종료를 별도 검증했다. 병렬 실행 외부 명령은 오류 메시지 없이 종료 코드 1을 반환했다. 네 JSON은 완전하며 게임 오류는 0건이었다. [보고서](PB-013_TACTICS_REPORT.md) |
| PB-003~012 headless 회귀 및 `smoke_test.gd` | PASS. 설정 미리보기·저장, MATCH TEST 분포, PAUSE/CHANGE TACTICS/RESUME, 로그와 종료 요약, 다음 경기에서 기본 전술 재사용. |
| `python3 tests/check_project.py`, `actionlint .github/workflows/android-build.yml`, `git diff --check` | PASS. |
| 로컬 Android 디버그 내보내기 | PASS. 기존 패키지 ID·ARM64·버전 코드 11·버전명 0.0.11-dev, 전술 화면과 설정 포함, ZIP 검사. |
| 실제 GitHub Actions 및 스마트폰 실행 | NOT RUN. 고정 서명 설정 유지. |

## PB-014 실행 기록

| 항목 | 결과 |
| --- | --- |
| Godot 4.7.2 headless import, 메인 화면 및 UI 스모크 | 통과. 초기 GOLD 및 빈 방치 수령, 경기 GOLD·XP, 무료 일반 영입 차단 및 1장 비용, 훈련 UI, 기존 메뉴를 검증했다. Cloud의 편집기 디버그 소켓은 열리지 않았으나 import와 스크립트 실행은 완료했다. |
| 경제 테스트 economy_test.gd | 통과. 주입한 UTC 시계로 금액과 분 단위 경계, 최초 실행 및 활성 시간 제외, 미수령 보존, 8시간 상한, 시간 역행, 중복 수령 차단을 검증했다. 프로필 파일 교체 실패를 주입하여 경기·XP·GOLD, 5장 영입과 비용, 훈련, 방치 수령의 부분 반영 차단과 재실행 복구를 확인했다. PB-013 형식에서 초기 GOLD, 카드 ID·XP, 전적과 전술을 보존했다. |
| PB-003~013 headless 회귀 및 축소 통계 | 통과. 기존 선수, 라인업, 경기, 성장, 영입, 전술 스크립트 테스트와 밸런스 및 전술 보고서 스크립트를 실행했다. |
| 프로젝트 정적 검사 | JSON 7종, Git 공백 검사 및 actionlint 통과. |
| 로컬 Android debug 내보내기 | 통과. ZIP 무결성, 정렬, ARM64, 디버그 APK, 기존 패키지 ID와 버전 코드 12를 확인했다. |
| GitHub Actions 실행, 고정 서명 업데이트, Android 실기기 | 미실행. 기존 워크플로에 경제 테스트를 등록했다. APK 설치 후 앱 전환과 재부팅, 기존 프로필 보존을 기기에서 확인해야 한다. |

[1·7·30일 경제 분석](PB-014_ECONOMY_REPORT.md)

## PB-015 실행 기록

| 항목 | 결과 |
| --- | --- |
| Godot 4.7.2 import, 메인 실행, 파싱 및 headless 테스트 | 통과. 워크플로와 같은 기존 테스트와 보고서 스크립트, 경제 테스트, 신규 타격 테스트까지 15개를 실행했다. |
| 타격 도메인 | 통과. 네 구종의 출발·도착과 중간 점, 궤적 연속성과 비행 시간, 고정 시드, 판정 구간 경계, 공간상 접촉 불가, 볼·스트라이크, 4볼·3스트라이크, 2스트라이크 파울, 결과 확정 이후 중복 차단을 확인했다. |
| 능력치 및 프레임 샘플 | 통과. 500개 시드에서 컨택과 파워의 영향, 동일 시드에서 구속과 제구의 영향, 30·60·120FPS 샘플에서 동일 터치 시각의 결과 일치를 확인했다. |
| 연습 화면과 데이터 분리 | 통과. 주입 시계로 앱 정지·복귀·수동 재개, 완료 타석 집계 및 화면 이탈을 확인했다. 세 화면 크기에서 구장 영역과 조작 버튼이 표시됐다. 연습 전후 구단·전적·경제 블록은 동일했다. |
| 정적 검사 및 APK | JSON 7종과 actionlint, Git 공백 검사 통과. 로컬 내보내기에서 APK ZIP, 정렬, 서명 구조, ARM64, 기존 패키지, 버전 코드 13, 진동 권한, 배팅 JSON을 검증했다. |
| GitHub Actions, Android 실기기 | 미실행. 화면 안전 영역과 실제 공 움직임·터치 반응, 사운드·진동, 기존 고정 서명 APK 위 업데이트를 실기기에서 확인한다. |

## PB-016 실행 기록

| 항목 | 결과 |
| --- | --- |
| 통합 테스트 | 통과. AUTO 호환, 홈팀에만 중요 상황 및 수동 타석 제안, 타석·경기 식별자 검증, 취소와 단일 자동 전환, 경기 속행과 빠른 완료를 확인했다. |
| 실경기 규칙·보상 | 통과. 직접 타격 안타·볼넷·홈런·삼진, 주자와 기록, 이닝 전환, 9회 끝내기와 연장 끝내기, 전적·선수 XP·GOLD의 단일 저장을 확인했다. |
| 모바일 제어 및 연출 이벤트 | 통과. 헤드리스 UI에서 경기 중 타이머 잠금, 앱 정지·명시적 재개, 타격 결과 후 자동 재개, 동일 입력 재전송 차단, 효과 구독 데이터 변경이 결과에 영향을 주지 않는 것을 확인했다. |
| 밸런스 | 통과. 7조건 1,750경기를 모두 완료했다. AUTO와 개입하지 않은 SEMI AUTO의 양 팀 기록 250쌍이 일치했다. 수동 고성능 정책의 수익 및 승률 편향을 보고했다. |
| 회귀 및 정적 검사 | Godot 4.7.2 헤드리스 테스트·분석 스크립트 17종, JSON 8종, actionlint, Git 공백 검사 통과. CI에 통합 테스트와 56경기 분석을 등록했다. 기준 커밋과 AUTO 시드 40개의 점수, 전체 타석 수, 결과별 수를 별도로 비교해 일치를 확인했다. |
| 로컬 Android 내보내기 | 통과. APK ZIP 무결성, 정렬, 로컬 디버그 서명, ARM64, 기존 패키지 ID, 버전 코드 14 및 개입 설정 파일 원본 일치를 확인했다. |
| GitHub Actions 및 Android 실기기 | 미실행. 기존 서명으로 업데이트 설치, 타격 화면 터치, 앱 전환과 경기 복귀를 기기에서 확인한다. |

[PB-016 밸런스 분석](PB-016_BATTING_REPORT.md)

## PB-017 실행 기록

| 항목 | 결과 |
| --- | --- |
| Godot 4.7.2 자동 검증 | 통과. PB-003~016 회귀와 신규 presentation_test.gd까지 18개 스크립트를 실행했다. GitHub Actions 기존 Android 작업에 동일 테스트를 등록했다. |
| 한국어, 메뉴, 화면 비율 | 통과. 글꼴의 한글 글리프, 로비·설정·구단·영입·보관함·성장·전술·방치·타격·실경기·저장 진입을 확인했다. 360×640, 393×852, 540×720, 340×400 모의 창에서 고정 메뉴와 조작부를 검사했다. 논리 좌표 안전 여백 변환을 단위 검증했다. |
| 카드팩, 저장 데이터 분리 | 통과. 한 장·다섯 장 저장 후 효과를 시작하고 건너뛰기와 완료 전 종료 후 카드·골드 유지 및 재실행 복구를 확인했다. 기존 경기·성장·방치 회귀도 통과했다. |
| 타격 효과 | 통과. 프리셋 6종의 설정, 실제 정타와 홈런을 구분하는 조건, 옵션 저장과 효과 감소 상태에서 경기·저장 데이터가 바뀌지 않는 것을 확인했다. |
| 렌더링과 캡처 | Linux 가상 디스플레이에서 Godot Compatibility와 Mesa llvmpipe로 720×1280 PNG 8장을 캡처했다. 로비, 구단, 카드, 영입, 비행 중 타격, 정타, 홈런 및 경기 결과를 확인했다. 인증·개인 데이터 대신 테스트 프로필을 사용했다. |
| 로컬 Android 내보내기 | APK ZIP 무결성, 정렬, 로컬 디버그 서명, ARM64, 패키지 ID, 버전 코드 15 및 한국어 리소스 포함을 확인했다. |
| Android 실기기·GitHub Actions | 미실행. 상태 표시줄·노치·폴더블·팝업 실제 배치, 30·60FPS 성능, 햅틱과 음량, 고정 서명 업데이트를 실기기에서 추가 확인한다. |

렌더링 캡처는 그래픽 디스플레이에서 다음 명령으로 재현할 수 있다.

```sh
godot --resolution 720x1280 --path . --script res://tests/presentation_test.gd -- --capture-dir=/absolute/existing/folder
```

## PB-017A 실행 기록

| 항목 | 결과 |
| --- | --- |
| 관절 리그와 공 연결 | 통과. 손의 릴리스 앵커와 궤적 시작점, 스윙 양손·배트 축, 접촉 유효 지점, 헛스윙 분리 및 준비·팔로스루 연속성을 확인했다. |
| 주자와 잔루 | 통과. 8개 베이스 점유 조합, 볼넷 진루, 2루타 득점 두 경로, 일반 3아웃과 끝내기 잔루, 공수 교대 초기화를 확인했다. 고배속과 빠른 진행은 확정된 베이스 위치로 즉시 맞춘다. |
| 판정과 레이아웃 | 통과. 30·60·120FPS 판정 일치, 타격 구장과 버튼 영역 분리, 점수판 폭을 확인했다. 기준 PB-017과 자동 경기 40시드의 점수·타석·결과가 일치했다. 직접 타격의 500시드 능력 비교 수치도 일치했다. |
| 자동 회귀 | Godot 4.7.2에서 이전 테스트를 포함한 스크립트 19개와 프로젝트 검사, actionlint, Git 공백 검사를 통과했다. SD 모션 테스트를 CI에 등록했다. |
| 실행 화면 | Linux의 Godot Compatibility 실행에서 720×1280 PNG 5장, 30FPS MP4 112프레임을 캡처했다. 영상용 테스트에서는 정타와 주자 이동을 재현하도록 입력과 경기 상태를 준비했다. |
| Android 실기기와 GitHub Actions | 미실행. 상태 표시줄·폴더블의 실제 배치, 터치·음성 동기화 체감 및 기기 성능은 추가 확인이 필요하다. |

## PB-017B 실행 기록

| 항목 | 결과 |
| --- | --- |
| 제공 아트 및 좌표 | 통과. 9프레임의 크기·공통 발 앵커, 5번 프레임의 배트 픽셀, 시각 접촉 좌표, 30·60·120FPS 샘플에서의 프레임 재생·회복 및 세 가지 화면 비율의 구장 종횡비·앵커를 확인했다. |
| 타격·경기·저장 | Godot 4.7.2 테스트 스크립트 19개 통과. 기존 판정 시계, 정타·홈런 효과, 릴리스, 자동 경기 기록, 주자 배치·잔루, 영입·성장·경제, 저장 복원 등을 포함한다. JSON 검사, actionlint, Git 공백 검사도 통과했다. |
| 실행 화면 | Linux Godot Compatibility에서 720×1280 PNG 5장과 30FPS MP4 112프레임을 캡처했다. 영상은 정타와 주자 이동을 재현하는 테스트 입력을 사용했다. |
| Android 실기기 및 GitHub Actions | 미실행. 실기기 화면 비율, 터치 반응, 폴더블·분할 화면의 시각 품질, 고정 서명 업데이트는 기기에서 확인한다. |

## PB-017C 실행 기록

| 항목 | 결과 |
| --- | --- |
| 프레임·좌표·판정 | 통과. 30·60·120FPS 샘플에 9프레임이 나타나고 회복한다. 배트 5번 접촉 좌표, 정타 히트스톱, 대기 고정 뒤꿈치, 두 관절 길이, 구장 3종의 투수 릴리스와 투구 시작 좌표를 검사했다. 기존 시간 기반 입력 검증도 통과했다. |
| 모바일 레이아웃·회귀 | Godot 4.7.2 헤드리스 테스트 19개와 JSON·워크플로 문법·공백 검사 통과. 크기를 바꾼 창의 타격 구장과 조작부, 기존 경기·저장·경제를 확인했다. |
| 실제 렌더링 | Linux Compatibility에서 720×1280 정지 PNG 5장, 82개 프레임의 정상(30FPS)·절반 속도 영상(15FPS)을 생성했다. 두 영상은 같은 테스트 시나리오로 투구부터 회복까지 보여 준다. |
| Android 실기기와 GitHub Actions | 미실행. 실제 입력 체감·노치·분할 화면 및 고정 서명 업데이트 설치를 기기에서 검증한다. |

## PB-017C-R1 실행 기록

| 항목 | 결과 |
| --- | --- |
| Godot 4.7.2 회귀 | 기존 19개 및 R1 추가 테스트 1개 통과. 30·60·120FPS의 프레임과 접촉 소켓, 비행 깊이, 투수 소켓, 다섯 시각 궤적을 검사했다. |
| 구속과 입력 | 구속별 조건당 360회, 고정 시드. 0ms·45ms 각 270회 입력 콜백 계측 및 확정 결과 일치 확인. [측정 세부사항](PB-017C-R1_MOTION_REPORT.md) |
| 그래픽 실행 | Linux Godot Compatibility에서 구속별 168프레임, 타구별 195프레임, 히트스톱 비교 78프레임을 30FPS 영상으로 내보내 디코딩까지 검사했다. |
| Android 실기기 및 GitHub Actions | 미실행. 신규 원화와 모바일 체감 및 실제 지연은 승인 대기다. |

## PB-017C-R2 실행 기록

| 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, Godot 4.7.2 import 및 메인 씬 로드 | 통과 |
| `godot --headless --path . --script res://tests/<suite>.gd` | 17개 테스트 통과. 자동 경기 바로가기, 이닝 점수판, 실전 직접 타격 HUD, 한글·영어 로캘 및 터치 버튼 배치를 확인했다. |
| Godot Compatibility 720×1280 | 로비·자동 경기·실전 직접 타격을 렌더링했다. |
| `actionlint .github/workflows/android-build.yml`, `git diff --check` | 통과 |
| 고정 서명 GitHub Actions·Android 설치 및 터치 | NOT RUN. GitHub 빌드 및 실기기 검수 대상이다. |

## PB-017C-R3 실행 기록

| 검증 | 결과 |
| --- | --- |
| Godot 4.7.2 import, `python3 tests/check_project.py`, `git diff --check`, `actionlint` | 통과 |
| Android CI의 GDScript 실행 목록 | 20개 통과. R2의 17개는 `*_test.gd`만 센 수치다. R1과 R3의 20개에는 `balance_report`, `tactics_report`, `match_intervention_report`가 포함되며 빠지거나 이름이 바뀐 테스트는 없다. |
| UI·경기 스냅샷 | 로비 4개 비율 및 자동 경기 720×1280·360×800·340×400 레이아웃, 동일 주자 상태, 카운트·조작·카드 가시성과 프리뷰 저장 격리 확인. |
| 영상 | Godot Compatibility 720×1280에서 로비·자동 경기·실전 타격·미리보기를 캡처했다. 타자 비교의 1배속·¼배속 영상을 생성했다. |
| GitHub Actions 고정 서명 및 Android 실기기 | NOT RUN. 실제 설치·터치 및 시각 품질 승인은 별도다. |

## PB-017C-R4 실행 기록

| 검증 | 결과 |
| --- | --- |
| Godot 4.7.2 import, `python3 tests/check_project.py`, `actionlint`, `git diff --check` | 통과 |
| Android CI의 GDScript 실행 목록 | 20개 통과. 기존 저장·경기·성장 회귀 포함. |
| 신규 연출 검증 | 타구 카메라 시작·복귀 및 최대 오프셋, 확정 안타의 수비 반응, 즉시 결과에서 이전 애니메이션 정리. 기존 테스트의 투구 릴리스·접촉 좌표 및 주자 경로 검증 유지. |
| Godot 표시 | 720×1280 전체 및 540×720 팝업형 창을 사용했다. 촬영은 정상 시간 간격의 투구·스윙 및 자동 경기 UI 프레임으로 기록했다. |
| GitHub Actions 고정 서명 및 Android 실기기 | NOT RUN. 실제 터치·진동·최종 시각 품질은 실기기 검수 대상이다. |

## PB-017C-R5 실행 기록

| 검증 | 결과 |
| --- | --- |
| Godot 4.7.2 import, `python3 tests/check_project.py`, `actionlint`, `git diff --check` | 통과 |
| Android CI의 GDScript 실행 목록 | 회귀·분석 20개 통과. 저장을 새 프로세스에서 열어 복원한 선발 라인업까지 확인했다. |
| UI 확대 검증 | 720×1280, 360×800, 540×720, 340×400에서 주요 조작이 화면에 들어오는지 확인했다. 영입 건너뛰기 후 저장 유지, 훈련 골드 차감·XP, 결과 재표시의 보상 중복 방지를 확인했다. |
| 실행 캡처 | Godot Compatibility 720×1280에서 로비, 선수단, 영입, 성장, 경기 결과 다섯 화면을 확인했다. |
| GitHub Actions 고정 서명 및 Android 실기기 | NOT RUN. 고정 서명 설치와 기기 검수는 별도다. |

## PB-UX-001 실행 기록

| 검증 | 결과 |
| --- | --- |
| Godot 4.7.2 import, `python3 tests/check_project.py`, `actionlint`, `git diff --check` | 통과 |
| Android CI 목록의 GDScript 회귀·분석 | 20개 통과. 로비 변경에 따른 테스트 위치를 새 씬으로 업데이트했다. |
| 신규 로비 계약 | 독립 씬에서 주입한 금액·보상을 표시하고 직접·자동·보상 요청을 발행했다. 통합 테스트에서 실제 프로필의 정보, 두 경기 모드, 보상·영입·성장·선수단 및 돌아가기 동작을 확인했다. |
| 화면 | 720×1280의 신규·기존 로비를 승인 시안과 비교했다. 360×800과 540×720 데스크톱 렌더링 및 여러 창 크기의 하단 조작 영역을 확인했다. |
| Android APK·실기기 | NOT RUN. 이번 로비 검수는 Godot 로컬 실행을 사용했다. |

## PB-UX-001-R1 실행 기록

- Godot 4.7.2 import, 프로젝트 검사, `actionlint`, `git diff --check`를 통과했다.
- CI 목록의 회귀·분석 20개를 실행했다. 최종 아트와 아이콘 메뉴 연결 변경 후 화면 통합 테스트를 다시 실행했다.
- Godot에서 720×1280, 360×800, 540×720 창을 캡처하고 승인 시안 및 이전 로비와 같은 9:16 비율로 비교했다.
- Android APK·실기기 테스트는 NOT RUN이다. 이번 변경은 로비 시각 검수 대상이다.

## PB-UX-002 실행 기록

- Godot 4.7.2 import, `python3 tests/check_project.py`, `actionlint` 및 `git diff --check` 통과.
- CI 목록의 회귀·분석 20개 통과. 실전 타석 완료·취소·복귀·보상 중복 방지, 자동 경기의 주자 스냅샷과 배속을 확인했다.
- 직접 경기장이 720×1280에서 높이의 60~70%인지 확인했다. 좁은 화면과 팝업의 고정 조작, 기록 접기·펼치기, 신규 직접 경기 씬을 검증했다.
- 720×1280 비교 캡처 및 좁은 창·팝업 캡처를 검토했다. APK 빌드와 Android 확인은 NOT RUN이다.

## PB-018D — league persistence (candidate)
- Optional profile league extension, staged game/round commit, lobby entry.
- `godot --headless --path . --script res://tests/league_persistence_test.gd` — NOT RUN locally; CI pending.
- Android layout, real process restart and recovery QA pending. No league rewards or manual season play.

## PB-UX-003 복구 검증

- 검증 환경은 Godot 4.7.2 Linux headless다. 기존 커밋 `97d59fd`의 실행 기록에서 44개 테스트 및 통계 명령 가운데 43개가 통과했다.
- `presentation_test.gd`는 기존 실행에서 임시 저장 디렉터리 생성에 실패했다. 쓰기 가능한 새 `XDG_DATA_HOME`에서 `godot --headless --path . --script res://tests/presentation_test.gd`를 다시 실행해 통과했다.
- 같은 방식으로 `character_motion_test.gd`, `live_batting_motion_test.gd`, `match_intervention_test.gd`, `signature_match_test.gd`를 재실행했고 모두 통과했다. 손 릴리스, 공·배트 접촉, 직접 타석과 필살기 중복 요청 차단을 검증했다.
- 보존된 ARM64 검사용 APK 로그에서 `97d59fd`, 버전 `0.0.23-dev` (24), CRC, 두 캐릭터 씬의 포함을 확인했다. Android 실기기 프레임률 및 고정 서명 업데이트 설치는 NOT RUN이다.

## 승인 UI 디자인 검증

- Godot 4.7.2에서 `tests/*_test.gd`와 통계 보고서 3개를 실행했다. 선수 성장 화면 테스트는 훈련 후 골드 차감, XP 증가, 게이지 갱신과 승인 Theme 적용을 확인한다.
- PNG 35개의 규격·알파 채널과 카드 5종의 내부 투명 영역을 확인했다.
- Linux Godot Compatibility에서 실제 선수 성장 메뉴의 720×1280, 480×960, 540×720 창을 캡처했다. Android 설치와 실기기 화면 검수는 NOT RUN이다.

## PB-CLAUDE-001 로비 재설계 검증

2026-12-05 UTC · Claude Code 클라우드 컨테이너(Linux x86_64). 공식 Godot 4.7.2.stable.official.ed1daf0bf(SHA-256 CI 값과 일치), Mesa llvmpipe OpenGL 4.5, Xvfb를 사용했다. 기준 커밋은 `2a91380`이다.

| 실제 명령 | 결과 |
| --- | --- |
| `godot --headless --path . --editor --import` | PASS · 종료 코드 0 |
| 변경 전 `python3 tests/check_project.py` 및 `tests/*_test.gd` 41개 | PASS · 모두 종료 코드 0(기준선) |
| 변경 후 `python3 tests/check_project.py`, `tests/*_test.gd` 41개 `--check-only` 및 실행 | PASS · 모두 종료 코드 0 |
| `godot --headless --path . --script res://tests/lobby_navigation_test.gd` | PASS · 리그·장비·구단 시설·미션·가이드를 실제 메인에서 열고 로비로 복귀, 구단 데이터 불변 |
| `presentation_test.gd`의 로비 검사 | PASS · 17개 경로의 단일 노출, 하단 탭 6개 화면 내 배치, 모든 로비 버튼 56×56 이상, 천 단위 골드와 보상 알림. 리그 탭 경로를 일부러 바꾸면 실패(종료 코드 1)하는 것을 확인했다. |
| `balance_report.gd`, `tactics_report.gd`, `match_intervention_report.gd` | PASS · 종료 코드 0 |
| `godot --headless --path . --quit-after 3`, `main.gd --check-only`, `git diff --check` | PASS |
| `xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/lobby_capture.gd -- --capture-dir=...` | PASS · 변경 전후 각각 720×1280, 360×800, 320×568, 412×915, 540×720 창의 실제 렌더링 캡처. 결과는 `docs/pb-claude-001/` |
| Android APK 빌드, 실기기 설치·터치·노치 안전 영역 | NOT RUN · 이 컨테이너에 Android SDK·서명 키가 없다. CI `Android APK` 워크플로와 실기기 검수가 필요하다. |

## PB-SYSTEM-001 검증

- Godot 4.7.2에서 기존 테스트·통계 명령과 신규 `tests/system_001_test.gd`를 합쳐 총 46개 통과. `godot --headless --path . --script res://tests/system_001_test.gd`로 연속 라운드 신호, 시드 점수 대조, 10장 일괄 저장, 재시도·재실행, 자동 영입 중단·한도·등급·저장 실패를 검증했다.
- Linux Godot Compatibility에서 리그, 10연 결과, 자동 영입 확인창과 최종 결과를 캡처했다. Android 실기기 터치·성능 및 APK 검증은 NOT RUN이다.
## PB-CLAUDE-002 선수 관리 UI 재설계 검증

2026-12-05 UTC · Claude Code 클라우드 컨테이너(Linux x86_64). 공식 Godot 4.7.2.stable.official.ed1daf0bf, Mesa llvmpipe OpenGL 4.5, Xvfb를 사용했다. 기준 커밋은 `de043a5`이다.

| 실제 명령 | 결과 |
| --- | --- |
| 기준선(`de043a5` 별도 작업 트리) `godot --headless --path . --editor --import`, `python3 tests/check_project.py`, `tests/*_test.gd` 42개 `--check-only` 및 실행 | PASS · 모두 종료 코드 0(42개 통과) |
| 변경 후 `godot --headless --path . --editor --import` | PASS · 종료 코드 0 |
| 변경 후 `python3 tests/check_project.py`, `tests/*_test.gd` 43개 `--check-only` 및 실행(CI `godot-test.yml`과 같은 반복) | PASS · 모두 종료 코드 0. 로그에 `SCRIPT ERROR`와 신규 파일 관련 오류 없음 |
| `godot --headless --path . --script res://tests/roster_ui_test.gd` | PASS · 보관함 카드 값·중첩 없음·중복·시그니처·정렬·등급 필터, 상세 OVR·훈련·레벨 업·선발 배치, 선수단 선발/후보 분리·후보 정렬과 흐림·타순·자동 배치, 성장 예상·전후·중복 탭 방지, 세 화면 × 5개 해상도 레이아웃 |
| 위 테스트의 검출력 확인 | 선수단 카드 폭을 스크롤 폭 + 40px로 일부러 바꾸면 화면 넘침·버튼 잘림으로 실패(종료 코드 1)하는 것을 확인한 뒤 되돌렸다 |
| `smoke_test.gd`, `presentation_test.gd`, `recruit_test.gd`, `profile_store_test.gd` | PASS · 선수 관리 화면 검사를 새 위젯에 맞게 수정(`docs/PB-CLAUDE-002_ROSTER.md` 변경 기록). recruit_test 1,019장 보관함 첫 페이지 구성 40.4ms |
| `balance_report.gd`, `tactics_report.gd`, `match_intervention_report.gd` | PASS · 종료 코드 0 |
| `godot --headless --path . --quit-after 3`, `main.gd --check-only`, `git diff --check` | PASS |
| `xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/roster_capture.gd -- --capture-dir=...` | PASS · 변경 전 13장, 변경 후 16장(720×1280, 720×1600, 폴드 커버 720×1840, 폴드 펼침 1068×1280과 상세·슬롯 선택·훈련 직후). 비교 이미지는 `docs/pb-claude-002/` |
| `tests/lobby_capture.gd`로 로비 720×1280 렌더링 후 PB-CLAUDE-001 결과 PNG와 픽셀 비교 | PASS · 차이 0픽셀(`lobby_tokens.gd`·`lobby_action.gd` 변경 후에도 로비 동일) |
| Android APK 빌드, 실기기 설치·터치·노치 안전 영역 | NOT RUN · 이 컨테이너에 Android SDK·서명 키가 없다. CI `Android APK` 워크플로와 실기기 검수가 필요하다. |

## PB-CLAUDE-002-R1 저장 호환 긴급 수정 검증

2026-12-06 UTC · Claude Code 클라우드 컨테이너(Linux x86_64). 공식 Godot 4.7.2.stable.official.ed1daf0bf, Mesa llvmpipe OpenGL 4.5, Xvfb를 사용했다. 기준 커밋은 `08f7a32`, 비교 커밋은 `3fc6a81`(PB-SYSTEM-001)이다.

| 실제 명령 | 결과 |
| --- | --- |
| 실기기 순서 재현: `3fc6a81` 작업 트리에서 `user://profile-dev/test-sim-…`에 골드 지급·10/1/5장 영입·훈련 후, 같은 폴더를 `08f7a32`로 열기(임시 스크립트, 커밋하지 않음) | 재현 · `No valid save or backup. Files were preserved.`, `club=false`, 로비 구단명 `PROJECT BASEBALL`. 실행 전후 저장 파일 SHA-256 동일(파일 보존) |
| 픽스처 생성: `3fc6a81`에서 저장 API로 `ten_pack`(3전, 1/5/10장, 훈련)과 `pending_ten`(10장 저널 기록 후 프로필 교체 실패)을 저장 | `tests/fixtures/pb_system_001` 6개 파일 |
| `godot --headless --path . --script res://tests/save_compat_test.gd` (수정 전 저장 코드로 되돌려 실행) | FAIL(의도) · 두 프로필 거부, `No valid save or backup`, 대기 10장 저널 `Recruitment journal is invalid` |
| 같은 테스트(수정 후) | PASS · 두 프로필 검증, 대기 10장 팩 1회 반영(23장, 998,000 골드, 저널 제거, 재실행 시 중복 없음), 신규 설치, 실제 메인 씬에서 구단명·골드 996,425·1승 1패 1무·전력 표시, 로비 버튼 15개(홈 제외) 진입·복귀와 설정 열기·닫기, 720×1280·720×1600·720×1840·1068×1280에서 하단 탭·구단명 화면 안 |
| 기기 시뮬레이션: 수정 빌드로 `3fc6a81` 저장 열기 → 다시 `3fc6a81`로 열기 | PASS · 양쪽 모두 `Ember Harbor Foxes`, 23장, 997,900 골드 |
| 기기 시뮬레이션: `08f7a32`로 생성·플레이한 저장(1/5장, 훈련)을 수정 빌드로 열기, 수정 빌드 신규 설치 플레이 | PASS · 19장, 999,100 골드 유지 / 신규 프로필 생성·영입·훈련 |
| `python3 tests/check_project.py`, `tests/*_test.gd` 44개 `--check-only` 및 실행(CI `godot-test.yml`과 같은 반복) | PASS · 44개 모두 종료 코드 0 |
| `balance_report.gd`, `tactics_report.gd`, `match_intervention_report.gd`, `godot --headless --path . --quit-after 3`, `git diff --check` | PASS |
| `xvfb-run` 실제 렌더링: PB-SYSTEM-001 저장으로 수정 전후 로비(720×1280, 폴드 커버 720×1840, 폴드 펼침 1068×1280) | PASS · 수정 후 구단명·골드·전적 표시, 저장 오류 문구 없음. `docs/pb-claude-002-r1/` |
| 하단 내비게이션 잘림 | 재현 안 됨 · 모든 해상도에서 내비게이션이 화면 맨 아래 안쪽. Android 시스템 탐색 바·안전 영역은 실기기 확인 필요 |
| Android APK 빌드, 실기기 업데이트 설치(3fc6a81 → R1)·신규 설치·폴드 커버/펼침·3버튼/제스처 탐색 | NOT RUN · 이 컨테이너에 Android SDK·서명 키·기기가 없다 |

## PB-SYSTEM-001-R1 검증

- Godot 4.7.2 Linux headless에서 `godot --headless --path . --script res://tests/<test>.gd`로 총 47개 테스트 및 통계 명령을 실행해 통과했다.
- `league_auto_r1_test.gd`로 중복 신호 800개, 즉시 재입력, 1·5·10·시즌 종료, 진행 중인 경기만 저장하는 중단, 저장 실패와 중복 보상 방지, 재실행을 검증했다.
- Linux Godot Compatibility 실행 화면과 MP4를 확인했다. Android 실기기 터치 지연 및 APK 설치는 NOT RUN이다.
## PB-CLAUDE-003 선수 영입 UI · 개봉 연출 개편 검증

2026-12-06 UTC · Claude Code 클라우드 컨테이너(Linux x86_64). 공식 Godot 4.7.2.stable.official.ed1daf0bf, Mesa llvmpipe OpenGL 4.5, Xvfb를 사용했다. 기준 커밋은 `7abff98`이다.

| 실제 명령 | 결과 |
| --- | --- |
| 기준선(`7abff98` 별도 작업 트리) `python3 tests/check_project.py`, `tests/*_test.gd` 45개 `--check-only` 및 실행 | PASS · 45개 모두 종료 코드 0 |
| 변경 후 `python3 tests/check_project.py`, `tests/*_test.gd` 46개 `--check-only` 및 실행(CI `godot-test.yml`과 같은 반복) | PASS · 46개 모두 종료 코드 0. 첫 실행에서 `smoke_test.gd`가 실패했다(`%Owned` 문구를 번역 키 대신 한국어 리터럴로 바꿔 영어 로캘 검사 문자열과 달라짐). 기존 번역 키 `GOLD: %d  ·  Owned cards: %d`로 되돌린 뒤 전체를 다시 실행해 통과 |
| `godot --headless --path . --script res://tests/recruit_ui_test.gd` | PASS · 상품 가격·부족 사유·확률 시트, 1·5·10회 같은 프레임 두 번 탭 시 1회 차감, 결과 카드와 저장 영입 일치, BEST·등급/신규/중복 칩·스포트라이트, 다시 영입 1회, 연출 중 구매 거부·시그니처 연출·끝까지 재생·건너뛰기·연출 생략, 자동 영입 설정·A 이상 중단·진행 표시·소비 골드 일치·결과·닫기, 5개 해상도 레이아웃, 저장 실패 대기·재시도·재시작 |
| 위 테스트의 검출력 확인 | `_purchase`의 `_busy` 검사를 지우면 `1/5/10-card pack did not charge exactly once`, `A pack was bought during the reveal`로 실패(종료 코드 1)하는 것을 확인한 뒤 되돌렸다 |
| `save_compat_test.gd`(PB-SYSTEM-001 저장 픽스처) | PASS · 저장 형식 변경 없음 |
| 기존 저장 영입 확인(임시 스크립트, 커밋하지 않음): `ten_pack`·`pending_ten` 픽스처 복사본을 실제 메인 씬으로 열고 연출을 켠 채 10회(같은 프레임 두 번 탭) → 연출 중 1회 탭 → 건너뛰기 → 1회 → 건너뛰기 → 재시작 | PASS · `ten_pack` 29장·996,425 → 40장·993,125, `pending_ten` 23장·998,000 → 34장·994,700(각각 11장·3,300 골드만 반영), 재시작 후 동일. 임시 폴더 삭제 |
| `signature_recruit_test.gd`, `recruit_test.gd`, `system_001_test.gd`, `presentation_test.gd`, `smoke_test.gd`, `lobby_navigation_test.gd`, `roster_ui_test.gd` | PASS · 전체 반복에 포함. `presentation_test.gd`는 결과 위젯 검사 1개를 교체(`docs/PB-CLAUDE-003_RECRUIT.md` 변경 기록) |
| `balance_report.gd`, `tactics_report.gd`, `match_intervention_report.gd` | PASS · 종료 코드 0 |
| `godot --headless --path . --quit-after 3`, `git diff --check` | PASS · 오류·경고 출력 없음 |
| `xvfb-run -a -s "-screen 0 1200x1900x24" godot --path . --rendering-driver opengl3 --script res://tests/recruit_capture.gd -- --capture-dir=... --prefix=before|after` | PASS · 변경 전후 각 22장(720×1280, 폴드 커버 720×1840, 폴드 펼침 1068×1280, 360×800 메인·10연 결과, 연출 중간 프레임, 자동 영입 설정·진행·결과). 비교 이미지는 `docs/pb-claude-003/` |
| 같은 스크립트 `--mode=video`, `--fixed-fps 30 --write-movie`(임시 `override.cfg`로 창 720×1280) | PASS · 변경 전 13.9초, 변경 후 19.6초 720×1280 영상(10회 → 1회 → 5회 건너뛰기). `override.cfg`는 기록 후 삭제 |
| Android APK 빌드, 실기기 터치·진동·효과음·안전 영역·파티클 성능 | NOT RUN · 이 컨테이너에 Android SDK·서명 키·기기가 없다 |

## PB-CLAUDE-004 리그 UI 개편 검증

2026-12-06 UTC · Claude Code 클라우드 컨테이너(Linux x86_64). 공식 Godot 4.7.2.stable.official.ed1daf0bf, Mesa llvmpipe OpenGL 4.5, Xvfb를 사용했다. 기준 커밋은 `d8262b9`이다.

| 실제 명령 | 결과 |
| --- | --- |
| 기준선(`d8262b9` 별도 작업 트리) `godot --headless --path . --editor --import`, `python3 tests/check_project.py`, `tests/*_test.gd` 47개 `--check-only` 및 실행 | PASS · 47개 모두 종료 코드 0 |
| 변경 후 `python3 tests/check_project.py`, `tests/*_test.gd` 48개 `--check-only` 및 실행(CI `godot-test.yml`과 같은 반복) | PASS · 48개 모두 종료 코드 0. 기존 리그 테스트(`league_screen_test`, `league_auto_r1_test`, `league_persistence_test`, `league_runner_test`, `league_season_test`, `league_reward_test`)와 `lobby_navigation_test`, `save_compat_test`는 수정 없이 통과 |
| `godot --headless --path . --script res://tests/league_ui_test.gd` | PASS · 한국어 문구, 순위표·시즌 카드와 `standings()` 일치, 수동 3회 탭 1경기 저장, 일반 5라운드 진행 패널·신호, 고속 중단 시 진행 중 경기만 저장, 일정 점수·승패와 저장 결과 일치, 타자·투수 행 수, 4개 해상도 버튼·순위표 6행 표시, 시즌 종료 연출·보상·등급 변화 1회, 재진입, 다음 시즌 |
| 위 테스트의 검출력 확인 | 다음 시즌 패널 채우기 호출 제거 → `Next season panel is empty`, 진행 패널 숨김 → `Automatic run did not show its progress panel`로 실패(종료 코드 1) 확인 후 되돌림 |
| 기존 저장 호환(임시 스크립트, 커밋하지 않음): `d8262b9`에서 실제 저장소·세션으로 시즌 중반(25경기), 시즌 종료(2위, 보상 1,200), 2시즌 진행 중(이력 1, 마이너 리그) 저장을 만든 뒤 복사본을 변경 후 메인 씬에서 리그 화면으로 열기 | PASS · 세 저장 모두 시즌 ID·결과 수·골드·이력 그대로, 연출 재생 없음, 진행률 `25 / 90경기` 등 표시와 순위 요약 일치. 중반 저장은 다음 라운드 + 자동 5라운드 후 42경기 저장·재시작 유지. 종료 저장은 다음 시즌 시작 시 골드 변동 없음, 마이너 리그 2시즌. 2시즌 저장은 고속으로 끝까지 진행 후 보상 1회, 재저장 시 추가 지급 없음. 원본 저장 파일 SHA-256 동일 |
| `league_auto_r1_test.gd` 3회의 `refresh_usec`(변경 전/후) | 2,299–3,452µs / 2,281–3,730µs · 차이 없음 |
| `balance_report.gd`, `tactics_report.gd`, `match_intervention_report.gd` | PASS · 종료 코드 0 |
| `godot --headless --path . --quit-after 3`, `git diff --check` | PASS · 오류·경고 출력 없음 |
| `xvfb-run -a -s "-screen 0 1200x1900x24" godot --path . --rendering-driver opengl3 --script res://tests/league_capture.gd -- --capture-dir=... --prefix=before|after` | PASS · 변경 전 16장, 변경 후 16장(시작, 10라운드 순위 4개 해상도, 일정·타자·투수, 자동 일반·고속, 시즌 종료 직후, 시즌 종료 4개 해상도, 다음 시즌) |
| 같은 스크립트 `--mode=ceremony`(변경 후) | PASS · 프로필 복사본으로 시즌을 끝까지 돌려 우승 시즌 1개·비우승 시즌 1개를 찾고 원본으로 화면에서 진행해 우승·3위 연출 6장. 비교 이미지는 `docs/pb-claude-004/` |
| 같은 스크립트 `--mode=video`, `--fixed-fps 30 --write-movie`(임시 `override.cfg`로 창 720×1280, 우승 시즌) | PASS · 변경 전 50.0초, 변경 후 51.2초 영상(다음 경기 → 일반 5라운드 → 일정 탭 → 고속 시즌 끝까지 → 종료 연출 → 다음 시즌). `override.cfg`는 기록 후 삭제 |
| Android APK 빌드, 실기기 터치·진동·효과음·안전 영역·파티클 성능 | NOT RUN · 이 컨테이너에 Android SDK·서명 키·기기가 없다 |

## PB-SYSTEM-003

- Linux Godot 4.7.2에서 테스트와 통계 명령 51개를 검증했다. 리그 저장·재실행, 보상, 기존 자동 모드 및 신규 연속 모드를 최종 수정 후 다시 실행했다.
- `godot --headless --disable-render-loop --fixed-fps 240 --max-fps 0 --path . --script res://tests/league_series_test.gd -- --stress`로 기본 90경기 일정의 장기 실행을 검증한다. 별도 5·10시즌 실행과 장기 프로필의 새 프로세스 재실행을 검사했다. 실제 Android 프레임률은 NOT RUN이다.

## PB-INTEGRATION-003

2026-12-07 KST · Linux x86_64, Godot 4.7.2.stable.official.ed1daf0bf. 기준 `d8262b9`에 Claude `9d17955`와 Codex `868e176`을 병합했다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `godot --headless --path . --editor --import`, `godot --headless --path . --quit-after 3`, `git diff --check` | PASS · 프로젝트 파일, JSON, 리소스 가져오기, 기본 씬, 공백 검사 |
| `tests/*_test.gd`와 `balance_report.gd`, `tactics_report.gd`, `match_intervention_report.gd`의 `--check-only` 및 headless 실행 | PASS · 테스트 49개, 통계 검증 3개 |
| 통합 `league_ui_test.gd` 재실행 | PASS · 기존 순위표와 라운드 진행, 시즌 종료 연출, 수동 다음 시즌. 5시즌 종료, 시즌 기록, 무한 진행 중단, 저장 후 메인 씬 재생성 및 다음 경기. 기존 네 해상도에서 범위 조작 영역과 순위표 확인 |
| `godot --headless --disable-render-loop --fixed-fps 240 --max-fps 0 --path . --script res://tests/league_series_test.gd -- --stress` | PASS · 새 테스트 프로필에서 도중 중단 1경기와 무한 진행 9,089경기, 총 101시즌·9,090경기. 저장 실패 롤백, GOLD·XP 정합성, 100개 보관 시즌과 현재 정산의 재로딩, 중복 보상 차단 확인 |
| 별도 Godot 프로세스에서 101시즌 체크포인트 복사본 재실행 | PASS · 같은 시즌을 다시 저장하고 다음 시즌으로 넘겨도 정산 GOLD 유지. 이력 101개, 시즌 102 첫 경기 정상 저장 |
| Android APK 설치 및 실기기 검증 | NOT RUN · 이번 작업 범위에서 보류 |

## PB-RECRUIT-FREE-001

2026-12-07 KST · Linux x86_64, Godot 4.7.2. 통합 기준은 `9ca1da2`다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `godot --headless --path . --editor --import --debug-server tcp://127.0.0.1:6227`, `godot --headless --path . --quit-after 3` | PASS · 파일·설정, 리소스 가져오기, 기본 씬 |
| 기존 및 신규 `tests/*_test.gd`와 통계 리포트 3개의 `--check-only` 및 headless 실행 | PASS · 테스트 50개와 통계 검증 3개. 기존 영입·100,000회 확률 분포, GOLD·오프라인 보상, 기존 저장·백업·저널 호환, 리그 UI 포함. 신규 프로필의 저장 확장이 비어 있다고 가정하던 기존 영입 검사를 스키마 1 및 적용 영입 없음 검사로 갱신했다. |
| `godot --headless --path . --script res://tests/free_recruitment_test.gd` | PASS · 첫 팩과 일일 독립 수령, UTC 경계, 시간 역행, 보관함 한도, GOLD 무차감, 중복 수령, 코드 지원 설정과 확률 격리, 구버전 프로필 및 무료 결과 UI. |
| 임시 프로필에서 저장 교체 실패를 주입한 뒤 Godot 프로세스를 강제 종료하고 새 프로세스로 실행 | PASS · 저널의 최초 무료 카드 1장 복원, GOLD 불변, 연속 수령 차단. 기존 프로필은 사용하지 않았다. |
| Android APK 생성·설치 및 날짜 경계 실기기 확인 | NOT RUN · 신규 APK 및 현장 검수는 이번 작업에서 하지 않았다. |
## PB-ART-002 경기 화면 사전 설계

2026-12-07 · Linux x86_64, Godot 4.7.2. 기준 `pb-integration-003` `9ca1da2`. 분석·설계 작업이며 게임 코드를 바꾸지 않았다.

| 실제 검증 | 결과 |
| --- | --- |
| `xvfb-run -a -s "-screen 0 1200x1900x24" godot --path . --rendering-driver opengl3 --script res://tests/match_capture.gd -- --capture-dir=... --prefix=current` | PASS · 자동 관전(시작, 2루타 연출 중, 360×800, 1068×1280, 기록 펼침, 종료)과 직접 타격(준비, 투구, 접촉, 결과, 360×800, 1068×1280) 12장. 비교판은 `docs/pb-art-002/current-sheet-*.jpg` |
| `godot --headless --path . --check-only --script res://tests/match_capture.gd` | PASS · 종료 코드 0 |
| `python3 tests/check_project.py`, `tests/*_test.gd` 49개 `--check-only` 및 실행 | PASS · 49개 모두 종료 코드 0 |
| `godot --headless --path . --quit-after 3`, `git diff --check` | PASS · 오류·경고 없음 |
| 설계안의 구현, 연출 켬·끔 결과 동일성, 실기기 프레임률 | NOT RUN · 설계 단계. 구현 단계 검증 항목은 설계 문서 7.8에 있다 |

## PB-ART-003 경기 화면 재구성 및 연출

2026-12-07 · Linux x86_64, Godot 4.7.2. 기준은 통합 `9ca1da2`, 설계 `2d0dd2e`. 경기 엔진, 확률, 능력치, 보상, 저장 구조는 변경하지 않았다. 상세 내용은 `docs/PB-ART-003_MATCH_SCREEN.md`에 있다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `tests/*_test.gd` 50개 실행(CI와 같은 순서) | PASS · `TOTAL pass=50 fail=0`. 신규 `tests/match_presentation_test.gd`를 포함한다 |
| `godot --headless --path . --script res://tests/match_presentation_test.gd` | PASS · 설정 검증, 결과별 연출 분류 12종, 끝내기, 컷인 조건, 1·2·4배속 유지 시간, 이닝 교대 가산, 효과 끔, 건너뛰기·일시정지, 구단 색 충돌, 점수 바 문구, 무대 좌표, 재생 중 이닝 종료, 시드 11/12/13 화면 대 엔진 결과 일치, 자동·세미 자동·직접 타격 흐름 |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=1 --seeds=11,12,13` (구현 전 `2d0dd2e` 작업 트리와 구현 후) | PASS · 1배속 평균 50.1초 → 69.7초(79.4 / 65.8 / 63.9). 목표 60~90초 |
| 같은 명령 `--speed=2` | PASS · 2배속 평균 25.1초 → 34.8초(39.7 / 32.9 / 32.0). 목표 30~45초 |
| 같은 명령 `--speed=4` | PASS · 12.7초 → 12.7초. 고속 진행 변화 없음. 즉시 완료는 연출을 생략한다 |
| 같은 시드 결과 비교(위 세 명령의 digest) | PASS · 전후, 모든 배속에서 동일. 11 `1bbc33c45bb047c4`(80타석 7:1), 12 `38b05bd41970ea83`(69타석 5:0), 13 `73fb08dd2e7a4781`(65타석 1:5) |
| `xvfb-run -a -s "-screen 0 1200x1900x24" godot --path . --rendering-driver opengl3 --script res://tests/match_capture.gd -- --capture-dir=... --prefix=after --seed=11` | PASS · 자동 관전 시작, 투구, 안타, 삼진, 득점, 홈런 컷인, 이닝 교대, 기록, 종료와 720×1280, 360×800, 1068×1280, 720×1840, 340×400. 직접 타격 준비, 투구, 접촉, 결과와 360×800, 1068×1280. 비교판은 `docs/pb-art-003/` |
| `godot --path . --fixed-fps 30 --write-movie ... --script res://tests/match_capture.gd -- --clip=45 --speed=1 --seed=11` (임시 `override.cfg`로 720×1280, 녹화 후 삭제), `ffmpeg` 인코딩 | PASS · 1배속, 2배속, 전후 나란히 비교 영상. 저장소에는 넣지 않고 전달 ZIP에 포함했다 |
| `godot --headless --path . --quit-after 3`, `git diff --check` | PASS · 오류·경고 없음 |
| Android 빌드, 실기기 설치, 실기기 프레임률·발열 | NOT RUN · 이번 범위에서 APK를 만들지 않았다 |
| 직접 타격 홈런 컷인의 화면 캡처 | NOT RUN · 캡처 도구의 직접 타격은 타이밍 스윙 한 번이라 홈런이 보장되지 않는다. 컷인 표시 조건은 코드 경로만 확인했다 |
| 진동(`Input.vibrate_handheld`) | NOT RUN · 데스크톱에서는 동작하지 않는다 |

## PB-INTEGRATION-004

2026-12-07 (KST) · Linux x86_64, Godot 4.7.2. 공통 기준 `9ca1da2`, 검증한 런타임 병합 `8a728ee`. `TEST_PLAN.md` 충돌에서 무료 영입과 경기 연출의 양쪽 검증 항목을 모두 보존했다.

| 실제 검증 | 결과 |
| --- | --- |
| `git bundle verify`, `sha256sum -c`, 공통 조상 검사 | PASS · Claude 번들 SHA-256 `e19691eb556a235be66239c563ecfdb93e23d5bfa291381796d8ac88bab55518`, 소스 `a49cc029`. Codex `f81c211` 번들과 공통 조상 `9ca1da2` 확인. |
| `python3 tests/check_project.py`, 헤드리스 가져오기·기본 씬, 전체 `tests/*_test.gd` 및 기존 통계 스크립트 3개 | PASS · 테스트 52개와 통계 검증 3개. 무료 영입, 경기 연출, 저장·경제·기존 리그를 포함. |
| `godot --headless --path . --script res://tests/match_with_free_recruitment_test.gd` | PASS · 같은 프로필에서 무료 수령, 새 관전 화면, 경기 보상 및 XP를 확인. 재실행 저장과 경기 중복 반영을 검증. |
| 고정 시드 11개 기준 비교 | PASS · 카드 인스턴스 ID를 제외하고 타순과 투수 슬롯으로 정규화한 점수·타석 수·이닝 및 선수 기록이 모두 일치. 기준 비교는 공통 기준과 경기 엔진·확률 설정이 같은 `f81c211`에서 실행. |
| `godot --headless --disable-render-loop --max-fps 60 --path . --script res://tests/match_timing.gd -- --speed=<1|2|4> --seeds=11,12,13` | PASS · 1배속 63.7~79.5초(평균 69.9), 2배속 32.8~40.6초(평균 35.7), 4배속 11.9~14.5초(평균 13.0, 기준 평균 13.0). 같은 시드의 점수·타석 수·기록 다이제스트가 기준 및 세 배속에서 일치. Linux 실제 타이머 측정. |
| 로컬 Android 무서명 내보내기 및 `tests/android_artifact.py --apk ... --aapt ...` | PASS · `8a728ee`, ARM64, 패키지 `com.junsoo1957arch.projectbaseball`, 버전 0.0.23-dev(24), ZIP 정렬·무결성·리소스 61종·신규 설정·컴파일된 스크립트 확인. 첫 실행에서 Godot 편집기가 임시 디버그 키 파일을 자동 생성한 뒤 임시 디렉터리와 함께 제거했다. 재검증은 keytool을 차단했고 내보낸 APK에 서명이 없는 것을 확인했다. |
| 기존 고정 서명 빌드 및 Android 설치·업데이트·실기기 검수 | NOT RUN · 로컬에 고정 서명 자격 증명이 없으며 원격 등록 승인은 보류 상태다. [최종 검수](PB-INTEGRATION-004_ANDROID.md) |

## PB-ART-004-R1 2D 캐릭터·애니메이션 기반

2026-12-07 · Linux x86_64, Godot 4.7.2. 기준 `pb-integration-004` `4b3a45c`. 경기 엔진, 확률, 성장, 보상, 저장은 변경하지 않았다. 상세 내용은 `docs/PB-ART-004-R1_CHARACTER_RIG.md`에 있다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(CI와 같은 순서, `--check-only` 포함) | PASS · `TOTAL pass=53 fail=0`. 신규 `tests/character_rig_test.gd`를 포함한다 |
| `godot --headless --path . --script res://tests/character_rig_test.gd` | PASS · 리그 규격·동작·스킨·경기장·사운드 JSON 검증과 잘못된 예시 거부, 도달 가능한 IK 목표 오차 0.5px 미만, 시점별 부품 누락·아틀라스 겹침·캔버스 크기, `user://` 부분 스킨 교체와 기본 스킨 대체·선수 원본 ID 지정, 역할 6종 뼈 16개·모자·소품·변형·재질 공유·구단 색, 투구 손 위치·배트 수평 접촉·주루 보폭, 화면비 4종 경기장 좌표, 사운드 해석·음소거, 홈런 재생의 투구·스윙·사운드 순서·득점 횟수·공수 색, 직접 타격 포수 포구, 무대 15명 갱신 0.8ms/프레임 |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1|2|4>` (기준 `4b3a45c` 작업 트리와 구현 후) | PASS · 1배속 69.7 → 69.6초, 2배속 34.8 → 34.8초, 4배속 12.7 → 12.7초 |
| 같은 시드 결과 비교(위 명령의 digest) | PASS · 전후, 모든 배속에서 동일. 11 `1bbc33c45bb047c4`, 12 `38b05bd41970ea83`, 13 `73fb08dd2e7a4781` |
| 임시 측정 스크립트(자동 경기 1배속, 시드 11, 60프레임 예열 후 900프레임, `Performance` 모니터)를 `xvfb-run ... godot --path <트리> --rendering-driver opengl3`로 기준·구현 후 각 2회 실행. 저장소에는 넣지 않았다 | PASS · 드로 콜 평균 374 → 116(최대 414 → 131), 프레임 간격 평균 10.8 → 7.6ms(p95 14.4 → 9.9ms), 노드 155 → 698, 비디오 메모리 39.6 → 47.6MB. `TIME_PROCESS` p95는 22~28 → 33~36ms로 소프트웨어 GL 환경의 측정 잡음이 커서 프레임 간격을 기준으로 판단했다 |
| `xvfb-run -a -s "-screen 0 1200x1900x24" godot --path . --rendering-driver opengl3 --script res://tests/match_capture.gd -- --capture-dir=... --prefix=r1 --seed=11` (기준 트리 `--prefix=base`) | PASS · 자동 관전 13장, 직접 타격 6장. 720×1280, 360×800, 340×400, 1068×1280, 720×1840. 비교판 `docs/pb-art-004-r1/before-after-*.jpg` |
| `xvfb-run ... godot --path . --rendering-driver opengl3 --script res://tests/rig_capture.gd -- --capture-dir=...` | PASS · 역할×동작 14개×6단계 시트, 홈·원정 색. `docs/pb-art-004-r1/rig-clips-*.jpg` |
| `godot --path . --fixed-fps 30 --write-movie ... --script <임시 1배속 자동 경기 스크립트>`와 `rig_capture.gd -- --loop=12` (임시 `override.cfg`로 720×1280, 녹화 후 삭제), `ffmpeg` 인코딩 | PASS · 1배속 경기 45초, 동작 반복 12초. 저장소에는 넣지 않고 전달 ZIP에 포함했다 |
| `godot --headless --path . --quit-after 3`, `git diff --check` | PASS · 오류·경고 없음 |
| 최종 원화·실제 사운드 파일 적용 | NOT RUN · 원화와 사운드는 후속 작업. 교체 경로는 `user://` 임시 스킨과 기존 효과음 파일 경로를 지정해 테스트에서 확인했다 |
| Android 빌드, 실기기 프레임률·발열 | NOT RUN · 이번 범위에서 APK를 만들지 않았다 |

## PB-CHAR-001 캐릭터 아트 디렉션 재정의

2026-12-07 · 문서·기획 작업. 기준 `86cc1f6`(PB-ART-004-R1). 게임 코드, 데이터, 에셋은 변경하지 않았다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `git diff --check` | PASS · 필수 파일과 JSON 설정 정상, 공백 오류 없음 |
| 구현 가능성 검토: `scripts/ui/characters/character_skins.gd`, `ball_player_rig.gd`, `scripts/ui/match/broadcast_field.gd`, `data/characters/rig_spec.json` 코드 읽기 | 확인 · 캔버스보다 큰 부품은 `skin.json` 피벗(PNG 픽셀 좌표)으로 가능, 중계 무대는 역할별 스킨만 사용(`rig.setup(role)`), 그리기 순서상 정면·옆모습의 몸 뒤 장식 층 없음 |
| 실루엣 판독판 생성(임시 PIL 스크립트, 저장소 미포함) | 확인 · 12종이 64px 검은 실루엣에서 서로 구분됨을 눈으로 확인. 기획용 도형이며 디자인 시안이 아니다 |
| `tests/*_test.gd` 회귀 | NOT RUN · 코드·데이터 변경이 없다. 직전 커밋 `86cc1f6`에서 53/53 PASS |
| 구조 확장 ①~⑦, 이름 변경, 효과 프리셋 추가 | NOT RUN · 제안만 했고 구현하지 않았다 |

## PB-CHAR-002 개성형 캐릭터 적용 시스템

2026-12-07 · Linux x86_64, Godot 4.7.2, Mesa llvmpipe(소프트웨어 GL). 기준 `1048c81`. 경기 엔진, 능력치, 확률, 보상, 저장은 변경하지 않았다. 상세 내용은 `docs/PB-CHAR-002_CHARACTER_SKINS.md`에 있다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(CI와 같은 순서, `--check-only` 포함) | PASS · `TOTAL pass=54 fail=0`. 신규 `tests/character_skin_test.gd`를 포함한다 |
| `godot --headless --path . --script res://tests/character_skin_test.gd` | PASS · 출하 목록과 R1 형식 목록 검증, 역할별 시트 부품(모자·배트·글러브, 임시 세트에 장식 없음), 같은 해상도 등급의 시트 공유, 카드 ID 비사용, 잘못된 목록 7종·리그 규격 3종 거부, 데모 스킨 상속 체인·부품 출처·`show` 규칙·`stage` 폴더·첼로/프라이팬 끝점, 등급별 배율과 상속 부품 비확대·등급 간 배트 끝·그려진 크기 일치, `set_skin`의 뼈대 유지·포즈·구단 색 유지·캐시 재사용·알 수 없는 스킨 대체, 시점별 층 순서, 여우 꼬리·귀, 주사위 소품 표시 규칙·강제 표시·공 그림, 표정 전환·대체·뒷모습, LRU 개수·참조 수·예산 정리·방금 만든 시트 보호, `MatchDirector.roster`, 무대 명단 적용·미리 준비 대기열·홈런 재생 중 타자·주자·투수 외형·표정·주사위 공, 직접 타격 포수 선수 스킨 |
| `godot --headless --path . --script res://tests/character_rig_test.gd` | PASS · R1 검사 전체. 시트 규약 변경(선택 표정 부품, 상속 부품 비확대)에 맞춰 두 검사를 갱신했다 |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1|2|4>` | PASS · 1배속 69.6초, 2배속 34.8초, 4배속 12.7초(R1과 같음). 다이제스트 11 `1bbc33c45bb047c4`, 12 `38b05bd41970ea83`, 13 `73fb08dd2e7a4781`로 R1과 같음 |
| 임시 측정 스크립트(자동 경기 1배속, 시드 11, 60프레임 예열 후 900프레임)를 임시 스킨·데모 스킨(`Skins.register`)으로 각 3회 실행. 저장소에는 넣지 않았다 | PASS · 프레임 간격 평균 7.1~7.8ms(데모 7.1~7.4ms), p95 8.8~10.0ms(데모 8.6~9.4ms), 드로 콜 116(데모 115), 비디오 메모리 47.8MB(데모 62.9MB), 시트 5장 8.17MB(데모 12장 23.3MB). 33ms 초과 프레임 900개 중 0~1개(데모 1~2개, 최악 35~39ms, 측정 구간 안의 시트 빌드 4회) |
| 시트 빌드 단계 측정(임시 계측 후 원복) | 확인 · 빌드 시간의 70% 이상이 아틀라스 전체 `fix_alpha_edges`였다. 부품 단위 처리, 절반 축소 박스 필터, 탐색 기억으로 중계 시트 24~33 → 12~18ms, 근접 시트 40~55 → 18~25ms |
| `xvfb-run ... --script res://tests/rig_capture.gd` 후 R1 전달본 이미지와 픽셀 비교 | PASS · 평균 차이 0.7/255, 육안 차이 없음 |
| `python3 tools/build_temp_rig_parts.py` 후 `git status` | PASS · 기존 PNG 90장 변경 없음, 표정 머리 12장 추가 |
| `python3 tools/build_demo_skins.py`, `python3 tools/make_stage_skin.py tests/fixtures/character_demo/chef`, `godot --headless --path . --import` | PASS · 데모 PNG 84장, `skin.json` 5개, `skins.json` |
| `xvfb-run ... --script res://tests/skin_capture.gd -- --capture-dir=...` | PASS · 데모 라인업, 표정, 등급 비교. `docs/pb-char-002/` |
| `xvfb-run ... --script res://tests/match_capture.gd -- --capture-dir=... --prefix=char002 --seed=11 --demo-skins` | PASS · 자동 관전 13장, 직접 타격 6장. 여우 타자, 주사위 공, 주사위 투수, 여우·요리사 주자 확인 |
| `godot --path . --fixed-fps 30 --write-movie ...`로 `skin_capture.gd -- --loop=20`과 `match_capture.gd -- --clip=40 --speed=1 --seed=11 --demo-skins` 녹화(임시 `override.cfg`로 720×1280, 녹화 후 삭제), `ffmpeg` 인코딩 | PASS · 20초, 40초. 저장소에는 넣지 않고 전달 ZIP에 포함했다 |
| `git diff --check` | PASS |
| 최종 원화 적용 | NOT RUN · 원화는 외부 제공 예정. 데모 스킨으로 적용 경로를 확인했다 |
| 직접 타격 타자·투수의 선수별 외형 | NOT RUN · PB-017 스프라이트 유지(문서 §9) |
| Android 빌드, 실기기 프레임률·메모리 | NOT RUN · 이번 범위에서 APK를 만들지 않았다. 내보내기 필터 수정은 `export_presets.cfg` 내용으로만 확인했다 |

## PB-CHAR-ASSET-001 앙코르 공식 캐릭터 적용

2026-12-07 · Linux x86_64, Godot 4.7.2, Mesa llvmpipe(소프트웨어 GL). 기준 `76041db`. 경기 판정, 능력치, 보상, 저장은 변경하지 않았다. 상세 내용은 `docs/PB-CHAR-ASSET-001_ENCORE.md`에 있다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(CI와 같은 순서, `--check-only` 포함) | PASS · `TOTAL pass=55 fail=0`. 신규 `tests/encore_skin_test.gd`를 포함한다 |
| `godot --headless --path . --script res://tests/encore_skin_test.gd` | PASS · 목록 유효성, `encore` 체인에 임시 스킨 없음, 선수 원본 ID 매핑과 카드 ID 비사용, 1B 선수 기록, 타자·주자·수비수·투수 × 중계·근접 시트의 누락 없음과 부품 출처(전부 `encore`), 모자 층 숨김, 0.5 배율, 정면 표정 3종·장식·글러브, 첼로 배트 끝점과 길이, 부품마다 피벗, 마스크 20장과 크기 일치, 스윙 중 배트 끝 이동, 측면 앞팔 숨김·먼 팔 표시, 표정 전환, 키 400~520 rig px, `fallback` 불리언 검증, 포수 장비 누락 시 임시 부품 비사용 |
| `godot --headless --path . --script res://tests/character_skin_test.gd` | PASS · 수비수 개별 외형 정책 반영(스킨 없는 수비수는 역할 스킨, 스킨 있는 수비수는 선수 스킨) |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1|2|4>` | PASS · 1배속 69.6초, 2배속 34.8초, 4배속 12.7초. 다이제스트 11 `1bbc33c45bb047c4`, 12 `38b05bd41970ea83`, 13 `73fb08dd2e7a4781`로 PB-CHAR-002와 같음 |
| `python3 tools/build_encore_skin.py --report`, `godot --headless --path . --import` | PASS · 색상 PNG 36장, 마스크 20장, `skin.json`. 모든 부품 배율 0.95 이하(확대 없음) |
| 시트 빌드 시간(`Skins.sheet`, 중계 등급) | 확인 · 후면 512×256 9.9ms, 측면 512×256 8.7ms, 정면 512×512 14.1ms |
| 임시 측정 스크립트(자동 경기 1배속, 시드 11, 60프레임 예열 후 900프레임)를 기본 상태와 `test-ash`→`encore` 매핑으로 각 2회. 저장소에는 넣지 않았다 | PASS · 프레임 간격 평균 15.5/16.5ms → 15.9/17.3ms, p95 19.9/20.7 → 20.2/21.5ms, 드로 콜 117/116 → 117, 비디오 메모리 53.6 → 58.3MB, 시트 5장 8.17MB → 8장 12.83MB, 33ms 초과 프레임 2/2 → 0/1. 이 컨테이너는 PB-CHAR-002 측정 때보다 느려 상대 비교만 유효하다 |
| `xvfb-run ... --script res://tests/match_capture.gd -- --capture-dir=... --seed=11`(적용 전)과 `--player-skin=test-ash:encore`(적용 후) | PASS · 각 19장(자동 관전 13, 직접 타격 6). 1루 수비, 첼로 타격, 홈런 주루 확인 |
| `xvfb-run ... --script res://tests/encore_capture.gd -- --capture-dir=...` | PASS · 전후 비교, 표정, 구단 색 4종, 시점별 시트·마스크. `docs/pb-char-asset-001/` |
| `godot --path . --fixed-fps 30 --write-movie ...`로 `match_capture.gd -- --clip=72 --speed=1 --seed=11 --player-skin=test-ash:encore`(적용 전은 매핑 없이 같은 명령)와 `encore_capture.gd -- --loop=15` 녹화(임시 `override.cfg`로 720×1280, 녹화 후 삭제), `ffmpeg` 인코딩 | PASS · 72초, 15초. 저장소에는 넣지 않고 전달 ZIP에 포함했다 |
| `git diff --check` | PASS |
| 최종 고해상도·누락 부품 원화 | BLOCKED · 추가 원화 필요(문서 §8). 원화가 없는 부품은 대체 그림을 만들지 않았다 |
| 직접 타격 화면의 앙코르 타자 | NOT RUN · PB-017 스프라이트 유지. 리그 타자 전환과 2배 원화가 필요하다(문서 §7) |
| Android 빌드, 실기기 프레임률·메모리 | NOT RUN · 이번 범위에서 APK를 만들지 않았다 |

## PB-CHAR-ASSET-001-R1 앙코르 외형·관절 수정

2026-12-07 · Linux x86_64, Godot 4.7.2, Mesa llvmpipe(소프트웨어 GL). 기준 `738fd8c`. 경기 엔진, 능력치, 저장, 보상은 변경하지 않았다. 상세 내용은 `docs/PB-CHAR-ASSET-001_ENCORE.md` §10에 있다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(CI와 같은 순서, `--check-only` 포함) | PASS · `TOTAL pass=55 fail=0` |
| `godot --headless --path . --script res://tests/encore_skin_test.gd` | PASS · 기존 검사와 R1 검사. R1 검사는 정면 표정 4종의 입과 턱 사이 띠에 어두운 픽셀 0개, 후면 아래팔 `z_index`가 머리보다 위이고 위팔은 그대로인지, 측면 그려진 앞팔 표시·출처, 주루 8프레임 회전 폭 15° 초과이면서 ±16° 이내, 먼 팔 소매 부품, 규칙 없는 기본 스킨의 층 유지다 |
| 같은 테스트에 수정 전(`738fd8c`) 머리 PNG 4장을 넣고 실행한 뒤 되돌림 | 확인 · 얼굴 검사 4건 FAIL(어두운 픽셀 15·70·41·53개). 되돌린 뒤 PASS. 검사가 실제 결함을 잡는다 |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1|2|4>` | PASS · 1배속 69.6초, 2배속 34.8초, 4배속 12.7초. 다이제스트 11 `1bbc33c45bb047c4`, 12 `38b05bd41970ea83`, 13 `73fb08dd2e7a4781`로 `738fd8c`와 같음 |
| `python3 tools/build_encore_skin.py`, `godot --headless --path . --import` | PASS · 색상 PNG 38장, 마스크 22장, `skin.json`(`rig` 포함). 확대 없음 |
| 임시 프레임 스크립트(저장소 밖, `738fd8c` 작업 트리와 현재 트리에서 같은 설정)로 후면 스윙·측면 주루·정면 준비·후면 대기 각 8프레임 렌더 | 확인 · 후면 손이 첼로 손잡이에 연결됨, 측면 앞팔 흔들림, 가랑이·무릎·부츠 상단 평평한 절단선 해소. `docs/pb-char-asset-001-r1/joints-before-after.jpg` |
| 정면 머리 PNG 4배 확대 비교 | 확인 · 입 1개. `docs/pb-char-asset-001-r1/face-zoom-before-after.jpg` |
| `godot --path . --fixed-fps 30 --write-movie ...`로 `encore_capture.gd -- --loop=15`(수정 전 작업 트리와 현재 트리)와 `match_capture.gd -- --clip=72 --speed=1 --seed=11 --player-skin=test-ash:encore` 녹화(임시 `override.cfg`로 720×1280, 녹화 후 삭제), `ffmpeg` 인코딩 | PASS · 전후 나란히 15초, 수정 후 동작 15초, 실제 경기 72초. 7회 초 홈런 장면이 수정 전 영상과 같은 시점(약 61초)에 나온다. 저장소에는 넣지 않고 전달 ZIP에 포함했다 |
| `git diff --check` | PASS |
| 측면 팔꿈치 굽힘·큰 팔 흔들기, 측면 다리 측선 | BLOCKED · 팔 없는 측면 몸통·측면 팔·측면 다리 원화 필요(문서 §8 우선 1). 현재는 그려진 팔 ±11°와 코트색 받침 |
| 임시 스크립트로 `Skins.sheet("encore", view, "stage", role)` 크기·부품 수·빌드 시간 측정(1회) | 확인 · 후면 512×256 1194KB 14부품 10.0ms, 측면 512×256 1194KB 13부품 8.9ms, 정면 512×512 2389KB 19부품 12.9ms. 크기와 부품 수는 R1 전과 같다 |
| 900프레임 렌더 성능 재측정 | NOT RUN · 시트 크기·부품 수·스프라이트 수가 같아 생략했다. 렌더 수치는 PB-CHAR-ASSET-001 측정값을 따른다 |
| Android 빌드, 실기기 | NOT RUN · 이번 범위에서 APK를 만들지 않았다 |

## PB-CHAR-ASSET-001-R2 앙코르 추가 원화 적용

2026-12-08 · Linux x86_64, Godot 4.7.2, Mesa llvmpipe(소프트웨어 GL). 기준 `acd512b`. 경기 엔진, 능력치, 저장, 보상은 변경하지 않았다. 상세 내용은 `docs/PB-CHAR-ASSET-001_ENCORE.md` §11에 있다.

| 실제 검증 | 결과 |
| --- | --- |
| 첨부 원화 파일 확인(Pillow·NumPy, `sha256sum`) | PASS · 1536×1024 RGBA, 실제 알파. 부품 16개, 가장자리 4~5px 부드러운 경계, 머리 부품 내부 구멍은 곱슬 틈 |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(CI와 같은 순서, `--check-only` 포함) | PASS · `TOTAL pass=55 fail=0` |
| `godot --headless --path . --script res://tests/encore_skin_test.gd` | PASS · 기존·R1 검사와 R2 검사. R2 검사는 다음과 같다. <br>· 측면 층(소매 1, 견장 2, 아래팔 0)과 측면 표정 3종 <br>· 주루 8프레임: 팔다리 부품 표시, 4개 사슬(가까운·먼 팔, 가까운·먼 다리)의 뼈 위 점이 모두 불투명 <br>· 앞팔 회전 폭 60° 초과, 측면 부품 출처 <br>· 정면 `tail`이 있고 `front_deco`가 없음 <br>· R2 원화 크기·알파, 전 부품 확대 없음(배율×0.5 ≤ 1.05) <br>· R2 부품 14장의 테두리 알파 0.05 이하(견장 층 제외)와 반투명 비율 25% 미만 |
| 같은 테스트에서 아래팔 피벗을 일부러 어긋나게 해 다시 생성·실행한 뒤 되돌림 | 확인 · "near arm has a gap" FAIL. 되돌린 뒤 PASS. 관절 검사가 실제 틈을 잡는다 |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1|2|4>` | PASS · 1배속 69.6초, 2배속 34.8초, 4배속 12.7초. 다이제스트 11 `1bbc33c45bb047c4`, 12 `38b05bd41970ea83`, 13 `73fb08dd2e7a4781`로 `acd512b`와 같음 |
| `python3 tools/build_encore_skin.py`, `godot --headless --path . --import` | PASS · 색상 PNG 42장, 마스크 22장, `skin.json`. 리샘플 0.21~0.95배, 확대 없음. 다중 시트 지원 직후(레시피 변경 전) 출력이 R1과 바이트 단위로 같음을 확인 |
| 임시 프레임 스크립트(저장소 밖, `acd512b` 작업 트리와 현재 트리에서 같은 설정)로 측면 주루 8프레임, 측면 표정 4종, 정면 대기·달리기 렌더 | 확인 · `docs/pb-char-asset-001-r2/` 비교 이미지 4장과 원화 부품 지도 |
| 임시 스크립트로 `Skins.sheet("encore", view, "stage", role)` 5회 빌드 중앙값 | 확인 · 후면 512×256 896KB 14부품 9.2ms(전 9.3ms). 측면 512×512 1792KB 17부품 12.5ms(전 512×256 896KB 13부품 8.7ms, 표정 3장·견장 층 추가). 정면 512×512 1792KB 19부품 12.9ms(전 12.6ms). 메모리는 색상 RGBA8 + 마스크 RGB8 기준 |
| 임시 스크립트로 앙코르 리그 6개(측면 3, 정면 2, 후면 1) 900프레임 렌더, 전후 교대로 3회씩 | 확인 · 수정 전 7.64·7.22·8.74ms, 수정 후 7.18·7.77·8.27ms/프레임. 차이는 측정 편차 안 |
| `godot --path . --fixed-fps 30 --write-movie ...`로 `encore_capture.gd -- --loop=15`(수정 전 작업 트리와 현재 트리)와 `match_capture.gd -- --clip=72 --speed=1 --seed=11 --player-skin=test-ash:encore` 녹화(임시 `override.cfg`로 720×1280, 녹화 후 삭제), `ffmpeg` 인코딩 | PASS · 전후 나란히 15초, 수정 후 동작 15초, 실제 경기 72초. 7회 초 홈런 장면이 R1 영상과 같은 시점(약 61초)에 나온다. 저장소에는 넣지 않고 전달 ZIP에 포함했다 |
| `git diff --check` | PASS |
| 직접 타격 화면 적용 | NOT RUN · 사용자 지시에 따라 이번 결과 검수 뒤 별도 진행 |
| Android 빌드, 실기기 | NOT RUN · 이번 범위에서 APK를 만들지 않았다 |

## PB-CHAR-ASSET-002 앙코르 직접 타격 화면 및 전용 연출

2026-12-08 · Linux x86_64, Godot 4.7.2, Mesa llvmpipe(소프트웨어 GL). 기준 `fb57c1c`. 비교용 기준 트리는 `git worktree add`로 만든 `fb57c1c` 작업 트리이고, 측정 뒤 삭제했다. 캡처 도구 `tests/direct_batting_capture.gd`는 두 트리에 같은 파일을 두고 실행했다. 상세 내용은 `docs/PB-CHAR-ASSET-002_DIRECT_BATTING.md`에 있다.

| 실제 검증 | 결과 |
| --- | --- |
| 첨부 시트 D 확인(Pillow·NumPy, `sha256sum`) | 확인 · 1536×1024 RGBA, 알파 23~253. 배경 안개 알파 50~150(평균 122), 그림 둘레 약 10px 번짐. 효과 4종 사용, 타격 포즈 8컷은 동작 참고, 표정·부품·전신은 미사용(문서 §1) |
| `python3 tools/build_encore_effects.py`, `godot --headless --path . --import` | PASS · 효과 PNG 4장(236×128, 147×124, 182×128, 186×99)과 컷인 초상 JPG(398×630). 남색·잔디·밝은 흙 배경 합성 확인(`effects-extraction.jpg`). 음표 궤적·고리의 칸 경계 알파 127·84는 원화 칸 간격 문제로 기록 |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(CI와 같은 순서, `--check-only` 포함) | PASS · `TOTAL pass=56 fail=0` |
| `godot --headless --path . --script res://tests/direct_batter_test.gd` | PASS · `Direct batter failures: 0`. 검사 항목은 다음과 같다. <br>· 연출 JSON 검증. 망가진 사본에서 오류 4개 <br>· 선수 원본 ID → `encore`, 카드 ID와 빈 ID → 기본 <br>· 존 중앙 컨택 배트 끝 오차 0.00px, 가장자리 최대 0.0% <br>· 클립 전 구간 왼손~손잡이 최대 20.6 리그 px(기준 24) <br>· 실제 직접 타격 화면: 3D 타자 숨김, 투수 표시, `_front` 층이 타자 위, 입력 전 효과 없음, 컨택 순간 배트 끝~공 2px 미만 <br>· 스킨 유무에 따른 판정·투구·RNG·버튼 열린 프레임이 같음 <br>· `update()` 중앙값 146µs, p95 274µs |
| 판정·입력 타이밍 비교. `godot --headless --path . --script res://tests/direct_batting_capture.gd -- --appearances=6 --offsets=-0.12,0,take,0.04,-0.03,0.09,0.01 [--player-skin=test-cinder-01:encore]` 외 3개 조건. 투구마다 종류·타이밍·결과·컨택 위치·비행 시간·버튼 열린 프레임, 타석마다 이닝·아웃·점수·주자 | PASS · `fb57c1c`와 현재가 모두 같다. <br>· `9fb12c1578a5621b`(스킨 유무 모두) <br>· `--match-seed=12 --offsets=-0.2,-0.06,-0.015,0.015,0.06,0.2,take`: `cc5320f6870bcee3` <br>· `--match-seed=12 --offsets=0,0,0,0.03,-0.03`: `d87246dcc6132556` <br>· `--appearances=4 --seek-home-run --offsets=0,0,take,0.03`(홈런 4개): `31186dbe2f8b0d43` |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1|2|4>` | PASS · 1배속 69.6초, 2배속 34.8초, 4배속 12.7초. 다이제스트 11 `1bbc33c45bb047c4`, 12 `38b05bd41970ea83`, 13 `73fb08dd2e7a4781`로 `fb57c1c`와 같음. 자동 관전 화면 불변 |
| `xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 30 --script res://tests/direct_batting_capture.gd -- --capture-dir=... --size=<360x800|720x1280|1068x1280|720x1840> --appearances=1 --seek-home-run --until-home-run --player-skin=test-cinder-01:encore`, 두 트리 | 확인 · `aspect-ratios.jpg`, `before-after-homerun.jpg`. 720×1840에서 타자가 잘리던 문제를 발견해 `max_width`(0.62)로 고친 뒤 다시 캡처 |
| 같은 명령에 `--seed=2 --pitch-stills`, 두 트리 | 확인 · `before-after-direct.jpg`: 같은 공(2구 정타 1루타)의 투구 준비·비행·컨택·팔로스루 |
| 같은 명령에 `--perf`(720×1280, 홈런 타석), 두 트리에서 두 번씩 | 확인 · 프레임 평균 수정 전 15.48·15.90ms, 수정 후 15.49·15.95ms(약 63~65fps). 최대 메모리 정적 71.2→79.0MB, 텍스처 89.3→99.0MB, 비디오 97.2→106.8MB. 노드 1063→1109 |
| 효과가 시야를 가리는지 | 확인 · 입력 전 효과 없음(테스트). 공·존은 효과 위 층. 컨택 섬광 0.1초, 알파 0.26. 컷인 띠는 판정 뒤 화면 높이 40% 위치. 캡처로 투수·공 가림 없음 확인 |
| `--write-movie` 녹화(임시 `override.cfg`로 720×1280, 녹화 후 삭제), `ffmpeg` 540×960 H.264 | PASS · 직접 타격 4타석 33.9초, 일반 안타 10.0초, 안타 0.25배속 6.8초, 홈런 세리머니 11.7초. 저장소에는 넣지 않고 전달 ZIP에 포함 |
| `git diff --check` | PASS |
| 실제 자연 홈런 | BLOCKED · 고정 시드 37개에서 자연 홈런이 나오지 않았다. 홈런 캡처와 영상은 `--seek-home-run`(데모 전용 RNG 시드 탐색, 엔진 불변)으로 만들었다 |
| Android 빌드, 실기기 FPS·메모리 | NOT RUN · 이번 범위에서 APK를 만들지 않았다 |

## PB-INTEGRATION-005-PREP 누적 캐릭터 개발 통합 준비

2026-12-08 · Linux x86_64, Godot 4.7.2, OpenJDK 21. 대상은 `4b3a45c..9f4e573`(7개 커밋)과 이 준비 작업의 문서 커밋이다. 신규 기능, 원격 푸시, main 병합은 없다. 상세 내용은 `HANDOFF.md`의 PB-INTEGRATION-005-PREP 절에 있다.

| 실제 검증 | 결과 |
| --- | --- |
| `git log 4b3a45c..HEAD`, `git merge-base --is-ancestor`, 작업 브랜치 6개 끝 커밋의 HEAD 포함 여부 | PASS · 7개 커밋이 직선으로 이어진다. PB-ART-004-R1 `86cc1f6`부터 PB-CHAR-ASSET-002 `9f4e573`까지다. 작업 브랜치 끝 커밋은 모두 HEAD에 포함된다. `4b3a45c`는 원격 `pb-integration-004`의 끝 커밋이다. 전체 커밋 수는 122개(`4b3a45c`까지 115개)다 |
| `git diff --stat 4b3a45c HEAD -- scripts/domain scripts/services scripts/infrastructure data/config data/players project.godot .github` | PASS · 차이 0. `export_presets.cfg`는 `include_filter` 한 줄만 바뀌었다(PB-CHAR-002 수정) |
| `git bundle create`(HEAD와 준비 브랜치, 전체 이력) → 빈 저장소 `git init` → `git fetch <bundle> 'refs/heads/*:refs/heads/*'` → 체크아웃 → `git fsck --full` | PASS · fsck 오류 0, 커밋 122개, 트리 해시가 원본과 같다 |
| 복원본에서 CI와 같은 순서로 실행: `git show --check HEAD`, `python3 tests/check_project.py`, `godot --headless --editor --import`, `--quit-after 3`, `main.gd --check-only`, `tests/*_test.gd` 전체(`--check-only` 포함), `balance_report`·`tactics_report`·`match_intervention_report` | PASS · `TOTAL pass=56 fail=0`, check-only 실패 0. 보고 3개 모두 오류 0(`24 paired games, 0 errors` 등) |
| 복원본에서 `python3 tests/android_artifact.py` → `godot --headless --path . --export-pack "Android Debug" android_pack.zip` → 저장소 밖 검사 스크립트 | PASS · 824개 파일. 검사 내용은 다음과 같다. <br>· `android_artifact.py`의 묶음 검사: 빌드 정보 JSON 일치, 아트 61개의 GST2 텍스처, 동작 연구 장면 2개, 설정 JSON 5개 일치, 지정 스크립트 컴파일본 <br>· 캐릭터 JSON 6개가 원본과 같음(`assets/characters/rig/encore/skin.json` 포함) <br>· 리그·효과 이미지 171개의 GST2 텍스처 <br>· 캐릭터·중계 스크립트 23개 컴파일본, 구단 색 셰이더 <br>· `art_source/`, `tests/`, `docs/`, `tools/` 포함 0건 |
| 같은 방법으로 `4b3a45c` 내보내기 | 확인 · 462개 파일, 압축 전 15.58MB(현재 16.87MB). 기존 검사 항목은 통과했다. `sound_events`는 이후 추가된 스크립트라 실패로 나온 것이 정상이다 |
| 서명·패키지 설정 대조(`export_presets.cfg`, `project.godot`, `.github/workflows/android-build.yml`) | PASS · 다음 값이 `4b3a45c`와 같다. <br>· 패키지 ID, `versionCode=24`, `0.0.23-dev`, ARM64, `package/signed=true` <br>· 워크플로 서명 단계: PKCS12, 별칭, Secrets 이름 <br>저장소는 공개 상태라 워크플로 실행 조건을 만족한다 |
| 고정 서명 APK 빌드·인증서 지문 비교 | NOT RUN · 이 환경에 Android SDK, 내보내기 템플릿, 고정 서명 키가 없다. 원격 워크플로 실행은 사용자 승인 대상이다 |
| Android 실기기 설치·업데이트·캐릭터 화면 검수 | NOT RUN · PB-INTEGRATION-005 대상 |
| `git diff --check` | PASS |

## PB-INTEGRATION-005 Android 최종 빌드 준비

2026-12-08 · Linux x86_64, Godot 4.7.2, OpenJDK 21. 로컬 브랜치 `pb-integration-005`, 기준 `8be22ab`. 바꾼 것은 다음과 같다.
- `versionCode` 25
- Android 워크플로에 캐릭터 테스트 4개
- APK 캐릭터 자료 검사
- `presentation_test` 빌드 번호 기대값

게임 로직, 캐릭터 디자인, 서명 키, 패키지 ID는 변경하지 않았다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(CI와 같은 순서, `--check-only` 포함) | 1차 FAIL → 수정 → PASS. <br>· 1차: `presentation_test`가 설정 화면의 빌드 번호로 `24`를 기대해 실패했다(`TOTAL pass=55 fail=1`) <br>· 기대값을 25로 바꾼 뒤 `TOTAL pass=56 fail=0`. 이전 버전 코드 변경(`a1e6c5e` 등)과 같은 수정이다 |
| `.github/workflows/android-build.yml`의 "Run project checks and headless tests" 단계를 파일에서 그대로 꺼내 `set -e`로 실행(가져오기 출력만 숨김) | PASS · 종료 코드 0. 추가한 캐릭터 테스트 4개 포함. 각 테스트는 로컬에서 약 1~1.5초 걸렸다(제한 60초) |
| `python3 -c "import yaml; yaml.safe_load(...)"`로 워크플로 문법 확인 | PASS |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1|2|4>` | PASS · 1배속 69.6초, 2배속 34.8초, 4배속 12.7초. 다이제스트 11 `1bbc33c45bb047c4`, 12 `38b05bd41970ea83`, 13 `73fb08dd2e7a4781`로 이전과 같음 |
| `python3 tests/android_artifact.py` → `godot --headless --path . --export-pack "Android Debug" pack.zip` → 패키지를 APK처럼 `assets/` 아래로 옮긴 ZIP과 프리셋 값을 출력하는 `aapt` 대용 스크립트(저장소 밖)로 `python3 tests/android_artifact.py --apk ... --aapt ...` | PASS · `Verified 0.0.23-dev (25), ..., 61 art resources, 6 character settings, 171 character images, 13 character scripts`. 빌드 정보 JSON의 `version_code`는 25 |
| 같은 방식으로 일부러 망가뜨린 ZIP 5종 | 모두 FAIL(종료 코드 1)로 잡았다. <br>· 앙코르 `skin.json` 누락 <br>· `batting_styles.json` 값 변경 <br>· 음표 고리 텍스처 손상 <br>· `direct_batter.gdc` 누락 <br>· `art_source/` 파일 포함 |
| 서명·패키지 설정 대조 | PASS · 패키지 ID, ARM64, `package/signed=true`, `versionName`이 그대로다. 워크플로 서명 단계(PKCS12, 별칭, Secrets 이름)도 바뀌지 않았다 |
| HANDOFF의 Termux 명령을 임시 `HOME`(`~/storage/downloads`에 전달 ZIP)에서 문서 그대로 실행. 대상은 2단계, 3-A(4b3a45c만 있는 기존 클론), 3-B(새 클론과 `remote set-url`), 4단계(`git rev-parse`) | 1차 FAIL → 수정 → PASS. <br>· 1차: 2단계의 `git bundle verify`가 저장소 밖에서 `need a repository to verify a bundle`로 실패했다 <br>· 2단계는 SHA-256 확인만 하고, 번들 검사는 3-A의 저장소 안으로 옮겼다 <br>· 다시 실행해 A·B 모두 최종 SHA가 나왔다. 푸시와 `gh`는 실행하지 않았다 |
| `git diff --check` | PASS |
| 실제 Android SDK 내보내기, 고정 서명, `aapt` 배지 확인, 인증서 지문 비교 | NOT RUN · 이 환경에 SDK, 내보내기 템플릿, 서명 키가 없다. 사용자가 브랜치를 GitHub에 올린 뒤 워크플로에서 실행한다 |
| Android 실기기 업데이트 설치·검수 | NOT RUN · APK 빌드 뒤 진행 |

전체 이력 번들의 빈 저장소 복원과 SHA-256 검증은 이 문서 커밋 뒤에 실행했다. 결과는 전달 ZIP의 `README.md`에 있다.

## PB-DEV-001 개발자 전용 캐릭터 체험·검수 모드

2026-12-08 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-dev-001-character-lab`, 기준 `f710b06`.

| 실제 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --script res://tests/character_lab_test.gd` | 1차 FAIL → 수정 → PASS(로컬 약 21초). <br>· 1차 실패 1: 주루 득점 확인이 프레임 수(400) 기준이라, 제한 없는 headless 프레임에서는 실제 시간이 짧아 세 번째 플레이 전에 끝났다. 시간 기준(20초)으로 바꿨다 <br>· 1차 실패 2: 투수 항목 검사용 캐릭터를 스킨 표에 등록하지 않아 목록에 없었다. 테스트에서 표에 등록하도록 고쳤다(새 캐릭터 추가와 같은 경로) <br>· 실패한 1차 실행이 남긴 테스트 프로필 폴더 1개는 지웠다 |
| 위 테스트의 검사 내용 | · 앙코르 원본 ID가 카탈로그·영입 시그니처 풀(비율 > 0)에 있는지, 카드 인스턴스 ID와 원본 ID가 분리되는지 <br>· 스킨 표 `encore`가 연결되고 카드 ID로는 스킨이 선택되지 않는지 <br>· 메뉴 목록이 스킨 표에서 만들어지고, 새로 등록한 ID가 나타나는지, 카탈로그에 없는 ID가 표시되는지 <br>· 체험 구단: 앙코르 1번 타자, SP·RP 투수 선발 <br>· 주루: 타석, 주자, 득점 / 수비: 1루 타구 처리 / 전용 이펙트: 근접 타자 스킨, 컷인 / 자동 관전: 체험 구단 출전, 결과 신호 미연결, 경기 종료 / 홈런 시연: 직접 타격 타자 스킨 `encore`, 홈런, 컷인 표시 <br>· 투수 캐릭터: 타격 항목 비활성화, 마운드에서 자기 스킨 <br>· `developer_enabled=false`: 메뉴 숨김, Lab 열기 거절 <br>· Lab 전후 비교: 프로필 파일 해시, 저장 데이터 전체, GOLD, 카드 목록, 시그니처 풀, 스킨 표 |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(`--check-only` 포함) | PASS · `TOTAL pass=57 fail=0`(새 테스트 포함) |
| Android 워크플로의 "Run project checks and headless tests" 단계를 파일에서 꺼내 `set -e`로 실행 | PASS · 종료 코드 0. 추가한 `character_lab_test`(90초 제한) 포함 |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1|2|4>` | PASS · 평균 1배속 69.6초, 2배속 34.8초, 4배속 12.7초로 이전과 같다. 다이제스트 12 `38b05bd41970ea83`, 13 `73fb08dd2e7a4781`가 이전과 같다. 시드 11 줄은 출력 필터(`tail -3`) 때문에 기록하지 못했다 |
| `godot --headless --path . --export-pack "Android Debug" pack.zip` → 패키지를 `assets/` 아래로 옮긴 ZIP과 `aapt` 대용 스크립트(저장소 밖)로 `python3 tests/android_artifact.py --apk ... --aapt ...` | PASS · `Verified 0.0.23-dev (25), ..., 61 art resources, 6 character settings, 171 character images, 14 character scripts`. `scripts/ui/dev/character_lab.gdc`가 포함되고 `tests/`는 포함되지 않았다 |
| `xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 30 --script res://tests/character_lab_capture.gd -- <dir>` | PASS · 7장 캡처. [docs/pb-dev-001/character-lab.jpg](pb-dev-001/character-lab.jpg). 홈런 시연은 1회 말 앙코르 첫 타석에서 컷인까지 진행했다. 테스트 프로필 폴더는 끝난 뒤 지웠다 |
| `git diff --check` | PASS |
| 출시(release) 템플릿으로 내보낸 APK에서 메뉴가 숨겨지는지 | NOT RUN · 이 환경에 내보내기 템플릿이 없다. `developer_enabled`를 false로 둔 테스트로 같은 경로를 확인했다 |
| Android 실기기 Lab 검수(디버그 APK) | NOT RUN · 사용자가 브랜치를 GitHub에 올리고 APK를 빌드한 뒤 HANDOFF 순서로 진행한다 |

## PB-ANIM-001 투구·타격 애니메이션 개선

2026-12-08 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-anim-001-pitch-bat-motion`, 기준 `8f64a49`. 기준 결과는 같은 커밋의 별도 작업 트리(저장소 밖)에서 같은 명령으로 측정했다.

| 실제 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --script res://tests/pitch_motion_test.gd`(새 테스트) | 1차 FAIL → 수정 → PASS. <br>· 1차 실패 1: 결과 표시가 끝나는 프레임에 다음 투구까지 남은 시간이 0 아래로 내려가 리드인이 끊겼다. 화면과 테스트에서 0으로 하한을 두었다 <br>· 1차 실패 2: 세트 복귀 비교를 정확히 같은 값으로 해서 부동소수 오차로 실패했다. 근사 비교로 바꿨다 <br>· 1차 실패 3: 중계 무대가 리플레이를 시작하기 전에 투구 클립 시각을 다시 계산해 리드인이 사라졌다. 이전 시각을 먼저 저장하고, 0.25초 유예(`LEAD_GRACE`)를 두었다 <br>· 최종 출력 `PB-ANIM-001 pitch delivery, lead-in and release sync passed.` |
| 위 테스트의 검사 내용 | · 3D 투구 키: 다리 들기 정점, 스트라이드, 골반-어깨 분리, 몸 앞쪽 릴리스, 뒷다리 넘어오기, 세트 복귀 <br>· 직접 타격 60fps 두 투구 연속(지켜보기, 빠른 헛스윙): 클립이 뒤로 가지 않음, 리드인 시작, 핸드 브레이크 뒤 손의 공, 릴리스 클립 시각 = 0.96, 릴리스 프레임 손 위치 = 궤적 시작점(0.5px 미만), 지켜본 공이 판정 순간 포수 미트에서 3px 안 <br>· 중계 1배속 주기(모션 0.574초, 간격 0.7초): 클립 연속성, 다음 플레이로 와인드업 연결, 릴리스 프레임 손 = 공 시작점, 다음 플레이가 없으면 세트 대기 |
| `godot --headless --path . --script res://tests/character_lab_test.gd` | 1차 FAIL → 수정 → PASS. 1차 실패: 포수 미트 높이를 고치며 `front/pitch` 0.86초 키의 글러브가 어깨에 너무 가까워져 `character_rig_test`의 IK 오차(1.73px)가 났다. 키를 `[92,-208]`로 옮겼다. 새 두 항목(투구·타격 반복, 중계 투구 반복)과 기존 저장 데이터 불변(프로필 파일 해시, 저장 데이터 전체, GOLD, 카드, 시그니처 풀, 스킨 표) 검사 통과 |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(`--check-only` 포함) | 1차 `fail=2`(위 IK 오차, 실행 도중 테스트 파일 수정) → 수정 후 PASS · `TOTAL pass=58 fail=0` |
| Android 워크플로의 "Run project checks and headless tests" 단계를 파일에서 꺼내 `bash -e`로 실행 | PASS · 종료 코드 0. 추가한 `pitch_motion_test`(60초 제한) 포함 |
| 직접 타격 판정 다이제스트 5개 조건(`direct_batting_capture.gd`, 기준과 변경 후 같은 명령) | PASS · 모두 같다. <br>· `--appearances=6 --offsets=-0.12,0,take,0.04,-0.03,0.09,0.01` `9fb12c1578a5621b`(앙코르 스킨 포함 2회) <br>· `--match-seed=12 --offsets=-0.2,-0.06,-0.015,0.015,0.06,0.2,take` `43a7b733734c8f4e` <br>· `--match-seed=12 --offsets=0,0,0,0.03,-0.03` `3d91665ad459976d` <br>· `--appearances=4 --seek-home-run --offsets=0,0,take,0.03` `31186dbe2f8b0d43`(홈런 4) |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1\|2\|4>`(기준과 변경 후) | PASS · 시드 11 `7:1` 80타석 `1bbc33c45bb047c4`, 시드 12 `5:0` 69타석 `38b05bd41970ea83`, 시드 13 `1:5` 65타석 `73fb08dd2e7a4781`. 모든 배속에서 점수·타석·다이제스트가 기준과 같다. 평균 1배속 69.6초, 2배속 34.8초, 4배속 12.7초로 같다. 시드 12만 1배속 65.7→65.8초, 4배속 12.4→12.3초로 0.1초 차이가 났다. 이 측정은 실제 경과 시간(`Time.get_ticks_usec`)이라 생기는 흔들림이다. 4배속 재측정은 12.4초로 기준과 같았다 |
| `xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 30 --script res://tests/pitch_motion_capture.gd -- --mode=<direct\|practice> [--take] --pitch=2 --stills=<dir> --at=...` | PASS · 기준 커밋과 같은 프레임 캡처. [direct-before-after.jpg](pb-anim-001/direct-before-after.jpg), [practice-before-after.jpg](pb-anim-001/practice-before-after.jpg), [catch-and-swing.jpg](pb-anim-001/catch-and-swing.jpg). 음수 프레임(리드인 구간)은 도구가 투구 시작 전 프레임을 저장하지 않아 이미지에 없다. 리드인은 `pitch_motion_test`에서 확인했다 |
| 중계 2D 클립 시트(저장소 밖 도구) | PASS · [broadcast-pitch-clip.jpg](pb-anim-001/broadcast-pitch-clip.jpg) |
| `xvfb-run ... --script res://tests/character_lab_capture.gd -- <dir>` | PASS · 9장 캡처(새 두 항목 포함). [lab-loops.jpg](pb-anim-001/lab-loops.jpg) |
| 자동 경기 시드 11 화면 녹화(`--write-movie`, 20초, 기준과 변경 후) | PASS · 저장소 밖에 두고 프레임을 뽑아 확인했다. 중계 투수 와인드업이 리플레이 전에 시작되고 팔로스루 뒤 세트로 돌아온다. 변경 후 녹화는 `front/pitch` 0.86초 글러브 키 수정(IK 오차) 직전 빌드다. 그 수정 뒤에는 클립 시트와 체험 메뉴 캡처로 확인했다 |
| `git diff --check` | PASS |
| `python3 tests/android_artifact.py` → `godot --headless --path . --export-pack "Android Debug" pack.zip` → 패키지를 `assets/` 아래로 옮긴 ZIP과 `aapt` 대용 스크립트(저장소 밖)로 `python3 tests/android_artifact.py --apk ... --aapt ...` | 1차 FAIL → 원인 확인 → PASS. <br>· 1차: `Embedded build provenance differs from checkout`. 워크플로처럼 내보내기 전에 `python3 tests/android_artifact.py`(인수 없음)로 빌드 정보(`data/ui/android_build.json`, Git 추적 제외)를 현재 커밋으로 기록하지 않아, 이전 작업의 커밋 값이 들어갔다 <br>· 커밋 후 기록 → 내보내기 → 검사: `Verified 0.0.23-dev (25), <PB-ANIM-001 커밋>, 61 art resources, 6 character settings, 171 character images, 14 character scripts`. 826개 항목, `tests/` 없음. `motion_timeline.gdc`, `catcher_foreground.gdc`, `character_lab.gdc` 포함 |
| 번들 복원본에서 워크플로 테스트 단계 실행(1차) | FAIL → 원인 확인 → 수정. <br>· `character_lab_test`가 `Home-run demo must reach the direct batting cut-in (home runs 0)`로 실패했다. 원본 작업 트리에서도 반복 실행하면 간헐적으로 실패했다(디버그 출력으로 확인한 12회 중 1회) <br>· 원인: 체험 경기가 매번 새 난수 시드(`fixed_seed` 없음)로 시작한다. 캐릭터의 첫 타석에서 볼 4개로 걸어 나가면 스윙할 공이 없고, 다음 타석 전에 테스트의 1800프레임 제한이 끝난다. PB-DEV-001 테스트부터 있던 문제이며, PB-ANIM-001 표시 변경과는 관계없다 <br>· 수정(테스트만): `direct_batting_capture.gd`처럼 경기 시드를 11로 고정했다(`HOME_RUN_MATCH_SEED`). 확인용 출력으로 세 번 모두 같은 타석(5번째 타석, 볼카운트 1-0)에서 스윙하는 것을 확인한 뒤 출력을 지웠다. 이후 6회 연속 PASS. 체험 메뉴 자체(실사용 시 새 시드)는 바꾸지 않았다 |
| Android versionCode | 변경하지 않음(25) |
| Android 실기기 확인(디버그 APK) | NOT RUN · 원격 푸시와 APK 빌드는 승인 전이다. HANDOFF 순서로 진행한다 |
| 출시(release) 템플릿 APK | NOT RUN · 이 환경에 내보내기 템플릿이 없다 |

## PB-INTEGRATION-007 신규 2.5D 타격·투구 시스템 통합(Build 27)

2026-12-09 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `pb-integration-007`, 기준 `f573533`. 코드 커밋 `e13459e`, 최종 검증(PB-INTEGRATION-007-FINAL)은 그 위 문서 커밋. 상세는 `docs/PB-INTEGRATION-007.md`.

| 실제 검증 | 결과 |
| --- | --- |
| `run_all.sh`(check_project + `tests/*_test.gd` 62개, `--check-only` 포함), 통합 중 | `TOTAL pass=61 fail=1` · `project.godot` 버전 문자열 누락을 고쳐 `presentation_test` 통과 |
| 같은 명령, 최종 커밋 `e13459e` | PASS · `TOTAL pass=62 fail=0`, check-only 실패 0 |
| `tests/build26_save_test.gd`(최종) | PASS · `BUILD26_SAVE cards=16 gold=2485 failures=0`(카드·GOLD·전술·경기 기록·리그 보상·장비·설정, 중복 보상 없음, 왕복 저장, 백업 복구, 진동 OFF) |
| 직접 타격 판정 다이제스트 5종(`direct_batting_capture --offsets`), 최종 | PASS · Build 26과 같다(`9fb12c1578a5621b`×2, `43a7b733734c8f4e`, `3d91665ad459976d`, `31186dbe2f8b0d43`) |
| `match_timing.gd --speed=<1\|4> --seeds=11,12,13`, 최종 | PASS · 시드 11 `7:1` 80타석 `1bbc33c45bb047c4`, 12 `5:0` 69타석 `38b05bd41970ea83`, 13 `1:5` 65타석 `73fb08dd2e7a4781`. 평균 1배속 69.6초, 4배속 12.7초(Build 26과 같음) |
| 성능 `direct_batting_capture --perf`(xvfb, 4타석, 2회), Build 26 대 27 | 측정 · 프레임 중앙값 같거나 짧음, 메모리 증가(앙코르 텍스처 +51MB). 표는 상세 문서 5절 |
| 영상 1배속·0.25배속, Build 26 비교 | PASS · 1배속 녹화 다이제스트 두 빌드 같음(`93d223cbaf287ea6`). 영상은 전달 ZIP |
| `tools/sync_mesh_assets.py --check` | PASS · files=67 stale=0 |
| `android_artifact.py` → `--export-pack` → `assets/` ZIP + `aapt` 대용 → `--apk` 검사 | PASS · `Verified 0.0.24-dev (27), e13459e…, 26 mesh rig images, 20 character scripts`, 892개 항목, 제외 폴더 0개 |
| `git diff --check` | PASS |
| Android SDK 내보내기·고정 서명·인증서 지문, 실기기 업데이트 설치, 실기기 프레임·메모리, 진동 세기 | NOT RUN · Android 실기기와 GitHub Actions에서만 확인 가능 |

전체 이력 번들의 빈 저장소 복원과 SHA-256 검증 결과는 전달 ZIP의 `README.md`에 있다.

## PB-INTEGRATION-006 개발자 체험 모드·애니메이션 통합 빌드

2026-12-08 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `pb-integration-006`, 기준 `72a60d1`(PB-ANIM-001). 바꾼 것은 `versionCode` 26과 `presentation_test` 빌드 번호 기대값뿐이다. 게임 기능, 디자인, 서명 설정, 패키지 ID는 변경하지 않았다.

| 실제 검증 | 결과 |
| --- | --- |
| 로컬 빌드 정보 파일 정리 | 이전 패키지 검사가 남긴 `data/ui/android_build.json`(Git 추적 제외, `version_code` 25)을 지웠다. 게임이 이 파일을 프리셋보다 먼저 읽기 때문에, 남겨 두면 로컬 테스트가 25를 표시한다. CI의 새 체크아웃과 같은 상태에서 테스트했다 |
| `godot --headless --path . --script res://tests/presentation_test.gd` | PASS · 설정 화면에 `0.0.23-dev`와 빌드 26 표시 |
| `python3 tests/check_project.py`, `tests/*_test.gd` 전체(`--check-only` 포함) | PASS · `TOTAL pass=58 fail=0` |
| Android 워크플로의 "Run project checks and headless tests" 단계를 파일에서 꺼내 `bash -e`로 실행 | PASS · 종료 코드 0 |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1\|2\|4>` | PASS · 시드 11 `7:1` 80타석 `1bbc33c45bb047c4`, 12 `5:0` 69타석 `38b05bd41970ea83`, 13 `1:5` 65타석 `73fb08dd2e7a4781`(모든 배속 같음). 평균 1배속 69.6초, 2배속 34.8초, 4배속 12.7초로 PB-ANIM-001 기준 측정과 같다 |
| `python3 tests/android_artifact.py` → `godot --headless --path . --export-pack "Android Debug" pack.zip` → 패키지를 `assets/` 아래로 옮긴 ZIP과 `aapt` 대용 스크립트(저장소 밖)로 `python3 tests/android_artifact.py --apk ... --aapt ...`(커밋 뒤 실행) | PASS · `Verified 0.0.23-dev (26), <이 커밋>, 61 art resources, 6 character settings, 171 character images, 14 character scripts`. 빌드 정보 JSON의 `version_code`는 26. 826개 항목, `tests/` 없음. 검사 뒤 생성된 빌드 정보 파일은 지웠다 |
| 서명·패키지 설정 대조(`git diff 72a60d1 -- export_presets.cfg .github`) | PASS · `version/code` 한 줄만 바뀌었다. 패키지 ID `com.junsoo1957arch.projectbaseball`, ARM64, `package/signed=true`, `versionName` `0.0.23-dev`, 워크플로 서명 단계(PKCS12, 별칭, Secrets 이름)가 그대로다 |
| `git diff --check` | PASS |
| 실제 Android SDK 내보내기, 고정 서명, `aapt` 배지 확인, 인증서 지문 비교 | NOT RUN · 이 환경에 SDK, 내보내기 템플릿, 서명 키가 없다. 사용자가 브랜치를 GitHub에 올린 뒤 워크플로에서 실행한다 |
| Android 실기기 업데이트 설치·검수 | NOT RUN · APK 빌드 뒤 HANDOFF 순서로 진행 |

전체 이력 번들의 빈 저장소 복원, SHA-256 검증, HANDOFF Termux 명령 모의 실행은 이 커밋 뒤에 실행했다. 결과는 전달 ZIP의 `README.md`에 있다.

## PB-ANIM-002 야구 애니메이션 품질 재설계(독립 프로토타입)

2026-12-08 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-anim-002-motion-redesign`, 기준 `422b6d0`(Build 26). 새 파일은 `prototypes/anim_002/`와 문서뿐이다. 경기·직접 타격·연습·자동 경기 코드, 리그·클립, 판정·확률, 입력 타이밍, 저장 구조, versionCode는 바꾸지 않았다. 바꾼 기존 파일은 내보내기 제외 필터(`prototypes/*` 추가)와 패키지 검사의 제외 목록뿐이다. 이번 작업은 테스트 개수보다 움직임 품질 검수가 목적이라 새 자동 테스트는 추가하지 않았다.

| 실제 검증 | 결과 |
| --- | --- |
| 참고 영상 `https://www.youtube.com/watch?v=EPvLkhZliks` 접근 | BLOCKED · 작업 환경 네트워크 정책이 youtube.com을 차단(프록시 403·호스트 조회 실패). 영상 분석은 하지 않았고, 문서에 필요한 참고 자료를 요청했다 |
| 참고 게임(게임빌 2011~2013 프로야구, 프로야구 슈퍼스타즈) 플레이 화면 확인 | NOT RUN · 접근 가능한 화면 자료가 없다 |
| `godot --headless --path . --check-only --script res://prototypes/anim_002/<motion_prototype\|proto_motion\|render_strip>.gd`, `motions.json` 파싱 | PASS · 오류 없음 |
| 프로토타입 녹화: 임시 `override.cfg`(창 720×1280) + `godot --path . --rendering-driver opengl3 --write-movie <out>.avi --fixed-fps 60 --quit-after <N> res://prototypes/anim_002/motion_prototype.tscn -- --mode=<game\|pitcher\|batter\|compare> --speed=<1\|0.25>`, 녹화 뒤 `override.cfg` 삭제 | PASS · 8개 영상 720×1280 60fps. 프레임 시트로 확인: 투수 무릎이 가슴 높이까지 올라가고 착지·코킹·릴리스·팔로스루 실루엣이 구분된다. 타자 배트가 한 방향으로만 돌고(역회전 없음), 임팩트 프레임에서 배트 끝이 공 위치와 일치하며 히트스톱·번쩍임·충격 링·흔들림·추적 카메라가 순서대로 나온다 |
| 기존 화면 녹화: 같은 임시 창 설정으로 `--fixed-fps 30 --write-movie ... --script res://tests/pitch_motion_capture.gd -- --mode=direct --pitches=2` | PASS · 196프레임(6.5초), `PITCH_START frame=0`, `frame=80` |
| `ffmpeg`로 MP4(H.264)·GIF 변환, 기존·프로토타입 나란히 비교(1배속, 0.25배속) | PASS · 전달 ZIP에만 포함(저장소 미포함) |
| 키 포즈 시트 `godot ... --script res://prototypes/anim_002/render_strip.gd -- --who=<pitcher\|batter> --times=... [--before] --labels` | PASS · `docs/pb-anim-002/`의 시트 5장 |
| `bash run_all.sh`(`python3 tests/check_project.py`와 `tests/*_test.gd` 전체, `--check-only` 포함) | PASS · `TOTAL pass=58 fail=0` |
| Android 워크플로의 "Run project checks and headless tests" 단계를 파일에서 꺼내 `bash -e`로 실행 | PASS · 종료 코드 0 |
| `godot --headless --path . --script res://tests/match_timing.gd -- --speed=<1\|4>` | PASS · 시드 11 `7:1` 80타석 `1bbc33c45bb047c4`, 12 `5:0` 69타석 `38b05bd41970ea83`, 13 `1:5` 65타석 `73fb08dd2e7a4781`. 1배속·4배속 모두 Build 26과 같은 다이제스트 |
| `python3 tests/android_artifact.py` → `godot --headless --path . --export-pack "Android Debug" pack.zip` → `assets/` 아래로 옮긴 ZIP과 `aapt` 대용 스크립트(저장소 밖)로 `python3 tests/android_artifact.py --apk ... --aapt ...`(커밋 전 실행) | PASS · `Verified 0.0.23-dev (26), 422b6d0..., 61 art resources, 6 character settings, 171 character images, 14 character scripts`. 826개 항목, `prototypes/`·`tests/` 0개. 검사 뒤 생성된 빌드 정보 파일은 지웠다 |
| `git diff --check` | PASS |
| 프로토타입의 실기기(Android) 실행 | NOT RUN · 프로토타입은 APK에서 제외했다. 시각 검수는 전달 영상으로 한다 |
| 사용자 시각 승인 | 대기 · 승인 전 경기 통합 금지 |

## PB-ANIM-002-R2 명세·포즈 가이드 R2 개정

2026-12-08 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-anim-002-art-spec`. 가이드 도구(`prototypes/anim_002/art_guides.gd`, APK 제외)와 문서만 바꿨다. 게임 코드, 프로토타입 동작 데이터, 판정, 입력, 저장 구조, versionCode 26은 바꾸지 않았다.

| 실제 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --check-only --script res://prototypes/anim_002/art_guides.gd` | PASS |
| `xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_002/art_guides.gd -- --out=<dir>` | PASS · `anchors.json`, 가이드 34장, 프로토타입 렌더 17장, 배치도 3장(R1과 동일). 17개 포즈 모두 좌우 여백 76px 이상(최소 B06 76/80, B09 100/90), 위 여백 277px 이상 |
| `anchors.json` 고정 발 확인 | PASS · B01~B04 오른발 (46, 0), B05 (44, -2), B03~B09 왼발 (-134, 0). 왼다리가 닿도록 골반 자동 보정(B03~B09 3~9단위) |
| 가이드 크기 검사(Pillow) | PASS · 가이드 34장·렌더 17장 모두 1024×1536 |
| 가이드 육안 확인(R1·R2 비교, 타자·투수 모음) | PASS · 라벨 겹침 수정 뒤 확인 |
| 참조 ZIP `unzip -tq`, 항목 수, `.uid`·`.import` 포함 여부 | PASS · 153개 항목, 오류 없음, 0개. SHA-256은 전달 README에 기록 |
| `bash run_all.sh`(`python3 tests/check_project.py`와 `tests/*_test.gd` 전체) | PASS · `TOTAL pass=58 fail=0` |
| `git diff --check` | PASS |
| GPT 원화 제작, 원화 가공·마스크, `keyframes.json`, 게임 연결 | NOT RUN · 원화 미승인. 코드 수정·경기 통합 금지 |
| Android 패키지 검사 | NOT RUN · 게임 코드·내보내기 설정 변경 없음. 바뀐 파일은 APK 제외 폴더(`prototypes/`)와 문서뿐이다 |

## PB-ANIM-002-R2 앙코르 B01 원화 사전 검수

2026-12-08 · Linux x86_64. 로컬 브랜치 `claude/pb-anim-002-art-spec`, 기준 R1 커밋. 문서와 검수 그림만 추가했다. 게임 코드, 프로토타입, 판정, 입력, 저장 구조, versionCode 26은 바꾸지 않았다.

| 실제 검증 | 결과 |
| --- | --- |
| `sha256sum`, Pillow로 형식 확인(일회성 `python3 -I` 분석) | 1024×1536 RGBA, SHA-256 `d29fb7d7…acdb83` |
| 알파 통계(NumPy): α=0 비율, 모서리, 최대값, 몸에서 6px 넘게 떨어진 반투명 점, 투명 영역 RGB 평균 | 실제 투명 PASS(α=0 70.2%, 모서리 0). 최대 α 254, 떨어진 점 5개, 투명 영역 RGB 평균 (25,16,12) → 가공 필요 |
| 불투명 범위와 키 측정(행별 불투명 열 검사) | 범위 x 129~769, y 75~1467. 정수리 y 442, 발바닥 y≈1465 → 2.28px/단위(명세 1.6의 1.42배) |
| 앵커 육안 측정(격자 확대 그림) → 정규화(×0.702, 지면점 (471,1465)→(512,1290)) → R1 가이드와 50% 겹침 | 양발·양손 허용 오차 초과(4절 표). 첼로 기울기 13°(명세 8°, 허용 내). 첼로 길이 391단위 |
| 구단 색 마스크 규칙 적중률(앙코르 기존 HSV 규칙) | 코트 64~87%, 흰 바지 오른다리 81%·왼다리 28% → 조명 수정 필요 |
| 공식 시트(`art_source/encore/`) 후면 영역과 나란히 비교 | 디자인 차이 8건(1절 표) |
| `git diff --check` | PASS |
| 투명 RGB 정리, 정규화, 마스크 생성, `keyframes.json` 기록, 게임 연결 | NOT RUN · 원화 미승인. 코드 수정 금지 |
| 회귀 테스트, Android 패키지 검사 | NOT RUN · 문서만 바뀌어 실행 대상 변경 없음 |

## PB-ANIM-002-R1 투구·타격 전신 키 포즈 아트 제작 명세

2026-12-08 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-anim-002-art-spec`, 기준 `c881737`. 문서와 도구만 추가했다(`prototypes/anim_002/art_guides.gd`, `tools/encore_part_atlas.py`). 게임 코드, 판정, 입력, 저장 구조, versionCode 26은 바꾸지 않았다.

| 실제 검증 | 결과 |
| --- | --- |
| `xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_002/art_guides.gd -- --out=<dir> --measure` | PASS · 17개 포즈의 그림 범위가 리그 단위 x -301~306, y -571~34. 1.6px/단위, 지면점 (512, 1290)이면 1024×1536 안에 모두 들어간다 |
| 같은 명령(`--measure` 없이) | PASS · `anchors.json`, 가이드 PNG 34장(1024×1536 확인), 투명 배경 프로토타입 렌더 17장, 피벗 배치도 3장. 표 값은 `anchors.json`에서 옮겼다 |
| `python3 tools/encore_part_atlas.py <dir>` | PASS · 후면 10, 정면 16, 측면 16 부품의 피벗·끝점 그림(`skin.json` 값) |
| `godot --headless --path . --check-only --script res://prototypes/anim_002/art_guides.gd` | PASS |
| 참조 ZIP 구성(142개 항목, 22MB), 가이드 크기 검사 | PASS · SHA-256은 전달 README에 기록 |
| `bash run_all.sh`(`python3 tests/check_project.py`와 `tests/*_test.gd` 전체) | PASS · `TOTAL pass=58 fail=0` |
| `python3 tests/android_artifact.py` → `--export-pack "Android Debug"` → `python3 tests/android_artifact.py --apk ... --aapt ...`(커밋 전) | PASS · `Verified 0.0.23-dev (26), c881737..., 14 character scripts`. 826개 항목, `prototypes/`·`tools/`·`art_source/` 0개. 생성된 빌드 정보 파일은 지웠다 |
| `git diff --check` | PASS |
| GPT 원화 제작, 원화의 앵커 오차 검사, 키 프레임 게임 연결 | NOT RUN · 원화 제작은 사용자 작업이고, 원화 승인 전 구현 금지 |

## PB-ANIM-003-POC 메시 변형 2.5D 공통 리그 기술 검증

2026-12-09 · Linux x86_64, Godot 4.7.2, llvmpipe. 로컬 브랜치 `claude/pb-anim-003-poc`, 기준 `acbbdcb`. 새 파일은 `prototypes/anim_003/`, `tools/build_anim003_parts.py`, `tests/anim003_poc_test.gd`, `art_source/encore/encore_b01_r5.png`, 문서뿐이다. 경기·연습·직접 타격·자동 경기 코드, 판정, 입력 타이밍, 확률, 저장 구조, versionCode 26은 바꾸지 않았다.

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tools/build_anim003_parts.py` | PASS · 앙코르 부품 13개, 일반 선수 부품 11개와 `skin.json` 2개 생성(약 42초) |
| `xvfb-run -a godot --path . --rendering-driver <opengl3\|opengl3_es> --resolution 400x400 --script res://prototypes/anim_003/skin_probe.gd -- --out=<png>` | PASS · 두 드라이버 모두 `gl_compatibility`, `SKINNING_OK`(휘어진 띠의 끝 194px가 기준선 오른쪽, 직선 위치 0px). 첫 실행은 창 배율(창 360×640 → 화면 720×1280) 때문에 좌표가 어긋나 `SKINNING_FAIL`로 나왔고, 배율을 끄도록 고친 뒤 통과했다 |
| `godot --headless --path . --script res://tests/anim003_poc_test.gd` | 1차 FAIL 3건: 뒷발 끝 미끄러짐 16.9단위, 앞발 발목 2.9단위(골반이 높아 다리 IK 길이 한계 1.03배 도달), 어깨 최고 각속도(1.144초)가 첼로(1.124초)보다 늦음 → 임팩트 뒤 골반을 낮추고 뒤꿈치 들림을 줄임, 발사 첼로 각도 -205 → -150, 어깨 지연 0.014 → 0.006 → PASS(`failures: 0`) |
| 같은 테스트의 검사 항목 | 120Hz 전 구간 뒷발 끝 < 1단위, 착지~유지 앞발 발목 < 1단위, 팔·다리·발 관절 간격 < 0.05단위, 오른손–그립 < 1단위, 골반 < 어깨 < 첼로 최고 각속도 순서, 첼로 > 2000°/초·어깨의 2배, 되감기·새 드라이버 결정성, 머리카락 후행, 두 외형 같은 뼈 변환·부품, 히트스톱 시계, 세 모드 패널 수 |
| `godot --headless --path . --check-only --script res://prototypes/anim_003/<capture\|measure\|poc_stage\|swing_driver\|mesh_rig>.gd` | PASS |
| `capture.gd`로 키 포즈 캡처(`--fx=0`, 7시점 × 비교·외형 교체) + Pillow 시트 합성 | PASS · `keypose_compare.png`(1860×1132), `keypose_skins.png`(2063×798) |
| `capture.gd --range=0,3.125,1/60`(1×), `--range=0.8,1.9,1/240`(0.25×) × 3모드 → `ffmpeg -framerate 60 -c:v libx264 -pix_fmt yuv420p -crf 20` | PASS · 영상 6개. `ffprobe`: 1× 188프레임 3.13초, 0.25× 265프레임 4.42초, 60fps. 비교 1920×1080, PoC 720×1280, 외형 교체 1440×1080 |
| 영상 프레임 육안 확인 | 임팩트 프레임에서 세 방식 모두 첼로가 오른쪽을 향함(정렬 확인). PoC는 히트스톱·섬광·충격 고리·공 이탈·먼지가 순서대로 나온다. 리본 뒤 채움이 실루엣 밖으로 나와 사각형으로 보이던 문제를 발견해 머리카락 실루엣 안으로 제한하고 다시 생성했다 |
| `xvfb-run -a godot --path . --rendering-driver <opengl3\|opengl3_es> --resolution 720x1280 --script res://prototypes/anim_003/measure.gd` | PASS · 수치는 `docs/PB-ANIM-003_POC.md` 4절. 동작 계산 420~424µs, 메시 적용 앙코르 193~298µs·일반 119~202µs, 기존 클립 54~70µs, 드로콜 12/10/1 |
| `bash run_all.sh`(`python3 tests/check_project.py`와 `tests/*_test.gd` 전체, `--check-only` 포함) | PASS · `TOTAL pass=59 fail=0`(기존 58 + `anim003_poc_test.gd`) |
| `godot --headless --path . --export-pack "Android Debug" <pack.zip>` 후 항목 검사 | PASS · 825개 항목, `prototypes/`·`art_source/`·`tools/`·`tests/`·`docs/` 0개(기존 826개 → 차이는 빌드 정보 파일 미생성분). APK 서명 빌드는 NOT RUN |
| `git diff --check` | PASS(1차에 `ASSET_LICENSES.md` 끝 빈 줄 → 수정) |
| 실기기(Android) 프레임 시간, GLES3 실제 GPU 스키닝 | NOT RUN · 기기 없음. 소프트웨어 GPU 결과만 있다 |
| APK 빌드, 경기·연습 통합 | NOT RUN · 이번 범위에서 금지 |

## PB-ANIM-003-R1 2.5D 공통 리그 품질 개선·원화 준비·햅틱

2026-12-09 · Linux x86_64, Godot 4.7.2, llvmpipe. 로컬 브랜치 `claude/pb-anim-003-r1`, 기준 `47c252b`.

- 바꾼 범위: `prototypes/anim_003/`, `tools/build_anim003_*.py`, `tests/anim003_*`, 문서.
- 바꾸지 않은 것: 경기·연습·직접 타격·자동 경기 코드, 판정, 입력 타이밍, 확률, 저장 구조, versionCode 26(`export_presets.cfg` `version/code=26` 확인).

| 실제 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --script res://tests/anim003_poc_test.gd` | PASS · `failures: 0` |
| ↳ 1차(R1 머리카락 후행 검사) | FAIL. 피니시 한 시점만 보는 검사라 후행이 커져도 판정이 흔들렸다 → 1.0~1.8초 최대 이탈과 밀기 없는 드라이버 대비 1.5배로 바꿈 |
| ↳ R1 검사 항목 추가 중 발견 | 왼손 주먹–아래팔 끝 간격 최대 29.6단위(로드 구간, 팔 늘임 한도 1.4배 초과) → 어깨 이동(`shoulder_reach` 36) 추가 후 0단위 |
| ↳ 같은 시점 발견 | 첼로 길이 프레임 변화 0.181/(1/120초) → 1.135초 키 0.88로 조정 후 0.130 |
| 같은 테스트의 R1 항목 | 양손 손목 간격 < 1단위, 첼로 최소 길이 ≥ `prop_min_len`, 길이 변화 < 0.15, 슬롯 가중치 변화 < 0.05(0.5°당), 슬롯 경계에서 두 몸통이 함께 그려지고 하나는 불투명, 머리카락 끝 이탈 > 45·자락 > 15단위이고 밀기 없음의 1.5배 이상 |
| `godot --headless --path . --script res://tests/anim003_haptics_test.gd` | PASS · `failures: 0`. 결과별 시간, 헛스윙 무진동, 시그니처 3회(75ms 간격), 같은 이벤트 1회, 초당 상한·최소 간격, 설정 OFF, 자동 경기 OFF·직접·연습 ON, 120ms 상한, 데스크톱 무오류(장치 호출 없이 기록), `res://scripts` 비의존, 무대에서 임팩트 프레임 1회·헛스윙 0회·결과별 히트스톱, 프레임 건너뛰기에도 1회 |
| ↳ 1차 | FAIL. 무대 건너뛰기 시나리오에서 이전 시나리오의 최소 간격(실제 시계)이 남음 → 시나리오 사이 상태 초기화 |
| `godot --headless --check-only` × `prototypes/anim_003/*.gd` 8개 | PASS |
| `measure_stage.gd`(무대 전체, 564프레임) × 개선 전(47c252b 작업 트리)·후, `opengl3` 3회·`opengl3_es` 1회 | PASS · 무대 CPU 중앙값 1,596~1,646 → 1,192~1,277µs, p95 2,914~3,935 → 1,701~2,065µs. 상세는 `docs/PB-ANIM-003-R1.md` 4절 |
| `measure.gd`(캐릭터만) 개선 전·후 | PASS · 동작 계산 613 → 464µs, 메시 적용 144 → 218µs(앙코르), 정점 1,380, 드로콜 12 |
| `capture.gd --range` 개선 전·후 PoC 1×·0.25×, R1 외형 교체 1×·0.25× → `ffmpeg` hstack·라벨 | PASS · `ffprobe`: 비교 1440×1288, 외형 교체 1440×1080, 60fps, 188프레임 3.13초·265프레임 4.42초 |
| ↳ 1차 | 개선 전 경로 오타로 0프레임 → 수정 후 다시 렌더. 수정 전 렌더한 개선 후 영상은 첼로·어깨 수정 전이라 다시 만듦 |
| `capture.gd --fx=0 --times=0.95,…,1.60` 개선 전·후 → `docs/pb-anim-003-r1/before-after.jpg` | PASS · 육안 확인. 1.14초 첼로 크기, 머리카락 후행, 교차 페이드 |
| `python3 tools/build_anim003_parts.py` 두 번 실행 → md5 비교 | PASS · 부품 PNG·`skin.json` 동일(재현 가능) |
| `python3 tools/build_anim003_art_guides.py` 두 번 실행 → md5 비교 | PASS · 시트 가이드 3장, 배치도 3장, `part_sheets.json`(19셀), 팔레트, 참조판 동일 |
| 가이드 육안 확인 | 1차에서 첼로 회전 방향 반대, 측면 머리 실루엣 잘림, 아래팔 실루엣에 소매·주먹 포함 → 수정 후 PASS |
| 참조 ZIP `PB-ANIM-003-R1-art-reference.zip` 구성 | PASS · 38개 항목(공식 원본 3, 가이드 3, 배치도 3, 참조판·팔레트, 현재 부품, 문서) |
| `bash run_all.sh`(`python3 tests/check_project.py`와 `tests/*_test.gd` 전체, `--check-only` 포함) | PASS · `TOTAL pass=60 fail=0`(기존 59 + `anim003_haptics_test.gd`) |
| `godot --headless --path . --export-pack "Android Debug" <pack.zip>` 후 항목 검사 | PASS · 825개 항목, `prototypes/`·`tools/`·`art_source/`·`tests/`·`docs/` 0개 |
| `git diff --check` | PASS |
| Android 실기기 진동 세기·시간, 진동 모터 없는 기기, 실기기 프레임 시간 | NOT RUN · 기기 없음. 데스크톱에서는 `supported()`가 false라 장치 호출 없이 기록만 확인했다 |
| GPT 부품 원화 제작과 리그 연결 | NOT RUN · 사용자 작업. 원화 승인 뒤 별도 작업 |
| 경기·연습 통합, APK 서명 빌드 | NOT RUN · 이번 범위에서 금지 |

## PB-ANIM-003-R2 앙코르 최종 원화 가공·2.5D 리그 적용

| 실제 검증 | 결과 |
| --- | --- |
| 원본 시트 6장 확인(`art_source/encore/anim003_r2/`, 업로드 파일 md5 대조) | PASS · 누락 없음. 대체 이미지 사용 없음 |
| `python3 tools/build_anim003_final_parts.py` | PASS · 약 23초, 부품 21개, 아틀라스·마스크 2048×1536, `skin.json`, `process_report.json` |
| ↳ 1차 | FAIL. 첼로 R1 부품에 `anchor_unit`이 없어 KeyError → 기본값 처리. 단계 그림 길이가 음수 → 축 방향 수정(0.85, 0.607) |
| 같은 도구 두 번 실행 → 출력 폴더 전체 md5 비교 | PASS · 46개 파일 동일(재현 가능) |
| 부품 보드·키 포즈 시트 육안 확인(`docs/pb-anim-003-r2/`) | PASS. 1차 보드에서 재사용한 후면 리본의 떨어진 조각(264px) 발견 → 재사용 부품의 1% 미만 조각 제거 후 재생성 |
| 구단 색 마스크 화면 확인(`--mode=skins`) | PASS. 1차에서 캐릭터 전체가 어둡고 붉게 보임(셰이더 출력에 텍스처 색이 두 번 곱해짐) → 정점 색만 곱하도록 수정. 머리카락·피부·첼로·리본 불변, 코트·장식만 변경 |
| `godot --headless --path . --script res://tests/anim003_poc_test.gd` | PASS · `failures: 0`. 그림 전환 최대 한 프레임 변화: 몸통·머리·팔 0.64, 첼로 단계 0.84 |
| ↳ 1차 | FAIL 3건. (1) 첼로 단계 가중치 변화 0.062(길이 0.0025당, 경계 ±0.03의 기울기) (2) 노드 투명도 1.0 변화: 나가는 그림이 완전히 덮인 뒤 꺼지는 정상 동작을 잡음 (3) 주먹 각도 1.571rad: 회전값에 바인드 각도가 포함됨 → 검사를 혼합 가중치·각도 오프셋 기준으로 수정 |
| ↳ 2차 | FAIL 1건. 첼로 단계가 1.242초에 한 프레임 만에 전환(길이 변화 0.066 > 경계 폭 0.06) → 경계 ±0.05로 넓힘(`STAGE_BLEND`) |
| ↳ 실행 중 발견 | 발사 키 첼로 길이 0.5에서 프레임 변화 0.178 → 0.58로 조정 후 < 0.15 |
| `godot --headless --path . --script res://tests/anim003_haptics_test.gd` | PASS · `failures: 0` |
| `measure_stage.gd` × R1(7cb5f2c 작업 트리)·R2, `opengl3` 3회·`opengl3_es` 1회 | PASS · 무대 CPU 중앙값 1,389~1,472 → 1,705~1,803µs, p95 2,090~2,174 → 2,499~2,903µs, 드로콜 30/47 → 30/48. 상세는 `docs/PB-ANIM-003-R2.md` 5절 |
| `measure.gd`(캐릭터만) R1·R2 | PASS · 부품 12 → 18, 정점 1,380 → 2,384, 드로콜 12 → 12, 메시 적용 289~304 → 414~493µs, 비디오 메모리 21.4 → 30.8MB(아틀라스 2048×2048일 때 36.2MB) |
| `capture.gd --range` 비교 1×·0.25×, 최종 앙코르 1×·0.25×, 외형 교체 1×·0.25× → `ffmpeg` H.264 | PASS · `ffprobe`: 1440×1080 또는 720×1280, 60fps, 188프레임(3.13초)·265프레임(4.42초). 전달 ZIP에만 포함 |
| ↳ 1차 | 렌더 도중 아틀라스를 다시 만들어 영상마다 원화 버전이 달라짐 → 중단 후 최종 원화로 6개 모두 다시 렌더 |
| `bash run_all.sh`(`python3 tests/check_project.py`와 `tests/*_test.gd` 전체, `--check-only` 포함) | PASS · `TOTAL pass=60 fail=0`(최종 원화로 다시 실행해도 같음) |
| `godot --headless --path . --export-pack "Android Debug" <pack.zip>` 후 항목 검사 | PASS · 825개 항목, `prototypes/`·`tools/`·`art_source/`·`tests/`·`docs/` 0개 |
| `git diff 7cb5f2c -- scripts/ project.godot export_presets.cfg` | PASS · 변경 없음(versionCode 26) |
| `git diff --check`, `godot --check-only` × `prototypes/anim_003/*.gd` | PASS |
| 프로토타입의 실기기(Android) 실행·프레임 시간 | NOT RUN · 프로토타입은 APK에서 제외. 시각 검수는 전달 영상으로 한다 |
| 사용자 시각 승인 | 대기 · 승인 전 경기 통합 금지 |

## PB-ANIM-004-POC 공통 2D 투수 리그·투구 애니메이션

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tools/build_anim004_pitcher_parts.py` | PASS · 임시 부품 세트 6개(body_a, face_a/b, cap_a, glove_a/b), 로드아웃 2개, `ball.png` |
| ↳ 개발 중 | 그림자 띠 배열 크기 오류, 외곽선 0일 때 캔버스 전체 팽창, 소매 절단 모양, 3/4 머리에서 눈이 머리 밖으로 → 각각 수정 후 재생성 |
| `godot --headless --path . --script res://tests/anim004_pitch_test.gd` | PASS · `failures: 0`. 축발·디딤발 이동 0.000, 관절 0.000, 1/120초 최대 회전 팔 27.8°·다리 24.9°(시그니처 33.7°·25.2°), 사슬 최고점 골반 1.019 → 어깨 1.027 → 손 1.032초, 손 → 비행 전환 0.0251px, 첫 비행 프레임 1.4px |
| ↳ 개발 중 실패 | 축발 들림(골반 너무 높음), 디딤발 미끄러짐, 팔꿈치 방향 전환으로 팔 꺾임, 릴리스 손 속도 부족, 전환 간격 0.55px(검사 시각 1e-4 → 1e-5), 다리 회전 25°(연속 동작, 기준 30°로) → 키 조정·기준 정리 후 통과 |
| `godot --headless --path . --script res://tests/anim003_poc_test.gd` (공통 리그 훅 추가 후) | PASS · `failures: 0`(앙코르 동작 불변) |
| 몸통 교차 페이드 중 반투명 확인(자세 띠 육안) | 1차 FAIL: 몸통이 비쳐 보임 → 슬롯 `swap` 방식 추가 후 PASS(테스트 "반투명 슬롯 그림 없음") |
| `measure_3d_height.gd`(3D 투수 화면 키, 720×1280) | PASS · 세트 0.2492h, 릴리스 0.40h → 2.5D 투수 키 0.249h로 맞춤(1차 2.5D가 약 절반 크기) |
| `measure_stage.gd --mode=game` × `opengl3` 3회, `opengl3_es` 1회 | PASS · 무대 CPU 중앙값 2,561 / 2,950 / 2,420 / 2,795µs, p95 4,102 / 4,982 / 4,108 / 5,239µs, 드로콜 48 |
| `measure_stage.gd --mode=pitcher`·`--mode=compare` (`opengl3`) | PASS · 1,160µs·드로콜 36 / 1,660µs·렌더 CPU 6.83ms·드로콜 75 |
| `measure.gd`(캐릭터만) | PASS · 드라이버 413µs(최적화 전 605µs, 다른 실행 264µs), 메시 적용 310~380µs, 부품 22·정점 2,187, 드로콜 12(앙코르와 25), 비디오 메모리 19.8MB(앙코르와 35.9MB) |
| `release_sync.gd --mode=pitcher`·`--mode=game` | PASS · 화면 전환 간격 0.054px(2.0× 카메라)·0.025px, `docs/pb-anim-004-poc/release-sync.jpg` |
| `capture.gd --range` → `ffmpeg` H.264 8개(비교·근접·경기 1×·0.25×, 외형·시그니처 1×) | PASS · `ffprobe` 1440×1280·720×1280·1620×1080, 60fps, 181·289·193프레임. 전달 ZIP에만 포함 |
| `python3 tools/build_anim004_art_guides.py` | PASS · 시트 3장(셀 10·6·8), `part_sheets.json`, 팔레트. 1차: 뼈 선이 셀 밖으로 나감·손 피벗이 팔꿈치에 표시 → 셀 안으로 자르고 손목 피벗으로 수정 |
| `godot --headless --path . --export-pack "Android Debug" <pack.zip>` 후 항목 검사 | PASS · 825개 항목, `prototypes/`·`tools/`·`art_source/`·`tests/`·`docs/` 0개 |
| `git diff d8b50c5 -- scripts/ scenes/ assets/ data/ project.godot export_presets.cfg` | PASS · 변경 없음(versionCode 26) |
| `git diff --check`, `godot --check-only` × `prototypes/anim_004/*.gd`, 수정한 anim_003 스크립트, 새 테스트 | PASS |
| `bash run_all.sh`(`python3 tests/check_project.py`와 `tests/*_test.gd` 전체, `--check-only` 포함) | PASS · `TOTAL pass=61 fail=0`(anim003_poc·anim003_haptics·anim004_pitch 포함) |
| 프로토타입의 Android 실기기 실행·프레임 시간 | NOT RUN · 프로토타입은 APK에서 제외. 통합 빌드에서 측정한다 |
| 최종 투수 GPT 원화 제작·리그 연결 | NOT RUN · 사용자 작업. 원화 승인 뒤 별도 작업 |
| 경기·연습 통합, APK 서명 빌드 | NOT RUN · 이번 범위에서 금지 |
| 사용자 시각 품질 승인 | 대기 · 승인 전 경기 통합 금지 |

## PB-ANIM-004-R1 공통 투수 최종 원화 가공·리그 적용

| 실제 검증 | 결과 |
| --- | --- |
| `python3 tools/build_anim004_final_parts.py` 2회, 출력 해시 비교 | PASS · 아틀라스 2048×768(부품 36개), 두 번 실행 결과 바이트 동일 |
| `python3 tools/check_anim004_final_parts.py --json <check.json>` | PASS · `failures: []`. 안쪽 잔광·반투명 0px, 남색·금색 중앙값 차이 색상 ≤0.6°·명도 ≤0.008, 알파 밖 마스크 0px, 근접 팔 폭 1.108·1.171배(색 차이 1) |
| ↳ 개발 중 실패 | 가장자리 안티에일리어싱을 잔광으로 셈 → 가장자리에서 떨어진 픽셀만 검사하고 도구가 옅은 점도 지우도록 수정 · 머리카락 아래 피부 외곽선 → 머리카락과 함께 판정 · 측면 몸통 어깨 남색 차이 → 남색 통일 · 축구화에 얼룩진 팀 마스크 → 신발 아래 마스크 제거, 양말만 남색 · 골반의 남색 얼룩 → 골반 재질에서 남색 제외 · 글러브 그물 반투명 틈 → 안쪽 채움 · 근접 팔 폭 2.19·1.48배(C2 아래팔 폭을 굽은 팔꿈치에서 측정) → C1 폭 재사용 |
| `python3 tools/build_anim004_pitcher_parts.py`, `python3 tools/build_anim004_art_guides.py` (PoC 리그 경로 변경 후) | PASS · PoC 부품 PNG 동일, `skin.json` 설명·`part_sheets.json` 리그 경로만 바뀜 |
| `godot --headless --path . --script res://tests/anim004_pitch_test.gd` | PASS · `ANIM-004 failures: 0`. 공통: 고정 발·관절 0.000, 1/120초 최대 회전 팔 25.0°·근접 팔 43.0°·다리 26.5°. 사슬 골반 0.986 → 어깨 0.998 → 손 1.048초. PoC 27.6°·27.8°·24.9°, 시그니처 29.0°·50.6°·26.9°. final_a·final_b: 쥔 손/편 손 전환 오류 0, 팔 이음새 간격 0, 손 공 0.0000, 릴리스 0.0132, 반지름 9.50/9.50. 무대 전환 0.0081px, 첫 비행 프레임 0.8px |
| ↳ 개발 중 실패 | 팔로스루 축발이 가는 선(2D 접힘) → 다리 원근 `fore_r` 추가 · 다리 들기에서 무릎이 32~60°/단계로 뒤집힘(발목이 엉덩이 근처 통과) → 들기 발 바깥으로 · 릴리스 뒤 팔이 어깨를 통과 → 감속 경로 수정 · 감속 ease-out에서 손 속도 정체·릴리스 순간 속도 오목 → 선형, 뻗음 앞섬, 감속 키 1.05 · 양수 지연으로 릴리스 키 값에 늦게 도달 → 골반·어깨 앞섬 · 손 공 오프셋 9.9단위(드라이버가 그림 속 공을 모름) → `ball_offset` 설정 · 무대 검사가 숨긴 공 스프라이트 사용 → `drawn_ball_point()` · 시그니처 디딤발 이동 7.24 → 최종 좌표로 옮김 |
| `godot --headless --path . --script res://tests/anim003_poc_test.gd`, `anim003_haptics_test.gd` (최종 수정 뒤 따로 실행) | PASS · `ANIM-003 PoC failures: 0`, `ANIM-003 haptics failures: 0`(앙코르 리그·햅틱 불변) |
| `release_sync.gd --mode=pitcher`·`--mode=game` | PASS · 전환 간격 0.0173px(반지름 14.097/14.098)·0.0086px(6.650/6.650), `docs/pb-anim-004-r1/release-sync.jpg` |
| 얼굴 A/B 머리 회전 0·−15·−30·−45·−60° 시트(작업용 스크립트) | 육안 판정 PASS · −30°에서 얼굴 B 허용. −45°부터 좁아지지만 동작 범위(−34~+10°) 밖. `face-turns-a-b.jpg` |
| ↳ 개발 중 | 머리카락 뼈를 계산하지 않아 머리카락 누락 → 바인드 자세에서 계산 · −90°에서 머리가 사라짐(비틀기 cos) → 시트를 0~−60°로 한정 |
| `measure_stage.gd --mode=game` × `opengl3` 3회, `opengl3_es` 1회 | PASS · 무대 CPU 중앙값 2,178 / 2,073 / 2,121 / 2,314µs, p95 3,657 / 3,202 / 3,275 / 3,705µs, 렌더 CPU 1.36~1.51ms, GPU 7.42~7.98ms(opengl3), 드로콜 52 |
| `measure_stage.gd --mode=pitcher`·`--mode=compare`(2160×1280) | PASS · 1,278µs·드로콜 40 / 2,651µs·렌더 CPU 10.98ms·GPU 13.71ms·드로콜 95 |
| `measure.gd`(캐릭터만) | PASS · 드라이버 432µs, `hand_at` 181µs. final_a: 적용 459µs, `set_skin` 60ms, 부품 31·정점 2,924, 드로콜 15, 21.2MB. final_b: 334µs, 35.4ms, 22·1,870, 14, 21.2MB. final_a + 앙코르 R2: 드로콜 28, 37.3MB |
| `capture.gd --range` → `ffmpeg` H.264 8개(3D·PoC·최종 비교, 최종 근접, 앙코르 + 최종 투수 각 1×·0.25×, 얼굴·글러브·팀 색 교체 1×, 시그니처 1×) | PASS · `ffprobe` h264 60fps, 2160×1280·720×1280·1620×1080·1440×1280, 181·289·193프레임. 프레임 육안 확인. 전달 ZIP에만 포함 |
| `godot --headless --path . --export-pack "Android Debug" <pack.zip>` 후 항목 검사 | PASS · 825개 항목, `prototypes/`·`tools/`·`art_source/`·`tests/`·`docs/` 0개. 1차 FAIL: `art_source/pitcher` `.import` 8개 포함 → `art_source/pitcher/.gdignore` 추가 후 PASS |
| `git diff 06d743d -- scripts/ scenes/ assets/ data/ project.godot export_presets.cfg` | PASS · 변경 없음(versionCode 26) |
| `git diff --check`, `godot --check-only` × 수정한 스크립트 7개(`mesh_rig.gd`, `pitch_driver.gd`, `measure.gd`, `pitch_stage.gd`, `pose_strip.gd`, `release_sync.gd`, `anim004_pitch_test.gd`) | PASS · 1차 `git diff --check`: TEST_PLAN 끝 빈 줄 → 제거 후 PASS |
| `bash run_all.sh`(`python3 tests/check_project.py`와 `tests/*_test.gd` 전체) | PASS · `TOTAL pass=61 fail=0`. 실행 중 `pitch.json`을 고쳐 anim004·anim003 테스트는 마지막 수정 뒤 따로 다시 돌려 PASS |
| 프로토타입의 Android 실기기 실행·프레임 시간 | NOT RUN · 프로토타입은 APK에서 제외. 통합 빌드에서 측정한다 |
| 경기·연습 통합, APK 서명 빌드 | NOT RUN · 이번 범위에서 금지(최종 시각 승인 뒤) |
| 사용자 최종 시각 승인 | 대기 · 승인 전 경기 통합 금지 |

## PB-GAMEPLAY-002-R1 타격 플레이 품질 개선(Build 28)

2026-12-10 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-gameplay-002-r1`, 기준 Build 27 `388784c` + 분석 문서 `1fac3ae`. 비교용 Build 27은 `1fac3ae`를 따로 체크아웃해 같은 명령으로 실행했다. 상세는 `docs/PB-GAMEPLAY-002-R1.md`.

| 실제 검증 | 결과 |
| --- | --- |
| `run_all.sh`(`python3 tests/check_project.py` + `tests/*_test.gd` 64개, 각각 `--check-only`) | PASS · `TOTAL pass=64 fail=0`, check-only 실패 0 |
| ↳ 실행 중 수정한 `presentation_test`(버전 28), `pitch_motion_r1_test`(결과별 히트스톱 추가), `batting_feel_test`(퍼펙트 파울) 단독 재실행 | PASS · 3개 모두 exit 0 |
| `godot --headless --path . --script res://tests/full_body_visibility_test.gd` | PASS · `Full-body visibility: moments=30 failures=0`. 경기장 z를 0으로 되돌린 임시 사본은 FAIL(검사 유효성 확인, 사본 삭제) |
| `godot --headless --path . --script res://tests/batting_feel_test.gd` | PASS · `Batting feel failures: 0` |
| ↳ 개발 중 실패 | 지켜보기 블렌드가 다음 투구에서 시작되지 않음(`_take_seen` 미초기화) → 스윙 재생 분기에서 초기화 · `vibration_level` 키 없는 설정 파일에서 엔진 오류 출력 → `has_section_key` 확인 · 스미어 다각형 삼각분할 오류(`draw_colored_polygon`) → `draw_primitive` 사각형 |
| `tests/build26_save_test.gd` | PASS · `BUILD26_SAVE cards=16 gold=2485 failures=0` |
| 직접 타격 판정 다이제스트 5종(`direct_batting_capture.gd --offsets=...`, 일반·앙코르), Build 27 대 28 | PASS · 같다: `9fb12c1578a5621b`×2, `43a7b733734c8f4e`, `3d91665ad459976d`, `31186dbe2f8b0d43` |
| `match_timing.gd -- --speed=<1\|4> --seeds=11,12,13`, Build 27 대 28 | PASS · 같다: 11 `7:1` 80타석 `1bbc33c45bb047c4`, 12 `5:0` 69타석 `38b05bd41970ea83`, 13 `1:5` 65타석 `73fb08dd2e7a4781`. 평균 1배속 69.6초, 4배속 12.7초 |
| 입력 응답 `pitch_motion_r1_test`(입력 콜백 → 렌더·이펙트 대기열, 270회), 2회씩 | PASS · 중앙값 Build 27 3,493·3,536µs(히트스톱 0), 3,544·3,618µs(45) / Build 28 3,333·3,405µs(0), 3,350·3,307µs(45), 3,342·3,322µs(결과별). 모든 히트스톱에서 결과 동일 |
| 성능 `xvfb-run godot --rendering-driver opengl3 --script res://tests/direct_batting_capture.gd -- --perf --appearances=4 ...`(창 360×640 재정의, 소프트웨어 렌더), 빌드·외형별 4회 | 측정 · 프레임 중앙값 평균 일반 18.70 → 20.45ms, 앙코르 19.22 → 20.77ms. 같은 빌드 안 편차 17.0~25.6ms, 2회차는 Build 28 앙코르가 더 빠름. 드로콜 중앙값 85·최대 123 동일, 프리미티브 5,912~5,932 → 5,934~5,950, 헤드리스 CPU 평균 8.88~8.95 대 8.91~8.94ms, 노드 1,110 → 1,124, 정적 메모리 +0.3MB |
| 전후 이미지 `tests/batting_pose_capture.gd`(같은 시드·같은 각도 10순간), 일반·앙코르·시그니처 투수·헛스윙·지켜보기 | PASS · 결과 같음(인플레이 퍼펙트 아웃, 헛스윙 너무 빠름, 루킹 스트라이크). `docs/pb-gameplay-002-r1/*.jpg` |
| `python3 tools/sync_mesh_assets.py --check` | PASS · `MESH_ASSETS files=67 stale=0 extra=0` |
| `git diff --check` | PASS |
| GitHub Actions 사전 점검: `android-build.yml` 테스트 단계 시간 | PASS · `pitch_motion_r1_test` 6.0초(제한 30초), `presentation_test` 3.5초(30초), `full_body_visibility_test` 2.0초·`batting_feel_test` 1.0초(새로 추가, 제한 60초). YAML 파싱 PASS |
| `git show --format= --check HEAD`(구현 커밋 `f2e80ad`) | PASS |
| `python3 tests/android_artifact.py` → `godot --headless --path . --export-pack "Android Debug" pack.zip` → `assets/` ZIP + `aapt` 대용(저장소 밖, 프리셋 값 출력) → `android_artifact.py --apk ... --aapt ...` | PASS · `Verified 0.0.25-dev (28), f2e80ad…, 61 art resources, 22 character settings, 171 character images, 26 mesh rig images, 20 character scripts`, 895개 항목, `prototypes/`·`tools/`·`art_source/`·`tests/`·`docs/` 0개 |
| ↳ 내보내기 뒤 | Godot가 추적 중인 메시 `.import` 26개 끝에 빈 줄을 다시 붙임 → `git checkout -- assets/characters/mesh`로 되돌림(커밋에는 포함되지 않음) |
| 영상 `xvfb-run -s "-screen 0 1280x1440x24" godot --rendering-driver opengl3 --fixed-fps 30\|120 --write-movie ... --script res://tests/direct_batting_capture.gd -- --seek-home-run [--frame-usec=8333]`, 일반·앙코르 × 1배속·0.25배속 × Build 27·28, `ffmpeg` 좌우 비교 + 투수 확대 | PASS · 720×1280(녹화 동안만 저장소 밖 임시 `override.cfg`로 창 재정의, 녹화 뒤 삭제). 녹화 다이제스트 두 빌드 같음: 1배속 `31186dbe2f8b0d43`, 0.25배속 `d80769960a1ef4d9`. H.264 1080×960(투수 1080×540) 25초·53초. 전달 ZIP에만 포함 |
| 실기기 진동 단계 체감·진폭 제어 지원, 실기기 프레임 시간·발열, 터치 입력 지연 체감 | NOT RUN · Android 실기기 필요 |
| Android SDK 내보내기·고정 서명·인증서 지문, 업데이트 설치 | NOT RUN · GitHub Actions·실기기에서만 확인 가능 |

## PB-ANIM-005-POC 야구 동작 자연스러움·애니메이션 기술 비교(독립 프로토타입)

2026-12-10 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-anim-005-poc`, 기준 Build 28 `cdace8b`. 상세는 `docs/PB-ANIM-005-POC.md`.

| 실제 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --script res://prototypes/anim_005/joint_metrics.gd -- --variant=<a0\|a\|b\|d\|e> --role=<batter\|pitcher> --csv=... --json=...` 10조합 | 측정 · 타자 A0 늘어남 1.184/1.40, 손목 86.3/88.9°, 그립 주먹 60° 초과 550/875ms, 뒤집힘 0/1. B 늘어남 1.0/1.036, 손목 50°, 그립 58/71ms, 뒤집힘 0/0. 투수 A0 뒤집힘 3, 손목 179.5°, 늘어남 1.25. B 뒤집힘 0, 손목 46.6°, 늘어남 1.036. D 투영 굽힘 타자 177.9°·투수 179.6°, 뒤집힘 5·2 |
| ↳ 개발 중 실패 | ① 화면 고정 극 방식에서 빠른 팔 회전 중 팔꿈치가 3~4프레임 만에 뒤집힘(95~103°/프레임) → 연속 스위블 채널. ② 손목 ±180° 감김으로 스위블 탐색이 볼록하지 않음 → 극 기준 연속 오차와 HOPELESS 감쇠. ③ 프레임별 탐색에서 튐 → 클립 베이크 + 가우시안. ④ 투수 `_bake`에서 `pose["swivel"]` 누락(SCRIPT ERROR) → 설정 추가. ⑤ 핸드 브레이크에서 팔꿈치 88 → 5°가 13ms(2관절 IK 특이점) → 소프트 IK. ⑥ `swivel_keys.gd` 타입 추론 파스 오류 → 형 명시 |
| `xvfb-run ... --script res://prototypes/anim_005/compare_stage.gd -- --times=... --skeleton=1` 키 포즈 시트(타자·투수 × 5방식) | PASS · `docs/pb-anim-005-poc/keypose_batter.jpg`, `keypose_pitcher.jpg`. 육안 확인: A0 빨강(한계 초과) 다수, B·E 없음, D 투영 접힘 |
| `joint_closeup.gd`(일반·앙코르 × 메시·강체 × 0/45/90/120/145°) | PASS · `elbow_mesh_vs_rigid.jpg`. 메시는 90°에서 홈, 120~145°에서 팔뚝 쐐기 눌림. 강체 조각은 폭 유지 |
| ↳ 개발 중 | E 1차: 관절 캡이 커서 무릎 보호대처럼 보임, 발목 겹침 띠의 외곽선이 삐져나옴 → 캡 크기 0.78~0.84, 겹침 기준 0.3 → 0.42, 발목은 정강이와 부드러운 가중치 유지 |
| `godot --headless --path . --script res://prototypes/anim_005/perf.gd -- --rounds=3` | 측정 · 계산 + 적용/프레임: 타자 A0 535 + 197µs, B 728 + 196µs, E 733 + 209µs. 투수 A0 246 + 305µs, B 286 + 308µs. 베이크 준비 120~148ms(1회). E 정점 +51/+54 |
| `compare_stage.gd --from --to --fps=60 --speed=<1\|0.25>` → `ffmpeg` H.264 6개 | PASS · `ffprobe` h264 60fps, 1200×460·1200×400·900×510·900×470. 1배속 6.65·4.85초(3회 반복), 0.25배속 3.0·2.4초. 프레임 육안 확인. 전달 ZIP에만 포함 |
| `PIL` 각도 곡선 `angle_curves.png`(색 검증 `validate_palette.js "#257de0,#f47230"`) | PASS · CVD ΔE 26.6, 대비 WARN(주황 2.88:1) → 범례 + 점선/실선 이중 부호화 |
| `godot --check-only` × `prototypes/anim_005/*.gd` 15개, `swing_b.json`·`pitch_b.json` 파싱 | PASS |
| `git diff cdace8b -- scripts scenes assets data project.godot export_presets.cfg tests` | PASS · 변경 없음(게임 미통합) |
| `git diff --check` | PASS |
| `run_all.sh`(`python3 tests/check_project.py` + `tests/*_test.gd` 64개, 각각 `--check-only`, 작업용 스크립트) | PASS · `TOTAL pass=65 fail=0`, check-only 실패 0 |
| `godot --headless --path . --export-pack "Android Debug" <pack.zip>` 후 항목 검사 | PASS · 895개 항목, `prototypes/`·`tools/`·`art_source/`·`tests/`·`docs/` 0개. 내보내기 뒤 Godot가 고친 메시 `.import`는 `git checkout -- assets/characters/mesh`로 되돌림 |
| 실기기 1배속 체감(자연스러움·역동성·무게감) | NOT RUN · Android 실기기와 사용자 육안 검수 필요 |
| 게임 통합(드라이버 이식, 키 교체, 판정 다이제스트·자동 경기 시드 회귀) | NOT RUN · 이번 범위에서 금지(승인 뒤 단계) |
| C 방식(키 포즈 스프라이트) 프로토타입 | NOT RUN · 신규 원화 필요(범위 밖). 문서 비교만 |

## PB-ANIM-005-R1 자연스러운 야구 애니메이션 실전 통합(Build 29)

2026-12-10 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-anim-005-r1`, 기준 `387dba3`(Build 28 `cdace8b` + PoC 프로토타입). 비교 대상 Build 28은 `cdace8b` 분리 작업 트리. 상세는 `docs/PB-ANIM-005-R1.md`.

| 실제 검증 | 결과 |
| --- | --- |
| `run_all.sh`(`python3 tests/check_project.py` + `tests/*_test.gd` 65개, 각각 `--check-only` 뒤 실행, 작업용 스크립트) | PASS · `TOTAL pass=66 fail=0`, check-only 실패 0. 새 `arm_solver_test`: `ARM_SOLVER_TEST failures=0` |
| `arm_solver_test` 검사 내용 | 미리 굽기 최신 여부, 게임 모션 3개 `constrained`, 이벤트 시각(임팩트 1.165·릴리스 1.02·하이킥 1.18초) 불변, 1/120초 간격 전 구간 늘어남 ≤1.045·팔꿈치 ≤145°·손목 ≤50°(글러브 손 제외)·팔꿈치 튐 ≤30°, 주먹–그립 <6, 뒷발 앞꿈치·착지 앞발·투수 착지발 미끄러짐 <0.5, 릴리스 순간 공 위치 = `release_point`, 조준 배트 +25°에서 두 손 그립 유지, 실행 중 탐색 없이 미리 굽은 값 사용 |
| `godot --headless --path . --script res://tools/bake_arm_swivels.gd -- --check` | PASS · OK 3개, 최대 차이 0.0000 |
| `python3 tools/sync_mesh_assets.py --check` | PASS · `files=64 stale=0 extra=0` |
| `digests.sh`(직접 타격 `direct_batting_capture.gd` 다이제스트 5종 + `match_timing.gd --speed=1\|4 --seeds=11,12,13`), Build 28 기준 파일과 비교 | PASS · 일치. `9fb12c1578a5621b`(일반·앙코르), `43a7b733734c8f4e`, `3d91665ad459976d`, `31186dbe2f8b0d43`, 자동 경기 `1bbc33c45bb047c4`·`38b05bd41970ea83`·`73fb08dd2e7a4781`(1·4배속). 차이는 벽시계 경과 시간 12.3 → 12.4초 한 줄뿐 |
| 같은 명령 + `--pitcher=signature-frost-ace`(하이킥 투수) | PASS · `9fb12c1578a5621b`(Build 28과 Build 29 같음) |
| 실전 관절 추적 `direct_batting_capture.gd -- --appearances=6 --offsets=-0.12,0,take,0.04,-0.03,0.09,0.01 [--player-skin=test-cinder-01:encore \| --pitcher=signature-frost-ace] --trace=<csv>` 두 트리, `trace_stats.py`(작업용) | 측정 · 타자 손목 최대 89.9/177.8° → 50.0/66.2°(앙코르 60° 초과 33ms 1프레임), 팔꿈치 152 → 119.4°, 늘어남 1.40 → 1.041, 팔꿈치 튐 110.5 → 54.8°, 착지 앞발 미끄러짐 2.3/3.0 → 0.52/0.45. 투수 던지는 손 손목 175.3 → 43.6°, 늘어남 1.25 → 1.00(하이킥 1.005), 팔꿈치 170.4 → 145.0°. 표는 상세 문서 3절 |
| ↳ 측정 도구 보정 | 1차 통계가 의도된 임팩트 점프·헛스윙 혼합·복귀 역재생까지 세어 튐·뜸을 부풀림 → 클립이 앞으로 진행하는 프레임만 사용(0 ≤ Δclip ≤ 0.05, 뜸은 Δclip > 0.01) |
| 클립 순차 가속(120Hz, `seq.gd` 작업용, 두 트리) | 측정 · 골반 → 몸통 → 배트 최고 속도: Build 28 1.096 / 1.096 / 1.154초, Build 29 1.071 / 1.129 / 1.154초 |
| 성능 `direct_batting_capture.gd -- --perf --appearances=4 ...` 헤드리스 + `xvfb-run ... --rendering-driver opengl3 --resolution 360x640`, 빌드·외형별 3회 교대 | 측정 · 헤드리스 중앙값 6.90ms 동일. opengl3 소프트웨어 렌더 중앙값 평균 일반 8.85 → 9.28ms, 앙코르 8.90 → 9.59ms(같은 빌드 편차 8.57~9.81ms). p95 12.00 → 12.56·12.94 → 13.62ms. 노드·텍스처 메모리 같음, 정적 +0.3MB |
| 드라이버 계산 벤치(`bench.gd` 작업용, 3,000회 × 2) | 측정 · 타자 solve + reaim 69~82 → 133~146µs, 공통 투수 97~98 → 115~123µs, 하이킥 97~103 → 112~129µs, 드라이버 생성 1.3~1.6 → 2.2ms |
| 입력 반응 | PASS · 다이제스트의 `open_frames`(입력 가능 프레임) 같음, `pitch_motion_r1_test`·`direct_batter_test`·`batting_feel_test` PASS |
| 저장·진동 설정 호환 | PASS · `build26_save_test`, `save_compat_test`, `profile_store_test`, `league_persistence_test`, `anim003_haptics_test`, `batting_feel_test`, `presentation_test`(진동 단계 저장·반영, Build 29 표시) |
| `godot --headless --path . --import` 뒤 `git status` | 확인 · 추적 중인 메시 `.import` 26개 끝에 빈 줄이 붙음(Godot 4.7 형식) → 이 형식으로 커밋, `.gitattributes` `*.import whitespace=-blank-at-eof` 추가. 이후 `git diff --check` PASS, 내보내기 뒤 추가 변경 없음 |
| `python3 tests/android_artifact.py` → `godot --headless --path . --export-pack "Android Debug" pack.zip` → `assets/` ZIP + `aapt` 대용(저장소 밖, 프리셋 값 출력) → `android_artifact.py --apk ... --aapt ...`(커밋 전, HEAD `387dba3`) | PASS · `Verified 0.0.26-dev (29), 387dba3…, 61 art resources, 22 character settings, 171 character images, 26 mesh rig images, 21 character scripts`. 897개 항목, `prototypes/`·`tools/`·`tests/`·`docs/`·`art_source/` 0개. 생성된 빌드 정보 파일은 추적 대상이 아님(`.gitignore`) |
| 영상 `xvfb-run -s "-screen 0 1280x1440x24" godot --rendering-driver opengl3 --fixed-fps 30\|120 --write-movie ... --script res://tests/direct_batting_capture.gd -- ... [--frame-usec=8333]` 9종 × 두 빌드, `ffmpeg` 좌우 비교 | PASS · 영상 9개, H.264 1080×960 30fps(1배속 9~31초, 0.25배속 16.5~16.9초). 녹화 다이제스트 두 빌드 같음(`838dbbbf8284b6be`, `8182afd06b15c48a`, `50827cccf7626672`, `f29ca02a492f671b`, `6aaa93617cc5a6e3`). 창 재정의 `override.cfg`는 녹화 뒤 삭제. 전달 ZIP에만 포함 |
| 정지 이미지 `tests/batting_pose_capture.gd -- --out=... [--encore] [--pitcher=signature-frost-ace]` 두 트리 | PASS · `docs/pb-anim-005-r1/` 5장. 육안: 앙코르 주먹–팔뚝 연결, 타자·투수 팔 늘어남 없음. 앙코르 복귀 순간 머리 슬롯 교차 페이드 겹침(기존 동작, Build 28 영상에도 있음) |
| `git diff --check` | PASS |
| `git show --format= --check HEAD`(구현 커밋 `726425b`) | PASS · `.import` 26개의 Godot 형식 빈 줄 포함, 오류 없음 |
| 커밋 뒤 Android 팩 검사(같은 절차, HEAD `726425b`) | PASS · `Verified 0.0.26-dev (29), 726425b…, 61 art resources, 22 character settings, 171 character images, 26 mesh rig images, 21 character scripts`, 897개 항목, 제외 폴더 0개. 내보내기 뒤 `git status` 추적 파일 변경 없음(`.import` EOF 재발 없음) |
| 실기기 1배속 체감(역동성·관절·배트 속도), 진동 세기·히트스톱 동기 체감, 프레임 시간·발열·입력 지연 | NOT RUN · Android 실기기 필요 |
| Android SDK 서명 APK 빌드·설치·업데이트 설치(versionCode 29) | NOT RUN · GitHub Actions·실기기에서만 확인 가능 |

## PB-ANIM-006-POC 자세 기반 팔·손 애니메이션 기술 검증(독립 프로토타입)

2026-12-10 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-anim-006-poc`, 기준 Build 29 `6cc60cd`. 상세는 `docs/PB-ANIM-006-POC.md`.

| 실제 검증 | 결과 |
| --- | --- |
| Build 29 정지 이미지 `xvfb-run -a -s "-screen 0 1280x1440x24" godot --path . --rendering-driver opengl3 --script res://tests/batting_pose_capture.gd -- --out=... [--encore] [--pitcher=signature-frost-ace]` | PASS · 3종 모두 `result=ball_in_play/perfect/out`. `b29_analysis.jpg` 작성. 육안: 임팩트 때 배트가 가슴에서 나오고 손이 원 1개로 보임. 어깨→손 화면 길이 25유닛(참조 원화 약 100) |
| `xvfb-run ... --script res://prototypes/anim_006/approach_stage.gd -- --mode=dump` | PASS · `keys_batter.json` 8키 |
| `python3 prototypes/anim_006/make_pose_art.py` | PASS · `ANIM006_ART keys=8 files=26`(`art/` 약 492KB, 임시 원화 25장 + `meta.json`) |
| `approach_stage.gd -- --mode=stills --variant=a\|b\|c\|d --pvariant=a\|c\|d [--guides] [--pitcher_stills]` | PASS · 모든 실행 `ANIM006_STAGE ... result=ball_in_play/perfect`. `abcd_keys.jpg`, `joint_guide.jpg`, `pitcher_acd.jpg`, `pose_art_sheet.jpg` 작성 |
| `approach_stage.gd -- --mode=video --fps=30 --speed=1\|0.25` × (a/a, b/a, c/c, d/d) → `compose.py`(작업용) → `ffmpeg` H.264 6개 | PASS · `ffprobe` h264 30fps. 타자 1440×604, 전체 1440×704, 투수 960×544. 1배속 115프레임(3.83초), 0.25배속 459프레임(15.3초). 프레임 육안 확인. 전달 ZIP에만 포함 |
| ↳ 개발 중 실패 | ① `dump`·`variant` 타입 추론 파스 오류 → 형 명시. ② 경기장 자체 `_process`가 리그 자세를 다시 적용해 스크린샷에서 덮어쓰기 → 우선순위 100000 훅 노드 + 캡처 대기 중 일시정지. ③ 투수 스프라이트를 타자 사전에 넣어 "Unable to iterate on object of type 'Object'" → `_psprites` 분리. ④ `make_pitcher_arm` NameError(메인 가드 뒤 정의) → 가드를 파일 끝으로. ⑤ C 팔 끝–장갑 틈 최대 44유닛 → 호 보간, 이웃 키 팔 선택(히스테리시스 5%), recoil 키, 늘임 12 → 15%. ⑥ D 타자 과대 → `units_per_px` 1.33 → 1.1 |
| 관절 이동량 `jumps.py`(작업용, `frames.json`의 `points`, 입력 −0.4~+0.6초) | 측정 · 1배속 위/아래 주먹 A 86.9/98.3, B 184.5/160.1, C 75.4/49.7. 팔꿈치 R/L A 54.4/60.9, B 100.5/75.0, C 46.1/48.5. 스위트 스폿 A·C 407.4, B 446.9. 교체(키/팔) B 5/10, C 5/11. 0.25배속 주먹 A 78.7/96.3, B 183.8/159.4, C 72.0/48.5 |
| C 팔 끝–장갑 커프 틈(`fit_gap`) | 측정 · 최대 1배속 8.1, 0.25배속 11.3유닛(장갑 반지름 15). 2유닛 초과 1배속 11/115, 0.25배속 38/459 프레임. 임팩트~피니시 ≤1.7, 스윙 전 ≤7.5, 피니시→복귀 ≤11.3 |
| 픽셀 차이 지표 `metrics.py`(작업용) | 측정했으나 사용 안 함 · 카메라 이동과 타격 섬광이 값을 지배해 방식 비교에 의미 없음 |
| `godot --headless --path . --check-only --script res://prototypes/anim_006/approach_stage.gd`, `python3 -m py_compile prototypes/anim_006/make_pose_art.py`, `pose_art.json`·`keys_batter.json`·`art/meta.json` 파싱 | PASS |
| `git diff --stat 6cc60cd -- scripts scenes assets data project.godot export_presets.cfg tests` | PASS · 변경 없음(게임·Build 29 미변경) |
| `run_all.sh`(`python3 tests/check_project.py` + `tests/*_test.gd` 65개, 각각 `--check-only` 뒤 실행, 작업용 스크립트) | PASS · `TOTAL pass=66 fail=0`, check-only 실패 0 |
| `godot --headless --path . --export-pack "Android Debug" <pack.zip>`(작업 트리) | PASS · `prototypes/`·`tools/`·`art_source/`·`tests/`·`docs/` 0개. 전체 1027개 항목 중 Git 밖 로컬 전달 폴더(`PB-ANIM-005-R1_delivery/` 118개, `PB-INTEGRATION-007-FINAL_delivery/` 1개)의 `.import`가 섞임 → 커밋 뒤 깨끗한 작업 트리에서 다시 검사(아래 행). 내보내기 뒤 추적 파일 변경 없음 |
| 커밋 뒤 깨끗한 작업 트리(`git worktree add --detach <dir> 9bd0107`)에서 `godot --headless --path . --import` → `--export-pack "Android Debug"` | PASS · 894개 항목, `prototypes/`·`tools/`·`art_source/`·`tests/`·`docs/`·전달 폴더 0개, 이번 임시 원화·문서 이미지 0개. 작업 트리 추적 파일 변경 없음. 빌드 정보 파일 생성(`tests/android_artifact.py`)은 이번에 실행하지 않음(Build 29 897개와의 차이는 이 생성 파일) |
| `git diff --check` | PASS |
| 실기기 1배속 체감(실루엣 자연스러움, 교체 깜박임) | NOT RUN · Android 실기기와 사용자 육안 검수 필요 |
| 최종 원화 품질 | NOT RUN · 이번 팔·장갑은 절차 생성 임시 원화(신규 원화 대량 제작은 범위 밖) |
| 게임 통합, 판정 다이제스트·자동 경기 시드 회귀 | NOT RUN · 이번 범위에서 금지. 게임 코드 미변경으로 대신 확인 |
| 실기기 성능(그림 교체 비용, 텍스처 메모리) | NOT RUN · 프로토타입은 데스크톱 소프트웨어 렌더에서만 실행 |

## PB-ANIM-006-R1 일반 타자 독립 스테이지

2026-12-10 · Godot 4.7.2.stable.official.ed1daf0bf, Linux x86_64, Mesa llvmpipe. Build 29 기준 `6cc60cd`, 복원한 POC `f60a92b`.

| 검증 | 실제 결과 |
| --- | --- |
| ZIP 검사, 내부·외부 SHA-256 대조, `git bundle verify`, 선행 커밋 대조, fast-forward | PASS · POC 최종 커밋 복원 |
| `python3 prototypes/anim_006/premium/build_art.py`, `godot --headless --path . --script res://prototypes/anim_006/approach_stage.gd --check-only`, `python3 tests/check_project.py` | PASS |
| 동일 투수, 시드 7, 동일 입력으로 A와 C 1배속 비교. 재현 명령은 [PB-ANIM-006-R1.md](PB-ANIM-006-R1.md) | PASS · 720×1280 기준 각 115프레임, 30fps. 두 결과 모두 `ball_in_play/perfect/out`. 임팩트 프레임 37에서 배트 접촉점 차이 0.000 리그 유닛 |
| 임팩트 및 양손 확대 프레임 | 두 장갑이 배트 하나에 연결됨. 임팩트 커프 기준점 오차 0.000유닛. 전체 표본 중 11/115프레임에서 2유닛 초과, 최대 8.142유닛 |
| 독립 스테이지 타자 레이어 적용 CPU 시간 | 중앙값 231µs, p95 519µs. 단일 적용 호출 115회. 경기장 렌더, GPU, PNG 저장 시간은 측정 범위 밖 |
| `godot --headless --disable-render-loop --fixed-fps 240 --max-fps 0 --path . --script res://tests/<name>.gd` | PASS · `batting_test`, `batting_feel_test`, `live_batting_motion_test`, `arm_solver_test`, `anim003_haptics_test`, `auto_match_test`, `save_compat_test`. 자동 경기 100경기 56승·43패·1무로 기준 실행과 일치 |
| `git diff --check`, Build 29 대비 `scripts/ scenes/ assets/ data/ tests/ project.godot export_presets.cfg` 비교 | PASS · 해당 경로 차이 없음 |
| 최종 아트·모션 승인, Android 실기기 FPS·터치 반응·업데이트 보존 및 Build 30 통합 | NOT RUN · 독립 스테이지 검수 단계 |

## PB-ANIM-006-R2 일반 타자 핵심 자세 원화 규격·구조 개선안

2026-12-10 · Linux x86_64, Godot 4.7.2. 로컬 브랜치 `claude/pb-anim-006-r2`, 기준 R1 `ac38c30`. 상세는 `docs/PB-ANIM-006-R2.md`.

| 실제 검증 | 결과 |
| --- | --- |
| `sha256sum -c PB-ANIM-006-R1.bundle.sha256`, `git bundle verify`, `git fetch <bundle> pb-anim-006-r1` | PASS · `ac38c30`, 선행 `6cc60cd`, POC `f60a92b` 포함 |
| `xvfb-run -a -s "-screen 0 1280x1440x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy --script res://prototypes/anim_006/approach_stage.gd -- --out=<dir> --mode=stills --variant=c --premium --pvariant=a` | PASS · `result=ball_in_play/perfect`, 7장. `design_vs_r1.jpg` 작성 |
| 승인 디자인 대비 비율(수동 측정) | 측정 · 머리/몸통/하체 승인 0.37/0.20/0.43, R1 0.34/0.28/0.38. 허벅지 폭/헬멧 폭 0.46 대 0.27. 오차 ±5% |
| `python3 prototypes/anim_006/r2/make_guides.py docs/pb-anim-006-r2` | PASS · `R2_GUIDES poses=3`, 1024×1536 3장과 `guide_anchors.json`. 육안 확인 |
| `git diff --stat ac38c30 -- scripts scenes assets data project.godot export_presets.cfg tests` | PASS · 변경 없음 |
| `git diff --check` | PASS |
| 전체 회귀 `run_all.sh` | NOT RUN · 게임 코드·데이터 변경 없음. 작업 지시(반복 검증 최소화)에 따름 |
| 영상 녹화 | NOT RUN · 원화 적용 전이라 새 영상 없음 |
| 신규 원화 적용, 실기기 1배속 체감, Build 30 통합 | NOT RUN · 개발 총괄 확인 뒤 진행(범위 밖) |

## PB-ANIM-006-R2 첨부 원화 검수

- PASS · 두 ZIP 검사, SHA-256 대조, `git bundle verify` 및 `8cf1b88` 복원. Godot 4.7.2 Linux에서 스테이지 파싱과 프로젝트 검사 실행.
- PASS · 기존 타격·타격감·라이브 모션·팔 솔버·진동·자동 경기·저장 호환성 headless 테스트 7개. 자동 경기 100경기 56승·43패·1무.
- PASS · R1·R2 각 115프레임 30fps/1배속 비교. 동일 투구·입력·결과(`ball_in_play/perfect/out`). 수동 원화 기준점에서 임팩트 그립 보정 전 191.01px, 보정 후 0.00px. 화면에 그린 배트 접촉점과 기존 리그 기준점의 오차 0.003 리그 유닛. 준비 그립은 원화 위치를 유지해 가이드와 164.27px 차이.
- PASS · `git diff --check`와 Build 29 대비 경기·저장 코드, 에셋, 테스트, Android export preset 변경 없음 확인. 정상 속도 비교 영상과 PNG 캡처.
- NOT RUN · Android 실기기 FPS 및 풀 스윙 모션 검수. 피니시와 중간 원화가 필요하며 Build 30은 승인 대기다.

## PB-ANIM-006-R3 / PB-GAMEPLAY-003

- PASS · 첨부 ZIP, R2 번들 SHA-256 및 `git bundle verify`. R2 `fecfeb4` 보존. Godot 4.7.2 Linux에서 프로젝트 검사와 메인 스크립트 파싱을 확인했다.
- PASS · 본판 `tests/*_test.gd` 기존 65개와 신규 1개, `balance_report.gd`, `tactics_report.gd`, `match_intervention_report.gd`를 실행했다. 각각 임시 사용자 경로에서 `godot --headless --disable-render-loop --fixed-fps 240 --max-fps 0 --path . --script res://tests/<파일>` 사용. 69개 통과, 실패 0.
- PASS · 독립 스테이지 정상 속도와 0.25배속 비교. R2/R3 결과 `ball_in_play/perfect/out` 일치. 준비·임팩트·피니시 그립 기준점 오차 0.000/0.000/0.004px, 임팩트 배럴 오차 0.003 리그 유닛. 관측한 저해상도 중간 자세의 실루엣 전환은 최종 아트 검수 대상으로 둔다.
- PASS · PB-GAMEPLAY-003 고정 입력 전후 기록. 투구 4종(140/124/132/121km/h)과 땅볼·라인드라이브·뜬공·홈런의 구속과 결정 결과 일치. 신규 테스트에서 투구 단조 진행, 타구 바운드 및 늦은 타격 접점 일치를 검증했다.
- NOT RUN · Android 실기기 FPS·진동·최종 애니메이션 품질. Build 30 통합은 별도 승인 대상.

## PB-INTEGRATION-010 · Build 30

- Godot 4.7.2 Linux에서 전체 스크립트 70개 실행. 일반 타자 6자세·단일 배트·중앙 및 외곽 접촉점, 시그니처 6명 표시 분기, 구종별 궤적, 저장 호환성을 검증했다.
- 30개의 기존 리그 전신 표시 순간과 신규 합본 10개 표시 순간을 함께 검사했다. 설정의 개발 버전 확인은 현재 프로젝트와 Android 프리셋 값을 기준으로 한다. 고정 프레임 병렬 실행에서 리그 진행 바 장식 폴리곤 경고가 발생해 표준 headless 명령으로 해당 테스트를 재실행했다.
- Android 검사 대상에 캐릭터 PNG 6장, 기준점 JSON 2개, 궤적 설정과 컴파일된 표시 스크립트를 포함한다. Build 29의 패키지, ARM64, 서명 설정과 워크플로 서명 블록이 동일하다.
- GitHub Actions 실행 및 동일 인증서의 실기기 업데이트 검수는 별도 승인으로 진행한다. 로컬 실행 및 Android 내보내기 로그는 검수 자료에 포함한다.

## PB-GAMEPLAY-004

- Godot 4.7.2 Linux. 기존 테스트 67개, 신규 표시 테스트 1개, 통계 보고서 3개를 실행했다. 프로젝트 검사, 부팅 및 신규 테스트 재실행은 통과했다.
- 신규 테스트는 투수 4명의 원화 릴리스, 카메라 추적과 복귀, 결과별 효과음, 실제 무한 타격 연습의 3연속 타석, R3 원화 전환 6곳을 점검한다. 120Hz 표본에서 헬멧 기준점의 전환 프레임 간 최대 이동량은 360×640 기준 5.713px였다.
- Build 30과 같은 시드·입력의 투구 4개 및 타구 4개를 정상 속도로 녹화했다. 구속·판정·타석 결과가 전후 일치했다. 영상의 기본 음성 트랙은 변경 후이며 추가 트랙으로 Build 30 소리를 들을 수 있다.
- Android 성능과 실기기 체감은 별도 검수 항목이다. Build 31 통합과 APK 빌드는 별도 승인 대상이다.

## PB-UI-004 · 메인 로비 디자인 및 UX 개선

2026-12-13 UTC · Claude Code 원격 컨테이너(Linux), Godot 4.7.2.stable.official.ed1daf0bf, Mesa llvmpipe(OpenGL 4.5)와 Xvfb. 기준 `3a72bc6`.

| 실제 명령 | 결과 |
| --- | --- |
| `godot --headless --path . --import` | PASS · 이 컨테이너의 가져오기 캐시에 Build 30 `assets/characters/batter_review/*.png`가 없어 첫 회귀에서 `batter_review_test`가 텍스처 null로 멈췄다. 같은 오류가 `3a72bc6` 원본 작업 트리에서도 재현되어 환경 문제로 확인했다. 가져오기 후 통과했다. 추적 파일 변경 없음 |
| `python3 tests/check_project.py` 및 `tests/*_test.gd` 68개 각각 `godot --headless --path . --check-only --script res://tests/<파일>` 후 `xvfb-run -a -s "-screen 0 1280x1440x24" godot --headless --path . --script res://tests/<파일>` (타임아웃 600초) | PASS · `TOTAL pass=69 fail=0`. 파싱 실패 0, 로그의 `SCRIPT ERROR` 0. 신규 `lobby_layout_test.gd`, 기존 `presentation_test`, `lobby_navigation_test`, `smoke_test`, `save_compat_test` 포함 |
| `godot --headless --path . --script res://tests/lobby_layout_test.gd` | PASS · 720×1280, 360×800, 320×568, 412×915, 540×720, 393×852, 360×640에서 경로 버튼 17개 화면 안·56×56 이상·글자 잘림 없음, 스크롤 불필요, 타자가 스테이지 안에서 헤더·경기 버튼과 겹치지 않음. 대기 자세 변화·범위 확인, 숨김 시 정지와 재개 확인. 음성 확인: `TILE_HEIGHT`를 100으로 낮추면 "Label clipped" 실패를 출력함(확인 후 140으로 복구) |
| `xvfb-run -a -s "-screen 0 1440x2560x24" godot --path . --rendering-driver opengl3 --script res://tests/lobby_capture.gd -- --capture-dir=<경로> --prefix=before|after` | PASS · 기준 커밋과 변경 후 각 5개 창 크기와 보상 상태 캡처. `docs/pb-ui-004/compare_720x1280.jpg`, `compare_resolutions.jpg`로 합성 |
| 임시 `override.cfg`(창 720×1280, 커밋하지 않음) + `godot --path . --rendering-driver opengl3 --fixed-fps 30 --write-movie tour.avi --script res://tests/lobby_tour_capture.gd`, `ffmpeg -c:v libx264 -crf 22` | PASS · `PB-UI-004_lobby_run.mp4` 720×1280, 30fps, 22.1초. 실제 메인 씬에서 탭 입력으로 영입·선수 보관함·리그·선수단에 들어갔다가 "‹" 버튼으로 복귀 |
| `git diff --check`, `git diff --stat 3a72bc6 -- scripts/domain scripts/services scripts/infrastructure scripts/ui/main.gd scripts/ui/lobby_action.gd scripts/ui/lobby_tokens.gd scripts/ui/match scripts/ui/characters scenes/batting scenes/match data/config data/players data/characters data/audio project.godot export_presets.cfg .github` | PASS · 공백 오류 없음. 경기 엔진·타격·투구·저장·경제·빌드 설정 변경 없음 |
| Android APK 설치, 실기기 터치, 노치·안전 영역, 실기기 FPS | NOT RUN · Build 31 통합 승인 후 진행 |
| CI 워크플로에 `lobby_layout_test.gd` 등록 | NOT RUN · PB-GAMEPLAY-004와의 충돌을 피하려고 워크플로 파일은 수정하지 않음. Build 31 통합 때 추가 권장 |

## PB-INTEGRATION-011 · Build 31

- PASS · UI 원본 ZIP과 증분 번들의 SHA-256, 공통 부모 `3a72bc6`, 원본 브랜치 HEAD 및 병합 충돌 해소를 확인했다.
- PASS · Godot 4.7.2 Linux 프로젝트 import·시작·파싱, 신규 로비 7개 화면 비율, 타구 카메라 및 연속 연습, 직접 경기의 판정 접점, 일반 타자와 시그니처 6명 분기를 로컬 테스트에서 확인했다. 회귀 실행 결과를 검수 ZIP에 첨부한다.
- PASS · 워크플로 YAML을 읽어 로비 배치 및 경기 검증 등록, 기존 SDK·내보내기·고정 서명·업로드 단계 보존을 확인했다.
- Android 패키지 매니페스트와 리소스 검증 결과는 검수 ZIP의 `Android-verify.txt`에 기록한다. GitHub Actions 고정 서명 APK 실행과 실기기 업데이트는 별도 검수 대상이다.

## PB-CAREER-001 · 선수 커리어 초기 체험

2026-12-13 UTC · Linux, Godot 4.7.2.stable.official.ed1daf0bf · 기준 Build 31 `59873bc`.

| 실제 명령 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `git diff --check`, `godot --headless --path . --quit-after 3` | PASS · 기존 필수 파일·JSON, 공백 검사, 메인 씬 기동 |
| `godot --headless --disable-render-loop --fixed-fps 240 --max-fps 0 --path . --script res://tests/<파일>` | 총 73개. 첫 회귀에서 감독 모드 복귀 시 숨은 부모 화면을 복원하지 않아 `save_compat_test.gd` 실패. 복귀 경로를 수정한 뒤 `save_compat_test`, `lobby_layout_test`, `lobby_navigation_test`, `smoke_test`, `career_test` 재실행 PASS. 나머지 기존 검사 PASS |
| `godot --headless --disable-render-loop --fixed-fps 240 --path . --script res://tests/career_test.gd` | PASS · 오프닝 재연·스킵, 입력·포지션 검사, 훈련·휴식, 훈련/경기 저장 실패 주입 및 중복 방지, 이전 체크포인트 복구·미래 규격 보호, 실제 야수·투수 출전 기록, 감독 프로필 불변 |
| `godot --path . --rendering-method gl_compatibility --fixed-fps 30 --resolution 360x640 --write-movie <파일>.avi --script res://tests/career_capture.gd`, 같은 데이터 경로로 새 프로세스 `-- --resume` | PASS · Xorg/Mesa llvmpipe의 실제 로비·커리어·경기 화면을 촬영하고 앱 재실행 후 결과 재로드 확인. MP4 디코딩 검증 |
| Android APK·실기기 확인 및 통합 | NOT RUN · 별도 승인 범위 |

## PB-CAREER-002 · 직접 타격 및 반복 육성

2026-12-13 UTC · Linux, Godot 4.7.2.stable.official.ed1daf0bf · 기준 PB-CAREER-001 `5c0f5b5`.

| 실제 명령 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `python3 -m json.tool data/config/career_growth_review.json`, `git diff --check`, `godot --headless --path . --quit-after 3` | PASS · 기본 프로젝트, 임시 성장 설정, 공백 검사, 메인 씬 실행 |
| `godot --headless --disable-render-loop --fixed-fps 240 --max-fps 0 --path . --script res://tests/<파일>` | PASS · 회귀 테스트 71개 및 통계 3개. 감독 모드, 기존 직접 경기, 서명 선수 및 PB-CAREER-001 취소·저장 실패·복구 포함 |
| `godot --headless --path . --script res://tests/career_progress_test.gd` | PASS · 등록 카드만 기존 직접 타격 화면 진입, 타격 입력 및 규칙 엔진 결과 반영, 타석 중복 결과와 이전 경기 거부, 2경기 성장 및 규격 1 실측 저장본 호환, 타수 미기록 구간 구분 |
| `godot --path . --rendering-method gl_compatibility --fixed-fps 30 --resolution 360x640 --write-movie <파일>.avi --script res://tests/career_progress_capture.gd` 및 같은 데이터 경로의 새 프로세스 `-- --resume` | PASS · 360×640 Linux Godot에서 첫 경기 내 타석 직접 입력, 다음 훈련 및 두 번째 경기 자동 완료. 새 프로세스가 2경기와 경기 XP 32를 다시 불러왔다. MP4 디코딩 확인 |
| Android APK·실기기 검수·직접 투구 | NOT RUN · Android 통합 전 독립 브랜치. 현재 Build 31 직접 경기의 지원 범위는 타격 |

## PB-CAREER-003 · 아마추어 대회 및 라이벌 스토리

2026-12-13 UTC · Linux, Godot 4.7.2.stable.official.ed1daf0bf · 기준 PB-CAREER-002 `10fa504`.

| 실제 명령 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `python3 -m json.tool data/config/career_tournament_review.json`, `git diff --check`, `godot --headless --path . --quit-after 3` | PASS · 기본 프로젝트와 설정, 메인 씬 실행, Git 공백 검사 |
| `godot --headless --disable-render-loop --fixed-fps 240 --max-fps 0 --path . --script res://tests/<파일>` | PASS · 회귀 72개 및 통계 3개. 기존 PB-CAREER-001/002, 감독 모드, 저장 호환성, 경기 판정 및 UI 경로 포함 |
| `godot --headless --path . --script res://tests/career_tournament_test.gd` | PASS · 야수와 선발투수로 각 3경기, D0/D2/D4/D5 개별 훈련 저장, D7 복구, 선택 저장 실패와 재시도, 최종전 저장 오류 시 XP·평가 미반영, 중복 및 이전 일정 결과 차단, 이전 실제 저장본 인계, 출전 없음과 표본 부족 분기 |
| `godot --path . --rendering-method gl_compatibility --fixed-fps 30 --resolution 360x640 --write-movie <파일>.avi --script res://tests/career_tournament_capture.gd` 및 새 프로세스 `-- --resume` | PASS · Linux Xorg/Mesa 360×640의 실제 UI 동선, 3경기 엔진 주행, 대화 선택, D7 및 재실행 후 선택과 경기 기록을 녹화했다. MP4 디코딩 검사 |
| Android APK 및 실기기 검수 | NOT RUN · 독립 브랜치 검수 |

## PB-PITCH-005 · 투구 모션 및 비행

2026-12-13 UTC. Linux, Godot 4.7.2.stable.official.ed1daf0bf. 기준 Build 31 `59873bc`.

| 실제 명령 | 결과 |
| --- | --- |
| `python3 tests/check_project.py`, `git diff --check`, `godot --headless --path . --quit-after 3` | PASS · 필수 파일과 JSON 검사, 공백 검사, 프로젝트 시작 |
| `godot --headless --disable-render-loop --fixed-fps 240 --max-fps 0 --path . --script res://tests/<파일>` | 테스트 70개와 통계 3개 실행. 최초 최종 실행 72개 PASS. `character_lab_test.gd`는 홈런 1회가 기록됐으나 제한 프레임 안에서 컷인 표시 검출 실패 |
| `godot --headless --path . --script res://tests/character_lab_test.gd` | PASS · 표준 headless 재실행으로 홈런 컷인과 저장 분리 확인. 최종 73개 PASS |
| `godot --headless --path . --script res://tests/pitch_005_test.gd` (위 240FPS 회귀 실행에도 포함) | PASS · 두 투수 × 네 구종 × 30·60·120FPS 표본. 360×640에서 릴리스 0.1ms 직전 손의 공과 비행 시작점의 차이 최대 0.038px. 플레이트 전후 속도 차이 최대 0.63px/s(0.1ms 간격 수치 근사). 착지발 고정, 골반→어깨→손 회전 순서, 복귀 연속성 및 수신 좌표 검증 |
| `godot --path . --rendering-method gl_compatibility --fixed-fps 60 --resolution 360x640 --write-movie <영상>.avi --script res://prototypes/anim_006/pitch_capture.gd` | PASS · Xorg/Mesa llvmpipe에서 Build 31과 수정 후 촬영. 동일 시드 7의 투구 4개에서 구속·플레이트 도달 시간·루킹 판정 일치. 정상·0.25배속 비교와 구종 모음 MP4를 디코딩해 확인 |
| Android APK, 실기기 터치 및 시각 품질 | NOT RUN · Build 32 통합 전 독립 브랜치 검수 |

## PB-INTEGRATION-012 · Build 32

2026-12-13 UTC · Linux, Godot 4.7.2.stable.official.ed1daf0bf, JDK 21, Android SDK Build Tools 35.0.0.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `git merge-base`, `git rev-list`, `git diff --check` 및 각 입력의 파일 비교 | PASS · 두 입력이 Build 31에서 분기했고 PB-CAREER-001~003 이력과 PB-PITCH-005가 한 번씩 포함된다. 구현 파일은 입력과 일치한다. 양쪽 변경 이력·테스트 기록을 병합했다. |
| `python3 tests/check_project.py`, Godot `--editor --import`, `--quit-after 3`, 메인 스크립트 `--check-only` | PASS · 최초 가져오기 때 샌드박스가 편집기의 로컬 소켓을 막았다. 소켓을 허용해 가져오기를 다시 실행했다. |
| 모든 `tests/*_test.gd`와 통계 스크립트를 Godot headless로 개별 실행 | 검수 ZIP의 `Regression-results.txt`에 통합 후 실제 전체 집계와 로그를 기록한다. 시간에 민감한 캐릭터 랩은 표준 headless로 실행했다. |
| 워크플로 YAML 및 `bash -n`, 새 CI 명령 4개 `timeout 60s godot --headless --path . --script res://tests/<파일>` | PASS · PITCH-005, CAREER-001/002/003. 판정·투구, 구단 프로필 독립, 저장 규격 1/2→3, 저장 실패와 중복 방지, 직접 타격 및 야수·투수 자동 경기 검증. CI 설정의 나머지 단계는 Build 31과 일치한다. |
| Xorg 360×640 Godot에서 `tests/career_tournament_capture.gd`와 새 프로세스 `-- --resume` | PASS · D0~D7, D1/D3/D6의 세 경기·대화 선택·최종 평가, 새 프로세스에서 결과 복원. 오디오는 가상 디스플레이의 Dummy 드라이버로 실행했다. |
| Godot Android 내보내기, `unzip -tq`, `zipalign -c -P 16 4`, `aapt dump badging`, `tests/android_artifact.py --apk … --aapt …` | 실제 로컬 APK 결과, 매니페스트 및 커리어·투구 리소스 검증을 검수 ZIP의 `Android-verify.txt`에 기록한다. |
| GitHub Actions 원격 실행, 고정 인증서 확인, Android 실기기 업데이트 | NOT RUN · 원격 반영과 비밀값 없는 독립 통합 환경. 기존 고정 서명 설정을 비공개로 유지한다. |

## PB-CAREER-004 · 드래프트 및 프로 입단

기준은 Build 32 커밋 00db2fd32a923d995e862818f3a73c6a4421649b다. Godot 4.7.2 Linux x86-64에서 격리된 XDG 저장 경로로 검사했다. 규칙은 공식 기획 마스터 v0.9의 EP.07과 EP.08에 맞췄다.

| 검증 | 실제 결과 |
| --- | --- |
| Build 32 D7 불러오기, 저장 버전 4 | PASS · 선수 ID, 아마추어 누적 기록, 훈련·경기 XP 및 스토리 선택 유지 |
| 실제 기록에 따른 구단 지명·미지명 | PASS · 14타수 3안타 유격수 지명, 13타수 2안타 유격수 미지명, 상대 타자 129명·탈삼진 29개 선발투수 지명 |
| 계약 수락·거절·게임 내 기한 만료 | PASS · 같은 제안 반복 확정과 종료된 제안 재사용 차단. 서로 다른 제안 ID로 재도전 계약 체결 |
| 저장 장애 및 복원 | PASS · 드래프트 확정, 계약 체결, 입단 테스트 저장의 실패를 주입해 원본 보존과 재시도 확인. 정상 저장본 손상 시 복구 사본에서 동일 계약·지급 예정 ID 복원 |
| 입단 테스트 및 프로 입단 | PASS · 기존 경기 엔진으로 테스트 경기 실전 평가. 계약 완료 후 EP.08 세 장면과 프로 홈 확인. 새 프로세스의 프로 홈 복원과 감독 모드 스냅샷 동일성 확인 |
| 전체 자동 검사 | 총 77개 종료 코드 0 · 회귀 74개와 통계 3개. 리그 UI 1개에서 기능 검사는 통과했으며, 기존 진행바의 폴리곤 삼각분할 진단이 출력됐다. 리그 코드와 테스트는 기준 커밋과 동일하다. |
| Android 실기기·GitHub Actions 실행 | NOT RUN · Build 33 승인 전까지 검수 브랜치 유지 |

신규 테스트는 \`godot --headless --path . --script res://tests/career_draft_test.gd\`로 실행했다. 전체 자동 검사는 \`tests/*_test.gd\`와 통계 \`tests/*_report.gd\`를 개별 headless 프로세스로 실행했다. 데스크톱 실행 영상은 Xorg/Mesa 소프트웨어 렌더러로 \`tests/career_draft_capture.gd\`를 360×640, 24 FPS로 녹화했다. 모바일 성능은 측정하지 않았다.

## PB-CAREER-005 · 프로 선수 경력 및 1군 데뷔

기준은 PB-CAREER-004 커밋 ffc8bb8eb38c2308e06de7394cedf6cffea77f8c다. Godot 4.7.2 Linux x86-64에서 격리된 XDG 경로로 검사했다.

| 검증 | 기준 및 결과 |
| --- | --- |
| PB-CAREER-004 입단 저장 | PASS · 버전 4 입단 프로필과 계약을 불러와 버전 5 일정 생성. 원본 선수 데이터와 아마추어 경기·훈련 보존 |
| 육성 및 1군 경로 | PASS · 준비일 중복 처리 차단, 성적 부진 시 평가 유지, 기준 충족 뒤 후보 등록 및 선발, 공식 성적 하락 시 육성 재배치 및 복귀 경기 진행 |
| 직접 타격·자동 경기 | PASS · 실제 경기 엔진으로 평가 2경기와 1군 1경기를 판정·저장. 직접 타격은 본인 타석에서만 수락. 실행 영상에서는 스윙 입력부터 최종 경기 기록까지 검증 |
| 데뷔 경계 및 기록 분리 | PASS · 등록 단계에는 데뷔 없음. 볼넷은 0타수여도 타석 인정, 투수 0아웃 등판 인정, 미출전 미확정, 실제 평가·공식 경기 기록 분리 |
| EP.10 | PASS · 공개 소개 선택은 대면으로 저장되지 않음. 일정상의 신인 교육 참석 및 선택 기록은 1회 저장되며 능력이나 승격 상태에 영향 없음 |
| 저장과 재실행 | PASS · 커리어 쓰기 장애 주입, 같은 일정/시드 복원, 경기 중복 차단, 최종 저장본 손상 후 복구, 프로 기록 및 감독 모드 스냅샷 독립 확인 |
| 전체 자동 테스트 | PASS · 78개 (회귀 75개, 통계 3개). 최초 전체 실행에서는 기존 리그 진행바 삼각분할 진단이 한 차례 출력됐고 최종 전체 실행에서는 재현되지 않았다. |
| 모바일과 배포 | NOT RUN · Android APK, Actions 실행과 실기기 성능은 Build 33 통합 승인 후 별도 검증 |

신규 검증 명령은 \`godot --headless --path . --script res://tests/career_pro_test.gd\`다. 전체 회귀 및 통계 검사는 \`tests/*_test.gd\`와 \`tests/*_report.gd\`를 개별 프로세스로 실행했다. 실행 영상은 Godot 데스크톱 Compatibility 렌더러로 360×640, 24 FPS에 기록했다.

## PB-CAREER-006 · 프로 시즌 결산 및 재계약

기준은 PB-CAREER-005 커밋 3011943a26b72424d6f2024a68ad30b1cf8a65ce다. 원격 공식 마스터 v0.9의 EP.12~13 및 FR-07 방향을 검토했다. Godot 4.7.2 Linux x86-64에서 격리된 저장 경로로 실행했다.

| 검증 | 실제 결과 |
| --- | --- |
| 프로 공식 시즌 | PASS · 5개 구단 20경기 완료. 팀당 8경기와 구단 승패·득실을 기록했다. 같은 스코어카드로 개인 공식 기록을 정산했다. |
| 역할별 후보와 시상 | PASS · 실제 시즌에서 적격 신인 19명과 양 역할 시상 결과를 계산했다. 낮은 표본·이전 출전자는 조건에 따라 후보에서 제외된다. 비후보 주인공의 수상은 발생하지 않았다. |
| EP.12 실제 기록 | PASS · 카일과 차도현의 공식 경기 데이터를 별도 역할로 비교했다. 공개 기록과 독백 경로를 사용했다. |
| 유효 계약·재계약 | PASS · 고정 다년 연봉은 다음 시즌에 유지했다. 만료 제안 거절, 부진한 재평가, 새 실전 재평가의 제안 및 수락, 개막 이후 효력과 중복 요청 거부를 확인했다. |
| 미데뷔와 마이그레이션 | PASS · 미데뷔 프로필이 시즌 3까지 진행됐다. 버전 5의 기존 기록, 데뷔와 재정 기록은 보존됐다. |
| 저장 무결성 | PASS · 최종 경기 저장 실패 시 결산·수상 미확정. 계약 쓰기 실패 시 상태 유지. 이미 저장한 결산, 계약과 통산을 백업에서 복원했다. |
| 전체 자동 검사 | PASS · 회귀 76개와 통계 3개. |
| Android 및 배포 | NOT RUN · Actions와 APK 실기기 검수는 Build 33 통합 승인 이후 범위다. |

신규 테스트는 \`godot --headless --path . --script res://tests/career_season_test.gd\`로 실행했다. 전체 회귀·통계는 \`tests/*_test.gd\`와 \`tests/*_report.gd\`를 개별 headless 프로세스로 실행했다. 검수 영상은 기존 Godot 실제 UI에서 360×640, 24 FPS로 캡처했다.

## PB-INTEGRATION-013 · Build 33

2026-12-15 UTC · Godot 4.7.2.stable.official.ed1daf0bf, JDK 21.0.13 및 Android Build Tools 35.0.0.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| git merge-base, git rev-list, 기존 엔진 및 리소스 경로 비교 | PASS · Build 32에서 PB-CAREER-004~006의 원본 커밋 3개를 충돌 없이 통합했다. 제외 작업의 엔진과 리소스는 기준과 동일하다. |
| python3 tests/check_project.py, godot --headless --path . --quit-after 8, git diff --check | PASS · 필수 프로젝트 파일, JSON과 메인 씬 시작을 확인했다. |
| tests/*_test.gd 및 tests/*_report.gd를 개별 Godot headless 프로세스로 실행 | PASS · 회귀 76개와 통계 3개. 최초 병렬 실행의 기존 리그 진행바 삼각분할 진단은 표준 headless 재실행에서 재현되지 않았다. |
| godot --headless --path . --script res://tests/career_season_test.gd를 포함한 저장 호환성 테스트 | PASS · Build 32 D7에서 지명과 입단, 선수 및 아마추어 기록 보존, 재실행 복원, 미데뷔 시즌 3 진입, 버전 4·5 저장과 기존 감독 모드 회귀. 공식 20경기와 신인 후보 19명 집계 및 재계약 저장을 확인했다. |
| godot --headless --path . --export-debug "Android Debug" …, unzip -tq, zipalign -c -P 16 4, aapt dump badging, tests/android_artifact.py --apk … --aapt … | PASS · 서명 없는 ARM64 내보내기에서 Build 33 / 0.0.30-dev, 패키지 ID, 커리어 JSON, 컴파일 리소스, 빌드 출처 값을 확인했다. 앱 아이콘 미지정 메시지는 Build 32에서도 출력됐다. |
| GitHub Actions 실행, 고정 서명 인증서 대조 및 Android 업데이트 설치 | NOT RUN · 로컬 검수에서는 고정 서명 키를 제공받지 않았다. |

실제 출처와 APK 검증값은 검수 ZIP의 Android-verify.txt에 기록했다.

## PB-UI-006 · 커리어 메인 홈·스토리 대화 리뉴얼

2026-12-15 UTC · Godot 4.7.2.stable.official.ed1daf0bf · 기준 Build 33 `2138270` · 720×1280 세로.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `xvfb-run -a -s "-screen 0 1440x2560x24" godot --path . --rendering-driver opengl3 --script res://tools/career/capture_career_ui.gd -- --out=…` (`2138270` 워크트리에 캡처 도구만 복사해 이전 화면을 찍고, 작업 브랜치에서 이후 화면을 찍음. `--size=720x2560`으로 프로 홈 전체 길이도 찍음) | PASS · 9개 상태(아마추어 훈련일·경기일, 프로 준비일·1군, EP.03·04·05·06, EP.09)를 같은 저장 상태로 이전·이후 캡처했다. 비교 이미지는 `docs/pb-ui-006/`에 있다. EP.06 마지막 대화는 기존 화면 유지 범위라 비교 이미지에서 뺐다. |
| `godot --headless --path . --script res://tests/pb_ui_006_test.gd` (먼저 `--check-only`) | PASS · failures=0. 연출 JSON의 배경·스킨 경로, 아마추어 홈 → 훈련 → 경기 준비 → EP.03 대화 선택 저장 → 경기일 홈, 투수 직접 타격 버튼 없음, 프로 EP.09 → 계획 선택 → 프로 홈 훈련·휴식, EP.10 열기·돌아가기, 화면만 다시 그렸을 때 저장 상태가 그대로인지, 텍스처 스타일 없음, 버튼 높이 58px 이상, 가로 720px 이하를 확인했다. |
| `godot --headless --path . --script res://tests/career_test.gd`, `career_progress_test.gd`, `career_tournament_test.gd`, `career_draft_test.gd`, `career_pro_test.gd`, `career_season_test.gd` | PASS · 6개 모두 failures=0. 기존 버튼 이름과 저장소 호출이 그대로 동작한다. |
| `python3 tests/check_project.py`와 `tests/*_test.gd` 전체를 개별 headless 프로세스로 실행(각각 `--check-only` 후 실행, CI 워크플로와 같은 순서) | PASS · 77개 중 77개 통과(Build 33의 76개와 신규 1개). check-only 실패 없음. |
| `git diff --check`, `git diff --stat 2138270 -- scripts/domain scripts/services scripts/infrastructure data/config data/players project.godot export_presets.cfg` | PASS · 공백 오류 없음. 엔진·스토리·성장·계약·저장 경로와 프로젝트 설정 변경 없음. |
| Android 내보내기, 실기기 표시·터치·성능 | NOT RUN · 이번 범위는 디자인 검수용 로컬 커밋이다. Build 34 통합 승인 후 확인한다. |
| 캐릭터 리그 로드 시간·메모리 측정 | NOT RUN · 홈과 대화 화면에 기존 2.5D 리그를 하나씩 쓴다. 기기 측정은 Android 검수 때 함께 한다. |

## PB-UI-006-R2 · 나머지 선수 커리어 화면 리뉴얼

2026-12-15 UTC · Godot 4.7.2.stable.official.ed1daf0bf · 기준 PB-UI-006 1차 `18a722d` · 720×1280 세로.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `xvfb-run -a -s "-screen 0 1440x2560x24" godot --path . --rendering-driver opengl3 --script res://tools/career/capture_career_ui.gd -- --out=…` (`18a722d` 임시 워크트리에 새 캡처 도구만 복사해 이전 화면을 찍고, 작업 브랜치에서 이후 화면을 찍음. 긴 화면 5종은 `--size=720x2560`으로도 찍음) | PASS · 33개 상태 모두 스크립트 오류 없이 캡처했다. 비교 이미지 31장과 한눈에 보기 1장을 `docs/pb-ui-006-r2/`에 넣었다. 로그의 엔진 메시지 `ERR_CANT_OPEN`(status < 0)은 기준 커밋에서도 똑같이 나오며 화면에 영향이 없다. |
| `godot --headless --path . --check-only --script res://tests/pb_ui_006_test.gd` 후 같은 테스트 실행 | PASS · failures=0. 1차 검사에 더해 다음을 확인했다. ① 오프닝 리플레이와 선수 등록 미리보기 이름 반영, 버건디 등록 저장. ② 프로필 열기·닫기와 저장 상태 불변. ③ 훈련 결과의 '임시 수치'. ④ 대회 최종 결과 → EP.06 대화 선택 저장 → 드래프트 대기. ⑤ 지명 → 확인 창 수락 → 계약 완료 → 입단 환영 3장 → EP.09. ⑥ 제안 거절 → 입단 테스트. ⑦ EP.12 목표 버튼 숨김, 시즌 1 결산 목표·동기 선택 저장, 시즌 2 재계약 수락. |
| `godot --headless --path . --script res://tests/career_test.gd`, `career_progress_test.gd`, `career_tournament_test.gd`, `career_draft_test.gd`, `career_pro_test.gd`, `career_season_test.gd` (테스트 파일 수정 없음) | PASS · 6개 모두 failures=0. 기존 버튼 이름, 저장소 호출, 계약 확인 창이 그대로 동작한다. |
| `python3 tests/check_project.py`와 `tests/*_test.gd` 전체를 개별 headless 프로세스로 실행(각각 `--check-only` 후 실행, CI 워크플로와 같은 순서) | PASS · 77개 중 77개 통과. check-only 실패 없음. |
| `git diff --check`, `git diff --stat 18a722d -- scripts/domain scripts/services scripts/infrastructure data/config data/players project.godot export_presets.cfg` | PASS · 공백 오류 없음. 엔진·스토리·성장·계약·저장 경로와 프로젝트 설정 변경 없음. |
| `tools/career/career_capture.gd`, `career_draft_capture.gd` (Movie Maker 캡처) | NOT RUN · CI 대상이 아니다. 두 도구가 찾는 노드 이름(`AthleteAppearance`, `ConfirmationDialog` 등)은 유지했다. |
| Android 내보내기, 실기기 표시·터치·성능 | NOT RUN · 디자인 검수용 로컬 커밋이다. Build 34 통합 승인 후 확인한다. |
| 캐릭터 리그 로드 시간·메모리 측정 | NOT RUN · 화면당 기존 2.5D 리그 1~3개를 쓴다. 기기 측정은 Android 검수 때 함께 한다. |

## PB-INTEGRATION-016 · Build 36 UI·그래픽·스토리 통합

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `sha256sum -c`, `git bundle verify`, 객체 검증을 켠 `git fetch` | PASS · R2 번들이 첨부 체크섬과 일치했다. Build 35 위에 UI-008 두 커밋, VISUAL-002와 R2가 차례대로 들어 있는 것을 확인했다. 별첨 원본 검수 ZIP은 첨부 전송 한도 때문에 열지 못했다. |
| `godot --headless --path . --editor --import`, `python3 tests/check_project.py` | PASS · 에셋 가져오기와 프로젝트 검사가 종료 코드 0이었다. |
| 로비 배치, `pb_ui_008_test.gd`, `visual_002_test.gd`, `presentation_test.gd`, `career_story_present_test.gd` | PASS · 관리 화면과 경기 그래픽, 모바일 화면 크기, 커리어 대사 재개 및 실제 경기 결과를 확인했다. |
| Android 워크플로 YAML 및 셸 구문 검사 | PASS · UI-008 및 VISUAL-002 검사 등록, 기존 커리어 검사 및 Build 35 고정 서명 단계 유지. |
| 전체 회귀·통계, Linux Godot 화면 기록, 로컬 Android APK | 실제 실행 결과와 로그는 검수 ZIP에 기록한다. |
| GitHub Actions 고정 서명과 Android 실기기 | NOT RUN · 기존 설정을 그대로 사용한다. 기존 APK에서의 업데이트 설치는 기기에서 검수한다. |

## PB-STORY-PRESENT-001 · 커리어 스토리 진행

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --script res://tests/career_story_present_test.gd` | PASS · 시작 카드와 입력 중복 차단, 선택지 순서, 실제 경기 후 대화, 저장 실패 후 같은 대사 재시도, 앱 재실행 후 화자·다음 화면 복원, 중복 경기 보상 차단, 기존 프로 계약 및 데뷔 복원을 확인했다. |
| `godot --headless --path . --script res://tests/pb_ui_007_test.gd` | PASS · 기존 모바일 4개 화면에서 대사와 선택지 표시, 프로필 접기 및 스크롤을 확인했다. |
| Godot Movie Maker 24 fps, Build 35와 수정본 | PASS · 실제 D1 대화부터 자동 경기 결과 및 다음 훈련까지 재생했다. 두 영상의 난수 시드는 동일했으며 양쪽 모두 9:4와 16 XP를 기록했다. |
| 전체 Godot 회귀 및 통계 스크립트 | 개별 종료 코드와 로그는 검수 ZIP의 `test-results.tsv` 및 `logs/`에 기록한다. |
| Android 기기 설치 및 Build 36 | NOT RUN · Build 35 설정에서 Linux Godot 실행을 검수했다. |

## PB-INTEGRATION-015 · Build 35 UI 및 커리어 저장

2026-12-16 UTC · Linux, Godot 4.7.2.stable.official.ed1daf0bf, JDK 21, Android Build Tools 35.0.0.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `sha256sum -c`, `git bundle verify`, `git bundle list-heads`, `git -c fetch.fsckObjects=true fetch` | PASS · 제출한 체크섬과 번들이 일치했다. 공통 기준 Build 34와 UI 두 커밋의 직접 선행 관계를 확인했다. |
| `godot --headless --path . --editor --import`, `python3 tests/check_project.py` | 가져오기와 프로젝트 검사 모두 종료 코드 0. 편집기 로그에는 샌드박스 TCP 리스너 생성 제한이 남았다. |
| `touch_scroll_test.gd` 및 `pb_ui_007_test.gd` | PASS · 드래그, 관성 및 정지, 중첩 목록 우선 처리, 마지막 카드까지의 스크롤을 확인했다. 일반 세로, 폴드 접힘·펼침, 분할 화면에서 프로필 축소와 복원, 대사 등장과 탭으로 건너뛰기를 확인했다. |
| `career_match_settlement_test.gd`와 기존 Build 34 v6 체크포인트 | PASS · 정상 저장과 XP 지급, 실제 저장 실패 및 재시도, 복구용 사본 경고, 중복 지급 차단을 확인했다. 별도 v6 저장본에서 시즌 3, 결산 2건, 계약 연봉 280점이 복원되고 프로필 조회 전후 저장 파일과 감독 데이터가 동일했다. |
| Android Workflow YAML 및 `bash -n` | PASS · 신규 UI 검사 두 개와 기존 로비·커리어 검사가 각각 한 번 등록됐다. 서명 단계는 기준 Build 34와 동일하다. |
| 전체 Godot 회귀 및 통계 테스트 | 검수 ZIP의 `test-results.tsv`에 모든 스크립트의 종료 코드를, `logs/`에 실행 로그를 기록한다. |
| Android ARM64 APK 내보내기 및 확인 | 패키지·버전·커밋, 리소스 및 APK 구조의 실제 검사 결과는 검수 ZIP의 `android/`에 기록한다. |
| 기존 고정 서명 대조와 Android 실기기 | NOT RUN · 고정 서명 Actions 실행과 Build 34에서 업데이트 설치 검수가 남아 있다. |

## PB-CAREER-007 · Build 34 기준 커리어 경기 저장

2026-12-15 UTC · Linux, Godot 4.7.2.stable.official.ed1daf0bf, 임시 `user://` 저장 경로, 한국어 로케일.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `godot --headless --path . --script res://tests/career_match_settlement_test.gd` · Build 34 원본에 검증 스크립트만 추가 | 재현 · 동일한 구단 평가 경기에서 4:3으로 승리했다. 정상 저장과 본 저장 실패, 복구용 사본 갱신 실패의 세 경우 모두 같은 일반 오류를 표시했다. 정상 저장과 사본 갱신 실패에서는 평가 1경기와 16 XP가 이미 저장됐다. |
| 같은 명령 · 수정 후 | PASS · 정상 저장과 16 XP, 본 저장 실패, 본 저장 성공 후 사본 갱신 경고를 각각 표시했다. 실제 경기 점수·선수 기록·XP, 평가와 일정 갱신, 컨디션과 스토리 보존, 기록 저장 후 다음 스토리 선택을 검증했다. |
| 같은 명령 · 파일 교체 실패 주입 | PASS · 본 저장 실패는 경기와 XP를 일부 반영하지 않았다. 복구 후 첫 결과로 재시도했고, 중복 입력과 결과 재전달에도 저장은 한 번만 반영됐다. 실패 직후 다시 열면 이전 저장본과 다시 플레이할 수 있는 같은 일정이 복원된다. 아직 저장되지 않은 타석 및 경기 결과는 실행 중인 커리어 화면의 메모리에만 남는다. |
| 같은 명령 · 빌드 간 저장 및 감독 모드 | PASS · Build 32 v4 프로 저장본을 불러와 경기 후 다시 열었다. 이전 선수·계약·아마추어 기록을 보존했고 감독 프로필은 메모리와 파일에서 동일했다. 평가 기록과 1군 개인 기록도 분리됐다. |
| `tests/*_test.gd` 및 `tests/*_report.gd`를 Godot headless로 실행, `python3 tests/check_project.py`, `godot --headless --path . --quit-after 3` | PASS · 회귀 78개와 통계 3개. 필수 파일 및 JSON 검사와 메인 씬 진입을 확인했다. |
| `godot --headless --path . --editor --import`, `godot --headless --path . --script res://scripts/ui/main.gd --check-only` | 가져오기 및 파싱 명령은 종료 코드 0. 편집기 로그에 샌드박스의 TCP 리스너 생성 제한이 남았다. |
| Android 워크플로 YAML 및 `bash -n` | PASS · 새 검사를 CI 명령에 한 번 등록했고 워크플로 셸 구간 5개의 구문을 검증했다. |
| Android 실기기 재검수 및 GitHub Actions 실행 | NOT RUN · 기존 Build 34를 기준으로 headless에서 검증했다. |

## PB-INTEGRATION-014 · Build 34

2026-12-15 UTC · Godot 4.7.2.stable.official.ed1daf0bf, JDK 21.0.13, Android Build Tools 35.0.0.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| sha256sum, git bundle verify, git bundle list-heads, git -c fetch.fsckObjects=true fetch | PASS · 첨부 파일의 SHA-256을 계산했다. 별도 원본 체크섬은 첨부되지 않아 독립적인 SHA-256 대조는 미실행이다. Build 33 선행 커밋, 두 UI 커밋의 순서 및 제공된 최종 커밋을 확인했다. |
| Godot headless 전체 회귀 및 통계 | PASS · 회귀 77개와 통계 3개. pb_ui_006_test.gd를 Android CI에 한 번 등록했으며 워크플로 YAML과 다섯 셸 구간의 구문을 검증했다. |
| pb_ui_006_test.gd 및 Godot Xorg 캡처 | PASS · 기준 및 360×800, 400×580 배치의 버튼과 스크롤, 계약 확인과 취소, 직접 경기 진입, 자동 경기 결과와 감독 모드 복귀를 확인했다. 두 배치에서 실제 8개 화면을 캡처했다. |
| Build 33 실제 v6 검수 저장본과 기존 저장 회귀 | PASS · 시즌 3, 과거 결산 2건, 연봉 287점, 1군 17출전의 기존 데이터가 새 프로필에 연결됐다. 화면 조회 전후 선수 저장 파일과 감독 프로필이 동일했다. |
| Godot Android 내보내기, ZIP CRC, zipalign, aapt, 테스트용 APK 리소스 비교 | 최종 커밋 내보내기와 서명 여부의 실제 결과를 검수 ZIP의 Android-verify.txt에 기록한다. |
| GitHub Actions 실행, 고정 서명 인증서 대조 및 Android 업데이트 설치 | NOT RUN · 기존 고정 서명 환경과 실기기 검수 단계가 남아 있다. |

## PB-UI-007 · 전체 인터페이스 통일 및 모바일 UX 개선

2026-12-15 UTC · Godot 4.7.2.stable.official.ed1daf0bf, 클라우드 Linux 컨테이너, xvfb + OpenGL3. 기준 Build 34 `c378e12`.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py` 및 `tests/*_test.gd` 전체(각각 `--check-only` 후 실행) | PASS · 79개 통과, 0개 실패. 새 테스트 2개 포함. check-only 실패 0건 |
| `godot --headless --path . --script res://tests/touch_scroll_test.gd` | PASS · 360x800 창에서 느린 드래그, 같은 버튼 위 짧은 스크롤(눌림 없음), 흔들린 탭(눌림), 플릭과 끝 정지, 미끄러지는 목록 짚기(눌림 없음), 겹친 목록, 옆 드래그, 반복 드래그로 마지막 줄 도달 |
| `godot --headless --path . --script res://tests/pb_ui_007_test.gd` | PASS · 360x800, 360x922(폴드 접힘), 600x720(폴드 펼침), 412x450(분할)에서 스토리 대사 상자와 이름표, 30 px 대사, 글자 등장과 탭 즉시 표시, 대사 폭 760 px 이하. 프로필 머리 펼침→터치 드래그로 페이지 끝 도달·마지막 카드 전체 표시·머리 접힘과 접힌 제목→드래그로 맨 위 복귀 시 다시 펼침. 경기·연습 버튼 모든 상태가 단색 스타일 |
| `godot --headless --path . --script res://tests/lobby_layout_test.gd` | PASS · 기존 7개 + 360x922, 600x720, 412x450, 600x400 = 11개 크기. 첫 실행에서 360x922(및 시험용 360x1200)의 '타자 크기 35% 미만'이 실패했다. 바로가기 아래 공간이 충분하면 타자를 그 아래로 키우게 고쳐 통과했다. 360x1200(화면비 0.3)은 실기기 비율이 아니라 목록에서 뺐다. |
| `presentation_test`, `smoke_test`, `batting_test`, `match_intervention_test`, `career_test`, `pb_ui_006_test` | PASS · 경기 화면 노드 이름 유지, 결과 카드와 점수 표시 |
| `git diff --check`, Build 34 대비 `scripts/domain scripts/services scripts/infrastructure data project.godot export_presets.cfg` 차이 | PASS · 공백 오류 없음, 보호 경로 차이 0줄 |
| 캡처: `tests/lobby_capture.gd`(8크기), `tests/match_capture.gd --seed=11`, `tools/career/capture_career_ui.gd --scroll=500`(33상태 + 4크기) | PASS · 수정 전(Build 34)과 같은 명령으로 수정 후를 찍어 비교 이미지 8장을 만들었다. |
| 영상: `--write-movie ... --fixed-fps 30 --resolution 720x1280`로 `lobby_tour_capture`, `capture_career_ui --tour`, `match_capture --clip=40`, `direct_batting_capture --appearances=3` | PASS · 4개 영상과 합본. 커리어 영상에서 홈(1270 px), 프로필(1775 px), 시즌 결산(2084 px)을 터치 드래그로 최하단까지 내렸다(`TOUR bottom reached=true`). |
| 수정 전 Build 34 터치 스크롤 영상 | NOT RUN · 엔진 기본 드래그는 터치스크린 기기에서만 켜져 데스크톱에서 재현되지 않는다. 정지 화면 비교로 대신했다. |
| 실제 Android 기기(일반 휴대폰, 갤럭시 폴드 접힘·펼침, 분할 화면)에서 터치·관성 확인 | NOT RUN · 실기기 검수 단계가 남아 있다. |
| Android 내보내기·서명, Android CI 테스트 목록 등록 | NOT RUN · Build 35 통합 범위(별도 승인) |

## PB-UI-007-R2 · 메인 로비 전면 재설계

2026-12-16 UTC · Godot 4.7.2.stable.official.ed1daf0bf, 클라우드 Linux 컨테이너, xvfb + OpenGL3. 기준 PB-UI-007 `84fe986`(Build 34 `c378e12` 위).

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| 첨부 `PB-UI-007-R2-art.zip`의 `sha256sum -c SHA256SUMS` | PASS · 원화와 시안 모두 일치. 원화를 `assets/lobby/pb_lobby_hero_001.png`로 바이트 그대로 복사(SHA-256 `4bf4b6a23137c67f201a413a08ec71eeeb337d23977bb87561992508e777012c`) |
| `python3 tests/check_project.py` 및 `tests/*_test.gd` 전체(각각 `--check-only` 후 실행) | PASS · 79개 통과, 0개 실패, check-only 실패 0건. 첫 전체 실행에서 `presentation_test.gd`가 실패했다(직접 경기 버튼의 접근성 이름에 '직접 경기'가 없음). 주요 카드 설명을 '직접 경기 · 타격 조작', '자동 경기 · 전술 지휘'로 바꿔 기존 모드 이름을 남기고 재실행해 통과했다. 테스트는 고치지 않았다. |
| `godot --headless --path . --script res://tests/lobby_layout_test.gd` | PASS · 11개 크기(720x1280, 360x800, 320x568, 412x915, 540x720, 393x852, 360x640, 360x922, 600x720, 412x450, 600x400)와 알림 표시 상태 2개(720x1280, 600x720). 모든 경로 버튼 화면 안·56 px 이상·글자 잘림 없음·스크롤 없음, 두 얼굴 화면 안·90 px 이상·어떤 컨트롤과도 겹침 없음, 세로 화면 원화 여백 없음, 넓은 화면 얼굴이 원화 칸 안, 주요 카드 3개 > 보조 메뉴 8개, 주요 카드 경로 `career`·`auto`·`manual`, `Mascot`·대기 스크립트 없음, 매 프레임 갱신 노드 없음. 개발 중 실패: 알림이 있을 때 자동 줄바꿈 라벨의 높이가 과대 보고되어 카드가 얼굴을 덮었다. 알림을 무대 아래 띠로 옮겨 해결했다. |
| `lobby_navigation_test`, `presentation_test`, `smoke_test`, `save_compat_test`, `pb_ui_007_test` | PASS · 기존 경로, 보상 알림, 재화·구단 정보, 저장 호환, PB-UI-007 스크롤·스토리·경기 버튼 유지 |
| `git diff --check`, `84fe986`·Build 34 대비 `scripts/domain scripts/services scripts/infrastructure data project.godot export_presets.cfg` 차이 | PASS · 공백 오류 없음, 보호 경로 차이 0줄 |
| 캡처: `xvfb-run ... godot --path . --rendering-driver opengl3 --script res://tests/lobby_capture.gd -- --capture-dir=<dir> --prefix=before/after` | PASS · `84fe986`(수정 전)과 수정 후 각 9장(8크기 + 보상 알림). 비교 4장 `docs/pb-ui-007-r2/` |
| 영상: 임시 `override.cfg`(창 크기 지정, 커밋하지 않음 · 녹화 후 삭제) + `godot --fixed-fps 30 --write-movie ... --script res://tests/lobby_tour_capture.gd` | PASS · 720x1280, 720x1844(폴드 접힘), 1066x1280(폴드 펼침), 1172x1280(분할) 각 31초, 합본 125초. 주요 카드 3개 → 미션 → 선수 보관함 → 리그 순서로 열고 로비로 복귀 |
| 영상 크기 확인 | 참고 · 프로젝트의 창 크기 고정값(360x640)이 `--resolution`보다 우선한다. PB-UI-007 영상도 실제로는 360x640으로 기록됐다(당시 문서의 720x1280은 캔버스 크기). 이번에는 임시 `override.cfg`로 실제 크기를 지정했다. |
| 실제 Android 기기(일반 휴대폰, 갤럭시 폴드 접힘·펼침, 분할 화면) | NOT RUN · 실기기 검수 단계가 남아 있다. |
| Android 내보내기·서명, APK 리소스 검사(`tests/android_artifact.py`) | NOT RUN · Build 35 통합 범위(별도 승인). 검사 목록에서 삭제된 `lobby_mascot`만 뺐다. |

## PB-UI-008 · 전체 게임 인터페이스 통일 및 UX 개선

2026-12-16 UTC · Godot 4.7.2.stable.official.ed1daf0bf, 클라우드 Linux 컨테이너, xvfb + OpenGL3. 기준 Build 35 `fb1a068516bfd983a2ed27b8e59ab1166a6b8a12`.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py` 및 `tests/*_test.gd` 전체(각각 `--check-only` 후 `godot --headless --path . --script res://tests/<name>.gd`) | PASS · 81개 통과(신규 `pb_ui_008_test` 포함), 0개 실패, check-only 실패 0건. 첫 전체 실행은 80개 통과·1개 실패였다: `league_ui_test.gd`의 "Whole standings table not visible without scrolling at (720, 1280)"과 "(1068, 1280)". 원인은 리그 자동 진행 범위 칩을 44 px에서 56 px로 키워 순위표 스크롤 영역이 12 px 줄어든 것이다. 리그 화면 간격을 10→8 px, 자동 진행 칸 간격을 4→2 px로 줄여 스크롤 영역을 Build 35와 같은 584 px로 되돌렸고, 테스트는 고치지 않았다. 재실행에서 전체 통과 |
| `godot --headless --path . --script res://tests/pb_ui_008_test.gd` | PASS · `checks=2452 failures=0`. 6개 창(360x800, 720x1280, 360x922 폴드 접힘, 600x720 폴드 펼침, 412x450 분할, 540x720)에서 11개 화면을 로비 버튼으로 열어 화면 채움, 컨트롤 화면 안, 버튼 56 px 이상, 단색 화면 글자 15 px 이상·외곽선 없음, 시설·미션 열 수, 장비 좌우 배치, 뒤로 가기 복귀를 확인. 첫 실행 14건 실패: 리그 범위 칩 44 px(12건, 칩을 56 px로 수정), 테스트의 2열 기준을 캔버스 폭으로 잘못 잡음(2건, 격자 폭 기준으로 테스트 수정) |
| `equipment_screen_test`, `smoke_test`, `presentation_test`, `roster_ui_test`, `recruit_ui_test`, `pb_ui_007_test`, `lobby_layout_test`, `lobby_navigation_test`, `match_intervention_test`, `match_with_free_recruitment_test`, `career_test`, `league_ui_test` | PASS · 개별 실행. 장비 강화·잠금·합성, 영입, 경기 결과 문구, 로비 배치와 경로 유지 |
| `league_ui_test` 실행 중 `Invalid polygon data, triangulation failed`(`league_art.gd:257`) 출력 | 참고 · 자동 진행 막대 사선 무늬가 막대가 짧을 때 내는 오류. `league_art.gd`의 해당 부분은 수정하지 않았다(Build 35와 같음). 테스트 결과는 PASS |
| `git diff --check fb1a068`, Build 35 대비 `scripts/ui/lobby.gd lobby_button.gd lobby_action.gd lobby_theme.gd scenes/lobby scripts/ui/career_screen.gd career_style.gd scripts/domain scripts/services scripts/infrastructure data assets project.godot export_presets.cfg` 차이 | PASS · 공백 오류 없음, 보호 경로 차이 0줄. `LeagueArt.Emblem` 미수정 |
| 캡처: `xvfb-run -a -s "-screen 0 1440x2560x24" godot --path . --rendering-driver opengl3 --script res://tests/ui_008_capture.gd -- --capture-dir=<dir> --prefix=before/after`, `tests/match_capture.gd --seed=11` | PASS · Build 35(수정 전)와 수정 후 각 63장(11화면 × 5창 + 추가 상태) + 경기 19장. 리그는 간격 수정 후 `--only=league`로 다시 찍었다. 비교 10장 `docs/pb-ui-008/` |
| 영상: 임시 `override.cfg`(창 크기 지정, 커밋하지 않음 · 녹화 후 삭제) + `godot --rendering-driver opengl3 --fixed-fps 30 --write-movie <dir>/frame.png --script res://tests/ui_008_capture.gd -- --mode=video`(720x1280), `--only=team,equipment,facilities,missions`(1066x1280), `tests/match_capture.gd -- --clip=75 --speed=4 --seed=11`(720x1280, 결과 화면 이후 정지 구간 잘라냄) | PASS · 38.4초 + 15.1초 + 21.5초, ffmpeg 합본 75초(1066x1280, 좁은 영상은 네이비 여백) |
| 실제 Android 기기(일반 휴대폰, 갤럭시 폴드 접힘·펼침, 분할 화면) | NOT RUN · 실기기 검수 단계가 남아 있다. |
| Android 내보내기·서명, Android CI 테스트 목록 등록 | NOT RUN · Build 36 통합 범위(별도 승인) |

## PB-VISUAL-002 · 승인 비주얼 콘셉트 기반 그래픽 재설계 (1단계)

2026-12-16 UTC · Godot 4.7.2.stable.official.ed1daf0bf, 클라우드 Linux 컨테이너, xvfb + OpenGL3. 기준 PB-UI-008 `2804187`(Build 35 `fb1a068516bfd983a2ed27b8e59ab1166a6b8a12` 위). 상세: `docs/PB-VISUAL-002.md`.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py` 및 `tests/*_test.gd` 전체(각각 `--check-only` 후 `godot --headless --path . --script res://tests/<name>.gd`) | PASS · 82개 통과(신규 `visual_002_test` 포함), 0개 실패, check-only 실패 0건 |
| `godot --headless --path . --script res://tests/visual_002_test.gd` | PASS · `failures=0`. 프레임 세트 로드·4096 이하 아틀라스·절반 크기 마스크·리그 클립 길이 일치, 투구 이벤트 순서, 선수별 외형 고정·다양성(40명 중 7종 이상), 시그니처 선수 제외, 중계 구장 `dusk_v2`, 구장 좌표와 존 단위 일치, 6개 창(360x800, 720x1280, 360x922, 600x720, 412x450, 1280x720)의 구장 채움과 존·홈·투수판·타자 머리 화면 안, 3개 창에서 투수 발이 투수판 위(화면 높이 2% 이내), 타자 발이 타석 위(3% 이내), 임팩트 프레임 스위트 스폿이 공 통과점 위(0.5 px 이내), 시그니처↔일반 선수 교체, 구단색 칠하기 |
| 개발 중 `visual_002_test` 실패와 수정 | (1) 3개 창 "sweet spot on the crossing at contact": 배치 계산은 가장 가까운 프레임의 앵커를, 표시는 시각 보간 앵커를 써서 어긋났다. 둘 다 보간 앵커로 맞췄다. (2) 1280x720 "batter_head on screen (y −20)": 세로 고정 게임(`project.godot` orientation 1)의 가로 창에서 폭을 채운 구장이 헬멧 윗부분을 자른다. 가로 창은 존·홈·투수판만 확인하도록 테스트를 바꿨다(제한에 기록). (3) 프레임 재렌더 후 "batter stands in the drawn box": 렌더 캐시의 t=0 프레임 1장이 이전 카메라로 렌더된 것이었다. 그 프레임을 지우고 다시 렌더링해 해결 |
| `gameplay_004_test` 공통 타자 헬멧 경로 | PASS · 120 Hz 인접 이동 최대 4.549 px(기준 7 px). 처음 7.503 px로 실패: 복귀 구간 프레임 간격(0.07초)이 넓었다. 복귀 1.7–2.2초를 1/24초 간격으로 다시 렌더링(준비 구간은 0.09초로 넓혀 총 57프레임 유지) |
| `pitch_005_test`, `pitch_motion_test`, `direct_batter_test`, `full_body_visibility_test`(40개 순간), `match_presentation_test`, `character_rig_test` | PASS · 투구 릴리스·손 떼기 동기화, 스윙 시계, 전신 화면 안, 중계 연출 유지 |
| `save_compat_test`, `smoke_test`, `presentation_test`, 경기·성장·스토리 테스트 | PASS · 전체 회귀에 포함. 저장 구조·데이터 변경 없음 |
| `git diff --check`, PB-UI-008(`2804187`)·Build 35 대비 `scripts/ui/lobby*.gd scenes/lobby scripts/ui/career_screen.gd career_style.gd scripts/domain scripts/services scripts/infrastructure project.godot` 차이 | PASS · 공백 오류 없음, 보호 경로 차이 0줄. `data/`는 `stadium_venues.json`의 중계 구장 항목 추가(`broadcast` 값과 `dusk_v2` 블록)만 바뀜 |
| 캡처: `xvfb-run -a -s "-screen 0 1440x2560x24" godot --path . --rendering-driver opengl3 --script res://tests/match_capture.gd -- --capture-dir=<dir> --prefix=v2 --seed=11`, `tests/direct_batting_capture.gd -- --appearances=3` | PASS · 수정 후 19장 + 스윙 8장. 수정 전은 PB-UI-008 캡처. 비교 8장 `docs/pb-visual-002/` |
| 영상: 임시 `override.cfg`(720x1280, 커밋하지 않음 · 녹화 후 삭제) + `godot --rendering-driver opengl3 --fixed-fps 30 --write-movie <file>.avi --script res://tests/direct_batting_capture.gd -- --appearances=3`, `tests/match_capture.gd -- --clip=40 --speed=1 --seed=11`, ffmpeg `libx264 -crf 22` | PASS · 수정 전후 각 28.6초·40.1초 정상 속도, 나란히 비교 2개 |
| 성능: `xvfb-run ... godot --path . --rendering-driver opengl3 --script res://tools/visual2/measure_screens.gd -- --out=<json>`(수정 전은 `2804187` 작업 트리에서 연이어) | PASS · 4장 표. 무손실 텍스처일 때 직접 타격 247.6 MB → VRAM 압축 후 150.2 MB |
| 실제 Android 기기(일반 휴대폰, 갤럭시 폴드 접힘·펼침, 분할 화면), 기기 GPU 프레임 시간, ETC2 화질 | NOT RUN · 통합 빌드 단계(별도 승인) |
| Android 내보내기·서명, APK 리소스 검사, Android CI 테스트 목록 등록 | NOT RUN · 통합 빌드 범위(별도 승인). `export_presets.cfg` 포함 목록에 `assets/characters/v2/*.json`만 추가 |

## PB-VISUAL-002-R2 · 실제 경기 비주얼 완성도 개선

2026-12-16 UTC · Godot 4.7.2.stable.official.ed1daf0bf, 클라우드 Linux 컨테이너, xvfb + OpenGL3. Blender는 PyPI `bpy`(개발 도구 전용). 기준 PB-VISUAL-002 1단계 `f5f3690`. 상세: `docs/PB-VISUAL-002-R2.md`.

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

## PB-UI-009 · 전체 인터페이스 통일 및 선수 육성 경험 개선

2026-12-16 UTC · Godot 4.7.2.stable.official.ed1daf0bf, 클라우드 Linux 컨테이너, xvfb + OpenGL3. 기준 Build 36 `5ab2e9fca490ae45e2f8c9119489df00ef88841e`. 상세: `docs/PB-UI-009.md`.

| 실제 명령 또는 검증 | 결과 |
| --- | --- |
| `python3 tests/check_project.py` 및 `tests/*_test.gd` 전체(각각 `--check-only` 후 `godot --headless --path . --script res://tests/<name>.gd`), 최종 작업 트리 | PASS · 84개 통과(신규 `pb_ui_009_test` 포함), 0개 실패, check-only 실패 0건, `check_project.py` 통과 |
| 같은 전체 회귀 2회(개발 중) | 1회차 PASS · 84개 통과, 0개 실패, check-only 실패 0건(구단 성장 경쟁 줄·커리어 상대 이름 번역 수정 전). 2회차 83개 통과·1개 실패: `smoke_test.gd` "Duplicate filter did not show the repeated player." 원인은 영입 화면 `_purchase`가 매번 무작위 시드(`rng.randomize()`)로 팩을 뽑아, 뽑힌 선수가 보유 선수와 겹치지 않으면 중복 필터 검사가 실패하는 것이다. 영입·보관함 코드와 `smoke_test`는 Build 36과 같고 이번 변경과 관계없다. 단독 재실행 3회 모두 PASS. 테스트·영입 코드는 수정하지 않았다(고정 시드 원칙에 어긋나는 기존 문제로 보고) |
| `godot --headless --path . --script res://tests/pb_ui_009_test.gd` | PASS · `checks=2126 failures=0`. 코치 피드백 JSON 검증·문장 선택, 훈련 기록 형식 검증, 구단 훈련 3회(골드 1회씩 차감, XP·레벨·능력치가 성장 공식과 일치, 기록 1개씩 증가·카드와 일치, 그래프 점, 애니메이션 마지막 값 = 저장 값, 확인으로 닫힘, 다시 열어도 기록 유지), 기록 없는 이전 저장 정상·손상 기록은 백업 복구, 6개 창(360x800, 720x1280, 360x922, 600x720, 412x450, 540x720)에서 성장 결과(처음·끝까지 스크롤)·설정·저장 데이터·타격 연습 설정·진행의 화면 안 배치·가로 스크롤 없음·버튼 56 px 이상·로비 복귀, 커리어 아마추어(타일 전후 값, 결과 = 영수증, 그래프 = 저장된 훈련일, 다시 보기), 커리어 프로(기록 없는 PRO_V4 저장 로드, 기록 = 저장 상태, 상대 = 리그 슬롯, 재시작 후 유지, 손상 기록 백업 복구) |
| 개발 중 `pb_ui_009_test` 실패와 수정 | (1) 구단 복구 검사가 `_main` 해제 뒤에 실행되어 오류 → 해제 전으로 옮김. (2) 프로 손상 기록 복구 후 "기록 없음"을 기대했으나 백업에도 정상 기록이 있음 → 복구된 기록이 유효한지 검사하도록 수정 |
| `pb_ui_006_test` | PASS · 프로 훈련 후 `훈련 XP` 토스트 대신 `GrowthResult` 화면이 열리는지 검사하도록 바꿨다(의도한 변경으로 첫 실행 실패: "pro training advances one day and shows the receipt") |
| `career_test`, `career_pro_test`, `career_progress_test`, `career_season_test`, `build26_save_test`, `profile_store_test`, `save_compat_test`, `player_growth_test`, `pb_ui_007_test`, `pb_ui_008_test`(`checks=2452 failures=0`), `presentation_test` | PASS · 전체 회귀에 포함. 저장 복구·중복 방지·이전 저장 읽기 유지 |
| 빌드 간 저장 왕복: 임시 스크립트(작업 폴더, 커밋 안 함)로 새 빌드 `--phase=write`(새 구단 프로필 + PRO_V4 커리어, 각 훈련 1회) → Build 36 작업 트리(`5ab2e9f`) `--phase=old`(열기 + 각 훈련 1회) → 새 빌드 `--phase=reread` | PASS · Build 36: `Save loaded.`, 구단 Lv 1 XP 30 → 훈련 후 Lv 2 XP 60, 기록 1개 그대로, 프로 day 8 → 9, `pro.log` 1개 그대로. 새 빌드 재열기: `Save loaded.`, 골드 1000 → 900 → 800, 커리어 차단 없음 |
| `git diff --check 5ab2e9f`, Build 36 대비 `scripts/ui/lobby.gd lobby_button.gd lobby_action.gd lobby_theme.gd scenes/lobby scripts/ui/career_style.gd roster_kit.gd project.godot export_presets.cfg scripts/domain/player_growth.gd data/config`(기존 파일) 차이 | PASS · 공백 오류 없음, 보호 경로 차이 0줄. `career_pro.gd`는 `prepare()` 끝에 기록 추가만(훈련 규칙·수치 그대로) |
| 캡처: `xvfb-run -a -s "-screen 0 1440x2560x24" godot --path . --rendering-driver opengl3 --script res://tests/ui_009_capture.gd -- --capture-dir=<dir> --prefix=before/after`(수정 전은 Build 36 작업 트리), `tools/career/capture_career_ui.gd -- --out=<dir> --only=report_amateur,report_pro,home_pro_prep,training_result` | PASS · 수정 전 82장(Build 36), 수정 후 90장 + 커리어 수정 전 5장·수정 후 8장. 개발 중 캡처에서 타격 연습 시작 버튼 검색 실패(버튼 글자가 번역 키 `START PRACTICE`) → `START`로 검색, 연습 뒤로 가기 버튼 늘어남 → `SIZE_FILL`로 수정. 비교 13장 `docs/pb-ui-009/` |
| 영상: 임시 `override.cfg`(720x1280, 녹화 후 삭제·커밋 안 함) + `godot --path . --rendering-driver opengl3 --fixed-fps 30 --write-movie <file>.avi --script res://tests/ui_009_capture.gd -- --mode=video --only=growth,practice,settings,save`, 커리어 프로 훈련 임시 스크립트, ffmpeg `libx264 -crf 22 -pix_fmt yuv420p` 합본 | PASS · 29초(구단 훈련 2회와 성장 결과 스크롤, 타격 연습 시작, 설정, 저장 데이터) + 18초(커리어 프로 훈련 2회와 성장 결과), 합본 47초 720x1280. `override.cfg` 삭제 확인 |
| 실제 Android 기기(일반 휴대폰, 갤럭시 폴드 접힘·펼침, 분할 화면) | NOT RUN · Build 37 통합·실기기 검수 단계(별도 승인) |
| Android 내보내기·서명, APK 리소스 검사, Android CI 테스트 목록에 `pb_ui_009_test` 등록 | NOT RUN · Build 37 통합 범위(별도 승인) |

## PB-INTEGRATION-017 · Build 37

Godot 4.7.2.stable.official.ed1daf0bf, Linux 클라우드 환경. Build 36 위에 PB-UI-009를 fast-forward로 통합했다.

| 검증 | 결과 |
| --- | --- |
| `sha256sum -c`, `git bundle verify`, `git bundle list-heads` | PASS · 첨부 체크섬, Build 36 선행 커밋 및 UI-009 최종 커밋 일치 |
| `godot --headless --editor --import`, `python3 tests/check_project.py`, `git diff --check` | PASS · 프로젝트 임포트, 필수 파일과 설정, 공백 검사 |
| `tests/*_test.gd` 전체 및 통계 스크립트 3개 headless 실행 | 회귀 84개와 통계 3개가 종료 코드 0. 리그 UI 기능 검사는 통과했고, 기존 Build 36에서도 재현된 `league_art.gd:257` 삼각분할 오류 로그 1건을 남겼다. |
| `pb_ui_009_test.gd` | PASS · 2,127개 확인, 실패 0. 훈련 전후 실제 성장 기록, 저장 및 다시 열기, 같은 프레임 훈련 중복 입력과 커리어 같은 날 재훈련 차단을 확인했다. |
| Build 36에서 작성된 커리어 및 감독 프로필 사본 불러오기 | PASS · 커리어 시즌 3 및 완료 시즌 2개 유지, 커리어 파일 SHA-256 일치. 감독 모드 GOLD, 카드, 라인업과 경기 기록 유지 및 커리어 화면 진입 시 감독 데이터 독립성 확인. |
| `career_match_settlement_test.gd` | PASS · 경기 저장과 실패 후 재시도, 백업 경고, XP 중복 지급 방지 |
| Android 워크플로 YAML과 셸 문법, 서명 단계 비교 | PASS · UI-009 회귀 검사 등록, Build 36과 같은 서명 단계 사용 |
| Android APK 및 실기기 | APK 패키지, 리소스와 서명 확인 결과는 Actions 로그와 검수 자료에 기록한다. 휴대폰 업데이트 설치와 실제 폴드 화면은 실기기 검수 항목이다. |
