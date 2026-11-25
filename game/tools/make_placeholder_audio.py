"""임시 소리 만들기: 8비트 느낌 효과음과 짧은 음악 루프를 수식으로 합성해서 game/assets/audio/에 WAV로 씀.

진짜 소리 자료가 생기면 같은 이름의 파일로 바꾸거나, config/prototype_tuning.json의 audio 표에서 경로만 바꾸면 됨.
외부 라이브러리 없이 파이썬 표준 모듈(wave, math, random)만 씀. 결과는 늘 같음(난수 씨앗 고정).

사용법 (game 폴더에서):
    python tools/make_placeholder_audio.py
"""

import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
ROOT = Path(__file__).resolve().parent.parent / "assets" / "audio"
rng = random.Random(7)


# ---------------------------------------------------------------- 기본 파형

def square(phase: float, duty: float = 0.5) -> float:
    return 1.0 if (phase % 1.0) < duty else -1.0


def triangle(phase: float) -> float:
    p = phase % 1.0
    return 4.0 * p - 1.0 if p < 0.5 else 3.0 - 4.0 * p


def note_hz(n: int) -> float:
    """MIDI 번호 → 주파수"""
    return 440.0 * 2 ** ((n - 69) / 12.0)


def tone(dur: float, f0: float, f1: float | None = None, wave_fn=square, duty: float = 0.5,
         vol: float = 0.5, attack: float = 0.005, curve: float = 1.0) -> list[float]:
    """f0 → f1로 미끄러지는 음, 끝으로 갈수록 작아짐"""
    n = int(dur * RATE)
    f1 = f0 if f1 is None else f1
    out, phase = [], 0.0
    for i in range(n):
        t = i / n
        f = f0 + (f1 - f0) * t
        phase += f / RATE
        env = min(1.0, i / max(1, attack * RATE)) * (1.0 - t) ** curve
        s = wave_fn(phase, duty) if wave_fn is square else wave_fn(phase)
        out.append(s * vol * env)
    return out


def noise(dur: float, vol: float = 0.5, lowpass: float = 1.0, curve: float = 1.5, highpass: float = 0.0) -> list[float]:
    """잡음 (lowpass 0~1: 작을수록 둔탁, highpass 0~1: 클수록 쉭)"""
    n = int(dur * RATE)
    out, lp, hp_prev, hp_out = [], 0.0, 0.0, 0.0
    for i in range(n):
        t = i / n
        x = rng.uniform(-1, 1)
        lp += (x - lp) * lowpass
        y = lp
        if highpass > 0:
            hp_out = highpass * (hp_out + y - hp_prev)
            hp_prev = y
            y = hp_out
        out.append(y * vol * (1.0 - t) ** curve)
    return out


def mix(*parts: list[float], offsets: list[float] | None = None) -> list[float]:
    offsets = offsets or [0.0] * len(parts)
    length = max(int(o * RATE) + len(p) for p, o in zip(parts, offsets))
    out = [0.0] * length
    for p, o in zip(parts, offsets):
        start = int(o * RATE)
        for i, s in enumerate(p):
            out[start + i] += s
    return out


def seq(*parts: list[float]) -> list[float]:
    out: list[float] = []
    for p in parts:
        out.extend(p)
    return out


def arp(notes: list[int], step: float, vol: float = 0.35, duty: float = 0.25) -> list[float]:
    return seq(*[tone(step, note_hz(n), wave_fn=square, duty=duty, vol=vol, curve=0.6) for n in notes])


def write(path: Path, data: list[float], peak: float = 0.9) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    m = max(1e-6, max(abs(s) for s in data))
    k = min(1.0, peak / m)
    frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * k)) * 32767)) for s in data)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(frames)


# ---------------------------------------------------------------- 효과음

