"""HUD 프로필(얼굴) 그림을 캐릭터 기본 그림에서 잘라 만든다.

원본: game/assets/characters/<캐릭터>/base.png (96×96, 이미 게임에 쓰는 그림 — 새로 그리지 않음)
결과: game/assets/ui/portraits/<캐릭터>.png (SIZE×SIZE, 투명 배경)
머리 찾기: 맨 위 불투명 줄부터 HEAD_ROWS 줄 안의 불투명 픽셀 x 중앙값(지팡이·무기 끝은 가늘어서 영향이 적음).
픽셀 그림이라 확대·축소하지 않고 그대로 자른다.

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_portraits.py [--skip-thin] [캐릭터·전직 id ...]   (없으면 전부)
  전직 12갈래:  python tools/prepare_portraits.py --skip-thin archmage assassin ... (지팡이 끝을 머리로 보지 않음)
"""
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(ROOT, "assets", "characters")
OUT = os.path.join(ROOT, "assets", "ui", "portraits")
SIZE = 28          # 잘라 낼 정사각형 한 변 (px)
TOP_PAD = 2        # 머리 위 여백
HEAD_ROWS = 14     # 머리 가운데를 찾을 때 볼 줄 수
HEAD_MIN_W = 8     # --skip-thin일 때 머리 맨 위로 칠 줄의 최소 불투명 픽셀 수
SKIP_THIN = False


def head_box(im: Image.Image) -> tuple[int, int, int, int]:
    a = im.getchannel("A")
    w, h = im.size
    px = a.load()
    # --skip-thin: 맨 위 줄을 불투명 픽셀이 HEAD_MIN_W개 이상인 줄로 (지팡이·창끝이 머리 위로 솟은 전직 그림용)
    first = next(y for y in range(h) if any(px[x, y] > 0 for x in range(w)))
    top = next((y for y in range(h) if sum(1 for x in range(w) if px[x, y] > 0) >= HEAD_MIN_W), first) if SKIP_THIN else first
    xs = [x for y in range(top, min(h, top + HEAD_ROWS)) for x in range(w) if px[x, y] > 0]
    xs.sort()
    cx = xs[len(xs) // 2]
    left = max(0, min(w - SIZE, cx - SIZE // 2))
    y0 = max(0, top - TOP_PAD)
    return left, y0, left + SIZE, y0 + SIZE


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    global SKIP_THIN
    SKIP_THIN = "--skip-thin" in sys.argv
    only = [a for a in sys.argv[1:] if not a.startswith("--")]
    for c in sorted(os.listdir(SRC)):
        if only and c not in only:
            continue
        src = os.path.join(SRC, c, "base.png")
        if not os.path.exists(src):
            continue
        im = Image.open(src).convert("RGBA")
        im.crop(head_box(im)).save(os.path.join(OUT, f"{c}.png"), optimize=True)
        print(c)


if __name__ == "__main__":
    main()
