# PB-CHAR-002 개성형 캐릭터 적용 시스템: 에셋 적용 규격과 인수인계

2026-12-07 · 기준 `1048c81`(PB-CHAR-001). 기반 `pb-integration-004` `4b3a45c`. 작업 브랜치 `claude/pb-char-002-character-skins`.

PB-ART-004-R1 리그를 **역할별 외형**에서 **선수 원본 ID별 외형**으로 확장했다. 캐릭터마다 배트·글러브·모자·특수 소품, 표정, 앞뒤 장식(망토·귀·꼬리 등), 중계용·근접용 해상도를 따로 가질 수 있다. 최종 원화가 들어오면 **PNG 폴더와 JSON 한 줄**로 캐릭터를 추가한다. 코드는 고치지 않는다.

비정형 소품은 데모 스킨 4종으로 확인했다. 첼리스트 타자, 주사위 투수, 요리사 타자, 여우 장난꾸러기다. 데모 스킨은 테스트 자료이며 **캐릭터 디자인이 아니다**. 저장소에는 `tests/fixtures/`에 두고 APK에서는 제외한다.

| 산출물 | 위치 |
| --- | --- |
| 데모 스킨 5종 × 역할·동작 7가지 | `docs/pb-char-002/demo-lineup.jpg` |
| 표정 4종(기본·집중·기쁨·실망), 정면·옆모습 | `docs/pb-char-002/expressions.jpg` |
| 중계(stage)·근접(close) 해상도 비교와 아틀라스 크기 | `docs/pb-char-002/tiers.jpg` |
| 실제 경기 중계 무대의 선수별 외형(여우 타자, 주사위 공, 주사위 투수, 여우·요리사 주자) | `docs/pb-char-002/stage-demo-skins.jpg` |
| 구현 영상: 데모 캐릭터 20초, 데모 스킨 경기 1배속 40초 | 전달 ZIP `video/` (저장소에는 넣지 않음) |
| 회귀 테스트·성능 측정 | §7, `docs/TEST_PLAN.md` "PB-CHAR-002" |

---

## 1. 구현 범위와 결과

| 요청 | 구현 |
| --- | --- |
| 1. 선수 ID 기반 개별 외형 | 중계 무대가 경기 명단(카드 인스턴스 ID → 선수 원본 ID)을 받는다. 타자·투수·포수·주자는 그 선수의 스킨을 입는다. 수비수는 기본 정책상 역할 스킨을 쓴다(§5.3에서 변경 가능). 직접 타격 포수도 수비 팀 포수의 스킨을 입는다 |
| 2. 배트·글러브·모자·특수 소품 | 캐릭터 폴더에 `bat`·`glove`·`cap`/`helmet`/`catcher_helmet`을 넣으면 교체된다. 크기와 손잡이·끝점은 `skin.json`으로 정한다. 새 소품 층 `prop_r`·`prop_l`(손에 드는 물건)과 `ball`(던지는 공 그림)을 추가했다. 소품은 지정한 동작에서만 보이게 할 수 있다(`show`) |
| 3. 표정 교체 | `head_focus`·`head_joy`·`head_upset`. 무대가 상황에 맞게 바꾼다(투구·타격 직전 집중, 안타·홈런 기쁨, 삼진·아웃 실망 등). 없는 표정은 기본 머리로 대체한다 |
| 4. 전후면 장식 층 | `back_deco`(망토·연미복 꼬리), `front_deco`(나비넥타이·앞치마), `tail`(꼬리), `head_deco`(귀·요리사 모자·머리 위 소품). 시점마다 몸의 앞뒤 순서를 정했다(§3.3) |
| 5. 중계용 저해상도·직접 타격용 고해상도 분리 | 등급 2개: `stage`(중계, 기본 0.5배)와 `close`(직접 타격·근접, 스킨 해상도). 같은 원화에서 자동 축소하거나 미리 만든 `stage` 폴더를 쓴다. `tools/make_stage_skin.py`가 축소본을 만든다 |
| 6. 캐싱·메모리 최적화 | 역할이 그리는 부품만 담아 아틀라스를 만들고 투명 여백을 잘라 낸다. 마스크는 RGB8로 저장한다. 시트는 참조 수를 세어 공유한다. 미사용 시트는 LRU로 보관하고 개수·메모리 예산을 넘으면 비운다. 원본 이미지 캐시는 24MB까지 둔다. 다음 타자·투수 시트는 타석이 정해질 때 미리 만든다 |
| 7. 기존 에셋 호환 | R1 스킨 목록 형식, `temp_sd` 부품 90장, 기존 API(`setup`, `pose`, `set_kit`, `bat_tip` 등)를 유지했다. 새 필드는 모두 선택이다. R1 형식의 목록이 그대로 검증을 통과한다 |
| 8. 비정형 소품 검증 | 첼리스트(첼로 배트, 연미복 꼬리, 구단 보조 색 나비넥타이, 음표), 주사위 투수(주사위 공, 준비 자세에서만 드는 주사위, 점무늬 글러브, 머리 위 주사위), 요리사(프라이팬 배트, 요리사 모자, 앞치마, 허리끈, 미리 만든 중계용 폴더), 여우(귀, 꼬리). 모두 코드 수정 없이 PNG와 JSON만으로 적용했다 |

