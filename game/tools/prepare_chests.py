"""상자 3등급 그림(TopView, 2026-11)을 잘라 game/assets/objects/에 넣는다.

원본은 10_오브젝트/원본_TopView/chests.png (읽기만 함): 3열×2줄, 배경 마젠타.
  열: 일반(나무) / 중급(철테) / 고급(황금)   줄: 닫힘 / 열림
가공: 마젠타 투명화 → 칸마다 그림 상자 찾기 → 닫힌 상자 너비를 WIDTHS에 맞춘 배율로 열린 상자도 같이 줄임
(같은 상자가 열려도 크기가 같게) → 바닥 가운데를 맞춰 같은 크기 캔버스에.

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_chests.py
"""
import os

from PIL import Image

import prepare_characters as pc   # 마젠타 투명화·줄이기·가장자리 정리

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(os.path.dirname(ROOT), "10_오브젝트", "원본_TopView", "chests.png")
OUT = os.path.join(ROOT, "assets", "objects")
NAMES = ["chest_common", "chest_iron", "chest_gold"]
WIDTHS = [30, 32, 36]   # 게임 화면에서 닫힌 상자 너비(px). 캐릭터 키 64~80px 기준


def largest_blob(im: Image.Image) -> Image.Image:
    """가장 큰 덩어리만 남김 — 옆 줄 상자의 뚜껑 끝이 칸 경계를 넘어 들어온 조각을 지움 (반짝임 조각도 큰 덩어리 근처만)"""
    a = im.getchannel("A").load()
    w, h = im.size
    seen = bytearray(w * h)
    best: list[int] = []
    for sy in range(h):
        for sx in range(w):
            if a[sx, sy] == 0 or seen[sy * w + sx]:
                continue
            stack, blob = [(sx, sy)], []
            seen[sy * w + sx] = 1
            while stack:
                x, y = stack.pop()
                blob.append(y * w + x)
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny * w + nx] and a[nx, ny] > 0:
                        seen[ny * w + nx] = 1
                        stack.append((nx, ny))
            if len(blob) > len(best):
                best = blob
    keep = set(best)
    out = im.copy()
    px = out.load()
    bx0 = min(i % w for i in best); bx1 = max(i % w for i in best)
    by0 = min(i // w for i in best); by1 = max(i // w for i in best)
    for y in range(h):
        for x in range(w):
            if a[x, y] and (y * w + x) not in keep and not (bx0 - 20 <= x <= bx1 + 20 and by0 - 20 <= y <= by1):
                px[x, y] = (0, 0, 0, 0)
    return out


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    sheet = Image.open(SRC).convert("RGB")
    cw, ch = sheet.width / 3, sheet.height / 2
    for col, name in enumerate(NAMES):
        cells = []
        for row in range(2):
            cell = sheet.crop((round(col * cw), round(row * ch), round((col + 1) * cw), round((row + 1) * ch)))
            keyed = largest_blob(pc.key_out(cell))
            cells.append(keyed.crop(keyed.getbbox()))
        scale = WIDTHS[col] / cells[0].width
        for row, part in enumerate(cells):
            w, h = max(1, round(part.width * scale)), max(1, round(part.height * scale))
            small = pc.despill_edges(pc.shrink(part, (w, h)))
            box = small.getbbox()
            small = small.crop(box) if box else small
            dst = os.path.join(OUT, name + ("_open" if row else "") + ".png")
            small.save(dst, optimize=True)
            print(f"{name}{'_open' if row else ''}: {small.size}")


if __name__ == "__main__":
    main()
