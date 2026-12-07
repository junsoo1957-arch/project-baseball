# PB-ART-004-R1 2D 캐릭터·애니메이션 기반 시스템과 에셋 규격서

2026-12-07 · 기준 `pb-integration-004` `4b3a45c`. 작업 브랜치 `claude/pb-art-004-r1-character-rig`.

최종 원화 없이 임시 SD 부품으로 본(Bone) 구조, 동작 6종, 구단 색, 에셋 교체, 경기장 교체, 사운드 이벤트를 완성했다. 원화가 도착하면 **PNG를 정해진 폴더에 넣고 JSON 한 줄을 추가**하는 것으로 교체한다. 코드는 수정하지 않는다. 이 문서의 임시 캐릭터는 동작 검증용이며 **최종 디자인이 아니다**.

| 비교·검증 자료 | 위치 |
| --- | --- |
| 관전 화면 전후(투구, 안타, 홈런, 득점) | `docs/pb-art-004-r1/before-after-auto.jpg` |
| 직접 타격 전후(포수 리그) | `docs/pb-art-004-r1/before-after-direct.jpg` |
| 역할 6종 × 동작 14개 × 6단계(홈·원정 색) | `docs/pb-art-004-r1/rig-clips-home.jpg`, `rig-clips-away.jpg` |
| 구현 영상(1배속 45초 경기, 동작 12초 반복) | 전달 ZIP `video/` (저장소에는 넣지 않음) |

---

## 1. 구조

```
data/characters/rig_spec.json      뼈대·시점·부품 캔버스·피벗·그리기 순서·역할 (에셋 규격의 원본)
data/characters/rig_clips.json     동작: 손·발 목표점, 배트·글러브 각도, 골반·몸통·머리 (IK 키)
data/characters/character_skins.json  스킨(부품 폴더) 목록, 선수·역할별 스킨 지정
data/ui/stadium_venues.json        경기장 배경과 좌표(베이스, 수비 위치, 타석, 심판, 인물 크기)
data/audio/sound_events.json       사운드 이벤트 → 파일·채널·음량 (파일이 없으면 무음)

scripts/ui/characters/rig_library.gd     규격·동작 로드, 검증, 2관절 IK, AnimationLibrary 생성
scripts/ui/characters/character_skins.gd 스킨 해석·대체 부품·좌우 반전·아틀라스 패킹
scripts/ui/characters/ball_player_rig.gd Skeleton2D + Bone2D 16개 + 부품 Sprite2D + AnimationPlayer
scripts/ui/characters/kit_recolor.gdshader  마스크 기반 구단 색 변경
scripts/ui/match/stadium_venue.gd        경기장 데이터·화면 배치 계산
scripts/ui/sound_events.gd               이벤트 해석·검증·스트림 캐시
tools/build_temp_rig_parts.py            임시 부품 90장 생성기(규격 JSON을 읽음)
assets/characters/rig/temp_sd/           임시 부품(front/back/side, 각 15부품 + 마스크)
```

### 1.1 뼈대

`root → pelvis → spine → head`, `spine → arm_upper_r/l → arm_lower_r/l → hand_r/l`, `pelvis → leg_upper_r/l → leg_lower_r/l → foot_r/l`. 모두 16개이며 Godot `Skeleton2D`와 `Bone2D`를 쓴다. 기준 키는 500 rig px(발바닥~머리 꼭대기)이다.

### 1.2 동작

동작은 **손·발 위치와 배트·글러브 각도로 작성**한다. 시작할 때 2관절 IK로 Bone2D 회전 트랙을 계산해 `AnimationLibrary`(시점별 하나)를 만든다. 부품 길이가 달라져도 손은 같은 위치에 닿는다. 그래서 원화 비율이 조금 바뀌어도 동작 데이터를 고칠 필요가 없다. `AnimationPlayer`는 수동 모드로 두고 무대 시계에 맞춰 `pose(clip, 초)`로 위치를 지정한다. 덕분에 1·2·4배속, 일시정지, 건너뛰기에서 동작과 공이 어긋나지 않는다.