def sfx() -> dict[str, list[float]]:
    s: dict[str, list[float]] = {}
    s["swing"] = noise(0.09, 0.5, lowpass=0.6, highpass=0.6, curve=2)
    s["hit_light"] = mix(noise(0.07, 0.6, lowpass=0.5, curve=2), tone(0.07, 220, 90, vol=0.4, duty=0.5))
    s["hit_heavy"] = mix(noise(0.16, 0.7, lowpass=0.25, curve=1.5), tone(0.16, 140, 50, vol=0.5, duty=0.5))
    s["crit"] = mix(s["hit_heavy"], tone(0.18, 1320, 1320, vol=0.25, duty=0.25, curve=2), offsets=[0, 0.02])
    s["enemy_die"] = mix(tone(0.28, 420, 90, vol=0.4, duty=0.5), noise(0.2, 0.25, lowpass=0.3))
    s["player_hurt"] = mix(tone(0.16, 320, 140, vol=0.45, duty=0.125), noise(0.1, 0.3, lowpass=0.4))
    s["jump"] = tone(0.11, 220, 560, vol=0.35, duty=0.25, curve=0.5)
    s["dodge"] = noise(0.16, 0.45, lowpass=0.35, highpass=0.4, curve=1.2)
    s["guard"] = mix(tone(0.12, 900, vol=0.3, duty=0.5, curve=2), tone(0.12, 1350, vol=0.2, duty=0.25, curve=2))
    s["guard_break"] = mix(noise(0.35, 0.7, lowpass=0.5, curve=1.2), tone(0.35, 600, 120, vol=0.35))
    s["skill"] = arp([72, 76, 79, 84], 0.045, vol=0.3)
    s["ultimate"] = mix(tone(0.7, 110, 880, vol=0.35, duty=0.25, curve=0.4), noise(0.7, 0.35, lowpass=0.2, curve=0.8),
                        arp([60, 64, 67, 72, 76, 79, 84], 0.07, vol=0.2), offsets=[0, 0, 0.1])
    s["potion"] = arp([76, 79, 83, 88, 91], 0.06, vol=0.28, duty=0.5)
    s["explosion"] = mix(noise(0.55, 0.8, lowpass=0.12, curve=1.3), tone(0.4, 90, 35, vol=0.45))
    s["boss_warn"] = seq(tone(0.12, 130, 120, vol=0.5, duty=0.5, curve=0.3), [0.0] * int(0.05 * RATE),
                         tone(0.12, 130, 120, vol=0.5, duty=0.5, curve=0.3))
    s["boss_phase"] = mix(noise(0.7, 0.6, lowpass=0.15, curve=0.9), tone(0.7, 160, 60, vol=0.4, duty=0.125, curve=0.7))
    s["boss_die"] = mix(tone(1.2, 500, 40, vol=0.4, duty=0.5, curve=0.6), noise(1.2, 0.6, lowpass=0.2, curve=1.0))
    s["go"] = arp([72, 79], 0.1, vol=0.35, duty=0.5)
    s["floor_clear"] = seq(arp([67, 72, 76, 79], 0.09, vol=0.32, duty=0.5),
                           tone(0.45, note_hz(84), vol=0.32, duty=0.5, curve=1.2))
    s["wipe"] = seq(arp([69, 65, 62], 0.18, vol=0.32, duty=0.5), tone(0.6, note_hz(57), vol=0.32, duty=0.5, curve=1.2))
    s["level_up"] = arp([72, 76, 79, 84, 88], 0.07, vol=0.3, duty=0.25)
    s["card_pick"] = tone(0.12, 880, 1320, vol=0.3, duty=0.25, curve=1)
    s["ui_move"] = tone(0.03, 1200, vol=0.18, duty=0.5, curve=1)
    s["ui_select"] = seq(tone(0.04, 880, vol=0.25, duty=0.5), tone(0.05, 1320, vol=0.25, duty=0.5))
    s["ui_back"] = seq(tone(0.04, 880, vol=0.22, duty=0.5), tone(0.05, 587, vol=0.22, duty=0.5))
    s["gold"] = seq(tone(0.05, 1568, vol=0.25, duty=0.5, curve=0.5), tone(0.12, 2093, vol=0.25, duty=0.5))
    s["freeze"] = mix(*[tone(0.3, 2000 + i * 330, vol=0.08, duty=0.5, curve=1.5) for i in range(4)],
                      offsets=[0, 0.03, 0.06, 0.09])
    s["shield"] = mix(tone(0.14, 1046, vol=0.25, duty=0.125, curve=1.5), tone(0.14, 1568, vol=0.15, duty=0.125, curve=1.5))
    s["avalanche"] = noise(0.9, 0.7, lowpass=0.06, curve=0.8)
    s["pause"] = seq(tone(0.05, 660, vol=0.25), tone(0.05, 440, vol=0.25))
    return s


# ---------------------------------------------------------------- 음악 (마디 단위로 끝이 처음과 이어짐)