엔진, 능력치, 확률, 보상, 저장 로직은 변경하지 않았다. 같은 시드의 경기 결과와 1·2·4배속 경기 시간이 R1과 같다(§7).

---

## 2. 구조

```
경기 시작 ─ MatchDirector.roster(game) ─► BroadcastField.set_roster()
           {away|home: {players: {카드ID: 선수원본ID}, positions: {P, C, 1B…: 카드ID}}}
타석마다  ─ BroadcastField.set_matchup(타자 카드, 투수 카드) ─► 타자(back)·주자(side)·투수(front) 시트를 한 프레임씩 미리 준비
그릴 때    ─ CharacterSkins.stage_skin(선수원본ID, 역할) ─► BallPlayerRig.set_skin()  (뼈대 재생성 없음, 아틀라스만 교체)
직접 타격  ─ MatchDirector.direct_info() kit.catcher_player_id ─► CatcherForeground (close 등급)
```

| 파일 | 역할 |
| --- | --- |
| `scripts/ui/characters/character_skins.gd` | 스킨 목록, 상속 체인, 부품 탐색, 등급, 시트 빌드·캐시·예산, 검증 |
| `scripts/ui/characters/ball_player_rig.gd` | `set_skin`, `set_expression`, 장식·소품 표시 규칙, 부품별 해상도, `ball_art()` |
| `scripts/ui/characters/rig_library.gd` | 새 부품·표정 규격 해석과 검증(`required_names`, `is_optional`, `expressions`) |
| `scripts/ui/match/broadcast_field.gd` | 명단·매치업 수신, 선수별 외형, 표정 연출, 주사위 같은 공 그림, 미리 준비 대기열 |
| `scripts/ui/match/match_director.gd` | `roster(game)`, `direct_info()`의 `catcher_player_id` |
| `scripts/ui/match/catcher_foreground.gd` | 직접 타격 포수의 선수 스킨(close 등급) |
| `data/characters/rig_spec.json` | 새 층, 표정 목록, 시점별 그리기 순서 |
| `data/characters/character_skins.json` | 스킨 목록, `stage` 정책 |
| `tools/build_temp_rig_parts.py` | 임시 표정 머리 12장 추가(기존 90장은 바이트 단위로 같다) |
| `tools/build_demo_skins.py`, `tools/make_stage_skin.py` | 데모 스킨 생성기, 중계용 축소 폴더 생성기 |

### 2.1 부품을 찾는 순서

부품 이름 하나마다 **스킨 체인**을 따라 찾는다. 체인은 캐릭터 스킨, `base`로 이어진 스킨들, 기본 스킨(`default_skin`) 순서다. 각 스킨 안에서는 중계 등급이면 `stage` 폴더를 먼저 보고 그다음 본 폴더를 본다. 정면·뒷모습의 왼팔·왼다리가 없으면 오른쪽 파일을 반전해 쓴다.

