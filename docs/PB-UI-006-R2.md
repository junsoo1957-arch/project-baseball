# PB-UI-006-R2 · 선수 커리어 인터페이스 리뉴얼 (2차: 나머지 커리어 화면)

- 기준: PB-UI-006 1차 `18a722d` (Build 33 `2138270` 기반)
- 로컬 브랜치: `claude/pb-ui-006-r2`
- 원격 푸시, main 병합, Build 34 통합: 하지 않음 (별도 승인)
- 1차 인터페이스 구조는 승인됨. 임시 캐릭터 외형은 최종 승인 대상이 아니며 이번에도 교체 가능한 임시 외형으로 유지한다.

## 1. 범위

1차에서 남겨 둔 커리어 화면을 모두 `scripts/ui/career_style.gd` 디자인 시스템으로 바꿨다. 이제 커리어 모드에 기존 금색 테두리·광택 버튼 화면이 남아 있지 않다.

| 요청 항목 | 새 화면 | 쓰이는 상태 |
| --- | --- | --- |
| 1. 오프닝·선수 생성 | 오프닝 4장(EP.00), 선수 등록(D0) | `opening`, `creation` |
| 2. 선수 프로필 상세 | 프로필·기록 상세 페이지(신규 보기) | 홈의 '프로필 · 기록 상세' 버튼으로 열기 |
| 3. 훈련 결과·일정 | 훈련 결과, 대회 일정(D0~D7), 프로 구단 일정 | `training_result`, 홈·프로필 |
| 4. 드래프트·계약 | 드래프트 대기, 지명·제안, 계약 확인 창, 제안 거절, 입단 테스트, 테스트 후 제안 | `draft_wait`, `draft_offer`, `draft_retry`, `tryout_ready` |
| 5. 프로 입단 | 계약 완료, 입단 환영 대화 3장(EP.08) | `contract_signed`, `pro_welcome` |
| 6. 경기 결과·선수 평가 | 경기 결과(D1·D3·D6), 대회 최종 평가, EP.06 마지막 대화 | `completed` |
| 7. 시즌 결산·연봉 협상 | EP.11 첫 공식 기록, EP.12 동기 기록, EP.13 시즌 결산, 재계약 협상 | 프로 홈 페이지, `season_report` |

## 2. 공통 구성

모든 진행 화면은 같은 틀(`_page`)을 쓴다.

| 영역 | 내용 |
| --- | --- |
| 상단 (네이비, 둥근 아래 모서리) | '‹ 감독 모드' 버튼, 에피소드 칩, 선수 얼굴 배지(124px), 등번호·이름·포지션·소속 한 줄, 화면 제목(40px), 보조 설명 |
| 본문 (스크롤) | 흰 카드 묶음. 카드 제목 옆에 보조 정보 또는 '임시 수치' 칩 |
| 하단 고정 버튼 영역 (흰 패널) | 상태 문구(경고 시 연한 주황 배경)와 그 화면의 결정 버튼. 주 버튼은 네이비 한 개, 보조 버튼은 회색 두 칸 |

대화가 필요한 장면(EP.06 마지막 대화, EP.08 입단 환영)은 1차에서 승인된 스토리 대화 틀(`_story_frame`)을 그대로 쓴다.

## 3. 화면별 구성

### 1) 오프닝 · 선수 생성
- **오프닝**: 네이비 화면 위쪽에 에피소드와 장면 설명을 둔다. 가운데에는 기존 오프닝 리플레이(1~2장) 또는 기존 사진(3~4장)을 크게 놓는다. 아래에는 자막, '계속 보기', '오프닝 건너뛰기'를 둔다. 2장의 '계속 보기'는 홈런 장면이 나온 뒤에만 눌린다(기존 동작과 같음).
- **선수 등록**: 캐릭터 미리보기가 중심이다. 위쪽 500px 무대에 선수를 크게 세운다. 왼쪽 이름표에는 등번호, 이름, 포지션·유니폼이 표시된다.
  - 이름 입력, 등번호, 포지션, 유니폼 선택이 미리보기에 바로 반영된다. 유니폼은 캐릭터 색까지 바뀐다.
  - 입력은 '기본 정보', '포지션', '유니폼', '선수 이야기' 카드로 나눴다.
  - '선수 이야기' 카드에 "이야기 설정은 능력치에 영향을 주지 않습니다."를 적었다.

