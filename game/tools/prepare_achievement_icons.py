"""Steam 업적 아이콘 (2026-12-05): TopView로 만든 시트 1장(5칸×2줄)을 잘라 256×256 PNG 20장을 만든다.

원본 (읽기만 함, 13_스팀스토어/원본_TopView/achievements_<후보>.png, 어두운 갈색 배경 + 칸마다 금색 테두리, AI 생성 — a·b 중 b를 씀):
  1줄: 그린 드래곤 · 실버 드래곤 · 첫 합성 · SSS · 각성
  2줄: 다섯 영웅 · 모두 모였다 · 40층 쉬움 · 보통 · 어려움

가공: 금색 테두리로 칸을 찾음 → 칸마다 가장 큰 정사각형으로 자름 → 256×256 (컬러 = 달성)
→ 같은 그림을 흑백으로 바꾸고 어둡게 (회색 = 미달성).
결과: 13_스팀스토어/완성/achievements/<API 이름>.png, <API 이름>_locked.png  (Steamworks에 올리는 파일, 게임에는 안 넣음)

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_achievement_icons.py [후보 글자, 기본 b]
"""
import os
import sys

from PIL import Image, ImageEnhance, ImageOps

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(GAME)
SRC = os.path.join(ROOT, "13_스팀스토어", "원본_TopView")
OUT = os.path.join(ROOT, "13_스팀스토어", "완성", "achievements")
SIZE = 256
LOCKED_BRIGHTNESS = 0.55   # 미달성 아이콘 밝기
# 시트 순서 (왼쪽 위부터) → Steam API 이름 (웜스파이어_스팀준비.md 3장)
ORDER = ["ACH_DRAGON_GREEN", "ACH_DRAGON_SILVER", "ACH_FIRST_FUSION", "ACH_FIRST_SSS", "ACH_FIRST_AWAKEN",
         "ACH_PARTY_OF_FIVE", "ACH_COLLECT_ALL", "ACH_CLEAR40_EASY", "ACH_CLEAR40_NORMAL", "ACH_CLEAR40_HARD"]


def is_gold(p: tuple) -> bool:
    r, g, b = p[:3]
    return r > 170 and g > 110 and b < 100 and r - b > 110


GAP = 40   # 이보다 짧은 빈틈은 칸 안쪽 (칸 사이 간격은 약 80px)


def spans(flags: list[bool], min_len: int) -> list[tuple[int, int]]:
    """True가 이어진 구간들. GAP보다 짧은 빈틈은 이어 붙이고, 짧은 구간은 버림"""
    out: list[list[int]] = []
    start = None
    for i, f in enumerate(flags + [False]):
        if f and start is None:
            start = i
        elif not f and start is not None:
            if out and start - out[-1][1] < GAP:
                out[-1][1] = i
            else:
                out.append([start, i])
            start = None
    return [(a, b) for a, b in out if b - a >= min_len]


def tiles(im: Image.Image) -> list[tuple[int, int, int, int]]:
    """칸마다 금색 테두리가 있음: 금색 픽셀이 많은 줄·열 구간 = 칸 (배경은 어두운 갈색이라 금색이 없음)"""
    rgb = im.convert("RGB")
    w, h = rgb.size
    px = rgb.load()
    gold = [[is_gold(px[x, y]) for x in range(w)] for y in range(h)]
    row_fill = [sum(line) for line in gold]
    rows = spans([c > 10 for c in row_fill], h // 8)
    out: list[tuple[int, int, int, int]] = []
    for y0, y1 in rows:
        col_fill = [sum(gold[y][x] for y in range(y0, y1)) for x in range(w)]
        for x0, x1 in spans([c > 3 for c in col_fill], w // 16):
            out.append((x0, y0, x1, y1))
    return out


def square(sheet: Image.Image, box: tuple[int, int, int, int]) -> Image.Image:
    """칸을 가운데에 두고 긴 변 길이의 정사각형으로 자름 (칸이 세로로 조금 길어 좌우에 시트 배경이 조금 들어감, 금테는 다 보임)"""
    x0, y0, x1, y1 = box
    side = max(x1 - x0, y1 - y0) + 8
    cx = (x0 + x1) // 2
    cy = (y0 + y1) // 2
    return sheet.convert("RGB").crop((cx - side // 2, cy - side // 2, cx - side // 2 + side, cy - side // 2 + side))


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    pick = sys.argv[1] if len(sys.argv) > 1 else "b"
    sheet = Image.open(os.path.join(SRC, "achievements_%s.png" % pick))
    found = tiles(sheet)
    print("시트", sheet.size, "찾은 칸", len(found), [(b[2] - b[0], b[3] - b[1]) for b in found])
    if len(found) != len(ORDER):
        raise SystemExit("칸 수가 %d개라 멈춤 (10개여야 함)" % len(found))
    os.makedirs(OUT, exist_ok=True)
    for name, box in zip(ORDER, found):
        color = square(sheet, box).resize((SIZE, SIZE), Image.Resampling.LANCZOS)
        color.save(os.path.join(OUT, name + ".png"), optimize=True)
        gray = ImageEnhance.Brightness(ImageOps.grayscale(color)).enhance(LOCKED_BRIGHTNESS).convert("RGB")
        gray.save(os.path.join(OUT, name + "_locked.png"), optimize=True)
        print(name, color.size)


if __name__ == "__main__":
    main()