필수 부품(머리, 몸통, 팔다리, 역할의 모자·소품)은 반드시 찾는다. 선택 부품(장식, 들고 있는 소품, 공, 표정 머리)은 체인 어디에도 없으면 그리지 않는다. 따라서 **캐릭터 폴더에는 달라지는 부품만** 넣으면 된다.

---

## 3. 캐릭터별 에셋 적용 규격 (원화 제작자용)

R1 규격서 `docs/PB-ART-004-R1_CHARACTER_RIG.md` §2(파일 형식, 관절 겹침, 외곽선, 빛 방향, 구단 색 마스크)를 그대로 따른다. 이 절은 추가·변경된 점만 적는다.

### 3.1 폴더와 파일 이름

```
assets/characters/rig/<skin_id>/
  skin.json                    선택: 피벗·끝점·표시 규칙 (§3.4)
  front/ back/ side/           시점 폴더. 달라지는 부품만 넣는다
    <부품>.png                 컬러 (PNG-32, 투명 배경)
    <부품>_mask.png            선택: 구단 색 마스크 (R 주 색, G 보조 색, B 바지)
  stage/                       선택: 중계용 축소본 (tools/make_stage_skin.py)
    skin.json, front/ back/ side/
```

`skin_id`는 영어 소문자·숫자·밑줄을 쓴다. 예: `moru_1b`, `cellist_cf`. 선수 원본 ID와 달라도 된다. 연결은 목록 JSON의 `players`가 한다.

### 3.2 부품 표 (rig px, scale 1.0 기준)

R1 부품 15종(머리, 모자류 3, 몸통 2, 골반, 팔 2, 다리 3, 발, 글러브, 배트)에 아래를 더했다. 모두 **선택**이다.

| 파일 | 뼈 | 기본 캔버스 W×H | 기본 피벗 | 용도와 그리는 법 |
| --- | --- | --- | --- | --- |
| `head_focus`, `head_joy`, `head_upset` | head | 280×280 | 140,262 | 표정 머리. `head`와 같은 캔버스·위치에 얼굴만 다르게 그린다. front·side만 의미가 있다(back은 얼굴이 안 보임) |
| `head_deco` | head | 360×400 | 180,380 | 귀, 뿔, 요리사 모자, 머리 위 소품. 피벗이 목. 머리 캔버스 기준 좌표 + (40,118) 위치에 겹친다. 모자·헬멧 **위**에 그려진다 |
| `back_deco` | spine | 240×290 | 120,110 | 망토, 연미복 꼬리, 날개, 등 장식. 피벗이 허리. front·side에서는 몸 **뒤**, back에서는 몸통 **위**에 그려진다 |
| `front_deco` | spine | 200×260 | 100,130 | 나비넥타이, 앞치마, 가슴 장식. front·side에서는 몸통 위, back에서는 몸 뒤. 목 위치는 약 (100,16)이고 턱이 위쪽 40px 정도를 가린다 |
| `tail` | pelvis | 240×200 | 120,60 | 꼬리. 피벗이 벨트. front·side에서는 몸 뒤, back에서는 골반 위 몸통 아래 |
| `prop_r` | hand_r | 120×120 | 60,60 | 오른손에 드는 물건(주사위, 국자, 마이크). 피벗이 손바닥 |
| `prop_l` | hand_l | 120×120 | 60,60 | 왼손에 드는 물건. 글러브 위에 그려진다 |
| `ball` | (따로 그림) | 40×40 | 20,20 | 투수가 던지는 공 그림(주사위, 별, 음표). 투수 front 폴더에만 둔다. 무대가 공 위치에 회전시켜 그린다 |

캔버스와 피벗은 **기본값**이다. 원화가 더 크거나 작으면 PNG 크기를 바꾸고 `skin.json`에 피벗을 적는다(§3.4). 큰 귀·긴 꼬리·큰 소품도 같은 방법으로 넣는다.

배트·글러브·모자 교체는 같은 이름 파일을 캐릭터 폴더에 넣는다. 첼로·프라이팬처럼 배트와 모양이 다르면 PNG 크기를 자유롭게 하고 손잡이(피벗)와 끝점(tip)을 `skin.json`에 적는다. 끝점은 무대가 타구 시작점과 스윙 궤적 계산에 쓴다.