### 2) 선수 프로필 상세 (신규 보기)
- 홈 상단의 '프로필 · 기록 상세 ›'로 열고 '‹ 홈'으로 닫는다. 저장 상태는 바꾸지 않는 화면 전용 상태다(테스트로 확인).
- 구성:
  1. 큰 캐릭터 무대
  2. 능력: 막대와 등록 시 대비 변화, '임시 수치'
  3. 상태: 컨디션, XP
  4. 일정: 대회 D0~D7 또는 프로 구단 다음 경기
  5. 선수 정보
  6. 아마추어 기록
  7. 프로 기록(1군·평가·테스트)
  8. 계약: '임시 수치'와 계약 안내 문구
  9. 스토리 선택 기록(EP.03~05, EP.09, EP.10, EP.12)

### 3) 훈련 결과 · 일정
- **훈련 결과**: 제목은 훈련 이름이다. '오늘의 변화' 카드('임시 수치')에 XP, 컨디션, 능력 변화를 숫자와 막대로 보여 준다(예: `68 → 60 (-8)`). 아래에는 대회 일정 타임라인이 있다.
- **대회 일정**: D0~D7 칸(훈련, 경기, 드래프트)에 오늘을 네이비로 표시한다.
- **프로 구단 일정**: 'N번째 경기 · vs 구단 · 홈/원정' 목록이다. 프로 홈 '오늘' 카드와 프로필에 들어간다.

### 4) 드래프트 · 계약
- **구단 카드**: 네이비 카드에 구단 엠블럼(108px), '프로 구단', 구단 이름, 보강 포지션 칩이 있다. 내 포지션 칩은 파랑으로 강조한다.
- **계약 조건**: 타일 세 칸('임시 수치')으로 보여 준다.
  - 계약 기간: 연수만큼 막대
  - 연봉 N점
  - 계약금 N점
  - 아래에 "'점'은 검수용 임시 단위입니다. 계약 조건과 지급 정책은 출시 전에 확정합니다."를 적었다.
- **응답 기한**: 남은 일수 막대.
- **지명 화면**: 구단 담당자 말 → 구단 카드 → 제안 조건 → 응답 기한 → 대회 평가. 하단 버튼은 '계약 수락'(주), '하루 더 검토', '계약 거절'이다.
- **계약 확인 창**: 기존 `ConfirmationDialog`를 유지하고 모양만 바꿨다. 배경을 어둡게 하고 흰 둥근 창에 제목과 질문을 넣었다. 취소와 확인은 같은 버튼 스타일이다.
- **제안 거절 · 입단 테스트**: 다음 실전 평가 구단과 날짜를 보여 주고 '입단 테스트 일정 잡기'를 둔다. 테스트 날에는 구단 카드와 경기장 사진, '내 타석 직접 타격' / '전체 자동 진행'을 둔다.

### 5) 프로 입단
- **계약 완료**: 감독의 말, 구단 카드, '계약서' 카드(D7 서명, 임시 수치)를 보여 주고 '첫 번째 유니폼'으로 넘어간다.
- **입단 환영 EP.08**: 3장 모두 스토리 대화 틀을 쓴다.
  1. 구단 담당자
  2. 주인공: 구단 유니폼 색, 등번호·이름 안내
  3. 프로 감독

### 6) 경기 결과 · 선수 평가
- **경기 결과**: 제목은 '승리 5 : 3' 같은 결과와 점수다. 카드 순서:
  1. 내 경기 기록 숫자 칸
  2. 성장('임시 수치'): XP와 최근 훈련
  3. 경기 후 대화
  4. 대회 누적 기록
  5. 대회 일정
