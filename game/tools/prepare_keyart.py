"""직업 키아트(01_캐릭터/keyart_<직업>.png, 832×1248)를 직업 선택 화면용으로 줄여 game/assets/ui/keyart/에 넣는다.

원본은 읽기만 함. 게임은 텍스처 필터가 Nearest라 화면에서 줄이면 깨지므로, 여기서 화면 크기(SIZE)로 미리 곱게 줄여 1:1로 그린다.

전직 키아트(2026-12-08, 필살기 컷인·정보창용): 01_캐릭터_v2/원본_TopView_keyart/<id>.png (TopView 이미지 편집, 2:3)
 - 전직 12갈래 id(blademaster 등) → keyart/<id>.png
 - 이 폴더에 직업 이름(elf 등)이 있으면 01_캐릭터 원본 대신 그것을 씀 (엘프는 활 든 그림)

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_keyart.py
"""
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(os.path.dirname(ROOT), "01_캐릭터")
SRC_NEW = os.path.join(os.path.dirname(ROOT), "01_캐릭터_v2", "원본_TopView_keyart")
OUT = os.path.join(ROOT, "assets", "ui", "keyart")
CLASSES = ["fighter", "paladin", "elf", "dwarf", "mage", "thief"]
ADVANCES = ["blademaster", "warlord", "crusader", "saint_guardian", "ranger", "wind_dancer",
            "bombardier", "rune_breaker", "archmage", "time_weaver", "assassin", "shadow_caster"]
SIZE = (192, 288)   # 640×360 화면에서 그리는 크기 (원본과 같은 2:3)


def fit(im: Image.Image) -> Image.Image:
    """2:3이 아니면 가운데를 2:3으로 자른 뒤 줄임."""
    w, h = im.size
    tw = round(h * SIZE[0] / SIZE[1])
    if tw < w:
        x = (w - tw) // 2
        im = im.crop((x, 0, x + tw, h))
    elif tw > w:
        th = round(w * SIZE[1] / SIZE[0])
        y = (h - th) // 2
        im = im.crop((0, y, w, y + th))
    return im.resize(SIZE, Image.Resampling.LANCZOS)


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for c in CLASSES + ADVANCES:
        src = os.path.join(SRC_NEW, f"{c}.png")
        if not os.path.exists(src):
            src = os.path.join(SRC, f"keyart_{c}.png")
        if not os.path.exists(src):
            print("없음:", c)
            continue
        small = fit(Image.open(src).convert("RGB"))
        small.save(os.path.join(OUT, f"{c}.png"), optimize=True)
        print(c, small.size)


if __name__ == "__main__":
    main()