| 역할 | 시점 | 동작(클립) | 이벤트 시각 |
| --- | --- | --- | --- |
| 투수 | front | `set` 대기, `pitch` 1.7초 | release 1.0초 |
| 수비수 | front | `idle`, `ready`, `run` 0.42초 반복, `catch` 0.6초, `throw` 0.7초 | catch 0.42 / release 0.4 |
| 포수 | back | `crouch`, `catch` 0.5초 | catch 0.22 |
| 타자 | back | `stance`, `swing` 1.0초, `slump`(헛스윙·아웃 후) | stride 0.3 / contact 0.42 |
| 주자 | side | `lead`, `run` 0.44초 반복(진행 방향으로 좌우 반전) | — |
| 심판 | back | `umpire` | — |

중계 무대는 PB-ART-003 재생 시간표(투구 0.10, 접촉 0.20, 착지 0.58, 주루 0.25, 송구 0.66)를 그대로 쓴다. 각 클립의 이벤트가 그 순간에 오도록 시작 시각을 당겨 실시간으로 재생한다.

### 1.3 유지한 인터페이스

경기 엔진·`MatchDirector`·화면 사이의 기존 계약은 바꾸지 않았다. `BroadcastField`의 `set_kits`, `show_snapshot`, `clear_motion`, `is_replaying` 시그니처는 같다. `CatcherForeground.kit`도 같고, 새로 추가한 것은 `receive(seconds)` 하나다. 경기 결과는 엔진에서 받은 확정 이벤트를 그리기만 한다. 같은 시드의 다이제스트는 1·2·4배속에서 전후 동일하다(§8).

---

## 2. 에셋 규격 (최종 원화 제작자용)

### 2.1 공통 규칙

| 항목 | 규격 |
| --- | --- |
| 파일 형식 | PNG-32(RGBA, 8bit), **투명 배경**, sRGB, 압축 레벨 무관 |
| 해상도 | 부품 캔버스 크기는 아래 표의 rig px × 스킨 `scale`. **납품 권장 scale 1.0**(키 500px 캐릭터 = 표의 크기 그대로). 원본(마스터)은 scale 2.0으로 그려 보관하고, 납품 시 축소한다. 임시 부품은 scale 0.5다 |
| 캔버스 | 부품마다 **캔버스 크기와 피벗 위치를 정확히 지킨다**. 피벗은 관절 회전 중심이며, 캔버스 안의 위치는 고정된다. 여백은 투명으로 남긴다 |
| 관절 겹침 | 관절 쪽 끝을 피벗보다 **8~16 rig px 더 길게** 둥글게 그린다. 회전할 때 틈이 생기지 않게 한다(어깨·팔꿈치·엉덩이·무릎·발목·허리·목). 부품 끝에 그림자나 외곽선을 닫지 않는다 |
| 외곽선 | 바깥 외곽선 4~6 rig px, 진한 남색·갈색 계열 1색 권장. 관절 겹침 부분은 바깥쪽에만 그린다 |
| 빛 방향 | 왼쪽 위 45° 고정. 모든 부품과 시점이 같다 |
| 반투명 | 가장자리 안티앨리어싱만 허용. 부품 내부의 반투명 효과(광택 번짐 등)는 쓰지 않는다 |
| 색 변경 영역 | 유니폼 상의·모자·헬멧·스타킹 등은 **무채색 회색(평균 밝기 158/255 = 0.62)** 으로 명암을 넣어 그린다. 실제 색은 셰이더가 입힌다(§2.6) |
| 고정 색 영역 | 피부, 머리카락, 눈, 배트, 글러브, 신발 밑창, 포수 장비 금속은 실제 색으로 그린다. 마스크에서 제외한다 |
| 파일명 | 영어 소문자와 밑줄만 쓴다. `<스킨 폴더>/<시점>/<부품>.png`, 마스크는 `<부품>_mask.png` |

### 2.2 시점(뷰) 3종

| 시점 | 쓰는 역할 | 방향 | 좌우 |
| --- | --- | --- | --- |
| `front` | 투수, 수비수 | 카메라를 정면으로 본다(살짝 위에서 내려다본 3/4가 아닌 정면) | 캐릭터의 오른쪽이 화면 왼쪽. 왼쪽 팔·다리 파일이 없으면 오른쪽을 좌우 반전해 쓴다 |
| `back` | 타자, 포수, 심판 | 투수 쪽을 본다(등과 뒤통수가 보임) | 캐릭터의 오른쪽이 화면 오른쪽. 왼쪽은 오른쪽 반전 |
| `side` | 주자 | 화면 오른쪽을 향한 옆모습 | 오른쪽 팔·다리가 앞(관객 쪽). 뒤쪽 팔·다리는 오른쪽 파일을 어둡게 해 쓴다. 왼쪽으로 달릴 때는 노드 전체를 반전한다 |

