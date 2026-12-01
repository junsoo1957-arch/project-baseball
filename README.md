# PROJECT BASEBALL

Android용 오프라인 세로형 야구 감독·구단 육성 게임입니다. 현재 버전은 `0.0.1-dev`이며 Godot 4.7.2와 GDScript를 사용합니다. PB-001 화면에서 **SYSTEM CHECK**를 누르면 **System check passed.**가 표시됩니다.

## 실행

Godot 프로젝트 관리자에서 `project.godot`을 가져온 뒤 F6 대신 프로젝트 실행 버튼(F5)을 눌러 메인 화면을 엽니다. 터미널에서 확인하려면 저장소 루트에서 실행합니다.

```sh
godot --headless --path . --editor --import
godot --headless --path . --quit-after 3
godot --headless --path . --script res://tests/smoke_test.gd
python3 tests/check_project.py
git diff --cached --check
```

[개발 순서](docs/TASKS.md) · [게임 기획](docs/GDD.md) · [기술 설계](docs/TECH_SPEC.md) · [밸런스](docs/BALANCE.md) · [검증 기록](docs/TEST_PLAN.md) · [변경 이력](docs/CHANGELOG.md)

## Android에서 확인하기

PB-002의 ARM64 테스트 APK는 Android 7.0(API 24) 이상을 대상으로 합니다. APK를 스마트폰의 다운로드 폴더에 저장하고 파일을 엽니다. Android가 요청하면 파일을 연 앱에 **이 출처 허용**을 켠 다음 **설치 → 열기**를 누릅니다. 앱이 세로로 열리고 **SYSTEM CHECK**를 누르면 **System check passed.**가 표시되는지 확인합니다. 기기 모델과 Android 버전, 실행 결과를 기록합니다.

빌드 환경에는 Godot 4.7.2와 일치하는 Android 내보내기 템플릿, JDK 21, Android SDK Build-Tools 및 Platform-Tools가 필요합니다. Godot 편집기의 Android 내보내기 설정에 로컬 JDK와 SDK 경로를 지정합니다. Gradle을 사용하지 않는 기본 템플릿 내보내기입니다.

```sh
mkdir -p build
godot --headless --path . --export-debug "Android Debug" build/project-baseball-PB-002.apk
apksigner verify --verbose build/project-baseball-PB-002.apk
```

배포한 테스트 APK는 Cloud에서 생성한 별도의 디버그 키로 최종 서명했습니다. 같은 패키지의 다른 서명 빌드에서 이 APK로 바꿀 때 Android가 업데이트를 거부하면, 필요한 앱 데이터를 먼저 백업한 뒤 기존 테스트 앱을 삭제하고 설치합니다. Google Play 등록과 릴리스 서명은 이후 작업입니다. [Godot Android 내보내기 안내](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html)
