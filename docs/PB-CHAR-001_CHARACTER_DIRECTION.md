# PB-CHAR-001 캐릭터 아트 디렉션 재정의와 개성형 캐릭터 기획

2026-12-07 · 기준 `claude/pb-art-004-r1-character-rig` `86cc1f6`. 작업 브랜치는 `claude/pb-char-001-character-direction`이다. 게임 코드, 데이터, 에셋은 바꾸지 않았다. 원격 푸시와 main 병합은 하지 않았다.

> **한 줄 방향**: "유니폼 입은 야구선수"가 아니라 **"야구를 하는 수집 캐릭터"**를 만든다. 캐릭터는 실루엣 하나, 소품 하나, 성격 하나로 기억되게 한다. 유니폼은 그 위에 입는 구단 옷일 뿐이다.

이 문서는 방향과 기획 기준만 정한다. 최종 원화, 이름, 디자인은 확정하지 않는다. 이름은 모두 임시다. 실루엣 판독판 `docs/pb-char-001/silhouette-board.png`은 기획용 도형이며 디자인 시안이 아니다.

| 관계 | 처리 |
| --- | --- |
| PB-ART-004-R1 (본 구조, 동작, 스킨 교체, 구단 색 마스크) | **그대로 유지**한다. 이 문서의 모든 기획은 그 구조 안에서 만들 수 있게 설계했다(§5) |
| PB-ART-004-R1 임시 SD 부품 | 동작 검증용으로만 쓴다. 비주얼 방향으로는 **승인하지 않음**을 기록한다 |
| PB-ART-001 (강태양·한별·서이현, "멋진 스포츠 선수" 방향) | 기술 규칙(외곽선, 셀 셰이딩, 비율 범위, 표정 4종, 뒷면 엠블럼)은 이어받는다. 캐릭터성 방향은 이 문서로 **대체**할 것을 제안한다. 원 문서는 수정하지 않았다 |
| 레퍼런스 감성 | 국내 모바일 야구 게임의 귀엽고 판타지가 섞인 수집 캐릭터 **감성**만 참고한다. 특정 게임의 캐릭터, 이름, 외형, 로고는 복제하지 않는다. 프롬프트에도 상용 게임명을 넣지 않는다 |

---

## 1. 현재 캐릭터가 "AI 생성물"처럼 보이는 이유

| 증상 | 원인 | 이 문서의 처방 |
| --- | --- | --- |
| 누가 누군지 모르겠다 | 모든 인물이 같은 몸, 같은 모자, 같은 실루엣이다. 차이가 구단 색과 얼굴 세부에만 있다. 중계 화면(인물 키 약 64~110px)에서는 얼굴 세부가 보이지 않는다 | 실루엣 3층 규칙(§2.5): 64px로 줄여도 구분되어야 한다 |
| 카드 초상이 매끈하지만 기억에 안 남는다 | 미형 얼굴, 과한 광택, 머리카락 결 묘사, 그라데이션 같은 범용 생성 이미지의 기본값을 그대로 썼다. 성격을 보여 주는 장치(소품, 표정, 자세)가 없다 | AI 느낌 제거 체크리스트(§2.9), 소품 원칙(§2.6) |
| "그냥 야구선수"다 | 유니폼이 디자인의 전부다. 직업, 취미, 동물, 원소 같은 **두 번째 정체성**이 없다 | 캐릭터 = 야구 + 두 번째 정체성 1개(§2.1) |
| 이름이 자동 생성 같다 | `Aevren Flintwake`처럼 영어 음절을 조합한 판타지 이름, `크림슨 블레이드`처럼 영어 형용사+명사 조합이다. 한국어 화면에서 읽기 어렵고 성격이 드러나지 않는다 | 이름 원칙(§2.8) |
| 팀이 바뀌면 개성도 사라진다 | 개성이 유니폼 색에 있어서 구단 색이 바뀌면 함께 사라진다 | 시그니처 색은 구단 색 마스크 **밖**(머리카락, 소품)에 둔다(§2.7) |

---

## 2. 캐릭터 아트 디렉션

### 2.1 핵심 원칙

1. **야구 + 두 번째 정체성 하나.** 예: 대장장이 견습생 1루수, 곰 포수, 잠꾸러기 지명타자. 두 번째 정체성은 소품과 실루엣으로 드러낸다.
2. **한 캐릭터에 한 가지 이야기.** 성격 한 줄, 핵심 소품 하나, 시그니처 색 하나, 대표 동작 하나만 둔다. 더 넣지 않는다.
3. **판타지는 가볍게.** 동물 귀, 원소 효과, 이상한 모자는 허용한다. 야구공, 배트, 글러브, 베이스는 실제처럼 읽혀야 한다. 판정을 오해하게 만드는 연출(공이 사라짐 등)은 쓰지 않는다.
4. **나이를 정하지 않는 SD.** 아이도 성인도 아닌 2.2~2.5등신이다. 성적 매력이나 미형 강조는 하지 않는다.
5. **뒷모습이 정면만큼 중요하다.** 게임 시점에서 타자, 포수, 심판은 등을 보인다. 개성 요소의 절반 이상이 뒤에서도 보여야 한다.

### 2.2 비율

