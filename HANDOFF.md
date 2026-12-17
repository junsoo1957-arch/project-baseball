# PROJECT BASEBALL 인수인계

## PB-INTEGRATION-017 · Build 37

- 기준은 Build 36 `5ab2e9fca490ae45e2f8c9119489df00ef88841e`이며 `pb-integration-017`에 PB-UI-009 `2a2c910`을 통합했다.
- 기존 구단·선수 커리어 저장을 이어서 사용한다. 성장 그래프의 신규 훈련 기록은 실제 저장 완료 시점부터 쌓인다.
- Android ARM64 Build 37 / `0.0.34-dev`에 기존 패키지 ID `com.junsoo1957arch.projectbaseball` 및 Actions 고정 서명 설정을 사용한다. 실행 결과와 검수 기록은 전달자료에서 확인한다.

## PB-INTEGRATION-016 · Build 36

- 통합 브랜치 `pb-integration-016`은 Build 35 `fb1a068516bfd983a2ed27b8e59ab1166a6b8a12`에서 시작했다. 스토리 `ab1f682`와 UI-008·VISUAL-002 이력을 포함한 `f7c01d3`를 병합했다.
- Android ARM64 Build 36 / `0.0.33-dev`는 기존 패키지 `com.junsoo1957arch.projectbaseball`과 Actions 고정 서명 단계를 사용한다. 로컬 내보내기, 회귀 및 실행 영상은 검수 ZIP에서 확인한다.
- Android 업데이트 검수는 Build 35 기존 저장본에서 시작한다. 로비와 관리 화면, 커리어 대사 재개, 실제 직접 타격과 자동 경기, 폴드 접힘·펼침 및 분할 화면을 확인한다.

## PB-INTEGRATION-015 · Build 35

- 통합 브랜치는 `pb-integration-015`이며 Build 34의 `c378e120638312f58c8748c8201c532a32e99acc`에서 시작했다. PB-CAREER-007의 `f877f10`과 PB-UI-007 `84fe986`을 포함한 R2의 `e87b9e5`를 병합했다.
- 로비 원화와 기존 메뉴 경로, 터치 스크롤과 커리어 프로필 접기, 경기 HUD 및 대화 개선을 적용했다. 커리어 경기의 실제 저장 결과를 구분해서 표시하고 기존 경기 결과를 다시 저장할 수 있다. 이전 경기 엔진, 저장 형식과 감독 프로필은 이어서 사용한다.
- Android ARM64 Build 35 / `0.0.32-dev`의 패키지 ID는 `com.junsoo1957arch.projectbaseball`이다. 로컬 APK 검증 결과는 검수 ZIP에 기록한다. 기존 Actions 고정 서명으로 빌드한 뒤 Build 34에서 업데이트 설치와 Android 실제 터치·스크롤을 검수한다.

## PB-INTEGRATION-014 · Build 34 선수 커리어 UI

- pb-integration-014는 Build 33의 213827068d48bcde41c48ee7c96a6a3fd0aee205에서 PB-UI-006의 18a722d731c1e0698ec91bf0aeac9c316d8e46b0과 PB-UI-006-R2의 8b24eb833cd566a713d75529ca802fb4f44b7c2d를 병합했다.
- 선수 커리어에서 새 홈·대화·경기 준비·기록·계약 화면을 사용한다. 검수용 수치 표기와 기존 임시 선수 외형을 유지한다.
- Build 33의 기존 시즌 3 저장본과 v3~v5 테스트 저장을 검증했다. 실제 선수·계약·시즌·성장·경기 기록의 저장 규격과 감독 모드 및 경기 엔진은 Build 33과 동일하다.
- Android Build 34 / 0.0.31-dev, ARM64, com.junsoo1957arch.projectbaseball을 사용한다. 로컬 내보내기, 출처 및 리소스 결과는 검수 ZIP에 기록하며 기존 고정 서명 Actions 설정은 유지한다.

## PB-INTEGRATION-013 · Build 33 커리어 통합 검수

- pb-integration-013의 통합 기준은 Build 32의 00db2fd32a923d995e862818f3a73c6a4421649b다. PB-CAREER-004~006 최종 입력 b6136626679e41d14076a4933b69c9344eec3b9c까지의 세 커밋을 병합했다.
- 드래프트 및 프로 입단부터 주전 경쟁, 첫 공식 경기, 결산, 재계약, 다음 시즌까지 연결된다. Build 32의 D7 저장본에서 선수와 아마추어 기록을 보존하며 저장 버전 6으로 진행하는 흐름을 검증했다.
- Android ARM64 Build 33 / 0.0.30-dev로 내보냈다. 기존 패키지 com.junsoo1957arch.projectbaseball과 Actions 고정 서명 경로를 유지했다. 로컬 APK 검증에는 서명 없는 내보내기를 사용했다.
- PB-3D-001~003, ANIM-007, VISUAL-001은 통합 범위에서 제외했다. 고정 인증서 확인과 Android 실기기 업데이트 검수는 별도 배포 승인 후 필요하다.

## PB-CAREER-006 · EP.12~13 검수 브랜치

- pb-career-006은 PB-CAREER-005 커밋 3011943a26b72424d6f2024a68ad30b1cf8a65ce에서 시작했다.
- 기존 LeagueSeason과 AutoMatch를 커리어 저장에서 별도로 사용한다. 5개 구단은 홈·원정 20경기를 치르며, 평가 중에는 주인공 없이 구단 일정이 진행된다. 1군 공식 경기와 개인 기록은 같은 경기 결과로 저장한다.
- 신인 자격은 검수 로스터 등록, 이전 공식 출전, 역할별 최소 표본을 기준으로 검증한다. 타자 가중치는 출루와 홈런, 투수 가중치는 탈삼진과 아웃에 기준 비율을 적용한다. 카일과 차도현은 검수 로스터의 실제 공식 기록만 공개한다.
- 기존 다년 계약은 약정 연봉을 유지한다. 만료 시즌의 확정 성적으로 재계약을 제안하고 수락한 계약은 다음 시즌 개막에 적용한다. 거절 뒤에는 새 입단 테스트에서 다시 평가한다.
- 커리어 버전 5의 프로 경기 기록은 통산에 남고, 첫 완결 시즌은 새 공식 일정부터 집계한다. 등록·미데뷔·시상·재계약·시즌 전환은 별개로 저장한다. 기존 계약금 예약만 보존하고 새 지급 처리를 추가하지 않았다.
- 타자의 직접 조작은 기존 엔진의 홈 타석 범위에서 지원한다. 프로 공식 원정 경기와 투수 등판은 자동으로 진행한다. 더 긴 시즌, 공식 2군, FA와 이적은 후속이다.

## PB-CAREER-005 · EP.09~11 검수 브랜치

- pb-career-005는 PB-CAREER-004 커밋 ffc8bb8eb38c2308e06de7394cedf6cffea77f8c에서 시작했다. 공식 기획 마스터 v0.9의 EP.09~11을 기준으로 했다.
- 프로 일정은 준비일과 경기일을 반복한다. 준비일에는 집중·균형 훈련 또는 휴식을 선택한다. 포지션별 경기 기록과 기존 선발의 능력, 준비 상태에 따라 육성·1군 후보·선발 경로가 열린다. 선발의 최근 공식 성적이 기준에 계속 미달하면 육성 일정으로 재배치한다.
- 1군 후보 등록과 실제 출전을 구분한다. 데뷔 카드는 최종 확정된 첫 공식 타석 또는 투수 상대 타자 기록으로만 생성한다. 결과가 저장된 후에는 앱 재실행, 기록 열람, 강등으로 데뷔가 다시 생성되지 않는다.
- 강태웅(빅베어)의 공개 자료와 선택형 신인 교육 참석 기록을 따로 보관한다. 소속과 관계 수치에 임의 변경을 가하지 않는다.
- 커리어 저장 버전 5에서 기존 선수·계약·아마추어 기록을 보존한다. 미완료 경기를 중단하면 재실행 후 같은 일정과 시드로 경기 시작부터 진행한다.
- 1군 경기에는 커리어 전용 일정과 검수 로스터를 사용한다. 감독 모드 리그, 공식 2군 리그, 시즌 결산·롤오버, 급여 지급은 분리된 범위다. 직접 조작은 타격만 지원한다.

## PB-CAREER-004 · EP.07~08 검수 브랜치

- 작업 브랜치 pb-career-004는 Build 32 / pb-integration-012의 00db2fd32a923d995e862818f3a73c6a4421649b에서 시작했다.
- D7의 검증 가능한 실제 경기 기록을 역할별로 합산한다. 검수용 합격선과 포지션 수요를 적용하고, 복수 구단이 해당 포지션을 원하면 저장 시드를 사용한다. 주인공의 지명 및 제안만 기록한다.
- 거절·만료·미지명 이후의 입단 테스트는 신규 경기 일정이다. 테스트 기록은 별도 보관하며 기존 D7 결과와 아마추어 누적 전적을 보존한다.
- 계약 수락 시 소속과 계약을 함께 저장한다. EP.08의 구단 인사, 공용 유니폼 미리보기, 감독 인사를 마치면 프로 홈이 열린다. 선수단 세부 배치, 프로 데뷔, 연봉 및 계약금 실제 지급은 후속 정책 승인 대상이다.
- Build 32 커리어 저장본은 버전 4로 마이그레이션한다. 감독 모드 저장과 경기 판정은 기존 방식대로 유지된다. Android 버전과 서명 설정은 Build 32 상태다.