- **대회 최종 평가(D6)**: '최종 평가' 카드('임시 수치')에 평가 등급 칩, 평가 타수·안타, 경기별 기록을 둔다. 하단 버튼 'EP.06 · 감독과 마지막 대화'를 누르면 스토리 대화 틀로 마지막 대화가 열린다. 답한 뒤에는 '드래프트 대기 화면'으로 간다.
- **드래프트 대기**: 최종 평가, 대회 경기 목록, 일정, 스토리 기록, '지명 결과 확인' 버튼.

### 7) 시즌 결산 · 연봉 협상
- **EP.11 첫 공식 기록**: 감독의 말, 데뷔전 기록 숫자 칸, '프로 홈으로'.
- **EP.12 동기 기록**: 코치 대화, 내 기록, 카일·차도현 비교 카드(얼굴, 역할, 공식 기록, 비교 문장).
  - '나의 목표'는 1군 공식 결과가 생긴 뒤에만 선택 버튼이 나온다. 결과가 없을 때는 안내 문장만 보인다(저장소가 결과 없는 선택을 거부하므로 누를 수 없는 버튼을 숨김).
- **EP.13 시즌 결산**: 카드 순서:
  1. 감독의 말
  2. 계약/재계약 카드
  3. 스토리
  4. 다음 시즌 목표
  5. 구단 평가 경기
  6. 1군 공식 경기
  7. 시즌 능력 변화('임시 수치')
  8. 순위표(내 구단 강조)
  9. 시상
  10. 동기 기록
  11. 1군 통산
- **연봉 협상(재계약)**: 계약 카드('임시 수치')는 네 가지 경우를 다룬다.
  1. 유효 계약: 남은 시즌
  2. 제안 중: 현재 연봉 → 제안 연봉(변화, 같으면 '변동 없음'), 계약 기간, '재계약 수락' / '제안 거절'
  3. 수락 완료
  4. 거절 후: 재평가 테스트 직접 타격 / 일정 잡기
  - 하단 '다음 시즌 준비'는 기존과 같다.

## 4. 미확정 수치 표시 정책

- 성장 수치(XP, 능력 변화, 평가)와 계약 조건(연봉, 계약금, 기간)이 나오는 카드에는 모두 오른쪽 위에 주황 '임시 수치' 칩(`Style.provisional`)을 붙였다.
  - 대상 카드: 능력, 오늘의 변화, 성장, 최종 평가, 제안 조건, 계약서, 계약, 시즌 능력 변화, 훈련 선택, 프로 훈련 계획
- 계약 카드 아래에는 '점' 단위가 검수용 임시 단위라는 문장을 함께 둔다.
- 두 문구는 `data/ui/career_presentation.json`의 `provisional.short`, `provisional.contract`에 있다. 화면 코드에 고정하지 않았다.
- 표시하는 숫자는 기존 저장 데이터와 `career_*_review.json` 설정값 그대로다. 화면에서 새 수치를 만들거나 반올림해 바꾸지 않는다. 정수인 실수만 `60.0` → `60`으로 표시한다.

## 5. 바꾸지 않은 것

- 다음 경로와 프로젝트 설정은 `18a722d` 대비 변경 0줄이다.
  - 경기 엔진, 스토리, 성장, 계약, 저장 코드: `scripts/domain`, `scripts/services`, `scripts/infrastructure`
  - 설정과 선수 데이터: `data/config`, `data/players`
  - 프로젝트 설정: `project.godot`, `export_presets.cfg`