PB-ART-004-R1 리그 기준(키 500 rig px)이다. 뼈 길이는 전체 공통이라 비율은 모든 캐릭터에 같다. 개성은 비율이 아니라 형태와 소품으로 만든다.

| 항목 | 기준 | 비고 |
| --- | --- | --- |
| 등신 | 2.3등신 (허용 2.2~2.5) | PB-ART-001 범위 유지 |
| 머리(모자 포함) 높이 | 전체의 45% ±3% (약 210~240 rig px) | 머리 캔버스 280×280 안 |
| 머리 폭 | 정면 최대 230 rig px. **뒷모습 최대 200 rig px** | 어깨 폭 116의 1.7배 이하. 뒷모습에서 머리가 배트를 가리지 않게 한다(R1에서 확인한 문제) |
| 몸통 | 폭 100~130 rig px, 아래로 넓어지는 사다리꼴 | 넓은 체형(포수 등)도 1.3배 이내. 팔이 몸 안쪽에 붙어 보이지 않게 한다 |
| 손·신발 | 실제 비율의 1.3~1.5배 | 글러브·배트 동작이 잘 읽힌다 |
| 목 | 보이지 않음 | 머리와 몸통이 겹친다 |

### 2.3 얼굴 인상

- 눈은 크게, 얼굴 **가운데보다 아래**에 두고 양쪽으로 넓게 벌린다. 홍채는 2색이고 큰 하이라이트 1개, 작은 하이라이트 1개만 넣는다. 속눈썹 결, 홍채 무늬, 반사광 여러 개는 쓰지 않는다.
- **눈썹이 성격을 말한다.** 굵고 단순한 눈썹 모양을 캐릭터마다 다르게 한다(치켜뜬, 처진, 일자, 끊긴).
- 코는 점이나 작은 곡선 하나로 그리거나 생략한다. 입은 작게 그리되 표정마다 모양이 크게 바뀐다. 이빨은 송곳니 하나 같은 기호로만 쓴다.
- 볼터치는 납작한 타원 하나로 그린다. 그라데이션은 쓰지 않는다.
- 표정 4종은 모든 개성형 이상에 필수다: **기본, 기합(타격·투구), 기쁨(홈런·삼진), 당황(헛스윙·피홈런)**. PB-ART-001의 4종을 캐릭터 성격에 맞게 바꾼다(예: 꿀잠의 기본은 졸린 눈).
- 얼굴은 대칭 미형으로 그리지 않는다. 캐릭터마다 **비대칭 요소 하나**를 둔다(삐친 머리, 반창고, 한쪽 덧니, 한쪽 감은 눈).

### 2.4 선·색·명암

| 항목 | 기준 |
| --- | --- |
| 바깥 외곽선 | 5 rig px(키 500 기준) 균일. 진한 남갈색 `#2A2433` 한 색. 경기장 잔디 위에서 잘 보인다 |
| 안쪽 선 | 2~3 rig px. 검정이 아니라 **채움 색보다 진한 같은 계열 색**을 쓴다 |
| 캐릭터 색 수 | 피부와 구단 색 3종(마스크)을 빼고 **3색 이내**: 시그니처 색 1, 보조 1, 어두운 색 1 |
| 명암 | 셀 셰이딩으로 기본색 + 그림자 1단 + 하이라이트 1단(머리카락·소품·헬멧만). 그림자는 남보라 쪽으로 이동시킨다. 경계는 단단하게, 그라데이션은 쓰지 않는다 |
| 빛 | 왼쪽 위 45°. 모든 부품과 시점에서 같다 |
| 금지 | 텍스처 잡음, 광택 번짐, 림라이트 테두리, 블룸, 머리카락 한 올씩 그리기, 장식 무늬 반복 |
| 구단 색 영역 | 무채색 회색 명암으로 그리고 마스크를 둔다(R1 규격 §2.6 그대로) |

### 2.5 실루엣 원칙

**3층 규칙**: 공통 몸 위에 다음 세 가지를 하나씩만 더한다.

1. **머리 형태**: 둥근, 뾰족한, 납작한, 갈기, 후드 등
2. **머리 위·옆 돌출**: 귀, 뿔, 바람개비, 새싹, 깃털, 고글
3. **몸 덧붙임**: 꼬리, 망토, 앞치마, 가방, 목도리, 큰 미트

판독 시험은 다음과 같다.

- 검게 칠해 **64px로 줄였을 때** 12명이 서로 구분되어야 한다(`docs/pb-char-001/silhouette-board.png` 아래 줄).
- 정면, 뒷모습, 옆모습 중 **두 시점 이상**에서 돌출이 보여야 한다.
- 돌출은 배트 궤적, 공, 글러브 앞을 가리지 않아야 한다. 배트는 뒷모습에서 머리 위로 지나가므로 머리 위 돌출은 높이 60 rig px 이내로 둔다.
- 기본형은 모자만 쓴 공통 실루엣이다. 기본형끼리는 색, 등번호, 얼굴로 구분한다. **실루엣 차이는 수집 가치가 있는 캐릭터의 몫으로 남겨 둔다.**

### 2.6 소품 원칙