## PB-INTEGRATION-011 · Build 31 실기기 검수용

- Build 30 `3a72bc6` 위 PB-GAMEPLAY-004 `433d020`과 PB-UI-004 `2f2968b`를 `pb-integration-011`에서 병합했다. 변경 이력과 테스트 계획의 두 충돌은 양쪽 기록을 함께 유지했다.
- 로비의 새 배치·대표 타자 대기 동작과 직접 타격의 투구 릴리스·카메라·효과를 이어서 검수할 수 있다. 저장·판정·선수 데이터·시그니처 원화는 기존 Build 30 기준이다.
- `versionCode=31`, `versionName=0.0.28-dev`, Android ARM64, 패키지 `com.junsoo1957arch.projectbaseball`. 기존 Actions Secrets와 키 별칭을 사용한다. 실기기에서는 Build 30과 인증서가 일치하는 Build 31을 업데이트 설치한 후 기존 데이터와 로비·타격 동작을 검수한다.

## PB-INTEGRATION-010 · Build 30 실기기 검수용

- 기준 커밋은 `d58687549c938ffedb5045bcef6b5529ec196b9f`이고 작업 브랜치는 `pb-integration-010`이다. 직접 경기와 타격 연습에서 일반 타자는 R3 합본 6자세를 사용한다. 새 그림은 공통 네이비 검수복이며 중간 자세는 저해상도 후보다.
- 시그니처 선수 6명은 기존 표시 분기를 유지한다. PB-GAMEPLAY-003의 투구·타구 표시와 타격 연출을 포함한다. 경기 판정·저장 코드는 Build 29와 동일하다.
- `versionCode=30`, `versionName=0.0.27-dev`, `com.junsoo1957arch.projectbaseball`, Android ARM64. 고정 서명은 기존 GitHub Actions Secrets 및 키 별칭을 사용한다.
- 실기기에서는 Build 29 앱이 설치된 상태에서 같은 인증서로 서명된 Build 30을 업데이트 설치한다. 기존 전적·선수·재화, 일반 타자 6자세, 앙코르와 다른 시그니처 동작, 타격·투구 표시를 확인한다. 최종 그래픽 승인과 실기기 검수는 별도 단계다.

점검일 2026-12-09 (KST) · 대상 Android ARM64 · 개발 도구 Godot 4.7.2.
기준은 오프라인 싱글플레이 프로토타입의 승인 GDD v0.2 P0다. 이후 구현된 P1 일부는 별도로 기록한다.

## PB-INTEGRATION-007 신규 2.5D 타격·투구 시스템 통합 빌드(Build 27) · 2026-12-09 (KST)

- **승인**: PB-ANIM-003-R2(`d8b50c5`)와 PB-ANIM-004-R1(`f573533`) 시각 검수 조건부 승인, 추가 원화 없이 실제 게임 통합(사용자, 2026-12-09).
- **브랜치**: 로컬 `pb-integration-007`. 기준은 PB-ANIM-004-R1 `f573533`이고, 그 위에 이 작업의 커밋 하나를 더했다.
  - 이 커밋의 SHA는 전달 ZIP의 `README.md`와 번들의 `pb-integration-007` 참조에 있다(커밋이 자기 SHA를 담을 수 없다).
  - 원격 푸시와 main 병합은 하지 않았다.
- **이 빌드에 들어 있는 것**: 직접 타격·연습의 2.5D 타자(앙코르 최종 리그, 그 밖은 공통 임시 외형)와 2.5D 공통 투수(3D 로봇 대체), 투구–판정 시계 동기화, 결과별 햅틱(진동 설정, 자동 경기 제외). 자세한 내용은 [docs/PB-INTEGRATION-007.md](docs/PB-INTEGRATION-007.md).
- **버전**: `versionCode` 26 → 27, `versionName`·`config/version` `0.0.23-dev` → `0.0.24-dev`. 패키지 ID `com.junsoo1957arch.projectbaseball`, `package/signed=true`, ARM64, 워크플로 고정 서명 단계(Secrets 이름 포함)는 그대로다. Build 26 위에 업데이트로 설치된다.
- **워크플로**: Android 테스트 단계에 `tests/build26_save_test.gd`(60초)를 더했다. 그 밖의 트리거·서명·내보내기 단계는 그대로다.
- **GitHub 반영과 APK 빌드**(휴대폰 Termux, 사용자가 직접 실행). 이 환경에는 Android SDK와 서명 키가 없어 APK를 만들지 않았다. 기존 GitHub Actions 절차를 쓴다.
  1. 처음 한 번만: `pkg install -y git unzip` 그리고 `termux-setup-storage`
  2. 압축을 풀고 SHA-256을 확인한다. 끝에 `OK`가 나와야 한다.

     ```sh
     mkdir -p ~/pb007 && unzip -o ~/storage/downloads/PB-INTEGRATION-007-download.zip -d ~/pb007
     cd ~/pb007/PB-INTEGRATION-007 && sha256sum -c PB-INTEGRATION-007.bundle.sha256
     ```

  3. 저장소에 브랜치를 넣는다.
     - 기존 클론이 있으면:

       ```sh
       cd ~/project-baseball && git bundle verify ~/pb007/PB-INTEGRATION-007/PB-INTEGRATION-007.bundle && git fetch ~/pb007/PB-INTEGRATION-007/PB-INTEGRATION-007.bundle pb-integration-007:pb-integration-007
       ```

     - 클론이 없으면:

       ```sh
       cd ~ && git clone -b pb-integration-007 ~/pb007/PB-INTEGRATION-007/PB-INTEGRATION-007.bundle project-baseball
       cd ~/project-baseball && git remote set-url origin https://github.com/junsoo1957-arch/project-baseball.git
       ```

  4. `git rev-parse pb-integration-007`가 README의 SHA와 같은지 확인한다. 같으면 `git push -u origin pb-integration-007`로 이 브랜치만 올린다. main에는 올리지 않는다.
  5. **Actions → Android APK → Run workflow → Branch: pb-integration-007**(또는 `gh workflow run android-build.yml --ref pb-integration-007`)
- **빌드 뒤 확인**
  - 아티팩트의 `.cert-sha256`이 Build 26 APK 인증서와 같은지, `.build.json`의 `version_code`가 27이고 `commit`이 README의 SHA인지 확인한다.
  - 기존 앱을 지우지 않고 업데이트 설치한다. 설정 화면에 `개발 버전 0.0.24-dev · Android 빌드 번호 27`이 보이고, 로비의 GOLD·보관함·XP·리그 기록·장비가 그대로인지 확인한다.
- **실기기 검수 순서**(모두 NOT RUN)
  1. 타격 연습: 투수 몇 명을 바꿔 가며(외형 A/B, 시그니처 투수는 높은 다리 들기) 투구–공 발사 시점, 공이 손에서 하나만 보이는지, 타자 준비·스트라이드·컨택·팔로스루를 본다.
  2. 직접 경기(수동): 앙코르 타석과 일반 타자 타석, 구단 색(타자 = 공격, 투수 = 수비), 홈런 컷인, 빠른 연속 탭
  3. 진동: 설정에서 진동 ON → 파울·안타·퍼펙트·홈런 세기 차이, 시그니처 펄스. OFF → 진동 없음. 자동 경기 홈런 → 진동 없음
  4. 자동 경기 1·2·4배속, 오프라인 보상 수령, 리그 다음 경기
  5. 설정 → Developer tools → `DEV · 캐릭터 체험·검수` → `투구·타격 반복`(타자: 앙코르, 투수: 시그니처 투수)
  6. 프레임: 직접 타격 중 끊김, 발열
- **결과 기록**: 전체 회귀, 다이제스트, 성능, 저장 호환, 패키지 검사, 번들 복원은 [테스트 계획](docs/TEST_PLAN.md)의 PB-INTEGRATION-007 절. APK 빌드와 실기기 검수는 GitHub 반영 뒤 진행한다(NOT RUN).

## PB-ANIM-002-R2 앙코르 B01 원화 사전 검수와 명세 R2 개정 · 2026-12-08 (KST)

- **승인**(사용자): B01 검수 결과와 명세 변경 제안
  - 키 약 900px, 고정 발 정렬, 발 간격 수정
  - 공식 디자인 유지, 타격 전체 전신 프레임 연결
  - 중립 조명, 구단 색 마스크 규격 유지
- **명세 R2 개정 결과물**
  - `docs/PB-ANIM-002-R1_ART_SPEC.md`(R2 개정)
  - `docs/PB-ANIM-002-R1_GPT_PROMPTS.md`(R2 최신판, R1 지시문 대체)
  - `prototypes/anim_002/art_guides.gd` R2 가이드
  - 참조 ZIP `PB-ANIM-002-R2-art-reference.zip`(R1 ZIP 대체): 전달본에만 있다
- **다음 단계**: 사용자가 R2 지시문으로 B01을 다시 만들어 검수를 요청한다. 이후 B02~B09, 투수(D1·D2 결정 뒤) 순서다.


- **브랜치**: 로컬 `claude/pb-anim-002-art-spec`(R1 커밋 위). 원격 푸시와 main 병합은 하지 않았다.
- **판정**: 조건부 불합격 → B01 재생성 권장
  - 좋은 점: 화풍, 후면 3/4 시점, 실제 투명 배경, 첼로 배트
  - 다시 그려야 하는 점: 디자인 차이(장갑·리본·땋은 머리·빨간 소매), 보랏빛 조명, 넓고 발끝이 벌어진 자세, 몸 밖의 손
