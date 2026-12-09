# PB-ANIM-004-POC 공통 2D 투수 리그 및 역동적인 투구 애니메이션

2026-12-09 · 로컬 브랜치 `claude/pb-anim-004-poc`, 기준 `d8b50c5`(PB-ANIM-003-R2).

경기 화면의 3D 로봇 투수를 대신할 **공통 2.5D SD 투수**를 독립 프로토타입으로 만들었다. 앙코르 타자와 같은 메시 변형 리그(`prototypes/anim_003/mesh_rig.gd`, `swing_driver.gd`)를 그대로 쓰고, 투수용 뼈대·동작 데이터·드라이버만 더했다. 외형은 동작 검증용 **임시 외형**(도구로 그린 평면 도형)이며, 최종 디자인은 GPT 부품 시트 3장으로 교체한다(`PB-ANIM-004-POC_ART_SPEC.md`).

바꾸지 않은 것:
- 경기·연습·직접 타격·자동 경기 코드
- 판정, 확률, 입력 타이밍, 저장 데이터
- versionCode 26
- 앙코르 공식 디자인과 R2 외형(`encore_r2`), 앙코르 스윙 동작

새 코드와 자료는 `prototypes/anim_004/`, `tools/`, `docs/`, `tests/` 안에 있어 Android 내보내기에서 제외된다. 실제 경기 통합은 시각 품질 승인 뒤에 한다.

## 1. 결과 요약

| 요구사항 | 결과 |
| --- | --- |
| 1. 2.5D 메시 리그 최대 재사용 | 메시 변형·슬롯 교체·스프링·IK·팀 색 셰이더는 anim_003 코드 그대로. 투수는 `PitchDriver extends SwingDriver`로 자세 계산(`solve`)만 바꿨다. 공통 코드 수정은 훅 추가뿐(3절) |
| 2. 일반 선수 공통 투수 리그 | `rig_pitcher.json`: 뼈 15개(골반·가슴·머리·뒷머리 2·팔 4·다리 4·발 2), 정면 카메라 기준 |
| 3. 투구 단계 | 세트 → 와인드업(로커) → 다리 들기 → 손 분리 → 체중 이동(드리프트) → 착지 → 골반 회전 → 어깨 회전 → 레이백·팔 가속 → 릴리스 → 감속·팔로스루 → 피니시 → 복귀. `pitch.json` 키 16개, 이벤트 5개 |
| 4. 과장된 역동성 | 높은 다리 들기(발이 골반 높이), 긴 드리프트, 레이백, 원근 팔(카메라 쪽으로 커지는 팔·손), 몸 크기 1.13배 전진, 팔 스미어, 릴리스 링, 착지 흙먼지, 카메라 푸시. 특정 게임의 외형·동작을 복제하지 않고 장르 수준의 과장만 적용 |
| 5. 손 위치에서 정확한 릴리스 | 비행 공의 시작점 = 릴리스 순간 손에 든 공의 위치. 전환 간격 화면 0.025px(경기 보기)·0.054px(근접 보기), 기준 0.5px. `release-sync.jpg` |
| 6. 공 원근·속도·궤적 | 원근 깊이 비율(눈 4.0, 깊이 18)과 선형 25% 혼합, 작은 포물선, 크기 손 공(10단위) → 홈 0.020h(실제 경기 공과 같은 크기 규칙), 잔상 5개, 바닥 그림자. 비행 0.42초 |
| 7. 앙코르와 같은 SD 비율·화풍 | 2.256px/단위, 머리 170단위(전신 455단위의 37%), 외곽선·셀 음영 1단. 경기 화면 키 0.249h(3D 투수 실측과 같음) |
| 8. 팀 색·얼굴·장비 교체 | 세트 단위 로드아웃(`include`): body·face_a/b·cap_a·glove_a/b. 팀 색 마스크(R 주색, G 보조색, B 흰 천). `skins` 화면에서 3종 동시 재생 |
| 9. 시그니처 동작 재사용 | `signatures/high_kick.json`: `base`(공통 동작) + 시간 이동(`shift`) + 키 덮어쓰기·삽입만으로 만든 예시. Lucky 등 시그니처 투수 동작은 같은 형식으로 만든다(Lucky 자료는 저장소에 없음) |
| 10. 타자·투수 동시 성능 | 경기 보기(앙코르 R2 + 투수 + 공 + 효과): 무대 CPU 중앙값 2.42~2.95ms, 드로콜 48. 5절 |
| 자동 검사 | `tests/anim004_pitch_test.gd` `failures: 0`, 전체 회귀 `TOTAL pass=61 fail=0` |

## 2. 투수 리그와 동작

### 2.1 좌표와 방향

