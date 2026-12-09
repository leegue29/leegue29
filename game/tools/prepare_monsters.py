"""새 몬스터·보스 그림(TopView 이미지 편집, 2026-11)을 게임용으로 가공해서 game/assets/monsters·bosses/에 덮어쓴다.

원본은 05_몬스터_v2/원본_TopView/ (읽기만 함):
  mobs_<k>.png     몬스터 6마리 격자(3열×2줄, 칸 256px 기준, 가운데 192px에 예전 그림 2배): mob_(6k+1) ~ mob_(6k+6)
                   mobs_0만 배경이 파랑(#0000FF) — 분홍 슬라임(#6)이 마젠타와 겹쳐서. 나머지는 마젠타.
  <보스 이름>.png  보스·정예 한 장 (1024 칸 가운데에 예전 그림을 정수배로 키워 놓고 다시 그린 것)

가공: 배경 투명화 → 예전 크기 칸으로 줄이기(알파 0/255) → 몸통 키를 예전 그림과 같게 → 발밑(맨 아래 줄 가운데)을 예전 위치에.
그래서 판정 크기·발밑 원점(sprite_meta.json)은 그대로 씀.

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_monsters.py [--set=cute]
  --set=cute 이면 05_몬스터_v2/원본_TopView_cute/ 에서 읽음 (귀여운 그림체, 2026-12). 새 그림은 칸을 꽉 채워 칸 전체를 쓰고,
  배경은 정확한 마젠타·파랑만 지움(STRICT_KEY). 그 폴더에 없는 보스 그림은 건너뜀.
  41층 이후 묶음(2026-12-09): mobs_<첫 번호>.png (1248×832, 칸 416px, 예전 그림 3배를 가운데에) → mob_<첫 번호> ~ +5.
  EXTRA_SHEETS에 적힌 것만, 그 폴더에 있을 때만, MOB_LAST 번호까지만 가공.
"""
import os
import sys

from PIL import Image

import prepare_characters as pc   # 투명화·줄이기·몸통 상자·발 위치 함수를 같이 씀

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(os.path.dirname(ROOT), "05_몬스터_v2", "원본_TopView")
MOB_SHEETS = 7
EXTRA_SHEETS = {41: 3, 47: 3, 53: 3, 59: 3}   # 첫 번호: 입력 때 키운 배수
MOB_LAST = 60
BLUE_SHEETS = {0}
BOSSES = ["elite_005F", "elite_015F", "elite_025F", "elite_035F",
          "midboss_goblin_warlord_grog", "midboss_frost_giant_ymir", "boss_green_dragon", "boss_silver_dragon",
          "elite_045F", "elite_055F", "midboss_fire_lord_ignis", "boss_lava_behemoth_magmadon", "boss_red_dragon"]


def key_blue(im: Image.Image) -> Image.Image:
    rgba = im.convert("RGBA")
    px = rgba.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            r, g, b, _ = px[x, y]
            if b > 150 and r < 90 and g < 90:
                px[x, y] = (0, 0, 0, 0)
    return rgba


def fit(new: Image.Image, old: Image.Image, label: str) -> Image.Image:
    """새 그림의 몸통 키를 예전 그림과 같게, 발밑을 예전 위치에"""
    nb, ob = pc.body_box(new), pc.body_box(old)
    if nb is None or ob is None:
        print(f"  ! {label}: 빈 그림 — 예전 그림 유지")
        return old
    scale = (ob[3] - ob[1]) / max(1, nb[3] - nb[1])
    if not 0.5 <= scale <= 1.6:
        print(f"  ! {label}: 크기 차이가 큼(×{scale:.2f}) — 크기는 그대로")
        scale = 1.0
    room = old.width - 4                       # 옆으로 넓은 그림(박쥐 떼 등)이 칸 밖으로 잘리지 않게
    if (nb[2] - nb[0]) * scale > room:
        scale = room / (nb[2] - nb[0])
    return pc.despill_edges(pc.place(new, old, scale))


def drop_specks(im: Image.Image, min_px: int = 2000) -> Image.Image:
    """칸 전체를 쓸 때 옆 칸 그림 끝이 묻어 들어온 조각을 지움: 칸 가장자리에 닿고 min_px 픽셀 미만인 덩어리만
    (가운데 떠 있는 불티·포자 같은 작은 점은 그대로 둠)"""
    a = im.getchannel("A").load()
    w, h = im.size
    seen = bytearray(w * h)
    px = im.load()
    for y0 in range(h):
        for x0 in range(w):
            if seen[y0 * w + x0] or a[x0, y0] == 0:
                continue
            stack, comp = [(x0, y0)], []
            seen[y0 * w + x0] = 1
            while stack:
                x, y = stack.pop()
                comp.append((x, y))
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny * w + nx] and a[nx, ny] > 0:
                        seen[ny * w + nx] = 1
                        stack.append((nx, ny))
            if len(comp) < min_px and any(x in (0, w - 1) or y in (0, h - 1) for x, y in comp):
                for x, y in comp:
                    px[x, y] = (0, 0, 0, 0)
    return im


