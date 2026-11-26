"""TopView로 만든 효과음·음악 원본을 게임용으로 가공해서 game/assets/audio/에 넣는다.

원본은 08_사운드/원본_TopView/ (읽기만 함):
  sfx/<이름>.wav   효과음 원본 (스테레오 24kHz, 2.5~7.5초)
  music/<이름>.mp3 음악 원본

효과음 가공 (파이썬 기본 기능만 씀, 외부 도구 없음):
  모노로 합치기 → 앞쪽 무음 자르기 → 소리마다 정한 최대 길이로 자르기 → 끝 페이드아웃 → 최대 소리 -1dB로 맞추기
음악은 MP3 그대로 복사 (반복 재생은 Godot 가져오기 설정과 AudioBus가 맡음).

실행 (프로젝트 폴더 game/ 에서):  python tools/prepare_audio.py
"""
import array
import os
import shutil
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))          # game/
SRC = os.path.join(os.path.dirname(ROOT), "08_사운드", "원본_TopView")
SFX_OUT = os.path.join(ROOT, "assets", "audio", "sfx")
MUSIC_OUT = os.path.join(ROOT, "assets", "audio", "music")

# 효과음 최대 길이(초). 게임에서 자주·빨리 겹쳐 울리는 소리일수록 짧게
MAX_LEN = {
    "hit_light": 0.4, "hit_heavy": 0.6, "crit": 0.6, "swing": 0.35, "player_hurt": 0.5, "enemy_die": 0.7,
    "dodge": 0.4, "jump": 0.35, "guard": 0.4, "guard_break": 0.9, "skill": 0.8, "ultimate": 1.6,
    "explosion": 1.4, "freeze": 1.0, "gold": 0.7, "potion": 1.2, "level_up": 2.0, "shield": 0.6,
    "avalanche": 2.5, "boss_warn": 1.2, "boss_phase": 2.0, "boss_die": 2.5, "floor_clear": 3.0, "wipe": 3.0,
    "go": 0.8, "card_pick": 0.6, "pause": 0.5, "ui_move": 0.15, "ui_select": 0.3, "ui_back": 0.3,
}
PEAK = 0.89          # -1dB
START_GATE = 0.04    # 최대 소리의 4%보다 작으면 앞쪽 무음으로 봄
PRE_ROLL = 0.005     # 소리 시작 5ms 전부터 남김
TAIL_GATE = 0.01     # 끝쪽 무음도 자름


def read_mono(path: str) -> tuple[list[float], int]:
    with wave.open(path) as w:
        ch, rate, width, n = w.getnchannels(), w.getframerate(), w.getsampwidth(), w.getnframes()
        raw = w.readframes(n)
    assert width == 2, f"16비트만 지원: {path}"
    s = array.array("h", raw)
    mono = [(sum(s[i:i + ch]) / ch) / 32768.0 for i in range(0, len(s), ch)]
    return mono, rate


def process(name: str, samples: list[float], rate: int) -> list[float]:
    peak = max((abs(x) for x in samples), default=0.0) or 1.0
    start = next((i for i, x in enumerate(samples) if abs(x) >= peak * START_GATE), 0)
    start = max(0, start - int(PRE_ROLL * rate))
    end = len(samples)
    while end > start + 1 and abs(samples[end - 1]) < peak * TAIL_GATE:
        end -= 1
    out = samples[start:min(end, start + int(MAX_LEN.get(name, 1.0) * rate))]
    fade = min(int(0.06 * rate), len(out) // 4)   # 끝 60ms(짧으면 1/4) 페이드아웃
    for i in range(fade):
        out[len(out) - fade + i] *= 1.0 - (i + 1) / fade
    p = max((abs(x) for x in out), default=0.0) or 1.0
    return [x * PEAK / p for x in out]


def write_mono(path: str, samples: list[float], rate: int) -> None:
    data = array.array("h", (max(-32767, min(32767, int(round(x * 32767)))) for x in samples))
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(data.tobytes())


def main() -> None:
    os.makedirs(SFX_OUT, exist_ok=True)
    os.makedirs(MUSIC_OUT, exist_ok=True)
    for f in sorted(os.listdir(os.path.join(SRC, "sfx"))):
        name = os.path.splitext(f)[0]
        samples, rate = read_mono(os.path.join(SRC, "sfx", f))
        out = process(name, samples, rate)
        write_mono(os.path.join(SFX_OUT, name + ".wav"), out, rate)
        print(f"효과음 {name}: {len(samples) / rate:.2f}초 → {len(out) / rate:.2f}초")
    for f in sorted(os.listdir(os.path.join(SRC, "music"))):
        shutil.copyfile(os.path.join(SRC, "music", f), os.path.join(MUSIC_OUT, f))
        print(f"음악 {f}")


if __name__ == "__main__":
    main()