def drum_kick() -> list[float]:
    return tone(0.12, 150, 40, wave_fn=triangle, vol=0.8, curve=1.5)


def drum_snare() -> list[float]:
    return noise(0.1, 0.45, lowpass=0.7, curve=2)


def drum_hat() -> list[float]:
    return noise(0.03, 0.18, lowpass=1.0, highpass=0.7, curve=2)


def song(bpm: float, chords: list[list[int]], bars_per_chord: int, scale: list[int], lead_rate: int,
         drums: str, lead_vol: float, seed: int, bass_style: str = "eighth") -> list[float]:
    """chords = [[근음, 3음, 5음], ...] (MIDI), 4/4 박자. 리드는 그 코드 음 + 음계에서 고름"""
    r = random.Random(seed)
    beat = 60.0 / bpm
    bar = beat * 4
    total = int(bar * bars_per_chord * len(chords) * RATE)
    out = [0.0] * total

    def put(part: list[float], at: float) -> None:
        i0 = int(at * RATE)
        for i, s in enumerate(part):
            j = (i0 + i) % total   # 끝을 넘으면 처음에 겹침 → 이음매 없음
            out[j] += s

    t = 0.0
    motif: list[int] = []
    for ci, ch in enumerate(chords):
        for b in range(bars_per_chord):
            # 베이스
            steps = 8 if bass_style == "eighth" else 4
            for k in range(steps):
                n = ch[0] - 24 + (12 if (bass_style == "eighth" and k % 2) else 0)
                put(tone(beat * 4 / steps * 0.9, note_hz(n), wave_fn=triangle, vol=0.5, curve=0.3), t + k * beat * 4 / steps)
            # 드럼
            for k in range(8):
                at = t + k * beat / 2
                if drums == "none":
                    continue
                if k in (0, 4) or (drums == "drive" and k in (3, 6)):
                    put(drum_kick(), at)
                if k in (2, 6) and drums != "soft":
                    put(drum_snare(), at)
                if drums != "soft" or k % 2 == 0:
                    put(drum_hat(), at)
            # 리드: 처음 두 마디 동기를 만들고 반복하며 조금씩 바꿈
            step = bar / lead_rate
            pool = sorted(set([c + 12 for c in ch] + [s + 12 for s in scale]))
            if not motif or (ci * bars_per_chord + b) % 4 == 0:
                motif = [r.choice(pool) if r.random() > 0.2 else -1 for _ in range(lead_rate)]
            for k, n in enumerate(motif):
                if n < 0:
                    continue
                shift = ch[0] - chords[0][0] if r.random() < 0.5 else 0
                note = n + shift if (n + shift) in pool else n
                put(tone(step * 0.85, note_hz(note), duty=0.25, vol=lead_vol, curve=0.8), t + k * step)
            # 화음 (얇게)
            for c in ch:
                put(tone(bar * 0.95, note_hz(c), duty=0.125, vol=0.06, curve=0.2), t)
            t += bar
    return out


def music() -> dict[str, list[float]]:
    a_minor = [57, 59, 60, 62, 64, 65, 67]
    d_minor = [62, 64, 65, 67, 69, 70, 72]
    return {
        # 로비·타이틀: 느리고 차분 (Am - F - C - G)
        "lobby": song(84, [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]], 2, a_minor, 4, "soft", 0.16, 11, "quarter"),
        # 전투: 빠르게 몰아침 (Am - G - F - E)
        "battle": song(138, [[57, 60, 64], [55, 59, 62], [53, 57, 60], [52, 56, 59]], 2, a_minor, 8, "beat", 0.15, 23),
        # 보스: 더 빠르고 무거움 (Dm - Bb - Gm - A)
        "boss": song(156, [[50, 53, 57], [46, 50, 53], [43, 46, 50], [45, 49, 52]], 2, d_minor, 8, "drive", 0.15, 37),
    }


def main() -> None:
    effects = sfx()
    for name, data in effects.items():
        write(ROOT / "sfx" / f"{name}.wav", data)
    for name, data in music().items():
        write(ROOT / "music" / f"{name}.wav", data, peak=0.7)
        print(f"음악 {name}: {len(data) / RATE:.1f}초")
    print(f"완료: 효과음 {len(effects)}개, 음악 3개 -> {ROOT}")


if __name__ == "__main__":
    main()