- **결과물**
  - `docs/PB-ANIM-002-R2_B01_REVIEW.md`: 항목별 검수, 좌표 표, 가공 절차, B02~B09 수정 사항, 명세 개정 제안
  - `docs/pb-anim-002-r2/`: 디자인 대조, 알파 확인, 좌표 겹침 그림
  - `docs/PB-ANIM-002-R1_GPT_PROMPTS.md`의 "R2 수정 지시" 절: 붙여 넣을 GPT 문장
- **다음 단계**
  1. 사용자가 R2 지시로 B01을 다시 만들어 검수를 요청한다.
  2. B01 승인 뒤 B02~B09를 만든다.
  3. 명세 개정 제안(8절) 승인 여부를 정한다. 승인되면 R1 명세·가이드에 반영한다.
  4. 가공(투명 RGB 정리·정규화·마스크)과 경기 통합은 원화 승인 뒤 별도 작업으로 한다.

## PB-ANIM-002-R1 투구·타격 전신 키 포즈 아트 제작 명세 · 2026-12-08 (KST)

- **PB-ANIM-002 검수 결과**(사용자)
  - 승인: 하이브리드 C, 가감속, 관절 순차 작동, 타격 이펙트, 카메라 개선 방향, 3D 투수의 2D 전환
  - 미승인: 프로토타입 시각 품질("평면 종이 인형 느낌")
  - 결정: 핵심 투구·타격 순간에 전신 키 포즈 스프라이트 교체를 함께 쓴다
- **브랜치**: 로컬 `claude/pb-anim-002-art-spec`(기준 `c881737`). 원격 푸시와 main 병합은 하지 않았다.
- **결과물**
  - `docs/PB-ANIM-002-R1_ART_SPEC.md`: 명세 1~8항과 결정 필요 사항
  - `docs/PB-ANIM-002-R1_GPT_PROMPTS.md`: GPT 지시문
  - `docs/pb-anim-002-r1/`: 포즈 가이드 모음, 피벗 배치도, 부품 피벗 그림
  - 참조 ZIP `PB-ANIM-002-R1-art-reference.zip`: 전달본에만 있다
- **결정 대기**
  - D1: 2D 투수 외형. 권장은 기본 투수(구단 색 교체형), 대안은 앙코르 투구 세트.
  - D2: 제작 순서. 권장은 앙코르 타격 9장 → 검수 → 투수 8장.
- **다음 단계**
  1. 사용자가 GPT로 원화를 제작하고 승인한다.
  2. 마스크 생성, 실제 앵커 기록(`keyframes.json`), 프레임–리그 연결, 실전 통합을 별도 작업으로 진행한다.
  3. 원화 승인 전에는 애니메이션 추가 구현과 경기 통합을 하지 않는다.

## PB-ANIM-002 야구 애니메이션 품질 재설계(프로토타입) · 2026-12-08 (KST)

- **배경**: Build 26 실기기 검수에서 개발자 체험 메뉴와 앙코르 표시는 승인, 투구·타격 애니메이션은 불합격("어색하고 역동적이지 않다, 투수가 로봇 같다, 연습 모드 차이 없음").
- **브랜치**: 로컬 `claude/pb-anim-002-motion-redesign`(기준 `422b6d0`). 원격 푸시와 main 병합은 하지 않았다. 정확한 커밋 SHA는 전달 ZIP의 `README.md`에 있다.
- **결과물**: `docs/PB-ANIM-002_MOTION_REDESIGN.md`(참고 자료 접근 결과, 현재 구조 문제, A/B/C 비교, 키 포즈표, 실행 방법, 추가 그림 목록), `docs/pb-anim-002/` 키 포즈·비교 시트. 영상은 전달 ZIP에만 있다.
- **프로토타입**: `prototypes/anim_002/` 독립 화면. 경기·직접 타격·연습·자동 경기 코드와 연결하지 않았다. Android 내보내기에서 `prototypes/*`를 제외하고 패키지 검사가 이를 확인한다.
- **바꾸지 않은 것**: 판정 엔진·확률, 입력 타이밍, 저장 데이터, versionCode 26, 앙코르 공식 디자인, 기존 리그·클립·3D 투수.
- **참고 자료**: YouTube 영상과 참고 게임 화면은 작업 환경에서 접근하지 못해 분석하지 않았다. 사용자 녹화 영상이나 0.25배속 키 프레임 캡처를 받으면 키 포즈 타이밍을 대조한다.
- **다음 단계(사용자 승인 필요)**: 영상·시트 시각 검수 → 방향 승인 시 하이브리드(C) 확정, 추가 그림 범위와 3D 투수 2D 교체 여부 결정 → 그 다음에 경기 통합 작업을 별도 ID로 진행.

## PB-INTEGRATION-006 개발자 체험 모드·애니메이션 통합 빌드 · 2026-12-08 (KST)

- **승인**: PB-DEV-001(`8f64a49`)과 PB-ANIM-001(`72a60d1`) 구현 결과가 승인되었다(사용자, 2026-12-08).
- **브랜치**: 로컬 `pb-integration-006`. 기준은 PB-ANIM-001 `72a60d1`이고, 그 위에 이 작업의 커밋 하나를 더했다.
  - 이 커밋의 정확한 SHA는 전달 ZIP의 `README.md`와 번들의 `pb-integration-006` 참조에 있다. 커밋이 자기 SHA를 담을 수 없어서 이 문서에는 적지 않았다.
  - 원격 푸시와 main 병합은 하지 않았다.
- **바꾼 것**(승인 사항만)
  - `export_presets.cfg`의 `version/code`: 25 → 26. Build 25 위에 업데이트로 설치된다.
  - `tests/presentation_test.gd`: 설정 화면 빌드 번호 기대값 25 → 26(이전 버전 코드 변경과 같은 수정)
- **바꾸지 않은 것**
  - 패키지 ID `com.junsoo1957arch.projectbaseball`, `versionName` `0.0.23-dev`, ARM64, `package/signed=true`
  - 워크플로 고정 서명 단계(PKCS12, 별칭 `project-baseball-test`, Secrets 이름), 트리거, 테스트 단계
  - 게임 기능, 디자인, 저장 구조. 3D 투수의 2D 교체는 후속 작업으로 보류했다.
- **이전 절의 보류 사항 처리**: PB-DEV-001 절의 "결정 필요"(Build 25와 같은 versionCode)와 PB-ANIM-001 절의 versionCode 보류는 이번 26으로 해결했다. 원격 반영은 아래 절차대로 사용자가 이 브랜치만 올린다.
- **이 빌드에 들어 있는 것**: PB-INTEGRATION-005(Build 25) 이후의 PB-DEV-001 개발자 체험·검수 메뉴와 PB-ANIM-001 투구·타격·포구 애니메이션
- **GitHub 반영과 APK 빌드**(휴대폰 Termux, 사용자가 직접 실행)
  1. 처음 한 번만 실행한다. 전달 ZIP은 휴대폰 다운로드 폴더에 받는다.

     ```sh
     pkg install -y git unzip
     termux-setup-storage
     ```

  2. 압축을 풀고 SHA-256을 확인한다. 끝에 `OK`가 나와야 한다.

     ```sh
     mkdir -p ~/pb006 && unzip -o ~/storage/downloads/PB-INTEGRATION-006-download.zip -d ~/pb006
     cd ~/pb006/PB-INTEGRATION-006 && sha256sum -c PB-INTEGRATION-006.bundle.sha256
     ```

  3. 저장소에 브랜치를 넣는다.
     - 기존 클론이 있으면 번들을 검사한 뒤 가져온다. `git bundle verify`는 저장소 안에서만 실행된다.

       ```sh
       cd ~/project-baseball && git bundle verify ~/pb006/PB-INTEGRATION-006/PB-INTEGRATION-006.bundle && git fetch ~/pb006/PB-INTEGRATION-006/PB-INTEGRATION-006.bundle pb-integration-006:pb-integration-006
       ```

     - 클론이 없으면:

       ```sh
       cd ~ && git clone -b pb-integration-006 ~/pb006/PB-INTEGRATION-006/PB-INTEGRATION-006.bundle project-baseball
       cd ~/project-baseball && git remote set-url origin https://github.com/junsoo1957-arch/project-baseball.git
       ```

  4. `git rev-parse pb-integration-006`가 README의 SHA와 같은지 확인한다. 같으면 `git push -u origin pb-integration-006`로 이 브랜치만 올린다. main에는 올리지 않는다.
  5. 다음 둘 중 하나로 빌드를 실행한다.
     - GitHub 앱 또는 웹: **Actions → Android APK → Run workflow → Branch: pb-integration-006**
     - Termux에 `gh`가 로그인되어 있으면: `gh workflow run android-build.yml --ref pb-integration-006`
- **빌드 뒤 확인**
  - 아티팩트 `project-baseball-android-arm64-debug`의 `.cert-sha256`이 Build 25 APK 인증서와 같은지 확인한다.
  - `.build.json`의 `version_code`가 26이고 `commit`이 README의 SHA인지 확인한다.
  - 기존 앱을 지우지 않고 업데이트 설치한다. 설정 화면에 `Android build 26`이 보이고, 로비의 GOLD·보관함·XP·리그 기록이 그대로인지 확인한다.
