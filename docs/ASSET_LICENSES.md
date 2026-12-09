# PB-017 리소스 출처 및 라이선스

| 리소스 | 출처 및 사용 방식 |
| --- | --- |
| 로비 구장·대표 타자, 타자·투수 스프라이트, 선수 카드 초상 6종 | PROJECT BASEBALL 작업을 위해 생성한 가상 야구 아트. 실제 선수·구단과 기존 게임 화면을 참조 이미지로 사용하지 않았다. 그림을 잘라 WebP로 최적화했다. |
| 구단 문장, 카드팩, 보상 상자 SVG | PROJECT BASEBALL에서 직접 그린 벡터 그래픽. 실제 팀 로고와 무관하다. |
| 경기장 원근 그래픽, 캐릭터 포즈 및 타격 파티클 | 리포지터리의 Godot 그리기 코드와 효과 설정에서 직접 제작했다. |
| 접촉 WAV와 기타 효과음 | 기존 자체 합성 WAV 및 이번 작업에서 코드로 생성하는 파형. 별도 외부 샘플을 사용하지 않았다. |
| Diamond Sans Korean | Noto Sans CJK KR Regular에서 한국어와 UI 문자 범위를 추출한 파생 글꼴이다. 파생 글꼴 이름을 변경했으며 SIL Open Font License 1.1에 따라 앱과 함께 재배포한다. |