def old_source(name: str) -> str:
    """예전 그림(기준) — 게임 폴더가 아니라 원본 폴더에서 읽어서 여러 번 돌려도 같은 결과"""
    repo = os.path.dirname(ROOT)
    for folder in ("05_몬스터", "03_보스", "04_중간보스&정예"):
        p = os.path.join(repo, folder, name + ".png")
        if os.path.exists(p):
            return p
    raise FileNotFoundError(name)


def process_cell(src: Image.Image, box: tuple[float, float, float, float], blue: bool, out_path: str, label: str,
                 shrink_to: tuple[int, int] | None = None) -> None:
    old = Image.open(old_source(label)).convert("RGBA")
    cell = src.crop(tuple(round(v) for v in box))
    keyed = key_blue(cell) if blue else pc.key_out(cell)
    if pc.STRICT_KEY:
        keyed = drop_specks(keyed)
    size = old.size
    small = pc.shrink(keyed, shrink_to or size)
    pc.CELL = size[0]          # place()가 쓰는 칸 크기
    out = fit(small, old, label)
    out.save(out_path, optimize=True)


def main() -> None:
    global SRC
    inner = 192 / 256
    for a in sys.argv[1:]:
        if a.startswith("--set="):
            SRC = os.path.join(os.path.dirname(ROOT), "05_몬스터_v2", "원본_TopView_" + a.split("=", 1)[1])
            pc.STRICT_KEY = True
            inner = 1.0
    for k in range(MOB_SHEETS):
        sheet = Image.open(os.path.join(SRC, f"mobs_{k}.png")).convert("RGB")
        cw, ch = sheet.width / 3, sheet.height / 2
        for i in range(6):
            n = k * 6 + i + 1
            if n > 40:
                break
            cx, cy = (i % 3) * cw, (i // 3) * ch
            px, py = cw * (1 - inner) / 2, ch * (1 - inner) / 2
            process_cell(sheet, (cx + px, cy + py, cx + cw - px, cy + ch - py), k in BLUE_SHEETS,
                         os.path.join(ROOT, "assets", "monsters", f"mob_{n:03d}.png"), f"mob_{n:03d}")
        print(f"몬스터 묶음 {k}")
    for first, mag in EXTRA_SHEETS.items():
        path = os.path.join(SRC, f"mobs_{first}.png")
        if not os.path.exists(path):
            continue
        sheet = Image.open(path).convert("RGB")
        cw, ch = sheet.width / 3, sheet.height / 2
        for i in range(6):
            n = first + i
            if n > MOB_LAST:
                break
            cx, cy = (i % 3) * cw, (i // 3) * ch
            # 칸 전체를 1/배수로 줄여 예전 그림과 같은 픽셀 크기로 (그 뒤 몸통 키로 맞춤)
            process_cell(sheet, (cx, cy, cx + cw, cy + ch), False,
                         os.path.join(ROOT, "assets", "monsters", f"mob_{n:03d}.png"), f"mob_{n:03d}",
                         (round(cw / mag), round(ch / mag)))
        print(f"몬스터 묶음 {first}")
    for b in BOSSES:
        path = os.path.join(SRC, f"{b}.png")
        if not os.path.exists(path):
            print(f"  ! {b}: 원본 없음 — 건너뜀")
            continue
        src = Image.open(path).convert("RGB")
        old_path = os.path.join(ROOT, "assets", "bosses", f"{b}.png")
        old = Image.open(old_source(b))
        k = 768 // old.width                      # 입력 때 키운 배수
        side = old.width * k / 1024 * src.width   # 결과 그림에서 예전 그림이 차지한 영역
        # AI가 예전보다 크게 그리는 일이 있어 그림 전체를 쓰고(잘림 방지), 예전 칸과 같은 비율로 줄인 뒤 몸통 키로 맞춤
        full = round(old.width * src.width / side)
        process_cell(src, (0, 0, src.width, src.height), False, old_path, b, (full, full))
        print(f"보스 {b}")


if __name__ == "__main__":
    main()
