"""Cut Noto Sans TC (variable, SIL OFL 1.1) down to the characters the game may show.

Usage: python subset.py NotoSansTC.ttf ../../assets/fonts/noto_sans_tc_subset.woff2
Needs: pip install fonttools brotli

Keeps Big5 level 1 (the 5401 common Traditional Chinese characters), full-width
punctuation, ASCII and a few arrows, so new text normally needs no new font file.
"""
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

WEIGHT = 600  # Close to Godot's built-in Open Sans SemiBold.
# Per 1000 units, a little under Open Sans (1069 / 293). Godot gives a line the
# height of the tallest fallback font, so more would move all English text.
ASCENT = 1040
DESCENT = 270


def big5_level_1() -> set[int]:
    codes = set()
    for lead in range(0xA1, 0xC7):
        for trail in [*range(0x40, 0x7F), *range(0xA1, 0xFF)]:
            if lead == 0xC6 and trail > 0x7E:
                continue
            try:
                codes.add(ord(bytes([lead, trail]).decode("big5")))
            except (UnicodeDecodeError, TypeError):
                pass
    return codes


def main(source: str, target: str) -> None:
    font = instancer.instantiateVariableFont(TTFont(source), {"wght": WEIGHT})
    options = subset.Options()
    options.flavor = "woff2"
    options.hinting = False
    options.layout_features = ["kern", "mark", "mkmk", "ccmp"]
    cutter = subset.Subsetter(options)
    cutter.populate(unicodes=big5_level_1() | set(range(0x20, 0x7F)) | set(map(ord, "←→↑↓·×–—…「」『』、。，！？：；（）％＋－")))
    cutter.subset(font)
    unit = font["head"].unitsPerEm / 1000
    for table, up, down in (("hhea", "ascent", "descent"), ("OS/2", "sTypoAscender", "sTypoDescender")):
        setattr(font[table], up, round(ASCENT * unit))
        setattr(font[table], down, -round(DESCENT * unit))
    subset.save_font(font, target, options)
    print(len(font.getBestCmap()), "characters")


main(*sys.argv[1:])