### 3.3 그리기 순서 (앞이 뒤, 오른쪽 끝이 맨 앞)

- **front**: back_deco · tail · 오른다리 · 왼다리 · 골반 · 몸통 · front_deco · 배트 · 오른팔 · prop_r · 왼팔 · 글러브 · prop_l · 머리 · 모자 · head_deco
- **back**: front_deco · 오른다리 · 왼다리 · 골반 · tail · 몸통 · back_deco · 오른팔 · prop_r · 왼팔 · 글러브 · prop_l · 머리 · 헬멧 · head_deco · 배트
- **side**: back_deco · tail · 뒤팔(왼) · 글러브 · prop_l · 뒤다리 · 앞다리 · 골반 · 몸통 · front_deco · 머리 · 헬멧 · head_deco · 배트 · 앞팔(오른) · prop_r

옆모습(side)은 화면 오른쪽을 향한다. 꼬리·망토는 화면 왼쪽(등 쪽)으로, 앞치마·넥타이는 오른쪽(배 쪽)으로 그린다. 정면의 꼬리는 캐릭터 몸 옆으로 비어져 나오게 그려야 보인다.

### 3.4 `skin.json` (스킨 폴더마다 선택)

```json
{
  "pivots": { "back/bat": [70, 340], "front/head_deco": [180, 380] },
  "tips":   { "back/bat": [70, 60] },
  "show":   { "prop_r": ["front/set", "front/idle"] }
}
```

| 키 | 의미 | 단위 |
| --- | --- | --- |
| `pivots` | `"<시점>/<파일 이름>"` → 관절(회전 중심) 위치 | **그 PNG의 픽셀 좌표**. rig px × scale이 아니다 |
| `tips` | 배트처럼 끝점이 필요한 부품의 끝 위치 | PNG 픽셀 좌표 |
| `show` | `"<층 이름>"` → 그 층을 보이는 동작 목록. 목록 밖 동작에서는 숨는다 | 동작 이름 `front/set` 등(R1 §1.2 동작 표) |

`show` 규칙은 스킨 체인을 따라 합친다. 앞 스킨의 규칙이 우선한다. 배트·글러브는 R1과 같이 역할이 정한다(투수는 배트를 들지 않는다).

### 3.5 목록 등록 (`data/characters/character_skins.json`)

```json
"skins": {
  "temp_sd":   { "root": "res://assets/characters/rig/temp_sd", "scale": 0.5, "final": false },
  "sd_base":   { "root": "res://assets/characters/rig/sd_base", "scale": 1.0, "final": true },
  "cellist_cf": { "root": "res://assets/characters/rig/cellist_cf", "scale": 1.0, "base": "sd_base", "final": true,
                  "label": "첼리스트 중견수" },
  "chef_dh":   { "root": "res://assets/characters/rig/chef_dh", "scale": 1.0, "base": "sd_base",
                 "stage": { "root": "res://assets/characters/rig/chef_dh/stage", "scale": 0.5 } }
},
"players": { "<선수 원본 ID>": "cellist_cf" }
```

| 필드 | 필수 | 의미 |
| --- | --- | --- |
| `root` | 예 | 부품 폴더. `res://` 또는 기기 미리 보기용 `user://` |
| `scale` | 예 | PNG 픽셀 / rig px. 납품 권장 1.0. (0, 2] |
| `base` | 아니오 | 빠진 부품을 가져올 스킨. 체인으로 이어진다. 끊기거나 순환하면 검증 실패 |
| `stage_scale` | 아니오 | 중계 등급 해상도. 없으면 정책의 `stage_scale`(0.5). `scale` 이하 |
| `stage` | 아니오 | 미리 만든 중계용 폴더 `{root, scale}`. 있으면 중계 등급에서 먼저 본다 |
| `final`, `label` | 아니오 | 표시·관리용 |

`players`는 **선수 원본 ID**만 쓴다. 카드 인스턴스 ID는 쓰지 않는다. 같은 선수의 카드 여러 장이 같은 외형을 쓰고, 저장 데이터는 바뀌지 않는다. `roles`는 R1과 같이 역할 기본 외형을 정한다(예: 심판).

### 3.6 해상도 등급