- **핵심 소품 1개, 보조 소품 최대 1개.** 핵심 소품은 두 번째 정체성을 말한다.
- 소품은 **플레이 스타일을 설명**해야 한다. 장타자의 쇠망치 같은 배트, 컨택 타자의 바람개비, 강견 우익수의 양동이 투구처럼.
- 소품은 기존 뼈 위에 붙는다. 머리(head), 몸통(spine), 골반(pelvis), 오른손(배트), 왼손(글러브) 중 하나에 그린다(§5).
- 배트와 글러브는 야구 도구로 읽혀야 한다. 장식(무늬, 붕대, 스티커, 모양 끝)은 허용한다. 실루엣이 배트·글러브가 아니게 되면 안 된다.
- 능력치나 판정 결과를 암시하는 소품(빛나는 배트 = 홈런)은 쓰지 않는다. 효과는 시그니처 발동 같은 확정 결과 뒤에만 보인다.

### 2.7 유니폼과 개성의 균형

| 영역 | 몫 | 내용 |
| --- | --- | --- |
| 구단(유니폼) | 몸 면적의 약 60% | 상의, 바지, 스타킹, 헬멧·모자 몸체. 마스크 R·G·B로 구단 색을 입는다. 원정 경기에서는 색이 바뀐다 |
| 개인(캐릭터) | 약 40% | 머리, 머리카락, 얼굴, 머리 장식, 핵심 소품, 개인 액세서리(손목 밴드, 목도리). **시그니처 색은 여기에만** 둔다 |

- 개인 장식이 상의를 가리는 면적은 몸통의 25% 이내로 한다. 중계 화면에서 어느 팀인지 바로 보여야 한다.
- 등번호와 헬멧 엠블럼은 구단 영역이다. 캐릭터 고유 번호는 카드와 컷인에만 쓴다.
- 망토나 앞치마처럼 유니폼 위에 걸치는 옷은 희귀형 이상만 쓴다. 이때도 상의 앞면과 헬멧 색이 보여야 한다.
- 이벤트 의상(한복, 수영복 유니폼 등)은 구단 색 마스크를 유지한 의상으로 만든다. 마스크를 빼면 경기 중 팀 구분이 깨진다.

### 2.8 이름 원칙

| 분류 | 형식 | 예(임시) |
| --- | --- | --- |
| 기본형 | 한국식 성+이름 2~3음절. 선별한 음절표로 조합한다. 영어 음절 조합은 쓰지 않는다 | 한도윤, 서지후, 마루 |
| 개성형·희귀형 | **한국어 한 단어 별명**(2~3음절). 사물, 의성어·의태어, 자연, 음식에서 고른다. 소리만 들어도 성격이 떠오르게 한다 | 뭉치, 찌릿, 꿀잠 |
| 화면 표기 | 별명 앞에 수식어를 붙인다(카드·컷인) | "철벽 포수 뭉치", "번개 투수 찌릿" |
| 금지 | 실존 선수·구단·상표 이름, 영어 형용사+명사 조합(블레이드, 볼트 등), 같은 접두어 반복 | |

이름이 곧 분류를 알려 준다. **본명이면 기본형, 별명이면 수집 캐릭터**다. 기존 선수 데이터(`test_players.json`, `signature_players.json`)는 이번에 바꾸지 않았다. 이름 변경은 데이터 담당 작업으로 제안만 한다(§4.3).

### 2.9 AI 느낌 제거 체크리스트 (원화 검수용)

- [ ] 64px 검은 실루엣으로 누구인지 맞힐 수 있다
- [ ] 캐릭터 색이 피부와 구단 색을 빼고 3색 이내다
- [ ] 그라데이션, 광택 번짐, 림라이트, 텍스처 잡음이 없다
- [ ] 외곽선 굵기가 부품과 시점에 상관없이 같다
- [ ] 머리카락이 큰 덩어리 3~5개로 되어 있고 한 올씩 그리지 않았다
- [ ] 비대칭 요소가 하나 있다
- [ ] 손가락 수, 배트 손잡이, 글러브 끈 같은 구조가 맞다(생성 이미지에서 가장 자주 틀린다)
- [ ] 소품 하나만 보고도 성격 한 줄을 말할 수 있다
- [ ] 정면, 뒷모습, 옆모습이 같은 캐릭터로 보인다(머리 모양·돌출 위치 일치)
- [ ] 생성 이미지는 **초안**으로만 쓰고, 최종본은 선 정리·색 평탄화를 거친다

---

## 3. 캐릭터 분류 체계

기존 등급(C·B·A)과 시그니처 선수에 그대로 대응한다. 능력치, 확률, 보상은 바꾸지 않는다. 분류는 **외형 제작 규모**를 정하는 기준이다.

