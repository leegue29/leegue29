"""Steam 트레일러 만들기 (2026-12-05): 실제 게임 화면을 녹화해 1920×1080 MP4로 이어 붙인다.

순서:
  1) tools/trailer.json의 장면마다 Godot로 tools/store_shots.tscn을 --write-movie(.avi, 640×360·30fps·효과음 포함)로 녹화
     (게임 음악은 끄고 녹화, 저장은 test_saves라 진짜 저장에 손대지 않음. 창이 잠깐씩 뜸)
  2) 자막·등급 글자·로고 화면을 게임 픽셀 글꼴(fusion-pixel)로 640×360에 그린 뒤 3배(Nearest)로 키움
  3) ffmpeg: 구간 자르기 → 3배 확대(neighbor) → 자막 겹치기 → 이어 붙이기 → 음악(dragon.mp3) + 효과음 섞기
결과: 07_트레일러&스토어/트레일러/wyrmspire_trailer_<ko·en·zh_CN>.mp4 (H.264, 1920×1080, 30fps, AAC)
녹화본·중간 파일은 build/trailer_tmp/ (git에 안 올라감). 이미 녹화한 장면은 다시 녹화하지 않음 (--force면 다시).

실행 (game 폴더에서):  python tools/make_trailer.py [ko en zh_CN] [--force]
"""
import json
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageEnhance, ImageFont

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(GAME)
CFG = json.load(open(os.path.join(GAME, "tools", "trailer.json"), encoding="utf-8"))
TMP = os.path.join(ROOT, "build", "trailer_tmp")
OUT = os.path.join(ROOT, "07_트레일러&스토어", "트레일러")
STORE = os.path.join(ROOT, "13_스팀스토어", "완성")
GODOT = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe")
FFMPEG = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\Gyan.FFmpeg.Essentials_Microsoft.Winget.Source_8wekyb3d8bbwe\ffmpeg-9.0.2-essentials_build\bin\ffmpeg.exe")
FONTS = {"ko": "fusion-pixel-10px-proportional-ko.ttf.woff2", "en": "fusion-pixel-10px-proportional-ko.ttf.woff2",
         "zh_CN": "fusion-pixel-10px-proportional-zh_hans.ttf.woff2"}
W, H, SCALE = 640, 360, 3          # 게임 화면 → 1920×1080
CAPTION_Y = 286                    # 자막 띠 가운데 (아래 HUD 띠 바로 위)
GOLD = (255, 214, 120)


def run(cmd: list) -> None:
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        print(r.stderr[-2000:])
        raise SystemExit("실패: " + " ".join(str(c) for c in cmd[:6]))


def font(lang: str, px: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(os.path.join(GAME, "assets", "fonts", FONTS[lang]), px)


def outlined(d: ImageDraw.ImageDraw, xy: tuple, text: str, f: ImageFont.FreeTypeFont, fill: tuple) -> None:
    """픽셀 글자 + 1px 검은 테두리"""
    x, y = xy
    for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, -1), (-1, 1), (1, 1)]:
        d.text((x + dx, y + dy), text, font=f, fill=(12, 6, 10, 255))
    d.text((x, y), text, font=f, fill=fill)