| 등급 | 쓰는 곳 | 해상도 | 근거 |
| --- | --- | --- | --- |
| `stage` | 중계 무대(키 60~90px) | `stage_scale`(기본 0.5) 또는 `stage` 폴더 | 화면 크기보다 큰 텍스처는 메모리만 쓴다 |
| `close` | 직접 타격 포수, 캡처·컷인 | 스킨 `scale` | 확대해도 선명해야 한다 |

- 같은 원화에서 중계본을 **자동 축소**한다. 정확히 절반이면 빠른 박스 필터를 쓴다.
- 작게 보일 때 선을 굵게 하거나 세부를 줄인 그림이 필요하면 `stage` 폴더에 따로 넣는다. `python3 tools/make_stage_skin.py assets/characters/rig/<skin_id>`가 자동 축소본과 `skin.json`(좌표 축소)을 만든다. 이것을 바탕으로 손볼 수 있다. 미리 만들면 실행 중 축소 작업도 줄어든다.
- 시트 하나 안에서 부품별 해상도가 다를 수 있다. 상속한 부품의 해상도가 낮으면(예: 임시 0.5배) **확대하지 않고** 그대로 쓰고, 리그가 부품마다 배율을 맞춘다. 그래서 일부 부품만 고해상도로 바꿔도 메모리가 낭비되지 않는다.
- 두 등급의 해상도가 같은 스킨(임시 세트 등)은 시트 하나를 함께 쓴다.

### 3.7 표정

- 파일: `head_<표정>.png`. 표정 이름은 `rig_spec.json`의 `head.expressions`(현재 `focus`, `joy`, `upset`)에 있어야 한다. 새 표정을 추가하려면 이 목록에 소문자 이름을 더한다. 무대 연출에서 쓰려면 `broadcast_field.gd`의 상황 연결도 추가해야 한다.
- 무대 연결: 투수 투구 중 `focus` → 삼진·아웃이면 `joy`, 2루타 이상을 맞으면 `upset`. 타자 타격 전 `focus` → 안타 `joy`, 삼진·아웃 `upset`. 공을 잡아 아웃시킨 수비수 `joy`. 주자 `focus`, 홈런이면 `joy`. 평소에는 기본 머리다.
- 뒷모습(타자·포수)은 얼굴이 보이지 않는다. 표정 상태는 기억하지만 머리 그림은 바꾸지 않는다.
- 캐릭터 폴더에 없는 표정은 체인을 따라 찾는다. 데모 스킨처럼 임시 세트의 표정을 물려받을 수 있다. 끝까지 없으면 기본 머리를 쓴다.

### 3.8 비정형 소품 검증 결과

| 데모 | 사용한 층·데이터 | 확인한 점 |
| --- | --- | --- |
| 첼리스트 타자 `demo_cellist` | `bat`(140×362, 피벗·끝점 `skin.json`), `back_deco`(연미복 꼬리: back·side), `front_deco`(나비넥타이: 마스크 G로 구단 보조 색), `head_deco`(음표) | 배트보다 큰 악기를 목 부분으로 잡고 스윙한다. 끝점이 첼로 몸통이라 타구 시작점이 맞다. 장식이 구단 색을 따른다 |
| 주사위 투수 `demo_dice` | `ball`(주사위 공), `prop_r` + `show`(준비·대기에서만 보임), `glove`(점무늬 교체), `head_deco` | 투구 중에는 손의 주사위가 사라지고 같은 그림이 공으로 날아간다. 투수가 아니면 공 그림을 담지 않는다 |
| 요리사 타자 `demo_chef` | `bat`(프라이팬, 끝점은 팬 중심), `head_deco`(요리사 모자), `front_deco`(앞치마: front·side), `back_deco`(허리끈 매듭: back), `stage` 폴더 | 중계 등급은 `stage` 폴더를, 근접 등급은 원본을 쓴다. 두 등급의 끝점이 같은 위치다 |
| 여우 장난꾸러기 `demo_fox` | `head_deco`(귀: front·back·side 각각), `tail`, 표정은 임시 세트에서 상속 | 세 시점 모두 귀·꼬리가 몸 앞뒤 순서에 맞게 그려진다. 직접 타격 포수로 지정해도 같은 스킨이 근접 등급으로 나온다 |