| 분류 | 대응 | 정의 | 고유 에셋 | 공통 에셋 | 연출 | 캐릭터당 제작량 |
| --- | --- | --- | --- | --- | --- | --- |
| **기본형** | C·B 등급 | 구단에 소속된 평범한 선수. 얼굴·머리·피부 조합으로 다양성을 만든다 | 없음(조합) | 얼굴형 4 × 눈 6 × 헤어 8 × 피부 4, 작은 장식 6(밴드, 반창고, 주근깨 등) | 공통 동작, 구단 효과 | 조합 키트 1세트로 전원 |
| **개성형** | A 등급 | 두 번째 정체성이 있는 인기 캐릭터 | 머리·헤어 3시점, 모자류 3종 장식, 핵심 소품 1, 표정 4 | 몸 키트 | 공통 동작 + 효과 1(타격 또는 투구) | 부품 약 12장 + 마스크 |
| **희귀형** | 시그니처 선수 | 판타지 모티프(원소·동물·직업)가 강한 간판 캐릭터 | 개성형 + 몸 덧붙임(꼬리·망토 등), 전용 글러브/배트, 컷인 전신 1, 표정 4 | 몸 키트 | 시그니처 효과(기존 `batting_effects` 테마), 홈런·삼진 컷인 | 부품 약 18장 + 컷인 |
| **이벤트형** | 기존 캐릭터의 의상 | 시즌 의상(설날·여름·할로윈·올스타). 새 선수가 아니라 **같은 선수 원본 ID의 외형 변형**이다 | 의상 부품(몸통·골반·모자류) | 그 캐릭터의 머리·소품 | 의상 전용 효과 0~1 | 부품 약 6~9장 |
| (선택) 구단 마스코트 | 비선수 | 로비·응원 연출용 | 전신 1 | — | 로비 | 별도 |

- 이벤트형은 능력치를 바꾸지 않는다. 의상 선택을 저장하려면 저장 구조를 바꿔야 하므로 Codex 담당 후속 작업이 필요하다. 이번에는 제안만 한다.
- 분류별 테두리·배경 색(카드 UI)은 기존 등급 색을 따른다.

---

## 4. 대표 캐릭터 콘셉트 12종

희귀형 6종은 기존 시그니처 선수 6명(포지션·테마)에 맞춰 다시 기획했다. 개성형 6종은 나머지 포지션을 채운다. 이름은 모두 임시다. 실루엣은 `docs/pb-char-001/silhouette-board.png`을 참고한다.

### 4.1 요약표

| # | 이름(임시) | 포지션 | 분류 | 성격 한 줄 | 핵심 소품 | 실루엣 특징 | 시그니처 색 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 모루 | 1B | 희귀·불 | 열정이 넘쳐 머리에서 김이 나는 대장간 견습생 | 쇠망치처럼 두꺼운 "모루 배트", 가죽 앞치마 | 위로 솟은 불꽃 머리 3갈래 + 넓은 앞치마 | 숯불 주황 |
| 2 | 갈기 | CF | 희귀·황금 | 왕자인 척하지만 칭찬 한마디에 무너지는 꼬마 사자 | 작은 왕관, 짧은 망토 | 머리 1.4배 둥근 갈기 + 한쪽 망토 | 황금 |
| 3 | 휘리 | SS | 희귀·바람 | 1초도 가만히 못 있는 바람 배달부 | 모자 위 바람개비, 긴 목도리 | 머리 위 바람개비 + 한쪽으로 날리는 목도리 | 민트 |
| 4 | 설기 | SP | 희귀·얼음 | 말수 적고 침착하지만 추위를 제일 많이 타는 에이스 | 털 귀마개, 방울 모자, 패딩 조끼 | 통통한 몸 + 양쪽 동그란 귀마개 + 방울 | 하늘색·흰색 |
| 5 | 찌릿 | SP | 희귀·번개 | 성격 급한 정전기 고양이, 빠른 공 아니면 안 던진다 | 고글, 번개 꼬리 | 지그재그 바보털 + 고글 두 점 + 지그재그 꼬리 | 노랑 |
| 6 | 고요 | RP | 희귀·그림자 | 9회에만 눈을 뜨는 조용한 까마귀 마술사 견습생 | 깃털 후드 망토 | 뾰족 후드 두 봉우리 + 발목까지 퍼지는 망토 | 남보라 |
| 7 | 뭉치 | C | 개성 | 간식 주머니를 늘 차고 다니는 든든한 곰 포수 | 곰귀 포수 헬멧, 곰 발바닥 미트 | 가장 넓은 몸 + 둥근 곰귀 + 큰 원형 미트 | 꿀색 |
| 8 | 또박 | 2B | 개성 | 상대 타구를 공책에 다 적어 두는 꼼꼼한 책벌레 | 큰 동그란 안경, 귀에 꽂은 연필, 네모 책가방 | 등 뒤 네모 가방 + 삐친 머리 + 연필 | 연두 |
| 9 | 돛대 | 3B | 개성 | 큰소리치지만 사실 겁 많은 꼬마 선장 | 두건(뒤로 묶은 매듭 꼬리), 어깨 위 갈매기 인형 | 뒤로 날리는 두건 꼬리 + 어깨 위 새 + 큰 귀고리 | 바다 파랑 |
| 10 | 새싹 | LF | 개성 | 외야에 몰래 꽃을 심는 느긋한 정원사 | 넓은 밀짚모자, 머리 위 새싹 | 가장 넓은 모자 테 + 새싹 두 잎 | 풀색 |
| 11 | 철컥 | RF | 개성 | 정의감 넘치는 견습 기사, 송구할 때 "돌격!" | 양동이 투구, 깃털 장식 | 원통형 머리 + 위로 솟은 깃털 | 은색·빨강 |
| 12 | 꿀잠 | DH | 개성 | 타석 직전까지 자다가 한 방 치고 다시 자는 잠꾸러기 | 늘어진 수면 모자(끝에 방울), 베개 | 옆으로 늘어진 고깔 + 끝 방울 + 안은 베개 | 연보라 |

