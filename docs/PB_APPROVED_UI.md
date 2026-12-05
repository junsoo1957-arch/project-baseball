# 승인 디자인 원본의 Godot UI 적용

기준은 `pb-018-league`의 `c29b9b0`다. 첨부 `PB_Approved_Design_Handoff.zip`의 `README_KO.md`와 `01_UI`를 적용했다. 원본 ZIP의 SHA-256은 `4ba3d87001f3cac673456c2d80118295dfba4d2496b3fe5320145f1cd4b09d65`다.

| 분류 | 수량 | PNG 캔버스 |
| --- | ---: | --- |
| 버튼 | 4 | 384 × 68 |
| XP·필살기 게이지 트랙·채움 | 4 | 256 × 44 |
| C·B·A·S·SIG 프레임 | 5 | 192 × 256 |
| 패널 | 6 | 384 × 144 |
| 메뉴·상태 아이콘 | 16 | 128 × 128 |

PNG는 RGBA로 저장했다. 카드 가운데에는 투명 창을 두고 선수 초상과 등급 문자를 Godot에서 별도로 배치한다. 일반 및 주요 정보 패널과 버튼은 `StyleBoxTexture`의 9분할을 사용한다. 경험치는 `TextureProgressBar`의 트랙과 채움을 사용하며 실제 훈련·저장 결과에서 채움 길이를 갱신한다. 중립색과 체크 배경이 원본에 합성되어 있어 마스크 방식으로 분리했다. 특히 필살기 아이콘은 체크가 비치던 광륜 외곽을 덜어냈다.

공통 리소스는 `assets/ui/approved/`, Theme은 `approved_theme.tres`, 카드·게이지 구성 로직은 `scripts/ui/approved_ui.gd`에 있다. 첫 적용 화면은 **선수 성장**이다. 기존 초상을 사용하며 원본 캐릭터 시트는 가공 대상에서 제외했다.

희귀 영입과 경기 결과 패널은 장식 좌표가 중요하므로 원본 비율을 유지할 수 있는 배치를 후속 화면에서 검수해야 한다. 필살기 버튼·게이지와 상점·다이아 아이콘도 준비했으며 이번 대표 화면에서 사용하지 않는다. 원본 패키지의 출판·배포 사용권은 별도로 확인해야 한다.

원본 ZIP에서 `01_UI`를 풀고 Pillow, NumPy, SciPy가 설치된 환경에서 재생성한다.

```bash
python tools/prepare_approved_ui.py /path/to/extracted/01_UI
```
