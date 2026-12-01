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

PB-002에서 엔진 버전에 맞는 Godot 내보내기 템플릿, Godot이 지원하는 JDK, Android SDK를 구성합니다. Godot Android 내보내기 프리셋으로 디버그 APK를 생성한 뒤 스마트폰으로 내려받아 설치합니다. 설치 시 Android가 요청하면 해당 파일을 연 앱의 설치 권한을 승인합니다. 앱을 열어 세로 화면과 버튼 응답을 확인하고 기기 모델, Android 버전, 결과를 기록합니다. Google Play 등록과 릴리스 서명은 이후 작업입니다. [Godot Android 내보내기 안내](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html)
