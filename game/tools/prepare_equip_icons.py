"""장비 등급별 아이콘 v2 (2026-11-30): 등급마다 장식이 늘어나는 6단계 그림을 잘라 게임 아이콘으로 만든다.

원본(읽기만 함): 02_무기&방어구_v2/원본_TopView/sheet_<장비>.png — 한 장에 C~SSS 6개가 가로로 (마젠타 배경, AI 생성)
결과: game/assets/items_v2/icon_<장비>_<등급>.png (SIZE×SIZE, 투명 배경). 예전 assets/items/는 그대로 둠.
게임은 items_v2에 파일이 있으면 그것을 씀 (Collection.item_icon).

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_equip_icons.py [--src=<원본 폴더 이름>]
  --src=원본_TopView_bow : 엘프 무기를 칼 대신 활로 다시 그린 시트(2026-12-08) 02_무기&방어구_v2/원본_TopView_bow/ 만 가공
  옵션 없이 전부 돌릴 때도 원본_TopView_bow/에 같은 장비 시트가 있으면 그것을 씀 (활이 칼로 되돌아가지 않게)
"""
import os
import sys

from PIL import Image

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(os.path.dirname(GAME), "02_무기&방어구_v2", "원본_TopView")
OUT = os.path.join(GAME, "assets", "items_v2")
GRADES = ["C", "B", "A", "S", "SS", "SSS"]
SIZE = 40          # 카드에 그리는 크기 (UiKit.item_icon 40), 목록은 이보다 작게 줄여 그림
MARGIN = 0.06      # 칸 안 여백 비율
OVERRIDE = "원본_TopView_bow"   # 다시 그린 시트가 있으면 원본 대신 씀
# 세로로 아주 긴 그림(활)은 40px 칸에서 가는 선이 되므로 칼 아이콘처럼 비스듬히 눕힘 (도, 음수 = 시계 방향 — 위쪽 끝이 오른쪽 위로, 칼과 같은 방향)
ROTATE = {"elven_blade": -22}


def is_key(r: int, g: int, b: int) -> bool:
    if ((255 - r) ** 2 + g ** 2 + (255 - b) ** 2) ** 0.5 < 120 or (r > 140 and b > 140 and g < min(r, b) * 0.6):
        return True
    # SS·SSS 주황·금빛 테두리 빛이 마젠타와 섞인 분홍 (보라 장비는 r이 이만큼 높지 않음)
    return r > 215 and b > 110 and g < b


def key_out(im: Image.Image) -> Image.Image:
    rgba = im.convert("RGBA")
    px = rgba.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            r, g, b, _ = px[x, y]
            if is_key(r, g, b):
                px[x, y] = (0, 0, 0, 0)
    return rgba


def segments(im: Image.Image, n: int) -> list[tuple[int, int]]:
    """세로로 빈 줄(투명)로 나뉜 덩어리를 찾아 큰 것 n개를 왼쪽부터. 반짝이 같은 작은 점은 덩어리에 붙음"""
    a = im.getchannel("A")
    w, h = im.size
    cols = [sum(1 for y in range(0, h, 2) if a.getpixel((x, y)) > 0) for x in range(w)]
    runs: list[list[int]] = []
    start = None
    for x, c in enumerate(cols + [0]):
        if c > 2 and start is None:
            start = x
        elif c <= 2 and start is not None:
            runs.append([start, x])
            start = None
    # 가까운 덩어리 합치기 (반짝이·번개 조각)
    merged: list[list[int]] = []
    for r in runs:
        if merged and r[0] - merged[-1][1] < w * 0.012:
            merged[-1][1] = r[1]
        else:
            merged.append(r)
    while len(merged) > n:   # 가장 가까운 두 덩어리를 합침
        gaps = [merged[i + 1][0] - merged[i][1] for i in range(len(merged) - 1)]
        i = gaps.index(min(gaps))
        merged[i][1] = merged[i + 1][1]
        del merged[i + 1]
    if len(merged) != n:   # 못 나누면 같은 너비로
        return [(w * i // n, w * (i + 1) // n) for i in range(n)]
    return [(a0, a1) for a0, a1 in merged]


def shrink(cell: Image.Image, angle: float = 0) -> Image.Image:
    bb = cell.getbbox()
    cell = cell.crop(bb)
    if angle:
        cell = cell.rotate(angle, resample=Image.Resampling.BICUBIC, expand=True)
        cell = cell.crop(cell.getbbox())
    side = int(max(cell.size) * (1 + MARGIN * 2))
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(cell, ((side - cell.width) // 2, (side - cell.height) // 2))
    small = sq.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    px = small.load()
    for y in range(SIZE):
        for x in range(SIZE):
            r, g, b, a = px[x, y]
            if a < 110:
                px[x, y] = (0, 0, 0, 0)
            elif r > g + 70 and b > g + 70:   # 가장자리 분홍 번짐
                px[x, y] = (40, 20, 30, 255)
            else:
                px[x, y] = (r, g, b, 255)
    return small


def main() -> None:
    global SRC
    sys.stdout.reconfigure(encoding="utf-8")
    for a in sys.argv[1:]:
        if a.startswith("--src="):
            SRC = os.path.join(os.path.dirname(SRC), a.split("=", 1)[1])
    os.makedirs(OUT, exist_ok=True)
    for name in sorted(os.listdir(SRC)):
        if not (name.startswith("sheet_") and name.endswith(".png")):
            continue
        kind = name[len("sheet_"):-len(".png")]
        path = os.path.join(SRC, name)
        override = os.path.join(os.path.dirname(SRC), OVERRIDE, name)
        if os.path.basename(SRC) != OVERRIDE and os.path.exists(override):
            path = override
        im = key_out(Image.open(path))
        segs = segments(im, len(GRADES))
        for g, (x0, x1) in zip(GRADES, segs):
            cell = im.crop((x0, 0, x1, im.height))
            shrink(cell, ROTATE.get(kind, 0) if os.path.basename(os.path.dirname(path)) == OVERRIDE else 0).save(os.path.join(OUT, f"icon_{kind}_{g}.png"), optimize=True)
        print(kind, [x1 - x0 for x0, x1 in segs])


if __name__ == "__main__":
    main()
