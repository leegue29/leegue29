"""옛 도트 동작을 새 그림의 자세 참고 시트로 묶음 (한 장에 여러 동작 → 크레딧 절약)
실행: python tools/make_pose_sheets.py <출력 폴더> [캐릭터 id ...]
"""
import sys
from pathlib import Path

from PIL import Image

CHARS = Path(__file__).resolve().parents[1] / "assets" / "characters"
# 시트: (열, [동작, ...]) — prepare_hd.py의 SHEETS와 같은 순서
SHEETS = {
    "s1": (4, ["walk", "idle"]), "s2": (3, ["combo12", "dash"]), "s3": (3, ["heavy", "cast"]),
    "s4": (4, ["combo34", "dashatk_grab"]), "s5": (4, ["jump", "hurt"]), "s6": (4, ["end", "special"]), "s7": (3, ["guard_dodge"]),
}
SIZE = 116   # 옛 96칸 둘레에 여백을 둠
UP = 4


def main() -> None:
    out = Path(sys.argv[1])
    for cid in sys.argv[2:]:
        for sheet, (cols, motions) in SHEETS.items():
            frames = []
            for m in motions:
                im = Image.open(CHARS / cid / f"{m}.png").convert("RGBA")
                frames += [im.crop((x, 0, x + 96, 96)) for x in range(0, im.width, 96)]
            page = Image.new("RGB", (cols * SIZE, -(-len(frames) // cols) * SIZE), (255, 0, 255))
            for i, f in enumerate(frames):
                page.paste(f, (i % cols * SIZE + 10, i // cols * SIZE + 14), f)
            page.resize((page.width * UP, page.height * UP), Image.NEAREST).save(out / f"{cid}_{sheet}.png")


if __name__ == "__main__":
    main()