- **실기기 검수 순서**
  1. PB-DEV-001 절의 순서: 설정 → Developer tools → `DEV · 캐릭터 체험·검수`에서 앙코르를 고르고 자동 관전, 직접 타격, 홈런 컷인, 주루, 수비, 전용 이펙트를 차례로 본다.
  2. PB-ANIM-001 절의 순서: 타격 연습, 직접 타격(수동), 자동 경기 1·2·4배속, 체험 메뉴의 `투구·타격 반복`·`중계 투구 반복`
  3. 체험 메뉴를 나온 뒤 저장 데이터가 바뀌지 않았는지 다시 확인한다.
- **결과 기록**
  - 전체 회귀, 패키지 검사, 번들 복원 결과는 [테스트 계획](docs/TEST_PLAN.md)의 PB-INTEGRATION-006 절에 있다.
  - 실제 APK 빌드와 실기기 검수는 GitHub 반영 뒤 진행한다(NOT RUN).

## PB-ANIM-001 투구·타격 애니메이션 개선 · 2026-12-08 (KST)

- **브랜치**: 로컬 `claude/pb-anim-001-pitch-bat-motion`. 기준은 승인된 PB-DEV-001 `8f64a49`이고, 그 위에 이 작업의 커밋 하나를 더했다.
  - 정확한 SHA는 전달 ZIP의 `README.md`와 번들의 같은 이름 참조에 있다.
  - 원격 푸시, main 병합, versionCode 변경(25 유지)은 승인 전까지 보류했다.
- **원 지시 확인**: 이 세션 기록에는 PB-ANIM-001 최초 지시문이 남아 있지 않다. 2026-12-08 PB-DEV-001 승인 메시지의 추가 요구사항을 기준으로 진행했다.
- **바뀐 것**(표시 전용, [PB-ANIM-001 문서](docs/PB-ANIM-001_PITCH_BAT_MOTION.md))
  - 타격 연습이 실전 직접 타격과 같은 3D 투수·2D 캐릭터 타자·포수 화면을 쓴다.
  - 3D 투수: 다리 들기, 체중 이동, 골반-어깨 분리, 몸 앞 릴리스, 팔로스루, 세트 복귀. 다음 투구 와인드업을 직전 결과 표시 끝에서 미리 시작한다. 릴리스 순간의 손 = 공 궤적 시작점
  - 포수가 미트를 뻗어 공을 받고, 타자는 투수 팔 동작에 맞춰 준비 동작을 한다.
  - 자동 경기 중계: 2D 투구 클립 개선, 다음 플레이 와인드업과 타자 준비 동작, 손에서 공 출발
  - 체험 메뉴에 `투구·타격 반복`, `중계 투구 반복` 항목을 추가했다.
- **바꾸지 않은 것**: 판정 엔진과 확률, 투구 준비 시간 0.65초, 타이밍 창, 입력 처리, 다음 투구 대기 1.25초, 자동 경기 진행 속도와 리플레이 구간, 저장 구조, 서명, versionCode
- **반영과 APK 빌드**: PB-DEV-001 절의 Termux 순서와 같다. ZIP 이름 `PB-ANIM-001-download.zip`, 폴더 `PB-ANIM-001`, 번들 `PB-ANIM-001.bundle`, 브랜치 `claude/pb-anim-001-pitch-bat-motion`으로 바꿔 실행한다. 이 번들에는 이전 브랜치 전체 이력도 들어 있다.
- **실기기 검수 순서**(승인 후 빌드한 디버그 APK)
  1. 로비 → 타격 연습: 투수가 다리를 높이 들고 앞으로 디디며 던지는지, 다음 투구 와인드업이 결과 표시 중에 이어 시작되는지, 공이 손에서 나와 궤적과 이어지는지 본다.
  2. 지켜본 공이 포수 미트로 들어가는지, 타자가 투수 동작에 맞춰 다리를 드는지 본다.
  3. 경기 → 직접 타격(수동)에서 같은 동작과 기존 타이밍 감각이 같은지 확인한다.
  4. 자동 경기 1배속·2배속에서 투수가 와인드업 후 던지는지, 4배속에서 이전처럼 동작 없이 진행되는지 본다.
  5. 설정 → Developer tools → `DEV · 캐릭터 체험·검수` → `투구·타격 반복`, `중계 투구 반복`을 `속도 1×`/`속도 ¼×`로 반복 확인한다. 로비의 GOLD, 보관함, XP, 리그 기록이 그대로인지 확인한다.

## PB-DEV-001 개발자 전용 캐릭터 체험·검수 모드 · 2026-12-08 (KST)

- **브랜치**: 로컬 `claude/pb-dev-001-character-lab`. 기준은 PB-INTEGRATION-005 `f710b06`이고, 그 위에 이 작업의 커밋 하나를 더했다.
  - 정확한 SHA는 전달 ZIP의 `README.md`와 번들의 같은 이름 참조에 있다.
  - 원격 푸시와 main 병합은 하지 않았다.
- **Build 25 실기기 결과(사용자 보고)**
  - 업데이트 설치와 기존 데이터 유지는 확인되었다.
  - 신규 2D 기본형 타자는 표시되었다. 앙코르 검수는 하지 못했다.
- **원인 점검**: 연결은 정상이다.
  - 연결 경로: 원본 ID `signature-crimson-blade` → 시그니처 카탈로그 → 영입 시그니처 풀(1%) → 카드 → 스킨 표 `encore`
  - 앙코르 외형은 카드를 보유하고 선발 라인업에 넣었을 때만 경기에 나온다.
  - 자세한 내용은 [PB-DEV-001 문서](docs/PB-DEV-001_CHARACTER_LAB.md) 1절에 있다.
- **추가한 것**: 설정 → Developer tools → `DEV · 캐릭터 체험·검수`
  - 스킨 표(`character_skins.json`의 `players`)에 있는 캐릭터를 보유 여부와 관계없이 고를 수 있다.
  - 검수 항목: 자동 관전, 직접 타격, 홈런 컷인(실전), 주루, 수비, 전용 이펙트(근접)
  - 체험 구단은 메모리에만 있다. 결과 저장 경로를 연결하지 않으므로 보관함·GOLD·XP·시즌 기록·영입 확률이 바뀌지 않는다.
  - 출시 빌드(`OS.is_debug_build()`가 false)에서는 개발자 메뉴 전체를 숨기고 열기 요청을 거절한다.
- **바꾸지 않은 것**: 게임 규칙과 확률, 캐릭터 디자인, 저장 구조, 서명 키, 패키지 ID, 버전 이름·코드(25)
- **결정 필요**: 이 브랜치로 APK를 빌드하면 versionCode가 Build 25와 같다.
  - 같은 코드라도 업데이트 설치는 된다. 빌드 정보 화면의 커밋으로 구분할 수 있다.
  - 번호로 구분하려면 26으로 올려야 한다. 승인 범위 밖이라 바꾸지 않았다.
- **GitHub 반영과 APK 빌드**(휴대폰 Termux, 사용자가 직접 실행). 앞 절의 1단계(`pkg install`, `termux-setup-storage`)는 이미 했다고 가정한다.
  1. 전달 ZIP을 다운로드 폴더에 받고 압축을 푼다. SHA-256을 확인한다. 끝에 `OK`가 나와야 한다.

     ```sh
     mkdir -p ~/pbdev001 && unzip -o ~/storage/downloads/PB-DEV-001-download.zip -d ~/pbdev001
     cd ~/pbdev001/PB-DEV-001 && sha256sum -c PB-DEV-001.bundle.sha256
     ```

  2. 기존 클론에서 번들을 검사하고 브랜치를 가져온다.

     ```sh
     cd ~/project-baseball && git bundle verify ~/pbdev001/PB-DEV-001/PB-DEV-001.bundle && git fetch ~/pbdev001/PB-DEV-001/PB-DEV-001.bundle claude/pb-dev-001-character-lab:claude/pb-dev-001-character-lab
     ```

  3. `git rev-parse claude/pb-dev-001-character-lab`가 README의 SHA와 같은지 확인한다.
     - 같으면 `git push -u origin claude/pb-dev-001-character-lab`로 이 브랜치만 올린다. main에는 올리지 않는다.
  4. **Actions → Android APK → Run workflow → Branch: claude/pb-dev-001-character-lab**로 빌드한다.
     - `gh`가 있으면 `gh workflow run android-build.yml --ref claude/pb-dev-001-character-lab`
- **실기기 검수 순서**(디버그 APK, 기존 앱 위에 업데이트 설치)
  1. 설정 → Developer tools → `DEV · 캐릭터 체험·검수`를 연다. 목록에서 `크림슨 블레이드 · encore (1B)`를 고른다.
  2. 자동 관전, 직접 타격, 홈런 컷인(실전)을 차례로 본다. 경기 화면의 "로비로 돌아가기"를 누르면 Lab으로 돌아온다(경기 중에도 가능, 결과는 저장되지 않는다).
  3. 주루, 수비, 전용 이펙트를 `속도 1×`와 `속도 ¼×`로 본다.
  4. 메인 로비의 GOLD, 보관함, 선수 XP, 리그 기록이 체험 전과 같은지 확인한다.

## PB-INTEGRATION-005 Android 최종 빌드 준비 · 2026-12-08 (KST)

