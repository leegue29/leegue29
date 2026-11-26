"""직업 선택 화면의 3D 캐릭터(TopView AI)를 게임용으로 가공한다.

원본은 12_직업3D/원본_TopView/ (읽기만 함):
  <직업>.png   3D 렌더 그림 (키아트를 넣고 GPT Image 2.5 Flare로 다시 그림, 832×1248)
  <직업>.mp4   그 그림이 한 바퀴 도는 영상 (Wan 3.0, 첫 장면 = 끝 장면이라 반복 재생이 이어짐)
결과:
  game/assets/ui/class3d/<직업>.png      192×288 (영상이 없을 때 쓰는 그림)
  game/assets/video/class_<직업>.ogv     192×288, 소리 없음 (Godot은 Ogg Theora만 재생)
게임은 텍스처 필터가 Nearest라 화면 크기(SIZE) 그대로 만들어 1:1로 그린다.
ffmpeg가 필요함 (winget install Gyan.FFmpeg.Essentials).

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_class3d.py
"""
import os
import subprocess

from PIL import Image

from prepare_intro_videos import find_ffmpeg

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(os.path.dirname(ROOT), "12_직업3D", "원본_TopView")
OUT_IMG = os.path.join(ROOT, "assets", "ui", "class3d")
OUT_VID = os.path.join(ROOT, "assets", "video")
CLASSES = ["fighter", "paladin", "elf", "dwarf", "mage", "thief"]
SIZE = (192, 288)


def main() -> None:
    ffmpeg = find_ffmpeg()
    os.makedirs(OUT_IMG, exist_ok=True)
    os.makedirs(OUT_VID, exist_ok=True)
    for c in CLASSES:
        png = os.path.join(SRC, f"{c}.png")
        if os.path.exists(png):
            Image.open(png).convert("RGB").resize(SIZE, Image.Resampling.LANCZOS).save(
                os.path.join(OUT_IMG, f"{c}.png"), optimize=True)
        mp4 = os.path.join(SRC, f"{c}.mp4")
        if os.path.exists(mp4):
            dst = os.path.join(OUT_VID, f"class_{c}.ogv")
            subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", mp4,
                            "-vf", f"scale={SIZE[0]}:{SIZE[1]}:flags=lanczos,fps=24",
                            "-c:v", "libtheora", "-q:v", "9", "-an", dst], check=True)
        print(c, "그림" if os.path.exists(png) else "-", "영상" if os.path.exists(mp4) else "-")


if __name__ == "__main__":
    main()