### 2.3 부품 표 (rig px, scale 1.0 기준)

피벗과 끝점(tip)은 캔버스 왼쪽 위가 (0,0)이다. 끝점은 다음 관절이 붙는 위치다. 부품은 **아래로 늘어진 차렷 자세**로 그린다. 팔·다리는 피벗이 위, 끝점이 아래에 오게 세로로 그린다.

| 부품 파일 | 뼈 | 캔버스 W×H | 피벗(관절) | 끝점 | 변형·비고 |
| --- | --- | --- | --- | --- | --- |
| `head` | head | 280×280 | 140,262 (목) | — | 얼굴·머리카락. 모자 없이 |
| `cap` / `helmet` / `catcher_helmet` | head | 280×280 | 140,262 (목) | — | 머리 위에 겹치는 모자류. `head`와 같은 캔버스 위치에 맞춘다 |
| `torso` / `torso_catcher` | spine | 160×140 (side 130×140) | 80,124 (허리) (side 62,124) | — | 포수는 가슴 보호대 포함 |
| `pelvis` | pelvis | 120×80 (side 110×80) | 60,20 (벨트) (side 52,20) | — | 벨트·바지 윗부분 |
| `arm_upper_r` | arm_upper_r | 48×88 | 24,16 (어깨) | 24,76 | 소매 포함 |
| `arm_lower_r` | arm_lower_r | 44×88 | 22,14 (팔꿈치) | 22,68 | 손목·맨손 포함 |
| `leg_upper_r` | leg_upper_r | 58×96 | 29,16 (엉덩이) | 29,79 | |
| `leg_lower_r` / `leg_lower_r_catcher` | leg_lower_r | 52×96 | 26,14 (무릎) | 26,76 | 스타킹. 포수는 정강이 보호대 |
| `foot_r` | foot_r | 90×40 | 45,12 (발목) (side 32,12) | — | 신발. 밑창이 발목 아래 약 19px에 오게 |
| `glove` | hand_l | 76×76 | 38,38 (손바닥) | — | 투수·수비수·포수 |
| `bat` | hand_r | 36×250 | 18,212 (손잡이) | 18,14 | 배트 끝이 위를 향하게 세로로 |
| `*_l`(선택) | 왼쪽 뼈 | 오른쪽과 같음 | 같음 | 같음 | front·back은 없으면 반전, side는 없으면 오른쪽을 어둡게 |

시점별 필수 파일은 15장(머리 1, 모자류 3, 몸통 2, 골반 1, 팔 2, 다리 3, 발 1, 글러브 1, 배트 1)이다. 마스크까지 30장이며 3시점이면 90장이다. 부품을 뺀 스킨도 쓸 수 있다. 빠진 부품은 기본 스킨에서 가져오므로 **머리만 먼저 교체**하는 식의 단계적 적용이 가능하다.

### 2.4 그리기 순서(레이어)

아래가 먼저(뒤), 오른쪽 끝이 맨 앞이다. 원화는 이 겹침을 전제로 그린다.

> PB-CHAR-002에서 장식·소품 층(`back_deco`, `front_deco`, `tail`, `head_deco`, `prop_r`, `prop_l`)을 더했다. 현재 순서는 `docs/PB-CHAR-002_CHARACTER_SKINS.md` §3.3을 따른다. 아래 R1 부품끼리의 순서는 같다.

- **front**: 오른다리(위→아래→발) · 왼다리 · 골반 · 몸통 · 배트 · 오른팔(위→아래) · 왼팔 · 글러브 · 머리 · 모자
- **back**: 오른다리 · 왼다리 · 골반 · 몸통 · 오른팔 · 왼팔 · 글러브 · 머리 · 헬멧 · 배트
- **side**: 뒤팔(왼) · 글러브 · 뒤다리(왼) · 앞다리(오른) · 골반 · 몸통 · 머리 · 헬멧 · 배트 · 앞팔(오른)

### 2.5 비율과 스타일 방향(확정 아님)

임시 부품은 2.5등신 SD이며 머리 폭이 몸통의 약 1.7배다. 이 비율은 동작 검증용이다. 최종 비율과 캐릭터 방향은 `docs/PB-CHAR-001_CHARACTER_DIRECTION.md`를 따른다. 부품 캔버스 안에서 비율을 바꿔도 피벗 위치만 지키면 IK가 손·발을 맞춘다. 머리는 280×280 안을 채우는 것이 기본이다. 캔버스를 넘는 장식은 더 큰 PNG와 `skin.json` 피벗으로 넣는다(§2.7).

