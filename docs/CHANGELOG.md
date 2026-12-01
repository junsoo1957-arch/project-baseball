# 변경 이력

## INFRA-002 · 2026-12-01 KST

- GitHub Actions에서 등록된 PKCS#12 테스트 키로 APK를 서명하도록 변경했다.
- 누락된 서명 Secret을 보고하고, APK 체크섬과 함께 공개 서명 인증서 지문을 제공한다.
- Termux 키 생성, Secrets 등록 및 앱 업데이트 검증 절차를 문서화했다.

## INFRA-001-FIX · 2026-12-01 KST

- GitHub Actions의 SDK 준비 단계에서 Google Command-line Tools 12.0을 다운로드하고 SHA-256을 검증하도록 변경했다.
- sdkmanager 경로와 버전을 확인하고, SDK 라이선스와 APK 빌드에 필요한 도구를 구성한다.

## INFRA-001 · 2026-12-01 KST

- GitHub Actions에서 main 업데이트와 수동 실행으로 ARM64 Android 디버그 APK를 빌드하는 워크플로를 추가했다.
- 기존 테스트, APK 서명·정렬·무결성 및 SHA-256 검증을 빌드에 포함하고 APK와 체크섬을 7일간 보관하도록 설정했다.
- 스마트폰 다운로드, 오류 로그 확인, 무료 러너와 디버그 서명 운영 방법을 문서화했다.

## 0.0.1-dev · PB-002 · 2026-12-01 KST

- ARM64 디버그 APK 프리셋과 Android 내보내기에 필요한 ETC2/ASTC 가져오기 설정을 추가했다.
- 공식 Android 템플릿으로 디버그 APK를 내보내고 로컬 디버그 키로 서명한 뒤 APK 무결성, 서명, 정렬 및 매니페스트를 확인했다.
- 스마트폰 설치 절차와 테스트 결과를 기록했다. 물리 기기 검증은 대기 중이다.

## 0.0.1-dev · PB-001 · 2026-12-01 UTC

- 프로젝트 소개, 개발 원칙, GDD v0.2, 계층별 기술 설계, 개발 순서, 초기 밸런스 가설 및 테스트 기록을 추가했다.
- Godot Compatibility 프로젝트와 세로형 720 × 1280 기본 UI 및 SYSTEM CHECK 버튼을 추가했다.
- 프로젝트 폴더, Git 제외 규칙 및 여섯 가지 초기 JSON 설정을 추가했다.
- Godot headless UI 테스트와 Python 표준 라이브러리 기반 파일·JSON 검사를 추가했다.