- 카메라는 포수 뒤 정면. 오른손 투수이므로 투수의 오른쪽이 화면 왼쪽이다.
- `turn`(어깨)·`hips`(골반)·`head_turn`: 0 = 가슴이 카메라 쪽, −90 = 화면 왼쪽(3루 쪽, 세트 자세), + = 화면 오른쪽.
- `depth_drop` 0.14: 카메라에 가까운 어깨가 화면에서 조금 아래로 내려온다.
- `near`: 몸 전체가 카메라 쪽으로 나오는 정도(릴리스 0.13 = 1.13배).
- `reach_r`·`reach_l`: 팔이 카메라 쪽으로 뻗는 정도. 1이면 팔 뼈가 0.55배로 짧아지고 원근 팔 그림으로 바뀐다(`PITCH_ARM_STRETCH` 1.25로 늘어남 허용).

### 2.2 투구 키(`prototypes/anim_004/pitch.json`, 길이 2.6초)

| 시각 | 키 | 동작 |
| --- | --- | --- |
| 0.00~0.30 | 세트 | 옆으로 서서 글러브를 가슴 앞에 |
| 0.42 | 로커 | 체중을 뒤로 |
| 0.62 | 다리 들기 (`lift`) | 왼발을 골반 높이로, 몸통 −108°로 더 감는다 |
| 0.72 | 손 분리 (`hand_break`) | 공이 글러브에서 손으로 |
| 0.84 | 드리프트 | 골반 먼저 열림(−66°), 던지는 손 뒤로, 글러브 앞으로 |
| 0.94 | 착지 (`plant`) | 왼발 고정, 골반 −20°, 흙먼지 |
| 0.98 | 레이백 | 어깨 −36°, 손이 머리 위 뒤로 |
| 1.02 | 릴리스 (`release`) | 어깨 +12°, 몸 1.13배, 원근 팔, 오른발 끌림 |
| 1.06 | 감속 | 팔이 몸 앞으로 |
| 1.12 | 팔로스루 | 팔이 반대쪽 무릎으로 |
| 1.30 | 피니시 (`finish`) | 균형 |
| 1.56~2.60 | 수비 자세 → 세트 복귀 | |

- 운동 사슬: 필드별 지연(`lag`)으로 골반 → 어깨 → 손 순서. 측정 회전 속도 최고점 골반 1.019초(1,299°/s) → 어깨 1.027초(2,644°/s) → 손 1.032초(6,002단위/s).
- 고정 발: 축발(오른발)은 착지 전까지, 디딤발(왼발)은 착지부터 피니시 + 0.5초까지 움직이지 않는다(IK, 오차 0.000).
- 공 상태(`pose.ball`): 손 분리 전 `glove`(보이지 않음) → 릴리스 전 `hand`(손 공) → 이후 `free`(비행 공).

### 2.3 외형 교체 (`prototypes/anim_004/skins`)

| 세트 | 부품 |
| --- | --- |
| body_a | 몸통 3방향(정면·3/4·옆, 슬롯 교체), 골반, 다리 2, 팔 2, 원근 팔 2, 던지는 손, 뒷머리 |
| face_a / face_b | 머리 3방향 + 이목구비 3방향(다른 머리카락·피부·눈) |
| cap_a | 모자 3방향(팀 색 마스크) |
| glove_a / glove_b | 글러브(장비) |

- 로드아웃 `pitcher_a`(body_a + face_a + cap_a + glove_a), `pitcher_b`(body_a + face_b + cap_a + glove_b).
- 슬롯 교체 방식 `swap`: 가장 강한 방향 그림 1장만 완전히 불투명하게 보이고, 나머지는 그 아래에 채움으로 남는다(교차 페이드 중 반투명 몸통 방지). 앙코르는 기존 교차 페이드 그대로.
- 임시 부품은 `python3 tools/build_anim004_pitcher_parts.py`로 다시 만든다.

### 2.4 시그니처 동작 (`signatures/high_kick.json`)

```json
{"base": "res://prototypes/anim_004/pitch.json", "shift": [[0.7, 0.16]],
 "keys": {"leg lift": {"pelvis": [12, -140], "foot_l": [-66, -196], ...}, ...},
 "insert": [{"t": 0.78, "pose": "balance", "foot_l": [-62, -190], ...}]}
```

- 공통 동작을 복사하지 않고 바뀌는 값만 키 이름(`pose`)으로 덮어쓴다. 0.7초 뒤를 0.16초 늦추고, 다리를 더 높이 들어 잠깐 멈추는 `balance` 키를 끼웠다. 두 손을 머리 위로 올리고 착지·릴리스·팔로스루를 더 낮고 길게 바꿨다.
- 같은 검사(고정 발, 관절, 팔 꺾임, 공 상태)를 시그니처에도 돌린다.