- **브랜치**: 로컬 `pb-integration-005`. 기준은 PB-INTEGRATION-005-PREP `8be22ab`이고, 그 위에 이 작업의 커밋 하나를 더했다.
  - 이 커밋의 정확한 SHA는 전달 ZIP의 `README.md`와 번들의 `pb-integration-005` 참조에 있다. 커밋이 자기 SHA를 담을 수 없어서 이 문서에는 적지 않았다.
  - 원격 푸시와 main 병합은 하지 않았다.
- **바꾼 것**(승인 사항만)
  - `export_presets.cfg`의 `version/code`: 24 → 25
    - `versionName`(`0.0.23-dev`), 패키지 ID `com.junsoo1957arch.projectbaseball`, ARM64, `package/signed=true`는 그대로다.
    - 게임의 빌드 정보 화면은 버전 코드 25와 커밋으로 이전 APK와 구분된다.
  - `.github/workflows/android-build.yml`의 테스트 단계: 캐릭터 테스트 4개를 추가했다(각 60초 제한).
    - `character_rig_test`, `character_skin_test`, `encore_skin_test`, `direct_batter_test`
    - 서명 단계(PKCS12, 별칭 `project-baseball-test`, Secrets `ANDROID_TEST_KEYSTORE_B64`·`ANDROID_TEST_KEYSTORE_PASSWORD`), 트리거, 내보내기 단계는 그대로다.
  - `tests/android_artifact.py`의 APK 검사: 서명된 APK 안의 캐릭터 자료를 확인한다. 목록은 체크아웃에서 만들어서, 새 스킨도 자동으로 포함된다.
    - 캐릭터 설정 JSON(`data/characters`, `data/audio`, `assets/characters/rig/**`)이 원본과 같은지
    - 리그·효과 이미지의 압축 텍스처(GST2)
    - 캐릭터·중계 스크립트 컴파일본, 구단 색 셰이더
    - `art_source/`, `tools/`, `tests/`, `docs/`가 들어가지 않았는지
- **바꾸지 않은 것**: 게임 로직, 캐릭터 디자인, 서명 키, 패키지 ID, 버전 이름, 저장 구조
- **PREP에서 남긴 결정 사항의 처리**
  - 1(버전 코드)과 3(워크플로 캐릭터 테스트)은 이번에 반영했다.
  - 2(원격 반영)는 아래 Termux 절차대로 사용자가 이 브랜치만 올린다. main 병합은 별도 승인 대상이다.
- **GitHub 반영과 APK 빌드**(휴대폰 Termux, 사용자가 직접 실행)
  1. 다음 명령은 한 번만 실행한다. 전달 ZIP은 휴대폰 다운로드 폴더에 받는다.

     ```sh
     pkg install -y git unzip
     termux-setup-storage
     ```

  2. 압축을 풀고 SHA-256을 확인한다. 끝에 `OK`가 나와야 한다.

     ```sh
     mkdir -p ~/pb005 && unzip -o ~/storage/downloads/PB-INTEGRATION-005-download.zip -d ~/pb005
     cd ~/pb005/PB-INTEGRATION-005 && sha256sum -c PB-INTEGRATION-005.bundle.sha256
     ```

  3. 저장소에 브랜치를 넣는다.
     - 기존 클론이 있으면 번들을 검사한 뒤 가져온다. `git bundle verify`는 저장소 안에서만 실행된다.

       ```sh
       cd ~/project-baseball && git bundle verify ~/pb005/PB-INTEGRATION-005/PB-INTEGRATION-005.bundle && git fetch ~/pb005/PB-INTEGRATION-005/PB-INTEGRATION-005.bundle pb-integration-005:pb-integration-005
       ```

     - 클론이 없으면:

       ```sh
       cd ~ && git clone -b pb-integration-005 ~/pb005/PB-INTEGRATION-005/PB-INTEGRATION-005.bundle project-baseball
       cd ~/project-baseball && git remote set-url origin https://github.com/junsoo1957-arch/project-baseball.git
       ```

  4. `git rev-parse pb-integration-005`가 README의 SHA와 같은지 확인한다. 같으면 `git push -u origin pb-integration-005`로 이 브랜치만 올린다. main에는 올리지 않는다.
  5. 다음 둘 중 하나로 빌드를 실행한다.
     - GitHub 앱 또는 웹: **Actions → Android APK → Run workflow → Branch: pb-integration-005**
     - Termux에 `gh`가 로그인되어 있으면: `gh workflow run android-build.yml --ref pb-integration-005`
- **빌드 뒤 확인**
  - 아티팩트 `project-baseball-android-arm64-debug`의 `.cert-sha256`이 기존 APK 인증서와 같은지 확인한다.
  - `.build.json`의 `version_code`가 25이고 `commit`이 위 SHA인지 확인한다.
  - 기존 앱을 지우지 않고 업데이트 설치한 뒤, PB-INTEGRATION-005-PREP 절의 실기기 검수 순서를 따른다.
- **결과 기록**
  - 전체 회귀, 프로젝트 검사, 패키지 검사, 번들 복원 결과는 [테스트 계획](docs/TEST_PLAN.md)의 PB-INTEGRATION-005 절에 있다.
  - 실제 APK 빌드와 실기기 검수는 GitHub 반영 뒤 진행한다(NOT RUN).

## PB-INTEGRATION-005-PREP 누적 캐릭터 개발 통합 준비 · 2026-12-08 (KST)

- **기준**
  - Android 안정 버전: `4b3a45c`(PB-INTEGRATION-004 문서 커밋, 원격 `pb-integration-004`)
  - 준비 브랜치: 로컬 `claude/pb-integration-005-prep`
  - 이 브랜치는 PB-CHAR-ASSET-002 `9f4e573` 위에 이 준비 작업의 문서 커밋 하나를 더한다. 문서 커밋은 이 문서와 작업표·테스트 계획·변경 이력만 바꾼다.
  - 원격 푸시와 main 병합은 하지 않았다.
- **포함 이력**: `4b3a45c` 이후 7개 작업 커밋이 직선으로 이어진다. 병합 커밋은 없다.

| 작업 | 커밋 | 내용 |
| --- | --- | --- |
| PB-ART-004-R1 | `86cc1f6` | 2D 뼈대 리그, 스킨, 구단 색 마스크, 구장·사운드 이벤트 |
| PB-CHAR-001 | `1048c81` | 캐릭터 아트 디렉션 문서 |
| PB-CHAR-002 | `76041db` | 선수별 스킨·소품·표정, 시트 캐시, 내보내기 포함 필터 수정 |
| PB-CHAR-ASSET-001 | `738fd8c` | 앙코르 공식 원화 적용 |
| PB-CHAR-ASSET-001-R1 | `acd512b` | 앙코르 얼굴·팔·관절 수정 |
| PB-CHAR-ASSET-001-R2 | `fb57c1c` | 앙코르 추가 원화(측면·정면) |
| PB-CHAR-ASSET-002 | `9f4e573` | 앙코르 직접 타격 타자·전용 연출·홈런 컷인 |

- **바뀌지 않은 영역**: `4b3a45c..9f4e573` 사이에 다음 경로의 차이가 0줄이다.
  - `scripts/domain/`, `scripts/services/`, `scripts/infrastructure/`
  - `data/config/`, `data/players/`
  - `project.godot`, `.github/`

  따라서 경기 엔진, 확률, 저장 구조, 보상, 경제, 빌드 워크플로는 Android 안정 버전과 같다. 바뀐 것은 UI·연출 스크립트, 캐릭터 자료, 도구·테스트·문서, 그리고 `export_presets.cfg`의 `include_filter` 한 줄이다.
- **번들**
  - 전달 ZIP의 `PB-INTEGRATION-005-PREP.bundle`은 이 브랜치 HEAD까지의 **전체 이력**을 담는다. 그래서 빈 저장소에서 바로 복원된다.
  - 담긴 참조는 준비 브랜치와 위 7개 작업 브랜치다. 각 작업 브랜치는 해당 작업의 최종 커밋을 가리킨다.
  - SHA-256은 ZIP 안의 `.sha256` 파일에 있다. 번들이 이 문서 커밋을 포함하므로 번들 값을 이 문서에 적을 수 없다.
- **복원 검증**(전체 이력 번들, 빈 저장소)
  - 절차: `git init` → `git fetch <bundle> 'refs/heads/*:refs/heads/*'` → 체크아웃
  - `git fsck --full` 오류 0, 커밋 수와 트리 해시가 원본과 같다.
  - 복원본에서 CI와 같은 순서로 검증했다.
    - 새 가져오기, 프로젝트 검사
    - 회귀 56/56 PASS
    - 통계 보고 3개
  - 결과는 [테스트 계획](docs/TEST_PLAN.md)의 PB-INTEGRATION-005-PREP 절에 있다.
- **Android 내보내기 설정**
  - 이 컨테이너에는 Android SDK, 내보내기 템플릿, 고정 서명 키가 없다. 그래서 APK는 만들지 않았다.
  - 대신 같은 프리셋 `"Android Debug"`로 `--export-pack`(ZIP)을 내보내 실제 포함 파일을 검사했다. 검사 내용은 다음과 같다.
    - `tests/android_artifact.py`의 APK 검사 항목: 빌드 정보, 아트 61개, 설정 JSON, 컴파일 스크립트
    - 캐릭터 자료: JSON 6개(`assets/characters/rig/encore/skin.json` 포함, 원본과 동일), 리그·효과 이미지 171개의 압축 텍스처, 캐릭터·중계 스크립트, 구단 색 셰이더
    - 제외 대상: `art_source/`, `tests/`(데모 스킨 포함), `docs/`, `tools/`가 들어가지 않음
  - 결과: 모두 통과했다. 압축 전 크기는 `4b3a45c` 15.58MB(462파일)에서 16.87MB(824파일)로 늘었다.