### 4.2 캐릭터별 연출과 구현 메모

동작은 기존 클립(대기, 투구, 스윙, 주루, 포구, 송구)을 그대로 쓴다. 표의 "구현" 칸 구분은 다음과 같다.
- **가능**: 지금 구조에 에셋만 넣으면 된다.
- **효과**: 기존 효과층에 효과 데이터나 소량 코드를 추가한다.
- **확장**: §5.2의 구조 확장이 필요하다.

| # | 타격 / 투구 연출 | 수비 연출 | 뒷모습 식별 | 구현 |
| --- | --- | --- | --- | --- |
| 1 모루 | 접촉 순간 배트 끝 불똥(FIRE 효과). 홈런 후 머리 위 김 | 1루 포구 때 미트로 "덥석", 앞치마 펄럭(정지 그림) | 불꽃 머리가 헬멧 뒤로 삐져나옴, 앞치마 끈 | 가능 + 효과(김) |
| 2 갈기 | 홈런 때 갈기가 부풀며 금가루(GOLDEN) | 다이빙 캐치 후 망토 포즈 | 헬멧 아래로 갈기, 망토 | 가능. 망토 휘날림은 확장 |
| 3 휘리 | 짧고 빠른 스윙, 주루 때 바람 줄무늬 | 유격수 송구 후 목도리 끝이 늦게 따라옴 | 바람개비, 목도리 | 가능(정지). 바람개비 회전·목도리 흔들림은 확장 |
| 4 설기 | 와인드업 때 입김, 공 궤적 눈송이(ICE) | 투수 앞 땅볼 처리 후 귀마개 고쳐 쓰기 | 귀마개 두 점, 방울 | 가능 + 효과(입김) |
| 5 찌릿 | 릴리스 순간 몸에 정전기(LIGHTNING), 던진 뒤 머리털 곤두섬 | — | 꼬리, 고글 끈 | 가능. 머리털 변화는 확장(표정·머리 교체) |
| 6 고요 | 슬라이더가 꺾일 때 그림자 잔상(새 테마 필요) | 마무리 성공 때 망토로 얼굴을 가림 | 후드 봉우리, 망토 | 가능(뒷모습·옆모습). 정면 망토는 확장(§5.2-①) |
| 7 뭉치 | 포구 때 미트에서 "퍽" 효과 글자. 도루 저지 송구 | 홈 블로킹 자세 | 곰귀 헬멧, 넓은 등 | **가능(우선 시험 대상)** |
| 8 또박 | 타석에서 안경 반짝(정지 하이라이트) | 더블플레이 연결 후 공책에 체크 | 책가방, 연필 | 가능. 공책 동작은 확장 |
| 9 돛대 | 3루 강송구 때 "돛 올려!" 효과 글자 | 몸을 날린 다이빙 캐치 | 두건 꼬리, 갈매기 | 가능(갈매기는 몸통에 고정) |
| 10 새싹 | 안타 때 새싹이 쫑긋(표정 교체) | 외야 포구 후 모자 잡기 | 넓은 모자 테, 새싹 | 가능. 타석 헬멧 위 새싹 규칙 필요 |
| 11 철컥 | 강견 송구 때 깃털 휘날림, "철컥" 효과 글자 | 레이저 송구 궤적 강조 | 양동이 투구, 깃털 | 가능 |
| 12 꿀잠 | 대기 때 졸린 눈, 접촉 순간 눈 번쩍(표정 교체) | 지명타자라 수비 없음. 덕아웃 컷에서 베개 | 늘어진 고깔, 방울 | 가능. 표정 교체는 확장(§5.2-③) |

공통 규칙: 타석에서는 모두 **헬멧**을 쓴다(역할 규칙). 캐릭터별 머리 장식(귀, 새싹, 불꽃 머리, 깃털)은 그 캐릭터의 `helmet.png` 위에 함께 그린다. 그래서 헬멧을 써도 실루엣이 유지된다.

### 4.3 기존 시그니처 선수 연결 제안 (데이터 미변경)

| 기존 ID | 현재 이름 | 테마·포지션 | 제안 콘셉트 | 효과 프리셋 |
| --- | --- | --- | --- | --- |
| `signature-crimson-blade` | 크림슨 블레이드 | fire · 1B | 모루 | FIRE (있음) |
| `signature-golden-leon` | 골든 레온 | gold · CF | 갈기 | GOLDEN (있음) |
| `signature-phantom-runner` | 팬텀 러너 | wind · SS | 휘리 | WIND (추가 필요) |
| `signature-frost-ace` | 프로스트 에이스 | ice · SP | 설기 | ICE (있음) |
| `signature-thunder-volt` | 썬더 볼트 | lightning · SP | 찌릿 | LIGHTNING (있음) |
| `signature-dark-raven` | 다크 레이븐 | shadow · RP | 고요 | SHADOW (추가 필요) |

