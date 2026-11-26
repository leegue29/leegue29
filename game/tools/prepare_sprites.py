"""원본 그림(01~06 폴더) → game/assets/ 게임용 그림 가공기.

사용법 (game 폴더에서):
    python tools/prepare_sprites.py            # 전체
    python tools/prepare_sprites.py --only characters monsters

하는 일
- 원본 폴더의 1배 크기 PNG만 읽음 (_x2/_x3/_x4/_x8, master, preview, 원본/ 은 건너뜀). 원본은 고치지 않음.
- 점검: RGBA인지, 칸 크기로 나눠떨어지는지, 색 수, 발밑 높이가 프레임마다 같은지.
- 정리: 반투명 픽셀을 0/255로 맞춤, 프레임 가장자리에 붙은 작은 조각(옆 프레임에서 넘어온 찌꺼기) 지움.
- 원본이 정해진 크기보다 크면(AI '가짜 픽셀') 격자 크기를 찾아 Nearest로 줄이고 색 수를 줄임.
- 캐릭터 동작 띠(anim_*)를 프레임으로 잘라 SpriteFrames(.tres)로 묶음 (12fps).
- assets/sprite_meta.json: 그림별 칸 크기·발밑 위치(원점) 기록.
- AI_사용목록.md 표를 다시 만듦 (스팀 공시용).
필요: pip install pillow
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from pathlib import Path

try:
    from PIL import Image
except ImportError:
    sys.exit("Pillow가 필요해요: python -m pip install pillow")

GAME_DIR = Path(__file__).resolve().parent.parent
SRC_DIR = GAME_DIR.parent
ASSETS = GAME_DIR / "assets"

CHAR_CELL = 96          # 캐릭터 동작 띠 1칸 크기
MAX_COLORS = 64         # 넘으면 색 줄이기
ISLAND_MAX = 40         # 가장자리에 붙은 이보다 작은 조각은 찌꺼기로 봄
FPS = 12.0
LOOP_ANIMS = {"idle", "walk", "dash"}
ANIM_CONFIG_PATH = Path(__file__).resolve().parent / "anim_config.json"
ANIM_CONFIG: dict = json.loads(ANIM_CONFIG_PATH.read_text(encoding="utf-8")) if ANIM_CONFIG_PATH.exists() else {}
SKIP_RE = re.compile(r"_(x\d+|master|preview|src)\.png$", re.IGNORECASE)

AI_TOOL = "TOPVIEW · GPT Image 2"
ai_rows: list[tuple[str, str, str]] = []   # (게임 파일, 원본 파일, 종류)
warnings: list[str] = []
meta: dict[str, dict] = {}


def warn(msg: str) -> None:
    warnings.append(msg)
    print("  ! " + msg)


def rel_game(p: Path) -> str:
    return p.relative_to(GAME_DIR).as_posix()


def rel_src(p: Path) -> str:
    return p.relative_to(SRC_DIR).as_posix()


# ---------------------------------------------------------------- 픽셀 처리

def binarize_alpha(im: Image.Image) -> Image.Image:
    r, g, b, a = im.split()
    a = a.point(lambda v: 255 if v >= 128 else 0)
    return Image.merge("RGBA", (r, g, b, a))


def detect_grid(im: Image.Image) -> int:
    """'가짜 픽셀' 그림의 실제 픽셀 한 칸 크기를 추정 (가로 색 바뀜 간격의 최빈값)."""
    px = im.convert("RGB").load()
    runs: Counter = Counter()
    w, h = im.size
    for y in range(0, h, max(1, h // 64)):
        run = 1
        for x in range(1, w):
            if px[x, y] == px[x - 1, y]:
                run += 1
            else:
                runs[run] += 1
                run = 1
    for size, _ in runs.most_common():
        if size >= 2:
            return size
    return 1


def downscale_fake_pixels(im: Image.Image, target_h: int) -> Image.Image:
    grid = detect_grid(im)
    w, h = im.size
    if grid > 1:
        im = im.resize((w // grid, h // grid), Image.NEAREST)
    if im.height != target_h:
        scale = target_h / im.height
        im = im.resize((max(1, round(im.width * scale)), target_h), Image.NEAREST)
    return im


def reduce_colors(im: Image.Image, max_colors: int) -> Image.Image:
    alpha = im.getchannel("A")
    rgb = im.convert("RGB").quantize(colors=max_colors, method=Image.Quantize.MEDIANCUT).convert("RGB")
    out = rgb.convert("RGBA")
    out.putalpha(alpha)
    return out


def remove_edge_islands(frame: Image.Image) -> int:
    """프레임 좌우 가장자리에 닿은 작은 조각을 지우고, 지운 픽셀 수를 돌려줌."""
    w, h = frame.size
    a = frame.getchannel("A").load()
    seen = [[False] * h for _ in range(w)]
    comps: list[list[tuple[int, int]]] = []
    for sx in range(w):
        for sy in range(h):
            if seen[sx][sy] or a[sx, sy] == 0:
                continue
            stack = [(sx, sy)]
            seen[sx][sy] = True
            comp = []
            while stack:
                x, y = stack.pop()
                comp.append((x, y))
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < w and 0 <= ny < h and not seen[nx][ny] and a[nx, ny] != 0:
                            seen[nx][ny] = True
                            stack.append((nx, ny))
            comps.append(comp)
    if len(comps) <= 1:
        return 0
    biggest = max(len(c) for c in comps)
    removed = 0
    px = frame.load()
    for comp in comps:
        if len(comp) == biggest or len(comp) > ISLAND_MAX:
            continue
        if any(x <= 1 or x >= w - 2 for x, _ in comp):
            for x, y in comp:
                px[x, y] = (0, 0, 0, 0)
            removed += len(comp)
    return removed


def frame_bottom(frame: Image.Image) -> int | None:
    bb = frame.getchannel("A").getbbox()
    return bb[3] if bb else None


def load_rgba(path: Path) -> Image.Image | None:
    im = Image.open(path)
    if im.mode != "RGBA":
        warn(f"투명 PNG가 아님 ({im.mode}): {rel_src(path)}")
        im = im.convert("RGBA")
    return im


def scale_frame(frame: Image.Image, scale: float, foot: tuple[int, int]) -> Image.Image:
    """발밑(foot)을 기준으로 프레임을 Nearest로 키우거나 줄임. 칸 밖은 잘림."""
    w, h = frame.size
    big = frame.resize((round(w * scale), round(h * scale)), Image.NEAREST)
    out = Image.new("RGBA", (w, h))
    out.paste(big, (round(foot[0] - foot[0] * scale), round(foot[1] - foot[1] * scale)))
    return out


def process_sprite(src: Path, dst: Path, cell: int, kind: str, scale: float = 1.0) -> dict | None:
    """띠(가로로 이어진 프레임) 또는 한 장짜리 스프라이트를 정리해 저장."""
    im = load_rgba(src)
    if im is None:
        return None
    if im.height != cell:
        if im.height > cell * 2:
            warn(f"원본이 큼({im.size}) → 격자 맞춰 축소: {rel_src(src)}")
            im = downscale_fake_pixels(im, cell)
        else:
            warn(f"칸 높이가 {cell}이 아님({im.size}): {rel_src(src)}")
            cell = im.height
    if im.width % cell != 0:
        warn(f"가로 {im.width}가 칸 {cell}로 나눠떨어지지 않음: {rel_src(src)}")
    im = binarize_alpha(im)
    colors = len(im.convert("RGB").getcolors(1 << 24) or [])
    if colors > MAX_COLORS:
        warn(f"색 {colors}개 → {MAX_COLORS}개로 줄임: {rel_src(src)}")
        im = reduce_colors(im, MAX_COLORS)

    n = max(1, im.width // cell)
    removed = 0
    clipped: list[int] = []
    bottoms: list[int | None] = []
    for i in range(n):
        box = (i * cell, 0, (i + 1) * cell, cell)
        fr = im.crop(box)
        if n > 1:
            removed += remove_edge_islands(fr)
            im.paste(fr, box)
        bottoms.append(frame_bottom(fr))
        if n > 1:
            a = fr.getchannel("A")
            edge = sum(1 for y in range(cell) for x in (0, cell - 1) if a.getpixel((x, y)))
            if edge >= 3:
                clipped.append(i)
    if removed:
        print(f"  · 가장자리 찌꺼기 {removed}px 지움: {src.name}")
    if clipped:
        warn(f"프레임 {clipped}의 그림이 칸({cell}px) 밖으로 잘림: {src.name}")

    valid = [b for b in bottoms if b is not None]
    foot_y = Counter(valid).most_common(1)[0][0] if valid else cell
    if scale != 1.0:
        for i in range(n):
            box = (i * cell, 0, (i + 1) * cell, cell)
            im.paste(scale_frame(im.crop(box), scale, (cell // 2, foot_y)), box)
        print(f"  · 크기 ×{scale} (발밑 기준): {src.name}")
    odd = [i for i, b in enumerate(bottoms) if b is not None and abs(b - foot_y) > 4]
    if odd and kind == "character" and not any(k in src.stem for k in ("jump", "heavy", "end", "hurt")):
        warn(f"발밑 높이가 다른 프레임 {odd}: {src.name}")

    dst.parent.mkdir(parents=True, exist_ok=True)
    im.save(dst, optimize=True)
    ai_rows.append((rel_game(dst), rel_src(src), kind))
    return {"cell": cell, "frames": n, "foot": [cell // 2, foot_y], "colors": min(colors, MAX_COLORS)}


# ---------------------------------------------------------------- SpriteFrames

def build_anim_list(char: str, strips: dict[str, tuple[Path, int, int]]) -> list[tuple[str, str, list[int], bool]]:
    """띠 목록 + anim_config slices → (동작 이름, 띠 이름, 프레임 번호들, 반복) 목록"""
    slices: dict = ANIM_CONFIG.get(char, {}).get("slices", {})
    used_strips = {s[0] for s in slices.values()}
    result: list[tuple[str, str, list[int], bool]] = []
    for name, (strip, start, end, loop) in slices.items():
        if strip not in strips:
            warn(f"{char}: 나눌 띠 '{strip}'이 없음 ({name})")
            continue
        n = strips[strip][1]
        if end >= n:
            warn(f"{char}: {name}의 끝 프레임 {end}가 띠 길이 {n}를 넘음")
            end = n - 1
        result.append((name, strip, list(range(start, end + 1)), bool(loop)))
    for strip, (_, n, _) in strips.items():
        if strip not in used_strips:
            result.append((strip, strip, list(range(n)), strip in LOOP_ANIMS))
    return sorted(result)


def write_sprite_frames(char: str, strips: dict[str, tuple[Path, int, int]]) -> tuple[Path, int]:
    """strips: 띠 이름 → (그림 경로, 프레임 수, 칸 크기)"""
    ext_lines, sub_lines, anim_blocks = [], [], []
    ext_ids: dict[str, str] = {}
    for idx, (strip, (png, _, _)) in enumerate(sorted(strips.items()), start=1):
        ext_ids[strip] = f"{idx}_{strip}"
        ext_lines.append(f'[ext_resource type="Texture2D" path="res://{rel_game(png)}" id="{ext_ids[strip]}"]')
    made: set[str] = set()
    anims = build_anim_list(char, strips)
    for anim, strip, indices, loop in anims:
        cell = strips[strip][2]
        frames = []
        for i in indices:
            sid = f"AtlasTexture_{strip}_{i}"
            if sid not in made:
                made.add(sid)
                sub_lines.append(
                    f'[sub_resource type="AtlasTexture" id="{sid}"]\n'
                    f'atlas = ExtResource("{ext_ids[strip]}")\n'
                    f"region = Rect2({i * cell}, 0, {cell}, {cell})\n"
                )
            frames.append(f'{{"duration": 1.0, "texture": SubResource("{sid}")}}')
        anim_blocks.append(
            "{\n"
            f'"frames": [{", ".join(frames)}],\n'
            f'"loop": {"true" if loop else "false"},\n'
            f'"name": &"{anim}",\n'
            f'"speed": {FPS}\n'
            "}"
        )
    load_steps = len(ext_lines) + len(sub_lines) + 1
    text = (
        f'[gd_resource type="SpriteFrames" load_steps={load_steps} format=3]\n\n'
        + "\n".join(ext_lines) + "\n\n"
        + "\n".join(sub_lines) + "\n"
        + "[resource]\nanimations = [" + ", ".join(anim_blocks) + "]\n"
    )
    out = ASSETS / "characters" / char / f"{char}_frames.tres"
    out.write_text(text, encoding="utf-8", newline="\n")
    return out, len(anims)


# ---------------------------------------------------------------- 분류별 처리

def do_characters() -> None:
    src_dir = SRC_DIR / "01_캐릭터"
    chars = sorted(p.stem[len("base_"):] for p in src_dir.glob("base_*.png") if not SKIP_RE.search(p.name))
    # 이름이 긴 것부터 맞춰야 apprentice_mage 같은 이름이 제대로 갈림
    by_len = sorted(chars, key=len, reverse=True)
    anims: dict[str, dict[str, tuple[Path, int, int]]] = {c: {} for c in chars}
    for c in chars:
        info = process_sprite(src_dir / f"base_{c}.png", ASSETS / "characters" / c / "base.png", CHAR_CELL, "character")
        if info:
            meta[f"characters/{c}/base"] = info
    for p in sorted(src_dir.glob("anim_*.png")):
        if SKIP_RE.search(p.name):
            continue
        rest = p.stem[len("anim_"):]
        char = next((c for c in by_len if rest.startswith(c + "_")), None)
        if char is None:
            warn(f"어느 캐릭터인지 모름: {p.name}")
            continue
        anim = rest[len(char) + 1:]
        dst = ASSETS / "characters" / char / f"{anim}.png"
        if (SRC_DIR / "01_캐릭터_v2" / "원본_TopView" / char / f"{anim}.png").exists() and dst.exists():
            # 새 그림(01_캐릭터_v2)은 tools/prepare_characters.py가 만듦 — 덮어쓰지 않고 SpriteFrames에만 넣음
            anims[char][anim] = (dst, Image.open(dst).width // CHAR_CELL, CHAR_CELL)
            continue
        scale = float(ANIM_CONFIG.get(char, {}).get("scale", {}).get(anim, 1.0))
        info = process_sprite(p, dst, CHAR_CELL, "character", scale)
        if info:
            meta[f"characters/{char}/{anim}"] = info
            anims[char][anim] = (dst, info["frames"], info["cell"])
    for c in chars:
        if anims[c]:
            out, count = write_sprite_frames(c, anims[c])
            meta[f"characters/{c}/base"]["sprite_frames"] = f"res://{rel_game(out)}"
            print(f"  SpriteFrames: {rel_game(out)} (동작 {count}개)")
    print(f"캐릭터 {len(chars)}명")


def redrawn_v2() -> set[str]:
    """새 그림(05_몬스터_v2, tools/prepare_monsters.py가 만듦)이 있는 몬스터·보스 이름 — 덮어쓰지 않음"""
    v2 = SRC_DIR / "05_몬스터_v2" / "원본_TopView"
    names: set[str] = set()
    if not v2.exists():
        return names
    for p in v2.glob("mobs_*.png"):
        k = int(p.stem.split("_")[1])
        names.update(f"mob_{n:03d}" for n in range(k * 6 + 1, k * 6 + 7) if n <= 40)
    names.update(p.stem for p in v2.glob("*.png") if not p.stem.startswith("mobs_"))
    return names


def do_single(folder: str, out_sub: str, pattern: str, kind: str) -> None:
    src_dir = SRC_DIR / folder
    count = 0
    skip_v2 = redrawn_v2()
    for p in sorted(src_dir.glob(pattern)):
        if SKIP_RE.search(p.name):
            continue
        if p.stem in skip_v2:
            continue
        im = Image.open(p)
        cell = im.height
        info = process_sprite(p, ASSETS / out_sub / p.name, cell, kind)
        if info:
            meta[f"{out_sub}/{p.stem}"] = info
            count += 1
    print(f"{folder}: {count}장")


def do_backgrounds() -> None:
    src_dir = SRC_DIR / "06_배경"
    layers = ("1sky", "2far", "3near", "4ground")
    chapters = sorted({m.group(1) for p in src_dir.glob("bg_ch*_master.png") if (m := re.match(r"bg_(ch\d+)_", p.name))})
    done = 0
    v2_dir = SRC_DIR / "06_배경_v2" / "원본_TopView"
    for ch in chapters:
        if (v2_dir / f"{ch}_master.png").exists():
            print(f"  · {ch}: 새 배경(06_배경_v2)이 있어 건너뜀 — tools/prepare_backgrounds.py가 만듦")
            continue
        files = [src_dir / f"bg_{ch}_{l}.png" for l in layers]
        if not all(f.exists() for f in files):
            warn(f"{ch}: 원경 레이어 4장이 없어 건너뜀 (master 한 장뿐)")
            continue
        for f, l in zip(files, layers):
            im = load_rgba(f)
            im = binarize_alpha(im) if l != "1sky" else im
            if im.height != 360:
                warn(f"배경 높이가 360이 아님({im.size}): {f.name}")
            left = im.crop((0, 0, 1, im.height)).tobytes()
            right = im.crop((im.width - 1, 0, im.width, im.height)).tobytes()
            if left != right:
                # 섹터 1처럼 원본 + 좌우 뒤집은 원본을 이어 붙여 끝없이 이어지게 만듦
                mirrored = Image.new("RGBA", (im.width * 2, im.height))
                mirrored.paste(im, (0, 0))
                mirrored.paste(im.transpose(Image.FLIP_LEFT_RIGHT), (im.width, 0))
                im = mirrored
                print(f"  · 좌우 이음매가 있어 거울 반복으로 {im.width}px로 만듦: {f.name}")
            dst = ASSETS / "backgrounds" / ch / f"{l}.png"
            dst.parent.mkdir(parents=True, exist_ok=True)
            im.save(dst, optimize=True)
            ai_rows.append((rel_game(dst), rel_src(f), "background"))
            meta[f"backgrounds/{ch}/{l}"] = {"size": list(im.size)}
        done += 1
    print(f"배경: {done}개 챕터")


# ---------------------------------------------------------------- 기록

def write_meta() -> None:
    out = ASSETS / "sprite_meta.json"
    old = json.loads(out.read_text(encoding="utf-8")) if out.exists() else {}
    old.update(meta)
    out.write_text(json.dumps(dict(sorted(old.items())), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def write_ai_list() -> None:
    path = GAME_DIR / "AI_사용목록.md"
    begin, end = "<!-- AUTO:BEGIN prepare_sprites.py -->", "<!-- AUTO:END -->"
    text = path.read_text(encoding="utf-8") if path.exists() else "# AI 사용 목록 (스팀 공시용)\n"
    existing: dict[str, str] = {}
    if begin in text:
        head, rest = text.split(begin, 1)
        block, tail = rest.split(end, 1)
        for line in block.splitlines():
            if line.startswith("| `"):
                existing[line.split("`")[1]] = line
    else:
        head, tail = text.rstrip("\n") + "\n\n", "\n"
    for game_file, src_file, kind in ai_rows:
        existing[game_file] = (
            f"| `{game_file}` | `{src_file}` | {kind} | {AI_TOOL} | 배경 투명화·픽셀 정리(가공 스크립트) |"
        )
    lines = [
        begin,
        "아래 표는 `tools/prepare_sprites.py`가 자동으로 만들어요. 직접 고치지 마세요.",
        "",
        "| 게임 파일 (game/ 기준) | 원본 파일 | 종류 | 만든 도구 | 사람이 손본 내용 |",
        "| --- | --- | --- | --- | --- |",
        *[existing[k] for k in sorted(existing)],
        end,
    ]
    path.write_text(head + "\n".join(lines) + tail, encoding="utf-8", newline="\n")


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description="원본 그림 → game/assets/")
    parser.add_argument("--only", nargs="*", default=[],
                        help="characters monsters bosses items backgrounds 중 일부만")
    args = parser.parse_args()
    steps = {
        "characters": do_characters,
        "monsters": lambda: do_single("05_몬스터", "monsters", "mob_*.png", "monster"),
        "bosses": lambda: (do_single("03_보스", "bosses", "*.png", "boss"),
                           do_single("04_중간보스&정예", "bosses", "*.png", "boss")),
        "items": lambda: do_single("02_무기&방어구", "items", "icon_*.png", "item"),
        "backgrounds": do_backgrounds,
    }
    for name, fn in steps.items():
        if not args.only or name in args.only:
            print(f"== {name}")
            fn()
    write_meta()
    write_ai_list()
    print(f"완료. 경고 {len(warnings)}개")


if __name__ == "__main__":
    main()