def centered(d: ImageDraw.ImageDraw, cy: int, text: str, f: ImageFont.FreeTypeFont, fill: tuple) -> None:
    b = d.textbbox((0, 0), text, font=f)
    outlined(d, ((W - (b[2] - b[0])) // 2 - b[0], cy - (b[3] - b[1]) // 2 - b[1]), text, f, fill)


def big(im: Image.Image) -> Image.Image:
    return im.resize((W * SCALE, H * SCALE), Image.Resampling.NEAREST)


def overlay_png(lang: str, clip: dict) -> str | None:
    """자막 띠·등급 글자를 투명 PNG(1920×1080)로"""
    if "caption" not in clip and "badge" not in clip:
        return None
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if "caption" in clip:
        d.rectangle((0, CAPTION_Y - 12, W, CAPTION_Y + 12), fill=(8, 4, 12, 170))
        centered(d, CAPTION_Y, CFG["texts"][clip["caption"]][lang], font(lang, 20), (255, 255, 255, 255))
    if "badge" in clip:
        f = font(lang, 40)
        b = d.textbbox((0, 0), clip["badge"], font=f)
        outlined(d, (W - 24 - (b[2] - b[0]) - b[0], 26 - b[1]), clip["badge"], f, GOLD + (255,))
    path = os.path.join(TMP, lang, clip["id"] + "_over.png")
    big(im).save(path)
    return path


def card_png(lang: str, kind: str) -> str:
    """로고 화면·마지막 화면: 라이브러리 배경을 어둡게 + 언어별 로고 (+ 안내 두 줄)"""
    bg = Image.open(os.path.join(STORE, "library_hero.png")).convert("RGB")
    s = max(W * SCALE / bg.width, H * SCALE / bg.height)
    bg = bg.resize((round(bg.width * s), round(bg.height * s)), Image.Resampling.LANCZOS)
    x0, y0 = (bg.width - W * SCALE) // 2, (bg.height - H * SCALE) // 2
    bg = ImageEnhance.Brightness(bg.crop((x0, y0, x0 + W * SCALE, y0 + H * SCALE))).enhance(0.35)
    logo = Image.open(os.path.join(STORE, lang, "library_logo.png")).convert("RGBA")
    lw = 1100 if kind == "logo" else 900
    lh = round(logo.height * lw / logo.width)
    max_h = 520 if kind == "logo" else 380
    if lh > max_h:
        lw, lh = round(lw * max_h / lh), max_h
    logo = logo.resize((lw, lh), Image.Resampling.LANCZOS)
    ly = (H * SCALE - lh) // 2 if kind == "logo" else 150 + (380 - lh) // 2
    bg.paste(logo, ((W * SCALE - lw) // 2, ly), logo)
    if kind == "end":
        txt = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(txt)
        centered(d, 214, CFG["texts"]["end_1"][lang], font(lang, 20), GOLD + (255,))
        centered(d, 250, CFG["texts"]["end_2"][lang], font(lang, 20), (255, 255, 255, 255))
        big_txt = big(txt)
        bg.paste(big_txt, (0, 0), big_txt)
    path = os.path.join(TMP, lang, kind + "_card.png")
    bg.save(path)
    return path


def record(lang: str, clip: dict, force: bool) -> str:
    avi = os.path.join(TMP, lang, clip["id"] + ".avi")
    if os.path.exists(avi) and not force:
        return avi
    args = [GODOT, "--path", GAME, "--resolution", "%dx%d" % (W, H), "--fixed-fps", str(CFG["fps"]),
            "--write-movie", avi, "res://tools/store_shots.tscn", "--",
            "--shots=0", "--mute_music=1", "--secs=%s" % clip["secs"]] + clip["args"]
    if lang != "ko":
        args.append("--lang=" + lang)
    print("  녹화", clip["id"])
    subprocess.run(args, capture_output=True, timeout=300)
    if not os.path.exists(avi):
        raise SystemExit("녹화 안 됨: " + clip["id"])
    return avi


def segment(lang: str, i: int, clip: dict, force: bool) -> str:
    """장면 하나 → 1920×1080·30fps·스테레오 48kHz MP4 조각 (앞뒤 짧은 페이드)"""
    seg = os.path.join(TMP, lang, "seg_%02d.mp4" % i)
    hold = float(clip.get("hold", 0.0))      # 마지막 화면을 이만큼 멈춰 둠 (뽑기 카드가 뒤집힌 순간)
    n = float(clip["len"]) + hold
    fade = float(clip.get("fade", CFG["fade"]))
    vf_fade = "fade=t=in:st=0:d=%.2f,fade=t=out:st=%.2f:d=%.2f" % (fade, n - fade, fade) if fade > 0 else "null"
    enc = ["-c:v", "libx264", "-preset", "medium", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(CFG["fps"]),
           "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-t", "%.3f" % n]
    if "card" in clip:
        png = card_png(lang, clip["card"])
        run([FFMPEG, "-y", "-loop", "1", "-framerate", str(CFG["fps"]), "-i", png,
             "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo",
             "-filter_complex", "[0:v]%s[v]" % vf_fade, "-map", "[v]", "-map", "1:a"] + enc + [seg])
        return seg
    avi = record(lang, clip, force)
    over = overlay_png(lang, clip)
    inputs = ["-ss", str(clip["from"]), "-t", "%.3f" % float(clip["len"]), "-i", avi]
    v = "[0:v]scale=%d:%d:flags=neighbor,setsar=1,tpad=stop_mode=clone:stop_duration=%.2f[s]" % (W * SCALE, H * SCALE, hold)
    if over:
        inputs += ["-loop", "1", "-i", over]
        v += ";[s][1:v]overlay=0:0:shortest=1[o];[o]%s[v]" % vf_fade
    else:
        v += ";[s]%s[v]" % vf_fade
    a = "[0:a]aresample=48000,aformat=channel_layouts=stereo,volume=%.2f,apad=whole_dur=%.3f" % (float(CFG["sfx_volume"]), n)
    if fade > 0:
        a += ",afade=t=in:st=0:d=%.2f,afade=t=out:st=%.2f:d=%.2f" % (fade, n - fade, fade)
    a += "[a]"
    run([FFMPEG, "-y"] + inputs + ["-filter_complex", v + ";" + a, "-map", "[v]", "-map", "[a]"] + enc + [seg])
    return seg


def build(lang: str, force: bool) -> None:
    os.makedirs(os.path.join(TMP, lang), exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    print("[%s]" % lang)
    segs = [segment(lang, i, c, force) for i, c in enumerate(CFG["clips"])]
    total = sum(float(c["len"]) + float(c.get("hold", 0.0)) for c in CFG["clips"])
    listing = os.path.join(TMP, lang, "list.txt")
    with open(listing, "w", encoding="utf-8") as f:
        for s in segs:
            f.write("file '%s'\n" % s.replace("\\", "/"))
    joined = os.path.join(TMP, lang, "joined.mp4")
    run([FFMPEG, "-y", "-f", "concat", "-safe", "0", "-i", listing, "-c", "copy", joined])
    out = os.path.join(OUT, "wyrmspire_trailer_%s.mp4" % lang)
    music = os.path.join(GAME, CFG["music"])
    a = ("[1:a]volume=%.2f,afade=t=in:st=0:d=0.5,afade=t=out:st=%.2f:d=2.5[m];"
         "[0:a][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[a]") % (float(CFG["music_volume"]), total - 2.5)
    run([FFMPEG, "-y", "-i", joined, "-i", music, "-filter_complex", a, "-map", "0:v", "-map", "[a]",
         "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-t", "%.3f" % total, "-movflags", "+faststart", out])
    print("  →", out, "%.1f초" % total)


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    force = "--force" in sys.argv
    langs = [a for a in sys.argv[1:] if not a.startswith("--")] or ["ko", "en", "zh_CN"]
    for lang in langs:
        build(lang, force)


if __name__ == "__main__":
    main()