이 밖에 PB-CHAR-001 콘셉트 12종(갈기, 고드름 왕관, 돛대 모자, 꿀잠 베개 등)도 같은 층으로 표현할 수 있다. 다만 **배트·글러브 자체를 없애는** 캐릭터(손으로 치는 등)는 역할 규칙(`props`)을 바꿔야 하므로 지원하지 않는다.

---

## 4. 캐릭터를 추가하는 절차 (코드 수정 없음)

1. **폴더를 만든다.** `assets/characters/rig/<skin_id>/{front,back,side}/`. 그 캐릭터가 쓸 역할의 시점만 있으면 된다. 타자·주자 전용이면 back·side, 투수면 front·side다.
2. **달라지는 부품만 넣는다.** 머리, 표정 머리, 장식, 소품, 마스크. 나머지는 `base` 스킨에서 온다. 피벗이 기본값과 다르면 `skin.json`에 적는다.
3. (선택) **중계용 축소본**: `python3 tools/make_stage_skin.py assets/characters/rig/<skin_id>`를 실행하고, 목록에 `"stage": {"root": ".../<skin_id>/stage", "scale": 0.5}`를 넣는다.
4. **가져오기**: `godot --headless --path . --import`. 생성된 `.png.import` 파일을 함께 커밋한다(`.uid`는 커밋하지 않는다).
5. **목록 한 줄**: `skins`에 항목을 넣고 `players`에 `"<선수 원본 ID>": "<skin_id>"`를 넣는다.
6. **확인**:
   - `godot --headless --path . --script res://tests/character_rig_test.gd`
   - `godot --headless --path . --script res://tests/character_skin_test.gd`
   - 시트 캡처: `tests/skin_capture.gd`의 `SKIN_ROWS`에 넣고 실행한다.
   - 경기 화면: 테스트 구단 선수에 지정하고 `tests/match_capture.gd`로 촬영한다.

기기에서 바로 보려면 `root`를 `user://` 폴더로 두고 PNG를 복사한다. 가져오기 없이 읽는다. 데모처럼 실행 중에 등록하려면 `CharacterSkins.register({"skins": …, "players": …})`를 쓴다(테스트·미리 보기 전용).

---

## 5. 캐싱과 메모리

### 5.1 시트

시트 하나는 **스킨 × 시점 × 등급 × 역할 부품 묶음**의 아틀라스다. 컬러는 RGBA8, 마스크는 RGB8이며 둘 다 밉맵을 가진다. 같은 부품 묶음을 쓰는 역할(투수와 수비수)은 시트를 같이 쓴다. 부품마다 투명 여백을 잘라 내고 6px 여백을 남긴다. 그 여백에 가장자리 색을 번지게 해 밉맵에서 검은 테두리가 생기지 않는다. 이 처리는 부품 단위로 한다. 아틀라스 전체에 하면 빈 공간까지 계산해 빌드 시간의 70% 이상을 차지했다.

### 5.2 수명

- `acquire`/`release`로 리그가 시트를 참조한다. 스킨을 바꾸거나 리그가 사라지면 반납한다.
- 반납된 시트는 **미사용 LRU 목록**에 남는다. `keep_unused`개를 넘거나 전체 추정 메모리가 `budget_mb`를 넘으면 오래된 것부터 비운다. 사용 중인 시트와 방금 만든 시트는 비우지 않는다. 따라서 예산은 상한이 아니라 미사용 시트의 정리 기준이다.
- 원본 PNG 해독본은 24MB까지 보관한다. 역할이 부품을 공유하므로 두 번째 시트부터 빨라진다.
- 미리 준비: 타석이 정해지면 다음 타자의 타자·주자 시트와 투수 시트를 대기열에 넣는다. 한 프레임에 한 단계만 처리한다(원본 해독 → 다음 프레임에 빌드).

### 5.3 정책 (`character_skins.json`의 `stage`)

```json
"stage": { "individual": ["batter", "pitcher", "catcher", "runner"], "stage_scale": 0.5, "budget_mb": 48, "keep_unused": 8 }
```

