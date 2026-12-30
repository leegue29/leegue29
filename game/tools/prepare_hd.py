"""새 그림(애니풍 고해상도)을 게임용으로 가공 → game/assets/hd/
원본: 16_리디자인_원본/<단계>/*.png (읽기만 함). 외부 모듈은 Pillow만 씀.

게임 좌표 1칸 = 그림 PX픽셀(3). 1080p에서 그림 픽셀과 화면 픽셀이 1:1.
캐릭터·몬스터 한 칸은 128×128 게임 칸(=384px), 발 위치는 캐릭터 (64,104)·몬스터 (64,106).
옛 도트 동작(assets/characters/<id>/*.png)의 무게중심에 맞춰 붙이므로 공격 거리·판정은 그대로.

실행: python tools/prepare_hd.py [fighter|mobs|bg|items ...]
"""
import json
import math
import os
import re
import sys
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageMath

from make_pose_sheets import SHEETS

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "16_리디자인_원본" / "1단계"
ASSETS = ROOT / "game" / "assets"
OUT = ASSETS / "hd"
PX = 3
UNIT = 128
CELL = UNIT * PX
PAD = (UNIT - 96) // 2   # 옛 96칸 → 새 128칸 안에서의 자리

# 동작: (열, 줄). 크기는 머리 폭이 모든 동작에서 같도록 맞춤
FIGHTER = {
    "walk": (4, 2), "idle": (2, 2), "combo12": (3, 2), "combo34": (4, 2), "heavy": (3, 2),
    "dash": (3, 2), "jump": (4, 2), "hurt": (4, 2), "end": (4, 2), "guard_dodge": (3, 2),
    "cast": (3, 2), "dashatk_grab": (4, 2), "special": (4, 2),
}
# 머리 폭을 재는 칸 (칼이 머리 근처에 없는 서 있는 자세)
HEAD_FRAME = {"heavy": 5, "end": 4}
HEAD_PX = {"combo12": 206, "guard_dodge": 221, "special": 188, "hurt": 186, "dashatk_grab": 188}   # 칼·빛이 머리에 겹쳐 자동으로 못 재는 동작은 직접 잰 값
HEAD_UNITS = 28.0   # 게임 안 머리(머리카락 포함) 폭
AIR = {"jump", "special", "hurt", "end"}   # 발밑이 아니라 옛 그림 높이를 따라가는 동작
FEET_ALIGN = {"idle"}   # 발이 한 자리에 붙어 있어야 하는 동작
MOB_BOOST = 1.12        # 몬스터 키: 옛 그림 대비


def firm(alpha: Image.Image) -> Image.Image:
    """희미한 얼룩은 지우고, 안쪽이 조금 비치는 곳은 꽉 채움"""
    return alpha.point(lambda v: 0 if v < 36 else min(255, round((v - 36) * 255 / 150)))


