"""새 캐릭터 그림(TopView 이미지 편집, 2026-11)을 게임용 동작 띠로 가공해서 game/assets/characters/<캐릭터>/에 넣는다.

원본은 01_캐릭터_v2/원본_TopView/<캐릭터>/ (읽기만 함):
  design.png        새 디자인 한 장 (참고용)
  <동작>.png        예전 동작 띠(01_캐릭터/anim_<캐릭터>_<동작>.png)의 프레임을 격자로 늘어놓고 다시 그린 것.
                    격자: 프레임 4개 이상이면 2줄(열 = 올림(n/2)), 3개 이하면 1줄. 배경은 마젠타(#FF00FF).

가공 (프레임마다):
  격자 칸을 잘라 마젠타를 투명으로 → 96px 칸 크기로 줄이기(알파 0/255) →
  서 있는 자세의 키가 모든 동작에서 같도록(서 있기 동작을 예전 키에 맞춘 크기) 띠마다 배율을 정하고, 발밑(몸통 맨 아래 줄 가운데)을 예전 프레임 위치에 맞춤.
  그래서 공격 판정·발밑 원점(sprite_meta.json)·SpriteFrames(.tres)는 그대로 씀.

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_characters.py [--set=cute] fighter [동작 ...]
  --set=cute : 귀여운 그림체(2026-12-05 그래픽 업그레이드)로 다시 그린 원본 01_캐릭터_v2/원본_TopView_cute/<캐릭터>/ 를 씀
  --set=cute_bow elf : 엘프 기본 직업을 칼 대신 활을 든 그림으로 다시 그린 원본(2026-12-08, 레인저 동작 격자의 자세 +
      활 든 엘프 디자인) 01_캐릭터_v2/원본_TopView_cute_bow/elf/ 를 씀
  --set=advance <전직 id ...|all> : 전직 12갈래 그림(원본_TopView_cute/advance/<직업>_<전직 id>/)을
      assets/characters/<전직 id>/ 로. 프레임 수·발밑은 기본 직업 띠를 따르고, base.png(서 있기 첫 프레임)·
      <전직 id>_frames.tres(기본 직업 것을 경로만 바꿔 복사)·sprite_meta.json 항목도 만듦
"""
import json
import math
import re
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
REPO = os.path.dirname(ROOT)
SRC = os.path.join(REPO, "01_캐릭터_v2", "원본_TopView")
OLD = os.path.join(REPO, "01_캐릭터")
OUT = os.path.join(ROOT, "assets", "characters")
CELL = 96
GRID_CELL = 256      # 편집에 넣은 격자 한 칸 (프레임을 2배로 키워 가운데 둠)
GRID_SCALE = 2
KEY_DIST = 150
# 자동 크기 맞춤이 틀린 띠만 손으로 정한 배율 (눈으로 확인해서 서 있기와 키를 맞춤)
SCALE_FIX: dict[tuple[str, str], float] = {
    ("mage", "dashatk_grab"): 1.0,
    ("thief", "dash"): 0.95,
    ("thief", "dashatk_grab"): 0.95,
    ("thief", "special"): 0.95,
    ("squire", "combo12"): 0.75,
    ("squire", "cast"): 0.8,
    ("squire", "hurt"): 0.78,
}
HEIGHT_RANGE = (0.6, 1.6)   # 띠 배율이 이 밖이면 그림이 크게 어긋난 것 — 맞추지 않고 경고
# --set=cute 원본은 투명 배경을 딱딱한 경계로 마젠타에 채운 것이라 번짐이 없음 → 정확한 마젠타만 지우고
# 분홍 번짐 정리는 하지 않음 (느슨하게 지우면 도둑 복면 같은 진짜 보라색에 구멍이 남)
STRICT_KEY = False
# 전직 그림 중 마젠타가 불투명 배경으로 칠해져 와서 가장자리에 분홍 번짐이 남은 띠 (눈으로 확인)
# → 투명과 닿은 분홍 픽셀만 바깥부터 벗겨 냄 (옷 안쪽의 진짜 보라색은 투명과 안 닿아서 남음)
FRINGE_FIX: set[tuple[str, str]] = {
    ("wind_dancer", "dash"), ("rune_breaker", "combo34"), ("shadow_caster", "cast"), ("assassin", "dashatk_grab"),
}
# 다리 사이처럼 투명과 안 닿은 막힌 구멍에 마젠타가 남은 띠 (진짜 보라색이 없는 그림만, 12-08 눈으로 확인)
# → 분홍·자주 픽셀을 어디 있든 모두 지움
HOLE_FIX: set[tuple[str, str]] = {("wind_dancer", "dash")}
HOLE = False          # 지금 가공 중인 띠가 HOLE_FIX인지
FRINGE_PASSES = 6     # 원본 해상도에서 벗겨 낼 최대 겹 수
FRINGE = False        # 지금 가공 중인 띠가 FRINGE_FIX인지