수비수 7명까지 선수별 외형을 쓰려면 `individual`에 `"fielder"`를 더한다. 이 경우 수비 팀마다 최대 7장의 시트(각 512×512 기준 약 2.3MB)가 더 필요하다. 기본값은 시선이 모이는 타자·투수·포수·주자만 개별 외형을 쓴다.

> PB-CHAR-ASSET-001 갱신: 출하 정책에 `"fielder"`를 추가했다(1루수 앙코르). 스킨이 없는 수비수는 기본 시트를 공유하므로 추가 시트는 선수 스킨이 있는 수비수 수만큼만 생긴다. 완성 원화 스킨은 `"fallback": false`로 임시 부품 대체를 막을 수 있다(`docs/PB-CHAR-ASSET-001_ENCORE.md` §7).

---

## 6. 호환성

| 항목 | 결과 |
| --- | --- |
| R1 스킨 목록 형식(`base`·`stage` 없음, 빈 `players`) | 그대로 유효. 검증 테스트로 확인 |
| R1 임시 부품 90장 | 바이트 단위로 변경 없음(`git diff` 없음). 표정 머리 12장만 추가 |
| 기존 리그 API | `setup(role, skin, kit)`에 선택 인자 `tier`만 추가. `pose`, `set_kit`, `bat_tip`, `bone_point`, `sprite`, `art_name`은 같다 |
| 무대 인터페이스 | `set_kits`, `show_snapshot`, `clear_motion`, `is_replaying`은 같다. `set_roster`, `set_matchup`을 추가했다. 명단이 없으면 R1과 같이 역할 스킨을 쓴다 |
| 선수 ID·저장 데이터 | 외형은 선수 원본 ID로만 찾는다. 저장 구조, 카드 인스턴스 ID, 보상은 건드리지 않았다 |
| 경기 결과 | 같은 시드 다이제스트가 1·2·4배속 모두 R1과 같다 |

### 6.1 공유 파일 변경 기록

| 파일 | 변경 | 이유 |
| --- | --- | --- |
| `scripts/ui/play_match_screen.gd` | 2줄 추가: 경기 시작 직후 `set_roster(_director.roster(_game))`, 무대 갱신 직전 `set_matchup(batter_id, pitcher_id)` | 무대에 명단과 현재 타석을 전달. 엔진 호출·상태 변경 없음 |
| `export_presets.cfg` | `include_filter`에 `data/characters/*.json,data/audio/*.json,assets/characters/rig/*.json` 추가 | **R1 버그 수정**: R1이 추가한 리그 규격·동작·스킨·사운드 JSON이 Android 내보내기 필터에 없었다. APK에서 리그 데이터가 빠질 수 있었다. `tools/android_artifact.py`는 바꾸지 않았다 |
| `tests/match_capture.gd` | `--demo-skins` 옵션(데모 스킨 등록) | 경기 화면 촬영용 |

---

## 7. 성능 측정

환경: Linux x86_64 컨테이너, Godot 4.7.2, Mesa llvmpipe(소프트웨어 GL). 수치는 실행마다 ±40% 흔들리므로 범위로 적는다. 실기기 측정은 하지 않았다.

| 항목 | R1 | PB-CHAR-002 기본(임시 세트) | PB-CHAR-002 데모 스킨 |
| --- | --- | --- | --- |
| 중계 시트(경기 중) | 3장, 8.00MB(추정) | 5장, 8.17MB | 12장(사용 8), 23.3MB |
| 비디오 메모리(`Performance`) | 47.6MB | 47.8MB | 62.9MB |
| 프레임 간격 평균 / p95 (1배속 900프레임) | 7.3~7.8 / 9.5~10.3ms | 7.1~7.8 / 8.8~10.0ms | 7.1~7.4 / 8.6~9.4ms |
| 드로 콜 평균(최대) | 116(131) | 116(131) | 115(126) |
| 노드 수 | 698 | 788(리그마다 새 층 6개) | 788 |
| 33ms 넘는 프레임(900프레임 중) / 최악 | — | 0~1 / 15~37ms | 1~2 / 35~39ms |
| 경기 시간 1·2·4배속(시드 11~13 평균) | 69.6 / 34.8 / 12.7초 | 69.6 / 34.8 / 12.7초 | — |

