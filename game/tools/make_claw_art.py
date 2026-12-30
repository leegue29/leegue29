"""인형뽑기 그림 (2026-12-28): 기계 앞·위 화면, 투명 캡슐, 집게, 뽑기코인, 뽑기 도움 아이템 아이콘.

AI 그림이 아니라 이 스크립트가 도형으로 직접 그림 (4배로 그려 줄임).
결과: game/assets/ui/claw/*.png, game/assets/consumables/item_claw_*.png
실행 (프로젝트 폴더 game/ 에서):  python tools/make_claw_art.py
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UI = os.path.join(GAME, "assets", "ui", "claw")
ITEMS = os.path.join(GAME, "assets", "consumables")
S = 4
INK = (28, 18, 34, 255)
GOLD, GOLD_D, GOLD_L = (236, 182, 72, 255), (156, 96, 34, 255), (255, 232, 150, 255)
STEEL, STEEL_D, STEEL_L = (168, 178, 200, 255), (92, 100, 128, 255), (232, 240, 252, 255)


def canvas(w, h):
    im = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def sc(*v):
    return [x * S for x in v]


def save(im, folder, name):
    os.makedirs(folder, exist_ok=True)
    im.resize((im.width // S, im.height // S), Image.LANCZOS).save(os.path.join(folder, name))


def vgrad(w, h, top, bottom):
    im = Image.new("RGBA", (1, h))
    for y in range(h):
        t = y / max(1, h - 1)
        im.putpixel((0, y), tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)) + (255,))
    return im.resize((w, h))


def frame(im, d, w, h, side, top, bottom):
    """붉은 기계 몸통 + 금테 + 전구"""
    body = vgrad(w * S, h * S, (176, 44, 58), (104, 20, 44))
    hole = Image.new("L", (w * S, h * S), 255)
    ImageDraw.Draw(hole).rounded_rectangle(sc(side, top, w - side, h - bottom), 5 * S, fill=0)
    outer = Image.new("L", (w * S, h * S), 0)
    ImageDraw.Draw(outer).rounded_rectangle(sc(0, 0, w - 1, h - 1), 7 * S, fill=255)
    mask = Image.composite(outer, Image.new("L", outer.size, 0), hole)
    im.paste(body, (0, 0), mask)
    d.rounded_rectangle(sc(0.5, 0.5, w - 1, h - 1), 7 * S, outline=INK, width=S)
    d.rounded_rectangle(sc(2, 2, w - 2.5, h - 2.5), 6 * S, outline=GOLD_D, width=S)
    d.rounded_rectangle(sc(side - 2, top - 2, w - side + 2, h - bottom + 2), 6 * S, outline=INK, width=3 * S)
    d.rounded_rectangle(sc(side - 1.2, top - 1.2, w - side + 1.2, h - bottom + 1.2), 6 * S, outline=GOLD, width=int(1.4 * S))
    n = (w - 24) // 18
    for i in range(n + 1):   # 위쪽 전구
        x = 12 + i * (w - 24) / n
        y = top / 2 + 0.5
        c = (255, 240, 170, 255) if i % 2 == 0 else (255, 150, 110, 255)
        d.ellipse(sc(x - 2.6, y - 2.6, x + 2.6, y + 2.6), fill=INK)
        d.ellipse(sc(x - 1.9, y - 1.9, x + 1.9, y + 1.9), fill=c)
        d.ellipse(sc(x - 1.2, y - 1.4, x, y - 0.3), fill=(255, 255, 255, 255))


def cabinet_front(w=300, h=214):
    back = vgrad(w * S, h * S, (38, 30, 84), (96, 62, 140))
    d = ImageDraw.Draw(back)
    rnd = random.Random(7)
    for i in range(46):   # 별
        x, y, r = rnd.uniform(10, w - 10), rnd.uniform(16, 112), rnd.choice([0.6, 0.8, 1.2])
        d.ellipse(sc(x - r, y - r, x + r, y + r), fill=(210, 200, 255, 255))
    for i in range(7):   # 뒷벽 세로 줄
        x = 12 + i * (w - 24) / 6
        d.line(sc(x, 12, x, 122), fill=(74, 54, 122, 255), width=S)
    d.polygon(sc(24, 122, w - 24, 122, w, 206, 0, 206), fill=(206, 170, 214, 255))   # 바닥
    for i in range(13):
        t = i / 12
        d.line(sc(24 + (w - 48) * t, 122, w * t, 206), fill=(178, 138, 192, 255), width=S)
    for t in (0.0, 0.22, 0.5, 0.95):
        y = 122 + 84 * t
        d.line(sc(24 * (1 - t), y, w - 24 * (1 - t), y), fill=(178, 138, 192, 255), width=S)
    d.rectangle(sc(8, 15, w - 8, 19), fill=STEEL_D)   # 집게가 다니는 레일
    d.line(sc(8, 15.5, w - 8, 15.5), fill=STEEL_L, width=S)
    save(back, UI, "front_back.png")
    im, d = canvas(w, h)
    shine = Image.new("RGBA", im.size, (0, 0, 0, 0))
    g = ImageDraw.Draw(shine)
    g.polygon(sc(30, 12, 62, 12, 22, 204, 8, 204, 8, 110), fill=(255, 255, 255, 26))
    g.polygon(sc(76, 12, 86, 12, 44, 204, 34, 204), fill=(255, 255, 255, 18))
    im.alpha_composite(shine)
    frame(im, d, w, h, 8, 12, 8)
    save(im, UI, "front_frame.png")


def cabinet_top(w=300, h=214):
    back = vgrad(w * S, h * S, (190, 152, 204), (214, 182, 220))
    d = ImageDraw.Draw(back)
    for x in range(6, w, 24):
        d.line(sc(x, 0, x, h), fill=(170, 130, 188, 255), width=S)
    for y in range(17, h, 24):
        d.line(sc(0, y, w, y), fill=(170, 130, 188, 255), width=S)
    save(back, UI, "top_back.png")
    im, d = canvas(w, h)
    frame(im, d, w, h, 6, 12, 8)
    save(im, UI, "top_frame.png")


def capsules(n=56):
    """투명 공: 아래 반쪽만 색(tint, 게임에서 종류별로 물들임), 위는 유리. gloss는 그림 위에 덮음"""
    im, d = canvas(n, n)
    d.ellipse(sc(1, 1, n - 1, n - 1), fill=INK)
    d.ellipse(sc(3, 3, n - 3, n - 3), fill=(236, 242, 255, 120))
    save(im, UI, "capsule_back.png")
    tint, t = canvas(n, n)
    t.ellipse(sc(3, 3, n - 3, n - 3), fill=(255, 255, 255, 255))
    t.rectangle(sc(0, 0, n, n * 0.56), fill=(0, 0, 0, 0))
    shade, g = canvas(n, n)
    g.ellipse(sc(3, 3, n - 3, n - 3), fill=(150, 150, 150, 255))
    g.ellipse(sc(-2, -8, n + 2, n - 7), fill=(0, 0, 0, 0))
    g.rectangle(sc(0, 0, n, n * 0.56), fill=(0, 0, 0, 0))
    tint.alpha_composite(shade)
    save(tint, UI, "capsule_tint.png")
    glo, g = canvas(n, n)
    g.line(sc(3.4, n * 0.56, n - 3.4, n * 0.56), fill=(255, 255, 255, 170), width=int(1.6 * S))
    g.ellipse(sc(2, 2, n - 2, n - 2), outline=(255, 255, 255, 120), width=int(1.6 * S))
    g.ellipse(sc(0.7, 0.7, n - 0.7, n - 0.7), outline=INK, width=int(1.7 * S))
    g.pieslice(sc(7, 7, n - 7, n - 7), 195, 245, fill=(255, 255, 255, 190))
    g.pieslice(sc(11, 11, n - 5, n - 5), 180, 260, fill=(0, 0, 0, 0))
    g.ellipse(sc(n * 0.68, n * 0.17, n * 0.76, n * 0.25), fill=(255, 255, 255, 220))
    save(glo, UI, "capsule_gloss.png")


def thick(d, pts, width, fill):
    d.line(sc(*[c for p in pts for c in p]), fill=fill, width=int(width * S), joint="curve")
    for x, y in pts:
        d.ellipse(sc(x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill=fill)


def claw(name, spread):
    im, d = canvas(52, 44)
    cx = 26
    arms = []
    for sgn in (-1, 1):
        arms.append([(cx + sgn * 5, 15), (cx + sgn * (9 + spread), 22), (cx + sgn * (7 + spread), 33), (cx + sgn * (1 + spread * 0.75), 40)])
    arms.append([(cx, 16), (cx, 27), (cx, 36)])
    for a in arms:
        thick(d, a, 6, INK)
    for a in arms:
        thick(d, a, 3.6, STEEL)
        thick(d, [(x - 0.7, y - 0.5) for x, y in a], 1.1, STEEL_L)
    d.rounded_rectangle(sc(cx - 10, 4, cx + 10, 17), 4 * S, fill=INK)
    d.rounded_rectangle(sc(cx - 8.6, 5.4, cx + 8.6, 15.6), 3 * S, fill=GOLD)
    d.rectangle(sc(cx - 8.4, 12, cx + 8.4, 14.6), fill=GOLD_D)
    d.rectangle(sc(cx - 7, 6.6, cx + 6, 8.2), fill=GOLD_L)
    d.ellipse(sc(cx - 3, 8, cx + 3, 14), fill=INK)
    d.ellipse(sc(cx - 2, 9, cx + 2, 13), fill=(226, 60, 70, 255))
    d.rectangle(sc(cx - 2.5, 0, cx + 2.5, 5), fill=INK)
    d.rectangle(sc(cx - 1.4, 0, cx + 1.4, 5), fill=STEEL)
    save(im, UI, name)


def claw_top():
    im, d = canvas(44, 44)
    c = 22
    for k in range(3):
        a = math.radians(90 + 120 * k)
        p = [(c + math.cos(a) * 5, c + math.sin(a) * 5), (c + math.cos(a) * 19, c + math.sin(a) * 19)]
        thick(d, p, 6, INK)
        thick(d, p, 3.6, STEEL)
    d.ellipse(sc(c - 8, c - 8, c + 8, c + 8), fill=INK)
    d.ellipse(sc(c - 6.6, c - 6.6, c + 6.6, c + 6.6), fill=GOLD)
    d.ellipse(sc(c - 4, c - 4, c + 4, c + 4), fill=INK)
    d.ellipse(sc(c - 2.8, c - 2.8, c + 2.8, c + 2.8), fill=(226, 60, 70, 255))
    save(im, UI, "claw_top.png")


def star(cx, cy, r, inner=0.45, n=5, rot=-90):
    pts = []
    for i in range(n * 2):
        a = math.radians(rot + 180 / n * i)
        q = r if i % 2 == 0 else r * inner
        pts += [cx + math.cos(a) * q, cy + math.sin(a) * q]
    return sc(*pts)


def coin(name, rim, face, light, gem):
    im, d = canvas(40, 40)
    d.ellipse(sc(3, 4, 37, 38), fill=INK)
    d.ellipse(sc(4.5, 5.5, 35.5, 36.5), fill=rim)
    d.ellipse(sc(4.5, 4.5, 35.5, 33.5), fill=face)
    d.ellipse(sc(8, 7.5, 32, 30.5), outline=rim, width=int(1.6 * S))
    d.arc(sc(6, 5.5, 34, 32), 190, 280, fill=light, width=int(1.8 * S))
    if gem:   # 특별 코인: 왕관
        d.polygon(sc(12, 25, 11, 14, 16, 19, 20, 11, 24, 19, 29, 14, 28, 25), fill=INK)
        d.polygon(sc(13.5, 23.6, 13, 17.4, 16.4, 21, 20, 14, 23.6, 21, 27, 17.4, 26.5, 23.6), fill=light)
    else:     # 뽑기코인: 집게
        for sgn in (-1, 1):
            thick(d, [(20 + sgn * 2, 15), (20 + sgn * 7, 19), (20 + sgn * 3, 26)], 3, INK)
        thick(d, [(20, 12), (20, 24)], 3, INK)
    save(im, ITEMS, name)


def icon(name, draw):
    im, d = canvas(40, 40)
    draw(d)
    save(im, ITEMS, "item_%s.png" % name)


def mini_claw(d, col, light, y=0):
    arms = [[(20 + s * 4, 14 + y), (20 + s * 11, 20 + y), (20 + s * 9, 28 + y), (20 + s * 3, 34 + y)] for s in (-1, 1)] + [[(20, 14 + y), (20, 30 + y)]]
    for a in arms:
        thick(d, a, 6.4, INK)
    for a in arms:
        thick(d, a, 3.8, col)
        thick(d, [(x - 0.8, q - 0.6) for x, q in a], 1.1, light)
    d.rounded_rectangle(sc(11, 5 + y, 29, 16 + y), 4 * S, fill=INK)
    d.rounded_rectangle(sc(12.6, 6.6 + y, 27.4, 14.4 + y), 3 * S, fill=GOLD)
    d.rectangle(sc(14, 7.6 + y, 26, 9 + y), fill=GOLD_L)


def magnet(d):
    d.arc(sc(6, 4, 34, 32), 180, 360, fill=INK, width=12 * S)
    d.rectangle(sc(6, 17, 18, 35), fill=INK)
    d.rectangle(sc(22, 17, 34, 35), fill=INK)
    d.arc(sc(7.6, 5.6, 32.4, 30.4), 180, 360, fill=(220, 52, 64, 255), width=int(8.8 * S))
    for x in (7.6, 23.6):
        d.rectangle(sc(x, 17.8, x + 8.8, 27), fill=(220, 52, 64, 255))
        d.rectangle(sc(x, 27, x + 8.8, 33.4), fill=STEEL_L)
    d.arc(sc(9, 7, 31, 29), 195, 265, fill=(255, 160, 160, 255), width=int(1.8 * S))


def hourglass(d):
    d.polygon(sc(9, 8, 31, 8, 22, 20, 31, 33, 9, 33, 18, 20), fill=INK)
    d.polygon(sc(12, 10, 28, 10, 20.8, 20, 28, 31, 12, 31, 19.2, 20), fill=(196, 226, 250, 255))
    d.polygon(sc(15, 14, 25, 14, 20, 20), fill=(120, 190, 255, 255))
    d.polygon(sc(13.5, 31, 26.5, 31, 20, 24), fill=(120, 190, 255, 255))
    for y in (4, 31):
        d.rounded_rectangle(sc(6, y, 34, y + 6), 2 * S, fill=INK)
        d.rounded_rectangle(sc(7.4, y + 1.4, 32.6, y + 4.6), S, fill=GOLD)


def lens(d):
    thick(d, [(25, 25), (34, 34)], 8, INK)
    thick(d, [(26, 26), (33.4, 33.4)], 4.6, (170, 96, 48, 255))
    d.ellipse(sc(4, 4, 30, 30), fill=INK)
    d.ellipse(sc(5.6, 5.6, 28.4, 28.4), fill=GOLD)
    d.ellipse(sc(8.4, 8.4, 25.6, 25.6), fill=INK)
    d.ellipse(sc(9.6, 9.6, 24.4, 24.4), fill=(150, 214, 246, 255))
    d.polygon(star(17, 17.4, 5.4), fill=(255, 240, 150, 255))
    d.arc(sc(11, 11, 23, 23), 180, 260, fill=(255, 255, 255, 255), width=int(1.6 * S))


def stardust(d):
    d.polygon(star(20, 21, 18), fill=INK)
    d.polygon(star(20, 21, 14.6), fill=(255, 212, 80, 255))
    d.polygon(star(19, 19.6, 7.4), fill=(255, 246, 190, 255))
    for x, y, r in ((6, 8, 4), (34, 7, 4.6), (35, 32, 3.6)):
        d.polygon(star(x, y, r + 1, 0.3, 4), fill=INK)
        d.polygon(star(x, y, r, 0.3, 4), fill=(255, 255, 255, 255))


def ball(d, x, y, r, col):
    d.ellipse(sc(x - r, y - r, x + r, y + r), fill=INK)
    q = r - 1.5
    d.ellipse(sc(x - q, y - q, x + q, y + q), fill=(230, 240, 255, 255))
    d.pieslice(sc(x - q, y - q, x + q, y + q), 0, 180, fill=col)
    d.line(sc(x - q, y, x + q, y), fill=INK, width=S)
    d.ellipse(sc(x - q * 0.55, y - q * 0.65, x - q * 0.1, y - q * 0.25), fill=(255, 255, 255, 255))


def twin(d):
    ball(d, 13, 22, 11, (84, 140, 240, 255))
    ball(d, 27, 25, 11, (236, 92, 92, 255))


def shake(d):
    ball(d, 20, 21, 11, (120, 206, 120, 255))
    for a0, a1 in ((200, 330), (20, 150)):
        d.arc(sc(3, 4, 37, 38), a0, a1, fill=INK, width=5 * S)
        d.arc(sc(4, 5, 36, 37), a0, a1, fill=GOLD, width=int(2.6 * S))
        a = math.radians(a1)
        x, y = 20 + math.cos(a) * 14.8, 21 + math.sin(a) * 14.8
        t = a + math.pi / 2
        tri = [(x + math.cos(t) * 7, y + math.sin(t) * 7), (x + math.cos(a) * 5, y + math.sin(a) * 5), (x - math.cos(a) * 5, y - math.sin(a) * 5)]
        d.polygon(sc(*[c for p in tri for c in p]), fill=GOLD, outline=INK)


if __name__ == "__main__":
    cabinet_front()
    cabinet_top()
    capsules()
    claw("claw_open.png", 7)
    claw("claw_closed.png", 2)
    claw_top()
    coin("item_claw_coin.png", (128, 86, 60, 255), (226, 160, 96, 255), (255, 224, 176, 255), False)
    coin("item_claw_coin_star.png", (150, 92, 20, 255), (250, 200, 70, 255), (255, 244, 180, 255), True)
    icon("claw_grip", lambda d: mini_claw(d, STEEL, STEEL_L))
    icon("claw_magnet", magnet)
    icon("claw_hourglass", hourglass)
    icon("claw_lens", lens)
    icon("claw_stardust", stardust)
    icon("claw_twin", twin)
    icon("claw_shake", shake)
    print("인형뽑기 그림 완료")