def is_key(r: int, g: int, b: int) -> bool:
    if STRICT_KEY:
        return r >= 245 and g <= 10 and b >= 245
    return ((255 - r) ** 2 + g ** 2 + (255 - b) ** 2) ** 0.5 < KEY_DIST or (r > 140 and b > 140 and g < min(r, b) * 0.6)


def key_out(im: Image.Image) -> Image.Image:
    rgba = im.convert("RGBA")
    px = rgba.load()
    w, h = rgba.size
    for y in range(h):
        for x in range(w):
            r, g, b, _ = px[x, y]
            if is_key(r, g, b):
                px[x, y] = (0, 0, 0, 0)
    if HOLE:
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if a and is_fringe(r, g, b):
                    px[x, y] = (0, 0, 0, 0)
    return peel_fringe(rgba) if FRINGE else rgba


def is_fringe(r: int, g: int, b: int) -> bool:
    """마젠타와 섞인 가장자리 색 (밝은 분홍~진한 자주). 푸른 보라(옷)는 b가 r보다 훨씬 커서 빠짐"""
    return r > g + 60 and b > g + 60 and abs(r - b) < 70 and g < 0.55 * min(r, b)


def peel_fringe(rgba: Image.Image) -> Image.Image:
    from PIL import ImageChops, ImageFilter
    px = rgba.load()
    w, h = rgba.size
    cand = Image.new("L", (w, h))
    cp = cand.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a and is_fringe(r, g, b):
                cp[x, y] = 255
    for _ in range(FRINGE_PASSES):
        hole = rgba.getchannel("A").point(lambda v: 255 if v == 0 else 0).filter(ImageFilter.MaxFilter(3))
        peel = ImageChops.multiply(hole, cand)
        if peel.getbbox() is None:
            break
        alpha = ImageChops.subtract(rgba.getchannel("A"), peel)
        rgba.putalpha(alpha)
        cand = ImageChops.subtract(cand, peel)
    return rgba


def shrink(im: Image.Image, size: tuple[int, int]) -> Image.Image:
    small = im.resize(size, Image.BOX)
    px = small.load()
    for y in range(small.height):
        for x in range(small.width):
            r, g, b, a = px[x, y]
            if a < 128:
                px[x, y] = (0, 0, 0, 0)
            else:
                # 가장자리 분홍 번짐 제거
                if not STRICT_KEY and r > g + 60 and b > g + 60:
                    px[x, y] = (0, 0, 0, 0)
                else:
                    px[x, y] = (r, g, b, 255)
    return small


