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
