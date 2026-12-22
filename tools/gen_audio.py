#!/usr/bin/env python3
"""Generates all ATLAS AR sound effects as 22 kHz 16-bit mono WAV files.
Pure Python (no dependencies). Run from the project root:
    python3 tools/gen_audio.py
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio")
random.seed(42)


def write_wav(name, samples):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        peak = max(1e-6, max(abs(s) for s in samples))
        scale = 0.85 / peak if peak > 0.85 else 1.0
        frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * scale)) * 32767)) for s in samples)
        w.writeframes(frames)
    return path


def env_ad(i, n, attack=0.01, decay=1.0):
    t = i / RATE
    a = min(1.0, t / max(1e-5, attack))
    d = math.exp(-t * decay)
    return a * d


def env_adsr(i, n, a=0.01, d=0.05, s=0.7, r=0.05):
    t = i / RATE
    dur = n / RATE
    if t < a:
        return t / a
    if t < a + d:
        return 1.0 - (1.0 - s) * (t - a) / d
    if t < dur - r:
        return s
    return max(0.0, s * (dur - t) / max(1e-5, r))


def laser(name, start_f, end_f, dur, decay=18.0, vibrato=0.0, noise=0.15, sweep_pow=1.0):
    n = int(RATE * dur)
    out = []
    phase = 0.0
    for i in range(n):
        p = i / n
        t = i / RATE
        f = start_f + (end_f - start_f) * (p ** sweep_pow)
        if vibrato:
            f *= 1.0 + 0.04 * math.sin(2 * math.pi * vibrato * t)
        phase += 2 * math.pi * f / RATE
        sq = math.sin(phase) + 0.35 * math.sin(2 * phase) + 0.18 * math.sin(3 * phase)
        s = sq * env_ad(i, n, 0.004, decay)
        s += noise * random.uniform(-1, 1) * env_ad(i, n, 0.001, decay * 3.0)
        # subtle low thump
        s += 0.35 * math.sin(2 * math.pi * 70 * t) * env_ad(i, n, 0.002, decay * 1.4)
        out.append(s * 0.6)
    write_wav(name, out)


def reload_sound(name, clicks=3, total=0.9, pitch=520.0):
    n = int(RATE * total)
    out = [0.0] * n
    for c in range(clicks):
        start = int(n * (c / clicks) * 0.85)
        length = int(RATE * 0.09)
        f = pitch * (1.0 + 0.25 * c)
        for i in range(length):
            if start + i >= n:
                break
            t = i / RATE
            out[start + i] += (math.sin(2 * math.pi * f * t) * 0.5 + random.uniform(-1, 1) * 0.35) * env_ad(i, length, 0.001, 55.0) * 0.8
        # servo whirr
        wlen = int(RATE * 0.16)
        for i in range(wlen):
            if start + length + i >= n:
                break
            t = i / RATE
            out[start + length + i] += 0.16 * math.sin(2 * math.pi * (180 + 900 * t) * t) * env_ad(i, wlen, 0.01, 12.0)
    write_wav(name, out)


def blip(name, f=880.0, dur=0.07, decay=45.0, harmonic=0.3):
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        s = math.sin(2 * math.pi * f * t) + harmonic * math.sin(2 * math.pi * f * 2 * t)
        out.append(s * env_ad(i, n, 0.002, decay) * 0.6)
    write_wav(name, out)


def hit_sound(name, dur=0.12, f0=260.0, noise=0.4, decay=30.0):
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        f = f0 * (1.0 - 0.5 * i / n)
        s = math.sin(2 * math.pi * f * t) * 0.8 + noise * random.uniform(-1, 1)
        out.append(s * env_ad(i, n, 0.001, decay))
    write_wav(name, out)


def shield_sound(name, dur=0.3, base=520.0):
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        f = base + 700.0 * math.sin(2 * math.pi * 9 * t) * 0.3 + 900 * t
        s = math.sin(2 * math.pi * f * t) * 0.6 + 0.25 * math.sin(2 * math.pi * f * 1.5 * t + 1.3)
        s += 0.15 * random.uniform(-1, 1)
        out.append(s * env_ad(i, n, 0.003, 12.0))
    write_wav(name, out)


def elimination_sound(name):
    dur = 0.75
    n = int(RATE * dur)
    out = []
    phase = 0.0
    phase2 = 0.0
    for i in range(n):
        t = i / RATE
        p = i / n
        f1 = 880.0 * (1.0 - 0.72 * p)
        f2 = 440.0 * (1.0 - 0.6 * p)
        phase += 2 * math.pi * f1 / RATE
        phase2 += 2 * math.pi * f2 / RATE
        s = math.sin(phase) * 0.45 + math.sin(phase2) * 0.35 + 0.2 * math.sin(phase * 2.01)
        s += 0.25 * random.uniform(-1, 1) * math.exp(-t * 9.0)
        out.append(s * env_ad(i, n, 0.005, 2.4))
    write_wav(name, out)


def match_sound(name, up=True):
    notes = [392.0, 523.25, 659.25, 783.99] if up else [783.99, 659.25, 523.25, 392.0]
    step = 0.14 if up else 0.17
    total = step * len(notes) + 0.45
    n = int(RATE * total)
    out = [0.0] * n
    for k, f in enumerate(notes):
        start = int(RATE * step * k)
        length = int(RATE * 0.5)
        for i in range(length):
            if start + i >= n:
                break
            t = i / RATE
            s = math.sin(2 * math.pi * f * t) + 0.3 * math.sin(2 * math.pi * f * 2 * t) + 0.15 * math.sin(2 * math.pi * f * 3 * t)
            out[start + i] += s * env_ad(i, length, 0.008, 7.0) * 0.35
    write_wav(name, out)


def ambient_sound(name, dur=4.0):
    n = int(RATE * dur)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / RATE
        # Slow pad with detuned low oscillators + filtered noise. Seamless loop:
        # all components use whole cycles over the loop length.
        s = 0.30 * math.sin(2 * math.pi * 55.0 * 4 * t / dur * 1.0) * 0.0
        s += 0.30 * math.sin(2 * math.pi * (55.0 * round(55.0 * dur) / dur if False else 27.5) * 2 * t)
        s += 0.22 * math.sin(2 * math.pi * 41.25 * t + 0.7)
        s += 0.12 * math.sin(2 * math.pi * 82.5 * t * 0.5 + 1.1)
        mod = 0.5 + 0.5 * math.sin(2 * math.pi * (2.0 / dur) * t)
        lp = lp * 0.985 + random.uniform(-1, 1) * 0.015
        s += lp * 0.9 * (0.4 + 0.6 * mod)
        s += 0.06 * math.sin(2 * math.pi * 220.0 * t) * mod
        # fade edges to avoid clicks at the loop point
        edge = min(1.0, min(i, n - 1 - i) / (RATE * 0.15))
        out.append(s * edge * 0.5)
    write_wav(name, out)


def main():
    laser("laser_rifle.wav", 1250, 240, 0.20, decay=20.0, vibrato=0.0, noise=0.12)
    laser("laser_rapid.wav", 1700, 520, 0.11, decay=34.0, vibrato=0.0, noise=0.10)
    laser("laser_cannon.wav", 420, 70, 0.55, decay=8.0, vibrato=0.0, noise=0.22, sweep_pow=0.7)
    laser("laser_precision.wav", 2600, 180, 0.34, decay=11.0, vibrato=14.0, noise=0.06)
    laser("laser_experimental.wav", 900, 1900, 0.26, decay=14.0, vibrato=26.0, noise=0.2)
    reload_sound("reload_rifle.wav", 3, 1.3, 500.0)
    reload_sound("reload_rapid.wav", 4, 1.0, 620.0)
    reload_sound("reload_cannon.wav", 2, 2.0, 300.0)
    reload_sound("reload_precision.wav", 3, 1.6, 420.0)
    reload_sound("reload_experimental.wav", 4, 1.8, 700.0)
    hit_sound("hit.wav", 0.13, 240.0, 0.45)
    hit_sound("hitmarker.wav", 0.06, 1900.0, 0.05, 60.0)
    hit_sound("dry_fire.wav", 0.07, 1300.0, 0.1, 70.0)
    shield_sound("shield_hit.wav", 0.28, 520.0)
    shield_sound("shield_break.wav", 0.5, 340.0)
    elimination_sound("elimination.wav")
    blip("ui_click.wav", 900.0, 0.05, 55.0)
    blip("ui_back.wav", 520.0, 0.07, 40.0)
    blip("ui_confirm.wav", 1320.0, 0.12, 26.0, 0.4)
    blip("respawn.wav", 660.0, 0.3, 8.0, 0.5)
    match_sound("match_start.wav", True)
    match_sound("match_end.wav", False)
    ambient_sound("ambient.wav", 4.0)
    files = sorted(os.listdir(OUT))
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in files)
    print(f"generated {len(files)} audio files, {total/1024:.0f} KB total")


if __name__ == "__main__":
    main()