외형은 `character_skins.json`의 `players`에 선수 원본 ID로 연결한다. 카드 인스턴스 ID는 쓰지 않는다. 이름 변경과 효과 프리셋 추가는 승인 후 별도 작업으로 한다.

---

## 5. 기존 본 구조로 구현 가능한지 검토

검토 대상은 PB-ART-004-R1의 `rig_spec.json`, `character_skins.gd`, `ball_player_rig.gd`, `broadcast_field.gd`이다. 코드를 읽어 확인했다.

### 5.1 지금 구조로 가능한 것 (코드 변경 없음)

| 요소 | 방법 | 확인 근거 |
| --- | --- | --- |
| 머리 모양, 머리카락, 동물 귀, 머리 위 돌출 | `head`·모자류 부품에 그린다. 280×280 캔버스를 넘으면 **더 큰 PNG + `skin.json` 피벗 지정**으로 해결한다. 피벗 값은 그 PNG의 픽셀 좌표다 | 스킨 빌더는 이미지 크기를 자르지 않고, `skin.json` 피벗을 우선한다 |
| 캐릭터별 모자·헬멧·포수 헬멧 | 스킨 폴더의 `cap`, `helmet`, `catcher_helmet`을 캐릭터 고유 그림으로 그린다 | 역할별 모자류 선택 규칙은 그대로다 |
| 앞치마, 패딩, 가슴 장식 | `torso`·`pelvis` 부품에 그린다 | |
| 옆으로 뻗은 꼬리 | `pelvis` 부품을 크게 그린다(정지). front·back·side 모두 골반 층이라 다리와 몸통 사이에 보인다 | 그리기 순서 §2.4 |
| 뒤로 늘어진 망토·후드 | **뒷모습만 가능.** 뒷모습에서 몸통 층은 다리 위라 등 위로 망토가 덮인다 | 정면·옆모습은 아래 ① 참고 |
| 어깨 위 인형·새 | `arm_upper_r` 또는 `torso`에 그린다(정지) | |
| 캐릭터별 배트·글러브 모양 | 스킨 폴더의 `bat`, `glove` | 소품 표시 규칙은 역할이 정한다 |
| 통통한 체형 | 몸통 그림을 1.3배 이내로 넓게 그린다 | 팔 시작점(어깨 ±58)은 공통이다 |
| 구단 색 | 기존 마스크 규칙 | R1 그대로 |
| 부분 교체 | 머리만 먼저 넣어도 나머지는 기본 스킨에서 채운다 | R1 대체 부품 규칙 |

### 5.2 구조 확장이 필요한 것 (이번에는 구현하지 않음)

| # | 요소 | 이유 | 필요한 작업 | 규모 |
| --- | --- | --- | --- | --- |
| ① | 정면·옆모습의 **몸 뒤 장식**(망토 뒷자락, 큰 꼬리, 책가방) | 지금 맨 뒤 층은 다리라서, 몸 뒤에 와야 할 장식을 그릴 층이 없다 | `rig_spec.json`에 `back_accessory`(spine), `tail`(pelvis) 부품을 그리기 순서 맨 앞에 추가하고, 임시 스킨에 투명 부품을 둔다. 데이터 위주 변경이며 기존 동작은 같다 | 소 |
| ② | 흔들리는 망토·목도리·꼬리·깃털 | 뼈가 없어 몸통에 고정된다 | 장식 뼈 1~2개 + 몸 움직임을 늦게 따라가는 흔들림 계산, 또는 클립 키 추가 | 중 |
| ③ | 표정 교체(기합, 기쁨, 당황, 졸린 눈) | 머리 그림이 한 장이다 | 머리 변형 이름(`head_joy` 등)을 추가하고, 클립 이벤트나 경기 결과에 따라 교체한다. 그림이 없으면 기본 머리를 쓴다 | 소 |
| ④ | **경기 화면에 선수별 외형 적용** | 중계 무대는 지금 역할별 스킨만 쓴다(`rig.setup(role)`) | 타자·투수·주자가 바뀔 때 `Skins.skin_for(player_id)`로 다시 설정한다. 수비 9명은 구단 기본형을 유지한다 | 소(약 20~30줄) |
| ⑤ | 회전 소품(바람개비), 반짝임 | 부품은 뼈를 따라 강체로 움직인다 | 효과층에 작은 반복 효과를 추가한다 | 소 |
| ⑥ | 캐릭터별 키 차이 | 뼈 길이가 공통이다 | 선수별 크기 배율을 `place()`에 넘긴다. 뼈 비율 변경은 하지 않는다 | 소 |
| ⑦ | 바람·그림자 시그니처 효과 | `batting_effects.json`에 WIND, SHADOW가 없다 | 데이터 프리셋 추가 | 소 |

### 5.3 해상도·메모리 주의

스킨 하나는 시점마다 색 아틀라스 1장과 마스크 아틀라스 1장을 만든다.
- 임시 스킨(scale 0.5)은 시점당 1024px 이하다.
- scale 1.0이면 시점당 약 2048×1024, 밉맵을 포함해 약 20MB다.
- ④를 적용해 중계 화면에 서로 다른 스킨이 여러 개 동시에 나오면 메모리가 빠르게 는다.