## 3. 공통 코드 변경 (anim_003)

| 파일 | 변경 | 앙코르 영향 |
| --- | --- | --- |
| `mesh_rig.gd` | 손 변환에 크기(`hand.scale`) 반영. 부품 z를 처음 값(`z0`)에서 다시 계산. 슬롯 `swap` 방식과 `_strongest()` | 없음: 앙코르 손 크기 1, `swap` 미사용. anim003 테스트 0건 실패 |
| `swing_driver.gd` | 스프링 하위 단계 계산용 훅 `_sim_fields()`·`_sim_bones()` 추가(기본은 기존과 같음) | 없음. 투수는 머리만 계산해 드라이버 비용 605 → 264~413µs |

## 4. 경기 화면 배치와 공 비행 (`pitch_stage.gd`)

- 실제 경기 배치를 그대로 재현: `Stadium.cover(size, 2, 1.75)`, 마운드·홈 점, 교차점 = 홈 − 0.142h(`scripts/ui/batting_field.gd`와 같은 계산). 3D 비교 화면은 `DiamondActors.arrange()`를 같은 값으로 호출.
- 크기: 3D 투수 화면 키를 실측(`measure_3d_height.gd`, 720×1280에서 세트 0.2492)해 2.5D 투수 키 0.249h로 맞췄다.
- 앙코르 타자: 스윙의 배트 스위트 스폿이 공 교차점에 오도록 배치하고, 타자 시계 = 투구 시계 − (릴리스 + 비행 0.42 − 타자 컨택)로 맞춰 공이 도착하는 순간 컨택한다.
- 화면 모드: `pitcher`(근접 2.0×), `game`(앙코르 + 투수, 1.0×), `compare`(3D vs 2.5D, 1.5×), `skins`(외형 3종), `signature`(공통 vs 하이킥).

## 5. 성능 (xvfb + llvmpipe 소프트웨어 렌더러, 720×1280, 3주기 60Hz)

`measure_stage.gd` 무대 전체(드라이버·메시 적용·공·스미어·효과·HUD):

| 모드 / 렌더러 | 무대 CPU 중앙값 / p95 (µs) | 갱신 중앙값 | 그리기 중앙값 | 렌더 CPU / GPU 중앙값 (ms) | 드로콜 중앙값 |
| --- | --- | --- | --- | --- | --- |
| game · opengl3 1회 | 2,561 / 4,102 | 2,185 | 231 | 1.57 / 8.18 | 48 |
| game · opengl3 2회 | 2,950 / 4,982 | 2,483 | 275 | 1.79 / 8.85 | 48 |
| game · opengl3 3회 | 2,420 / 4,108 | 2,148 | 219 | 1.52 / 8.03 | 48 |
| game · opengl3_es | 2,795 / 5,239 | 2,456 | 278 | 1.58 / (측정 안 됨) | 48 |
| pitcher · opengl3 | 1,160 / 2,216 | 924 | 207 | 1.12 / 6.97 | 36 |
| compare · opengl3 (3D 포함) | 1,660 / 2,522 | 1,333 | 293 | 6.83 / 9.24 | 75 |

- 참고: PB-ANIM-003-R2 앙코르 타자만의 무대 CPU 중앙값 1,705~1,803µs.
- 3D 투수 화면(`compare` 왼쪽)은 렌더 CPU가 2.5D보다 약 5ms 크다(SubViewport 3D).

`measure.gd`(캐릭터만):

| 항목 | 값 |
| --- | --- |
| 드라이버 `pose_at` | 264~413µs(실행마다 차이) · 스미어 샘플 `hand_at` 1회 112~176µs |
| 메시 적용 `apply` | pitcher_a 310µs, pitcher_b 380µs |
| 외형 적용 `set_skin` | 29~49ms(로드아웃 교체 시 1회) |
| 부품 / 정점 | 22 / 2,187 |
| 드로콜 / 비디오 메모리 | 투수 12 / 19.8MB, 투수 + 앙코르 R2 25 / 35.9MB |

- 소프트웨어 렌더러 수치라 실기기와 다르다. Android 실기기 프레임 시간은 NOT RUN(프로토타입은 APK에서 제외).

## 6. 자동 검사 (`tests/anim004_pitch_test.gd`)

