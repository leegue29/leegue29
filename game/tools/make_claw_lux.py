# -*- coding: utf-8 -*-
"""인형뽑기 새 그림 (2026-12-30 '달빛 금장'): assets/hd/ui/claw/ 에 만듦.
집게 = 16_리디자인_원본/2단계/goods_3.png 마지막 두 칸(오므림·벌림, TopView로 그린 것), 캡슐·위에서 본 집게는 코드로 그림.
  python tools/make_claw_lux.py
"""
import math
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from prepare_hd import keyed

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT.parent / "16_리디자인_원본/2단계/goods_3.png"
OUT = ROOT / "assets/hd/ui/claw"
N = 256; S = 3 * N


def save(im, name):
    im.save(OUT / name); print(name, im.size)


def claws():
    sheet = Image.open(SRC).convert("RGB"); cw, ch = sheet.width / 4, sheet.height / 3
    for i, name in ((2, "claw_closed.png"), (3, "claw_open.png")):
        cell = sheet.crop((int(cw * i), int(ch * 2), int(cw * (i + 1)), sheet.height))
        k = keyed(ImageChops.invert(cell), hair=False); r, g, b, a = k.split()
        rgb = ImageChops.invert(Image.merge("RGB", (r, g, b))); im = rgb.convert("RGBA"); im.putalpha(a)
        im = im.crop(a.point(lambda v: 255 if v > 20 else 0).getbbox())
        k = 264 / im.height if im.width * 264 / im.height <= 312 else 312 / im.width
        im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
        box = Image.new("RGBA", (312, 264)); box.alpha_composite(im, ((312 - im.width) // 2, 264 - im.height)); save(box, name)


def disc(r=0.5):
    m = Image.new("L", (S, S)); e = S * (0.5 - r) + 4; ImageDraw.Draw(m).ellipse((e, e, S - e, S - e), fill=255); return m


def radial(cx, cy, r, inner, outer, power=1.6):
    """(cx,cy)에서 멀어질수록 inner → outer 인 회색 그림"""
    small = Image.new("L", (128, 128)); px = small.load()
    for y in range(128):
        for x in range(128):
            d = min(1.0, math.hypot(x / 127 - cx, y / 127 - cy) / r) ** power; px[x, y] = round(inner + (outer - inner) * d)
    return small.resize((S, S), Image.BICUBIC)


def capsule():
    circle = disc(); down = lambda im: im.resize((N, N), Image.LANCZOS)
    # 뒤: 유리구슬 + 금띠
    shade = radial(0.42, 0.36, 0.62, 255, 70)
    back = Image.merge("RGB", (shade.point(lambda v: int(v * 0.8)), shade.point(lambda v: int(v * 0.88)), shade)).convert("RGBA")
    back.putalpha(ImageChops.multiply(circle, radial(0.5, 0.5, 0.52, 150, 250, 3)))
    band = Image.new("L", (S, S)); d = ImageDraw.Draw(band); d.rectangle((0, S * 0.5, S, S * 0.57), fill=255)
    gold = Image.new("RGB", (S, S)); gd = ImageDraw.Draw(gold)
    for x in range(S):
        t = 0.55 + 0.45 * math.sin(x / S * math.pi * 1.3 + 0.35); gd.line((x, 0, x, S), fill=(int(120 + 135 * t), int(82 + 140 * t), int(28 + 110 * t)))
    back.paste(gold, (0, 0), ImageChops.multiply(band, circle)); save(down(back), "capsule_back.png")
    # 아래 반: 흰색으로 그려 두고 게임에서 색을 입힘
    half = Image.new("L", (S, S)); ImageDraw.Draw(half).rectangle((0, S * 0.57, S, S), fill=255)
    v = radial(0.4, 0.62, 0.62, 255, 95, 1.4); tint = Image.merge("RGBA", (v, v, v, ImageChops.multiply(half, circle))); save(down(tint), "capsule_tint.png")
    # 앞: 테두리·반사광
    g = Image.new("RGBA", (S, S)); hl = Image.new("L", (S, S)); d = ImageDraw.Draw(hl)
    d.ellipse((S * 0.2, S * 0.09, S * 0.6, S * 0.33), fill=150); hl = hl.rotate(18, center=(S * 0.4, S * 0.25)).filter(ImageFilter.GaussianBlur(S * 0.018))
    d = ImageDraw.Draw(hl); d.arc((S * 0.07, S * 0.07, S * 0.93, S * 0.93), 25, 80, fill=150, width=int(S * 0.022)); hl = hl.filter(ImageFilter.GaussianBlur(S * 0.006))
    white = Image.new("RGBA", (S, S), (255, 255, 255, 0)); white.putalpha(ImageChops.multiply(hl, circle)); g.alpha_composite(white)
    d = ImageDraw.Draw(g); d.ellipse((5, 5, S - 6, S - 6), outline=(16, 20, 52, 255), width=int(S * 0.026)); d.ellipse((S * 0.034, S * 0.034, S * 0.966, S * 0.966), outline=(235, 210, 150, 210), width=int(S * 0.012))
    save(down(g), "capsule_gloss.png")


def top():
    im = Image.new("RGBA", (S, S)); c = S / 2
    for deg in (90, 210, 330):
        a = math.radians(deg); u = (math.cos(a), math.sin(a)); n = (-u[1], u[0]); P = lambda l, w: (c + u[0] * S * l + n[0] * S * w, c + u[1] * S * l + n[1] * S * w)
        d = ImageDraw.Draw(im)
        d.polygon([P(0.1, -0.075), P(0.36, -0.065), P(0.49, 0), P(0.36, 0.065), P(0.1, 0.075)], fill=(22, 24, 48, 255))
        d.polygon([P(0.1, -0.055), P(0.355, -0.045), P(0.465, 0)] + [P(0.1, 0)], fill=(226, 230, 244, 255)); d.polygon([P(0.1, 0.055), P(0.355, 0.045), P(0.465, 0), P(0.1, 0)], fill=(146, 152, 184, 255))
    for r, col in ((0.2, (30, 20, 8)), (0.185, (232, 190, 96)), (0.145, (150, 104, 36)), (0.13, (250, 224, 150)), (0.075, (120, 80, 26)), (0.062, (255, 244, 206))):
        ImageDraw.Draw(im).ellipse((c - S * r, c - S * r, c + S * r, c + S * r), fill=col + (255,))
    save(im.resize((N, N), Image.LANCZOS), "claw_top.png")


OUT.mkdir(parents=True, exist_ok=True); claws(); capsule(); top()
