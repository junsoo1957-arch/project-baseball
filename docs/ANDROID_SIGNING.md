# Android 테스트 서명

GitHub Actions는 `ANDROID_TEST_KEYSTORE_B64`와 `ANDROID_TEST_KEYSTORE_PASSWORD`를 읽어 패키지 `com.junsoo1957arch.projectbaseball`에 서명한다. 지원 형식은 PKCS#12이고 키 별칭은 `project-baseball-test`다. 같은 키를 유지하는 동안 인증서 지문이 유지된다. Secrets가 비어 있으면 서명 단계가 누락된 Secret 이름을 표시하고 실패한다.

## Termux에서 한 번만 설정하기

```sh
pkg install openjdk-21 gh
gh auth login --hostname github.com --git-protocol https --web
```

아래 명령은 키를 Termux 앱의 개인 저장소에 만든다. `keytool`에서 테스트 키 비밀번호를 정하고 확인 입력한다. 다음 프롬프트에서도 같은 비밀번호를 입력한다. 입력 내용은 화면에 표시되지 않는다.

```bash
(
  set -euo pipefail
  umask 077
  repo=junsoo1957-arch/project-baseball
  key="$HOME/.project-baseball-signing/project-baseball-test.p12"
  mkdir -p "$(dirname "$key")"
  if [ ! -f "$key" ]; then
    keytool -genkeypair -storetype PKCS12 -keystore "$key" \
      -alias project-baseball-test -keyalg RSA -keysize 2048 \
      -validity 10000 -dname 'CN=Project Baseball Test'
  fi

  read -rsp '테스트 키 비밀번호: ' ANDROID_TEST_KEYSTORE_PASSWORD
  printf '\n'
  export ANDROID_TEST_KEYSTORE_PASSWORD
  keytool -list -storetype PKCS12 -keystore "$key" \
    -storepass:env ANDROID_TEST_KEYSTORE_PASSWORD \
    -alias project-baseball-test >/dev/null
  base64 -w0 "$key" | gh secret set ANDROID_TEST_KEYSTORE_B64 --repo "$repo"
  printf '%s' "$ANDROID_TEST_KEYSTORE_PASSWORD" |
    gh secret set ANDROID_TEST_KEYSTORE_PASSWORD --repo "$repo"
  unset ANDROID_TEST_KEYSTORE_PASSWORD
  gh secret list --repo "$repo"
)
```

같은 키와 비밀번호를 안전한 곳에 백업한다. Termux 삭제나 데이터 초기화 전에 백업이 필요하다. 자동 빌드 전에 두 Secret 이름이 목록에 있는지 확인한다. 키, Base64 문자열과 비밀번호를 Git·채팅·Artifact에 올리지 않는다.

## 업데이트 설치 및 데이터 확인

1. **Actions → Android APK**에서 새 서명 설정이 적용된 성공 빌드 두 건을 열고 각각 **Artifacts → project-baseball-android-arm64-debug**를 받는다. 실행 요약의 **Signing certificate SHA-256** 또는 ZIP의 `.cert-sha256` 값이 같은지 확인한다. APK 파일 자체의 SHA-256은 빌드마다 달라질 수 있다.
2. 첫 APK를 설치한다. 기기에 PB-002나 이전 임시 키 빌드가 있으면 기존 인증서와 일치할 때만 제자리 업데이트가 가능하다. 새 키와 다른 인증서라면 필요한 데이터를 먼저 백업하고, 전환을 결정한 뒤 기존 앱을 삭제해 첫 고정 서명 APK를 설치한다. 삭제하면 앱 내부 데이터는 지워진다.
3. 저장 기능이 있는 빌드에서는 재확인할 수 있는 저장 데이터를 만들고 앱을 닫는다. 두 번째 APK를 열어 **업데이트**를 선택한다. 중간에 앱을 삭제하지 않는다. 설치 후 앱을 열어 저장값을 확인한다. 두 번째 APK의 버전 코드는 첫 번째와 같거나 높아야 한다.
4. 현재 환경 테스트 앱에는 게임 저장 기능이 없다. 지금은 업데이트 설치와 **SYSTEM CHECK** 응답을 확인할 수 있으며, 게임 저장 데이터 유지는 저장 기능이 구현된 뒤 검증한다.