def despill_edges(im: Image.Image) -> Image.Image:
    """투명과 닿은 가장자리 픽셀의 분홍·보라 번짐을 무채색으로 (옷 안쪽의 진짜 보라색은 건드리지 않음)"""
    if STRICT_KEY and not FRINGE:
        return im
    src = im.copy().load()
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = src[x, y]
            if a == 0 or not (is_fringe(r, g, b) if FRINGE else (r > g + 20 and b > g + 20)):
                continue
            if any(not (0 <= x + dx < w and 0 <= y + dy < h) or src[x + dx, y + dy][3] == 0
                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                v = (r + g + b) // 3
                px[x, y] = (v * 3 // 4, v * 3 // 4, v * 3 // 4, 255)
    return im


def foot_x(im: Image.Image, box: tuple[int, int, int, int]) -> float:
    """발 쪽(아래 12줄) 불투명 픽셀의 가로 가운데"""
    a = im.getchannel("A").load()
    xs = [x for y in range(max(box[1], box[3] - 12), box[3]) for x in range(box[0], box[2]) if a[x, y] > 0]
    return sum(xs) / len(xs) if xs else (box[0] + box[2]) / 2


def body_box(im: Image.Image) -> tuple[int, int, int, int] | None:
    """흩어진 점(불티·잔상 조각)을 빼고 본 몸통 상자: 불투명 픽셀이 3개 이상인 줄·열만"""
    a = im.getchannel("A").load()
    rows = [y for y in range(im.height) if sum(1 for x in range(im.width) if a[x, y] > 0) >= 3]
    cols = [x for x in range(im.width) if sum(1 for y in range(im.height) if a[x, y] > 0) >= 3]
    if not rows or not cols:
        return None
    return (cols[0], rows[0], cols[-1] + 1, rows[-1] + 1)


def place(new: Image.Image, old: Image.Image, scale: float) -> Image.Image:
    nb, ob = body_box(new), body_box(old)
    if nb is None or ob is None:
        return old
    part = new.crop(new.getbbox())
    off_y = nb[3] - new.getbbox()[1]            # 잘라 낸 그림 안에서 몸통 맨 아래 줄
    if abs(scale - 1.0) > 0.02:
        w, h = max(1, round(part.width * scale)), max(1, round(part.height * scale))
        part = shrink(part.resize((w * 4, h * 4), Image.NEAREST), (w, h))
        off_y = round(off_y * scale)
    pb = body_box(part) or (0, 0, part.width, part.height)
    x = round(foot_x(old, ob) - foot_x(part, pb))
    y = ob[3] - off_y          # 몸통 맨 아래 줄을 예전 발밑에
    out = Image.new("RGBA", (CELL, CELL))
    out.paste(part, (x, y), part)   # 칸 밖으로 나가는 부분은 잘림
    return out


def strip_scale(frames: list[Image.Image], olds: list[Image.Image], label: str) -> float:
    """띠 전체에 같은 배율 — 프레임마다 다르면 크기가 출렁임. 프레임별 키 비율의 중앙값"""
    ratios = []
    for f, o in zip(frames, olds):
        nb, ob = body_box(f), body_box(o)
        if nb and ob:
            ratios.append((ob[3] - ob[1]) / max(1, nb[3] - nb[1]))
    if not ratios:
        return 1.0
    ratios.sort()
    r = ratios[len(ratios) // 2]
    if not HEIGHT_RANGE[0] <= r <= HEIGHT_RANGE[1]:
        print(f"  ! {label}: 키 비율이 이상함(×{r:.2f}) — 크기는 그대로 둠")
        return 1.0
    return r


def load_frames(char: str, anim: str, src_dir: str = "") -> tuple[list[Image.Image], list[Image.Image]]:
    """char = 예전 띠·격자 기준 캐릭터, src_dir = 새 그림 폴더 (없으면 SRC/char)"""
    old_strip = Image.open(os.path.join(OLD, f"anim_{char}_{anim}.png")).convert("RGBA")
    n = old_strip.width // CELL
    cols, rows = (math.ceil(n / 2), 2) if n > 3 else (n, 1)
    grid = Image.open(os.path.join(src_dir or os.path.join(SRC, char), f"{anim}.png"))
    if grid.mode == "RGBA":   # GPT Image 2.5는 마젠타 대신 투명 배경(안 보이는 빛 번짐 색이 남음)으로 줌 → 마젠타로 채움
        flat = Image.new("RGB", grid.size, (255, 0, 255))
        flat.paste(grid.convert("RGB"), (0, 0), grid.getchannel("A").point(lambda v: 255 if v >= 128 else 0))
        grid = flat
    grid = grid.convert("RGB")
    cw, ch = grid.width / cols, grid.height / rows
    # 격자 칸 안에서 원래 프레임이 놓였던 영역 (GRID_CELL 안 가운데 CELL*GRID_SCALE)
    inner = CELL * GRID_SCALE / GRID_CELL
    frames, olds = [], []
    for i in range(n):
        cx, cy = (i % cols) * cw, (i // cols) * ch
        pad_x, pad_y = cw * (1 - inner) / 2, ch * (1 - inner) / 2
        cell = grid.crop((round(cx + pad_x), round(cy + pad_y), round(cx + cw - pad_x), round(cy + ch - pad_y)))
        frames.append(shrink(key_out(cell), (CELL, CELL)))
        olds.append(old_strip.crop((i * CELL, 0, i * CELL + CELL, CELL)))
    return frames, olds


def upright_height(frames: list[Image.Image]) -> float | None:
    """서 있는 자세(세로가 가로의 0.9배 이상)인 프레임들의 몸통 키 중앙값 — 띠마다 AI가 그린 크기를 재는 기준"""
    hs = []
    for f in frames:
        b = body_box(f)
        if b and (b[3] - b[1]) >= 0.9 * (b[2] - b[0]):
            hs.append(b[3] - b[1])
    if not hs:
        return None
    hs.sort()
    return hs[len(hs) // 2]


def process(char: str, anim: str, target: float, fallback: float, src_dir: str = "", out_id: str = "") -> None:
    global FRINGE, HOLE
    FRINGE = (out_id, anim) in FRINGE_FIX
    HOLE = (out_id, anim) in HOLE_FIX
    frames, olds = load_frames(char, anim, src_dir)
    # 띠마다 AI가 그린 크기가 조금씩 달라, 서 있는 자세의 키를 서 있기 동작과 같게 맞춤
    h = upright_height(frames)
    scale = target / h if h else fallback
    scale = SCALE_FIX.get((char, anim), scale)
    if not HEIGHT_RANGE[0] <= scale <= HEIGHT_RANGE[1]:
        print(f"  ! {char}/{anim}: 배율이 이상함(×{scale:.2f}) — 서 있기 배율로")
        scale = fallback
    out = Image.new("RGBA", (CELL * len(frames), CELL))
    for i, (f, o) in enumerate(zip(frames, olds)):
        out.paste(despill_edges(place(f, o, scale)), (i * CELL, 0))
    dst = os.path.join(OUT, out_id or char, f"{anim}.png")
    out.save(dst, optimize=True)
    print(f"{out_id or char} {anim}: {len(frames)}프레임, 배율 ×{scale:.2f}")


def advance_classes() -> dict[str, str]:
    """data/class_advance.csv → {전직 id: 기본 직업}"""
    import csv
    with open(os.path.join(ROOT, "data", "class_advance.csv"), encoding="utf-8") as f:
        return {r["id"]: r["class"] for r in csv.DictReader(f)}


def process_advance(adv: str, cls: str) -> None:
    src_dir = os.path.join(SRC, f"{cls}_{adv}")
    os.makedirs(os.path.join(OUT, adv), exist_ok=True)
    anims = sorted(os.path.splitext(f)[0] for f in os.listdir(src_dir) if f.endswith(".png"))
    idle_new, idle_old = load_frames(cls, "idle", src_dir)
    base = strip_scale(idle_new, idle_old, f"{adv}/idle")
    target = (upright_height(idle_new) or 0) * base
    if target <= 0:   # 서 있기 그림이 모두 옆으로 넓은 자세(칼을 든 등)면 기본 직업 게임 그림의 서 있는 키를 기준으로
        strip = Image.open(os.path.join(OUT, cls, "idle.png")).convert("RGBA")
        target = upright_height([strip.crop((i * CELL, 0, i * CELL + CELL, CELL)) for i in range(strip.width // CELL)]) or 64
    print(f"{adv}({cls}): 서 있기 배율 ×{base:.2f}, 서 있는 키 {target:.0f}px")
    for anim in anims:
        process(cls, anim, target, base, src_dir, adv)
    # base.png = 서 있기 첫 프레임 (기본 직업과 같은 규칙)
    Image.open(os.path.join(OUT, adv, "idle.png")).crop((0, 0, CELL, CELL)).save(os.path.join(OUT, adv, "base.png"), optimize=True)
    # SpriteFrames: 기본 직업 것과 프레임 수·순서가 같으므로 경로만 바꿈
    with open(os.path.join(OUT, cls, f"{cls}_frames.tres"), encoding="utf-8") as f:
        tres = f.read()
    tres = tres.replace(f"res://assets/characters/{cls}/", f"res://assets/characters/{adv}/")
    tres = re.sub(r' uid="uid://[^"]*"', "", tres)
    with open(os.path.join(OUT, adv, f"{adv}_frames.tres"), "w", encoding="utf-8", newline="\n") as f:
        f.write(tres)
    # sprite_meta: 발밑은 기본 직업 위치에 맞춰 놓았으므로 같은 값
    meta_path = os.path.join(ROOT, "assets", "sprite_meta.json")
    with open(meta_path, encoding="utf-8") as f:
        meta = json.load(f)
    for key in [k for k in meta if k.startswith(f"characters/{cls}/")]:
        info = dict(meta[key])
        if "sprite_frames" in info:
            info["sprite_frames"] = f"res://assets/characters/{adv}/{adv}_frames.tres"
        meta[key.replace(f"characters/{cls}/", f"characters/{adv}/")] = info
    with open(meta_path, "w", encoding="utf-8") as f:   # prepare_sprites.py와 같은 모양 (이름순, 들여쓰기 1)
        f.write(json.dumps(dict(sorted(meta.items())), ensure_ascii=False, indent=1) + "\n")


def main() -> None:
    global SRC, STRICT_KEY
    args = [a for a in sys.argv[1:] if not a.startswith("--set=")]
    if "--set=advance" in sys.argv[1:]:
        SRC = os.path.join(REPO, "01_캐릭터_v2", "원본_TopView_cute", "advance")
        STRICT_KEY = True
        table = advance_classes()
        for adv in (sorted(table) if not args or args == ["all"] else args):
            process_advance(adv, table[adv])
        return
    for a in sys.argv[1:]:
        if a.startswith("--set="):
            SRC = os.path.join(REPO, "01_캐릭터_v2", "원본_TopView_" + a.split("=", 1)[1])
            STRICT_KEY = True
    char = args[0]
    anims = args[1:] or sorted(os.path.splitext(f)[0] for f in os.listdir(os.path.join(SRC, char)) if not f.startswith("design") and f.endswith(".png"))
    # 기준: 서 있기 동작 — 새 그림 키를 예전 서 있기 키에 맞춘 배율. 다른 동작은 서 있는 자세 키를 그 크기에 맞춤
    # (예전 그림은 동작마다 키가 달라 — 공격 3·4타, 피격이 작음 — 동작을 바꿀 때 크기가 튀었음)
    idle_new, idle_old = load_frames(char, "idle")
    base = strip_scale(idle_new, idle_old, f"{char}/idle")
    target = (upright_height(idle_new) or 0) * base
    print(f"{char}: 서 있기 배율 ×{base:.2f}, 서 있는 키 {target:.0f}px")
    for anim in anims:
        process(char, anim, target, base)


if __name__ == "__main__":
    main()
