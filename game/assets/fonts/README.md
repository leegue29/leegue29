# 글꼴

| 파일 | 글꼴 | 라이선스 | 출처 |
| --- | --- | --- | --- |
| noto-sans-kr.ttf / noto-serif-kr.ttf / noto-sans-sc.ttf | Noto Sans KR(본문) · Noto Serif KR(제목) · Noto Sans SC(중국어). 게임에 쓰는 글자만 남김 (`tools/subset_fonts.py`) | SIL OFL 1.1 | https://github.com/notofonts/noto-cjk (윈도우 11에 들어 있는 파일) |
| fusion-pixel-10px-proportional-ko.ttf.woff2 | Fusion Pixel Font 10px 비례폭 (한국어 글자 모양) | SIL OFL 1.1 | https://github.com/TakWolf/fusion-pixel-font (v2026.11.10) |
| fusion-pixel-10px-proportional-zh_hans.ttf.woff2 | 같은 글꼴, 간체 중국어 글자 모양 | SIL OFL 1.1 | 같음 |

- Fusion Pixel Font는 Ark Pixel, Galmuri(한글), Boutique Bitmap 9x9 글꼴을 합친 것이라 각 라이선스를 `LICENSES/`에 같이 둠.
- 상업용 게임에 넣어 팔아도 되고, 글꼴 파일만 따로 팔지 않으면 됨. 스팀 출시 때 크레딧에 글꼴 이름·저작권자를 적을 것.
- 픽셀 글꼴이라 가져오기 설정을 안티에일리어싱·힌팅·서브픽셀 끔으로 바꿔 둠(`.import`). 2026-12-30부터는 Noto에 없는 기호(☑ 등)에만 대체 글꼴로 씀.
