# PB-ANIM-006-R1 일반 타자 프로토타입

Build 29 기준은 `6cc60cd6907cbe3ec3413b43b0faf1def40bb270`이다. 사용자가 전달한 증분 번들의 SHA-256 `c1b5d326296e62b88be6b091a3db9f8ccfbd8f1d67f0aa674c0da29ea02d347b`를 대조하고 `git bundle verify`로 선행 커밋을 확인한 뒤 POC `f60a92b80a7442507d1c20acb00b27ac49abccfc`를 복원했다.

기존 C 방식의 몸통 회전·발 디딤·배트 경로·그립 배치를 사용한다. 어깨부터 손목까지 자세에 맞는 팔을 선택하고 양손을 동일한 배트 손잡이에 맞춘다. 후방 3/4 헬멧, 흰색·골드 유니폼, 글러브, 야구화 후보 파츠를 기존 리그에 맞췄다. 코드와 파츠는 `prototypes/anim_006/`에 있으며 Android 내보내기에서 제외된다. 일반 타자만 대상으로 하며 문시아(앙코르)는 이 옵션으로 실행할 수 없다.

## 재현

```sh
python3 prototypes/anim_006/premium/build_art.py  # Pillow, NumPy
godot --path . --audio-driver Dummy --rendering-driver opengl3 --fixed-fps 60 \
  --script res://prototypes/anim_006/approach_stage.gd -- \
  --out=/tmp/pb-r1 --variant=c --premium --pvariant=a --mode=video --fps=30 --speed=1 --tail=2.6
```

비교본은 `--variant=a`를 사용하고 `--premium`을 뺀다. 사용자 시안을 참고해 별도로 생성한 후보 원본은 `premium/source.png`이다. 후보 PNG는 RGBA이며 팀 컬러 검토용 마스크는 R=네이비, G=골드다. 색상 시험에는 `--team-main=1d4f91 --team-accent=e6b655`를 함께 넘긴다.

## 최종 원화 요청 규격

| 필요한 원화 | 납품 규격 |
| --- | --- |
| 후방 3/4 헤드와 유니폼 | 투명 RGBA, 파츠마다 512×512 작업 캔버스. 머리 높이 대비 전신 2.7~3배. 머리는 목 기준점, 몸통은 목·좌우 어깨·골반 기준점을 px로 기입. 몸통 그림은 팔 외형과 겹치는 소매를 잘라내고 팔 쪽에서 접합. 대기, 임팩트, 피니시용 회전 뷰 필요 |
| 자세별 양팔 | 8키 `ready/load/launch/contact/extension/finish/recoil/relax`에 대해 각 팔을 한 장의 연속 실루엣으로 제공. 1리그 유닛당 약 4.5px 원본, 잘리지 않는 투명 캔버스. 어깨·팔꿈치·커프 기준점 및 겹침 순서를 JSON으로 제공. 임팩트 직후, 팔로스루, 복귀 우선 |
| 양손 파지 | 키별 288×360 RGBA 또는 동일 픽셀 밀도의 투명 캔버스. 양 장갑에 배트는 생략하고 손잡이 축, 중심, 좌우 손의 중심과 커프의 좌표를 기입. 손등/손바닥 전환과 커프 덮임 표현 필요 |
| 하체·장비·팀 색상 | 현재 리그 UV 및 발바닥 기준을 유지한 좌우 바지, 양말, 야구화와 골반 파츠. 투명 RGBA, 구단색 분리 마스크 동봉. PNG와 함께 레이어 원본 제공 |

후보는 렌더 검수용이다. 위 원화 교체 및 사용자 모션 검수 이후 실제 경기 통합 범위를 확정한다.
