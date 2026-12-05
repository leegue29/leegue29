"""새 배경(TopView, 2026-11)을 4겹 패럴랙스로 가공해서 game/assets/backgrounds/chNN/에 넣는다.

원본은 06_배경_v2/원본_TopView/ (읽기만 함). 챕터마다:
  chNN_master.png   한 장짜리 전체 그림 (참고용)
  chNN_1sky.png     하늘만 (불투명)
  chNN_2far.png     먼 배경만, 나머지는 마젠타(#FF00FF)
  chNN_3near.png    가까운 건물·나무만, 나머지는 마젠타
  chNN_4ground.png  걷는 바닥만, 나머지는 마젠타

가공: 높이 360으로 줄이기 → 마젠타를 투명으로(가장자리 마젠타 번짐 제거, 알파는 0/255) →
좌우 끝이 다르면 원본 + 좌우 뒤집은 원본을 이어 붙여 끝없이 반복되게 → assets/backgrounds/chNN/<겹>.png.
예전 배경(06_배경, tools/prepare_sprites.py)은 그대로 두고 이 스크립트가 덮어씀.

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_backgrounds.py [--set=cute] [ch01 ch02 ...]
  --set=cute 이면 06_배경_v2/원본_TopView_cute/ 에서 읽음 (귀여운 그림체 업그레이드, 2026-12)
"""
import json
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(os.path.dirname(ROOT), "06_배경_v2", "원본_TopView")
OUT = os.path.join(ROOT, "assets", "backgrounds")
META = os.path.join(ROOT, "assets", "sprite_meta.json")
LAYERS = ("1sky", "2far", "3near", "4ground")
HEIGHT = 360
KEY_DIST = 140      # 마젠타와 이만큼 가까우면 투명 (RGB 거리)
GROUND_EXTEND = 12  # 바닥 위 가장자리를 위로 늘리는 줄 수


def is_key(r: int, g: int, b: int) -> bool:
    # 마젠타 계열: 빨강·파랑이 높고 초록이 낮음 (번진 가장자리 포함)
    return ((255 - r) ** 2 + g ** 2 + (255 - b) ** 2) ** 0.5 < KEY_DIST or (r > 150 and b > 150 and g < min(r, b) * 0.55)


def key_out(im: Image.Image) -> Image.Image:
    rgba = im.convert("RGBA")
    px = rgba.load()
    w, h = rgba.size
    for y in range(h):
        for x in range(w):
            r, g, b, _ = px[x, y]
            if is_key(r, g, b):
                px[x, y] = (0, 0, 0, 0)
    # 투명 옆에 남은 분홍 테두리 1px 정리: 이웃이 투명이고 분홍기가 있으면 지움
    src = rgba.copy().load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = src[x, y]
            if a == 0 or not (r > g + 40 and b > g + 40):
                continue
            if any(0 <= x + dx < w and 0 <= y + dy < h and src[x + dx, y + dy][3] == 0
                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = (0, 0, 0, 0)
    return rgba


def seamless(im: Image.Image) -> Image.Image:
    left = im.crop((0, 0, 1, im.height)).tobytes()
    right = im.crop((im.width - 1, 0, im.width, im.height)).tobytes()
    if left == right:
        return im
    out = Image.new("RGBA", (im.width * 2, im.height))
    out.paste(im, (0, 0))
    out.paste(im.transpose(Image.FLIP_LEFT_RIGHT), (im.width, 0))
    return out


def column_tops(im: Image.Image) -> list[int]:
    """열마다 가장 위 불투명 줄 (없으면 높이)"""
    a = im.getchannel("A").load()
    return [next((y for y in range(im.height) if a[x, y] > 0), im.height) for x in range(im.width)]


def extend_ground(im: Image.Image, rows: int) -> Image.Image:
    """바닥 위쪽 가장자리를 위로 rows줄 늘림 (바로 아래 줄을 거울처럼 비춰 무늬 유지) — 건물과 길 사이 틈 메우기"""
    px = im.load()
    for x, top in enumerate(column_tops(im)):
        for i in range(1, rows + 1):
            if top - i < 0 or top + i - 1 >= im.height:
                break
            px[x, top - i] = px[x, top + i - 1]
    return im


def fill_far_base(im: Image.Image, to_row: int) -> Image.Image:
    """먼 숲·언덕의 아래쪽을 땅 높이까지 한 가지 어두운 색(맨 아래 픽셀들의 평균)으로 채움 — 허공에 떠 보이지 않게"""
    px = im.load()
    a = im.getchannel("A").load()
    bottoms = [next((y for y in range(im.height - 1, -1, -1) if a[x, y] > 0), -1) for x in range(im.width)]
    samples = [px[x, max(0, y - 2)] for x, y in enumerate(bottoms) if y >= 0]
    if not samples:
        return im
    n = len(samples)
    base = tuple(int(sum(c[i] for c in samples) / n * 0.8) for i in range(3))
    found = sorted(y for y in bottoms if y >= 0)
    line = found[len(found) // 2]   # 숲 아랫줄 (중앙값) — 이보다 한참 위에서 끝나는 열은 연기·불티 조각이라 채우지 않음
    for x, bottom in enumerate(bottoms):
        # 숲이 끊긴 열·위쪽 조각만 있는 열도 숲 아랫줄부터 채워 줄무늬가 생기지 않게
        start = bottom + 1 if bottom >= line - 12 else line
        for y in range(start, to_row + 1):
            px[x, y] = base + (255,)
    return im


def process(ch: str, meta: dict) -> None:
    layers: dict[str, Image.Image] = {}
    for layer in LAYERS:
        src = Image.open(os.path.join(SRC, f"{ch}_{layer}.png")).convert("RGB")
        w = round(src.width * HEIGHT / src.height)
        # 픽셀아트라 크게 줄일 때는 LANCZOS 뒤 그대로 (Godot에서 Nearest로 그림)
        small = src.resize((w, HEIGHT), Image.LANCZOS)
        layers[layer] = small.convert("RGBA") if layer == "1sky" else key_out(small)
    layers["4ground"] = extend_ground(layers["4ground"], GROUND_EXTEND)
    tops = sorted(t for t in column_tops(layers["4ground"]) if t < HEIGHT)
    ground_top = tops[len(tops) // 2] if tops else HEIGHT
    layers["2far"] = fill_far_base(layers["2far"], min(HEIGHT - 1, ground_top + 4))
    for layer in LAYERS:
        im = seamless(layers[layer])
        dst = os.path.join(OUT, ch, layer + ".png")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        im.save(dst, optimize=True)
        meta[f"backgrounds/{ch}/{layer}"] = {"size": list(im.size)}
        print(f"{ch} {layer}: → {im.size}")


def main() -> None:
    global SRC
    args = [a for a in sys.argv[1:] if not a.startswith("--set=")]
    for a in sys.argv[1:]:
        if a.startswith("--set="):
            SRC = os.path.join(os.path.dirname(ROOT), "06_배경_v2", "원본_TopView_" + a.split("=", 1)[1])
    chapters = args or sorted({f.split("_")[0] for f in os.listdir(SRC) if f.endswith("_master.png")})
    with open(META, encoding="utf-8") as f:
        meta = json.load(f)
    for ch in chapters:
        process(ch, meta)
    with open(META, "w", encoding="utf-8") as f:   # prepare_sprites.py와 같은 모양
        f.write(json.dumps(dict(sorted(meta.items())), ensure_ascii=False, indent=1) + "\n")


if __name__ == "__main__":
    main()
