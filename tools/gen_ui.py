"""Генератор пиксельного интерфейса Nelvar.

Создаёт:
  assets/fonts/nelvar_pixel.fnt + .png — пиксельный шрифт (BMFont, кириллица
      и латиница), высота заглавных 7 px. В теме используется с целым
      масштабом (размеры шрифта кратны 11: 22 = x2, 33 = x3).
  assets/fonts/nelvar_<стихия>.fnt + .png — стилизованные цветные варианты
      того же шрифта для кнопок меню (земля, огонь, лёд, воздух).
  assets/textures/ui/*.png — рамки кнопок и панелей (9-slice, уже увеличены
      в UI_SCALE раз), переключатель, курсоры стихий.

Запуск из корня проекта:
    python3 tools/gen_ui.py
"""

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

import icon_art

ROOT = Path(__file__).resolve().parent.parent
FONT_DIR = ROOT / "assets" / "fonts"
UI_DIR = ROOT / "assets" / "textures" / "ui"
UI_SCALE = 3

# --- Шрифт ------------------------------------------------------------------
# Ячейка 11 строк: 0-1 — диакритика, 2-8 — заглавные (базовая линия под
# строкой 8), 4-8 — строчные, 9-10 — выносные элементы.
# Формат: строка «символ верхняя_строка», затем ряды глифа, пустая строка.
CELL_H = 11
BASE = 9
SPACE_ADVANCE = 4
GLYPHS = r"""
А 2
.###.
#...#
#...#
#####
#...#
#...#
#...#

Б 2
#####
#....
#....
####.
#...#
#...#
####.

В 2
####.
#...#
#...#
####.
#...#
#...#
####.

Г 2
#####
#....
#....
#....
#....
#....
#....

Д 2
.####.
.#..#.
.#..#.
.#..#.
.#..#.
.#..#.
######
#....#

Е 2
#####
#....
#....
####.
#....
#....
#####

Ё 0
.#.#.
.....
#####
#....
#....
####.
#....
#....
#####

Ж 2
#..#..#
#..#..#
.#.#.#.
..###..
.#.#.#.
#..#..#
#..#..#

З 2
.###.
#...#
....#
..##.
....#
#...#
.###.

И 2
#...#
#...#
#..##
#.#.#
##..#
#...#
#...#

Й 0
.#.#.
..#..
#...#
#...#
#..##
#.#.#
##..#
#...#
#...#

К 2
#...#
#..#.
#.#..
##...
#.#..
#..#.
#...#

Л 2
..###
.#..#
.#..#
.#..#
.#..#
.#..#
#...#

М 2
#...#
##.##
#.#.#
#.#.#
#...#
#...#
#...#

Н 2
#...#
#...#
#...#
#####
#...#
#...#
#...#

О 2
.###.
#...#
#...#
#...#
#...#
#...#
.###.

П 2
#####
#...#
#...#
#...#
#...#
#...#
#...#

Р 2
####.
#...#
#...#
####.
#....
#....
#....

С 2
.###.
#...#
#....
#....
#....
#...#
.###.

Т 2
#####
..#..
..#..
..#..
..#..
..#..
..#..

У 2
#...#
#...#
#...#
.####
....#
#...#
.###.

Ф 2
..#..
.###.
#.#.#
#.#.#
.###.
..#..
..#..

Х 2
#...#
#...#
.#.#.
..#..
.#.#.
#...#
#...#

Ц 2
#..#.
#..#.
#..#.
#..#.
#..#.
#..#.
#####
....#

Ч 2
#...#
#...#
#...#
.####
....#
....#
....#

Ш 2
#..#..#
#..#..#
#..#..#
#..#..#
#..#..#
#..#..#
#######

Щ 2
#..#..#.
#..#..#.
#..#..#.
#..#..#.
#..#..#.
#..#..#.
########
.......#

Ъ 2
##....
.#....
.#....
.####.
.#...#
.#...#
.####.

Ы 2
#.....#
#.....#
#.....#
####..#
#...#.#
#...#.#
####..#

Ь 2
#....
#....
#....
####.
#...#
#...#
####.

Э 2
.###.
#...#
....#
.####
....#
#...#
.###.

Ю 2
#..###.
#.#...#
#.#...#
###...#
#.#...#
#.#...#
#..###.

Я 2
.####
#...#
#...#
.####
..#.#
.#..#
#...#

а 4
.###.
....#
.####
#...#
.####

б 2
.####
#....
####.
#...#
#...#
#...#
.###.

в 4
####.
#...#
####.
#...#
####.

г 4
####
#...
#...
#...
#...

д 4
.###.
.#.#.
.#.#.
.#.#.
#####
#...#

е 4
.###.
#...#
#####
#....
.###.

ё 2
.#.#.
.....
.###.
#...#
#####
#....
.###.

ж 4
#.#.#
#.#.#
.###.
#.#.#
#.#.#

з 4
.###.
#...#
..##.
#...#
.###.

и 4
#...#
#..##
#.#.#
##..#
#...#

й 2
.#.#.
..#..
#...#
#..##
#.#.#
##..#
#...#

к 4
#..#
#.#.
##..
#.#.
#..#

л 4
..###
.#..#
.#..#
.#..#
#...#

м 4
#...#
##.##
#.#.#
#...#
#...#

н 4
#...#
#...#
#####
#...#
#...#

о 4
.###.
#...#
#...#
#...#
.###.

п 4
#####
#...#
#...#
#...#
#...#

р 4
####.
#...#
#...#
#...#
####.
#....
#....

с 4
.####
#....
#....
#....
.####

т 4
#####
..#..
..#..
..#..
..#..

у 4
#...#
#...#
#...#
#...#
.####
....#
.###.

ф 3
..#..
.###.
#.#.#
#.#.#
#.#.#
.###.
..#..

х 4
#...#
.#.#.
..#..
.#.#.
#...#

ц 4
#..#.
#..#.
#..#.
#..#.
#####
....#

ч 4
#...#
#...#
.####
....#
....#

ш 4
#.#.#
#.#.#
#.#.#
#.#.#
#####

щ 4
#.#.#.
#.#.#.
#.#.#.
#.#.#.
######
.....#

ъ 4
##...
.#...
.###.
.#..#
.###.

ы 4
#....#
#....#
###..#
#..#.#
###..#

ь 4
#...
#...
###.
#..#
###.

э 4
.###.
#...#
..###
#...#
.###.

ю 4
#..##.
#.#..#
###..#
#.#..#
#..##.

я 4
.####
#...#
.####
.#..#
#...#

A 2
.###.
#...#
#...#
#####
#...#
#...#
#...#

B 2
####.
#...#
#...#
####.
#...#
#...#
####.

C 2
.###.
#...#
#....
#....
#....
#...#
.###.

D 2
####.
#...#
#...#
#...#
#...#
#...#
####.

E 2
#####
#....
#....
####.
#....
#....
#####

F 2
#####
#....
#....
####.
#....
#....
#....

G 2
.###.
#...#
#....
#.###
#...#
#...#
.###.

H 2
#...#
#...#
#...#
#####
#...#
#...#
#...#

I 2
###
.#.
.#.
.#.
.#.
.#.
###

J 2
..###
...#.
...#.
...#.
#..#.
#..#.
.##..

K 2
#...#
#..#.
#.#..
##...
#.#..
#..#.
#...#

L 2
#....
#....
#....
#....
#....
#....
#####

M 2
#...#
##.##
#.#.#
#.#.#
#...#
#...#
#...#

N 2
#...#
##..#
#.#.#
#..##
#...#
#...#
#...#

O 2
.###.
#...#
#...#
#...#
#...#
#...#
.###.

P 2
####.
#...#
#...#
####.
#....
#....
#....

Q 2
.###.
#...#
#...#
#...#
#.#.#
#..#.
.##.#

R 2
####.
#...#
#...#
####.
#.#..
#..#.
#...#

S 2
.###.
#...#
#....
.###.
....#
#...#
.###.

T 2
#####
..#..
..#..
..#..
..#..
..#..
..#..

U 2
#...#
#...#
#...#
#...#
#...#
#...#
.###.

V 2
#...#
#...#
#...#
#...#
.#.#.
.#.#.
..#..

W 2
#...#
#...#
#...#
#.#.#
#.#.#
##.##
#...#

X 2
#...#
#...#
.#.#.
..#..
.#.#.
#...#
#...#

Y 2
#...#
#...#
.#.#.
..#..
..#..
..#..
..#..

Z 2
#####
....#
...#.
..#..
.#...
#....
#####

a 4
.###.
....#
.####
#...#
.####

b 2
#....
#....
####.
#...#
#...#
#...#
####.

c 4
.####
#....
#....
#....
.####

d 2
....#
....#
.####
#...#
#...#
#...#
.####

e 4
.###.
#...#
#####
#....
.###.

f 2
..##
.#..
####
.#..
.#..
.#..
.#..

g 4
.####
#...#
#...#
#...#
.####
....#
.###.

h 2
#....
#....
####.
#...#
#...#
#...#
#...#

i 2
#
.
#
#
#
#
#

j 2
..#
...
..#
..#
..#
..#
..#
..#
##.

k 2
#...
#...
#..#
#.#.
##..
#.#.
#..#

l 2
#.
#.
#.
#.
#.
#.
.#

m 4
##.#.
#.#.#
#.#.#
#.#.#
#.#.#

n 4
####.
#...#
#...#
#...#
#...#

o 4
.###.
#...#
#...#
#...#
.###.

p 4
####.
#...#
#...#
#...#
####.
#....
#....

q 4
.####
#...#
#...#
#...#
.####
....#
....#

r 4
#.##
##..
#...
#...
#...

s 4
.####
#....
.###.
....#
####.

t 3
.#..
####
.#..
.#..
.#..
..##

u 4
#...#
#...#
#...#
#...#
.####

v 4
#...#
#...#
#...#
.#.#.
..#..

w 4
#...#
#...#
#.#.#
#.#.#
.#.#.

x 4
#...#
.#.#.
..#..
.#.#.
#...#

y 4
#...#
#...#
#...#
#...#
.####
....#
.###.

z 4
#####
...#.
..#..
.#...
#####

0 2
.###.
#...#
#..##
#.#.#
##..#
#...#
.###.

1 2
.#.
##.
.#.
.#.
.#.
.#.
###

2 2
.###.
#...#
....#
...#.
..#..
.#...
#####

3 2
####.
....#
....#
.###.
....#
....#
####.

4 2
...#.
..##.
.#.#.
#..#.
#####
...#.
...#.

5 2
#####
#....
####.
....#
....#
#...#
.###.

6 2
.###.
#....
#....
####.
#...#
#...#
.###.

7 2
#####
....#
...#.
..#..
..#..
..#..
..#..

8 2
.###.
#...#
#...#
.###.
#...#
#...#
.###.

9 2
.###.
#...#
#...#
.####
....#
....#
.###.

. 8
#

, 8
.#
#.

: 4
#
.
.
.
#

; 4
.#
..
..
.#
#.

! 2
#
#
#
#
#
.
#

? 2
.###.
#...#
....#
...#.
..#..
.....
..#..

- 6
###

— 6
######

/ 2
....#
...#.
...#.
..#..
.#...
.#...
#....

( 2
..#
.#.
#..
#..
#..
.#.
..#

) 2
#..
.#.
..#
..#
..#
.#.
#..

« 4
..#.#
.#.#.
#.#..
.#.#.
..#.#

» 4
#.#..
.#.#.
..#.#
.#.#.
#.#..

% 2
##..#
##.#.
...#.
..#..
.#...
.#.##
#..##

+ 4
..#..
..#..
#####
..#..
..#..

= 5
####
....
####

" 2
#.#
#.#

' 2
#
#

· 6
#

… 8
#.#.#

× 4
#...#
.#.#.
..#..
.#.#.
#...#

< 3
...#
..#.
.#..
#...
.#..
..#.
...#

> 3
#...
.#..
..#.
...#
..#.
.#..
#...

[ 2
##
#.
#.
#.
#.
#.
##

] 2
##
.#
.#
.#
.#
.#
##

_ 9
#####

| 2
#
#
#
#
#
#
#
"""


