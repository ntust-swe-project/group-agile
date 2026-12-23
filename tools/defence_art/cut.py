"""Cut the generated defence sheets (rocks, gun, hull) into game sprites (issue #58).

    python cut.py <folder with rocks.png, gun.png, hull.png> <out_dir>

The sheets have a flat magenta background, removed the same way as in
tools/machine_art/cut.py. Every sprite is trimmed to its own outline; the barrel
points right and its hinge is at the left end.
"""
import os
import sys

from PIL import Image, ImageChops

ROCK_SIZE = 256
HULL_WIDTH = 1920
# Sheet, columns, rows, cell index -> (sprite name, longest side in px).
CELLS = [
    ("rocks", 3, 2, 0, "rock_big_1", ROCK_SIZE), ("rocks", 3, 2, 1, "rock_big_2", ROCK_SIZE),
    ("rocks", 3, 2, 2, "rock_gold", ROCK_SIZE), ("rocks", 3, 2, 3, "rock_small_1", ROCK_SIZE),
    ("rocks", 3, 2, 4, "rock_small_2", ROCK_SIZE), ("rocks", 3, 2, 5, "rock_small_3", ROCK_SIZE),
    ("gun", 2, 2, 0, "gun_base", 460), ("gun", 2, 2, 1, "gun_barrel", 460), ("gun", 2, 2, 2, "capsule", ROCK_SIZE),
]


def without_magenta(image):
    red, green, blue = image.convert("RGB").split()
    excess = ImageChops.subtract(ImageChops.darker(red, blue), green)
    alpha = excess.point(lambda e: 255 if e < 70 else max(0, 255 - (e - 70) * 3))
    spill = excess.point(lambda e: e if e > 40 else 0)
    return Image.merge("RGBA", (ImageChops.subtract(red, spill), green, ImageChops.subtract(blue, spill), alpha))


def trimmed(image):
    return image.crop(image.getchannel("A").point(lambda a: 255 if a > 100 else 0).getbbox())


def main(source, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    for sheet, columns, rows, index, name, size in CELLS:
        image = Image.open(os.path.join(source, sheet + ".png"))
        w, h = image.width / columns, image.height / rows
        x, y = index % columns, index // columns
        sprite = trimmed(without_magenta(image.crop((round(x * w), round(y * h), round((x + 1) * w), round((y + 1) * h)))))
        scale = size / max(sprite.size)
        sprite = sprite.resize((round(sprite.width * scale), round(sprite.height * scale)), Image.LANCZOS)
        sprite.save(os.path.join(out_dir, name + ".webp"), quality=92)
        print(name, sprite.size)
    hull = trimmed(without_magenta(Image.open(os.path.join(source, "hull.png"))))
    hull = hull.resize((HULL_WIDTH, round(hull.height * HULL_WIDTH / hull.width)), Image.LANCZOS)
    hull.save(os.path.join(out_dir, "hull.webp"), quality=90)
    print("hull", hull.size)


main(*sys.argv[1:])
