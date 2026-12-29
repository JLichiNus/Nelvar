#!/usr/bin/env python3
"""The Rejection's sprites, drawn: run from the project root.

    python3 tools/gen_rejection_art.py [--preview FILE]

Writes into locations/earth/thicket/, for the mushrooms that sprout all over the giant forest
as it tears (stray_mushrooms.gd):
- stray_mushrooms.png: a row per kind, small, then the same kinds big, a column per step of
  growth, CELL art pixels a cell, the foot FOOT rows over the cell's bottom, in turned-up earth;
- stray_glow.png: the light under those the Void has touched, in a few flat dithered steps.
--preview FILE also writes them enlarged. Seeded: the same file every run.
"""
import argparse
import math
import random

from PIL import Image

OUT = "locations/earth/thicket/stray_mushrooms.png"
GLOW_OUT = "locations/earth/thicket/stray_glow.png"
CELL = 32
FOOT = 3
GROWTH = [0.06, 0.3, 0.6, 0.9, 1.12, 1.0]
STEPS = len(GROWTH)
BIG = 1.8
EARTH = [(48, 33, 24), (74, 52, 34), (104, 76, 48)]
GLOW_SIZE = (52, 34)
GLOW_COLOR = (112, 58, 226)
OUTLINE = (44, 34, 36)
CREAM = [(150, 138, 120), (204, 194, 172), (242, 234, 214)]
VIOLET = [(62, 34, 112), (104, 62, 178), (164, 112, 246), (226, 200, 255)]

# Each kind: the cap's colours dark to light, its half-width and height, the stem's height and
# half-width, the spots' colour, and how pointed the cap is (1 a dome, more: a bell).
KINDS = [
    dict(cap=[(110, 18, 18), (164, 30, 24), (208, 50, 34), (240, 98, 68)], half=6.0, high=5.0, stem=6, thick=1,
         spots=(246, 240, 228), bell=1.0),
    dict(cap=[(112, 98, 78), (158, 142, 112), (204, 188, 152), (238, 226, 194)], half=4.2, high=5.6, stem=7, thick=1,
         spots=None, bell=1.7),
    dict(cap=[(72, 40, 22), (112, 66, 34), (156, 98, 50), (200, 142, 80)], half=5.4, high=4.0, stem=4, thick=2,
         spots=None, bell=0.9),
    dict(cap=[(128, 66, 16), (184, 104, 24), (228, 150, 44), (252, 202, 98)], half=3.4, high=3.0, stem=4, thick=1,
         spots=None, bell=1.0),
    # Touched by the Void.
    dict(cap=VIOLET, half=5.0, high=5.0, stem=7, thick=1, spots=(250, 240, 255), bell=1.25),
]


def shade(colors, level):
    return colors[max(0, min(len(colors) - 1, int(level * len(colors))))]


def mushroom(kind, grown, rng):
    """One mushroom `grown` 0..1 on its cell."""
    image = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    foot_x, foot_y = CELL // 2, CELL - 1 - FOOT
    stem = round(kind["stem"] * grown ** 1.2)
    # The cap opens late: a button first.
    half = kind["half"] * (0.42 + 0.58 * grown ** 1.4)
    high = kind["high"] * (0.55 + 0.45 * grown)
    cells = {}
    for y in range(stem + 1):
        for x in range(-kind["thick"], kind["thick"]):
            cells[(x, -y)] = CREAM[2 if x >= 0 else 1] if y > 0 else CREAM[0]
    under = -stem
    rows = int(math.ceil(high))
    for row in range(rows):
        k = (row + 0.5) / high
        reach = half * max(0.0, 1.0 - k ** 2) ** (0.5 * kind["bell"])
        for x in range(-int(round(reach)), int(round(reach))):
            u = (x + 0.5) / half
            level = 0.42 + 0.34 * u + 0.36 * k - 0.2 * (1.0 if row == 0 else 0.0)
            cells[(x, under - row)] = shade(kind["cap"], level)
    if kind["spots"] and grown > 0.5:
        for _ in range(5 if half < 8 else 14):
            x, row = rng.randint(-int(half) + 1, int(half) - 2), rng.randint(1, max(1, rows - 2))
            if (x, under - row) in cells and (x + 1, under - row) in cells:
                cells[(x, under - row)] = kind["spots"]
    # The gills under the rim.
    if grown > 0.6:
        for x in range(-int(half) + 1, int(half) - 1):
            if (x, under + 1) not in cells or abs(x + 0.5) > kind["thick"]:
                cells[(x, under + 1)] = CREAM[0]
    outline = set()
    for (x, y) in cells:
        for dx, dy in ((1, 0), (-1, 0), (0, -1)):
            if (x + dx, y + dy) not in cells:
                outline.add((x + dx, y + dy))
    for (x, y), color in list({at: OUTLINE for at in outline}.items()) + list(cells.items()):
        px, py = foot_x + x, foot_y + y
        if 0 <= px < CELL and 0 <= py < CELL:
            image.putpixel((px, py), color + (255,))
    earth(image, foot_x, foot_y, kind["half"] * 0.75 + 1.0, min(1.0, 0.45 + grown), rng)
    return image


def earth(image, foot_x, foot_y, half, spread, rng):
    """The earth it has pushed up, in a ragged little heap round its foot."""
    reach = max(2, int(round(half * spread)))
    for x in range(-reach, reach):
        k = 1.0 - ((x + 0.5) / reach) ** 2
        top = foot_y - (1 if k > 0.55 and rng.random() < 0.6 else 0)
        bottom = foot_y + (1 if k > 0.3 else 0) + (1 if k > 0.75 and rng.random() < 0.7 else 0)
        if k < 0.3 and rng.random() < 0.4:
            continue
        for y in range(top, bottom + 1):
            image.putpixel((foot_x + x, y), EARTH[2 if y == top else (0 if y == bottom else 1)] + (255,))


def larger(kind):
    """The same kind grown BIG times as large."""
    return dict(kind, half=kind["half"] * BIG, high=kind["high"] * BIG, stem=int(round(kind["stem"] * BIG)),
                thick=kind["thick"] + 1)


def glow():
    wide, high = GLOW_SIZE
    bayer = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
    image = Image.new("RGBA", GLOW_SIZE, (0, 0, 0, 0))
    for y in range(high):
        for x in range(wide):
            far = math.hypot((x + 0.5) / wide * 2.0 - 1.0, (y + 0.5) / high * 2.0 - 1.0)
            level = max(0.0, 1.0 - far) ** 1.4
            level = math.floor(level * 5.0 + (bayer[y % 4][x % 4] + 0.5) / 16.0) / 5.0
            if level > 0.0:
                image.putpixel((x, y), GLOW_COLOR + (int(min(level, 1.0) * 190),))
    return image


def main():
    options = argparse.ArgumentParser()
    options.add_argument("--preview")
    options = options.parse_args()
    sheet = Image.new("RGBA", (CELL * STEPS, CELL * len(KINDS) * 2), (0, 0, 0, 0))
    for row, kind in enumerate(KINDS + [larger(kind) for kind in KINDS]):
        for step, grown in enumerate(GROWTH):
            sheet.paste(mushroom(kind, grown, random.Random(20261229 + row)), (step * CELL, row * CELL))
    sheet.save(OUT)
    glow().save(GLOW_OUT)
    print("wrote", OUT, GLOW_OUT)
    if options.preview:
        big = Image.new("RGBA", sheet.size, (52, 62, 38, 255))
        big.alpha_composite(sheet)
        big.resize((sheet.width * 4, sheet.height * 4), Image.NEAREST).save(options.preview)


if __name__ == "__main__":
    main()
