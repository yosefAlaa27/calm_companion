"""Generates seamless looping CC0 focus sounds in assets/sounds/.

All audio is synthesized programmatically (100% original, CC0 1.0 Public Domain).
Sample rate: 16000 Hz, 16-bit mono WAV (~64-192 KB each, < 1 MB total).
"""

import math
import os
import random
import struct
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "sounds")
SR = 16000


def write_wav(filename: str, samples: list[float]):
    path = os.path.join(OUT_DIR, filename)
    os.makedirs(OUT_DIR, exist_ok=True)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        frames = bytearray()
        for s in samples:
            clamped = max(-1.0, min(1.0, s))
            frames.extend(struct.pack("<h", int(clamped * 32767)))
        wf.writeframes(bytes(frames))
    size_kb = os.path.getsize(path) / 1024
    print(f"Wrote {filename} ({len(samples)/SR:.1f}s, {size_kb:.1f} KB)")


def crossfade_loop(samples: list[float], fade_sec: float = 0.25) -> list[float]:
    n = len(samples)
    fade = min(int(fade_sec * SR), n // 4)
    out = list(samples)
    for i in range(fade):
        w = i / fade
        # Blend tail into head for a click-free seamless loop
        out[i] = samples[i] * w + samples[n - fade + i] * (1.0 - w)
    return out[: n - fade]


def gen_tick_clock():
    # 2.0s seamless loop: tick at 0.0s (higher wood/metal), tock at 1.0s (lower)
    n = 2 * SR
    buf = [0.0] * n
    rng = random.Random(101)
    for start_sec, freq, amp in [(0.05, 1800.0, 0.45), (1.05, 1350.0, 0.36)]:
        s0 = int(start_sec * SR)
        dur = int(0.035 * SR)
        for i in range(dur):
            t = i / SR
            env = math.exp(-t * 140.0)
            tone = math.sin(2 * math.pi * freq * t) * 0.7 + (rng.uniform(-1, 1) * 0.3)
            if s0 + i < n:
                buf[s0 + i] += tone * env * amp
    write_wav("focus_tick_clock.wav", buf)


def gen_tick_digital():
    # 2.0s seamless loop: soft clean digital tick every 1.0s
    n = 2 * SR
    buf = [0.0] * n
    for start_sec in [0.05, 1.05]:
        s0 = int(start_sec * SR)
        dur = int(0.028 * SR)
        for i in range(dur):
            t = i / SR
            env = math.exp(-t * 170.0)
            tone = math.sin(2 * math.pi * 2400.0 * t)
            if s0 + i < n:
                buf[s0 + i] += tone * env * 0.32
    write_wav("focus_tick_digital.wav", buf)


def gen_rain():
    # 4.25s -> 4.0s seamless loop: gentle filtered rain noise
    rng = random.Random(202)
    n = int(4.25 * SR)
    buf = [0.0] * n
    lp1 = 0.0
    lp2 = 0.0
    for i in range(n):
        w = rng.uniform(-1.0, 1.0)
        lp1 = 0.78 * lp1 + 0.22 * w
        lp2 = 0.92 * lp2 + 0.08 * lp1
        # Mix soft drizzle hiss + body
        val = (lp1 * 0.45 + lp2 * 0.55) * 0.38
        buf[i] = val
    write_wav("focus_rain.wav", crossfade_loop(buf, 0.25))


def gen_wind():
    # 4.25s -> 4.0s seamless loop: slow modulated low-pass breeze
    rng = random.Random(303)
    n = int(4.25 * SR)
    buf = [0.0] * n
    lp = 0.0
    for i in range(n):
        t = i / SR
        w = rng.uniform(-1.0, 1.0)
        lp = 0.955 * lp + 0.045 * w
        mod = 0.55 + 0.45 * math.sin(2 * math.pi * t / 4.0)
        buf[i] = lp * mod * 0.75
    write_wav("focus_wind.wav", crossfade_loop(buf, 0.25))


def gen_forest():
    # 4.25s -> 4.0s seamless loop: soft breeze + gentle distant harmonic bird chirps
    rng = random.Random(404)
    n = int(4.25 * SR)
    buf = [0.0] * n
    lp = 0.0
    for i in range(n):
        w = rng.uniform(-1.0, 1.0)
        lp = 0.94 * lp + 0.06 * w
        buf[i] = lp * 0.35
    # Add 3 soft distant chirps
    for start_sec, f0, f1 in [(0.6, 2200.0, 2900.0), (1.9, 2600.0, 2100.0), (3.1, 2400.0, 3100.0)]:
        s0 = int(start_sec * SR)
        dur = int(0.14 * SR)
        for i in range(dur):
            t = i / SR
            frac = i / dur
            env = math.sin(math.pi * frac) ** 2
            freq = f0 + (f1 - f0) * frac
            if s0 + i < n:
                buf[s0 + i] += math.sin(2 * math.pi * freq * t) * env * 0.07
    write_wav("focus_forest.wav", crossfade_loop(buf, 0.25))


def gen_white_noise():
    # 4.25s -> 4.0s seamless loop: warm brown/pink study noise
    rng = random.Random(505)
    n = int(4.25 * SR)
    buf = [0.0] * n
    b0 = b1 = b2 = 0.0
    for i in range(n):
        w = rng.uniform(-1.0, 1.0)
        b0 = 0.997 * b0 + w * 0.029
        b1 = 0.985 * b1 + w * 0.032
        b2 = 0.950 * b2 + w * 0.048
        buf[i] = (b0 + b1 + b2 + w * 0.015) * 0.45
    write_wav("focus_white_noise.wav", crossfade_loop(buf, 0.25))


def gen_ocean():
    # 6.25s -> 6.0s seamless loop: rhythmic ocean wave swell
    rng = random.Random(606)
    n = int(6.25 * SR)
    buf = [0.0] * n
    lp = 0.0
    for i in range(n):
        t = i / SR
        w = rng.uniform(-1.0, 1.0)
        lp = 0.93 * lp + 0.07 * w
        swell = 0.30 + 0.70 * (0.5 - 0.5 * math.cos(2 * math.pi * t / 6.0))
        buf[i] = lp * swell * 0.65
    write_wav("focus_ocean.wav", crossfade_loop(buf, 0.25))


def gen_fireplace():
    # 4.25s -> 4.0s seamless loop: warm low rumble + soft crackles
    rng = random.Random(707)
    n = int(4.25 * SR)
    buf = [0.0] * n
    lp = 0.0
    for i in range(n):
        w = rng.uniform(-1.0, 1.0)
        lp = 0.97 * lp + 0.03 * w
        buf[i] = lp * 0.65
    for _ in range(28):
        pos = rng.randint(int(0.1 * SR), n - int(0.3 * SR))
        amp = rng.uniform(0.08, 0.22)
        for j in range(int(0.012 * SR)):
            env = math.exp(-j / (0.003 * SR))
            buf[pos + j] += rng.uniform(-1.0, 1.0) * env * amp
    write_wav("focus_fireplace.wav", crossfade_loop(buf, 0.25))


if __name__ == "__main__":
    gen_tick_clock()
    gen_tick_digital()
    gen_rain()
    gen_wind()
    gen_forest()
    gen_white_noise()
    gen_ocean()
    gen_fireplace()
