"""Cut the generated machine sheets into game sprites (issue #52 prototype).

    python cut.py <sheet.png> <out_dir> <top_left> <top_right> <bottom_left> <bottom_right>

A sheet holds four machines on flat magenta. Magenta becomes transparent, its
tint is taken off the edges, and each machine is scaled to stand on the bottom
edge of a SIZE x SIZE image.
"""
import os
import sys

from PIL import Image, ImageChops

SIZE = 260


def without_magenta(image):
    red, green, blue = image.convert("RGB").split()
    # How far red and blue both rise above green: 255 on the background, ~0 on a machine.
    excess = ImageChops.subtract(ImageChops.darker(red, blue), green)
    alpha = excess.point(lambda e: 255 if e < 70 else max(0, 255 - (e - 70) * 3))
    spill = excess.point(lambda e: e if e > 40 else 0)
    red, blue = ImageChops.subtract(red, spill), ImageChops.subtract(blue, spill)
    return Image.merge("RGBA", (red, green, blue, alpha))


def main():
    sheet, out_dir, *names = sys.argv[1:]
    os.makedirs(out_dir, exist_ok=True)
    image = Image.open(sheet)
    half = image.width // 2, image.height // 2
    for i, name in enumerate(names):
        x, y = (i % 2) * half[0], (i // 2) * half[1]
        cell = without_magenta(image.crop((x, y, x + half[0], y + half[1])))
        box = cell.getchannel("A").point(lambda a: 255 if a > 100 else 0).getbbox()
        if box is None:
            raise SystemExit(f"{name}: nothing found in its quarter of {sheet}")
        cell = cell.crop(box)
        scale = min(SIZE / cell.width, SIZE / cell.height)
        cell = cell.resize((round(cell.width * scale), round(cell.height * scale)), Image.LANCZOS)
        out = Image.new("RGBA", (SIZE, SIZE))
        out.paste(cell, ((SIZE - cell.width) // 2, SIZE - cell.height))
        out.save(os.path.join(out_dir, f"{name}.webp"), quality=92)
        print(name, box)


main()
