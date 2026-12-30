# AI 사용 목록 (스팀 공시용)

게임에 들어가는 파일 중 AI로 만든 그림·음성·문구를 파일별로 적어요.

| 게임 파일 (game/ 기준) | 원본 파일 | 종류 | 만든 도구 | 사람이 손본 내용 |
| --- | --- | --- | --- | --- |
| `localization/translations.csv` (en, zh_CN 열 전체 + ko 열 중 기획서에 없는 화면 문구: UI_·MENU_·TAB_·HINT_·EVENT_ 등) | 한국어 원문 (기획서) | 문구 번역·작성 | Claude (Anthropic) | 아직 없음 — 출시 전 원어민 검수 필요 (기획서 9-3) |
| `assets/audio/sfx/*.wav` (효과음 30개) | `08_사운드/원본_TopView/sfx/*.wav` | 효과음 | TOPVIEW · Seed Audio 1.0 (생성형 오디오, 2026-11-26) | 가공 스크립트 `tools/prepare_audio.py`로 모노 변환·앞 무음 자르기·길이 자르기·페이드아웃·음량 맞춤 |
| `assets/audio/music/lobby.mp3`, `battle_s1.mp3`, `battle_s2.mp3`, `boss.mp3`, `dragon.mp3` (음악 5곡) | `08_사운드/원본_TopView/music/*.mp3` | 배경 음악 (연주곡) | TOPVIEW · Minimax Music 2.6 (생성형 음악, 2026-11-26) | 그대로 사용 (게임에서 반복 재생) |
| `assets/audio/music/lobby.wav`, `battle.wav`, `boss.wav` (예전 임시 음악, 2026-12-09 삭제 — 게임에 없음) | 없음 (수식 합성) | 임시 음악 | Claude (Anthropic)가 쓴 합성 스크립트 `tools/make_placeholder_audio.py` (생성형 오디오 모델 아님) | 없음 |
| `assets/ui/skills/*.png` (스킬 아이콘 36개: 6직업 × 스킬 4·필살기·패시브) | `09_UI/원본_TopView/icons_<직업>.png` (6장) | 스킬 아이콘 | TOPVIEW · GPT Image 2.5 Flare (생성형 이미지, 2026-11-26) | 가공 스크립트 `tools/prepare_icons.py`로 칸별 자르기·금테 안쪽 정사각형·44px 축소 |
| `assets/ui/skills/<전직 스킬 id>.png` (전직 스킬 아이콘 48개: 12갈래 × 상위 스킬 2·필살기·패시브, 2026-12-08) | `09_UI/원본_TopView/icons_advance_<직업>.png` (6장, 4×2칸 — 윗줄 갈래 A, 아랫줄 갈래 B) | 스킬 아이콘 | TOPVIEW · GPT Image 2.5 Flare (생성형 이미지, 1K, 6장 1.2크레딧, 기본 아이콘과 같은 금테·어두운 배경 문구) | `tools/prepare_icons.py --set=advance`로 칸별 자르기·금테 안쪽 정사각형·44px 축소 |
| `assets/ui/potion.png`, `mana_potion.png`, `gold.png`, `chest.png`, `key.png`, `antidote.png` | `09_UI/원본_TopView/icons_items.png` | 아이템 아이콘 | TOPVIEW · GPT Image 2.5 Flare (생성형 이미지, 2026-11-26) | 가공 스크립트 `tools/prepare_icons.py`로 자르기·배경 투명화·44px 축소 |
| `assets/ui/frames/bar.png`, `slot_bronze.png`, `slot_gold.png`, `ribbon.png`, `icon_floor·wave·party·swap·star·crown.png` (HUD 띠·칸 테두리, 축하 리본, 위 띠 아이콘, 2026-12-04) | `09_UI/원본_TopView/frames_a.png`, `hud_icons_a.png` (후보 b 2장은 안 씀) | HUD 테두리·아이콘 | TOPVIEW · GPT Image 2.5 Flare (생성형 이미지, 2026-12-04) | 가공 스크립트 `tools/prepare_ui_frames.py`로 마젠타 배경 투명화·조각 나누기·게임 픽셀 크기로 줄임·가장자리 번짐 정리 |
| `assets/objects/chest_{common,iron,gold}{,_open}.png` (상자 3등급 닫힘·열림 6장) | `10_오브젝트/원본_TopView/chests.png` | 상자 (파괴 오브젝트) | TOPVIEW · GPT Image 2.5 Flare (생성형 이미지, 2026-11-26) | 가공 스크립트 `tools/prepare_chests.py`로 칸별 자르기·배경 투명화·축소 |
| `assets/objects/{barrel,cart,cage,snow_mound,nest,campfire,trap,trace}.png` (층 오브젝트 8장: 화약통·불타는 수레·감옥 우리·눈더미·독침 둥지·모닥불 장작·가시 함정·실종 주민의 흔적) | `10_오브젝트/원본_TopView/objects_a.png`, `objects_b.png` (후보 2장, b를 씀) | 층 오브젝트 | TOPVIEW · GPT Image 2.5 Flare (생성형 이미지, 2026-12-05) | 가공 스크립트 `tools/prepare_objects.py`로 칸별 자르기·검은 배경과 빛 번짐 투명화·축소. 게임에서 불꽃·숨은 눈·독 기운은 코드로 겹쳐 그림 |
| `assets/ui/keyart/<직업>.png` (직업 선택 화면 키아트 6장) | `01_캐릭터/keyart_<직업>.png` (사용자가 준 원본) | 직업 키아트 | TOPVIEW (사용자가 직접 생성한 키아트) | 가공 스크립트 `tools/prepare_keyart.py`로 192×288 축소 |
| `assets/ui/keyart/<전직 id>.png` (전직 12갈래 키아트 — 필살기 컷인·정보창, 2026-12-08) | `01_캐릭터_v2/원본_TopView_keyart/<전직 id>.png` ← 전직 디자인 `01_캐릭터_v2/원본_TopView_cute/advance/<직업>_<전직>_design.png` + 기본 직업 키아트(그림체 참고) | 전직 키아트 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (1K 보통, 2:3, 12장 2.4크레딧) | `tools/prepare_keyart.py`로 192×288 축소 |
| `assets/ui/class3d/<직업>.png`, `assets/video/class_<직업>.ogv` (직업 선택 화면 3D 캐릭터 그림 6장 + 한 바퀴 도는 영상 6편) | `12_직업3D/원본_TopView/<직업>.png`·`<직업>.mp4` ← `01_캐릭터/keyart_<직업>.png` | 3D 캐릭터 그림·영상 | 그림: TOPVIEW · GPT Image 2.5 Flare 이미지 편집(키아트를 3D 렌더로), 영상: TOPVIEW · Wan 3.0 (첫 장면=끝 장면 회전, 2026-11-27) | 가공 스크립트 `tools/prepare_class3d.py`로 192×288 축소·Ogg Theora 변환·소리 뺌 |
| `assets/ui/portraits/<캐릭터>.png` (HUD 프로필 얼굴 12장, 2026-11-27) | `assets/characters/<캐릭터>/base.png` (아래 base.png 줄과 같은 그림) | HUD 프로필 | 새로 만들지 않음 — 위 TOPVIEW · GPT Image 2 그림에서 머리 부분만 잘라 냄 | 가공 스크립트 `tools/prepare_portraits.py`로 28×28 자름 (확대·축소 없음) |
| `assets/video/intro_green_dragon.ogv`, `intro_silver_dragon.ogv` (20·40층 드래곤 입장 영상 2편, 8초) | `11_드래곤영상/원본_TopView/intro_<드래곤>.png`(첫 장면) → `intro_<드래곤>.mp4` | 영상 | 첫 장면: TOPVIEW · GPT Image 2.5 Flare 이미지 편집(게임 드래곤 그림을 넣어 장면으로), 영상: TOPVIEW · MiniMax H3 (생성형 영상, 2026-11-27) | 가공 스크립트 `tools/prepare_intro_videos.py`로 640×360 축소·Ogg Theora 변환. 자막은 영상에 넣지 않고 게임이 겹쳐 그림 |
| `assets/video/tutorial.ogv` (조작 튜토리얼 44초) | 없음 (게임 실제 장면 녹화) | 영상 | AI 생성 아님 — `tools/record_tutorial.tscn`으로 게임 화면을 녹화 (화면 속 그림은 위 줄들의 AI 그림) | 시연 순서는 `config/tutorial_video.json` |
| `assets/backgrounds/ch01~ch04/1sky·2far·3near·4ground.png` (1~40층 배경 4챕터 × 4겹, 2026-11-26 새로 만듦) | `06_배경_v2/원본_TopView/chNN_master.png`(전체 그림) + `chNN_<겹>.png`(겹 분리 편집) | 배경 | TOPVIEW · GPT Image 2 (전체 그림 생성 + 이미지 편집으로 겹 분리) | 가공 스크립트 `tools/prepare_backgrounds.py`로 높이 360 축소·마젠타 배경 투명화·먼 숲 아래 채우기·바닥 위 가장자리 늘리기·좌우 거울 반복 |
| `assets/characters/<캐릭터>/*.png` (12명 전원, base.png 빼고 동작 띠 — 주 직업 6명 13장, 하위 캐릭터 6명 5장, 2026-11-26 새로 그림) | `01_캐릭터_v2/원본_TopView/<캐릭터>/` (design.png 새 디자인 + 동작별 격자) ← 예전 `01_캐릭터/anim_<캐릭터>_*.png` | 캐릭터 동작 | TOPVIEW · GPT Image 2 (예전 동작 띠를 격자로 넣고 이미지 편집으로 다시 그림) | 가공 스크립트 `tools/prepare_characters.py`로 마젠타 투명화·96px 축소·동작별 키 맞춤(일부 띠는 눈으로 정한 배율)·발밑 정렬·가장자리 번짐 정리 |
| `assets/monsters/mob_001~040.png`, `assets/bosses/` 정예 4·중간 보스 2·드래곤 2 (그래픽 업그레이드 5단계 — 일반 몬스터 40종 + 보스·정예 8, 2026-12-05) | `05_몬스터_v2/원본_TopView_cute/mobs_0~6.png` (6마리 격자 7장, mobs_0만 파랑 배경) + 보스·정예 `<이름>.png` 8장 ← `05_몬스터_v2/원본_TopView/mobs_0~6.png` | 몬스터 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (예전 격자·보스 그림 1장만 넣고 그림체를 글로 설명 — 같은 종류·색·무기·자세 유지) | `tools/prepare_monsters.py --set=cute` (칸 전체 사용, 정확한 배경색만 지움, 칸 가장자리에 묻은 옆 칸 조각 지움, 넓은 그림은 칸 너비에 맞춤, 크기 맞춤 한계 ×0.5~1.6) |
| `assets/backgrounds/ch01~ch04/{1sky,2far,3near,4ground}.png` (그래픽 업그레이드 4단계 — 1~4챕터 배경, 2026-12-05) | `06_배경_v2/원본_TopView_cute/chNN_master.png` + 4겹 `chNN_{1sky,2far,3near,4ground}.png` | 배경 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (대표 그림: 예전 chNN_master + 그림체 참고 그림 — ch01은 귀여운 시안 ch01_master_cute_a, ch02~04는 새 ch01_master. 분위기는 예전 그대로: 불타는 마을 노을·독안개 숲·얼음 폐허 오로라·달밤 눈 성 / 4겹: 새 대표 그림에서 겹마다 하나씩 남기고 나머지는 마젠타) | `tools/prepare_backgrounds.py --set=cute ch01 ch02 ch03 ch04` |
| `assets/monsters/mob_041~060.png`, `assets/bosses/` 정예 2(elite_045F·055F)·중간 보스 이그니스·보스 마그마돈·레드 드래곤 (41~60층 귀여운 그림체, 2026-12-09) | `05_몬스터_v2/원본_TopView_cute/mobs_41·47·53·59.png` (6마리 격자, 칸 416px, 예전 그림 3배) + 보스 `<이름>.png` 5장 ← `05_몬스터`·`03_보스`·`04_중간보스&정예`의 예전 그림 | 몬스터 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (9장, 장당 0.2크레딧) + TOPVIEW 배경 지우기(무료, 결과 가장자리가 흐려서 마스크로 정확한 마젠타 배경을 다시 깔음) | `tools/prepare_monsters.py --set=cute` (EXTRA_SHEETS: 칸 전체를 1/3로 줄인 뒤 몸통 키·발밑을 예전 그림에 맞춤, 60번까지) |
| `assets/backgrounds/ch05·ch06/{1sky,2far,3near,4ground}.png` (5·6챕터 배경 — 화산 지대·불의 신전 용암 호수, 2026-12-09) | `06_배경_v2/원본_TopView_cute/ch05·ch06_{master,1sky,2far,3near,4ground}.png` | 배경 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (대표 그림: 예전 chNN_master + ch04 새 그림을 그림체 참고로, 첫 판이 예전처럼 어두워서 한 번씩 다시 / 4겹: 새 대표 그림에서 겹마다 하나씩 남기고 나머지는 마젠타, 장당 0.2크레딧) | `tools/prepare_backgrounds.py --set=cute ch05 ch06` |
| `assets/characters/{acolyte,apprentice_mage,dwarf_miner,elf_scout,pickpocket,squire}/*.png`·`base.png`, `assets/ui/portraits/` 같은 6명 (그래픽 업그레이드 3단계 — 보조 캐릭터 6명, 2026-12-05) | `01_캐릭터_v2/원본_TopView_cute/<캐릭터>/` (design.png = 새 디자인, 동작 5장: cast·combo12·hurt·idle·walk) ← `01_캐릭터/anim_<캐릭터>_<동작>.png` 띠를 격자로 모은 것 | 캐릭터 동작 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (디자인: 예전 design.png 1장 + 그림체를 글로 설명, 수련 마법사·견습 검사는 팔라딘을 닮아서 1번씩 다시 / 동작: 예전 동작 격자 + 새 디자인). 소매치기 서 있기는 16칸으로 나와 첫 줄 4칸만 2배로 옮겨 씀, 엘프 정찰병 걷기는 지저분한 자홍 배경을 정리 | `tools/prepare_characters.py --set=cute <캐릭터>`, base.png는 서 있기 첫 프레임, 얼굴은 `tools/prepare_portraits.py` |
| `assets/characters/{dwarf,elf,mage,paladin,thief}/*.png`·`base.png`, `assets/ui/portraits/{dwarf,elf,mage,paladin,thief}.png` (그래픽 업그레이드 2단계 — 주 직업 5명, 2026-12-05) | `01_캐릭터_v2/원본_TopView_cute/<직업>/` (design.png = 새 디자인, 동작 13장) ← `01_캐릭터_v2/원본_TopView/<직업>/` 동작 격자 | 캐릭터 동작 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (디자인: 예전 design.png + 파이터 새 디자인을 그림체 참고로, 마법사는 볼 흉터를 지우는 편집 1번 더 / 동작: 예전 동작 격자 + 새 디자인) | `tools/prepare_characters.py --set=cute <직업>` (--set이면 정확한 마젠타만 지움), base.png는 서 있기 첫 프레임, 얼굴은 `tools/prepare_portraits.py` |
| `assets/characters/elf/*.png`(동작 13장)·`base.png`, `assets/ui/portraits/elf.png` (엘프 활 그림 — 칼 대신 활, 2026-12-08, 위 2단계 엘프 그림을 바꿈) | `01_캐릭터_v2/원본_TopView_cute_bow/elf/` (design.png = 활 든 새 디자인, 동작 13장) ← 레인저 전직 동작 격자(`원본_TopView_cute/advance/elf_ranger/`)의 자세 | 캐릭터 동작 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (디자인: 예전 엘프 design.png + 레인저 디자인을 활 잡는 법 참고로 / 동작: 레인저 동작 격자 + 활 든 새 디자인, 두건·망토는 빼고). 피격·점프·걷기는 고르지 않은 자홍 배경을 정확한 마젠타로 맞춤 | `tools/prepare_characters.py --set=cute_bow elf`, base.png는 서 있기 첫 프레임, 얼굴은 `tools/prepare_portraits.py elf` |
| `assets/characters/fighter/*.png`·`base.png`, `assets/ui/portraits/fighter.png` (그래픽 업그레이드 — 귀여운 2.5등신 그림체, 2026-12-05) | `01_캐릭터_v2/원본_TopView_cute/fighter/` (design.png = 새 디자인, 동작 13장) ← `01_캐릭터_v2/원본_TopView/fighter/` 동작 격자. 시안: `원본_TopView/fighter/design_cute_a·b.png`, `06_배경_v2/원본_TopView/ch01_master_cute_a·b.png`(1챕터 낮 마을 배경, 아직 게임에 안 넣음) | 캐릭터 동작 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (디자인: 예전 design.png를 2.5등신으로, 동작: 예전 동작 격자 + 새 디자인을 넣고 다시 그림) | `tools/prepare_characters.py --set=cute fighter`로 96px 동작 띠 (투명 배경을 마젠타로 채운 뒤 같은 가공). base.png는 서 있기 첫 프레임, 얼굴은 `tools/prepare_portraits.py` |
| `assets/monsters/mob_001~040.png`, `assets/bosses/elite_005F·015F·025F·035F.png`, `midboss_goblin_warlord_grog.png`, `midboss_frost_giant_ymir.png`, `boss_green_dragon.png`, `boss_silver_dragon.png` (1~40층 몬스터·보스 48장, 2026-11-26 새로 그림) | `05_몬스터_v2/원본_TopView/` (몬스터는 6마리 묶음 `mobs_0~6.png`, 보스는 한 장씩) ← 예전 `05_몬스터`·`03_보스`·`04_중간보스&정예` | 몬스터·보스 | TOPVIEW · GPT Image 2 (예전 그림을 넣고 이미지 편집으로 다시 그림) | 가공 스크립트 `tools/prepare_monsters.py`로 배경 투명화·예전 크기로 축소·몸통 키 맞춤·발밑 정렬·가장자리 번짐 정리 |

