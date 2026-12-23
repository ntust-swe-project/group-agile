"""Synthesise the placeholder sound effects (issue #52): plain sine tones, no samples.

    python tools/sfx/make_sfx.py assets/audio
"""
import math
import os
import struct
import sys
import wave

RATE = 22050
# Name -> notes as (frequency Hz, start seconds, length seconds, volume).
SOUNDS = {
    "crisis": [(440, 0.0, 0.16, 0.5), (330, 0.18, 0.24, 0.5)],
    "fixed": [(660, 0.0, 0.10, 0.4), (990, 0.09, 0.22, 0.4)],
    "order": [(520, 0.0, 0.07, 0.35), (780, 0.06, 0.12, 0.35)],
    "click": [(1180, 0.0, 0.035, 0.16)],
    "refused": [(260, 0.0, 0.08, 0.3), (196, 0.08, 0.13, 0.3)],
    "upgrade": [(523, 0.0, 0.14, 0.4), (659, 0.11, 0.14, 0.4), (784, 0.22, 0.30, 0.4)],
    "win": [(523, 0.0, 0.2, 0.4), (659, 0.18, 0.2, 0.4), (784, 0.36, 0.2, 0.4), (1047, 0.54, 0.6, 0.4)],
    "lose": [(392, 0.0, 0.3, 0.4), (330, 0.28, 0.3, 0.4), (262, 0.56, 0.7, 0.4)],
}


def render(notes):
    total = max(start + length for _, start, length, _ in notes)
    samples = [0.0] * int(RATE * (total + 0.05))
    for frequency, start, length, volume in notes:
        for i in range(int(RATE * length)):
            t = i / RATE
            fade = min(1.0, t / 0.008) * (1.0 - t / length) ** 1.5
            tone = math.sin(math.tau * frequency * t) + 0.25 * math.sin(2 * math.tau * frequency * t)
            samples[int(RATE * start) + i] += volume * fade * tone
    return b"".join(struct.pack("<h", int(32767 * max(-1.0, min(1.0, s * 0.7)))) for s in samples)


def main():
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    for name, notes in SOUNDS.items():
        with wave.open(os.path.join(out_dir, f"{name}.wav"), "wb") as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(RATE)
            file.writeframes(render(notes))
        print("wrote", name)


main()
