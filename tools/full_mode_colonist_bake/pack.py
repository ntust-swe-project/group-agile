"""Pack the frames of bake.py into one sheet and a Godot SpriteFrames file.

    python pack.py <frames_dir> <name> <repo>/assets/art/colonists

Reads <frames_dir>/<clip>_NN.png for each clip in CLIPS, halves the 2x render,
adds a thin dark outline so the figure reads on any room, and writes <name>.png
(one row per clip) and <name>.tres.
"""
import glob
import os
import sys

from PIL import Image, ImageFilter

CELL = 192
OUTLINE = (18, 20, 28)
# Clip name -> playback speed, frames per second.
CLIPS = {
    "stand": 3.0, "walk": 18.0, "lie": 4.0, "work": 8.0,
    "carry": 14.0, "eat": 5.0, "stress": 5.0, "cheer": 10.0, "run": 20.0,
}


def outlined(frame):
    grown = frame.getchannel("A").filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(0.8))
    back = Image.new("RGBA", frame.size, OUTLINE + (0,))
    back.putalpha(grown)
    return Image.alpha_composite(back, frame)


def main():
    frames_dir, name, out_dir = sys.argv[1:]
    os.makedirs(out_dir, exist_ok=True)
    rows = {clip: sorted(glob.glob(os.path.join(frames_dir, f"{clip}_*.png"))) for clip in CLIPS}
    empty = [clip for clip, files in rows.items() if not files]
    if empty:
        raise SystemExit(f"no frames for {empty} in {frames_dir}")
    sheet = Image.new("RGBA", (CELL * max(map(len, rows.values())), CELL * len(rows)))
    subs, animations = [], []
    for row, (clip, files) in enumerate(rows.items()):
        frames = []
        for column, path in enumerate(files):
            cell = outlined(Image.open(path).convert("RGBA")).resize((CELL, CELL), Image.LANCZOS)
            edge = cell.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
            if edge is None or edge[0] == 0 or edge[1] == 0 or edge[2] == CELL or edge[3] == CELL:
                raise SystemExit(f"{path}: empty or cut off at the cell edge ({edge})")
            sheet.paste(cell, (column * CELL, row * CELL))
            key = f"{clip}_{column}"
            subs.append(f'[sub_resource type="AtlasTexture" id="{key}"]\natlas = ExtResource("sheet")\n'
                        f"region = Rect2({column * CELL}, {row * CELL}, {CELL}, {CELL})\n")
            frames.append(f'{{\n"duration": 1.0,\n"texture": SubResource("{key}")\n}}')
        animations.append(f'{{\n"frames": [{", ".join(frames)}],\n"loop": true,\n"name": &"{clip}",\n"speed": {CLIPS[clip]}\n}}')
    sheet.save(os.path.join(out_dir, f"{name}.png"), optimize=True)
    text = "\n".join([
        "[gd_resource type=\"SpriteFrames\" format=3]\n",
        f'[ext_resource type="Texture2D" path="res://assets/art/colonists/{name}.png" id="sheet"]\n',
        *subs, "[resource]", f"animations = [{', '.join(animations)}]", ""])
    with open(os.path.join(out_dir, f"{name}.tres"), "w", encoding="utf-8", newline="\n") as file:
        file.write(text)
    print(f"PACKED {name}: {sheet.size}, {len(subs)} frames")


main()