| 단위 작업(헤드리스, `character_skin_test.gd`) | 측정 |
| --- | --- |
| 중계 시트 빌드(원본 해독 포함) | 12~18ms. 개선 전 24~33ms |
| 근접 시트 빌드(첼리스트 back, 512×1024) | 18~25ms. 개선 전 40~55ms |
| 캐시된 스킨 교체 `set_skin` | 120~170µs |
| 13명 포즈 갱신 | 0.55~0.94ms/프레임(R1 세트와 데모 세트 차이 없음) |
| 근접 시트 메모리(첼리스트) | 4.7MB. 상속 부품을 확대하던 방식(9.5MB)의 절반 |

개선 내용: 상속 부품을 확대하지 않음, 정확한 절반 축소에 박스 필터, 가장자리 번짐을 부품 단위로 처리, 부품 탐색 결과 기억, 미리 준비를 두 단계로 분할. 새 스킨이 처음 등장할 때 한 프레임이 30ms대로 늘 수 있다(§9).

---

## 8. 변경 파일

| 구분 | 파일 |
| --- | --- |
| 데이터 | `data/characters/rig_spec.json`(층 7개, 표정, 그리기 순서), `data/characters/character_skins.json`(`stage` 정책, 설명) |
| 코드 | `scripts/ui/characters/character_skins.gd`, `ball_player_rig.gd`, `rig_library.gd`, `scripts/ui/match/broadcast_field.gd`, `match_director.gd`, `catcher_foreground.gd`, `scripts/ui/play_match_screen.gd`(2줄) |
| 에셋 | `assets/characters/rig/temp_sd/{front,side}/head_{focus,joy,upset}{,_mask}.png`(+`.import`) |
| 도구 | `tools/build_temp_rig_parts.py`(표정), `tools/build_demo_skins.py`, `tools/make_stage_skin.py` |
| 테스트 | `tests/character_skin_test.gd`(신규), `tests/character_rig_test.gd`(새 시트 규약 반영), `tests/skin_capture.gd`(신규 캡처), `tests/match_capture.gd`(`--demo-skins`), `tests/fixtures/character_demo/`(데모 PNG 84장 + `skin.json` 5개 + `skins.json`) |
| 설정 | `export_presets.cfg`(R1 JSON 누락 수정) |
| 문서 | 이 문서, `docs/pb-char-002/*.jpg`, `docs/CHANGELOG.md`, `docs/TEST_PLAN.md` |

---

## 9. 제한과 후속 작업

- **직접 타격의 타자·투수**는 아직 PB-017 스프라이트다. 선수별 외형은 직접 타격 포수와 중계 무대에만 적용된다. 직접 타격 인물을 리그로 바꾸는 작업은 PB-017 동작·판정 타이밍을 함께 검증해야 하므로 별도 작업으로 남겼다.
- **수비수**는 기본 정책상 역할 스킨을 쓴다(§5.3에서 바꿀 수 있음).
- **시트 빌드 끊김**: 처음 등장하는 스킨의 시트를 만들 때 한 프레임이 30ms대가 될 수 있다. 타자·주자·투수는 미리 준비하지만 포수와 교체 선수는 처음 그릴 때 만든다. 더 줄이려면 원본을 미리 축소한 `stage` 폴더를 쓰거나, 후속 작업에서 작업 스레드 빌드를 도입한다.
- **뒷모습 표정**은 그리지 않는다(얼굴이 안 보임).
- **표정 연출 규칙**은 `broadcast_field.gd`에 있다. 새 표정을 무대에서 쓰려면 코드 연결이 필요하다. 그림 교체만이면 코드가 필요 없다.
- PB-CHAR-001에서 제안한 타격 효과 프리셋 WIND·SHADOW는 이번 범위가 아니다. 효과는 변경하지 않았다.
- 선수 이름 변경은 별도 데이터 작업으로 보류했다.
- 데모 스킨과 임시 표정은 검증용이며 최종 디자인이 아니다. 최종 원화는 외부에서 제공한다.
- 실기기(Android) 프레임률·메모리·발열은 측정하지 않았다(NOT RUN).