### 2.6 구단 색 마스크

`<부품>_mask.png`는 컬러 파일과 크기가 같은 RGB 이미지다(알파 무시). 채널마다 0~255 가중치를 가진다.

| 채널 | 영역 | 예 |
| --- | --- | --- |
| R | 주 색(`main`) | 상의, 모자·헬멧 몸체, 스타킹 |
| G | 보조 색(`accent`) | 모자 챙, 소매 줄, 등번호, 벨트, 단추선 |
| B | 바지 색(`pants`) | 바지, 다리 위쪽 |
| 0 | 고정 색 | 피부, 머리카락, 배트, 글러브, 신발, 포수 장비 금속 |

셰이더는 마스크된 픽셀의 밝기를 0.62(회색 158)에 대한 비율로 읽는다. 0.62 이하는 구단 색을 그만큼 어둡게 하고, 0.62 이상은 흰색 쪽으로 밝힌다. 따라서 색 변경 영역은 **무채색 회색 명암**으로 그리면 원화의 그림자와 하이라이트가 어떤 구단 색에서도 유지된다. 가장자리는 컬러 파일의 안티앨리어싱과 같은 폭으로 부드럽게 한다. 구단 색은 PB-ART-003의 `TeamPalette`가 정하며 원정 충돌 보정도 그대로 적용된다.

### 2.7 스킨 등록

1. 폴더를 만든다: `assets/characters/rig/<skin_id>/{front,back,side}/`. 예: `assets/characters/rig/sd_v1/front/head.png`.
2. Godot 편집기를 열거나 `godot --headless --path . --import`로 가져오기를 실행한다. 생성되는 `.import` 파일은 함께 커밋한다.
3. `data/characters/character_skins.json`에 항목을 추가한다.

```json
"skins": {
  "temp_sd": { "...": "기존" },
  "sd_v1": { "root": "res://assets/characters/rig/sd_v1", "scale": 1.0, "final": true, "label": "SD v1" }
},
"default_skin": "sd_v1",
"players": { "player-original-id": "sd_v1_ace" },
"roles": { "umpire": "sd_v1_umpire" }
```

- `default_skin`을 바꾸면 모든 인물이 새 스킨을 쓴다. 빠진 부품은 이전 기본 스킨이 아니라 **새 기본 스킨 안에서만** 찾는다. 단계적으로 교체하려면 기본은 `temp_sd`로 두고 `roles`로 역할별로 지정한다.
- `players`는 **선수 원본 ID**를 쓴다. 카드 인스턴스 ID는 쓰지 않는다. 같은 선수의 카드 여러 장이 같은 외형을 쓴다.
- 피벗이 표와 다를 때는 스킨 폴더에 `skin.json`을 둔다: `{"pivots": {"front/head": [140, 258]}}`. 값은 **그 PNG의 픽셀 좌표**다(rig px × scale이 아님). 캔버스보다 큰 이미지(큰 귀·갈기·꼬리 등)도 이 값으로 관절 위치를 맞춘다. (PB-CHAR-001에서 정정)
- 기기에서 바로 미리 보려면 `root`를 `user://` 폴더로 지정해도 된다. 이때는 가져오기 없이 PNG를 직접 읽는다.

> PB-CHAR-002: 스킨 상속(`base`), 중계·근접 해상도(`stage_scale`, `stage` 폴더), `skin.json`의 `tips`·`show`, 표정 머리와 장식 층은 `docs/PB-CHAR-002_CHARACTER_SKINS.md` §3을 따른다. `base`를 쓰면 기본 스킨을 바꾸지 않고도 새 공통 세트에서 부품을 물려받는다.

검증: `godot --headless --path . --script res://tests/character_rig_test.gd`는 스킨 목록, 부품 누락, 아틀라스 겹침, 캔버스 크기(임시 스킨)를 검사한다. `tests/rig_capture.gd`로 역할×동작 시트를 다시 찍어 확인한다.

### 2.8 원화를 부품으로 만드는 절차