- 모든 버튼은 기존 저장소 함수를 같은 인자로 부른다. 기존 버튼 노드 이름(`OpeningNext`, `RegisterAthlete`, `PrepareMatch`, `NextCareerTraining`, `EnterDraftWait`, `ResolveCareerDraft`, `AcceptCareerOffer`, `WaitCareerOffer`, `RejectCareerOffer`, `ScheduleCareerTryout`, `BeginCareerWelcome`, `AdvanceCareerWelcome`, `ConfirmProDebut`, `AcceptRenewal`, `NextProSeason` 등)을 유지했다. 기존 커리어 테스트 6종이 수정 없이 통과한다.
- 계약 확인은 기존과 같은 `ConfirmationDialog`다.
- 화면 동작 차이는 다음 네 가지뿐이며, 모두 저장 데이터와 무관한 화면 내부 상태다.
  1. 프로필 상세 보기 추가
  2. EP.06 마지막 대화를 결과 화면 버튼으로 열어 스토리 대화 틀로 보여 준다. 기존에는 결과 화면 안에 대화 선택지가 함께 있었다. 선택지와 저장소 호출(`choose_dialogue`)은 같다.
  3. EP.12 목표 버튼은 첫 공식 결과 전에는 숨긴다.
  4. 재계약 연봉이 같을 때 '변동 없음'으로 표시한다.

## 6. 임시 캐릭터

- 주인공과 화자(코치, 구단 담당자, 프로 감독, 카일, 차도현)는 모두 기존 임시 SD 부품(`temp_sd`)과 기존 2.5D 리그 `front/idle` 자세를 쓴다. 문시아만 승인된 앙코르 스킨이다.
- 이번에 추가한 외형은 JSON 항목 두 개뿐이다. 새 그림, 모델, 애니메이션은 없다.
  - `club_staff`: 구단 담당자. 회색 남색 유니폼
  - `pro_coach`: 프로 감독. 네이비 유니폼
- 최종 원화나 3D 렌더가 정해지면 `data/ui/career_presentation.json`의 `skin`, `colors`만 바꾸면 된다. 화면 코드는 `Style.portrait` / `Style.figure` 한 곳에서 캐릭터를 만든다.
- 신규 캐릭터 모델링, 애니메이션 개발, 경기장 재설계는 하지 않았다. 배경은 기존 경기장 사진(`art/stadium`)이다.

## 7. 변경 파일

| 파일 | 내용 |
| --- | --- |
| `scripts/ui/career_screen.gd` | 남은 화면 전부를 새 틀로 교체. 공통 틀 `_page`·`_dock`, 오프닝 `_opening`, 생성 `_creation`, 프로필 `_profile_view`, 일정 `_schedule_section`·`_fixtures_section`, 결과 `_training_result`·`_completed`·`_evaluation`, 드래프트 `_draft_wait`·`_draft_offer`·`_draft_retry`·`_tryout_ready`·`_club_card`·`_terms_card`·`_confirm_offer`, 입단 `_pro_entry`, 시즌 `_season_report`·`_renewal_panel`·`_rival_report`·`_pro_story_page`. 기존 금색 테두리 화면 함수(`_card`, `_summary`, `_record`, `_label` 등)는 지웠다 |
| `scripts/ui/career_style.gd` | `portrait`(얼굴 배지), `provisional`(임시 수치 칩), `field`(입력칸), `timeline`(일정), `change`(변화 표시), `paint`(버튼 공통), `shown`(숫자 표시), 경고·보류 색 |
| `data/ui/career_presentation.json` | `provisional` 문구, 화자 외형 `club_staff`, `pro_coach` |
| `tools/career/capture_career_ui.gd` | 24개 상태 추가(총 33개). 드래프트·프로 상태는 기존 고정 저장본(D7, V5)과 실제 엔진 경기 결과로 만든다 |
| `tests/pb_ui_006_test.gd` | 오프닝·생성, 프로필 열기·닫기, 훈련 결과, 대회 종료·EP.06, 드래프트 → 계약 → 입단 환영 → EP.09, 제안 거절 → 입단 테스트, 시즌 결산·동기·재계약 흐름 추가 |
| `docs/pb-ui-006-r2/` | 비교 이미지 |

## 8. 비교 이미지 (`docs/pb-ui-006-r2/`)

