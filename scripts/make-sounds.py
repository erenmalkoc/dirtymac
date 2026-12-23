#!/usr/bin/env python3
"""Writes the sound cues in dirtymac/Sounds.

    python3 scripts/make-sounds.py

The cues are computed, not recorded, so they carry no licence. All four
share one voice, a soft wooden mallet, and one chord (D, A), so they are
heard as one family: locking falls, unlocking rises, the tick is a single
dry tap and the warning knocks twice, low. Same input, same bytes.
"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 44_100
OUT = Path(__file__).resolve().parent.parent / "dirtymac" / "Sounds"
D4, A4, D5, A5, D6 = 293.66, 440.00, 587.33, 880.00, 1174.66


def note(freq, decay, level=1.0, bright=1.0):
    """One mallet stroke: the bar, its two upper modes and the felt's thud.
    `decay` is the time in seconds until the bar is 60 dB down."""
    rng = random.Random(round(freq * 100))
    modes = [(1.0, 1.0, decay), (3.93, 0.16 * bright, decay * 0.28), (9.2, 0.035 * bright, decay * 0.10)]
    out, low = [], 0.0
    for i in range(int(decay * RATE)):
        t = i / RATE
        value = sum(a * math.sin(2 * math.pi * freq * r * t) * 10 ** (-3 * t / d)
                    for r, a, d in modes if freq * r < 16_000)
        low += 0.18 * (rng.uniform(-1, 1) - low)
        value += 0.5 * low * math.exp(-t / 0.004)
        out.append(level * value * min(1.0, t / 0.002))
    return out


def mix(strokes):
    """`strokes` is a list of (start in seconds, samples)."""
    out = [0.0] * max(int(s * RATE) + len(x) for s, x in strokes)
    for start, samples in strokes:
        offset = int(start * RATE)
        for i, value in enumerate(samples):
            out[offset + i] += value
    return out


def write(name, samples, peak):
    top = max(abs(v) for v in samples)
    fade = int(0.02 * RATE)
    data = bytearray()
    for i, value in enumerate(samples):
        tail = min(1.0, (len(samples) - 1 - i) / fade)
        data += struct.pack("<h", round(value / top * peak * tail * 32767))
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(bytes(data))


# Peaks keep each cue about as loud as the system sound it replaced.
OUT.mkdir(exist_ok=True)
write("cue-locked", mix([(0, note(A5, 0.35, 0.8)), (0.10, note(D5, 0.60))]), 0.18)
write("cue-tick", note(A5, 0.14, bright=1.6), 0.32)
write("cue-unlocked", mix([(0, note(D5, 0.60, 0.8)), (0.10, note(A5, 0.70, 0.85)), (0.20, note(D6, 1.00))]), 0.25)
write("cue-warning", mix([(0, note(A4, 0.32, bright=2.2)), (0.16, note(D4, 0.65, bright=2.2))]), 0.33)