1. 아래 프롬프트로 시점별 **전신 기준 이미지**(차렷, T자 아님, 팔을 몸에서 약간 띄움)를 만든다.
2. 이미지 편집기에서 관절 위치를 기준으로 부품을 잘라 낸다. 겹칠 부분은 덧그려 둥글게 연장한다(§2.1).
3. 임시 부품 PNG(`assets/characters/rig/temp_sd/<view>/<part>.png`를 2배 확대)를 템플릿 레이어로 깔고, 피벗과 끝점을 맞춰 배치한다.
4. 색 변경 영역을 회색으로 바꾸고 마스크를 칠한다(R·G·B 레이어 3개 → RGB 합성).
5. §2.7로 등록하고 시트로 확인한다.

---

## 3. 이미지 생성 프롬프트 (ChatGPT 등)

이미지 생성기는 정확한 피벗을 맞추지 못한다. 그래서 **기준 전신 이미지와 부품 시트를 생성하고, 자르기와 배치는 §2.8의 수작업**으로 한다. 프롬프트는 영어가 결과가 안정적이다. `[ ]` 부분은 아트 디렉션에서 정한다.

### 3.1 공통 스타일 문단 (모든 프롬프트 앞에 붙임)

```
Original mobile baseball game character art, chibi SD proportions (about 2.5 heads tall, large head,
compact body), clean cel shading with 2 tones plus a soft highlight, light from the upper left at 45 degrees,
dark navy outline 5 px thick, flat transparent background (PNG with alpha, no floor, no shadow, no scenery),
no text, no logos, no team names, no real brands, no real players. [art direction notes]
```

### 3.2 시점별 전신 기준 이미지

```
[COMMON] Full body, standing neutral pose, arms slightly away from the body, legs straight and slightly apart,
FRONT view facing the camera exactly (not three-quarter), symmetrical. Baseball uniform painted in NEUTRAL GREY
(jersey, cap, stockings mid grey #9E9E9E with grey shading), pants light grey #D0D0D0, belt dark grey.
Skin, hair, eyes, glove and shoes in natural colors. Height fills 90% of a 1024x1024 canvas.
```

- BACK: `BACK view, seen from directly behind, looking toward the pitcher, number area left blank, batting helmet with one ear flap on the right side of the image`
- SIDE: `SIDE profile facing right, running-ready posture, near arm and near leg fully visible`
- 포수: `BACK view crouched, catcher's helmet and mask, chest protector and shin guards in neutral grey, mitt on the left hand`
- 심판: `BACK view, dark navy shirt, grey slacks, black cap` (심판은 마스크를 비워 둔다)

### 3.3 부품 시트

```
[COMMON] Character parts sheet for 2D skeletal animation, same character as the reference image.
Separate pieces laid out in a grid with generous transparent gaps, nothing overlapping:
head without cap; cap; batting helmet; upper arm with sleeve; forearm with bare hand; thigh; shin with stocking;
shoe in [front|back|side] view; torso without arms and head; pelvis with belt.
Each limb piece drawn vertically hanging down, joint ends rounded and extended so they overlap when rotated.
Uniform areas in neutral grey only. [front|back|side] view.
```

### 3.4 소품

```
[COMMON] A single wooden baseball bat, vertical, barrel at the top, handle and knob at the bottom,
36:250 aspect ratio, light ash wood with a darker handle grip tape.
```
```
[COMMON] A single baseball fielder's glove seen from the palm side, brown leather, square composition,
[front|back|side] view.
```

### 3.5 마스크 보조

```
Same image as provided. Replace every pixel of the jersey, cap and stockings with pure red #FF0000,
the cap brim, sleeve trims, number and belt with pure green #00FF00, the pants with pure blue #0000FF,
and everything else with pure black #000000. Keep the exact silhouette and edges. No shading.
```

생성된 마스크는 반드시 컬러 부품과 겹쳐 가장자리를 확인하고 수정한다.

---

## 4. 경기장 배경 교체와 세로 화면

`data/ui/stadium_venues.json`에 경기장을 추가하고 `broadcast` 값을 바꾸면 중계 무대 배경, 인물 위치, 크기가 함께 바뀐다.

