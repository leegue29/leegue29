"""층 오브젝트 8종 그림(TopView, 2026-12-05)을 잘라 game/assets/objects/에 넣는다.

원본은 10_오브젝트/원본_TopView/objects_<후보>.png (읽기만 함, AI 생성, a·b 중 b를 씀): 4열×2줄.
  마젠타 배경을 부탁했지만 검은 배경 + 은은한 빛 번짐으로 나와서, 칸 가장자리에서 이어진 어두운 픽셀을 지움(key_dark).
  1줄: 화약통 · 불타는 수레 · 감옥 우리 · 눈더미
  2줄: 독침 둥지 · 모닥불 장작(불 없음) · 가시 함정 · 실종 주민의 흔적(짐 꾸러미)
가공: 검은 배경 투명화 → 칸마다 작은 얼룩(SPECK 픽셀 미만 덩어리) 지움 → 그림 상자로 자름
→ 게임 화면 너비 WIDTHS(px)에 맞춰 줄이고 가장자리 분홍 번짐 정리. 발밑 가운데가 원점이 되게 그림 아래쪽에 여백 없음.

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_objects.py [후보 글자, 기본 b]
"""
import os
import sys

from PIL import Image, ImageFilter

import prepare_characters as pc   # 마젠타 투명화·줄이기·가장자리 정리

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC_DIR = os.path.join(os.path.dirname(ROOT), "10_오브젝트", "원본_TopView")
OUT = os.path.join(ROOT, "assets", "objects")
COLS, ROWS = 4, 2
NAMES = ["barrel", "cart", "cage", "snow_mound", "nest", "campfire", "trap", "trace"]
# 게임 화면 너비(px). 캐릭터 키 64~80px, 상자 30~36px 기준. 맞는 칸(tuning breakables size)보다 조금 크게
WIDTHS = {"barrel": 22, "cart": 46, "cage": 34, "snow_mound": 36, "nest": 36, "campfire": 40, "trap": 30, "trace": 28}
SPECK = 400   # 원본 픽셀 수가 이보다 적은 덩어리는 칸 경계에 걸친 조각·티끌로 보고 지움
DARK = 28     # 칸 가장자리에서 이어진, 가장 밝은 채널이 이 값보다 어두운 픽셀 = 배경
GLOW = 160    # 이보다 어둡고 주변이 매끈하면(SMOOTH) 빛 번짐으로 보고 같이 지움 (그림은 픽셀 결이 거칠어 남음)
SMOOTH = 14


def key_dark(im: Image.Image) -> Image.Image:
    """칸 네 변에서 시작해 배경(아주 어두움)·빛 번짐(조금 밝지만 매끈함)을 따라 퍼지며 투명하게. 그림 안쪽은 바깥과 이어지지 않으면 남음"""
    rgba = im.convert("RGBA")
    px = rgba.load()
    w, h = rgba.size
    edge = im.convert("L").filter(ImageFilter.FIND_EDGES).filter(ImageFilter.MaxFilter(5)).load()
    seen = bytearray(w * h)
    stack = [(x, y) for x in range(w) for y in (0, h - 1)] + [(x, y) for y in range(h) for x in (0, w - 1)]
    while stack:
        x, y = stack.pop()
        if not (0 <= x < w and 0 <= y < h) or seen[y * w + x]:
            continue
        seen[y * w + x] = 1
        r, g, b, _ = px[x, y]
        v = max(r, g, b)
        if v >= DARK and not (v < GLOW and edge[x, y] < SMOOTH):
            continue
        px[x, y] = (0, 0, 0, 0)
        stack.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    return rgba


def drop_specks(im: Image.Image) -> Image.Image:
    a = im.getchannel("A").load()
    w, h = im.size
    seen = bytearray(w * h)
    out = im.copy()
    px = out.load()
    for sy in range(h):
        for sx in range(w):
            if a[sx, sy] == 0 or seen[sy * w + sx]:
                continue
            stack, blob = [(sx, sy)], []
            seen[sy * w + sx] = 1
            while stack:
                x, y = stack.pop()
                blob.append((x, y))
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny * w + nx] and a[nx, ny] > 0:
                        seen[ny * w + nx] = 1
                        stack.append((nx, ny))
            if len(blob) < SPECK:
                for x, y in blob:
                    px[x, y] = (0, 0, 0, 0)
    return out


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    pick = sys.argv[1] if len(sys.argv) > 1 else "b"
    sheet = Image.open(os.path.join(SRC_DIR, "objects_%s.png" % pick)).convert("RGB")
    os.makedirs(OUT, exist_ok=True)
    cw, ch = sheet.width / COLS, sheet.height / ROWS
    for i, name in enumerate(NAMES):
        col, row = i % COLS, i // COLS
        cell = sheet.crop((round(col * cw), round(row * ch), round((col + 1) * cw), round((row + 1) * ch)))
        part = drop_specks(key_dark(cell))
        part = part.crop(part.getbbox())
        scale = WIDTHS[name] / part.width
        small = pc.despill_edges(pc.shrink(part, (WIDTHS[name], max(1, round(part.height * scale)))))
        box = small.getbbox()
        small = small.crop(box) if box else small
        small.save(os.path.join(OUT, name + ".png"), optimize=True)
        print(name, small.size)


if __name__ == "__main__":
    main()