def keyed(im: Image.Image, linked: bool = False, full: bool = False, hair: bool = True) -> Image.Image:
    """자홍 배경을 부드러운 투명도로 바꾸고, 가장자리에 묻은 자홍빛을 뺌"""
    if im.mode == "RGB":
        r, g, b = im.split()
        # 진짜 배경(거의 순수한 자홍)과 그 둘레 몇 픽셀만 손댐 — 보라색 몬스터의 몸 색이 같이 지워지지 않게
        core = ImageChops.darker(ImageChops.darker(r.point(lambda v: 255 if v > 222 else 0), b.point(lambda v: 255 if v > 222 else 0)),
                                 g.point(lambda v: 255 if v < 60 else 0))
        core = core.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5))
        if linked:   # 몸 색이 배경과 거의 같은 몬스터(독 슬라임)만
            # 테두리에서 이어진 자홍만 배경. 갇힌 곳(팔 사이)은 배경색과 똑같을 때만
            small = core.resize((core.width // 4, core.height // 4), Image.NEAREST)
            framed = Image.new("L", (small.width + 2, small.height + 2), 255)
            framed.paste(small, (1, 1))
            ImageDraw.floodfill(framed, (0, 0), 128)
            outer = framed.crop((1, 1, small.width + 1, small.height + 1)).point(lambda v: 255 if v == 128 else 0)
            outer = outer.filter(ImageFilter.MaxFilter(5)).resize(core.size, Image.NEAREST)
            br, bg, bb = im.getpixel((5, 5))
            near = ImageChops.darker(ImageChops.darker(r.point(lambda v: 255 if abs(v - br) < 14 else 0), g.point(lambda v: 255 if abs(v - bg) < 16 else 0)),
                                     b.point(lambda v: 255 if abs(v - bb) < 14 else 0)).filter(ImageFilter.MinFilter(9)).filter(ImageFilter.MaxFilter(9))
            core = ImageChops.darker(core, ImageChops.lighter(outer, near))
        zone = core.filter(ImageFilter.MaxFilter(9))
        raw = ImageChops.subtract(ImageChops.darker(r, b), g)
        if full:   # 보라색이 없는 그림: 자홍빛을 전부 뺌
            zone = Image.new("L", im.size, 255)
        elif not linked:
            # 머리카락 틈처럼 좁은 배경: 빨강·파랑이 거의 같은 진한 자홍만 (보라 옷은 파랑이 더 많음)
            even = ImageChops.difference(r, b).point(lambda v: 255 if v < 16 else max(0, 255 - (v - 16) * 20))
            strong = raw.point(lambda v: max(0, min(255, (v - 45) * 8)))
            zone = ImageChops.lighter(zone, ImageChops.darker(even, strong))
        spill = ImageChops.multiply(raw, zone)
        alpha = spill.point(lambda v: 255 - max(0, min(255, round((v - 60) * 255 / 170))))
        # 섞인 배경색을 덜어 냄: 자홍 성분(min(r,b)-g)만큼 r·b를 줄임
        r = ImageChops.subtract(r, spill)
        b = ImageChops.subtract(b, spill)
        # 검은 머리에 밴 붉은 기를 뺌 (아주 어두운 곳만: 빨강을 초록 값으로)
        if hair:   # 색을 뒤집은 초록 배경 그림에서는 밝은 빨강이 탁해지므로 건너뜀
            dark = r.point(lambda v: 255 if v < 70 else max(0, 255 - (v - 70) * 8))
            r = Image.composite(Image.blend(r, g, 0.8), r, dark)
        return Image.merge("RGBA", (r, g, b, firm(alpha)))
    im = im.convert("RGBA")
    r, g, b, a = im.split()
    # 반투명 가장자리만 자홍빛 제거
    edge = a.point(lambda v: 255 if 0 < v < 250 else 0)
    spill = ImageChops.multiply(ImageChops.subtract(ImageChops.darker(r, b), g), edge)
    return Image.merge("RGBA", (ImageChops.subtract(r, spill), g, ImageChops.subtract(b, spill), firm(a)))


def split_cells(im: Image.Image, cols: int, rows: int) -> list:
    """붙어 있는 덩어리째로 칸에 나눔 (칼끝이 옆 칸으로 넘어가도 잘리지 않게)"""
    step = 4
    w, h = im.size
    a = im.getchannel("A").point(lambda v: 255 if v > 24 else 0)
    small = a.resize((w // step, h // step), Image.BOX).point(lambda v: 1 if v > 40 else 0)
    sw, sh = small.size
    data = bytearray(small.tobytes())
    masks = [bytearray(sw * sh) for _ in range(cols * rows)]
    for start in range(sw * sh):
        if data[start] != 1:
            continue
        data[start] = 2
        stack, blob, sx, sy = [start], [], 0, 0
        while stack:
            p = stack.pop()
            blob.append(p)
            x, y = p % sw, p // sw
            sx += x
            sy += y
            for q, ok in ((p - 1, x > 0), (p + 1, x < sw - 1), (p - sw, y > 0), (p + sw, y < sh - 1)):
                if ok and data[q] == 1:
                    data[q] = 2
                    stack.append(q)
        if len(blob) < 4:
            continue
        n = len(blob)
        cell = min(cols - 1, sx * cols // (n * sw)) + min(rows - 1, sy * rows // (n * sh)) * cols
        for p in blob:
            masks[cell][p] = 255
    out = []
    for i, m in enumerate(masks):
        mask = Image.frombytes("L", (sw, sh), bytes(m)).filter(ImageFilter.MaxFilter(5)).resize((w, h), Image.NEAREST)
        cut = im.copy()
        cut.putalpha(ImageChops.multiply(im.getchannel("A"), mask))
        out.append(cut)
    return out


def centroid_x(alpha: Image.Image, box: tuple) -> float:
    row = alpha.crop(box).resize((box[2] - box[0], 1), Image.BOX).tobytes()
    total = sum(row) or 1
    return box[0] + sum(i * v for i, v in enumerate(row)) / total


def solid(alpha: Image.Image) -> Image.Image:
    return alpha.point(lambda v: 255 if v > 100 else 0)


def feet_x(alpha: Image.Image, box: tuple) -> float:
    b = alpha.crop((0, int(box[3] - (box[3] - box[1]) * 0.05), alpha.width, box[3])).getbbox()
    return (b[0] + b[2]) / 2


def place(frame: Image.Image, scale: float, src_x: float, src_bottom: float, x: float, bottom: float) -> Image.Image:
    """원본의 (src_x, src_bottom)이 새 칸의 (x, bottom) 게임 칸에 오게 줄여 붙임"""
    k = 1.0 / (scale * PX)
    x0 = src_x - x * PX * k
    y0 = src_bottom - bottom * PX * k
    pre = frame.convert("RGBa")   # 투명한 곳의 색이 번지지 않게
    size = round(CELL * k)
    ox, oy = round(x0), round(y0)
    crop = Image.new("RGBa", (size, size))
    crop.paste(pre.crop((max(ox, 0), max(oy, 0), min(ox + size, pre.width), min(oy + size, pre.height))), (max(-ox, 0), max(-oy, 0)))
    return crop.resize((CELL, CELL), Image.LANCZOS).convert("RGBA")


def head_width(cut: Image.Image) -> float:
    a = solid(cut.getchannel("A"))
    b = a.getbbox()
    top = a.crop((b[0], b[1], b[2], b[1] + round((b[3] - b[1]) * 0.22))).getbbox()
    return top[2] - top[0]


def build_fighter(meta: dict) -> None:
    out = OUT / "characters" / "fighter"
    out.mkdir(parents=True, exist_ok=True)
    for name, (cols, rows) in FIGHTER.items():
        cuts = split_cells(keyed(Image.open(SRC / f"{name}.png")), cols, rows)
        scale = HEAD_UNITS / (HEAD_PX.get(name) or head_width(cuts[HEAD_FRAME.get(name, 0)]))
        old = Image.open(ASSETS / "characters" / "fighter" / f"{name}.png").convert("RGBA").getchannel("A")
        strip = Image.new("RGBA", (CELL * len(cuts), CELL))
        for i, cut in enumerate(cuts):
            a = solid(cut.getchannel("A"))
            box = a.getbbox()
            olda = solid(old.crop((i * 96, 0, i * 96 + 96, 96)))
            obox = olda.getbbox()
            if name in FEET_ALIGN:
                sx, ox = feet_x(a, box), 48.0
            else:
                sx, ox = centroid_x(a, box), centroid_x(olda, obox)
            strip.paste(place(cut, scale, sx, box[3], ox + PAD, 104), (i * CELL, 0))
        strip.save(out / f"{name}.png")
        if name == "idle":
            strip.crop((0, 0, CELL, CELL)).save(out / "base.png")
        print(f"  fighter/{name}: {len(cuts)}칸, 배율 {scale:.4f}")
    # 동작 이름·길이는 옛 것을 그대로 쓰고 그림만 바꿈
    text = (ASSETS / "characters" / "fighter" / "fighter_frames.tres").read_text(encoding="utf-8")
    text = text.replace("res://assets/characters/fighter/", "res://assets/hd/characters/fighter/")
    text = re.sub(r"Rect2\((\d+), 0, 96, 96\)", lambda m: f"Rect2({int(m[1]) // 96 * CELL}, 0, {CELL}, {CELL})", text)
    text = re.sub(r' uid="uid://[a-z0-9]+"', "", text)
    (out / "fighter_frames.tres").write_text(text, encoding="utf-8", newline="\n")
    meta["characters/fighter/base"] = {"cell": CELL, "foot": [64 * PX, 104 * PX], "px": PX}


# 2단계 캐릭터: 원본 2단계/<id>_<시트>.png. 한 장에 여러 동작 (make_pose_sheets.SHEETS)
# 서 있는 칸(장비까지 온몸이 보이는 자세) — 이 칸들의 넓이로 시트마다 다른 크기를 맞춤
JUNIOR_SHEETS = {"s1": SHEETS["s1"], "j2": (3, ["combo12", "cast"]), "j3": (4, ["hurt"])}
STAND = {"j2": [0, 6, 11], "j3": [7], "s1": [8, 9, 10, 11], "s2": [0], "s3": [5, 6, 11], "s4": [0, 7, 8, 11], "s5": [15], "s6": [4, 7, 15], "s7": [0]}
SRC2 = ROOT / "16_리디자인_원본" / "2단계"
HEIGHT_BOOST = 1.1   # 서 있는 키: 옛 그림 대비
PURPLE = ("thief", "assassin", "shadow_caster", "pickpocket", "rune_breaker")   # 보라색 옷·빛: 배경색을 뺄 때 조심
SHEET_FIX = {("bombardier", "s2"): 1.05, ("mage", "s2"): 1.05, ("archmage", "s2"): 1.07, ("paladin", "s3"): 1.05, ("paladin", "s4"): 1.06, ("saint_guardian", "s4"): 1.04}   # 자동 크기가 어긋난 시트만 손으로: {("dwarf", "s2"): 1.05}
CELL_SWAP = {("warlord", "s2"): {2: "warlord_s2_v2"}}   # 한 칸만 다른 판에서 가져옴 (무기가 빠진 칸)


def area(cut: Image.Image) -> int:
    return solid(cut.getchannel("A")).histogram()[255]


def build_character(cid: str, meta: dict) -> None:
    out = OUT / "characters" / cid
    out.mkdir(parents=True, exist_ok=True)
    base_scale = base_area = 0.0
    junior = not (ASSETS / "characters" / cid / "dash.png").exists()
    for sheet, (cols, motions) in (JUNIOR_SHEETS if junior else SHEETS).items():
        olds = []
        for m in motions:
            im = Image.open(ASSETS / "characters" / cid / f"{m}.png").convert("RGBA").getchannel("A")
            olds += [(m, solid(im.crop((x, 0, x + 96, 96)))) for x in range(0, im.width, 96)]
        cuts = split_cells(keyed(Image.open(SRC2 / f"{cid}_{sheet}.png"), linked=cid in PURPLE, full=cid not in PURPLE), cols, -(-len(olds) // cols))
        for i, name in CELL_SWAP.get((cid, sheet), {}).items():
            cuts[i] = split_cells(keyed(Image.open(SRC2 / f"{name}.png"), full=True), cols, -(-len(olds) // cols))[i]
        stand = sorted(area(cuts[i]) for i in STAND[sheet])[len(STAND[sheet]) // 2]
        if sheet == "s1":
            nb, ob = solid(cuts[8].getchannel("A")).getbbox(), olds[8][1].getbbox()
            base_scale, base_area = (ob[3] - ob[1]) * HEIGHT_BOOST / (nb[3] - nb[1]), stand
        scale = base_scale * math.sqrt(base_area / stand) * SHEET_FIX.get((cid, sheet), 1.0)
        strips = {}
        for (m, olda), cut in zip(olds, cuts):
            a = solid(cut.getchannel("A"))
            box, obox = a.getbbox(), olda.getbbox()
            if m in FEET_ALIGN:
                sx, ox = feet_x(a, box), feet_x(olda, obox)
            else:
                sx, ox = centroid_x(a, box), centroid_x(olda, obox)
            # 공중 동작은 옛 그림의 높이를 따라감
            bottom = 104 if m not in AIR else min(104, obox[3] + PAD)
            # 길게 뻗은 무기가 칸 밖으로 잘리지 않게 안쪽으로 밀어 넣음
            x = min(ox + PAD, 127 - (box[2] - sx) * scale)
            x = max(x, 1 + (sx - box[0]) * scale)
            strips.setdefault(m, []).append(place(cut, scale, sx, box[3], x, bottom))
        for m, frames in strips.items():
            strip = Image.new("RGBA", (CELL * len(frames), CELL))
            for i, f in enumerate(frames):
                strip.paste(f, (i * CELL, 0))
            strip.save(out / f"{m}.png")
            if m == "idle":
                frames[0].save(out / "base.png")
        print(f"  {cid}/{sheet}: 배율 {scale:.4f}")
    write_frames(cid, out)
    meta[f"characters/{cid}/base"] = {"cell": CELL, "foot": [64 * PX, 104 * PX], "px": PX}


def write_frames(cid: str, out: Path) -> None:
    """동작 이름·길이는 옛 것을 그대로 쓰고 그림만 바꿈"""
    text = (ASSETS / "characters" / cid / f"{cid}_frames.tres").read_text(encoding="utf-8")
    text = text.replace(f"res://assets/characters/{cid}/", f"res://assets/hd/characters/{cid}/")
    text = re.sub(r"Rect2\((\d+), 0, 96, 96\)", lambda m: f"Rect2({int(m[1]) // 96 * CELL}, 0, {CELL}, {CELL})", text)
    text = re.sub(r' uid="uid://[a-z0-9]+"', "", text)
    (out / f"{cid}_frames.tres").write_text(text, encoding="utf-8", newline="\n")


def build_mobs(meta: dict) -> None:
    out = OUT / "monsters"
    out.mkdir(parents=True, exist_ok=True)
    for i, cut in enumerate(split_cells(keyed(Image.open(SRC / "mobs.png")), 4, 2)):
        key = f"monsters/mob_{i + 1:03d}"
        a = solid(cut.getchannel("A"))
        box = a.getbbox()
        old = solid(Image.open(ASSETS / f"{key}.png").convert("RGBA").getchannel("A"))
        obox = old.getbbox()
        scale = MOB_BOOST * (obox[3] - obox[1]) / (box[3] - box[1])
        place(cut, scale, centroid_x(a, box), box[3], centroid_x(old, obox) + PAD, 106).save(OUT / f"{key}.png")
        meta[key] = {"cell": CELL, "foot": [64 * PX, 106 * PX], "px": PX}
        print(f"  {key}: 배율 {scale:.4f}")


def reflect_water(im: Image.Image) -> Image.Image:
    """먼 배경 맨 아래의 밋밋한 단색 띠를 물에 비친 모습으로 바꿈"""
    w, h = im.size
    rgb = im.convert("RGB")
    bottom = im.getchannel("A").point(lambda v: 255 if v > 200 else 0).getbbox()[3]
    base = rgb.getpixel((w // 2, bottom - 12))
    top = bottom - 12
    while top > 0:
        row = rgb.crop((0, top, w, top + 1)).resize((64, 1), Image.NEAREST)
        near = sum(1 for p in (row.getpixel((x, 0)) for x in range(64)) if sum(abs(a - b) for a, b in zip(p, base)) < 40)
        if near < 56:
            break
        top -= 1
    top += 1
    band = bottom - top
    if band < 20:
        return im
    mirror = rgb.crop((0, top - band, w, top)).transpose(Image.FLIP_TOP_BOTTOM).filter(ImageFilter.GaussianBlur(2.5))
    wave = Image.new("RGB", mirror.size)
    for y in range(0, band, 3):   # 잔물결: 줄마다 좌우로 조금씩 밀기
        dx = round(math.sin(y * 0.55) * (1 + y * 0.05) * 2)
        wave.paste(ImageChops.offset(mirror.crop((0, y, w, min(y + 3, band))), dx, 0), (0, y))
    mixed = Image.blend(wave, Image.new("RGB", wave.size, base), 0.42)
    out = im.copy()
    out.paste(mixed, (0, top))
    print(f"    물 띠 {band}px")
    return out


def build_bg(meta: dict) -> None:
    build_chapter(meta, 1)


GROUND_DOWN = {2: 10, 3: 13, 4: 10, 5: 5, 6: 4, 8: 16, 9: 6, 11: 2}   # 장: 내릴 게임 칸 수
FADE_TOP = {(2, "2far"): (106, 165)}   # (장, 층): 게임 칸으로 (안 보임 끝, 다 보임 시작)


def build_chapter(meta: dict, ch: int) -> None:
    out = OUT / "backgrounds" / f"ch{ch:02d}"
    w, h = 840 * PX, 360 * PX
    for i, name in enumerate(("1sky", "2far", "3near", "4ground")):
        src = SRC / f"{name}.png" if ch == 1 else SRC2 / f"bg{ch:02d}_{i + 1}.png"
        if not src.exists():
            continue
        out.mkdir(parents=True, exist_ok=True)
        im = Image.open(src).convert("RGBA") if name == "1sky" else keyed(Image.open(src))
        im = im.convert("RGBa").resize((w, h), Image.LANCZOS).convert("RGBA")
        if name == "2far" and ch == 1:
            im = reflect_water(im)
        if name == "4ground" and ch in GROUND_DOWN:   # 바닥 윗선을 옛 그림 자리로 (걷는 범위와 맞게)
            low = Image.new("RGBA", (w, h))
            low.paste(im, (0, GROUND_DOWN[ch] * PX))
            im = low
        if (ch, name) in FADE_TOP:   # 윗부분이 평평하게 잘린 층: 위쪽을 안개처럼 흐리게
            y0, y1 = (v * PX for v in FADE_TOP[(ch, name)])
            ramp = Image.new("L", (1, h), 255)
            for y in range(y1):
                ramp.putpixel((0, y), 0 if y < y0 else round(255 * (y - y0) / (y1 - y0)))
            im.putalpha(ImageChops.multiply(im.getchannel("A"), ramp.resize((w, h))))
        full = Image.new("RGBA", (w * 2, h))   # 좌우로 뒤집어 이어 붙임 (이음새 없음)
        full.paste(im, (0, 0))
        full.paste(im.transpose(Image.FLIP_LEFT_RIGHT), (w, 0))
        (full.convert("RGB") if name == "1sky" else full).save(out / f"{name}.png")
        meta[f"backgrounds/ch{ch:02d}/{name}"] = {"size": [w * 2, h], "px": PX}
        if name == "1sky":
            meta[f"backgrounds/ch{ch:02d}/1sky"]["top_color"] = "#%02x%02x%02x" % im.convert("RGB").getpixel((12, 3))
        print(f"  ch{ch:02d}/{name}")


ITEMS = ["arcane_staff", "dual_daggers", "elven_blade", "engraved_plate", "great_axe", "holy_plate",
         "longsword", "mace", "plate_armor", "ranger_leather", "shadow_leather", "silk_robe"]


RINGS = ["fire", "ice", "lightning", "poison", "holy", "dark"]
ITEM_GRADES = ["B", "A", "S", "SS", "SSS"]
ITEM_GREEN = {"S"}   # 보라색 등급: 자홍 대신 초록 배경에 그림


def save_icon(cut: Image.Image, dest: Path) -> None:
    b = solid(cut.getchannel("A")).getbbox()
    side = round(max(b[2] - b[0], b[3] - b[1]) * 1.06)
    icon = Image.new("RGBA", (side, side))
    part = cut.crop(b)
    icon.paste(part, ((side - part.width) // 2, (side - part.height) // 2))
    icon.convert("RGBa").resize((192, 192), Image.LANCZOS).convert("RGBA").save(dest)


def item_sheet(path: Path, green: bool) -> Image.Image:
    """배경을 지운 장비 시트. 초록 배경은 색을 뒤집으면 자홍이 되므로 뒤집어서 지우고 되돌림"""
    im = Image.open(path)
    if im.mode == "RGBA" and im.getchannel("A").getextrema()[0] > 250:
        im = im.convert("RGB")
    if im.mode != "RGB" or not green:
        return keyed(im)
    r, g, b, a = keyed(ImageChops.invert(im), hair=False).split()
    return Image.merge("RGBA", (ImageChops.invert(r), ImageChops.invert(g), ImageChops.invert(b), a))


# 소모품·물건 시트 (2026-12-30): (파일, 초록 배경인지, 칸 순서 4x3). 빈 이름은 안 씀
C = "consumables/item_"
GOODS = [
    ("goods_1", False, [C + "enhance_stone", C + "blessed_stone", C + "protect_charm", C + "master_hammer",
                        C + "exp_scroll", C + "gold_charm", C + "wisdom_charm", C + "treasure_map",
                        C + "phoenix_feather", C + "lucky_clover", "ui/antidote", C + "iron_potion"]),
    ("goods_2", False, ["ui/potion", C + "rage_potion", "ui/mana_potion", "ui/gold", "ui/chest", "ui/key",
                        "ui/frames/icon_crown", "ui/frames/icon_star", "ui/frames/icon_swap", "ui/frames/icon_floor",
                        "ui/frames/icon_party", "ui/frames/icon_wave"]),
    ("goods_3", True, [C + "claw_coin", C + "claw_coin_star", C + "claw_grip", C + "claw_magnet",
                       C + "claw_hourglass", C + "claw_lens", C + "claw_stardust", C + "claw_twin",
                       C + "claw_shake", C + "fusion_crystal", "", ""]),
]


def build_goods(_meta: dict) -> None:
    for name, green, keys in GOODS:
        path = SRC2 / f"{name}.png"
        if not path.exists():
            continue
        for key, cut in zip(keys, split_cells(item_sheet(path, green), 4, 3)):
            if key:
                (OUT / key).parent.mkdir(parents=True, exist_ok=True)
                save_icon(cut, OUT / f"{key}.png")
        print(f"  {name} 아이콘")


def build_skills(_meta: dict) -> None:
    """스킬 아이콘 84개: 09_UI/원본_TopView의 큰 원본에서 다시 자름 (새로 그리지 않음)"""
    import prepare_icons as old
    out = OUT / "ui" / "skills"
    out.mkdir(parents=True, exist_ok=True)
    jobs = [(f"icons_{c}", 3, [s[k] for k in old.CELL_ORDER]) for c, s in old.skill_ids().items()]
    jobs += [(f"icons_advance_{c}", 4, ids) for c, ids in old.advance_ids().items()]
    for name, cols, ids in jobs:
        sheet = Image.open(os.path.join(old.SRC, name + ".png")).convert("RGB")
        for sid, cell in zip(ids, old.cells(sheet, cols)):
            icon = sheet.crop(old.square(old.content_box(sheet, cell), 0.085))
            icon.resize((192, 192), Image.LANCZOS).save(out / f"{sid}.png")
    print(f"  스킬 아이콘 {sum(len(j[2]) for j in jobs)}개")


def build_items(_meta: dict) -> None:
    out = OUT / "items_v2"
    out.mkdir(parents=True, exist_ok=True)
    sheets = [("C", SRC / "items.png")] + [(g, SRC2 / f"items_{g}.png") for g in ITEM_GRADES]
    for grade, path in sheets:
        if not path.exists():
            continue
        for kind, cut in zip(ITEMS, split_cells(item_sheet(path, grade in ITEM_GREEN), 4, 3)):
            save_icon(cut, out / f"icon_{kind}_{grade}.png")
        print(f"  {grade} 아이콘 {len(ITEMS)}개")
    ring = SRC2 / "items_ring.png"
    if ring.exists():
        (OUT / "items").mkdir(parents=True, exist_ok=True)
        for el, cut in zip(RINGS, split_cells(item_sheet(ring, False), 3, 2)):
            save_icon(cut, OUT / "items" / f"icon_ring_{el}.png")
        print(f"  반지 {len(RINGS)}개")


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=true
mipmaps/generate=true
"""
def fit_old(cut: Image.Image, key: str, boost: float, foot: tuple, pad: int = 0) -> dict:
    """옛 그림과 같은 자리·같은 크기로 촘촘하게 놓음. 옛 칸 둘레에 pad칸 여백. 돌려주는 값은 hd_meta 항목"""
    old = Image.open(ASSETS / f"{key}.png").convert("RGBA")
    oa, na = solid(old.getchannel("A")), solid(cut.getchannel("A"))
    ob, nb = oa.getbbox(), na.getbbox()
    size = old.width + pad * 2
    # 키와 폭의 평균 비율로 맞춤 (무기·날개가 조금 달라져도 몸집이 같게)
    k = boost * math.sqrt((ob[3] - ob[1]) * (ob[2] - ob[0]) / ((nb[3] - nb[1]) * (nb[2] - nb[0])))
    k = min(k, (size - 2) / (nb[2] - nb[0]), (ob[3] + pad - 1) / (nb[3] - nb[1]))
    part = cut.crop(nb).convert("RGBa")
    part = part.resize((max(1, round(part.width * k * PX)), max(1, round(part.height * k * PX))), Image.LANCZOS).convert("RGBA")
    x = round((ob[0] + ob[2]) / 2 * PX + pad * PX - part.width / 2)
    x = max(PX, min(x, size * PX - part.width - PX))
    out = Image.new("RGBA", (size * PX, size * PX))
    out.paste(part, (x, (ob[3] + pad) * PX - part.height))
    path = OUT / f"{key}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    out.save(path)
    return {"cell": size * PX, "foot": [(foot[0] + pad) * PX, (foot[1] + pad) * PX], "px": PX}


OLD_META = json.loads((ASSETS / "sprite_meta.json").read_text(encoding="utf-8"))
BOSSES = [
    ["elite_005F", "elite_015F", "midboss_goblin_warlord_grog", "elite_025F", "elite_035F", "midboss_frost_giant_ymir"],
    ["boss_green_dragon", "boss_silver_dragon", "boss_red_dragon", "boss_wyvern_arachnes", "boss_glacier_golem_cryos", "boss_lava_behemoth_magmadon"],
    ["elite_045F", "elite_055F", "midboss_fire_lord_ignis", "elite_065F", "elite_075F", "midboss_abyss_priest_malkor"],
    ["boss_black_dragon_1", "boss_black_dragon_2", "boss_gold_dragon", "boss_shadow_lich_belzebut", "boss_demon_duke_azazel", "boss_sun_avatar_solaris"],
    ["elite_085F", "elite_095F", "midboss_fallen_paladin_morgaz", "elite_105F", "elite_115F", "midboss_sky_guardian_aurelius"]]
OBJECTS = ["chest_common", "chest_common_open", "chest_iron", "chest_iron_open", "chest_gold", "chest_gold_open", "barrel", "cage",
           "campfire", "cart", "nest", "snow_mound", "trace", "trap"]


def build_mobs2(meta: dict) -> None:
    """몬스터 9~100번: 2단계/mobs_01~12.png (한 장에 8마리)"""
    for n in range(12):
        src = SRC2 / f"mobs_{n + 1:02d}.png"
        if not src.exists():
            continue
        ids = range(9 + n * 8, min(17 + n * 8, 101))
        raw, rows = Image.open(src), -(-len(ids) // 4)
        for i, cut in zip(ids, split_cells(keyed(raw), 4, rows)):
            key = f"monsters/mob_{i:03d}"
            if i == 9 and raw.mode == "RGB":
                cut = split_cells(keyed(raw, True), 4, rows)[0]
            if i == 72:   # 폭풍 정령: 소용돌이 안쪽에 갇힌 자홍
                cut = split_cells(keyed(raw, full=True), 4, rows)[7]
            meta[key] = fit_old(cut, key, MOB_BOOST, OLD_META[key]["foot"], 12)
        print(f"  {src.name}")


def build_bosses(meta: dict) -> None:
    for n, names in enumerate(BOSSES):
        src = SRC2 / f"boss_{n + 1}.png"
        if not src.exists():
            continue
        raw = Image.open(src)
        for name, cut in zip(names, split_cells(keyed(raw), 3, 2)):
            key = f"bosses/{name}"
            if name == "elite_005F" and raw.mode == "RGB":   # 자줏빛 무늬 거미
                cut = split_cells(keyed(raw, True), 3, 2)[0]
            meta[key] = fit_old(cut, key, 1.0, OLD_META[key]["foot"])   # 부위 움직임 좌표와 맞도록 여백 없이
        print(f"  {src.name}")


def build_objects(meta: dict) -> None:
    """상자·통·수레 등: 그림 크기 = 물건 크기 (여백 없음, 발밑 가운데가 원점)"""
    out = OUT / "objects"
    out.mkdir(parents=True, exist_ok=True)
    for name, cut in zip(OBJECTS, split_cells(keyed(Image.open(SRC2 / "objects.png")), 5, 3)):
        old = Image.open(ASSETS / "objects" / f"{name}.png").convert("RGBA")
        ob, nb = solid(old.getchannel("A")).getbbox(), solid(cut.getchannel("A")).getbbox()
        k = 1.08 * math.sqrt((ob[3] - ob[1]) * (ob[2] - ob[0]) / ((nb[3] - nb[1]) * (nb[2] - nb[0]))) * PX
        part = cut.crop(nb).convert("RGBa")
        part.resize((round(part.width * k), round(part.height * k)), Image.LANCZOS).convert("RGBA").save(out / f"{name}.png")
        meta[f"objects/{name}"] = {"px": PX}


def build_bg2(meta: dict) -> None:
    for ch in range(2, 13):
        build_chapter(meta, ch)


# 얼굴 칸: 디자인 그림(폭을 1288로 봤을 때)의 (얼굴 가운데 x, 위 y, 한 변) — 눈으로 정한 값
FACES = {
    "A": {"fighter": (200, 66, 125), "dwarf": (640, 62, 150), "paladin": (1072, 68, 125), "elf": (205, 452, 122), "thief": (645, 452, 135), "mage": (1062, 450, 112)},
    "B": {"squire": (232, 30, 130), "dwarf_miner": (655, 46, 150), "acolyte": (1075, 54, 125), "elf_scout": (222, 450, 122), "pickpocket": (642, 448, 142), "apprentice_mage": (1055, 448, 125)},
    "C": {"warlord": (207, 46, 118), "blademaster": (627, 46, 118), "crusader": (1057, 52, 118), "saint_guardian": (197, 458, 118), "ranger": (640, 452, 122), "wind_dancer": (1057, 455, 118)},
    "D": {"assassin": (225, 74, 132), "shadow_caster": (640, 74, 132), "time_weaver": (197, 478, 112), "bombardier": (640, 468, 145), "rune_breaker": (1053, 470, 140)},
}


def build_portraits(_meta: dict) -> None:
    out = OUT / "ui" / "portraits"
    out.mkdir(parents=True, exist_ok=True)
    todo = [(f"design_{k}", v, 1288) for k, v in FACES.items()] + [("archmage_hat", {"archmage": (315, 68, 215)}, 700)]
    for sheet, faces, ref in todo:
        im = keyed(Image.open(SRC2 / f"{sheet}.png"), full=True).convert("RGBa")
        k = im.width / ref
        for cid, (cx, top, side) in faces.items():
            box = (round((cx - side / 2) * k), round(top * k), round((cx + side / 2) * k), round((top + side) * k))
            im.crop(box).resize((168, 168), Image.LANCZOS).convert("RGBA").save(out / f"{cid}.png")
    print("  초상화 24개")


# 키아트 얼굴 자리: (가운데 x, 가운데 y, 띠에 담을 너비) — 모두 그림 너비를 1로 잰 값
KEY_FACE: dict[str, tuple[float, float, float]] = {
    "fighter": (0.56, 0.33, 0.72),
    "elf": (0.44, 0.31, 0.72),
    "archmage": (0.42, 0.44, 0.72),
    "dwarf": (0.54, 0.36, 0.75),
    "paladin": (0.52, 0.38, 0.72),
    "thief": (0.6, 0.3, 0.75),
    "mage": (0.52, 0.37, 0.72),
    "blademaster": (0.45, 0.33, 0.72),
    "warlord": (0.45, 0.35, 0.75),
    "bombardier": (0.41, 0.36, 0.78),
    "rune_breaker": (0.51, 0.47, 0.75),
    "crusader": (0.56, 0.4, 0.72),
    "saint_guardian": (0.53, 0.31, 0.72),
    "wind_dancer": (0.57, 0.26, 0.72),
    "ranger": (0.42, 0.39, 0.72),
    "assassin": (0.68, 0.47, 0.75),
    "shadow_caster": (0.52, 0.36, 0.75),
    "time_weaver": (0.48, 0.35, 0.72),
}


def build_keyart(_meta: dict) -> None:
    """키아트 18장(2단계/key_<id>.png, 2:3) → 정보창용 keyart(576×864) + 필살기 띠용 cutin(얼굴 크게, 456×231)"""
    art, cut = OUT / "ui" / "keyart", OUT / "ui" / "cutin"
    for d in (art, cut):
        d.mkdir(parents=True, exist_ok=True)
    for src in sorted(SRC2.glob("key_*.png")):
        cid = src.stem.removeprefix("key_")
        im = Image.open(src).convert("RGB")
        im.resize((576, 864), Image.LANCZOS).save(art / f"{cid}.png")
        x, y, w = KEY_FACE.get(cid, (0.5, 0.45, 0.7))
        w *= im.width
        h = w * 76 / 150
        left = min(max(x * im.width - w / 2, 0), im.width - w)
        top = min(max(y * im.width - h / 2, 0), im.height - h)
        face = im.crop((round(left), round(top), round(left + w), round(top + h))).resize((456, 231), Image.LANCZOS)
        # 오른쪽 끝은 띠 색으로 서서히 흐려지게 (딱 잘린 선이 안 보이게)
        fade = Image.new("L", (456, 1), 255)
        fade.putdata([min(255, max(0, round((455 - i) * 255 / 110))) for i in range(456)])
        face.putalpha(fade.resize((456, 231)))
        face.save(cut / f"{cid}.png")
    print("  키아트", len(list(art.glob("*.png"))))


FX_COLS, FX_ROWS, FX_CELL = 3, 4, (640, 360)


FX_SOLID = {"dwarf", "rune_breaker", "warlord", "bombardier"}   # 바위·대포처럼 속이 어두운 물체가 나오는 그림: 테두리 안쪽을 불투명하게 채움


FX_BLEED = {"crusader"}   # 아랫줄 빛이 넘어온 그림: 칸 아래쪽을 더 자름


def heat(im: Image.Image) -> Image.Image:
    """흑백 빛 그림(공용 이펙트) → 색 = 밝기, 불투명도 = 밝기 곡선. 게임(fx_tint.gdshader)이 속성 색을 입히고 가장 밝은 심지만 희게 남김"""
    v = im.convert("L")
    return Image.merge("RGBA", (v, v, v, v.point([round(255 * min(1.0, max(0.0, (x - 30) / 170))) for x in range(256)])))


def unblack(im: Image.Image, filled: bool = False) -> Image.Image:
    """검은 바탕 위 빛 그림 → 투명 그림. 밝기를 불투명도로 옮기고 색은 그만큼 되돌림 (겹쳤을 때 원래 색).
    아주 옅은 빛은 버림 — 칸 모양 네모 자국으로 보이기 때문"""
    r, g, b = im.convert("RGB").split()
    top = ImageChops.lighter(ImageChops.lighter(r, g), b)
    low, high = (40, 190) if filled else (34, 200)   # 이 밝기 사이에서 0 → 불투명
    curve = [round(255 * min(1.0, max(0.0, (v - low) / (high - low)))) for v in range(256)]
    alpha = top.point(curve)
    if filled:   # 결이 있는 곳(바위·쇠)을 이어 붙이고 바깥에서 물을 부어 닿지 않는 곳 = 물체 속. 번진 빛은 매끈해서 안 걸림
        grain = ImageChops.subtract(top.filter(ImageFilter.MaxFilter(3)), top.filter(ImageFilter.MinFilter(3))).point(lambda v: 255 if v >= 14 else 0)
        small = grain.filter(ImageFilter.MaxFilter(7))
        pad = Image.new("L", (im.width + 2, im.height + 2), 0)
        pad.paste(small, (1, 1))
        ImageDraw.floodfill(pad, (0, 0), 128)
        body = pad.crop((1, 1, im.width + 1, im.height + 1)).point(lambda v: 0 if v == 128 else 255)
        body = body.filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(4))
        body = ImageChops.multiply(body, top.filter(ImageFilter.GaussianBlur(2)).point([round(255 * min(1.0, max(0.0, (v - 26) / 34))) for v in range(256)]))   # 어두운 틈은 비치게
        alpha = ImageChops.lighter(alpha, body)
    div = ImageChops.lighter(alpha, top)
    out = [ImageMath.lambda_eval(lambda a: a["convert"](a["min"](a["c"] * 255 / a["max"](a["d"], 1), 255), "L"), c=c, d=div) for c in (r, g, b)]
    return Image.merge("RGBA", (*out, alpha))


def build_fx(meta: dict) -> None:
    """이펙트 연속 그림(2단계/fx_<이름>.png, 3칸×4줄 12동작, 검은 바탕) → assets/hd/fx/<이름>.png (같은 배치, 투명)"""
    out = OUT / "fx"
    out.mkdir(parents=True, exist_ok=True)
    cw, ch = FX_CELL
    edge = Image.new("L", FX_CELL, 0)   # 칸 가장자리를 흐려 옆 칸 빛이 새지 않게
    ImageDraw.Draw(edge).rectangle((14, 10, cw - 15, ch - 11), fill=255)
    edge = edge.filter(ImageFilter.GaussianBlur(6))
    low = edge.copy()   # 다음 줄 빛이 아래로 넘어온 그림용
    ImageDraw.Draw(low).rectangle((0, ch - 26, cw, ch), fill=0)
    low = low.filter(ImageFilter.GaussianBlur(4))

    def one(src: Path) -> None:
        name = src.stem.removeprefix("fx_")
        meta[f"fx/{name}"] = {"cols": FX_COLS, "rows": FX_ROWS}
        dst = out / f"{name}.png"
        if dst.exists() and dst.stat().st_mtime > max(src.stat().st_mtime, Path(__file__).stat().st_mtime):
            return   # 원본도 도구도 그대로면 다시 안 만듦
        im = Image.open(src).convert("RGB")
        sheet = Image.new("RGBA", (cw * FX_COLS, ch * FX_ROWS), (0, 0, 0, 0))
        for i in range(FX_COLS * FX_ROWS):
            c, r = i % FX_COLS, i // FX_COLS
            box = (im.width * c / FX_COLS, im.height * r / FX_ROWS, im.width * (c + 1) / FX_COLS, im.height * (r + 1) / FX_ROWS)
            part = im.resize(FX_CELL, Image.LANCZOS, box=box)
            cell = heat(part) if name.startswith("c_") and name != "c_shots" else unblack(part, name in FX_SOLID or name == "c_shots")
            cell.putalpha(ImageChops.multiply(cell.getchannel("A"), low if name in FX_BLEED else edge))
            sheet.paste(cell, (c * cw, r * ch))
        sheet.save(dst)

    with ThreadPoolExecutor(6) as pool:
        list(pool.map(one, sorted(SRC2.glob("fx_*.png"))))
    print("  이펙트", len(list(out.glob("*.png"))))


BUILD = {"fighter": build_fighter, "mobs": build_mobs, "bg": build_bg, "items": build_items, "goods": build_goods, "skills": build_skills}
BUILD2 = {"mobs2": build_mobs2, "bosses": build_bosses, "objects": build_objects, "bg2": build_bg2, "portraits": build_portraits, "keyart": build_keyart, "fx": build_fx}


def run_part(part: str) -> dict:
    meta: dict = {}
    if part in BUILD or part in BUILD2:
        {**BUILD, **BUILD2}[part](meta)
    else:
        build_character(part, meta)
    return meta


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    meta_path = OUT / "hd_meta.json"
    meta = json.loads(meta_path.read_text(encoding="utf-8")) if meta_path.exists() else {}
    # 인자: 조각 이름(BUILD·BUILD2) 또는 2단계 캐릭터 id. 없으면 1단계 전부. 네 개씩 동시에
    with ProcessPoolExecutor(4) as pool:
        for got in pool.map(run_part, sys.argv[1:] or list(BUILD)):
            meta.update(got)
    # 그림 불러오기 설정: 그래픽 메모리 압축(BC7) + 줄여 그릴 때 매끈하게(밉맵). 이미 있으면 건드리지 않음
    for png in OUT.rglob("*.png"):
        imp = png.with_suffix(".png.import")
        if not imp.exists():
            imp.write_text(IMPORT, encoding="utf-8", newline="\n")
    meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=1), encoding="utf-8", newline="\n")
