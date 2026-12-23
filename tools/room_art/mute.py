"""Mute room backgrounds so the crisis markers stay the most vivid thing on screen.

    python mute.py <source_dir> <repo>/assets/art/rooms

Reads every <room>.webp in <source_dir> (the generated originals, not in the
repository), lowers its saturation, pulls its highlights down, and writes a
file of the same name. Run it on originals only: running it on its own output
mutes the picture twice.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image

SATURATION = 0.5
# Luminance above KNEE keeps only this share of its excess.
KNEE = 0.30
HIGHLIGHTS = 0.45
LUMA = np.array([0.2126, 0.7152, 0.0722])


def muted(image):
    rgb = np.asarray(image.convert("RGB"), dtype=np.float64) / 255.0
    luma = (rgb @ LUMA)[..., None]
    rgb = luma + (rgb - luma) * SATURATION
    target = np.where(luma > KNEE, KNEE + (luma - KNEE) * HIGHLIGHTS, luma)
    rgb *= target / np.maximum(luma, 1e-6)
    return Image.fromarray((np.clip(rgb, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8))


def main():
    source, target = sys.argv[1:3]
    if os.path.abspath(source) == os.path.abspath(target):
        sys.exit("source and target must differ: muting twice makes the art too grey")
    for path in sorted(glob.glob(os.path.join(source, "*.webp"))):
        name = os.path.basename(path)
        muted(Image.open(path)).save(os.path.join(target, name), quality=88, method=6)
        print(name)


if __name__ == "__main__":
    main()
