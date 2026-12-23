"""Synthesise the sound effects (issue #52): sine tones and seeded noise, no samples.

    python tools/sfx/make_sfx.py assets/audio
"""
import math
import os
import random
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

# The meteor defence. Name -> layers, all starting at 0, as (kind, from Hz, to Hz,
# length seconds, volume, decay). A "tone" slides between the two pitches; a
# "noise" is hiss with everything above the sliding pitch taken away. The shot
# plays six times a second, so it is the shortest and softest of all.
EFFECTS = {
    "shot": [("tone", 560, 250, 0.075, 0.30, 2.0), ("noise", 2600, 700, 0.035, 0.30, 2.0)],
    "hit": [("noise", 3200, 900, 0.07, 0.75, 2.0), ("tone", 420, 210, 0.06, 0.25, 2.0)],
    "burst": [("noise", 2400, 220, 0.34, 0.66, 2.2), ("tone", 170, 62, 0.26, 0.3, 1.6)],
    "impact": [("noise", 900, 90, 0.62, 0.9, 1.8), ("tone", 98, 38, 0.55, 0.45, 1.4)],
    "blast": [("tone", 210, 58, 0.62, 0.33, 1.3), ("noise", 3400, 160, 0.55, 0.6, 1.6), ("tone", 640, 120, 0.30, 0.11, 1.5)],
    "empty": [("tone", 190, 150, 0.06, 0.40, 1.5), ("noise", 1200, 600, 0.03, 0.35, 2.0)],
    "incoming": [("tone", 294, 392, 0.85, 0.27, 0.8), ("tone", 147, 196, 0.85, 0.24, 0.8)],
}


def render_layers(layers):
    dice = random.Random(7)  # The same noise in every run, so the files stay equal.
    samples = [0.0] * int(RATE * (max(layer[3] for layer in layers) + 0.02))
    for kind, start, end, length, volume, decay in layers:
        phase = low = 0.0
        for i in range(int(RATE * length)):
            share = i / (RATE * length)
            pitch = start * (end / start) ** share
            fade = min(1.0, i / RATE / 0.004) * (1.0 - share) ** decay
            if kind == "tone":
                phase += math.tau * pitch / RATE
                value = math.sin(phase) + 0.2 * math.sin(2 * phase)
            else:
                low += (dice.uniform(-1.0, 1.0) - low) * (1.0 - math.exp(-math.tau * pitch / RATE))
                value = low
            samples[i] += volume * fade * value
    return samples


def render(notes):
    total = max(start + length for _, start, length, _ in notes)
    samples = [0.0] * int(RATE * (total + 0.05))
    for frequency, start, length, volume in notes:
        for i in range(int(RATE * length)):
            t = i / RATE
            fade = min(1.0, t / 0.008) * (1.0 - t / length) ** 1.5
            tone = math.sin(math.tau * frequency * t) + 0.25 * math.sin(2 * math.tau * frequency * t)
            samples[int(RATE * start) + i] += volume * fade * tone
    return samples


def pack(samples):
    return b"".join(struct.pack("<h", int(32767 * max(-1.0, min(1.0, s * 0.7)))) for s in samples)


def main():
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    made = {name: render(notes) for name, notes in SOUNDS.items()}
    made |= {name: render_layers(layers) for name, layers in EFFECTS.items()}
    for name, samples in made.items():
        with wave.open(os.path.join(out_dir, f"{name}.wav"), "wb") as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(RATE)
            file.writeframes(pack(samples))
        print("wrote", name)


main()