| 항목 | 설명 |
| --- | --- |
| `texture` | 배경 이미지(`res://assets/stadiums/...`). 권장: 세로형 **1080×1920**(9:16) WebP 또는 PNG. 현재 임시 소스는 가로형 돔 이미지 |
| `visible` | 화면에 반드시 보여야 하는 이미지 폭·높이 비율. 가로형 이미지는 [0.5,0.5]로 내야 중앙을 확대해 쓴다. 세로형 전용 이미지는 [0.9,0.9] 권장 |
| `top_bias` | 남는 높이를 위(0)와 아래(1) 중 어디로 보낼지 |
| `bases` | 1·2·3루·홈의 이미지 비율 좌표 |
| `fielders` | LF CF RF 3B SS 2B 1B P C 위치 |
| `batter_box`, `umpire`, `fence_y` | 타자 발 위치, 심판 위치, 담장 높이(홈런 궤적 기준) |
| `figures` | 역할별 인물 키(이미지 높이 대비) |
| `depth` | 원근 보정: `far_y`에서 `far_scale`배, `near_y`에서 1.0배 |

세로 화면 대응: 무대 크기와 관계없이 `visible` 영역을 지키는 최소 확대로 맞춘다. 남는 영역은 `backdrop_tint`로 채운다. 720×1280, 360×800, 340×400, 1068×1280(폴드 펼침), 720×1840(폴드 커버) 캡처로 확인했다. 좌표 찍기는 이미지 편집기에서 픽셀 좌표를 이미지 크기로 나눈다. 검증은 `character_rig_test.gd`(좌표가 화면 안에 있는지)와 `match_capture.gd`로 한다.

배경 이미지 생성 프롬프트(참고):

```
Original fictional baseball stadium for a mobile game, vertical 9:16 broadcast camera from behind home plate,
high angle looking toward center field, full infield diamond visible in the lower 60% of the image,
home plate near the bottom center, outfield fence and stands in the upper part, no players, no text,
no logos, no real stadium, bright daytime [or night lights], clean painterly game art style.
```

---

## 5. 사운드 이벤트

화면은 `sound_event(name)` 신호를 내고, `Presentation.play_event(name)`가 `data/audio/sound_events.json`을 해석한다. 파일 목록이 비어 있으면 대체 합성음을 쓰고, 그것도 없으면 무음이다. 지금은 새 이벤트 모두 파일이 없으므로 **기존 소리와 동작이 같다**.

| 이벤트 | 시점 | 채널 | 기본 음량 |
| --- | --- | --- | --- |
| `pitch_release` | 투수가 공을 놓을 때 | sfx | −6 dB |
| `bat_contact` | 인플레이 타구 접촉(아웃 포함) | sfx | 0 dB, 음높이 ±5% 무작위 |
| `mitt_catch` | 포수 미트 포구(관전 화면 삼진·볼넷) | sfx | −2 dB |
| `glove_catch` | 야수 포구(뜬공·직선타 아웃) | sfx | −4 dB |
| `throw` | 야수 송구 | sfx | −8 dB |
| `crowd_cheer` / `crowd_roar` | 안타 / 홈런 | crowd | −4 / 0 dB |
| `home_run_fanfare` | 홈런 공이 담장을 넘을 때 | sfx | −2 dB |
| `run_scored` | 주자 홈인(주자마다 1회) | crowd | −2 dB |
| `strikeout_call` | 삼진 판정 | sfx | −4 dB |
| `crowd_ambience` | 경기 시작(반복) | ambience | −14 dB |
| `bgm_match` | 경기 시작(반복) | bgm | −12 dB |
| `swing` `miss` `contact` `good` `perfect` `hit` `home_run` | 기존 직접 타격 큐(직접 타격의 타격음·포구음은 이 큐로 교체) | sfx | 파일을 넣으면 합성음 대신 재생 |

파일 추가: `assets/audio/`에 OGG(배경 반복은 OGG 루프, 짧은 효과음은 WAV 또는 OGG 44.1kHz)를 넣는다. `"files": ["res://assets/audio/bat_contact_01.ogg", "...02.ogg"]`처럼 등록한다. 여러 개면 무작위로 고른다. `"mute": true`로 한 이벤트만 끌 수 있다. 설정의 소리 끄기를 켜면 반복음도 멈춘다. 동시 재생 수는 채널의 `voices`로 제한한다.

---

## 6. 변경 파일 목록

신규(Claude UI 영역):

- `data/characters/rig_spec.json`, `rig_clips.json`, `character_skins.json`
- `data/ui/stadium_venues.json`, `data/audio/sound_events.json`
- `scripts/ui/characters/rig_library.gd`, `character_skins.gd`, `ball_player_rig.gd`, `kit_recolor.gdshader`
- `scripts/ui/match/stadium_venue.gd`, `scripts/ui/sound_events.gd`
- `assets/characters/rig/temp_sd/` (PNG 90장 + `.import`), `tools/build_temp_rig_parts.py`
- `tests/character_rig_test.gd`(회귀 묶음에 포함), `tests/rig_capture.gd`(캡처 도구, 회귀 제외)
- `docs/PB-ART-004-R1_CHARACTER_RIG.md`, `docs/pb-art-004-r1/*.jpg`