def parse_glyphs():
    glyphs = {}
    blocks = [b for b in GLYPHS.strip("\n").split("\n\n") if b.strip()]
    for block in blocks:
        lines = block.split("\n")
        head = lines[0]
        ch, top = head[0], int(head[2:])
        rows = lines[1:]
        glyphs[ch] = (top, rows)
    return glyphs


def make_font():
    glyphs = parse_glyphs()
    pad = 1
    cols = 16
    cell_w = max(len(r[0]) for _, r in glyphs.values()) + pad * 2
    cell_h = CELL_H + pad * 2
    chars = sorted(glyphs, key=ord)
    rows_n = (len(chars) + cols - 1) // cols
    atlas = Image.new("RGBA", (cols * cell_w, rows_n * cell_h), (0, 0, 0, 0))
    px = atlas.load()
    lines = []
    for i, ch in enumerate(chars):
        top, rows = glyphs[ch]
        w = len(rows[0])
        ax, ay = (i % cols) * cell_w + pad, (i // cols) * cell_h + pad
        for y, row in enumerate(rows):
            assert len(row) == w, f"glyph {ch!r}: ragged row {row!r}"
            for x, c in enumerate(row):
                if c == "#":
                    px[ax + x, ay + y] = (255, 255, 255, 255)
        lines.append(
            f"char id={ord(ch)} x={ax} y={ay} width={w} height={len(rows)} "
            f"xoffset=0 yoffset={top} xadvance={w + 1} page=0 chnl=15")
    lines.append(f"char id=32 x=0 y=0 width=0 height=0 xoffset=0 yoffset=0 "
                 f"xadvance={SPACE_ADVANCE} page=0 chnl=15")
    FONT_DIR.mkdir(parents=True, exist_ok=True)
    atlas.save(FONT_DIR / "nelvar_pixel.png")
    header = [
        f'info face="Nelvar Pixel" size={CELL_H} bold=0 italic=0 charset="" unicode=1 '
        f'stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1 outline=0',
        f"common lineHeight={CELL_H + 2} base={BASE} scaleW={atlas.width} scaleH={atlas.height} "
        f"pages=1 packed=0 alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4",
        'page id=0 file="nelvar_pixel.png"',
        f"chars count={len(lines)}",
    ]
    (FONT_DIR / "nelvar_pixel.fnt").write_text("\n".join(header + lines) + "\n", encoding="utf-8")
    print(f"font: {len(chars) + 1} glyphs")


# --- Текстуры интерфейса -----------------------------------------------------
OUTLINE = (20, 18, 26, 255)
STONE = (230, 220, 198, 255)
STONE_DARK = (156, 140, 124, 255)


def from_rows(rows, palette):
    h, w = len(rows), len(rows[0])
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    p = img.load()
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c in palette:
                p[x, y] = palette[c]
    return img


def save_scaled(img, name, scale=UI_SCALE):
    UI_DIR.mkdir(parents=True, exist_ok=True)
    img.resize((img.width * scale, img.height * scale), Image.NEAREST).save(UI_DIR / name)


def frame(w, h, fill, top, bottom, outline=OUTLINE, inner=None):
    """Рамка со срезанными углами: обводка, светлый верх, тёмный низ."""
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    p = img.load()
    for y in range(h):
        for x in range(w):
            corner = (x in (0, w - 1)) and (y in (0, h - 1))
            if corner:
                continue
            edge = x in (0, w - 1) or y in (0, h - 1) or ((x in (1, w - 2)) and (y in (1, h - 2)))
            if edge:
                p[x, y] = outline
            elif y == 1:
                p[x, y] = top
            elif y == h - 2:
                p[x, y] = bottom
            else:
                p[x, y] = fill
    if inner:
        for y in range(2, h - 2):
            for x in range(2, w - 2):
                if x in (2, w - 3) or y in (2, h - 3):
                    if not ((x in (2, w - 3)) and (y in (2, h - 3))):
                        p[x, y] = inner
    return img


def make_ui():
    # Кнопка: тёмный камень.
    save_scaled(frame(12, 10, (34, 38, 48, 225), (58, 64, 78, 235), (22, 24, 32, 235)), "button.png")
    # Выбранная кнопка остаётся тёмной: светлая (серая) только рамка, и меню
    # окрашивает её в цвет стихии через modulate — текст всегда на чёрном.
    save_scaled(frame(12, 10, (52, 52, 56, 235), (96, 96, 100, 245), (34, 34, 38, 240),
                      outline=(240, 240, 240, 255)), "button_hi.png")
    save_scaled(frame(12, 10, (40, 40, 44, 240), (28, 28, 32, 245), (70, 70, 74, 245),
                      outline=(200, 200, 200, 255)), "button_pressed.png")
    # Рамка фокуса для обычных кнопок (прозрачная середина).
    focus = Image.new("RGBA", (12, 10), (0, 0, 0, 0))
    fp = focus.load()
    for y in range(10):
        for x in range(12):
            if (x in (0, 11) or y in (0, 9)) and not ((x in (0, 11)) and (y in (0, 9))):
                fp[x, y] = STONE
    save_scaled(focus, "focus.png")
    # Панель: каменная двойная рамка с заклёпками в углах.
    panel = frame(16, 16, (16, 20, 28, 236), (30, 34, 44, 240), (12, 14, 20, 240),
                  inner=STONE_DARK)
    pp = panel.load()
    for x, y in ((2, 2), (13, 2), (2, 13), (13, 13)):
        pp[x, y] = STONE
    save_scaled(panel, "panel.png")

    # Переключатель: симметричная скруглённая дорожка и круглая ручка во всю высоту.
    # В игре его рисует и двигает ui/settings/toggle.gd (те же формы и цвета);
    # картинки — он же в покое, они задают размер строки.
    pal = {"o": OUTLINE, "d": (40, 44, 56, 255), "e": (28, 30, 40, 255),
           "g": (120, 168, 96, 255), "h": (92, 136, 76, 255),
           "K": (200, 190, 172, 255), "k": (150, 140, 130, 255), "s": (90, 84, 80, 255),
           "W": (250, 244, 228, 255), "b": (230, 220, 198, 255), "S": (156, 140, 124, 255)}
    off = ["..oooooooooo..",
           ".oKKKoeeeeeeo.",
           "oKKkkkoddddddo",
           "oKkkkkoddddddo",
           "okkkksoddddddo",
           ".osssoddddddo.",
           "..oooooooooo..",
           ]
    on = ["..oooooooooo..",
          ".ohhhhhhoWWWo.",
          "oggggggoWWbbbo",
          "oggggggoWbbbbo",
          "oggggggobbbbSo",
          ".oggggggoSSSo.",
          "..oooooooooo..",
          ]
    save_scaled(from_rows(off, pal), "toggle_off.png")
    save_scaled(from_rows(on, pal), "toggle_on.png")

    print("ui textures saved")


# --- Стилизованные шрифты стихий ------------------------------------------------
# Цвета вшиты в атлас: шрифт рисуется как есть и только затемняется font_color.
STYLE_SHIFT = 3  # запас сверху под языки пламени
EIGHT = [(dx, dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy]


def _h(*args):
    n = 2166136261
    for a in args:
        n = ((n ^ (a & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF
    n ^= n >> 15
    return (n & 0xFFFF) / 65535.0


def _outlined(colors, outline):
    pix = set(colors)
    for x, y in {(x + dx, y + dy) for x, y in pix for dx, dy in EIGHT} - pix:
        colors[(x, y)] = outline
    return colors


def _bold_first_stem(mask):
    """Утолщает только левый ствол буквы (первый столбец с вертикальным отрезком от 2 px):
    буква шире всего на пиксель, просветы в «ш», «ж», «м» целы."""
    xs = sorted({x for x, _ in mask})

    def run(x):
        ys = sorted(y for mx, y in mask if mx == x)
        best = cur = 1
        for a, b in zip(ys, ys[1:]):
            cur = cur + 1 if b == a + 1 else 1
            best = max(best, cur)
        return best
    stem = next((x for x in xs if run(x) >= 2), xs[0])
    return ({(x + (1 if x > stem else 0), y) for x, y in mask}
            | {(stem + 1, y) for x, y in mask if x == stem})


def style_earth(mask, code):
    """Серый камень с фаской, по нему вьются лианы, сверху редкие листики."""
    body = _bold_first_stem(mask)
    colors = {}
    for x, y in body:
        if (x, y - 1) not in body or (x - 1, y) not in body:
            colors[(x, y)] = (196, 190, 176)  # грань к свету
        elif (x, y + 1) not in body or (x + 1, y) not in body:
            colors[(x, y)] = (108, 104, 96)
        else:
            colors[(x, y)] = (150, 144, 132)
    phase = int(_h(code, 6) * 4)
    for x, y in body:
        if (y + (x + phase) // 2) % 4 == 0:
            colors[(x, y)] = (88, 156, 62)  # лиана
    for x, y in body:
        if (x, y - 1) not in body and _h(code, x, y) < 0.15:
            colors[(x, y - 1)] = (120, 190, 80)  # листик над буквой
    # Буква шире на утолщённый ствол.
    extra = max(x for x, _ in body) - max(x for x, _ in mask) + 1
    return _outlined(colors, (28, 30, 22)), extra


EARTH_SHIFT = 1  # над буквами земли — только листики, хватит одной строки


def style_fire(mask, code):
    """Буквы-пламя: горячий низ, красные языки сверху."""
    colors = {}
    for x, y in mask:
        if y >= 7:
            c = (255, 234, 150)
        elif y >= 5:
            c = (255, 176, 64)
        elif y >= 3:
            c = (240, 102, 38)
        else:
            c = (196, 48, 28)
        colors[(x, y)] = c
    for x, y in mask:
        if (x, y - 1) not in mask and _h(code, x, y) < 0.45:
            colors.setdefault((x, y - 1), (226, 84, 32))
            if _h(code, x, y, 3) < 0.5:
                colors.setdefault((x, y - 2), (168, 36, 24))
    return _outlined(colors, (48, 10, 10)), 1


def style_ice(mask, code):
    """Голубой лёд в тёмно-синей обводке, по нему тянутся трещинки, снизу сосульки."""
    body = _bold_first_stem(mask)
    colors = {}
    for x, y in body:
        c = (226, 246, 255) if y <= 3 else (178, 226, 250) if y <= 6 else (128, 192, 236)
        if (x + 2 * y + code) % 9 == 0:
            c = (110, 150, 200)  # трещинка
        colors[(x, y)] = c
    if chr(code) not in ",.":
        for x, y in body:
            # Только с концов вертикальных штрихов: иначе «с» превращается в «ς».
            stem_end = (x, y + 1) not in body and (x, y - 1) in body
            if stem_end and y >= 6 and _h(code, x, y) < 0.5:
                colors.setdefault((x, y + 1), (208, 226, 238))
                if _h(code, x, y, 5) < 0.45:
                    colors.setdefault((x, y + 2), (156, 186, 210))
    extra = max(x for x, _ in body) - max(x for x, _ in mask) + 1
    return _outlined(colors, (16, 34, 70)), extra


ICE_SHIFT = 0  # над буквами льда ничего нет, сосульки свисают вниз


def style_air(mask, code):
    """Серебро: белый верх, к низу холодно-серые буквы в тёмной обводке."""
    colors = {}
    for x, y in mask:
        colors[(x, y)] = (255, 255, 255) if y <= 4 else (214, 222, 232) if y <= 6 else (170, 182, 198)
    return _outlined(colors, (40, 46, 60)), 1


AIR_SHIFT = 0  # над буквами воздуха ничего нет


def make_styled_font(name, style, shift=STYLE_SHIFT):
    glyphs = parse_glyphs()
    rendered = []
    for ch in sorted(glyphs, key=ord):
        top, rows = glyphs[ch]
        mask = {(x, y + top) for y, row in enumerate(rows) for x, c in enumerate(row) if c == "#"}
        colors, extra = style(mask, ord(ch))
        xs = [p[0] for p in colors]
        ys = [p[1] for p in colors]
        x0, y0 = min(xs), min(ys)
        # Прозрачный столбец по бокам: шейдер ветра сдвигает строки пикселей
        # и не должен обрезать их о край квадрата глифа.
        img = Image.new("RGBA", (max(xs) - x0 + 3, max(ys) - y0 + 1), (0, 0, 0, 0))
        ip = img.load()
        for (x, y), c in colors.items():
            ip[x - x0 + 1, y - y0] = c + (255,)
        rendered.append((ch, img, x0 - 1, y0 + shift, len(rows[0]) + 1 + extra))
    cols = 16
    cell_w = max(r[1].width for r in rendered) + 2
    cell_h = max(r[1].height for r in rendered) + 2
    atlas = Image.new("RGBA", (cols * cell_w, ((len(rendered) + cols - 1) // cols) * cell_h), (0, 0, 0, 0))
    lines = []
    for i, (ch, img, xo, yo, adv) in enumerate(rendered):
        ax, ay = (i % cols) * cell_w + 1, (i // cols) * cell_h + 1
        atlas.paste(img, (ax, ay))
        lines.append(f"char id={ord(ch)} x={ax} y={ay} width={img.width} height={img.height} "
                     f"xoffset={xo} yoffset={yo} xadvance={adv} page=0 chnl=15")
    lines.append(f"char id=32 x=0 y=0 width=0 height=0 xoffset=0 yoffset=0 "
                 f"xadvance={SPACE_ADVANCE + 1} page=0 chnl=15")
    atlas.save(FONT_DIR / f"nelvar_{name}.png")
    header = [
        f'info face="Nelvar {name}" size={CELL_H} bold=0 italic=0 charset="" unicode=1 '
        f'stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1 outline=0',
        # Запас сверху повторён снизу: строка центрируется так же, как у nelvar_pixel,
        # и буквы стоят в кнопке на той же высоте.
        f"common lineHeight={CELL_H + 2 + 2 * shift} base={BASE + shift} "
        f"scaleW={atlas.width} scaleH={atlas.height} pages=1 packed=0 "
        f"alphaChnl=0 redChnl=0 greenChnl=0 blueChnl=0",
        f'page id=0 file="nelvar_{name}.png"',
        f"chars count={len(lines)}",
    ]
    (FONT_DIR / f"nelvar_{name}.fnt").write_text("\n".join(header + lines) + "\n", encoding="utf-8")


# --- Курсоры стихий -----------------------------------------------------------
# Узкий треугольный наконечник остриём вверх-влево с вогнутым основанием.
# Остриё — в точке (1, 1) картинки (после обводки), это и есть hotspot.
CURSOR_SCALE = 2
CURSOR_POLY = [(0.0, 0.0), (2.8, 13.3), (6.2, 9.8), (14.2, 10.0)]
CURSOR_STYLES = {
    # обводка, светлая грань, тень, градиент от острия к основанию
    "earth": ((34, 24, 20), (236, 222, 190), (120, 104, 86),
              [(214, 200, 170), (190, 172, 142), (160, 142, 116)]),
    "fire": ((48, 10, 10), (255, 244, 190), (170, 40, 24),
             [(255, 230, 140), (255, 168, 60), (236, 90, 34)]),
    "ice": ((42, 52, 70), (255, 255, 255), (170, 188, 206),
            [(255, 255, 255), (232, 238, 244), (204, 216, 228)]),
    "air": ((26, 58, 92), (255, 255, 255), (110, 176, 222),
            [(255, 255, 255), (206, 236, 250), (150, 208, 238)]),
    # Пустота: чёрный наконечник в белой обводке (своего шрифта у неё нет).
    "void": ((255, 255, 255), (44, 42, 52), (0, 0, 0),
             [(16, 15, 20), (10, 9, 13), (4, 4, 6)]),
}


def _inside(poly, px, py):
    inside = False
    for i in range(len(poly)):
        (x1, y1), (x2, y2) = poly[i], poly[i - 1]
        if (y1 > py) != (y2 > py) and px < (x2 - x1) * (py - y1) / (y2 - y1) + x1:
            inside = not inside
    return inside


def make_cursor(name):
    outline, light, shade, grad = CURSOR_STYLES[name]
    fill = {(x, y) for x in range(16) for y in range(18) if _inside(CURSOR_POLY, x + 0.5, y + 0.5)}
    fill.add((0, 0))  # остриё
    img = Image.new("RGBA", (18, 20), (0, 0, 0, 0))
    p = img.load()
    for x, y in {(x + dx, y + dy) for x, y in fill for dx, dy in EIGHT} - fill:
        if x >= -1 and y >= -1:
            p[x + 1, y + 1] = outline + (255,)
    for x, y in fill:
        t = min(0.999, (x + y) / 16.5)
        c = grad[int(t * len(grad))]
        if (x - 1, y) not in fill or (x, y - 1) not in fill:
            c = light  # грань к свету
        elif (x + 1, y) not in fill or (x, y + 1) not in fill:
            c = shade
        p[x + 1, y + 1] = c + (255,)
    if name == "earth":  # мох у основания
        for x, y in fill:
            if x + y >= 12 and (x * 7 + y * 3) % 5 < 2:
                p[x + 1, y + 1] = (104, 156, 70, 255)
    elif name == "fire":  # раскалённая сердцевина
        for x, y in fill:
            if 3 <= x + y <= 10 and abs(x - y * 0.95) < 1.0:
                p[x + 1, y + 1] = (255, 250, 220, 255)
    save_scaled(img, f"cursor_{name}.png", scale=CURSOR_SCALE)


def make_element_ui():
    make_styled_font("earth", style_earth, EARTH_SHIFT)
    make_styled_font("ice", style_ice, ICE_SHIFT)
    make_styled_font("fire", style_fire)
    make_styled_font("air", style_air, AIR_SHIFT)
    for name in ("earth", "fire", "ice", "air", "void"):
        make_cursor(name)
    print("element fonts and cursors saved")


# --- Иконки способностей -------------------------------------------------------
# 24×24 арт-пикселя (в игре ×ICON_SCALE), палитра воздуха, тёмная обводка
# рисуется сама, фон — плитка _icon_tile. Рисунки: снаряд-комета, расходящаяся
# волна, ветряной рывок-стрела (ускорение) — по наброскам автора; враг в кольце
# ветра, к которому давят четыре стрелки (сжатие).
ICON_SIZE = 24
ICON_SCALE = 2
ICON_OUTLINE = (20, 40, 66)


def _icon_save(pixels, name, dark=(), outline=ICON_OUTLINE):
    """pixels: {(x, y): rgb}; обводка в 8 соседей вокруг рисунка.
    dark: пиксели рисунка, которые закрашиваются обводкой (разделители)."""
    img = Image.new("RGBA", (ICON_SIZE, ICON_SIZE), (0, 0, 0, 0))
    p = img.load()
    for x, y in {(x + dx, y + dy) for x, y in pixels for dx, dy in EIGHT} - set(pixels):
        if 0 <= x < ICON_SIZE and 0 <= y < ICON_SIZE:
            p[x, y] = outline + (255,)
    for (x, y), c in pixels.items():
        if 0 <= x < ICON_SIZE and 0 <= y < ICON_SIZE:
            p[x, y] = c + (255,)
    for x, y in dark:
        if (x, y) in pixels:
            p[x, y] = outline + (255,)
    save_scaled(img, f"ability_{name}.png", ICON_SCALE)


# Фоны: от самого тёмного к самому светлому.
BG_AIR = [(8, 16, 34), (14, 30, 60), (22, 50, 92), (34, 78, 128), (54, 112, 162), (84, 150, 196)]
BG_EMBER = [(14, 5, 8), (34, 9, 12), (62, 16, 16), (100, 30, 20), (146, 56, 26), (196, 96, 40)]
BG_SOUL = [(12, 3, 9), (30, 6, 16), (56, 9, 24), (90, 14, 32), (132, 26, 42), (180, 52, 58)]


def _icon_tile(pixels, name, dark=(), outline=ICON_OUTLINE, bg=BG_AIR, center=(12.0, 12.0), seed=0,
               prefix="ability"):
    """pixels — рисунок {(x, y): rgb}, как для _icon_save; center — откуда светит фон;
    файл — <prefix>_<name>.png."""
    size = ICON_SIZE
    art = dict(pixels)
    edge = {(x + dx, y + dy) for x, y in art for dx, dy in EIGHT} - set(art)
    figure = set(art) | edge
    # Расстояние от каждой клетки фона до рисунка с обводкой — для свечения.
    near = {}
    for y in range(size):
        for x in range(size):
            if (x, y) in figure:
                continue
            best = 9.0
            for fx, fy in figure:
                d = math.hypot(fx - x, fy - y)
                if d < best:
                    best = d
            near[(x, y)] = best
    top = len(bg) - 1
    img = Image.new("RGBA", (size, size), (0, 0, 0, 255))
    p = img.load()
    for y in range(size):
        for x in range(size):
            fx, fy = x + 0.5, y + 0.5
            d = math.hypot(fx - center[0], fy - center[1]) / 15.0
            level = max(0.0, 1.0 - d) ** 1.2 * (top - 2.2) + 0.6
            glow = near.get((x, y), 0.0)
            if glow < 2.6:
                level += 1.0 if glow < 1.6 else 0.5
            # Виньетка: углы и края уходят в темноту.
            rim = min(x, y, size - 1 - x, size - 1 - y)
            if rim < 2:
                level -= (2 - rim) * 0.45
            level = min(max(level, 0.0), float(top))
            # Чистые полосы, шахматка — только на стыке двух полос.
            base = int(level)
            frac = level - base
            if frac > 0.62:
                base += 1
            elif frac > 0.42 and (x + y) % 2 == 0:
                base += 1
            p[x, y] = bg[min(base, top)] + (255,)
    # Искры: редкие светлые точки на фоне, подальше от рисунка.
    for i in range(7):
        x = int(_h(seed, i, 1) * (size - 4)) + 2
        y = int(_h(seed, i, 2) * (size - 4)) + 2
        if near.get((x, y), 0.0) > 2.5:
            p[x, y] = bg[top] + (255,)
    # Фаска плитки.
    for i in range(size):
        for (x, y), c in (((i, 0), bg[min(top, 4)]), ((0, i), bg[min(top, 3)]),
                          ((i, size - 1), bg[0]), ((size - 1, i), bg[0])):
            p[x, y] = c + (255,)
    for x, y in edge:
        if 0 <= x < size and 0 <= y < size:
            p[x, y] = outline + (255,)
    for (x, y), c in art.items():
        if 0 <= x < size and 0 <= y < size:
            p[x, y] = c + (255,)
    for x, y in dark:
        if (x, y) in art:
            p[x, y] = outline + (255,)
    save_scaled(img, f"{prefix}_{name}.png", ICON_SCALE)


def _bez(pts, t):
    while len(pts) > 1:
        pts = [(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for a, b in zip(pts, pts[1:])]
    return pts[0]


# Иконки Пожирателя душ: в духе иконок Вихря — крупные силуэты, раскалённая ось,
# тёплая обводка; огонь, у Исхода — души.
FIRE = [(130, 32, 26), (206, 72, 30), (248, 136, 44), (255, 204, 96), (255, 244, 204)]
# Обводка иконок Пожирателя — тёплая, почти чёрная (у Вихря — тёмно-синяя).
DEVOURER_OUTLINE = (40, 12, 18)


def _blade(px, pts, width, paint, steps=160, profile=0.6, peak=0.5):
    """Штрих вдоль кривой Безье, толще всего на доле пути peak (width), к концам на нет.
    paint(t, q) -> цвет: t — доля пути, q — 0 на оси штриха, 1 на его краю."""
    samples = [_bez(pts, i / steps) for i in range(steps + 1)]
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            best = None
            for i, (sx, sy) in enumerate(samples):
                t = i / steps
                u = t / peak if t < peak else (1.0 - t) / (1.0 - peak)
                r = width / 2 * max(math.sin(math.pi * u / 2), 0.0) ** profile
                if r <= 0.0:
                    continue
                d = math.hypot(x + 0.5 - sx, y + 0.5 - sy)
                if d <= r and (best is None or d / r < best[1]):
                    best = (t, d / r)
            if best:
                c = paint(*best)
                if c is not None:
                    px[(x, y)] = c


def _hot(t, q):
    """Огонь: ось раскалена добела, края и хвост остывают."""
    heat = (1.0 - q) * 0.75 + math.sin(math.pi * t) * 0.45
    return FIRE[4] if heat > 0.95 else FIRE[3] if heat > 0.7 else FIRE[2] if heat > 0.42 else FIRE[1]


def _embers(px, points):
    """Искры и угли: (x, y, яркость 0..2) — 2 раскалена, 0 остывает."""
    for x, y, heat in points:
        if (x, y) not in px:
            px[(x, y)] = (FIRE[1], FIRE[2], FIRE[4])[heat]


def icon_swipe():
    """ЛКМ: три огненных следа когтей одним взмахом, раскалённые посередине."""
    px = {}
    mid = [(20.0, 1.0), (18.0, 13.0), (2.0, 22.0)]
    for shift, scale in ((-6.0, 0.78), (0.0, 1.0), (6.0, 0.78)):
        cx, cy = 11.0, 11.5
        pts = [(cx + (x - cx) * scale + shift * 0.7071, cy + (y - cy) * scale + shift * 0.7071) for x, y in mid]
        _blade(px, pts, 3.6 if shift else 4.2, _hot, profile=0.7)
    # Искры, сорванные с когтей по ходу взмаха.
    _embers(px, [(3, 16, 2), (5, 20, 1), (1, 19, 0), (21, 5, 1), (20, 8, 0), (8, 22, 0)])
    return px, ()


# Иконки второго поколения (tools/icon_art.py): крупный символ на тёмной плитке —
# по одной переделываются старые. Палитра воздуха: фон темнее старого, рисунок от
# глубокого синего до белого, камень — холодный серо-синий.
AIR_ART = icon_art.Palette(
    outline=(10, 20, 40),
    bg=[(5, 10, 22), (9, 19, 40), (14, 32, 64), (21, 50, 92), (33, 76, 128), (52, 108, 164), (82, 146, 200)],
    glyph=[(38, 88, 146), (58, 124, 186), (96, 168, 222), (150, 210, 242), (208, 240, 255), (255, 255, 255)],
    rock=[(22, 32, 50), (36, 50, 74), (56, 74, 102), (86, 108, 138), (132, 156, 184)])


def art_weightless():
    """Пассивка Вихря, Невесомость: путь срывается в пропасть между двумя уступами,
    и ветер выносит его стрелой обратно на край."""
    a = icon_art.Art(center=(15.0, 9.0), sparks=3)
    a.poly([(6.5, 15.0), (17.5, 12.0), (17.5, 24.0), (6.5, 24.0)], 0.0, icon_art.BACK)
    a.poly([(0.0, 16.0), (6.0, 16.0), (7.0, 18.0), (6.2, 24.0), (0.0, 24.0)],
           lambda X, Y: np.where(Y < 17.4, 0.75, 0.25), icon_art.STONE)
    a.poly([(18.0, 13.0), (24.0, 13.0), (24.0, 24.0), (17.0, 24.0), (16.6, 16.0)],
           lambda X, Y: np.where(Y < 14.4, 0.75, 0.25), icon_art.STONE)
    path = [(4.4, 2.0), (6.2, 24.0), (14.0, 23.5), (18.4, 9.0)]
    a.stroke(path, 1.2, 3.2, lambda t: np.clip(0.3 + 0.8 * t, 0, 1))
    a.arrowhead(icon_art.bez(path, 1.0), icon_art.bez_dir(path, 1.0), 5.0, 3.8)
    return a


def art_primary():
    """ЛКМ Вихря, Снаряд ветра: с кулака срываются кольца порыва, каждое крупнее и ярче."""
    a = icon_art.Art(center=(15.0, 9.0), sparks=3)
    for (x, y, rx, w, v) in ((5.0, 19.0, 2.6, 1.0, 0.35), (9.6, 14.4, 4.0, 1.4, 0.6), (15.6, 8.4, 6.2, 2.2, 1.0)):
        a.arc(x, y, rx, rx * 0.42, 180, 360, w * 0.8, w * 0.8, v * 0.55, rot=-45)
        a.arc(x, y, rx, rx * 0.42, 0, 180, w, w, v, rot=-45)
    a.stroke([(2.0, 22.0), (14.0, 10.0)], 0.4, 1.0, icon_art.fade(0.2, 0.4))
    return a


def art_wave():
    """ПКМ Вихря, Волна ветра: огромный серп через всю плитку, за ним — два отзвука."""
    a = icon_art.Art(center=(10.0, 14.0), sparks=3)
    a.crescent((2.0, 22.0), 20.5, (-0.6, 24.4), 18.0, lambda X, Y: np.clip(0.75 + (X - Y) / 60, 0, 1))
    a.arc(2.0, 22.0, 13.0, 13.0, 280, 350, 1.0, 1.6, 0.5)
    a.arc(2.0, 22.0, 7.4, 7.4, 285, 345, 0.8, 1.2, 0.35)
    return a


def art_flight():
    """Shift Вихря, Полёт: эмблема из двух крыльев ветра и стрелы вверх."""
    a = icon_art.Art(center=(12.0, 11.0), sparks=2)
    for side in (1, -1):
        for ex, ey, v in ((10.6, 4.6, 0.95), (11.0, 9.2, 0.72), (9.4, 13.2, 0.5)):
            a.stroke([(12 + side * 1.6, 16.0), (12 + side * (ex * 0.55), ey + 4.0), (12 + side * ex, ey)],
                     2.6, 0.6, icon_art.fade(v, v * 0.85))
    a.poly([(12.0, 1.6), (15.0, 6.0), (13.2, 6.0), (13.2, 19.0), (10.8, 19.0), (10.8, 6.0), (9.0, 6.0)],
           lambda X, Y: np.clip(1.05 - Y / 40, 0, 1))
    return a


def art_compression():
    """R Вихря, Сжатие: воронка сверху — четыре рукава ветра закручиваются в тёмный центр."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=2)
    for k in range(4):
        pts = []
        for i in range(200):
            t = i / 199
            ang = k * math.pi / 2 + t * math.pi * 1.3
            r = 11.0 * (1 - t) + 2.2
            pts.append((12 + math.cos(ang) * r, 12 + math.sin(ang) * r))
        a.trail(pts, 0.6, 2.4, icon_art.fade(0.3, 0.95))
    a.circle(12.0, 12.0, 2.2, 0.0, icon_art.BACK)
    return a


# Огонь Пожирателя: тлеющий фон, раскалённый рисунок, обугленный камень.
EMBER_ART = icon_art.Palette(
    outline=(30, 7, 9),
    bg=[(10, 3, 5), (22, 6, 8), (40, 10, 12), (64, 16, 14), (98, 28, 18), (140, 48, 24), (190, 80, 34)],
    glyph=[(120, 28, 20), (186, 52, 26), (232, 96, 34), (255, 150, 48), (255, 208, 100), (255, 246, 200)],
    rock=[(26, 16, 16), (44, 28, 24), (68, 44, 36), (100, 66, 50), (146, 100, 72)])
# Души Пожирателя: багровый фон, рисунок от тёмной крови до бледно-розового.
SOUL_ART = icon_art.Palette(
    outline=(28, 4, 12),
    bg=[(9, 2, 7), (22, 4, 13), (42, 7, 22), (68, 11, 32), (102, 18, 40), (142, 30, 50), (186, 52, 62)],
    glyph=[(110, 12, 30), (168, 20, 38), (220, 40, 46), (250, 86, 70), (255, 150, 120), (255, 220, 204)],
    rock=[(26, 16, 16), (44, 28, 24), (68, 44, 36), (100, 66, 50), (146, 100, 72)])


def art_brand():
    """ПКМ Пожирателя, Клеймо: из кольца печати на земле рвутся три языка огня."""
    a = icon_art.Art(center=(12.0, 13.0), sparks=3)
    a.ellipse(12.0, 19.0, 10.6, 3.6, 0.0, icon_art.BACK)
    a.ring(12.0, 19.0, 10.6, 3.6, 1.2, 0.85)
    a.flame(7.0, 19.4, 4.6, 11.0, lean=-1.6, v=0.8)
    a.flame(17.0, 19.4, 4.6, 11.0, lean=1.6, v=0.8)
    a.flame(12.0, 19.6, 6.0, 17.0, v=1.05)
    return a


def art_dash():
    """Shift Пожирателя, Рывок сквозь пепел: огненная стрела вправо, позади горит след."""
    a = icon_art.Art(center=(15.0, 13.0), sparks=3)
    a.stroke([(1.0, 15.0), (20.0, 12.4)], 1.0, 4.4, icon_art.fade(0.3, 1.0))
    a.arrowhead((19.0, 12.5), (1.0, -0.13), 4.6, 3.8, 1.0)
    for x, h in ((4.0, 5.0), (8.6, 7.0), (13.0, 5.4)):
        a.flame(x, 16.6, 3.0, h, lean=-1.0, v=0.7)
    return a


def art_exodus():
    """R Пожирателя, Исход: тёмная грудь в раскалённых трещинах, из трещин бьют лучи душ."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    a.rays(12.0, 12.0, 8, 7.6, 12.6, 1.8, 0.4, v=0.8)
    a.circle(12.0, 12.0, 7.0, 0.0, icon_art.BACK)
    for ang in (-60, 30, 120, 200):
        r = math.radians(ang)
        a.stroke([(12.0, 12.0), (12 + math.cos(r) * 3.0, 12 + math.sin(r) * 3.0 + 1),
                  (12 + math.cos(r) * 7.0, 12 + math.sin(r) * 7.0)], 1.4, 0.8, 1.0)
    a.circle(12.0, 12.0, 2.0, 1.0)
    return a


def art_souls():
    """Пассивка Пожирателя, Души: пять огоньков кружат по эллипсу вокруг тёмного сердца."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    a.circle(12.0, 12.0, 4.0, lambda X, Y: np.clip(0.55 - np.hypot(X - 11, Y - 11) / 20, 0, 1), icon_art.STONE)
    a.circle(12.0, 12.0, 1.6, 0.8)
    for i in range(5):
        ang = math.radians(i * 72 - 90)
        a.flame(12 + math.cos(ang) * 8.6, 12 + math.sin(ang) * 6.6 + 1.6, 3.0, 4.8, v=0.95)
    return a


# Лёд Застывшего: кобальтовая ночь, рисунок от глубокого кобальта до белого, тёмный сланец.
ICE_ART = icon_art.Palette(
    outline=(10, 12, 38),
    bg=[(6, 7, 22), (11, 14, 40), (18, 24, 66), (28, 38, 100), (42, 60, 146), (66, 94, 190), (110, 140, 224)],
    glyph=[(34, 64, 160), (52, 104, 212), (100, 154, 238), (164, 198, 252), (214, 230, 255), (255, 255, 255)],
    rock=[(20, 22, 40), (34, 38, 64), (54, 60, 94), (84, 92, 132), (126, 136, 178)])


def art_swipe():
    """ЛКМ Пожирателя, Взмах пламени: прежний рисунок (три следа когтей) на новом фоне."""
    pixels, dark = icon_swipe()
    return icon_art.PixelArt(pixels, dark, center=(12.0, 12.0), sparks=3)


def art_chill():
    """Пассивка Застывшего, Стужа: из угла расползаются ветвистые узоры инея."""
    a = icon_art.Art(center=(8.0, 16.0), sparks=2)

    def fern(x, y, ang, ln, depth, v):
        if depth == 0 or ln < 1.6:
            return
        r = math.radians(ang)
        ex, ey = x + math.cos(r) * ln, y + math.sin(r) * ln
        a.stroke([(x, y), (ex, ey)], 0.6 + depth * 0.45, 0.5 + depth * 0.25, v)
        for k in (0.4, 0.75):
            px, py = x + (ex - x) * k, y + (ey - y) * k
            fern(px, py, ang - 50, ln * 0.42, depth - 1, v * 0.85)
            fern(px, py, ang + 50, ln * 0.42, depth - 1, v * 0.85)
        fern(ex, ey, ang, ln * 0.5, depth - 1, v * 0.9)

    for ang, ln in ((-78, 15.0), (-45, 19.0), (-12, 15.0)):
        fern(2.0, 22.0, ang, ln, 2, 1.0)
    return a


def art_slash():
    """ЛКМ Застывшего, Удар клинком: огромный ледяной серп наискось, кромка — бритва."""
    a = icon_art.Art(center=(10.0, 14.0), sparks=3)
    a.crescent((2.0, 22.0), 20.0, (-1.2, 25.0), 17.4, lambda X, Y: np.clip(0.7 + (X - Y) / 60, 0, 1))
    a.arc(2.0, 22.0, 19.6, 19.6, 275, 355, 0.6, 0.6, 1.0)
    for (x, y, tx, ty) in ((8.0, 14.0, 6.0, 11.0), (12.0, 18.0, 10.4, 15.0)):
        a.shard(x, y, tx, ty, 1.8, 0.6)
    return a


def art_spin():
    """ПКМ Застывшего, Круговой разрез: два полумесяца сомкнулись в круг — полный оборот."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=2)
    a.crescent((12.0, 12.0), 10.6, (13.6, 10.4), 8.4, lambda X, Y: np.clip(0.95 - (X - 1) / 50, 0, 1))
    a.crescent((12.0, 12.0), 6.0, (10.6, 13.4), 4.6, 0.7)
    return a


def art_slide():
    """Shift Застывшего, Скольжение: вдоль пути из земли рвутся кристаллы, ближние выше."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=2)
    for (x, y, h, w, v) in ((19.0, 9.6, 4.4, 2.8, 0.6), (15.0, 12.6, 6.6, 3.6, 0.75),
                            (10.0, 16.4, 9.0, 4.4, 0.9), (4.6, 21.0, 12.0, 5.2, 1.0)):
        a.shard(x, y, x + 0.6, y - h, w, v)
    a.stroke([(2.0, 23.0), (22.0, 8.0)], 1.0, 0.4, 0.35)
    return a


def art_tomb():
    """R Застывшего, Ледяная гробница: веер стужи 110° к курсору, по нему лучи инея,
    на кромке — кристаллы."""
    a = icon_art.Art(center=(10.0, 14.0), sparks=0)
    cx, cy = 3.0, 21.0
    pts = [(cx, cy)]
    for i in range(41):
        ang = math.radians(-45 - 55 + 110 * i / 40)
        pts.append((cx + math.cos(ang) * 17.0, cy + math.sin(ang) * 17.0))
    a.poly(pts, lambda X, Y: np.clip(np.hypot(X - cx, Y - cy) / 40, 0, 1))
    for k in range(4):
        ang = math.radians(-45 - 42 + 84 * k / 3)
        a.stroke([(cx + math.cos(ang) * 3.0, cy + math.sin(ang) * 3.0),
                  (cx + math.cos(ang) * 15.0, cy + math.sin(ang) * 15.0)], 0.5, 1.2, icon_art.fade(0.3, 0.75))
    for k in range(5):
        ang = math.radians(-45 - 50 + 100 * k / 4)
        x, y = cx + math.cos(ang) * 16.0, cy + math.sin(ang) * 16.0
        a.shard(x, y, x + math.cos(ang) * 5.4, y + math.sin(ang) * 5.4, 3.0, 1.0)
    return a


# Земля Ваятеля: мшистая тьма, тёплый камень, зелёно-золотой свет в щелях.
EARTH_ART = icon_art.Palette(
    outline=(26, 19, 13),
    bg=[(8, 9, 6), (16, 19, 11), (28, 33, 18), (44, 51, 26), (64, 72, 36), (92, 100, 50), (132, 138, 72)],
    glyph=[(84, 110, 34), (126, 150, 40), (176, 190, 56), (220, 222, 96), (246, 240, 160), (255, 252, 222)],
    rock=[(44, 36, 30), (72, 62, 50), (110, 96, 78), (160, 142, 116), (214, 200, 170)])


def _rock_tone(v):
    """Тон камня ровно по ступеням палитры: промежуточный даёт шахматку."""
    return round(min(max(v, 0.0), 1.0) * 4) / 4


def _rock_spike(a, bx, by, tx, ty, w, v=1.0):
    """Каменный шип: основание в (bx, by), остриё в (tx, ty); светлая и теневая грань."""
    dx, dy = tx - bx, ty - by
    ln = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / ln, dx / ln
    left = (bx + nx * w / 2, by + ny * w / 2)
    right = (bx - nx * w / 2, by - ny * w / 2)
    mid = (bx + dx * 0.22, by + dy * 0.22)
    lit, dim = (left, right) if nx <= 0 else (right, left)
    a.poly([lit, (tx, ty), mid, (bx, by)], _rock_tone(v), icon_art.STONE)
    a.poly([dim, (tx, ty), mid, (bx, by)], _rock_tone(v * 0.5), icon_art.STONE)


def _glow_crack(a, pts, w=1.4, v=1.0, jag=0.9, seed=0, mat=icon_art.GLOW):
    """Светящаяся трещина: ломаная по точкам, изломы задаёт seed; mat=SEP — тёмный разлом."""
    path = []
    rnd = np.random.default_rng(seed)
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(2, int(math.hypot(x1 - x0, y1 - y0) / 2.4))
        for i in range(n):
            t = i / n
            path.append((x0 + (x1 - x0) * t + rnd.uniform(-jag, jag), y0 + (y1 - y0) * t + rnd.uniform(-jag, jag)))
    path.append(pts[-1])
    for p, q in zip(path, path[1:]):
        a.stroke([p, q], w, w, v, mat, steps=40)


def art_fault():
    """Пассивка Ваятеля, Разлом: две трещины сходятся, в узле — вспышка взрыва сети."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    _glow_crack(a, [(1.0, 4.0), (12.0, 12.0), (23.0, 20.0)], 1.6, 0.85, seed=20)
    _glow_crack(a, [(2.0, 21.0), (12.0, 12.0), (22.0, 3.0)], 1.6, 0.85, seed=21)
    pts = []
    for i in range(16):
        ang = math.radians(i * 22.5)
        r = 6.6 if i % 4 == 0 else (3.6 if i % 2 == 0 else 2.2)
        pts.append((12 + math.cos(ang) * r, 12 + math.sin(ang) * r))
    a.poly(pts, lambda X, Y: np.clip(1.05 - np.hypot(X - 12, Y - 12) / 12, 0, 1))
    return a


def art_hammer():
    """ЛКМ Ваятеля, Молот: от точки удара веером ±80° расходятся волны."""
    a = icon_art.Art(center=(12.0, 16.0), sparks=0)
    for r, w, v in ((6.0, 1.6, 0.6), (11.0, 2.2, 0.8), (16.6, 3.0, 1.0)):
        a.arc(12.0, 22.0, r, r, -170, -10, w, w, v)
    a.circle(12.0, 22.0, 2.6, 1.0)
    return a


def art_spikes():
    """ПКМ Ваятеля, Гряда шипов: шипы бегут к курсору по трещине, ближние выше."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    for (x, y, h, w) in ((20.0, 9.0, 4.4, 2.8), (16.0, 12.4, 7.0, 3.8), (11.0, 16.4, 10.0, 4.8), (5.0, 21.4, 13.4, 6.0)):
        _rock_spike(a, x, y, x + 0.6, y - h, w)
    _glow_crack(a, [(2.0, 23.0), (22.0, 8.0)], 1.0, 0.8, jag=0.3, seed=70)
    return a


def art_roots():
    """Shift Ваятеля, Корни: к курсору из земли тянется ряд изогнутых корней со светящейся жилой."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    for (x, y, h, s) in ((19.0, 9.4, 5.0, 0.7), (14.4, 13.0, 7.4, 0.85), (9.0, 17.0, 10.0, 1.0), (3.6, 21.4, 12.0, 1.1)):
        pts = [(x, y), (x - 2.4 * s, y - h * 0.5), (x + 1.6 * s, y - h)]
        a.stroke(pts, 2.8 * s, 0.6, icon_art.fade(0.5, 0.3), icon_art.STONE)
        a.stroke(pts, max(0.5, 2.8 * s * 0.3), 0.4, icon_art.fade(0.9, 0.5))
    return a


def art_palisade():
    """R Ваятеля, Частокол: из точки под Ваятелем веером рвутся шипы."""
    a = icon_art.Art(center=(12.0, 16.0), sparks=0)
    a.ellipse(12.0, 21.0, 9.0, 2.2, 1.0)
    for (ang, ln, w) in ((-160, 8.0, 3.4), (-20, 8.0, 3.4), (-130, 13.0, 4.4), (-50, 13.0, 4.4), (-90, 19.0, 6.0)):
        r = math.radians(ang)
        _rock_spike(a, 12.0, 21.0, 12 + math.cos(r) * ln, 21 + math.sin(r) * ln, w, 1.0 if ang == -90 else 0.75)
    return a


# (имя, рисунок, палитра, сид искр фона) — файл ability_<имя>.png.
ART_ICONS = (
    ("weightless", art_weightless, AIR_ART, 0),
    ("primary", art_primary, AIR_ART, 3),
    ("wave", art_wave, AIR_ART, 1),
    ("flight", art_flight, AIR_ART, 9),
    ("compression", art_compression, AIR_ART, 7),
    ("brand", art_brand, EMBER_ART, 6),
    ("dash", art_dash, EMBER_ART, 1),
    ("exodus", art_exodus, SOUL_ART, 10),
    ("souls", art_souls, SOUL_ART, 7),
    ("swipe", art_swipe, EMBER_ART, 4),
    ("chill", art_chill, ICE_ART, 5),
    ("slash", art_slash, ICE_ART, 8),
    ("spin", art_spin, ICE_ART, 9),
    ("slide", art_slide, ICE_ART, 1),
    ("tomb", art_tomb, ICE_ART, 1),
    ("fault", art_fault, EARTH_ART, 6),
    ("hammer", art_hammer, EARTH_ART, 12),
    ("spikes", art_spikes, EARTH_ART, 1),
    ("roots", art_roots, EARTH_ART, 2),
    ("palisade", art_palisade, EARTH_ART, 2),
)


def make_art_icons(names=()):
    for name, draw, palette, seed in ART_ICONS:
        if names and name not in names:
            continue
        save_scaled(icon_art.render(draw(), palette, seed), f"ability_{name}.png", ICON_SCALE)
    print("art icons saved")


# Земля: камень, охра и мох, согласованные со шрифтом стихии.
EARTH_OUTLINE = (34, 24, 20)
BG_EARTH = [(16, 17, 12), (31, 35, 21), (49, 56, 30), (72, 80, 41), (101, 108, 55), (142, 145, 78)]
STONE = (160, 142, 116)


# Лёд Застывшего: его иконки нарисованы заново (make_art_icons, ICE_ART); старый фон
# остался только в списке make_ability_icons.
ICE_OUTLINE = (12, 16, 46)
BG_ICE = [(10, 12, 34), (19, 24, 66), (29, 40, 104), (42, 62, 153),
          (69, 101, 194), (123, 155, 229)]


def make_ability_icons():
    # (имя, рисунок, обводка, фон, откуда светит фон)
    for seed, (name, draw, outline, bg, center) in enumerate((
            ("primary", None, ICON_OUTLINE, BG_AIR, (15.0, 8.0)),
            ("wave", None, ICON_OUTLINE, BG_AIR, (8.0, 16.0)),
            ("flight", None, ICON_OUTLINE, BG_AIR, (16.0, 12.0)),
            ("compression", None, ICON_OUTLINE, BG_AIR, (12.0, 12.0)),
            ("swipe", icon_swipe, DEVOURER_OUTLINE, BG_EMBER, (12.0, 12.0)),
            ("brand", None, DEVOURER_OUTLINE, BG_EMBER, (12.0, 17.0)),
            ("dash", None, DEVOURER_OUTLINE, BG_EMBER, (16.0, 12.0)),
            ("exodus", None, DEVOURER_OUTLINE, BG_SOUL, (12.0, 12.0)),
            ("souls", None, DEVOURER_OUTLINE, BG_SOUL, (11.5, 16.0)),
            # Новые иконки — в конец: номер в списке задаёт искры фона остальных.
            ("weightless", None, ICON_OUTLINE, BG_AIR, (12.0, 9.0)),  # make_art_icons
            ("hammer", None, EARTH_OUTLINE, BG_EARTH, (12.0, 12.0)),
            ("spikes", None, EARTH_OUTLINE, BG_EARTH, (12.0, 15.0)),
            ("roots", None, EARTH_OUTLINE, BG_EARTH, (12.0, 13.0)),
            ("palisade", None, EARTH_OUTLINE, BG_EARTH, (12.0, 14.0)),
            ("fault", None, EARTH_OUTLINE, BG_EARTH, (12.0, 15.0)),
            ("chill", None, ICE_OUTLINE, BG_ICE, (11.0, 10.0)),
            ("slash", None, ICE_OUTLINE, BG_ICE, (12.0, 12.0)),
            ("spin", None, ICE_OUTLINE, BG_ICE, (12.0, 12.0)),
            ("slide", None, ICE_OUTLINE, BG_ICE, (16.0, 12.0)),
            ("tomb", None, ICE_OUTLINE, BG_ICE, (10.0, 14.0)))):
        if any(name == art[0] for art in ART_ICONS):
            continue  # нарисована заново: make_art_icons
        pixels, dark = draw()
        _icon_tile(pixels, name, dark, outline, bg, center, seed)
    print("ability icons saved")


MUT_OUTLINE = (24, 10, 26)


# Иконки мутаций, второе поколение (tools/icon_art.py): по палитре на слой.
# Тело: лиловая тьма, рисунок от тёмной крови через плоть к белому, камень — лилово-серый.
BODY_ART = icon_art.Palette(
    outline=MUT_OUTLINE,
    bg=[(8, 4, 10), (16, 8, 20), (30, 14, 34), (50, 22, 54), (76, 34, 78), (108, 52, 104), (150, 80, 136)],
    glyph=[(134, 16, 32), (196, 32, 44), (242, 92, 82), (246, 160, 140), (255, 214, 196), (255, 248, 240)],
    rock=[(46, 36, 48), (76, 64, 78), (114, 100, 114), (162, 148, 158), (214, 204, 208)])


def _heart_pts(cx, cy, size, n=80):
    """Контур сердца шириной 2*size с центром (cx, cy)."""
    k = size / 16.0
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 16 * math.sin(t) ** 3
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((cx + x * k, cy + (y - 2.5) * k))
    return pts


def _feather(a, spine, width, v_a=1.0, v_b=0.8, start=0.16, notches=((0.5, 1), (0.66, -1)), rachis=0.6):
    """Перо вдоль кривой spine: два опахала разного тона, щели-расщепы, стержень."""
    spine_pts, side_a, side_b = [], [], []
    for i in range(61):
        t = start + (1 - start) * i / 60
        x, y = icon_art.bez(spine, t)
        dx, dy = icon_art.bez_dir(spine, t)
        u = (t - start) / (1 - start)
        w = width * math.sin(math.pi * min(u, 1.0) * 0.92 + 0.08) ** 0.6 + 0.25
        spine_pts.append((x, y))
        side_a.append((x - dy * w, y + dx * w))
        side_b.append((x + dy * w, y - dx * w))
    a.poly(spine_pts + side_a[::-1], v_a)
    a.poly(spine_pts + side_b[::-1], v_b)
    for t, s in notches:
        x, y = icon_art.bez(spine, t)
        dx, dy = icon_art.bez_dir(spine, t)
        nx, ny = -dy * s, dx * s
        a.stroke([(x + nx * width * 0.5, y + ny * width * 0.5),
                  (x + nx * width * 1.5 - dx * 1.6, y + ny * width * 1.5 - dy * 1.6)], 0.9, 0.9, 0.0, icon_art.SEP)
    if rachis is not None:
        a.stroke([icon_art.bez(spine, i / 20) for i in range(21)], 1.1, 0.5, rachis)


def art_light_body():
    """Лёгкое тело: перо наискось, за ним три линии скорости."""
    a = icon_art.Art(center=(13.0, 10.0), sparks=2)
    for (x0, y0, x1, y1, w) in ((1.5, 13.0, 7.5, 7.0, 1.2), (4.5, 19.0, 11.0, 12.5, 1.4), (10.0, 22.5, 15.0, 17.5, 1.0)):
        a.stroke([(x0, y0), (x1, y1)], w * 0.4, w, icon_art.fade(0.2, 0.5))
    _feather(a, [(5.0, 20.0), (11.0, 12.0), (21.0, 3.0)], 3.8)
    return a


def art_stone_skin():
    """Каменная кожа: светящийся выпад слева упирается в каменную плиту и разлетается искрами."""
    a = icon_art.Art(center=(13.0, 12.0), sparks=0)
    a.poly([(15.0, 1.0), (23.0, 1.0), (23.0, 23.0), (16.6, 23.0), (14.0, 12.0)],
           lambda X, Y: np.where(X < 16.8, 1.0, np.where(Y < 10, 0.75, 0.5)), icon_art.STONE)
    a.stroke([(16.4, 2.0), (15.2, 9.0), (17.0, 15.0), (16.2, 22.0)], 0.6, 0.6, 0.0, icon_art.SEP)
    a.stroke([(1.0, 18.0), (12.6, 12.6)], 0.8, 3.2, icon_art.fade(0.3, 0.95))
    for ang, ln in ((-150, 6.0), (-120, 7.0), (160, 5.4), (-175, 6.4), (130, 4.6)):
        r = math.radians(ang)
        a.stroke([(13.0, 12.0), (13 + math.cos(r) * ln, 12 + math.sin(r) * ln)], 1.2, 0.4, icon_art.fade(1.0, 0.5))
    a.circle(13.0, 12.0, 1.8, 1.0)
    return a


def art_fury():
    """Ярость: треснувшее сердце, из трещины бьёт свет, вокруг — лучи."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    a.rays(12.0, 12.0, 10, 9.0, 12.6, 1.6, 0.5, v=0.55)
    a.poly(_heart_pts(12.0, 12.6, 9.0), lambda X, Y: np.clip(0.5 - 0.4 * np.hypot(X - 9.0, Y - 9.0) / 14.0, 0, 1))
    _glow_crack(a, [(12.0, 6.0), (10.6, 11.0), (13.2, 14.0), (12.0, 19.0)], 1.2, 1.0, jag=0.4, seed=4)
    return a


def _flesh(cx, cy, r, v0=0.85, v1=0.35):
    """Тон плоти шара (cx, cy, r): светлее сверху-слева."""
    return lambda X, Y: np.clip(v0 + (v1 - v0) * np.hypot(X - (cx - r * 0.35), Y - (cy - r * 0.4)) / (r * 1.5), 0, 1)


def _dart(a, x, y, ang, ln, w, v):
    """Снаряд: голова в (x, y), хвост длиной ln назад по углу ang."""
    r = math.radians(ang)
    dx, dy = math.cos(r), math.sin(r)
    a.stroke([(x - dx * ln, y - dy * ln), (x, y)], w * 0.3, w, icon_art.fade(v * 0.4, v))
    a.circle(x, y, w * 0.55, min(1.0, v + 0.2))


def art_swelling():
    """Разбухание: тёмный шар плоти лопается по швам, по трещинам бьёт свет."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    a.circle(12.0, 12.0, 10.0, _flesh(12.0, 12.0, 10.0, 0.5, 0.15))
    for k, pts in enumerate(([(12.0, 2.4), (11.0, 8.0), (13.0, 12.0)], [(3.0, 14.0), (8.0, 12.6), (13.0, 12.0)],
                             [(13.0, 12.0), (17.0, 15.0), (19.6, 20.0)])):
        _glow_crack(a, pts, 1.2, 1.0, jag=0.5, seed=50 + k)
    return a


def art_short_breath():
    """Частое дыхание: залп из трёх — два снаряда летят ровно, третий ушёл вкривь."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    for (ang, d, v) in ((-30, 18.0, 0.8), (-55, 19.0, 0.8)):
        r = math.radians(ang)
        _dart(a, 2 + math.cos(r) * d, 22 + math.sin(r) * d, ang, 9.0, 3.0, v)
    a.stroke([(2.0, 22.0), (6.0, 14.0), (13.0, 17.0), (18.0, 8.0)], 0.6, 2.2, icon_art.fade(0.2, 0.9))
    a.circle(18.0, 8.0, 1.6, 1.0)
    return a


def art_hunger():
    """Голод: три рукава крови закручиваются в тёмную глотку."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    for k in range(3):
        pts = []
        for i in range(200):
            t = i / 199
            ang = k * 2 * math.pi / 3 + t * math.pi * 1.5
            r = 11.0 * (1 - t) + 3.0
            pts.append((12 + math.cos(ang) * r, 12 + math.sin(ang) * r))
        a.trail(pts, 0.8, 2.8, icon_art.fade(0.1, 0.6))
    a.circle(12.0, 12.0, 3.0, 0.0, icon_art.BACK)
    return a


def _drop_pts(cx, cy, r, h, n=60):
    """Контур капли: круг радиуса r в (cx, cy), остриё на h выше центра."""
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = math.sin(t) * abs(math.sin(t / 2)) ** 0.9
        y = math.cos(t)
        pts.append((cx + x * r * 1.05, cy - (y * (h if y > 0 else r))))
    return pts


def art_overgrowth():
    """Нарост: крест исцеления из плоти, свет из-за него."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=2)
    a.poly([(9.0, 3.0), (15.0, 3.0), (15.0, 9.0), (21.0, 9.0), (21.0, 15.0), (15.0, 15.0), (15.0, 21.0),
            (9.0, 21.0), (9.0, 15.0), (3.0, 15.0), (3.0, 9.0), (9.0, 9.0)], _flesh(12.0, 12.0, 9.0, 1.0, 0.4))
    return a


def art_thick_blood():
    """Густая кровь: огромная тёмная капля, свет из-за неё ложится ярким ободом."""
    a = icon_art.Art(center=(12.0, 13.0), sparks=0)
    a.poly(_drop_pts(12.0, 14.0, 9.0, 12.6), 1.0)
    a.poly(_drop_pts(11.6, 14.4, 7.8, 11.0), _flesh(11.6, 14.4, 8.0, 0.4, 0.05))
    a.ellipse(8.4, 13.0, 1.4, 2.6, 0.8)
    return a


def art_restlessness():
    """Беспокойство: двойная спираль наискось — гены не стоят на месте."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    pts1, pts2 = [], []
    for i in range(200):
        t = i / 199
        bx, by = 3 + 18 * t, 21 - 18 * t
        s = math.sin(t * 2.5 * 2 * math.pi) * 4.0
        pts1.append((bx + s * 0.7071, by + s * 0.7071))
        pts2.append((bx - s * 0.7071, by - s * 0.7071))
    a.trail(pts2, 1.6, 1.6, 0.4)
    for k in range(10):
        i = int((k + 0.5) / 10 * 199)
        a.stroke([pts1[i], pts2[i]], 0.7, 0.7, 0.6)
    a.trail(pts1, 1.8, 1.8, 0.95)
    return a


# Правила: сланцевая тьма, рисунок от тёмного фиолета до белого, камень — холодный сланец.
RULE_ART = icon_art.Palette(
    outline=(10, 10, 20),
    bg=[(4, 5, 8), (8, 10, 14), (18, 20, 30), (30, 32, 48), (46, 48, 70), (68, 70, 98), (100, 100, 134)],
    glyph=[(70, 40, 120), (118, 76, 180), (170, 128, 230), (214, 190, 255), (246, 238, 255), (255, 255, 255)],
    rock=[(32, 34, 48), (54, 56, 76), (84, 86, 112), (126, 128, 156), (180, 182, 206)])


def art_hollow_vortex():
    """Полый вихрь: смерч расширяется вверх, вдоль него тёмная трещина — быстрый, но непрочный."""
    a = icon_art.Art(center=(12.0, 9.0), sparks=0)
    pts = []
    for i in range(240):
        t = i / 239
        ang = t * 3.0 * 2 * math.pi
        r = 1.6 + t * 9.0
        pts.append((12 + math.cos(ang) * r, 21 - t * 18 + math.sin(ang) * r * 0.3))
    a.trail(pts, 1.0, 2.6, icon_art.fade(0.4, 1.0))
    _glow_crack(a, [(9.0, 3.0), (12.6, 11.0), (11.0, 19.0)], 0.9, 0.0, jag=0.5, seed=6, mat=icon_art.SEP)
    return a


def art_rooting():
    """Укоренение: над землёй купол из корней — укрытие, пока стоишь."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    a.poly([(0.0, 19.4), (24.0, 19.4), (24.0, 24.0), (0.0, 24.0)],
           lambda X, Y: np.where(Y < 20.6, 0.5, 0.25), icon_art.STONE)
    for k in range(5):
        x0 = 2.0 + k * 5.0
        a.stroke([(x0, 19.6), (12 + (x0 - 12) * 0.5, 4.0 + abs(x0 - 12) * 0.4), (24 - x0, 19.6)],
                 1.6, 1.6, 0.5 + k % 2 * 0.3)
    return a


def art_storm_core():
    """Штормовое ядро: молния-стрела вверх — сила в полёте."""
    a = icon_art.Art(center=(12.0, 9.0), sparks=2)
    a.poly([(12.0, 1.0), (19.0, 8.0), (14.6, 8.0), (16.0, 13.0), (12.4, 13.0), (14.0, 22.0), (8.0, 11.0),
            (11.6, 11.0), (9.4, 8.0), (5.0, 8.0)], lambda X, Y: np.clip(1.05 - Y / 30, 0, 1))
    return a


def art_last_breath():
    """Последний вздох: тусклое каменное сердце, а позади него — огромная вспышка."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    star = []
    for i in range(16):
        ang = math.radians(-90.0 + i * 180 / 8)
        r = 11.6 if i % 2 == 0 else 4.0
        star.append((12.0 + math.cos(ang) * r, 12.0 + math.sin(ang) * r))
    a.poly(star, lambda X, Y: np.clip(1.0 + (0.4 - 1.0) * np.hypot(X - 12.0, Y - 12.0) / 11.6, 0, 1))
    a.poly(_heart_pts(12.0, 13.0, 6.6), lambda X, Y: np.where(X < 12, 0.5, 0.25), icon_art.STONE)
    return a


def art_greed():
    """Алчность: стопка монет, над ней жадный огонь души."""
    a = icon_art.Art(center=(12.0, 9.0), sparks=0)
    a.flame(12.0, 13.0, 12.0 * 0.55, 12.0, lean=0.0, v=1.0)
    for k, y in enumerate((20.4, 17.6, 14.8)):
        a.ellipse(12.0, y, 7.0, 2.2, 0.5, icon_art.STONE)
        a.ellipse(12.0, y - 0.8, 7.0, 2.0, 0.75 if k < 2 else 1.0, icon_art.STONE)
    return a


def art_fragile_vessel():
    """Хрупкий сосуд: сердце-сосуд из камня, сквозь трещину льётся свет."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    a.poly(_heart_pts(12.0, 13.0, 9.6), lambda X, Y: np.where(X < 12, 0.75, 0.5), icon_art.STONE)
    _glow_crack(a, [(12.0, 6.0), (10.0, 11.0), (13.4, 15.0), (12.0, 20.0)], 1.4, 1.0, jag=0.4, seed=6)
    return a


def _rot_rect(cx, cy, w, h, deg):
    """Прямоугольник с полуосями w, h, повёрнутый на deg градусов вокруг (cx, cy)."""
    r = math.radians(deg)
    c, s = math.cos(r), math.sin(r)
    return [(cx + x * c - y * s, cy + x * s + y * c) for x, y in ((-w, -h), (w, -h), (w, h), (-w, h))]


def art_blood_price():
    """Кровавая цена: песочные часы, а вместо песка — кровь."""
    a = icon_art.Art(center=(12.0, 12.0), sparks=0)
    top, bottom, half, waist, v = 1.6, 21.6, 7.0, 1.0, 0.5
    a.poly([(12.0 - half, top), (12.0 + half, top), (12.0 + half, top + 1.6), (12.0 - half, top + 1.6)], v, icon_art.STONE)
    a.poly([(12.0 - half, bottom - 1.6), (12.0 + half, bottom - 1.6), (12.0 + half, bottom), (12.0 - half, bottom)],
           v, icon_art.STONE)
    mid = (top + bottom) / 2
    for s in (1, -1):
        a.stroke([(12.0 + s * (half - 1.4), top + 1.6), (12.0 + s * waist, mid), (12.0 + s * (half - 1.4), bottom - 1.6)],
                 0.9, 0.9, v + 0.25, icon_art.STONE)
    a.poly([(6.6, 3.4), (17.4, 3.4), (12.0, 9.6)], 0.9)
    a.stroke([(12.0, 10.0), (12.0, 16.0)], 0.6, 0.6, 1.0)
    a.poly([(6.6, 19.8), (17.4, 19.8), (12.0, 14.6)], 0.7)
    return a


def art_forsaken():
    """Отвергнутое: веер из трёх карт — твоя светлая, две чужие каменные в трещинах."""
    a = icon_art.Art(center=(12.0, 11.0), sparks=0)
    for deg, x in ((-28, 6.6), (28, 17.4)):
        a.poly(_rot_rect(x, 12.6, 3.6, 5.6, deg), 0.5, icon_art.STONE)
        a.poly(_rot_rect(x, 12.6, 2.6, 4.6, deg), 0.25, icon_art.STONE)
    _glow_crack(a, [(5.0, 9.0), (7.6, 13.0), (6.0, 16.0)], 0.6, 0.0, jag=0.3, seed=1, mat=icon_art.SEP)
    _glow_crack(a, [(19.0, 9.0), (16.6, 13.0), (18.0, 16.0)], 0.6, 0.0, jag=0.3, seed=2, mat=icon_art.SEP)
    cx, cy, w, h = 12.0, 11.0, 4.0, 6.0
    a.poly(_rot_rect(cx, cy, w, h, 0), lambda X, Y: np.clip(1.0 - np.hypot(X - (cx - w), Y - (cy - h)) / (h * 5), 0, 1))
    a.poly([(cx, cy - h * 0.42), (cx + w * 0.5, cy), (cx, cy + h * 0.42), (cx - w * 0.5, cy)], 0.0, icon_art.SEP)
    return a


# (id, рисунок, палитра, сид искр фона) — файл mutation_<id>.png.
ART_MUTATIONS = (
    ("light_body", art_light_body, BODY_ART, 2),
    ("stone_skin", art_stone_skin, BODY_ART, 6),
    ("fury", art_fury, BODY_ART, 7),
    ("swelling", art_swelling, BODY_ART, 8),
    ("short_breath", art_short_breath, BODY_ART, 13),
    ("hunger", art_hunger, BODY_ART, 11),
    ("overgrowth", art_overgrowth, BODY_ART, 7),
    ("thick_blood", art_thick_blood, BODY_ART, 20),
    ("restlessness", art_restlessness, BODY_ART, 1),
    ("hollow_vortex", art_hollow_vortex, RULE_ART, 11),
    ("rooting", art_rooting, RULE_ART, 9),
    ("storm_core", art_storm_core, RULE_ART, 4),
    ("last_breath", art_last_breath, RULE_ART, 13),
    ("greed", art_greed, RULE_ART, 5),
    ("fragile_vessel", art_fragile_vessel, RULE_ART, 4),
    ("blood_price", art_blood_price, RULE_ART, 1),
    ("forsaken", art_forsaken, RULE_ART, 4),
)


def make_mutation_icons(only=None):
    for name, draw, palette, seed in ART_MUTATIONS:
        if only and name not in only:
            continue
        save_scaled(icon_art.render(draw(), palette, seed), f"mutation_{name}.png", ICON_SCALE)
    print("mutation icons saved")


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["--earth-icons"]:
        make_art_icons({"hammer", "spikes", "roots", "palisade", "fault"})
    elif sys.argv[1:] == ["--ice-icons"]:
        make_art_icons({"chill", "slash", "spin", "slide", "tomb"})
    elif sys.argv[1:2] == ["--mutation-icons"]:
        make_mutation_icons(set(sys.argv[2:]))
    elif sys.argv[1:2] == ["--art-icons"]:
        make_art_icons(set(sys.argv[2:]))
    elif not sys.argv[1:]:
        make_font()
        make_ui()
        make_element_ui()
        make_ability_icons()
        make_art_icons()
        make_mutation_icons()
    else:
        raise SystemExit("Usage: python3 tools/gen_ui.py [--earth-icons | --ice-icons | --mutation-icons [name...]"
                         " | --art-icons [name...]]")