- **고정 서명 빌드 호환성**(설정 대조)
  - 패키지 `com.junsoo1957arch.projectbaseball`, `versionCode=24`, `versionName=0.0.23-dev`, ARM64 전용, `package/signed=true`가 `4b3a45c`와 같다.
  - Android 워크플로(`.github/workflows/android-build.yml`)도 바뀌지 않았다. 서명 단계(PKCS12, 별칭 `project-baseball-test`, Secrets 2개)가 그대로다.
  - 따라서 같은 Secrets로 빌드하면 인증서가 같아야 한다. 기존 앱을 지우지 않고 업데이트 설치할 수 있는 조건이다.
  - 실제 인증서 지문 비교는 APK를 만든 뒤 해야 하며, 이번에는 하지 않았다(NOT RUN).
  - 저장소는 공개 상태다. 워크플로의 `if: !private` 조건 때문에 저장소가 비공개로 바뀌면 빌드가 건너뛰어진다.
- **최종 APK 빌드 전 결정할 것**(이번 작업에서 바꾸지 않음)
  1. `versionCode`가 안정 버전과 같은 24다. 같은 코드의 업데이트 설치는 가능하지만, 기기에서 두 APK를 구분하려면 25 이상으로 올리는 편이 낫다. `project.godot`의 `config/version`과 프리셋 `version/name`을 함께 바꿔야 한다(`android_artifact.py`가 두 값의 일치를 검사).
  2. 빌드 브랜치를 원격에 올리는 방법(새 브랜치 등록 또는 main 병합)과 시점. 사용자 승인이 필요하다.
  3. Android 워크플로의 테스트 목록에 캐릭터 테스트 4개가 없다.
     - 대상: `character_rig_test`, `character_skin_test`, `encore_skin_test`, `direct_batter_test`
     - `android_artifact.py`도 캐릭터 자료를 검사하지 않는다.
     - 이번 준비에서는 같은 검사를 로컬 패키지에 적용했다. 워크플로에 넣을지는 별도로 결정한다.
- **최종 실기기 검수 순서**
  1. 승인된 브랜치에서 **Actions → Android APK → Run workflow**로 APK를 만든다.
  2. 아티팩트의 `.cert-sha256`을 기존 APK 인증서와 비교한다. `.build.json`의 커밋이 번들 HEAD와 같은지도 확인한다.
  3. [PB-INTEGRATION-004 체크리스트](docs/PB-INTEGRATION-004_ANDROID.md)를 진행한다.
  4. 다음 캐릭터 항목을 추가로 확인한다.
     - 자동 관전: 선수별 외형, 앙코르 1루 수비·주루·홈런 표정
     - 직접 타격: 앙코르 타자, 효과, 홈런 컷인과 3.0초 세리머니
     - 1·2·4배속의 프레임과 터치 반응
     - 메모리: 데스크톱 측정에서 약 10MB 늘었다
- **남은 위험**
  - 캐릭터 연출의 실기기 프레임은 아직 측정하지 않았다. 데스크톱 소프트웨어 렌더링 기준으로는 차이가 없었다.
  - 앙코르 추가 원화 요청이 남아 있다. 목록은 `docs/PB-CHAR-ASSET-002_DIRECT_BATTING.md` §9에 있다.

## PB-INTEGRATION-004 · 2026-12-07 (KST)

- 작업 브랜치는 `pb-integration-004`다. 공통 기준 `9ca1da2`에서 무료 영입 `f81c211`과 경기 화면 `a49cc029`를 병합했다. 양쪽 구현이 연결된 병합 커밋은 `8a728ee9800aa8fdec480bc1dc20fe593468a2cd`다. 후속 문서 커밋은 이 병합을 포함한다.
- 리그·영입 저장과 경기 판정은 기존 경로를 사용한다. 경기 화면은 자동 관전에 중계 필드·전광판을 표시하고 MatchDirector가 타석 연출과 1·2배속 표시 시간을 조정한다. 직접 타격과 관전의 경기장·팀 색을 맞췄다. 캐릭터 디자인 확정은 별도 작업이다.
- 테스트 계획의 끝부분에서 두 브랜치의 기록이 충돌했다. 무료 팩과 경기 설계·연출 기록을 모두 보존했다. 변경 이력은 자동 병합된 양쪽 항목을 확인했다. TASKS와 이 문서는 통합 및 실기기 상태를 반영했다.
- 자동 테스트 52개와 통계 검증 3개를 통과했다. 한 프로필에서 무료 카드 수령 → 새 경기 화면 → 경기 보상 저장 → 다시 열기와 중복 시험을 수행했다. 고정 시드 경기 기록과 배속의 세부 결과는 [검증 기록](docs/TEST_PLAN.md)을 참조한다.
- **P0 가중 공정률 96%**. 두 개발분 통합과 로컬 검증을 반영했다. 남은 4점은 고정 서명 APK를 사용한 Android 전체 순환·업데이트·저장 복구와 경기 조작 검수다.
- 기존 Android APK 워크플로는 새로운 무료 영입·경기 연출·통합 테스트를 실행하고, APK 안의 신규 설정과 컴파일된 스크립트를 검사한다. GitHub에 브랜치가 별도 승인 후 등록되면 **Actions → Android APK → Run workflow → pb-integration-004**를 선택한다. 기존 서명 Secrets로 빌드한 뒤 아티팩트의 인증서 지문과 이전 앱의 값, APK의 빌드 SHA를 비교한다. 로컬 고정 서명 자격 증명은 없으며 원격 작업은 하지 않았다. [Android 체크리스트](docs/PB-INTEGRATION-004_ANDROID.md)
- 이후 유지보수는 기존 프로필 업데이트, 신규 프로필, 실제 기기의 1·2·4배속·입력 반응·프레임, 저장 실패 후 복구를 우선 확인한다. 재현된 경기 화면 이슈와 캐릭터 품질 개선을 별도 작업으로 넘긴다.

## PB-RECRUIT-FREE-001 갱신 · 2026-12-07 (KST)

- 시작점은 `pb-integration-003`의 `9ca1da2ec915197bbbf8ddd84dfffe75f35af8a6`이다. 후속 작업 브랜치는 `pb-recruit-free-001`이다. 아래 PB-AUDIT-004 내용은 이 시작점의 승인 기록이다.
- 영입 메뉴에서 신규 프로필은 첫 무료 팩 1회와 일일 팩을 각각 사용할 수 있다. 기존 프로필은 일일 팩을 바로 사용할 수 있다. 현재는 두 팩 모두 1장이며 GOLD는 차감하지 않는다. 일일 기준은 **UTC 자정(한국 시간 오전 9시)**이다. 미수령 횟수는 이월되지 않는다.
- 지급 수와 별도 확률은 [무료 영입 설정](data/config/free_recruit_config.json)에서 조정한다. 기본 확률은 기존 GOLD 팩에서 상속한다. 기존 결과·중복 카드·영입 저널과 저장 경로를 재사용한다.
- 무료 수령 정보는 기존 프로필 v1의 `extensions.recruitment.free`에 기록한다. 확정 카드, 수령 시각 및 횟수는 한 번에 저장한다. 중단된 저널은 최초 추첨을 복구한다. 이전 날짜·시각으로 되돌렸을 때는 마지막 수령 시각까지 무료 수령을 막는다. 미래로 반복 변경하거나 앱 데이터를 초기화하는 경우에는 로컬 시계와 로컬 저장의 한계가 있다.
- **MVP 가중 공정률 96/100점 추정**. 승인된 94점에 무료 팩 2점을 반영했다. 남은 4점은 Android 전체 순환과 복구 검수다. 신규 APK 설치와 서명·패키지 값 변경은 이번 작업에서 없었다.
- 다음 검수는 테스트용 신규 프로필과 데이터가 있는 기존 프로필을 구분해 진행한다. 기존 프로필은 앱 삭제 없이 같은 서명의 APK로 업데이트한다. 영입 → 무료 팩 수령 전후 GOLD·카드 확인 → 같은 버튼 재시도 → 프로세스 종료·재실행 → 다음 한국 시간 오전 9시 이후 다시 수령의 순서로 확인한다. 기존 기기 시각과 실제 프로필을 보호하기 위해 역행·저장 장애는 headless 테스트로 재현했다. [테스트 계획](docs/TEST_PLAN.md)
- 저장 파일 본문이 나중에 손상되어 영입 저널이 없는 이전 세대 백업으로 돌아가면 그 세대 이후의 카드와 수령 기록도 함께 돌아간다. 로컬 저장·백업 정책에 따른 기존 한계다.

## PB-AUDIT-004 승인 기준 기록

### 1. 시작 기준