| 검사 | 결과 |
| --- | --- |
| 이벤트 순서 lift < hand_break < plant < release < finish | PASS |
| 축발 이동(착지 전) / 디딤발 이동(착지~피니시+0.5) | 0.000 / 0.000 (기준 0.5) |
| 관절 간격 | 0.000 (기준 0.5) |
| 1/120초당 최대 회전: 팔 / 다리 | 27.8° / 24.9° (기준 40 / 30, 시그니처 33.7 / 25.2) |
| 운동 사슬 최고점 순서, 릴리스 손 속도 ≥ 최고의 35%, 최고점 ≤ 릴리스 + 0.06 | PASS |
| 공 상태 glove → hand → free, 릴리스 점 = 손 공 | PASS |
| 결정성(같은 시각 두 번 같은 자세) | PASS |
| 외형: 필수 부품, 얼굴 방향, `set_team`, 빈 프레임 없음, 반투명 슬롯 그림 없음, 릴리스 시 원근 팔 | PASS |
| 무대: 손 → 비행 전환 간격 / 첫 비행 프레임 이동 | 0.0251px / 1.4px (기준 0.5 / 40) |
| 비행 끝 = 교차점, 타자 컨택 동기, 스위트 스폿 = 교차점 | PASS |

## 7. 전달물

| 파일 | 내용 |
| --- | --- |
| `compare_3d_vs_25d_1x.mp4` / `_025x.mp4` | 기존 3D 투수(Build 26) vs 신규 2.5D, 1440×1280 |
| `pitcher_1x.mp4` / `_025x.mp4` | 신규 투수 근접 보기, 720×1280 |
| `game_encore_pitcher_1x.mp4` / `_025x.mp4` | 앙코르 R2 타자 + 신규 투수 동시 등장(경기 배치), 720×1280 |
| `skins_1x.mp4`, `signature_1x.mp4` | 외형 3종 교체, 공통 vs 시그니처 |
| `docs/pb-anim-004-poc/key-poses-3d-vs-25d.jpg` | 핵심 자세 8개 비교 시트 |
| `docs/pb-anim-004-poc/release-sync.jpg` | 릴리스 전후 프레임의 손 공·비행 공 표시와 간격 |
| `docs/pb-anim-004-poc/reference_board.jpg`, 시트 가이드·레이아웃, `palette.png`, `part_sheets.json` | GPT 원화 준비 |
| `PB-ANIM-004-POC-art-reference.zip` | GPT 참조 ZIP(지시문·명세·가이드·레이아웃·앙코르 화풍 기준·임시 부품·리그) |

영상은 60fps H.264, 0.25×는 1/240초 간격 프레임을 60fps로 묶었다. 영상은 전달 ZIP에만 있다(저장소 미포함).

## 8. 알려진 한계

- 외형은 임시 도형이다. 얼굴·유니폼 질감·주름이 없어 최종 인상은 GPT 원화 뒤에 판단해야 한다.
- 다리는 원근 그림이 없다. 다리 들기에서 무릎이 카메라 쪽으로 나오는 모습은 2D 굽힘으로만 표현한다. 원화 검수 때 다리 원근 그림 필요 여부를 판단한다.
- 투구 종류(구종)별 팔 각도·손목 차이, 좌투수, 견제·슬라이드 스텝은 없다. 좌투수는 화면 좌우 반전 + 동작 데이터 미러로 확장할 수 있다(미검증).
- 공 비행은 연출용 궤적이다. 실제 경기의 투구 결과·코스와 연결되지 않았다(통합 시 코스 좌표를 교차점으로 넘기면 된다).
- 성능은 소프트웨어 렌더러 측정이다. Android 실기기 측정은 통합 빌드에서 한다.

## 9. 재현

```bash
# 테스트
godot --headless --path . --script res://tests/anim004_pitch_test.gd
# 화면 (mode: pitcher | game | compare | skins | signature, speed: 1 | 0.25)
godot --path . --resolution 720x1280 res://prototypes/anim_004/pitch_stage.tscn -- --mode=game
# 성능
xvfb-run -a -s "-screen 0 720x1280x24" godot --path . --rendering-driver opengl3 --resolution 720x1280 \
  --script res://prototypes/anim_004/measure_stage.gd -- --mode=game --buttons=0
xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_004/measure.gd
# 영상 프레임
xvfb-run -a -s "-screen 0 720x1280x24" godot --path . --rendering-driver opengl3 --resolution 720x1280 \
  --script res://prototypes/anim_004/capture.gd -- --mode=game --buttons=0 --range=0,3.0,0.0166667 --out=/abs/dir --prefix=f --size=720x1280
# 릴리스 동기화 프레임·좌표
xvfb-run -a -s "-screen 0 720x1280x24" godot --path . --rendering-driver opengl3 --resolution 720x1280 \
  --script res://prototypes/anim_004/release_sync.gd -- --mode=pitcher --out=/abs/dir
# 자세 띠, 임시 부품, 원화 가이드
xvfb-run -a godot --path . --rendering-driver opengl3 --script res://prototypes/anim_004/pose_strip.gd -- --times=0,0.62,1.02 --out=/abs/strip.png
python3 tools/build_anim004_pitcher_parts.py
python3 tools/build_anim004_art_guides.py
```
