# PB-ANIM-006-POC 인수인계

2026-12-10 · 다음 세션에서 이어서 작업하기 위한 요약이다. 상세 근거는 `docs/PB-ANIM-006-POC.md`, 검증 기록은 `docs/TEST_PLAN.md`의 PB-ANIM-006-POC 절에 있다.

## 1. 상태

- 브랜치 `claude/pb-anim-006-poc`(로컬만). 기준 Build 29 `6cc60cd`. 커밋 `9bd0107`(본 작업), `f61811b`(팩 검사 기록), 이 문서 커밋.
- 원격 푸시와 main 병합은 하지 않았다. 게임 코드·데이터·판정·입력 타이밍은 바뀌지 않았다.
- 권고 방식: **C(공통 리그 + 자세별 팔·손 원화)**. 사용자 승인 전이다.

## 2. 방식별 핵심 결과

| 방식 | 핵심 결과(1배속, 입력 −0.4~+0.6초) | 판단 |
| --- | --- | --- |
| A 관절 메시(Build 29) | 주먹 최대 이동 86.9/98.3. 임팩트 때 어깨→손 화면 25유닛(참조 원화 약 100) | 투영 문제라 수치 조정으로 해결 불가 |
| B 자세별 팔 전체 교체 | 주먹 184.5/160.1(키의 약 40% 튐), 교체 5/10회 | 1배속 스윙 부적합 |
| C 리그 + 자세별 팔·손 | 주먹 75.4/49.7, 팔 끝–장갑 틈 최대 8.1(0.25배속 11.3, 장갑 반지름 15). 배트–공 위치 Build 29와 같음 | **권고** |
| D 전신 키포즈 | 임팩트 그림이 공 도착 0.22초 전에 나옴, 배트가 공 아래를 지남, 투수 릴리스 그림 없음 | 그림 품질 최고, 비용·동기화 문제 |

## 3. 원화 제작 규격(요약)

전체 규격은 `docs/PB-ANIM-006-POC.md` 3·4장이다. 좌표 원본은 `prototypes/anim_006/pose_art.json`과 `prototypes/anim_006/art/meta.json`이다.

- 최소 세트:
  - 타자 6자세(ready, load, contact, extension, finish, recoil) × (오른팔, 왼팔, 양손 그립) = 18장.
  - 투수: 세트, 코킹(기존 원화 있음), 릴리스, 팔로스루 = 6~7장.
- 최우선: 타자 extension·contact, 투수 릴리스.
- 카메라: 게임 직접 타격과 같은 포수 뒤 후방 시점. 좌우 규약은 B01(준비 때 손은 머리 오른쪽, 피니시 때 왼쪽 어깨 위).
- 해상도: 일반 스킨 2.256px/유닛. 원화는 2배(4.5px/유닛)로 그린다. 그립 144×180px. 팔 약 150~330 × 100~230px.
- 투명 PNG(RGBA, 비프리멀티), 여백 8px 이상. 외곽선 #221A26, 약 4.5px. 팀색 영역은 마스크 PNG(R 채널).
- 기준점: 그림마다 어깨점과 손목(커프)점, 그립은 양 주먹 중심과 각 커프점.
- 파일명: `batter_<pose>_arm_r|arm_l|grip.png`, `pitcher_<pose>_arm_r.png`.

## 4. 완료와 미완료

| 항목 | 상태 |
| --- | --- |
| Build 29 자세 분석, A/B/C/D 비교, 측정 | 완료 |
| 독립 프로토타입 `prototypes/anim_006/` | 완료. Android 내보내기 제외 확인 |
| 비교 이미지 5장 `docs/pb-anim-006-poc/`, 영상 6개(전달 ZIP `videos/`) | 완료 |
| 원화 목록·규격·작업량 추정 | 완료(작업 시간은 추정값) |
| 회귀 `TOTAL pass=66 fail=0`, `git diff --check`, `git show --check`, 깨끗한 작업 트리 팩 검사 | PASS |
| 실기기 1배속 체감 | NOT RUN |
| 최종 원화 품질 | NOT RUN(임시 원화만 사용) |
| 게임 통합 | NOT RUN(이번 범위에서 금지) |
| 실기기 성능 | NOT RUN |

## 5. 다시 실행하는 방법

```
# 임시 원화 다시 만들기
python3 prototypes/anim_006/make_pose_art.py

# 정지 이미지(타자 c, 투수 c, 관절 표시)
xvfb-run -a -s "-screen 0 1280x1440x24" godot --path . --rendering-driver opengl3 \
  --script res://prototypes/anim_006/approach_stage.gd -- --out=<dir> --mode=stills --variant=c --pvariant=c --guides

# 영상 프레임(1배속 30fps). variant a|b|c|d, pvariant a|c|d
xvfb-run -a -s "-screen 0 1280x1440x24" godot --path . --rendering-driver opengl3 \
  --script res://prototypes/anim_006/approach_stage.gd -- --out=<dir> --mode=video --fps=30 --speed=1 --tail=2.6 --variant=c --pvariant=c
```

- 정상 실행이면 `ANIM006_STAGE ... result=ball_in_play/perfect`가 출력된다. 영상 모드는 `frame_%05d.png`와 `frames.json`(프레임별 관절점, 팔 끝 틈)을 쓴다.
- 영상 합성, 비교 그림, 측정 스크립트(`render.sh`, `compose.py`, `figs.py`, `sheet.py`, `jumps.py`)는 저장소에 넣지 않았다. 전달 ZIP의 `logs/scripts/`에 있다. 경로는 작업 세션용 임시 폴더로 고정돼 있어 쓰기 전에 바꿔야 한다.

## 6. 주의 사항

- `.uid`, `.import`, `*_delivery/` 폴더는 커밋하지 않는다. 로컬 전달 폴더는 내보내기 제외 목록에 없다. 팩 검사는 깨끗한 작업 트리(`git worktree add --detach`)에서 한다.
- 함께 발견한 것(수정하지 않음): 기존 원화의 손 위치 규약 불일치(B01 오른쪽, r3 왼쪽). `assets/characters/mesh/batter/swing.json`의 `_about` 문장 28번 반복.
- C에서 피니시→복귀 구간 팔 끝 틈(최대 11.3)이 가장 크다. 이 구간 원화를 1장 더 그리면 줄어든다.

## 7. 다음 단계(사용자 승인 필요)

1. 좌우 규약 B01 확정.
2. C 원화 의뢰(3장 규격).
3. 원화를 `prototypes/anim_006/art/`의 같은 이름으로 넣고 `meta.json` 기준점을 갱신한 뒤 같은 스테이지로 다시 비교한다. 실기기 1배속으로 확인한다.
4. 승인 뒤 게임 통합. 입력·판정은 두고 표시 계층만 바꾼다.