권장안은 다음과 같다. 결정이 필요하다.
- 중계 무대(인물 키 64~110px)는 **scale 0.5 경기용 스킨**을 쓴다. 직접 타격·컷인(인물 키 300px 이상)은 scale 1.0 근접용 스킨을 쓴다.
- 개인 외형은 타자·투수·주자만 적용하고, 수비 9명은 구단 기본형으로 둔다.

### 5.4 결론

- 12종 모두 **지금 구조로 "정지된 개성"까지는 만들 수 있다.** 머리 모양, 돌출, 소품, 뒷모습 망토, 옆으로 뻗은 꼬리가 여기에 해당한다.
- 상용 게임 수준의 **살아 있는 느낌**에는 ① 몸 뒤 장식 층, ③ 표정 교체, ④ 선수별 외형 적용이 필요하다. 셋 다 소규모다. 원화 1차분이 도착한 뒤 한 작업으로 묶어 진행할 것을 권한다.
- ② 흔들림은 그 다음 단계로 둔다.
- 본 구조, 동작 데이터, 스킨 교체 방식은 바꿀 필요가 없다.

---

## 6. ChatGPT 이미지 생성 프롬프트 초안

이미지 생성기는 초안과 시트를 만드는 데 쓴다. 최종 부품은 선 정리, 색 평탄화, 부품 분리를 거친다(R1 규격서 §2.8). 프롬프트는 영어가 결과가 안정적이다. `[ ]`는 바꿔 넣는 부분이다.

### 6.1 공통 스타일 블록 (모든 프롬프트 앞에 붙임)

```
Original character for a cute fantasy mobile baseball collection game. Chibi SD proportions, 2.3 heads tall,
head about 45% of total height, big hands and shoes, no visible neck. Clean flat cel shading: one base tone,
one hard-edged shadow tone shifted toward blue-violet, one small highlight only on hair and props.
Uniform outline 5 px in dark plum-brown (#2A2433), inner lines thinner in a darker shade of each fill.
Limited palette: skin, the character's signature color, one secondary color, one dark color; the baseball
uniform (shirt, pants, socks, cap/helmet shell) in neutral mid grey so it can be team-recolored.
Big simple eyes placed low and wide on the face, 2-tone iris with one large highlight, tiny nose,
small expressive mouth, thick expressive eyebrows, one asymmetric detail.
Hair as 3 to 5 big clumps, no individual strands. No gradients, no glossy bloom, no rim light,
no texture noise, no sparkles unless asked, no text, no logos, no real team, no real player,
not resembling any existing game or anime character. Transparent background.
```

### 6.2 캐릭터 시트 (캐릭터마다 1회)

```
[COMMON] Character turnaround sheet of [NAME], [POSITION]. [CONCEPT PARAGRAPH from 6.3]
Three views side by side at the same scale: FRONT (facing camera), BACK (seen from directly behind),
SIDE (profile facing right). Neutral standing pose, arms slightly away from the body, legs slightly apart.
Below: 4 head-only expressions in front view: neutral, battle cry, joy, flustered.
Keep the silhouette features identical in all three views.
```

### 6.3 캐릭터별 콘셉트 문단

| # | 콘셉트 문단 (6.2의 `[CONCEPT PARAGRAPH]`) |
| --- | --- |
| 1 모루 | `An overeager blacksmith apprentice first baseman. Hair shaped like three upward flame tongues in ember orange, a small burn-mark sticker on one cheek, a leather work apron over the uniform, a very thick short bat shaped like a forging hammer with metal bands. Steam puffs from the head when excited.` |
| 2 갈기 | `A little lion prince center fielder who pretends to be proud but melts at one compliment. A huge round golden mane framing the face, a tiny tilted crown on top, a short cape on one shoulder only, round cat-like nose dot.` |
| 3 휘리 | `A restless wind courier shortstop who cannot stand still. A small pinwheel on a stick fixed to the top of the cap, a long mint scarf flowing to one side, wind-swept bangs, one sock pulled lower than the other.` |
| 4 설기 | `A calm, quiet ace pitcher who secretly hates the cold. Round puffy padded vest over the uniform, fluffy round earmuffs, a knit bobble hat pom on the cap, visible breath puff, pale sky-blue and white accents, sleepy calm eyebrows.` |
| 5 찌릿 | `A short-tempered static-electricity cat-kid pitcher who only throws fastballs. A zigzag lightning ahoge, aviator goggles pushed up on the forehead, small cat ears, a zigzag lightning-shaped tail, yellow accents, one fang.` |
| 6 고요 | `A silent raven apprentice magician closer who only wakes up in the ninth inning. A hood made of dark feathers with two pointed peaks, a long feather cape reaching the ankles, half-closed eyes, deep indigo accents, a single small silver star pin.` |
| 7 뭉치 | `A sturdy, snack-loving bear catcher. Catcher's helmet with round bear ears, a mitt shaped like a big bear paw, a small honey-pot pouch on the belt, widest and roundest body of the team, warm honey accents, gentle thick eyebrows.` |
| 8 또박 | `A meticulous bookworm second baseman who writes down every hit in a notebook. Big round glasses, a pencil tucked behind one ear, a square school backpack, a tall cowlick, leaf-green accents.` |
| 9 돛대 | `A loud but secretly timid little captain third baseman. A sailor bandana with a knot whose two tails fly backwards, a plush seagull sitting on one shoulder, one big hoop earring, sea-blue accents.` |
| 10 새싹 | `A laid-back gardener left fielder who secretly plants flowers in the outfield. A very wide straw hat (as the cap), a two-leaf sprout growing from the top of the head poking through, a small watering-can charm, grass-green accents, freckles.` |
| 11 철컥 | `An earnest apprentice knight right fielder who shouts "charge!" on every throw. A cylindrical bucket helmet with a visor slit and a tall red plume, shield-shaped elbow pads, silver and red accents, determined eyebrows.` |
| 12 꿀잠 | `A sleepyhead designated hitter who naps until the at-bat. A long drooping nightcap hanging to one side with a pom at the tip, hugging a small pillow, half-asleep eyes with a drool bubble, lavender accents.` |