<!-- AUTO:BEGIN prepare_sprites.py -->
아래 표는 `tools/prepare_sprites.py`가 자동으로 만들어요. 직접 고치지 마세요.

| 게임 파일 (game/ 기준) | 원본 파일 | 종류 | 만든 도구 | 사람이 손본 내용 |
| --- | --- | --- | --- | --- |
| `assets/backgrounds/ch05/1sky.png` | `06_배경/bg_ch05_1sky.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch05/2far.png` | `06_배경/bg_ch05_2far.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch05/3near.png` | `06_배경/bg_ch05_3near.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch05/4ground.png` | `06_배경/bg_ch05_4ground.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch06/1sky.png` | `06_배경/bg_ch06_1sky.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch06/2far.png` | `06_배경/bg_ch06_2far.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch06/3near.png` | `06_배경/bg_ch06_3near.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch06/4ground.png` | `06_배경/bg_ch06_4ground.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch07/1sky.png` | `06_배경/bg_ch07_1sky.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch07/2far.png` | `06_배경/bg_ch07_2far.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch07/3near.png` | `06_배경/bg_ch07_3near.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch07/4ground.png` | `06_배경/bg_ch07_4ground.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch08/1sky.png` | `06_배경/bg_ch08_1sky.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch08/2far.png` | `06_배경/bg_ch08_2far.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch08/3near.png` | `06_배경/bg_ch08_3near.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch08/4ground.png` | `06_배경/bg_ch08_4ground.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch09/1sky.png` | `06_배경/bg_ch09_1sky.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch09/2far.png` | `06_배경/bg_ch09_2far.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch09/3near.png` | `06_배경/bg_ch09_3near.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch09/4ground.png` | `06_배경/bg_ch09_4ground.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch10/1sky.png` | `06_배경/bg_ch10_1sky.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch10/2far.png` | `06_배경/bg_ch10_2far.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch10/3near.png` | `06_배경/bg_ch10_3near.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch10/4ground.png` | `06_배경/bg_ch10_4ground.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch11/1sky.png` | `06_배경/bg_ch11_1sky.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch11/2far.png` | `06_배경/bg_ch11_2far.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch11/3near.png` | `06_배경/bg_ch11_3near.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch11/4ground.png` | `06_배경/bg_ch11_4ground.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch12/1sky.png` | `06_배경/bg_ch12_1sky.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch12/2far.png` | `06_배경/bg_ch12_2far.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch12/3near.png` | `06_배경/bg_ch12_3near.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/backgrounds/ch12/4ground.png` | `06_배경/bg_ch12_4ground.png` | background | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_black_dragon_1.png` | `03_보스/boss_black_dragon_1.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_black_dragon_2.png` | `03_보스/boss_black_dragon_2.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_demon_duke_azazel.png` | `03_보스/boss_demon_duke_azazel.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_glacier_golem_cryos.png` | `03_보스/boss_glacier_golem_cryos.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_gold_dragon.png` | `03_보스/boss_gold_dragon.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_lava_behemoth_magmadon.png` | `03_보스/boss_lava_behemoth_magmadon.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_red_dragon.png` | `03_보스/boss_red_dragon.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_shadow_lich_belzebut.png` | `03_보스/boss_shadow_lich_belzebut.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_sun_avatar_solaris.png` | `03_보스/boss_sun_avatar_solaris.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/boss_wyvern_arachnes.png` | `03_보스/boss_wyvern_arachnes.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/elite_045F.png` | `04_중간보스&정예/elite_045F.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/elite_055F.png` | `04_중간보스&정예/elite_055F.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/elite_065F.png` | `04_중간보스&정예/elite_065F.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/elite_075F.png` | `04_중간보스&정예/elite_075F.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/elite_085F.png` | `04_중간보스&정예/elite_085F.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/elite_095F.png` | `04_중간보스&정예/elite_095F.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/elite_105F.png` | `04_중간보스&정예/elite_105F.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/elite_115F.png` | `04_중간보스&정예/elite_115F.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/midboss_abyss_priest_malkor.png` | `04_중간보스&정예/midboss_abyss_priest_malkor.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/midboss_fallen_paladin_morgaz.png` | `04_중간보스&정예/midboss_fallen_paladin_morgaz.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/midboss_fire_lord_ignis.png` | `04_중간보스&정예/midboss_fire_lord_ignis.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/bosses/midboss_sky_guardian_aurelius.png` | `04_중간보스&정예/midboss_sky_guardian_aurelius.png` | boss | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/acolyte/base.png` | `01_캐릭터/base_acolyte.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/apprentice_mage/base.png` | `01_캐릭터/base_apprentice_mage.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/dwarf/base.png` | `01_캐릭터/base_dwarf.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/dwarf_miner/base.png` | `01_캐릭터/base_dwarf_miner.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/elf/base.png` | `01_캐릭터/base_elf.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/elf_scout/base.png` | `01_캐릭터/base_elf_scout.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/fighter/base.png` | `01_캐릭터/base_fighter.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/mage/base.png` | `01_캐릭터/base_mage.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/paladin/base.png` | `01_캐릭터/base_paladin.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/pickpocket/base.png` | `01_캐릭터/base_pickpocket.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/squire/base.png` | `01_캐릭터/base_squire.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/characters/thief/base.png` | `01_캐릭터/base_thief.png` | character | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_arcane_staff_A.png` | `02_무기&방어구/icon_arcane_staff_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_arcane_staff_B.png` | `02_무기&방어구/icon_arcane_staff_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_arcane_staff_C.png` | `02_무기&방어구/icon_arcane_staff_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_arcane_staff_S.png` | `02_무기&방어구/icon_arcane_staff_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_arcane_staff_SS.png` | `02_무기&방어구/icon_arcane_staff_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_arcane_staff_SSS.png` | `02_무기&방어구/icon_arcane_staff_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_dual_daggers_A.png` | `02_무기&방어구/icon_dual_daggers_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_dual_daggers_B.png` | `02_무기&방어구/icon_dual_daggers_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_dual_daggers_C.png` | `02_무기&방어구/icon_dual_daggers_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_dual_daggers_S.png` | `02_무기&방어구/icon_dual_daggers_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_dual_daggers_SS.png` | `02_무기&방어구/icon_dual_daggers_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_dual_daggers_SSS.png` | `02_무기&방어구/icon_dual_daggers_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_elven_blade_A.png` | `02_무기&방어구/icon_elven_blade_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_elven_blade_B.png` | `02_무기&방어구/icon_elven_blade_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_elven_blade_C.png` | `02_무기&방어구/icon_elven_blade_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_elven_blade_S.png` | `02_무기&방어구/icon_elven_blade_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_elven_blade_SS.png` | `02_무기&방어구/icon_elven_blade_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_elven_blade_SSS.png` | `02_무기&방어구/icon_elven_blade_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_engraved_plate_A.png` | `02_무기&방어구/icon_engraved_plate_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_engraved_plate_B.png` | `02_무기&방어구/icon_engraved_plate_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_engraved_plate_C.png` | `02_무기&방어구/icon_engraved_plate_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_engraved_plate_S.png` | `02_무기&방어구/icon_engraved_plate_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_engraved_plate_SS.png` | `02_무기&방어구/icon_engraved_plate_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_engraved_plate_SSS.png` | `02_무기&방어구/icon_engraved_plate_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_great_axe_A.png` | `02_무기&방어구/icon_great_axe_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_great_axe_B.png` | `02_무기&방어구/icon_great_axe_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_great_axe_C.png` | `02_무기&방어구/icon_great_axe_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_great_axe_S.png` | `02_무기&방어구/icon_great_axe_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_great_axe_SS.png` | `02_무기&방어구/icon_great_axe_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_great_axe_SSS.png` | `02_무기&방어구/icon_great_axe_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_holy_plate_A.png` | `02_무기&방어구/icon_holy_plate_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_holy_plate_B.png` | `02_무기&방어구/icon_holy_plate_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_holy_plate_C.png` | `02_무기&방어구/icon_holy_plate_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_holy_plate_S.png` | `02_무기&방어구/icon_holy_plate_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_holy_plate_SS.png` | `02_무기&방어구/icon_holy_plate_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_holy_plate_SSS.png` | `02_무기&방어구/icon_holy_plate_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_longsword_A.png` | `02_무기&방어구/icon_longsword_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_longsword_B.png` | `02_무기&방어구/icon_longsword_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_longsword_C.png` | `02_무기&방어구/icon_longsword_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_longsword_S.png` | `02_무기&방어구/icon_longsword_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_longsword_SS.png` | `02_무기&방어구/icon_longsword_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_longsword_SSS.png` | `02_무기&방어구/icon_longsword_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_mace_A.png` | `02_무기&방어구/icon_mace_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_mace_B.png` | `02_무기&방어구/icon_mace_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_mace_C.png` | `02_무기&방어구/icon_mace_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_mace_S.png` | `02_무기&방어구/icon_mace_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_mace_SS.png` | `02_무기&방어구/icon_mace_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_mace_SSS.png` | `02_무기&방어구/icon_mace_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_plate_armor_A.png` | `02_무기&방어구/icon_plate_armor_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_plate_armor_B.png` | `02_무기&방어구/icon_plate_armor_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_plate_armor_C.png` | `02_무기&방어구/icon_plate_armor_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_plate_armor_S.png` | `02_무기&방어구/icon_plate_armor_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_plate_armor_SS.png` | `02_무기&방어구/icon_plate_armor_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_plate_armor_SSS.png` | `02_무기&방어구/icon_plate_armor_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ranger_leather_A.png` | `02_무기&방어구/icon_ranger_leather_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ranger_leather_B.png` | `02_무기&방어구/icon_ranger_leather_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ranger_leather_C.png` | `02_무기&방어구/icon_ranger_leather_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ranger_leather_S.png` | `02_무기&방어구/icon_ranger_leather_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ranger_leather_SS.png` | `02_무기&방어구/icon_ranger_leather_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ranger_leather_SSS.png` | `02_무기&방어구/icon_ranger_leather_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ring_dark.png` | `02_무기&방어구/icon_ring_dark.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ring_fire.png` | `02_무기&방어구/icon_ring_fire.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ring_holy.png` | `02_무기&방어구/icon_ring_holy.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ring_ice.png` | `02_무기&방어구/icon_ring_ice.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ring_lightning.png` | `02_무기&방어구/icon_ring_lightning.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_ring_poison.png` | `02_무기&방어구/icon_ring_poison.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_shadow_leather_A.png` | `02_무기&방어구/icon_shadow_leather_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_shadow_leather_B.png` | `02_무기&방어구/icon_shadow_leather_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_shadow_leather_C.png` | `02_무기&방어구/icon_shadow_leather_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_shadow_leather_S.png` | `02_무기&방어구/icon_shadow_leather_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_shadow_leather_SS.png` | `02_무기&방어구/icon_shadow_leather_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_shadow_leather_SSS.png` | `02_무기&방어구/icon_shadow_leather_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_silk_robe_A.png` | `02_무기&방어구/icon_silk_robe_A.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_silk_robe_B.png` | `02_무기&방어구/icon_silk_robe_B.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_silk_robe_C.png` | `02_무기&방어구/icon_silk_robe_C.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_silk_robe_S.png` | `02_무기&방어구/icon_silk_robe_S.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_silk_robe_SS.png` | `02_무기&방어구/icon_silk_robe_SS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/items/icon_silk_robe_SSS.png` | `02_무기&방어구/icon_silk_robe_SSS.png` | item | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_041.png` | `05_몬스터/mob_041.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_042.png` | `05_몬스터/mob_042.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_043.png` | `05_몬스터/mob_043.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_044.png` | `05_몬스터/mob_044.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_045.png` | `05_몬스터/mob_045.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_046.png` | `05_몬스터/mob_046.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_047.png` | `05_몬스터/mob_047.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_048.png` | `05_몬스터/mob_048.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_049.png` | `05_몬스터/mob_049.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_050.png` | `05_몬스터/mob_050.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_051.png` | `05_몬스터/mob_051.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_052.png` | `05_몬스터/mob_052.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_053.png` | `05_몬스터/mob_053.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_054.png` | `05_몬스터/mob_054.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_055.png` | `05_몬스터/mob_055.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_056.png` | `05_몬스터/mob_056.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_057.png` | `05_몬스터/mob_057.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_058.png` | `05_몬스터/mob_058.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_059.png` | `05_몬스터/mob_059.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_060.png` | `05_몬스터/mob_060.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_061.png` | `05_몬스터/mob_061.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_062.png` | `05_몬스터/mob_062.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_063.png` | `05_몬스터/mob_063.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_064.png` | `05_몬스터/mob_064.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_065.png` | `05_몬스터/mob_065.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_066.png` | `05_몬스터/mob_066.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_067.png` | `05_몬스터/mob_067.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_068.png` | `05_몬스터/mob_068.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_069.png` | `05_몬스터/mob_069.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_070.png` | `05_몬스터/mob_070.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_071.png` | `05_몬스터/mob_071.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_072.png` | `05_몬스터/mob_072.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_073.png` | `05_몬스터/mob_073.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_074.png` | `05_몬스터/mob_074.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_075.png` | `05_몬스터/mob_075.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_076.png` | `05_몬스터/mob_076.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_077.png` | `05_몬스터/mob_077.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_078.png` | `05_몬스터/mob_078.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_079.png` | `05_몬스터/mob_079.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_080.png` | `05_몬스터/mob_080.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_081.png` | `05_몬스터/mob_081.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_082.png` | `05_몬스터/mob_082.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_083.png` | `05_몬스터/mob_083.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_084.png` | `05_몬스터/mob_084.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_085.png` | `05_몬스터/mob_085.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_086.png` | `05_몬스터/mob_086.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_087.png` | `05_몬스터/mob_087.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_088.png` | `05_몬스터/mob_088.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_089.png` | `05_몬스터/mob_089.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_090.png` | `05_몬스터/mob_090.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_091.png` | `05_몬스터/mob_091.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_092.png` | `05_몬스터/mob_092.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_093.png` | `05_몬스터/mob_093.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_094.png` | `05_몬스터/mob_094.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_095.png` | `05_몬스터/mob_095.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_096.png` | `05_몬스터/mob_096.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_097.png` | `05_몬스터/mob_097.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_098.png` | `05_몬스터/mob_098.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_099.png` | `05_몬스터/mob_099.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
| `assets/monsters/mob_100.png` | `05_몬스터/mob_100.png` | monster | TOPVIEW · GPT Image 2 | 배경 투명화·픽셀 정리(가공 스크립트) |
<!-- AUTO:END -->

## 게임 밖 자료 (스토어 페이지)

게임 파일에는 들어가지 않지만 Steam 스토어에 올리는 AI 작성 문구예요.

| 자료 (저장소 기준) | 쓰는 곳 | 종류 | 만든 도구 | 사람이 손본 내용 |
| --- | --- | --- | --- | --- |
| `웜스파이어_스토어문구.md` 1~4장 (짧은 소개·긴 소개 About This Game·앞서 해보기 질문과 답 6개·태그 후보, 한국어·영어·중국어 간체) | Steam 스토어 페이지, Steamworks 앞서 해보기 질문 | 문구 작성·번역 | Claude (Anthropic), 2026-11-30 | 개발자가 결정한 내용 반영 (정식 출시 때 가격 올림, 앞서 해보기 6~12개월, 어려움 포함, 중국어 이름 龙脊尖塔). 영어·중국어는 출시 전 원어민 검수 필요 |
| `13_스팀스토어/원본_TopView/logo_en_a.png`, `logo_en_b.png` (영어 로고 후보 2장, b를 `logo_en.png`로 씀) | Steam 캡슐·라이브러리 로고 (영어) | 게임 로고 | TOPVIEW · GPT Image 2 (생성형 이미지, 2026-11-30) | 가공 스크립트 `game/tools/prepare_store.py`로 마젠타 배경 투명화·가장자리 번짐 정리·크기 맞춤 |
| `13_스팀스토어/완성/<ko·en·zh_CN>/header_capsule·small_capsule·main_capsule·vertical_capsule·library_capsule.png`, `library_logo.png`, `완성/library_hero.png` | Steam 스토어 캡슐·라이브러리 그림 | 캡슐 그림 | 배경: `07_트레일러&스토어/capsule_main·capsule_vertical·capsule_library_banner.png` (TOPVIEW 생성형 이미지). 로고: 영어는 위 AI 로고, 한국어·중국어는 게임 픽셀 글꼴(fusion-pixel, AI 아님)로 그림 | `prepare_store.py`로 Steam 크기에 맞춰 자르기·로고 올리기 |
| `game/assets/items_v2/icon_<장비 12종>_<C~SSS>.png` (장비 아이콘 v2 72장, 등급마다 장식이 늘어남) | `02_무기&방어구_v2/원본_TopView/sheet_<장비>.png` (장비마다 6등급을 한 장에) | 장비 아이콘 | TOPVIEW · GPT Image 2 (생성형 이미지, 2026-11-30) | 가공 스크립트 `game/tools/prepare_equip_icons.py`로 마젠타 배경 투명화·칸 나누기·40px 축소·가장자리 번짐 정리 |
| `game/assets/items_v2/icon_elven_blade_<C~SSS>.png` (엘프 무기 '엘븐 보우' 아이콘 6장 — 칼을 활로, 2026-12-08, 위 줄의 엘프 무기를 바꿈) | `02_무기&방어구_v2/원본_TopView_bow/sheet_elven_blade.png` ← 예전 칼 시트 `원본_TopView/sheet_elven_blade.png` | 장비 아이콘 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (2K, 등급별 색·장식은 그대로 두고 칼을 활로, 0.32크레딧) | `game/tools/prepare_equip_icons.py --src=원본_TopView_bow` (활은 40px에서 가늘어서 -22도 기울임) |
| `13_스팀스토어/완성/achievements/ACH_<10종>.png`, `ACH_<10종>_locked.png` (Steam 업적 아이콘 20장, 256×256) | `13_스팀스토어/원본_TopView/achievements_a.png`, `achievements_b.png` (10개를 한 장에 담은 후보 2장, b를 씀) | 업적 아이콘 | TOPVIEW · GPT Image 2.5 Flare (생성형 이미지, 2026-12-05) | 가공 스크립트 `game/tools/prepare_achievement_icons.py`로 금테 기준 칸 나누기·256px 정사각형 맞춤. 미달성(`_locked`)은 같은 그림을 흑백·밝기 55%로 바꿈 (AI 추가 생성 없음) |
| `07_트레일러&스토어/트레일러/wyrmspire_trailer_<ko·en·zh_CN>.mp4` (Steam 트레일러 47초, 1920×1080) | Steam 스토어 트레일러 | 게임 화면 녹화 영상 | 새로 생성한 AI 그림·영상 없음. 화면에 나오는 캐릭터·몬스터·배경·UI 그림과 음악 `dragon.mp3`·효과음은 위 표의 AI 생성 에셋, 로고 화면 배경은 위 `library_hero.png`. 자막 문구는 Claude (Anthropic), 2026-12-05 | `game/tools/make_trailer.py`가 실제 게임(`tools/store_shots.tscn`)을 Godot 영상 저장으로 녹화하고 ffmpeg로 자르기·3배 확대·자막(게임 픽셀 글꼴)·음악을 붙임. 구성은 `game/tools/trailer.json`. 영어·중국어 자막은 출시 전 원어민 검수 필요 |
| (아직 게임 파일 없음 — 전직 12종 디자인 시안, 2026-12-07) | `01_캐릭터_v2/원본_TopView_cute/advance/<직업>_<갈래>_design.png` 12장 ← `01_캐릭터_v2/원본_TopView_cute/<직업>/design.png` | 캐릭터 디자인 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (기본 직업 디자인 1장 + 갈래 장비 설명, 장당 0.2크레딧, 합계 2.4) | 아직 없음 — 동작 시트의 기준 그림으로 쓸 예정 |
| `game/assets/characters/<전직 id 12종>/<동작>.png`, `base.png`, `<전직 id>_frames.tres`, `game/assets/ui/portraits/<전직 id>.png` (전직 12갈래 동작·얼굴, 2026-12-07) | `01_캐릭터_v2/원본_TopView_cute/advance/<직업>_<갈래>/<동작 13종>.png` 156장 ← 기본 직업 동작 칸 그림 + 위 전직 디자인 시안 | 캐릭터 동작 스프라이트 시트 | TOPVIEW · GPT Image 2.5 Flare 이미지 편집 (장당 0.2크레딧, 157장 생성 — 빈 그림 1장 다시 그림, 합계 약 31.4) | `game/tools/prepare_characters.py --set=advance all`로 칸 나누기·마젠타 지우기(불투명 배경 4장은 가장자리 분홍 번짐 벗기기)·96px 축소·기본 직업 발밑·키에 맞춤. 얼굴은 `prepare_portraits.py --skip-thin`으로 base.png에서 자름 (AI 추가 생성 없음) |
| `game/assets/consumables/item_<소모품 id 13종>.png` (소모품 아이콘 13장, 40×40, 2026-12-08) | `14_소모품/원본_TopView/consumables_b.png` (4×4 칸에 13개, 후보 2장 중 b를 씀. `consumables_a.png`는 검은 배경으로 나와 안 씀) | 아이템 아이콘 | TOPVIEW · GPT Image 2.5 Flare (생성형 이미지, 2장 합계 0.64크레딧) | 가공 스크립트 `game/tools/prepare_consumable_icons.py`로 칸 나누기·마젠타 배경 투명화(테두리에서 이어진 곳 + 막힌 고리 안쪽)·40px 축소·가장자리 분홍 번짐 정리 |
| (아직 게임 파일 없음 — 전체 그림 새로 만들기 그림체 시안 4장, 2026-12-28) | `15_리디자인_시안/A~D_*.png` | 그림체 비교용 전투 장면 | TOPVIEW Canvas · GPT Image 2.6 Sunburst (생성형 이미지, 2K, 장당 0.96크레딧 견적) | 가공 없음 |
| `assets/hd/characters/fighter/<동작 13종>.png`·`base.png`, `assets/hd/monsters/mob_001~008.png`, `assets/hd/backgrounds/ch01/<4겹>.png`, `assets/hd/items_v2/icon_<장비 12종>_C.png` (애니풍 고해상도 1단계, 2026-12-28) | `16_리디자인_원본/1단계/*.png` 21장 ← 예전 게임 그림(자세·구도) + 그림체 시안 A | 캐릭터 동작·몬스터·배경·장비 아이콘 | TOPVIEW Canvas · GPT Image 2.6 Sunburst(디자인·몬스터·배경·아이콘)·2.5 Flare(동작) 이미지 편집 (2K 높은 품질, 장당 0.96, 합계 20.16크레딧) | `tools/prepare_hd.py`로 칸 나누기·배경 투명화·머리 크기와 발 위치 맞춤·배경 좌우 이어 붙이기·먼 배경 물 비침 처리 |
| (게임 파일 없음 — 품질 비교용 1장, 2026-12-28) | `16_리디자인_원본/품질비교/combo12_medium.png` | 캐릭터 동작 | TOPVIEW Canvas · GPT Image 2.5 Flare 이미지 편집 (2K 보통 품질, 0.32크레딧) | 비교 그림 2장만 만듦 |
| `assets/hd/characters/<캐릭터 23명>/*.png`, `assets/hd/ui/portraits/*.png` (애니풍 고해상도 2단계 — 파이터 뺀 전 캐릭터 동작, 얼굴 24개) | `16_리디자인_원본/2단계/design_A~D.png`(디자인), `archmage_hat.png`, `<캐릭터>_{s1~s7}.png` 또는 `_{s1,j2,j3}.png`, `warlord_s2_v2.png`(한 칸만 씀) ← 예전 도트 동작 격자 | 캐릭터 동작·얼굴 | TOPVIEW Canvas · GPT Image 2.5 Flare 이미지 편집 (2K 보통, 장당 0.32크레딧, 2026-12-28) | `tools/prepare_hd.py <캐릭터>` / `portraits` |
| `assets/hd/monsters/mob_009~100.png` (애니풍 고해상도 2단계 — 몬스터 92마리) | `16_리디자인_원본/2단계/mobs_01~12.png` ← 예전 몬스터 그림 | 몬스터 | TOPVIEW Canvas · GPT Image 2.5 Flare 이미지 편집 (2K 보통, 장당 0.32크레딧, 2026-12-28) | `tools/prepare_hd.py mobs2` |
| `assets/hd/bosses/*.png` (애니풍 고해상도 2단계 — 정예·중간 보스·층 보스 30마리) | `16_리디자인_원본/2단계/boss_1~5.png` ← 예전 보스 그림 | 보스 | TOPVIEW Canvas · GPT Image 2.6 Sunburst 이미지 편집 (2K 높음, 장당 0.96크레딧, 2026-12-28) | `tools/prepare_hd.py bosses` |
| `assets/hd/objects/*.png` (상자 6장·화약통·우리·모닥불·수레·둥지·눈더미·흔적·함정) | `16_리디자인_원본/2단계/objects.png` ← 예전 물건 그림 | 층 오브젝트 | TOPVIEW Canvas · GPT Image 2.5 Flare 이미지 편집 (2K 보통, 장당 0.32크레딧, 2026-12-28) | `tools/prepare_hd.py objects` |
| `assets/hd/backgrounds/ch02~ch12/*.png` (애니풍 고해상도 2단계 — 2~12챕터 배경 4겹씩) | `16_리디자인_원본/2단계/bgNN_{1,2,3,4}.png` ← 예전 배경 겹 | 배경 | TOPVIEW Canvas · GPT Image 2.5 Flare 이미지 편집 (2K 보통, 장당 0.32크레딧, 2026-12-28) | `tools/prepare_hd.py bg2` |
| `assets/hd/ui/keyart/<직업·전직 18개>.png`, `assets/hd/ui/cutin/<같은 이름>.png` (애니풍 고해상도 키아트 18장 — 필살기 컷인·정보창, 2026-12-29) | `16_리디자인_원본/2단계/key_<id>.png` ← 2단계 캐릭터 디자인 그림. 드워프는 무늬만 다시 편집(예전 판 `키아트_v1/`) | 키아트 | TOPVIEW Canvas · GPT Image 2.6 Sunburst 이미지 편집 (2K 높음, 장당 0.96크레딧, 19장) | `tools/prepare_hd.py keyart` |
| `assets/hd/fx/<직업·전직 18개>.png`(필살기 12동작), `assets/hd/fx/c_<ring·slash·pillar·burst·impact·xslash·bolt·dust·trail·aura·crack·breath>.png`(공용 흑백 이펙트), `assets/hd/fx/c_shots.png`(투사체 12종) (2026-12-29) | `16_리디자인_원본/2단계/fx_*.png` 31장 (글 설명만으로 그림, 참고 그림 없음) | 스킬·타격 이펙트 | TOPVIEW Canvas · GPT Image 2.6 Sunburst 생성형 이미지 (2K 높음, 장당 0.96크레딧, 31장) | `tools/prepare_hd.py fx`(검은 배경 투명화), 공용은 게임에서 `scripts/combat/fx_tint.gdshader`로 속성 색을 입힘 |
| `assets/hd/items_v2/icon_<장비 12종>_<B·A·S·SS·SSS>.png`(60개), `assets/hd/items/icon_ring_<속성 6>.png` (애니풍 고해상도 장비 아이콘, 2026-12-29) | `16_리디자인_원본/2단계/items_{B,A,S,SS,SSS,ring}.png` ← 1단계 C등급 새 아이콘(B), B등급 새 아이콘(나머지) | 장비 아이콘 | TOPVIEW Canvas · GPT Image 2.6 Sunburst 이미지 편집 (2K 높음, 장당 0.96크레딧, 6장) | `tools/prepare_hd.py items` |
| `assets/hd/consumables/item_*.png`(22개), `assets/hd/ui/{potion,mana_potion,antidote,gold,chest,key}.png`, `assets/hd/ui/frames/icon_*.png`(6개) (애니풍 고해상도 소모품·물건·화면 표시 아이콘 34개, 2026-12-30) | `16_리디자인_원본/2단계/goods_{1,2,3}.png` ← 그림체 참고: B등급 장비 아이콘 | 아이템·UI 아이콘 | TOPVIEW Canvas · GPT Image 2.6 Sunburst 이미지 편집 (2K 높음, 장당 0.96크레딧, 3장) | `tools/prepare_hd.py goods` |
| `assets/hd/ui/skills/*.png` (스킬 아이콘 84개, 큰 판, 2026-12-30) | `09_UI/원본_TopView/icons_*.png` (2026-11-26·12-08에 만든 원본을 크게 다시 자름, 새로 그리지 않음) | 스킬 아이콘 | TOPVIEW · GPT Image 2.5 Flare | `tools/prepare_hd.py skills` |
| `assets/hd/ui/claw/claw_open.png`·`claw_closed.png` (인형뽑기 새 집게, 2026-12-30) | `16_리디자인_원본/2단계/goods_3.png`에서 자름 (새로 그리지 않음) | 인형뽑기 화면 | TOPVIEW · GPT Image 2.5 Flare | `tools/make_claw_lux.py`로 자름. 같은 폴더의 캡슐·위에서 본 집게는 코드로 그린 그림(AI 아님) |