| 항목 | 확인 결과 |
| --- | --- |
| 통합 작업 트리 | `/workspace/pb-integration-003`의 `pb-integration-003` |
| 최신 확인 HEAD | `9ca1da2ec915197bbbf8ddd84dfffe75f35af8a6` |
| 감사 직전 상태 | 기준 대비 앞선 커밋 0개·뒤처진 커밋 0개. 추적 및 미추적 변경 없음. |
| 관련 작업 트리 | `/workspace/project-baseball`은 `pb-system-003`의 `868e176ed4f8619ce16eac4d7655d35c0dddb846`. 통합 브랜치보다 3개 커밋 뒤에 있는 소스 작업 트리로 유지한다. |
| 이력 | `d8262b9`에서 Claude `9d17955`와 Codex `868e176`을 병합했다. `868e176..9ca1da2`의 런타임 소스 차이는 리그 화면 `league_screen.gd`와 `league_art.gd`이며 리그 서비스와 저장 구현은 Codex 소스와 같다. |
| Android 식별 | 저장소 설정 기준 `0.0.23-dev`, `versionCode=24`, `com.junsoo1957arch.projectbaseball`, ARM64. 이 값은 통합본 소스에서 확인했으며, 사용자 검수 APK의 파일·인증서 지문은 이번 감사에서 직접 추출하지 않았다. |
| 백업 | `PB-INTEGRATION-003-result.bundle`의 SHA-256은 `f25a4e971cedcd2264e23a7a5791047009f42643b184316b88c6cb1f3785f5c9`. 번들은 전체 이력을 담으며 이번 감사에서 체크섬을 재확인했다. |

감사 당시 작업 트리 변경은 루트의 이 문서 한 개였다. 기준 커밋, 원격 브랜치, Android 앱은 그대로다.

### 2. 문서와 실제 동작의 차이

| 문서 | 대조 결과 |
| --- | --- |
| [GDD v0.2](docs/GDD.md) | P0 순환인 영입 → 라인업·전술 → 경기 → 보상 → 훈련은 작동한다. 문서의 무료 선수팩과 달리 일반 Android의 영입은 게임 내 GOLD를 사용한다. 비용 0의 테스트팩은 편집기 전용이다. GDD의 P1 중 시즌·승강, 장비, 변화구는 이미 들어와 있다. |
| [TASKS](docs/TASKS.md) | PB-002~013의 Android 확인 대기 표시는 후속 실기기 검수 내역을 반영하지 않는다. 사용자가 이전 APK 실행과 이번 리그 실기기 검수를 완료했다고 보고했다. 표는 PB-017C-R2에서 후속 작업을 놓치고 있다. PB-018의 P0 전체 순환·복구 검수는 리그 승인과 별개로 열어 둔다. |
| [TECH_SPEC](docs/TECH_SPEC.md) | 타석 결과의 공통 적용, 선수·카드 ID 분리, 단일 프로필 트랜잭션 구조는 일치한다. 앞쪽의 방치 «경기 단위» 설명은 PB-014 이후의 경과 시간·GOLD 구현으로 읽어야 한다. PB-016 설명 이후 직접 모드 자동 다음 투구·타석과 직접 화면 필살기 연결이 추가되었으며, 영입 저널은 현재 1·5·10장을 검증한다. |
| [CHANGELOG](docs/CHANGELOG.md) | Claude 로비·선수 관리·영입·리그 화면과 Codex 연속 시즌 항목은 현재 트리와 일치한다. 아래쪽의 PB-018D «candidate»는 구현 당시 기록이다. 현재 리그의 저장·정산 검증은 [통합 테스트 기록](docs/TEST_PLAN.md)과 [연속 시즌 설계](docs/PB_SYSTEM_003.md)를 따른다. |

### 3. 기능별 상태

**구현 완료**는 실제 메뉴 또는 서비스 호출 경로와 해당 동작을 확인한 상태다. **부분 구현**은 요구 조건 일부가 빠진 상태, **미구현**은 실제 플레이 경로를 찾지 못한 상태, **검증 필요**는 동작이 있어도 승인에 필요한 확인이 남은 상태다.

| 기능 | 분류 | 현재 동작과 근거 |
| --- | --- | --- |
| 가상 선수·구단·선수 카드 | 구현 완료 | 일반 가상 선수 62명과 별도 시그니처 6명 정의. 선수 원본 ID와 보유 카드 인스턴스 ID를 분리한다. [PlayerCatalog](scripts/infrastructure/player_catalog.gd), [선수 데이터](data/players/) |
| 라인업과 선수 관리 | 구현 완료 | 타자 9명과 선발투수, 타순 편집·교체, 자동 최적 배치, 보관함 카드 그리드·필터·상세 화면. 동일 원본 중복 선발 제한. [Club](scripts/domain/club.gd), [팀 화면](scripts/ui/team_screen.gd), [보관함](scripts/ui/collection_screen.gd) |
| 규칙·자동 경기 | 구현 완료 | 능력치·전술·상황 기반 타석 추첨, 9이닝·연장·끝내기·무승부, 주자·득점·기록 공통 적용. 자동 시작, 1·2·4배속, 일시 정지, 빠른 완료, 결과 저장. [타석 확률](scripts/domain/plate_appearance_engine.gd), [경기 상태](scripts/domain/match_state.gd), [AutoMatch](scripts/services/auto_match.gd), [경기 화면](scripts/ui/play_match_screen.gd) |
| 경기 조작·실전 직접 타격 | 구현 완료 | AUTO·SEMI AUTO·MANUAL BATTING 서비스. 사용자 공격을 선택해 원터치 타격하고, 직접 모드에서 투구·타석을 연속 진행하거나 자동 진행으로 넘길 수 있다. 직구와 변화구, 구속 표시, 경과 시간 기반 판정, 타석 티켓 중복 방지. 연습에는 전적·보상이 없다. [직접 타격 도메인](scripts/domain/batting_practice.gd), [타격 화면](scripts/ui/batting_screen.gd), [실전 연결](scripts/ui/play_match_screen.gd) |
| 감독 개입·필살기 | 기본 개입 구현 완료 · 세부 작전 미구현 | 균형·컨택·장타 기본 전술을 저장하고 정지 상태에서 경기 전술을 바꿀 수 있다. 주요 타석의 직접 개입·자동 넘기기, 시그니처 충전·발동과 직접 화면의 발동 경로가 있다. 도루 지시, 번트, 대타·구원투수 교체와 사용자 직접 투구는 플레이 경로를 확인하지 못했다. [전술](scripts/domain/offense_tactics.gd), [개입 설정](data/config/match_intervention_config.json), [시그니처](scripts/domain/signature_gauge.gd), [경기 서비스](scripts/services/auto_match.gd) |
| 경기 보상·선수 성장 | 구현 완료 | 실제 참가 카드별 XP, 레벨 상한 내 자동 레벨업, 성장 능력치의 경기 반영, GOLD 훈련 및 레벨·XP 표시. 구단 재화·전적과 참가 보상을 저장 경로에서 처리한다. [성장](scripts/domain/player_growth.gd), [성장 화면](scripts/ui/growth_screen.gd), [프로필 저장](scripts/infrastructure/profile_store.gd) |
| 선수 영입·중복 카드 | 부분 구현 | 1·5·10장 GOLD 영입, 독립 카드 ID, 2,000장 기본 한도, 비용 및 슬롯 검사, 자동 1장 반복에 횟수·예산·등급 중단, 결과 표시·건너뛰기·저장 재시도. 일반 Android에서 비용 0인 팩은 확인되지 않았다. [영입 화면](scripts/ui/recruit_screen.gd), [추첨](scripts/services/recruit_pack.gd), [경제 설정](data/config/economy_config.json) |
| 방치 보상·기본 경제 | 구현 완료 · Android 경계 시나리오 검증 필요 | 앱 복귀 때 경과 시간을 정산하고 사용자가 수령한다. 기본 설정 1분당 2 GOLD, 최대 8시간·기본 960 GOLD이며 구단 시설 보너스를 적용할 수 있다. 전경 기준 기록, UTC 기반 상한·역행 처리, 수령과 시간 차감을 같은 저장으로 처리한다. 현지 시각 조작의 완전 방지는 서버 없는 설계 범위 밖이다. [경제](scripts/domain/gold_economy.gd), [방치 설정](data/config/idle_config.json), [수령 화면](scripts/ui/offline_screen.gd) |
| 로컬 저장·복구 | 구현 완료 · 실기기 장애 검증 필요 | 프로필 스키마 1, 본문·백업·검증 후 교체, 경기·영입 저널, 기존 카드·전적·재화와 호환되는 선택적 리그 확장, 중복 지급 차단. 직전 백업으로 돌아가면 마지막 정상 저장 이후 진행이 되돌아갈 수 있다. 일반 경기의 진행 중 타석 이어하기는 미구현이며 리그는 저장된 경기 경계에서 이어진다. [ProfileStore](scripts/infrastructure/profile_store.gd), [ProfileCodec](scripts/infrastructure/profile_codec.gd), [리그 세션](scripts/services/league_session.gd) |
| 리그·연속 시즌 | 구현 완료 | 기존 1·5·10라운드·시즌 끝까지, 5·10·무한 시즌, 일반·고속, 중단·정산·다음 시즌, 승강과 시즌 기록. 고속은 저장 묶음 단위로 반영하며 UI는 최근 20개 보관 시즌과 현재 정산을 보여 준다. 이력은 프로필에 계속 저장된다. 종료된 앱에서 무한 진행하는 기능은 이번 요구 범위 밖이다. [리그 화면](scripts/ui/league_screen.gd), [리그 상태](scripts/domain/league_season.gd), [시즌 보상](scripts/domain/season_reward.gd) |
| 한국어 UI·캐릭터와 모바일 검수 | 검증 필요 | 한국어 로비·선수·영입·리그와 직접·관전 화면, 안전 영역, 기존 스프라이트·2D 리그·투구 및 타구 효과가 연결되어 있다. 실전 타격 캐릭터의 최종 품질과 Android 입력·프레임, 접힘·팝업·화면 잘림은 별도 승인 대상이다. 현재 타격 화면은 기존 2D 아트를 사용하고 있으며 새 캐릭터 전면 적용은 확인되지 않았다. [타격 필드](scripts/ui/batting_field.gd), [리소스 안내](docs/ASSET_LICENSES.md) |
| 구현된 확장 요소 | 구현 완료 | 장비 드롭·장착·강화·합성, 구단 시설, 미션, 튜토리얼과 시그니처가 있다. 리그·승강과 함께 재구현 대상에서 제외한다. [장비](scripts/domain/equipment_inventory.gd), [시설](scripts/domain/club_facilities.gd), [미션](scripts/domain/missions.gd), [튜토리얼](scripts/domain/tutorial.gd) |
| 후속 콘텐츠·출시 | 미구현 또는 별도 검증 | 중복 카드 훈련 재료, 잠재력 개방·카드 교환, 트레이드·FA·드래프트·노화, 광고·결제, PvP·랭킹·서버 검증의 사용자 경로는 확인되지 않았다. Play 출시 절차와 판매 준비는 P0 공정률 범위 밖이다. [기획 범위](docs/GDD.md) |