수정:

| 파일 | 영역 | 변경 |
| --- | --- | --- |
| `scripts/ui/match/broadcast_field.gd` | Claude(PB-ART-003) | 코드 그림 인물 → 본 리그 15명(수비 9, 타자, 심판, 주자 4). 경기장 JSON 사용, 재생 중 사운드 이벤트 신호. 공개 메서드는 동일 |
| `scripts/ui/match/catcher_foreground.gd` | Claude(PB-ART-003) | 코드 그림 포수 → 포수 리그, `receive()` 추가 |
| `scripts/ui/batting_field.gd` | UI | `render()`에 4줄 추가: 포수에게 투구 도착 시각을 전달 |
| `scripts/ui/spectator_view.gd` | UI | 무대 사운드 신호 연결. 경기 시작 시 관중·BGM 이벤트, 화면을 닫을 때 반복음 정지(16줄) |
| `scripts/ui/presentation.gd` | **공유(자동 로드)** | 아래 상세 |

`presentation.gd` 변경 상세(기존 함수의 동작은 파일이 없을 때 동일):

- 상수 `SoundEvents`와 변수 `_voices`, `_loops` 추가.
- `play(cue)`: 이벤트 표에서 `mute`면 반환한다. 파일이 지정되어 있으면 파일을 재생하고, 아니면 기존 합성음 경로를 그대로 탄다.
- 신규 `play_event(name)`: 파일, 대체 합성음, 무음 순으로 처리한다. 신규 `stop_loop(channel)`, `stop_loops()`, `_play_file(event)`(채널별 음성 풀)를 추가했다.
- `save_option("sound", false)`일 때 `stop_loops()`를 호출한다.
- 저장 키, 설정 키, 기존 시그니처는 변경하지 않았다.

변경하지 않음: 경기 엔진(`scripts/domain`, `scripts/application`), 확률·밸런스 JSON, 성장, 보상, 저장, 영입, 리그 및 Codex 담당 파일, `play_match_screen.gd`, `batting_screen.gd`, PB-ART-001 문서.

---

## 7. 제한과 후속 작업

- 직접 타격 화면의 타자와 투수는 기존 PB-017 프레임 스프라이트를 쓴다. 투구·타격 판정 타이밍 테스트(`pitch_motion_r1_test`, `live_batting_motion_test`)와 직결되므로 이번에는 포수만 리그로 바꿨다. 같은 리그(`batter` back, `pitcher` front)로 교체하는 작업은 최종 원화 도착 후 후속으로 진행한다.
- 임시 부품은 디자인 확정이 아니다. 얼굴 표정, 등번호 숫자, 선수별 외형 차이는 원화 단계에서 정한다.
- 실제 사운드 파일, Android 실기기 프레임률과 발열은 측정하지 않았다(NOT RUN).
- 현재 배경은 가로형 돔 이미지의 중앙을 확대해 쓴다. 세로 전용 배경이 오면 `visible`을 넓혀 해상도 손실을 줄일 수 있다.

## 8. 검증 요약

상세 명령과 결과는 `docs/TEST_PLAN.md`의 PB-ART-004-R1 절에 있다.

| 항목 | 결과 |
| --- | --- |
| 전체 회귀 `tests/*_test.gd` | 53/53 PASS(신규 `character_rig_test` 포함) |
| 같은 시드 다이제스트 1·2·4배속 | 11 `1bbc33c45bb047c4`, 12 `38b05bd41970ea83`, 13 `73fb08dd2e7a4781`. 전후 동일 |
| 경기 시간 평균 | 1배속 69.7 → 69.6초, 2배속 34.8 → 34.8초, 4배속 12.7 → 12.7초 |
| 렌더(xvfb, 720×1280, 1배속 900프레임) | 드로 콜 평균 374 → 116, 프레임 간격 평균 10.8 → 7.6ms, 노드 155 → 698, 비디오 메모리 39.6 → 47.6MB |
| 무대 15명 갱신 비용(헤드리스) | 프레임당 약 0.8ms |
