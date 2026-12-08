"""소모품 13종 아이콘 (2026-12-08): 4×4 칸 시트 한 장을 잘라 게임 아이콘으로 만든다.

원본(읽기만 함): 14_소모품/원본_TopView/consumables_b.png — 4×4 칸, 앞 13칸에 아이콘 (마젠타 배경, AI 생성)
    consumables_a.png는 검은 배경으로 나온 후보라 쓰지 않음.
결과: game/assets/consumables/item_<id>.png (SIZE×SIZE, 투명 배경). 게임은 Consumables.icon_path(id)로 읽음.

배경 지우기: 칸 테두리에서 이어진 마젠타만 지움 (보라 수정 안쪽처럼 테두리선으로 막힌 보라색은 남김).

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_consumable_icons.py
"""
import os
import sys
from collections import deque

from PIL import Image

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(os.path.dirname(GAME), "14_소모품", "원본_TopView", "consumables_b.png")
OUT = os.path.join(GAME, "assets", "consumables")
# 시트 칸 순서 = 기획서 3-7절·xlsx 59 시트 순서
IDS = ["enhance_stone", "blessed_stone", "protect_charm", "master_hammer",
       "exp_scroll", "fusion_crystal", "gold_charm", "wisdom_charm",
       "rage_potion", "iron_potion", "phoenix_feather", "treasure_map",
       "lucky_clover"]
GRID = 4
SIZE = 40          # 장비 아이콘과 같은 크기 (목록에서는 더 작게 그림)
MARGIN = 0.06      # 칸 안 여백 비율
KEY_DIST = 110     # 배경 마젠타와 이만큼 가까우면 배경으로 봄 (테두리에서 이어질 때만)
HOLE_DIST = 60     # 테두리와 안 이어져도 이만큼 가까우면 배경 (막힌 구멍)


def near_key(p: tuple, key: tuple) -> bool:
    r, g, b = p[0], p[1], p[2]
    if ((r - key[0]) ** 2 + (g - key[1]) ** 2 + (b - key[2]) ** 2) ** 0.5 < KEY_DIST:
        return True
    # 반짝이 빛과 섞인 밝은 분홍 (초록이 빨강·파랑보다 훨씬 낮음)
    return r > 200 and b > 200 and g < 170


def key_out_cell(cell: Image.Image) -> Image.Image:
    rgba = cell.convert("RGBA")
    px = rgba.load()
    w, h = rgba.size
    key = px[2, 2][:3]
    seen = bytearray(w * h)
    q: deque = deque()
    for x in range(w):
        q.append((x, 0))
        q.append((x, h - 1))
    for y in range(h):
        q.append((0, y))
        q.append((w - 1, y))
    while q:
        x, y = q.popleft()
        i = y * w + x
        if seen[i]:
            continue
        seen[i] = 1
        if not near_key(px[x, y], key):
            continue
        px[x, y] = (0, 0, 0, 0)
        if x > 0:
            q.append((x - 1, y))
        if x < w - 1:
            q.append((x + 1, y))
        if y > 0:
            q.append((x, y - 1))
        if y < h - 1:
            q.append((x, y + 1))
    # 줄 고리 안쪽처럼 막힌 곳: 배경과 거의 같은 진한 마젠타만 지움 (보라 수정은 이보다 멂)
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a and ((r - key[0]) ** 2 + (g - key[1]) ** 2 + (b - key[2]) ** 2) ** 0.5 < HOLE_DIST:
                px[x, y] = (0, 0, 0, 0)
    return rgba


def shrink(cell: Image.Image) -> Image.Image:
    bb = cell.getbbox()
    cell = cell.crop(bb)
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
            else:
                px[x, y] = (r, g, b, 255)
    # 투명과 맞닿은 가장자리의 분홍 번짐만 어두운 테두리색으로
    for y in range(SIZE):
        for x in range(SIZE):
            r, g, b, a = px[x, y]
            if a == 0 or not (r > 190 and b > 190 and g < 120):
                continue
            edge = any(not (0 <= x + dx < SIZE and 0 <= y + dy < SIZE) or px[x + dx, y + dy][3] == 0
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge:
                px[x, y] = (40, 20, 30, 255)
    return small


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    os.makedirs(OUT, exist_ok=True)
    im = Image.open(SRC).convert("RGB")
    cw, ch = im.width // GRID, im.height // GRID
    for n, item_id in enumerate(IDS):
        cx, cy = n % GRID, n // GRID
        cell = im.crop((cx * cw, cy * ch, (cx + 1) * cw, (cy + 1) * ch))
        out = shrink(key_out_cell(cell))
        out.save(os.path.join(OUT, f"item_{item_id}.png"), optimize=True)
        print(item_id, out.getbbox())


if __name__ == "__main__":
    main()