### 4. MVP 가중 공정률

**94 / 100점, 약 94%.** 기능 수나 커밋 수 대신 설계·구현·연동·검수에 드는 상대 작업량을 100점으로 배정했다. 아래 점수는 감사용 추정이며 실제 작업시간의 비율을 뜻하지 않는다. 일반 사용자 무료 팩은 GDD 문구를 그대로 평가해 0점(2점 배정)으로 반영했다. 모바일 검수 항목의 배점은 화면 구현·로컬 검증 4점, Android 배포 경로와 리그 실기기 검수 2점, 전체 순환 실기기 검수 4점으로 나눴다. 각 기능행의 배점에는 중복해서 Android 승인 점수를 넣지 않았다.

| 작업 묶음 | 배정 | 확보 | 판단 근거 |
| --- | ---: | ---: | --- |
| 개발 환경·APK 자동화 | 4 | 4 | 프로젝트, 서명·아티팩트용 워크플로, 빌드 식별 |
| 가상 선수·카드 데이터 | 7 | 7 | 카탈로그, 인스턴스 및 스키마 검증 |
| 구단·라인업 | 7 | 7 | 선발·타순·후보·자동 배치 |
| 상태·야구 규칙·타석 확률 | 13 | 13 | 공유 경기 상태, 기록·규칙·시드 검증 |
| 자동 경기·결과·GOLD | 9 | 9 | 배속·결과·보상 저장, 통계 검증 |
| 공격 전술과 기본 감독 개입 | 6 | 6 | 세 가지 전술과 실경기 적용. P1 세부 작전 제외. |
| 선수 성장·훈련 | 8 | 8 | XP·레벨·훈련과 경기 능력치 반영 |
| 영입·중복 카드 | 10 | 8 | 실행 가능한 영입·보관 8점. 일반 사용자 무료 지급 정책 2점 보류. |
| 오프라인 방치·정산 | 7 | 7 | 경과, 상한, 수령 및 트랜잭션 |
| 실전 직접 타격 | 11 | 11 | 시각 궤적·스윙·취소·공통 경기 전이 |
| 로컬 저장·복구 | 8 | 8 | 백업·저널·유효성·중복 차단 |
| 모바일 UI·Android 통합 검수 | 10 | 6 | 화면과 리그 승인 확인. 전체 플레이·복구·입력/레이아웃 현장 판정 4점 남음. |
| **합계** | **100** | **94** | **남은 6점은 무료 팩 정책 2점과 Android 통합 검수 4점** |

리그, 장비, 시설, 미션 등 P1 일부가 구현되어도 P0 잔여 점수를 대체하지 않는다. 후속 디자인 품질 목표와 Play 출시는 별도 이정표로 관리한다.

### 5. 검수와 남은 위험

- **통합 기록** · Linux Godot 4.7.2에서 49개 회귀 및 3개 통계 검증 통과. 101시즌·9,090경기 완료. 새 프로세스에서 시즌 101 저장본을 다시 열어 보상 중복 없이 시즌 102 첫 경기까지 저장했다. [통합 검증 기록](docs/TEST_PLAN.md)
- **Android 실기기** · 사용자가 최종 통합본의 무한 시즌 진행·중단·저장·시즌 기록을 검수 완료했다고 확인했다. 이번 감사에서 APK를 설치하거나 기기를 다시 조작하지 않았다. 기기 모델·APK 식별 SHA·서명 지문·프레임 및 터치 지연 수치는 제공된 검수 정보에 없다.
- **감사 재확인** · 기준 Git 상태, `python3 tests/check_project.py`, 번들 체크섬, 선별 headless 테스트 9개를 확인했다. `godot --headless --disable-render-loop --fixed-fps 240 --max-fps 0 --path . --script res://tests/<name>_test.gd`로 자동 경기, 타격, 실전 개입, 필살기, 성장, 영입 UI, 경제, 저장 호환 및 리그 UI를 실행했으며 모두 통과했다. 101시즌과 전체 회귀 결과는 통합 실행 로그를 확인했다.
- **저장 지연** · 고속 모드는 최대 5라운드를 한 번에 동기 저장한다. Linux 통합 장기 로그의 저장 최댓값은 약 1.26초였으며 다른 테스트와 병행한 수치다. Android의 입력 지연으로 환산할 수 없다. 장시간 프로필의 크기 증가와 프레임을 기준 기기에서 함께 측정한다.
- **업데이트 호환과 복구** · 리그·영입을 누적한 기존 APK에서 같은 서명으로 덮어 설치하고 카드 ID·레벨·장비·GOLD·진행 중 시즌과 정산 이력을 대조한다. 홈 이동, 화면 잠금, 프로세스 종료, 재부팅, 중단 직후 복원은 임시 테스트 프로필로 확인한다. 보상 재수령과 비용 중복 차감을 별도로 확인한다.
- **릴리스 경로** · Android 워크플로 자동 트리거는 `main`, 시스템 테스트 워크플로 자동 트리거는 `pb-018-league`다. 수동 실행 경로가 있으며 이번 로컬 통합 브랜치에서 자동으로 실행된 기록을 가정하지 않는다. [Android 빌드](.github/workflows/android-build.yml) · [시스템 CI](.github/workflows/godot-test.yml)

### 6. 다음 작업과 병렬 작업 경계

1. **P0 · PB-018 Android 종단간 검수**. 설정의 빌드 SHA, 패키지 ID·인증서, 기기 모델·Android 버전과 재현 순서를 기록한다. 기존 프로필을 업데이트한 뒤 영입 → 라인업 → 전술 → 자동/직접 경기(필살기 포함) → GOLD·XP → 훈련 → 방치 수령 → 재실행의 값 변화를 검증한다. 승인 완료 기준은 단일 기준 APK에서 두 경기 모드·저장 복원·중복 없는 보상·핵심 화면의 조작 확인이다.
2. **P0 · 무료 영입 정책 확정**. GDD대로 일반 사용자에게 무비용 지급이 필요한지, 게임 내 GOLD로만 영입하는 PB-014 정책을 정식 기준으로 승인할지 결정한다. 무비용 지급이 필요하다면 횟수·초기화 기준과 멱등 처리부터 정의한다. 1·5·10연, 자동 영입, 확률과 카드 보관 로직은 재사용한다.
3. **P1 · 검수에서 재현된 문제만 수정**. 저장 지연이 체감 한계를 넘으면 저장 빈도·크기와 시뮬레이션 시간을 따로 측정한다. 입력과 타격 피드백, 팝업 가독성, 캐릭터 표현 품질은 기기 영상에서 증상을 특정한 뒤 진행한다. 기초 전술, 타격, 성장, 리그 및 관리 화면의 재작성은 필요하지 않다.

| 담당 제안 | 소유 경로와 완료 조건 |
| --- | --- |
| Codex | `scripts/services/`, `scripts/domain/`, `scripts/infrastructure/`, 시스템 검증과 APK 식별 도구. 저장 실패·복구·보상 중복 테스트, 리그 장시간 측정, 필요 시 무료 팩 정책의 저장 계약을 담당한다. |
| Claude | `scenes/`, `scripts/ui/`, 사용이 승인된 UI 아트. 플레이테스트에서 확인된 직접·관전·리그 가독성, 접근성 및 동작 피드백을 담당한다. 화면은 서비스 응답·이벤트로 갱신한다. |
| 공동 접점 | `main.gd`, `play_match_screen.gd`, `batting_screen.gd`, `league_screen.gd`의 저장 호출·신호·세션 연결, `data/config/`와 관련 검증 파일. 인터페이스 변경은 먼저 합의하고 해당 파일은 같은 시점에 한 작업자만 편집한다. 시스템용·UI용 테스트는 각자 작성하고, 통합 작업 브랜치에서 둘을 함께 실행한다. |

인수 시 `git rev-parse HEAD`와 설정에 표시된 빌드 SHA를 확인하고, 이 기준에서 승인된 다음 과제만 별도 작업 브랜치로 시작한다. 근거 문서는 [GDD](docs/GDD.md) · [작업표](docs/TASKS.md) · [기술 설계](docs/TECH_SPEC.md) · [변경 이력](docs/CHANGELOG.md) · [테스트 계획](docs/TEST_PLAN.md)에 있다.
