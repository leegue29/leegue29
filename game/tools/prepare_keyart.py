"""직업 키아트(01_캐릭터/keyart_<직업>.png, 832×1248)를 직업 선택 화면용으로 줄여 game/assets/ui/keyart/에 넣는다.

원본은 읽기만 함. 게임은 텍스처 필터가 Nearest라 화면에서 줄이면 깨지므로, 여기서 화면 크기(SIZE)로 미리 곱게 줄여 1:1로 그린다.

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_keyart.py
"""
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(os.path.dirname(ROOT), "01_캐릭터")
OUT = os.path.join(ROOT, "assets", "ui", "keyart")
CLASSES = ["fighter", "paladin", "elf", "dwarf", "mage", "thief"]
SIZE = (192, 288)   # 640×360 화면에서 그리는 크기 (원본과 같은 2:3)


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    for c in CLASSES:
        im = Image.open(os.path.join(SRC, f"keyart_{c}.png")).convert("RGB")
        small = im.resize(SIZE, Image.Resampling.LANCZOS)
        small.save(os.path.join(OUT, f"{c}.png"), optimize=True)
        print(c, small.size)


if __name__ == "__main__":
    main()
