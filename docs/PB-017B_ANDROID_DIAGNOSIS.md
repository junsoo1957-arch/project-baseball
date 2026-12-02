# PB-017B Android 설치 조사

GitHub Actions에서 내려받은 두 원본 APK에 대해 APK 체크섬, 패키지, 버전, 서명 인증서와 ZIP 정렬을 검사했다.

| 빌드 | GitHub 실행 | 커밋 | APK 버전 | Android 빌드 번호 |
| --- | --- | --- | --- | ---: |
| PB-017A | [#20](https://github.com/junsoo1957-arch/project-baseball/actions/runs/46811569962) | c2a5dc2efb24bd181ec8899825c2e8c64a6f4bd7 | 0.0.16-dev | 16 |
| PB-017B | [#21](https://github.com/junsoo1957-arch/project-baseball/actions/runs/46842135232) | 6c9abd3cbec11a40ddfab0e02aceb76bfa5b0691 | 0.0.17-dev | 17 |

공통 패키지는 `com.junsoo1957arch.projectbaseball`이고, 인증서 SHA-256은 `b5f0a0a4030ec8d7ca0168844ac7c20c940656a0e086423d0d0622b4386a20f6`이다. #21 APK 자체의 SHA-256은 `1bebe24f303eeded06a6561f2a5380efcd8e6bd077d397efab8ccd5d4d2c63ab`이다.

#21 APK에는 스윙 9장의 Godot 텍스처와 로더 코드가 들어 있다. APK에서 직접 추출한 게임 파일로 Linux Godot에서 타격 씬과 512×512 이미지 9장을 로드했다. 이 타격 화면은 신규 텍스처를 사전 로드하며 이전 도형 타자로 전환하는 코드가 없다. PB-017B의 버전은 당시 설정의 접힌 개발 도구에 있었다. Android 스마트폰 자체의 설치 상태와 XAPK Installer 오류는 재현하지 못했다.

설치 확인은 #21 Artifact ZIP을 일반 압축 해제로 푼 뒤 내부 APK를 Android 기본 설치 프로그램으로 열어 **업데이트**를 선택한다. 기존 앱 삭제와 데이터 초기화는 하지 않는다. 업데이트가 실패한다면 Android 기본 설치 프로그램의 오류 전문과 기존 앱의 앱 정보 버전을 확인한다. APK 파일의 체크섬 통과는 파일 무결성을 보증하며 앱 설치 성공은 별개다.

진단 패치 0.0.17.1-dev/18부터 설정 상단에 버전, Android 빌드 번호, 실행 번호·시도 번호 및 커밋을 표시한다. 워크플로가 체크아웃 SHA·Android 버전·신규 아트 12개를 서명된 APK에서 확인하고 APK 안팎에 빌드 정보를 남긴다. 기존 패키지와 고정 서명 키, 게임 데이터는 유지한다.
