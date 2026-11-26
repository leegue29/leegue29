"""드래곤 입장 영상(TopView AI, mp4)을 Godot이 재생하는 Ogg Theora(ogv)로 바꿔 game/assets/video/에 넣는다.

원본은 11_드래곤영상/원본_TopView/intro_<드래곤>.mp4 (읽기만 함). 첫 장면 그림(intro_<드래곤>.png)도 같은 폴더.
가공: 640×360(게임 기준 해상도)으로 줄이고 Theora 화질 8, 소리가 있으면 Vorbis로.
ffmpeg가 필요함 (winget install Gyan.FFmpeg.Essentials).

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_intro_videos.py
"""
import glob
import os
import shutil
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(os.path.dirname(ROOT), "11_드래곤영상", "원본_TopView")
OUT = os.path.join(ROOT, "assets", "video")
DRAGONS = ["green_dragon", "silver_dragon"]


def find_ffmpeg() -> str:
    found = shutil.which("ffmpeg")
    if found:
        return found
    pattern = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\Gyan.FFmpeg*\*\bin\ffmpeg.exe")
    hits = glob.glob(pattern)
    if not hits:
        raise SystemExit("ffmpeg를 찾지 못함: winget install Gyan.FFmpeg.Essentials")
    return hits[0]


def main() -> None:
    ffmpeg = find_ffmpeg()
    os.makedirs(OUT, exist_ok=True)
    for d in DRAGONS:
        src = os.path.join(SRC, f"intro_{d}.mp4")
        dst = os.path.join(OUT, f"intro_{d}.ogv")
        subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", src,
                        "-vf", "scale=640:360:flags=lanczos,fps=30",
                        "-c:v", "libtheora", "-q:v", "8",
                        "-c:a", "libvorbis", "-q:a", "5", dst], check=True)
        print(d, os.path.getsize(dst) // 1024, "KB")


if __name__ == "__main__":
    main()