- 모두 실제 게임 화면(720×1280)이다. 왼쪽은 `18a722d`(2차 대상 화면은 Build 33 디자인 그대로), 오른쪽은 이번 작업이다.
- 이전 화면은 `18a722d` 임시 워크트리에 같은 캡처 도구를 넣어 같은 저장 상태로 찍었다.

| 파일 | 장면 |
| --- | --- |
| `opening_compare.jpg`, `opening_story_compare.jpg` | 오프닝 1장·2장 |
| `creation_compare.jpg` | 선수 등록 |
| `profile_amateur_compare.jpg`, `profile_pro_compare.jpg`, `profile_pro_full_compare.jpg` | 프로필 상세(이전은 해당 화면이 없어 홈과 비교) |
| `home_amateur_compare.jpg`, `home_pro_prep_compare.jpg` | 홈(프로필 버튼, 구단 일정 추가) |
| `training_result_compare.jpg` | 훈련 결과 |
| `result_day1_compare.jpg`, `result_day3_compare.jpg`, `result_final_compare.jpg`, `result_final_full_compare.jpg` | 경기 결과·대회 최종 평가 |
| `closing_talk_compare.jpg` | EP.06 마지막 대화 |
| `draft_wait_compare.jpg`, `draft_offer_compare.jpg`, `draft_offer_full_compare.jpg`, `draft_confirm_compare.jpg` | 드래프트 대기·지명·계약 확인 |
| `draft_retry_compare.jpg`, `tryout_ready_compare.jpg`, `tryout_offer_compare.jpg` | 제안 거절·입단 테스트·테스트 후 제안 |
| `contract_signed_compare.jpg`, `welcome_club_compare.jpg`, `welcome_uniform_compare.jpg`, `welcome_coach_compare.jpg` | 계약 완료·입단 환영 EP.08 |
| `pro_debut_compare.jpg`, `pro_rivals_compare.jpg` | EP.11·EP.12 |
| `season_report_compare.jpg`, `season_report_full_compare.jpg`, `season_renewal_compare.jpg`, `season_renewal_full_compare.jpg` | 시즌 결산·재계약 협상 |
| `overview_r2_after.jpg` | 2차 화면 24종 한눈에 보기 |

`_full_compare`는 720×2560으로 찍은 긴 스크롤 화면이다.

## 9. 재현

```
xvfb-run -a -s "-screen 0 1440x2560x24" godot --path . --rendering-driver opengl3 \
  --script res://tools/career/capture_career_ui.gd -- --out=/abs/dir [--size=720x2560] [--only=creation,draft_offer] < /dev/null
godot --headless --path . --check-only --script res://tests/pb_ui_006_test.gd < /dev/null
godot --headless --path . --script res://tests/pb_ui_006_test.gd < /dev/null
```

## 10. 한계

- 캐릭터는 모두 임시 외형이다. 최종 승인 대상이 아니다.
- '임시 수치' 칩은 출시 전 수치 확정 후 JSON 문구를 비우거나 칩 호출을 지워야 한다. 확정 방식은 별도 결정이 필요하다.
- 계약 확인 창은 Godot 기본 `ConfirmationDialog`라서 창 크기를 600×300으로 고정했다. 글자 크기 설정을 크게 바꾸면 줄바꿈이 생길 수 있다.
- 기존 Movie Maker 캡처 도구 `tools/career/career_capture.gd`, `career_draft_capture.gd`는 다시 실행하지 않았다(NOT RUN). 노드 이름은 유지했다.
- Android 실기기 표시, 터치, 성능: NOT RUN. Build 34 통합 승인 후 확인한다.
- 프로필, 결과 화면의 캐릭터 리그 로드 시간과 메모리는 측정하지 않았다(NOT RUN). 화면당 2.5D 리그는 상단 얼굴 배지 1개에 큰 캐릭터 또는 비교 카드 얼굴이 더해져 1~3개다.
