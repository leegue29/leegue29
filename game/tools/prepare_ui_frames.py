"""HUD 테두리·아이콘 (2026-12-04 UI 3단계): TopView로 만든 시트 2장을 잘라 game/assets/ui/frames/에 넣는다.

원본 (읽기만 함, 09_UI/원본_TopView/, 마젠타 배경, AI 생성 — 후보 a·b 중 a를 씀):
  frames_a.png     1줄: 긴 띠 테두리 / 2줄: 네모 칸 4개(청동·금·은·빨강) / 3줄: 리본·둥근 배지 / 4줄: 양피지 판
  hud_icons_a.png  1줄: 탑·칼 두 자루·투구·해골·모래시계 / 2줄: 별·왕관·방패·하트·마나 수정

가공: 마젠타를 투명으로 → 빈 줄·빈 칸으로 조각을 나눔 → 테두리는 원본 픽셀 크기(PIXEL)로 나눠
게임 픽셀 1:1로(NinePatchRect로 늘림), 아이콘은 ICON 크기 정사각형으로 줄임 (HUD에서는 절반 크기로 그림).

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_ui_frames.py
"""
import os
import sys

from PIL import Image, ImageChops

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(os.path.dirname(GAME), "09_UI", "원본_TopView")
OUT = os.path.join(GAME, "assets", "ui", "frames")
PIXEL = 8        # 원본 그림 한 픽셀이 시트에서 차지하는 크기 (2512px 시트 기준)
SHRINK = {"slot_bronze": 2, "slot_gold": 2}   # 칸 테두리는 HUD 칸(22·28px)에 맞게 한 번 더 절반으로
ICON = 24        # 아이콘 저장 크기 (HUD에서 12px로 그림)
# 쓰는 조각만 저장 (줄, 칸) → 파일 이름
FRAME_PIECES = {(0, 0): "bar", (1, 0): "slot_bronze", (1, 1): "slot_gold", (2, 0): "ribbon"}
ICON_PIECES = {(0, 0): "icon_floor", (0, 1): "icon_wave", (0, 2): "icon_party", (0, 4): "icon_swap",
               (1, 0): "icon_star", (1, 1): "icon_crown"}


def key_out(im: Image.Image) -> Image.Image:
    rgb = im.convert("RGB")
    r, g, b = rgb.split()
    key = ImageChops.multiply(ImageChops.multiply(r.point(lambda v: 255 if v > 150 else 0),
                                                  b.point(lambda v: 255 if v > 150 else 0)),
                              g.point(lambda v: 255 if v < 120 else 0))
    rgba = rgb.convert("RGBA")
    rgba.putalpha(ImageChops.invert(key))
    return rgba


def runs(counts: list[int], min_gap: int) -> list[tuple[int, int]]:
    """값이 있는 구간들. min_gap보다 짧은 빈틈은 이어 붙임"""
    out: list[list[int]] = []
    start = None
    for i, c in enumerate(counts + [0]):
        if c > 0 and start is None:
            start = i
        elif c == 0 and start is not None:
            if out and start - out[-1][1] < min_gap:
                out[-1][1] = i
            else:
                out.append([start, i])
            start = None
    return [(a, b) for a, b in out if b - a > min_gap]


def pieces(im: Image.Image) -> list[list[Image.Image]]:
    a = im.getchannel("A").point(lambda v: 255 if v > 128 else 0)
    w, h = im.size
    small = a.resize((w // 4, h // 4), Image.Resampling.BOX).point(lambda v: 1 if v > 40 else 0)
    sw, sh = small.size
    sp = small.load()
    rows = runs([sum(sp[x, y] for x in range(sw)) for y in range(sh)], 6)
    out: list[list[Image.Image]] = []
    for y0, y1 in rows:
        cols = runs([sum(sp[x, y] for y in range(y0, y1)) for x in range(sw)], 6)
        line: list[Image.Image] = []
        for x0, x1 in cols:
            part = im.crop((x0 * 4, y0 * 4, x1 * 4, y1 * 4))
            line.append(part.crop(part.getbbox()))
        out.append(line)
    return out


def clean(px_im: Image.Image) -> Image.Image:
    """반투명을 없애고 가장자리 분홍 번짐을 어둡게"""
    px = px_im.load()
    for y in range(px_im.height):
        for x in range(px_im.width):
            r, g, b, al = px[x, y]
            if al < 128:
                px[x, y] = (0, 0, 0, 0)
            elif r > g + 70 and b > g + 70:
                px[x, y] = (30, 16, 24, 255)
            else:
                px[x, y] = (r, g, b, 255)
    return px_im


def to_pixels(part: Image.Image, k: int = 1) -> Image.Image:
    w = max(1, round(part.width / (PIXEL * k)))
    h = max(1, round(part.height / (PIXEL * k)))
    return clean(part.resize((w, h), Image.Resampling.BOX))


def to_icon(part: Image.Image) -> Image.Image:
    side = max(part.size)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(part, ((side - part.width) // 2, (side - part.height) // 2))
    return clean(sq.resize((ICON, ICON), Image.Resampling.LANCZOS))


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    os.makedirs(OUT, exist_ok=True)
    frames = pieces(key_out(Image.open(os.path.join(SRC, "frames_a.png"))))
    print("테두리 시트 줄별 조각 수", [len(r) for r in frames])
    for (r, c), name in FRAME_PIECES.items():
        img = to_pixels(frames[r][c], SHRINK.get(name, 1))
        img.save(os.path.join(OUT, name + ".png"), optimize=True)
        print(name, img.size)
    icons = pieces(key_out(Image.open(os.path.join(SRC, "hud_icons_a.png"))))
    print("아이콘 시트 줄별 조각 수", [len(r) for r in icons])
    for (r, c), name in ICON_PIECES.items():
        to_icon(icons[r][c]).save(os.path.join(OUT, name + ".png"), optimize=True)
        print(name, ICON)


if __name__ == "__main__":
    main()
