"""Steam 스토어·라이브러리 그림을 Steamworks가 요구하는 크기로 만든다 (로드맵 8단계).

원본(읽기만 함):
  07_트레일러&스토어/capsule_main.png (1360×768), capsule_vertical.png (832×1248), capsule_library_banner.png (1568×672)
  13_스팀스토어/원본_TopView/logo_en.png  (마젠타 배경 영어 로고, AI 생성)
한국어·중국어 로고는 게임 픽셀 글꼴(assets/fonts/fusion-pixel)로 그린다.

결과: 13_스팀스토어/완성/<언어>/  (ko, en, zh_CN — 로고가 들어간 그림은 언어마다, 히어로는 공통)
  header_capsule 920×430 · small_capsule 462×174 · main_capsule 1232×706 · vertical_capsule 748×896
  library_capsule 600×900 · library_logo (투명, 1280×720 안) · library_hero 3840×1240 (로고 없음, 공통)

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_store.py
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))     # game/
REPO = os.path.dirname(GAME)
SRC = os.path.join(REPO, "07_트레일러&스토어")
STORE = os.path.join(REPO, "13_스팀스토어")
LOGO_SRC = os.path.join(STORE, "원본_TopView", "logo_en.png")
OUT = os.path.join(STORE, "완성")
FONTS = {
    "ko": os.path.join(GAME, "assets", "fonts", "fusion-pixel-10px-proportional-ko.ttf.woff2"),
    "zh_CN": os.path.join(GAME, "assets", "fonts", "fusion-pixel-10px-proportional-zh_hans.ttf.woff2"),
}
TITLES = {"ko": "웜스파이어", "zh_CN": "龙脊尖塔"}
LANGS = ["ko", "en", "zh_CN"]

# 로고 색 (영어 AI 로고의 금색에 맞춤)
GOLD_TOP = (255, 226, 120)
GOLD_BOTTOM = (214, 142, 36)
BRONZE = (92, 52, 18)
BLACK = (20, 12, 8)

# 이름: (원본, 크기, 자를 때 중심(0~1), 로고 가로 비율, 로고 중심(0~1))
CAPSULES = {
    "header_capsule": ("capsule_main.png", (920, 430), (0.5, 0.75), 0.56, (0.32, 0.22)),
    "small_capsule": ("capsule_main.png", (462, 174), (0.5, 0.62), 0.90, (0.5, 0.5)),
    "main_capsule": ("capsule_main.png", (1232, 706), (0.5, 0.5), 0.50, (0.30, 0.20)),
    "vertical_capsule": ("capsule_vertical.png", (748, 896), (0.5, 0.45), 0.86, (0.5, 0.56)),
    "library_capsule": ("capsule_vertical.png", (600, 900), (0.5, 0.5), 0.86, (0.5, 0.56)),
}
HERO = ("capsule_library_banner.png", (3840, 1240), (0.5, 0.58))
LIBRARY_LOGO_BOX = (1280, 720)


def cover(im: Image.Image, size: tuple[int, int], focus: tuple[float, float]) -> Image.Image:
    """비율을 지키며 size를 꽉 채우도록 키운 뒤 focus 중심으로 자른다."""
    w, h = size
    s = max(w / im.width, h / im.height)
    big = im.resize((round(im.width * s), round(im.height * s)), Image.Resampling.LANCZOS)
    x = min(max(round(big.width * focus[0] - w / 2), 0), big.width - w)
    y = min(max(round(big.height * focus[1] - h / 2), 0), big.height - h)
    return big.crop((x, y, x + w, y + h))


def is_key(r: int, g: int, b: int) -> bool:
    return ((255 - r) ** 2 + g ** 2 + (255 - b) ** 2) ** 0.5 < 120 or (r > 140 and b > 140 and g < min(r, b) * 0.6)


def logo_en() -> Image.Image:
    im = Image.open(LOGO_SRC).convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, _ = px[x, y]
            if is_key(r, g, b):
                px[x, y] = (0, 0, 0, 0)
            elif r > g + 50 and b > g + 50:      # 가장자리 분홍 번짐 → 어두운 테두리색
                px[x, y] = (*BLACK, 255)
    return im.crop(im.getbbox())


def logo_text(lang: str) -> Image.Image:
    """픽셀 글꼴 10px로 그린 뒤 정수배로 키워 금색·청동 테두리·검은 테두리를 입힌다."""
    font = ImageFont.truetype(FONTS[lang], 10)
    text = TITLES[lang]
    l, t, r, b = font.getbbox(text)
    mask = Image.new("L", (r - l + 4, b - t + 4), 0)
    ImageDraw.Draw(mask).text((2 - l, 2 - t), text, font=font, fill=255)
    mask = mask.point(lambda v: 255 if v >= 128 else 0)
    scale = 24
    mask = mask.resize((mask.width * scale, mask.height * scale), Image.Resampling.NEAREST)
    w, h = mask.size
    pad = 3 * scale // 2
    canvas = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    m = Image.new("L", canvas.size, 0)
    m.paste(mask, (pad, pad))
    outer = m.filter(ImageFilter.MaxFilter(2 * (scale // 2) * 2 + 1))
    mid = m.filter(ImageFilter.MaxFilter((scale // 4) * 2 + 1))
    canvas.paste(Image.new("RGBA", canvas.size, (*BLACK, 255)), (0, 0), outer)
    canvas.paste(Image.new("RGBA", canvas.size, (*BRONZE, 255)), (0, 0), mid)
    grad = Image.new("RGBA", canvas.size)
    gd = ImageDraw.Draw(grad)
    top, bottom = pad, pad + h
    for y in range(canvas.height):
        k = min(max((y - top) / max(bottom - top, 1), 0.0), 1.0)
        k = round(k * 4) / 4      # 4단계 띠 (픽셀 그림 느낌)
        c = tuple(round(GOLD_TOP[i] + (GOLD_BOTTOM[i] - GOLD_TOP[i]) * k) for i in range(3))
        gd.line([(0, y), (canvas.width, y)], fill=(*c, 255))
    canvas.paste(grad, (0, 0), m)
    return canvas.crop(canvas.getbbox())


def fit(logo: Image.Image, max_w: int, max_h: int) -> Image.Image:
    s = min(max_w / logo.width, max_h / logo.height)
    return logo.resize((max(1, round(logo.width * s)), max(1, round(logo.height * s))), Image.Resampling.LANCZOS)


def put_logo(bg: Image.Image, logo: Image.Image, width_ratio: float, center: tuple[float, float]) -> Image.Image:
    out = bg.convert("RGBA")
    lg = fit(logo, round(out.width * width_ratio), round(out.height * (0.85 if out.height < 200 else 0.42)))  # 작은 캡슐은 로고가 거의 다 차게
    cx, cy = round(out.width * center[0]), round(out.height * center[1])
    x = min(max(cx - lg.width // 2, 0), out.width - lg.width)
    y = min(max(cy - lg.height // 2, 0), out.height - lg.height)
    # 로고 뒤 어두운 번짐 (배경이 밝아도 읽히게)
    shadow = Image.new("L", out.size, 0)
    shadow.paste(lg.getchannel("A"), (x, y))
    shadow = shadow.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(max(6, lg.height // 6)))
    shadow = shadow.point(lambda v: v * 150 // 255)
    out.paste(Image.new("RGBA", out.size, (10, 4, 20, 255)), (0, 0), shadow)
    out.alpha_composite(lg, (x, y))
    return out.convert("RGB")


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    logos = {"en": logo_en()}
    for lang in ("ko", "zh_CN"):
        logos[lang] = logo_text(lang)
    sources = {n: Image.open(os.path.join(SRC, n)).convert("RGB") for n in {c[0] for c in CAPSULES.values()} | {HERO[0]}}
    for lang in LANGS:
        d = os.path.join(OUT, lang)
        os.makedirs(d, exist_ok=True)
        for name, (src, size, focus, wr, center) in CAPSULES.items():
            im = put_logo(cover(sources[src], size, focus), logos[lang], wr, center)
            im.save(os.path.join(d, f"{name}.png"), optimize=True)
        lib = fit(logos[lang], *LIBRARY_LOGO_BOX)
        lib.save(os.path.join(d, "library_logo.png"), optimize=True)
        print(lang, "캡슐", len(CAPSULES), "장 + 라이브러리 로고", lib.size)
    hero = cover(sources[HERO[0]], HERO[1], HERO[2])
    hero.save(os.path.join(OUT, "library_hero.png"), optimize=True)
    print("라이브러리 히어로", hero.size)


if __name__ == "__main__":
    main()
