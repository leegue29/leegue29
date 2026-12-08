"""TopView로 만든 아이콘 시트를 잘라 game/assets/ui/에 넣는다.

원본은 09_UI/원본_TopView/ (읽기만 함):
  icons_<직업>.png  스킬 아이콘 6칸(3열×2줄): skill_1, skill_2, skill_3 / skill_4, ultimate, passive
  icons_items.png   아이템 6칸: 체력 포션, 마나 포션, 금화 / 상자, 열쇠, 해독 포션

가공: 칸마다 배경보다 밝은 부분의 테두리 상자를 찾음 → 스킬은 금테 안쪽만 정사각형으로 잘라 SIZE로 줄임,
아이템은 배경을 투명으로 바꿔 정사각형으로 줄임.

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_icons.py [--set=advance]
  --set=advance : 전직 스킬 아이콘(2026-12-08)만. 원본 icons_advance_<직업>.png 8칸(4열×2줄) —
      윗줄 = 갈래 A, 아랫줄 = 갈래 B, 각 줄은 data/advance_skills.csv 순서(상위 스킬 2 → 필살기 → 전직 패시브)
"""
import csv
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(os.path.dirname(ROOT), "09_UI", "원본_TopView")
OUT = os.path.join(ROOT, "assets", "ui")
SIZE = 44             # HUD에서는 22px로 그림 (2배로 저장해 줄일 때 부드럽게)
FRAME_INSET = 0.05    # 금테 잘라내는 비율
BG_GATE = 40          # 배경(거의 검정)보다 이만큼 밝으면 그림으로 봄
CELL_ORDER = ["skill_1", "skill_2", "skill_3", "skill_4", "ultimate", "passive"]
ITEM_ORDER = ["potion", "mana_potion", "gold", "chest", "key", "antidote"]


def cells(img: Image.Image, cols: int = 3) -> list[tuple[int, int, int, int]]:
    w, h = img.size
    return [(c * w // cols, r * h // 2, (c + 1) * w // cols, (r + 1) * h // 2) for r in range(2) for c in range(cols)]


def advance_ids() -> dict[str, list[str]]:
    """직업 → [갈래 A 스킬 4개, 갈래 B 스킬 4개] (기본 공격 교체는 아이콘 없음)"""
    branch: dict[str, tuple[str, str]] = {}
    with open(os.path.join(ROOT, "data", "class_advance.csv"), encoding="utf-8") as f:
        for row in csv.DictReader(f):
            branch[row["id"]] = (row["class"], row["branch"])
    rows: dict[tuple[str, str], list[str]] = {}
    with open(os.path.join(ROOT, "data", "advance_skills.csv"), encoding="utf-8") as f:
        for row in csv.DictReader(f):
            if row["slot"] != "basic":
                rows.setdefault(branch[row["advance"]], []).append(row["id"])
    out: dict[str, list[str]] = {}
    for (cls, br), ids in sorted(rows.items()):
        assert len(ids) == 4, (cls, br, ids)
        out.setdefault(cls, []).extend(ids)   # A 다음 B (sorted)
    return out


def main_advance() -> None:
    for cls, ids in advance_ids().items():
        sheet = Image.open(os.path.join(SRC, f"icons_advance_{cls}.png")).convert("RGB")
        for sid, cell in zip(ids, cells(sheet, 4)):
            icon = sheet.crop(square(content_box(sheet, cell), FRAME_INSET)).resize((SIZE, SIZE), Image.LANCZOS)
            icon.save(os.path.join(OUT, "skills", sid + ".png"))
            print(f"{cls} → skills/{sid}.png")


def content_box(img: Image.Image, cell: tuple[int, int, int, int]) -> tuple[int, int, int, int]:
    part = img.crop(cell).convert("L").point(lambda v: 255 if v > BG_GATE else 0)
    box = part.getbbox()
    assert box, f"빈 칸: {cell}"
    return (cell[0] + box[0], cell[1] + box[1], cell[0] + box[2], cell[1] + box[3])


def square(box: tuple[int, int, int, int], inset: float) -> tuple[int, int, int, int]:
    x0, y0, x1, y1 = box
    side = min(x1 - x0, y1 - y0) * (1.0 - inset * 2)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    return (round(cx - side / 2), round(cy - side / 2), round(cx + side / 2), round(cy + side / 2))


def skill_ids() -> dict[str, dict[str, str]]:
    ids: dict[str, dict[str, str]] = {}
    with open(os.path.join(ROOT, "data", "skills.csv"), encoding="utf-8") as f:
        for row in csv.DictReader(f):
            ids.setdefault(row["class"], {})[row["slot"]] = row["id"]
    return ids


def make_transparent(img: Image.Image) -> Image.Image:
    rgba = img.convert("RGBA")
    px = rgba.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            r, g, b, _ = px[x, y]
            m = max(r, g, b)
            if m <= BG_GATE:
                px[x, y] = (r, g, b, 0)
            elif m < BG_GATE * 2:   # 가장자리 부드럽게
                px[x, y] = (r, g, b, int(255 * (m - BG_GATE) / BG_GATE))
    return rgba


def main() -> None:
    os.makedirs(os.path.join(OUT, "skills"), exist_ok=True)
    if "--set=advance" in sys.argv[1:]:
        main_advance()
        return
    for cls, slots in skill_ids().items():
        sheet = Image.open(os.path.join(SRC, f"icons_{cls}.png")).convert("RGB")
        for slot, cell in zip(CELL_ORDER, cells(sheet)):
            icon = sheet.crop(square(content_box(sheet, cell), FRAME_INSET)).resize((SIZE, SIZE), Image.LANCZOS)
            icon.save(os.path.join(OUT, "skills", slots[slot] + ".png"))
            print(f"{cls} {slot} → skills/{slots[slot]}.png")
    sheet = Image.open(os.path.join(SRC, "icons_items.png")).convert("RGB")
    for name, cell in zip(ITEM_ORDER, cells(sheet)):
        x0, y0, x1, y1 = content_box(sheet, cell)
        side = max(x1 - x0, y1 - y0) + 8
        cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
        part = make_transparent(sheet.crop((cx - side // 2, cy - side // 2, cx + side // 2, cy + side // 2)))
        part.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))
        print(f"아이템 {name}.png")


if __name__ == "__main__":
    main()