[Noto CJK 원본](https://github.com/notofonts/noto-cjk) · [보존한 저작권·라이선스 전문](../assets/fonts/OFL-NotoCJK.txt)

## PB-017A SD 리그

sd_batter_head.svg와 sd_pitcher_head.svg는 이 프로젝트용으로 직접 그린 셀 셰이딩 원화다. 몸통, 장갑, 글러브, 배트, 유니폼과 신발은 sd_baseball_rig.gd가 관절 좌표로 생성한다. PB-017의 로비와 카드 아트 출처는 위 표를 따른다. [SD 제작 및 교체 규격](PB-017A_SD_ASSETS.md)

## PB-017B 제공 아트 팩

- 출처는 사용자가 첨부한 PB-017B-art-pack-lite.zip의 assets 디렉터리다. 팩 안내에 따르면 2026-12-02 PROJECT BASEBALL 대화에서 생성한 ChatGPT 이미지 시안이다.
- 타자 RGBA 원본 9장과 좌표·시간 메타데이터는 assets/characters/pb017b에, 야외 노을·실내 돔·실내 광각 원본 WebP 3장은 assets/stadiums에 보존한다.
- 출시 전 유사성 및 권리는 별도 확인이 필요하다.

## PB-017C-R2

- `assets/stadiums/lobby_r2.webp`는 이 프로젝트의 로비용으로 이미지 생성 도구에서 제작한 독립 일러스트다.
- `assets/stadiums/auto_field_r2.svg`와 `assets/ui/arcade/`의 프레임·아이콘은 이 프로젝트용으로 작성했다.
- GitHub 참고 이미지 3장은 검토용으로 사용했다. 설치 파일에는 신규 독립 리소스만 포함한다.

## PB-017C-R3

- `assets/characters/r3/`의 후보 PNG는 사용자 제공 GitHub `art-assets-r3` 리비전 `26cd803d6ef7877f8c30244be86965e30593dfed`의 원본이다. 타자는 Gemini 7576·7578·7580·7581, 투수는 Gemini 7588의 1·2·5·6번 셀에서 추출되었다.
- 제공된 와이드 돔과 노을 구장은 저장소의 PB-017B 이미지와 바이트 단위로 동일하다. 돔의 자동 경기용 앵커만 새로 측정했다. 참조 보드의 아이콘과 레이아웃은 런타임 이미지로 넣지 않았다.
- 패키지 안내는 제3자 권리 검토를 대신하지 않는다.

## PB-017C-R4

- `assets/characters/sd_diamond_runner.svg`와 `assets/ui/club_crest_away.svg`는 프로젝트용 원본 벡터 리소스다.
- 타격과 헛스윙 효과음은 게임 코드에 정의한 합성음이다. R3 후보 원화의 출처와 범위는 위와 같다.

## PB-017C-R5

- `art/r5/`의 버튼, 아이콘, 카드, 로고와 경기 결과 리본은 프로젝트용 원본이다. 로비 SD 캐릭터는 기존 AI 콘셉트 아트에서 분리한 리소스다.
- 출처는 GitHub의 `art-assets-r5` 리비전 `b74b47d9eb11dbfb8d5612c657d2b2ed9c5417e2`이며, 원본 PNG는 Git blob 기준으로 대조했다. 외부 글꼴·오디오 추가는 없다.
- AI 기반 아트의 상용 권리는 별도 검토 대상이다.

## PB-UX-001-R1

- `assets/characters/lobby_batter_ux_r1.webp`와 `assets/stadiums/lobby_ux_r1.webp`는 이 작업에서 개별적으로 생성한 정적 로비 아트다. `assets/ui/lobby_collection.svg`는 이 프로젝트용 원본이다.
- 경기 화면의 스프라이트 교체 및 외부 폰트 추가는 없다.

## PB-ART-004-R1

- `assets/characters/rig/temp_sd/`의 부품 PNG와 마스크는 `tools/build_temp_rig_parts.py`가 코드로 그린 프로젝트용 원본 임시 리소스다. 외부 이미지·글꼴·오디오는 추가하지 않았다.
- 비교판 `docs/pb-art-004-r1/`의 글자는 프로젝트의 기존 글꼴 `assets/fonts/diamond_sans_korean.otf`로 썼다.

## PB-ANIM-003-POC

- `art_source/encore/encore_b01_r5.png`(1024×1536 RGBA)는 사용자가 GPT로 제작해 제공하고 공식 디자인 기준으로 승인한 앙코르 후면 준비 자세 원화(B01 R5)다. 앙코르 공식 시트를 참조해 그렸다.
- `prototypes/anim_003/skins/encore/`의 부품 PNG는 `tools/build_anim003_parts.py`가 B01 R5와 기존 부품 시트 C(`encore_parts_sheet_r2.png`)에서 잘라 내고, 가려진 부분을 같은 그림의 색으로 채워 만든 파생물이다.
- `prototypes/anim_003/skins/generic/`의 임시 일반 선수(헬멧, 등번호 17 저지, 바지, 배트)는 같은 도구가 코드로 그린 임시 그림이다. 실제 선수·구단과 무관하다.
- 프로토타입 폴더는 Android 내보내기에서 제외된다(`prototypes/*`).

## PB-ANIM-003-R1

- `docs/pb-anim-003-r1/`의 부품 시트 가이드·배치도·팔레트·참조판은 `tools/build_anim003_art_guides.py`가 만든 파생물이다.
  - 회색 실루엣: 현재 리그 부품
  - 측면 머리 실루엣: 부품 시트 C의 옆얼굴
  - 참조판: B01 R5, 디자인 시트, 부품 시트 C
  - 글자: 프로젝트 글꼴 `assets/fonts/diamond_sans_korean.otf`
- `prototypes/anim_003/skins/encore/leg_l.png`, `leg_r.png`는 같은 도구로 다시 만든 파생물이다(다리 윗부분 정리).
- `impact_feedback.json`의 진동 값은 이번 작업에서 정한 임시 값이다. 외부 자료를 추가하지 않았다.

## PB-ANIM-003-R2

- `art_source/encore/anim003_r2/`의 시트 6장은 사용자가 GPT로 제작해 제공하고 부품별로 승인한 앙코르 부품 원화다(머리 시트 R1·R2, 몸통·손 시트 R1·R2, 팔·첼로 시트 R1·R2). PB-ANIM-003-R1 시트 가이드와 B01 R5를 참조해 그렸다.
  - 최종 구성: 시트1 R1의 A1·A3, 시트1 R2의 A2, 시트2 R1의 B3~B6, 시트2 R2의 B1·B2, 시트3 R1의 C1~C8, 시트3 R1의 C10(최종 C9, 첼로 70%), 시트3 R2의 맨 오른쪽 첼로(최종 C10, 첼로 45%)
- `prototypes/anim_003/skins/encore_r2/`의 부품 PNG, `atlas.png`, `atlas_mask.png`, `skin.json`, `process_report.json`은 `tools/build_anim003_final_parts.py`가 위 시트와 B01 R5, R1 부품(`skins/encore/`)에서 만든 파생물이다.
  - 알파 정리, 색 보정(B01 R5 재질별 측정값), 크기·각도 정렬, 마스크 계산만 했다. 새 그림을 그려 넣지 않았다(주먹 소매 절단면의 테두리선만 같은 그림의 선 색으로 다시 그었다).
  - 측면 몸통(`coat_side`), 다리, 의자, 후면 리본, 첼로 100%는 R1 부품을 그대로 썼다.
- `prototypes/anim_003/team_mask.gdshader`는 이번 작업에서 작성했다. 외부 자료를 추가하지 않았다.

## PB-ANIM-004-POC

- `prototypes/anim_004/skins/`의 임시 투수 부품(몸통·머리·얼굴·모자·글러브·공 PNG와 마스크, `skin.json`)은 `tools/build_anim004_pitcher_parts.py`가 도형으로 직접 그린 것이다. 외부 이미지·상용 게임 자료를 쓰지 않았다. 모자·가슴의 "P"는 자리 표시다.
- `docs/pb-anim-004-poc/`의 시트 가이드·레이아웃·팔레트·참조 보드·비교 시트는 위 임시 부품, 프로젝트 화면 캡처, 앙코르 B01 R5(`art_source/encore/`, 기존 승인 자료)로 만든 파생물이다. 글자는 프로젝트 글꼴 `assets/fonts/diamond_sans_korean.otf`.
- 비교 화면의 3D 투수와 경기장 배경은 기존 프로젝트 자산(`scenes/batting/diamond_actors.tscn`, `scripts/ui/stadium_art.gd`)이다. 새 외부 자료를 추가하지 않았다.
- 투구 동작은 일반적인 오버핸드 투구 단계를 바탕으로 이번 작업에서 키를 직접 만들었다. 특정 게임의 동작 데이터나 외형을 복제하지 않았다.

## PB-ANIM-004-R1

- `art_source/pitcher/anim004_r1/`의 8장은 사용자가 GPT로 제작해 제공하고 PB-ANIM-004 검수에서 승인한 공통 투수 원화다. 시트 01 R1, 02 R1·R2, 03 R1·R2, 얼굴 B, 글러브 B, 디자인 참조 Step00 R1이다. PB-ANIM-004-POC 시트 가이드를 참조해 그렸다. 실제 선수·구단과 무관하다.
- `prototypes/anim_004/skins/final_*`의 부품 PNG, `atlas.png`, `atlas_mask.png`, `ball.png`, `skin.json`, `process_report.json`은 `tools/build_anim004_final_parts.py`가 위 원화에서 만든 파생물이다.
  - 알파 정리, 색 보정(재질별 목표색), 자르기·회전·크기 정렬, 레이어 분리, 마스크 계산만 했다.
  - 새로 그려 넣은 그림은 없다. 단, 칠하기는 세 가지가 있다. 아래팔 피부와 양말은 같은 그림의 남색으로 칠했다. 소매 구멍 채움은 저지 흰색을 쓴다(이번 원본에서는 0px).
- `docs/pb-anim-004-r1/`의 비교·부품·얼굴 회전·자세 띠 시트는 위 파생물과 프로젝트 화면 캡처(기존 3D 투수, PoC 임시 외형, 앙코르 R2)로 만들었다. 글자는 프로젝트 글꼴 `assets/fonts/diamond_sans_korean.otf`다.
- 투구 동작 키는 이번 작업에서 직접 조정했다. 특정 게임의 동작 데이터나 외형을 복제하지 않았다.

## PB-INTEGRATION-007

- `assets/characters/mesh/`는 게임 경로 사본이다. `tools/sync_mesh_assets.py`가 프로토타입 원본을 바이트 그대로 복사한다(리그·동작 JSON의 경로 문자열만 게임 경로로 바꾼다).
  - 타자 `batter/skins/encore_r2/`: PB-ANIM-003-R2 앙코르 파생물(위 PB-ANIM-003-R2 절)
  - 투수 `pitcher/skins/final_*`: PB-ANIM-004-R1 공통 투수 파생물(위 PB-ANIM-004-R1 절)
  - 공통 타자 `batter/skins/generic/`: PB-ANIM-003-POC에서 `tools/build_anim003_parts.py`가 절차적으로 만든 임시 외형(`prototypes/anim_003/skins/generic`)이다. 이번에 팀 색 마스크만 계산해 더했다(그려진 팀 파랑의 정도). 외부 그림이나 다른 게임의 외형을 쓰지 않았다.
- `data/ui/haptic_feedback.json`의 진동 값은 PB-ANIM-003-R1에서 이 프로젝트가 정한 값이다.
- `tests/fixtures/build26/`의 저장 파일은 프로젝트의 테스트 선수 카탈로그로 만든 가상 자료다. 실제 사용자 정보가 없다.