### 6.4 실루엣 탐색 (원화 전에 먼저)

```
Six black silhouette variations of [NAME] ([CONCEPT IN ONE LINE]), chibi baseball player, front view,
solid black on white, no interior details. Each variation changes only the head shape, one head protrusion
and one body attachment. Must remain recognizable at 64 pixels tall.
```

### 6.5 부품 시트 (R1 규격 연결)

```
[COMMON] Parts sheet of [NAME] for 2D skeletal animation, [front|back|side] view, same design as the turnaround.
Separate pieces in a grid with wide transparent gaps: head with hair (no headwear); cap; batting helmet with the
character's head decorations; torso; pelvis with belt; upper arm; forearm with hand; thigh; shin; shoe;
glove; bat; [signature attachment]. Limbs drawn hanging straight down with rounded, extended joint ends.
Uniform pieces in neutral grey only.
```

### 6.6 기본형 조합 키트

```
[COMMON] Character creator kit sheet for basic rookie players, front view heads only: 4 face shapes,
6 eye styles, 8 short sporty hairstyles, 4 skin tones, plain team cap. Friendly ordinary faces,
no fantasy elements, no accessories except optional sweatband, bandage, freckles.
```

---

## 7. 부위 에셋 교체 우선순위 (PB-ART-004-R1 구조 유지)

R1 스킨은 **부족한 부품을 기본 스킨에서 채운다**. 그래서 머리만 먼저 넣어도 게임에서 바로 비교할 수 있다.

| 순서 | 대상 | 시점 | 이유 |
| --- | --- | --- | --- |
| 1 | **시험 캐릭터 3명의 머리·헤어·모자류**: 기본형 1, 뭉치(C, back), 찌릿(SP, front) | back → front → side | SD 면적의 45%가 머리이고 "AI 느낌"은 대부분 얼굴과 머리에서 나온다. 머리만으로 방향 승인이 가능하다. 뭉치는 넓은 몸과 귀, 찌릿은 꼬리와 고글로 §5의 한계를 함께 시험한다 |
| 2 | **공통 몸 키트**: torso, pelvis, 팔, 다리, 신발 + 마스크 | back → front → side | 모든 캐릭터가 같이 쓴다. 선과 명암의 기준이 정해진다. 한 번만 만들면 된다 |
| 3 | 공통 소품: 기본 배트, 기본 글러브 | 3시점 | 화면에서 동작이 가장 잘 보이는 부품 |
| 4 | 포수 변형(torso_catcher, 정강이 보호대), 심판 | back | 중계와 직접 타격에서 항상 화면 아래에 크게 보인다 |
| 5 | 희귀형 6종 머리·모자류·소품·몸 덧붙임 | back → front → side | 시그니처 선수와 바로 연결된다(§4.3) |
| 6 | 개성형 나머지 5종 | 같음 | |
| 7 | 기본형 조합 키트(얼굴형·눈·헤어·피부) | 3시점 | 조합 코드는 후속 작업이다. 그 전까지는 기본형 몇 명을 고정 스킨으로 쓴다 |
| 8 | 표정 변형, 몸 뒤 장식, 근접용 scale 1.0 스킨 | — | §5.2 ①③④ 구현 후 |

시점 순서를 back → front → side로 두는 이유는 다음과 같다.
- 타자, 포수, 심판은 카메라에 가장 가깝고 크게 보이며 모두 뒷모습이다.
- 투수와 수비는 정면, 주자는 옆모습이며 가장 작게 보인다.

각 단계는 `tests/rig_capture.gd` 동작 시트와 `tests/match_capture.gd` 실제 화면으로 승인한다.

---

## 8. 승인이 필요한 결정

1. 방향 승인: "야구 + 두 번째 정체성", 3층 실루엣 규칙, 시그니처 색은 마스크 밖.
2. 12종 콘셉트 중 유지·교체할 캐릭터와 1차 시험 3명(기본형 1, 뭉치, 찌릿 제안).
3. 이름 원칙(기본형은 본명, 수집형은 별명)과 시그니처 6명 이름 변경 여부. 변경한다면 데이터 담당이 진행한다.
4. 구조 확장 ①③④를 원화 1차분 도착 후 한 작업으로 진행할지 여부.
5. 해상도 정책: 경기용 scale 0.5와 근접용 1.0의 이원화.
6. 이벤트형 의상 저장 방식. 저장 구조 변경이 필요하므로 Codex 영역이다.
