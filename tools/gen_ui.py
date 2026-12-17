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

from PIL import Image, ImageDraw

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

    # Переключатель.
    pal = {"o": OUTLINE, "d": (40, 44, 56, 255), "k": (150, 140, 130, 255), "K": (200, 190, 172, 255),
           "g": (120, 168, 96, 255), "G": (164, 206, 120, 255), "w": STONE, "s": (90, 84, 80, 255)}
    off = ["..oooooooooo..",
           ".oddddddddddo.",
           "oookkkoddddddo",
           "okKKKkoddddddo",
           "okKKKkoddddddo",
           "oskkksoddddddo",
           ".ooooooooooooo."[:14],
           ]
    on = ["..oooooooooo..",
          ".oggggggggggo.",
          "ogggggggoKKKoo",
          "oGggggggokwwKo",
          "oGggggggokwwKo",
          "ogggggggoskkso",
          ".oooooooooooo.",
          ]
    off[-1] = ".oooooooooooo."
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


def style_earth(mask, code):
    """Жирный камень, поросший мхом сверху."""
    bold = mask | {(x + 1, y) for x, y in mask}
    colors = {}
    for x, y in bold:
        top = (x, y - 1) not in bold
        if top and y <= 5:
            colors[(x, y)] = (128, 178, 78) if _h(code, x, y) > 0.4 else (88, 140, 60)
        elif (x - 1, y) not in bold:
            colors[(x, y)] = (214, 200, 170)
        elif y <= 4:
            colors[(x, y)] = (190, 172, 142)
        elif y <= 6:
            colors[(x, y)] = (160, 142, 116)
        else:
            colors[(x, y)] = (122, 106, 90)
        if not top and _h(code, x, y, 7) > 0.93:
            colors[(x, y)] = (92, 80, 70)  # трещинка
    return _outlined(colors, (34, 24, 20)), 2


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
    """Снежно-белые буквы с сосульками."""
    colors = {}
    for x, y in mask:
        colors[(x, y)] = (255, 255, 255) if y <= 3 else (230, 236, 242) if y <= 6 else (198, 210, 222)
    for x, y in mask:
        # Только с концов вертикальных штрихов: иначе «с» превращается в «ς».
        stem_end = (x, y + 1) not in mask and (x, y - 1) in mask
        if stem_end and y >= 6 and _h(code, x, y) < 0.5:
            colors.setdefault((x, y + 1), (208, 226, 238))
            if _h(code, x, y, 5) < 0.45:
                colors.setdefault((x, y + 2), (156, 186, 210))
    return _outlined(colors, (42, 52, 70)), 1


def style_air(mask, code):
    """Прямые буквы с небесным градиентом. Ветер добавляет шейдер в меню."""
    colors = {}
    for x, y in mask:
        colors[(x, y)] = (255, 255, 255) if y <= 4 else (214, 240, 252) if y <= 6 else (160, 214, 240)
    return _outlined(colors, (26, 58, 92)), 1


def make_styled_font(name, style):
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
        rendered.append((ch, img, x0 - 1, y0 + STYLE_SHIFT, len(rows[0]) + 1 + extra))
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
        f"common lineHeight={CELL_H + 2 + STYLE_SHIFT} base={BASE + STYLE_SHIFT} "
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
    for name, style in (("earth", style_earth), ("fire", style_fire), ("ice", style_ice), ("air", style_air)):
        make_styled_font(name, style)
        make_cursor(name)
    make_cursor("void")
    print("element fonts and cursors saved")


# --- Иконки способностей -------------------------------------------------------
# 24×24 арт-пикселя (в игре ×ICON_SCALE), палитра воздуха, тёмная обводка
# рисуется сама, фон — плитка _icon_tile. Рисунки: снаряд-комета, расходящаяся
# волна, ветряной рывок-стрела (ускорение) — по наброскам автора; враг в кольце
# ветра, к которому давят четыре стрелки (сжатие).
ICON_SIZE = 24
ICON_SCALE = 2
ICON_OUTLINE = (20, 40, 66)
ICON_WHITE = (255, 255, 255)
ICON_LIGHT = (206, 236, 250)
ICON_MID = (130, 194, 232)
ICON_DEEP = (70, 130, 186)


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


# Иконки — плитки во весь квадрат, как иконки навыков: свой фон у каждого Странника
# (градиент с упорядоченным дизерингом, светлее за рисунком, к краям темнее), свечение
# вокруг рисунка, редкие искры, фаска по краю (верх и лево светлее, низ и право темнее).
# Рисунок — поверх, в своей тёмной обводке.
BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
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


def _stroke(px, pts, w0, w1, colors, steps=200):
    """Кривая Безье с толщиной от w0 к w1; colors: [(t_до, цвет), ...] вдоль кривой."""
    samples = [_bez(pts, i / steps) for i in range(steps + 1)]
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            best = None
            for i, (sx, sy) in enumerate(samples):
                t = i / steps
                r = (w0 + (w1 - w0) * t) / 2
                d = math.hypot(x + 0.5 - sx, y + 0.5 - sy)
                if d <= r and (best is None or d - r < best[0]):
                    best = (d - r, t)
            if best:
                t = best[1]
                for lim, c in colors:
                    if t <= lim:
                        px[(x, y)] = c
                        break


def _thin(px, pts, colors, steps=400):
    """Линия в 1 пиксель вдоль кривой Безье, без Г-образных ступенек."""
    path = []
    for i in range(steps + 1):
        x, y = _bez(pts, i / steps)
        p = (int(math.floor(x)), int(math.floor(y)))
        if not path or path[-1] != p:
            path.append(p)
    clean = []
    for p in path:
        if len(clean) >= 2:
            a, b = clean[-2], clean[-1]
            if abs(a[0] - p[0]) == 1 and abs(a[1] - p[1]) == 1 and (b[0] == a[0] or b[1] == a[1]):
                clean.pop()
        clean.append(p)
    n = len(clean)
    for i, p in enumerate(clean):
        t = i / max(1, n - 1)
        for lim, c in colors:
            if t <= lim:
                px[p] = c
                break


def icon_primary():
    """ЛКМ: шар сжатого воздуха летит вверх-вправо, за ним хвост кометы."""
    px = {}
    cx, cy, r = 15.5, 7.5, 5.0
    # хвост: капля между двумя кривыми, у основания шириной с шар
    left = [(10.6, 6.6), (7.8, 11.0), (9.8, 16.5), (6.0, 23.5)]
    right = [(17.0, 12.6), (11.2, 15.0), (11.6, 19.0), (6.0, 23.5)]
    steps = 120
    for i in range(steps + 1):
        t = i / steps
        a, b = _bez(left, t), _bez(right, t)
        for j in range(41):
            s = j / 40
            x, y = a[0] + (b[0] - a[0]) * s, a[1] + (b[1] - a[1]) * s
            k = t + 0.35 * abs(s - 0.5)
            px[(int(x), int(y))] = ICON_LIGHT if k < 0.32 else ICON_MID if k < 0.7 else ICON_DEEP
    _thin(px, [(11, 12), (9, 15), (10, 18), (7, 22)], [(0.45, ICON_WHITE), (1, ICON_LIGHT)])
    # отдельные струйки по бокам
    _thin(px, [(5, 8), (1, 12), (6, 16), (2, 21)], [(0.5, ICON_LIGHT), (1, ICON_MID)])
    _thin(px, [(18, 15), (21, 17), (17, 21)], [(0.6, ICON_LIGHT), (1, ICON_MID)])
    # шар, отделённый от хвоста тёмным кольцом
    ring = []
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(dx, dy)
            if d <= r:
                light = dx + dy
                if d > r - 1.1 and light > 1.5:
                    c = ICON_MID
                elif abs(d - 3.1) < 0.55 and dx > 0.3 and dy > 0.3:
                    c = ICON_WHITE  # внутренняя дуга-завиток
                else:
                    c = ICON_LIGHT
                px[(x, y)] = c
            elif d <= r + 1.0:
                ring.append((x, y))
    for p in ((13, 5), (13, 4), (14, 4)):
        px[p] = ICON_WHITE
    return px, ring


def _arc(px, ox, oy, radius, a0, a1, w0, wm, colors):
    """Дуга окружности вокруг (ox, oy) от угла a0 до a1 (градусы), толще в середине."""
    n = 8
    pts = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        pts.append((ox + math.cos(a) * radius, oy + math.sin(a) * radius))
    for i in range(n):
        wa = w0 + (wm - w0) * math.sin(math.pi * i / n)
        wb = w0 + (wm - w0) * math.sin(math.pi * (i + 1) / n)
        _stroke(px, [pts[i], pts[i + 1]], wa, wb, colors, steps=30)


def icon_wave():
    """ПКМ: фронт волны расходится из угла, порывы толкают его наружу."""
    px = {}
    _arc(px, 2.0, 22.5, 20.0, -86, -4, 1.0, 3.4, [(1, ICON_WHITE)])
    _arc(px, 2.0, 22.5, 14.5, -82, -8, 1.0, 2.2, [(1, ICON_LIGHT)])
    # порывы, толкающие фронт (ровные штрихи под 45°)
    for (x0, y0, n, c) in ((2, 15, 4, ICON_MID), (4, 20, 5, ICON_LIGHT)):
        for i in range(n):
            px[(x0 + i, y0 - i)] = c
            px[(x0 + i + 1, y0 - i)] = c
    return px, ()


def icon_flight():
    """Shift: рывок — стрела из воздушных потоков с линиями скорости."""
    px = {}
    poly = [(2, 7), (14, 10), (15.5, 8), (23, 12), (15.5, 16), (14, 14), (2, 17), (7.5, 12)]

    def inside(x, y):
        c = False
        for (ax, ay), (bx, by) in zip(poly, poly[1:] + poly[:1]):
            if (ay > y) != (by > y) and x < ax + (y - ay) * (bx - ax) / (by - ay):
                c = not c
        return c

    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            if inside(x + 0.5, y + 0.5):
                fx = x + 0.5
                px[(x, y)] = ICON_WHITE if fx > 17 else ICON_LIGHT if fx > 10 else ICON_MID
    # поток вдоль стрелы
    _thin(px, [(6, 12), (21, 12)], [(0.35, ICON_DEEP), (0.6, ICON_LIGHT), (1, ICON_WHITE)])
    # линии скорости
    _thin(px, [(5, 3), (15, 4)], [(0.3, ICON_MID), (1, ICON_LIGHT)])
    _thin(px, [(2, 21), (13, 20)], [(0.3, ICON_MID), (1, ICON_LIGHT)])
    _thin(px, [(17, 3), (21, 7)], [(1, ICON_MID)])
    _thin(px, [(17, 21), (21, 17)], [(1, ICON_MID)])
    return px, ()


def icon_compression():
    """R: враг в кольце сжатого ветра, четыре стрелки давят его к центру."""
    px = {}
    enemy = [(52, 34, 70), (86, 58, 108), (128, 96, 150)]
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            fx, fy = x + 0.5 - 12.0, y + 0.5 - 12.0
            d = math.hypot(fx, fy)
            if d <= 3.6:
                px[(x, y)] = enemy[2] if fx + fy < -2.5 else enemy[1] if fx + fy < 1.5 else enemy[0]
            elif 5.0 <= d <= 7.2:
                # Кольцо — виток спирали: светлее там, где ветер ближе к нам.
                a = math.atan2(fy, fx)
                band = (a / math.tau * 3.0 + (d - 5.0) / 2.2 * 0.5) % 1.0
                px[(x, y)] = ICON_WHITE if band < 0.35 else ICON_LIGHT if band < 0.7 else ICON_MID
    # Глаза врага: он сжат и щурится.
    for p in ((10, 11), (13, 11)):
        px[p] = (230, 220, 240)
    # Стрелки с четырёх углов к центру: остриё у кольца, древко из угла.
    for sx, sy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        # Остриё: по диагонали в 6 клетках от центра (12, 12) в сторону угла.
        tx = 12 + (-sx) * 6 - (1 if sx > 0 else 0)
        ty = 12 + (-sy) * 6 - (1 if sy > 0 else 0)
        for i in range(6):
            px[(tx - sx * i, ty - sy * i)] = ICON_LIGHT if i < 3 else ICON_MID
        for i in range(1, 4):
            px[(tx - sx * i, ty)] = ICON_WHITE
            px[(tx, ty - sy * i)] = ICON_WHITE
    return px, ()


# Иконки Пожирателя душ: в духе иконок Вихря — крупные силуэты, раскалённая ось,
# тёплая обводка; огонь, у Исхода — души.
FIRE = [(130, 32, 26), (206, 72, 30), (248, 136, 44), (255, 204, 96), (255, 244, 204)]
SOUL = [(46, 6, 18), (104, 12, 28), (176, 22, 36), (232, 58, 46), (255, 128, 96), (255, 226, 206)]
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


def icon_brand():
    """ПКМ: печать на земле, из неё бьёт столб пламени."""
    px = {}

    def ring(front):
        for y in range(ICON_SIZE):
            for x in range(ICON_SIZE):
                d = math.hypot((x + 0.5 - 12.0) / 11.0, (y + 0.5 - 18.5) / 4.6)
                if 0.8 <= d <= 1.06 and ((y + 0.5 >= 18.5) == front):
                    px[(x, y)] = FIRE[3] if front and d < 0.93 else FIRE[2] if d < 0.93 else FIRE[1]

    ring(False)
    # Руны на кольце.
    for a in range(0, 360, 60):
        t = math.radians(a + 30)
        x, y = round(12.0 + 8.0 * math.cos(t) - 0.5), round(18.5 + 3.4 * math.sin(t) - 0.5)
        px[(x, y)] = FIRE[3]

    def tongue(t, q):
        heat = (1.0 - q) * 0.85 + (1.0 - t) * 0.45
        return FIRE[4] if heat > 1.05 else FIRE[3] if heat > 0.75 else FIRE[2] if heat > 0.42 else FIRE[1]

    _blade(px, [(8.5, 19.5), (6.0, 13.0), (8.0, 8.0), (6.0, 4.0)], 4.0, tongue, profile=0.35)
    _blade(px, [(15.5, 19.5), (18.5, 14.0), (16.5, 9.0), (18.5, 5.5)], 4.0, tongue, profile=0.35)
    _blade(px, [(12.0, 21.0), (14.5, 12.0), (10.0, 6.0), (12.5, -0.5)], 6.5, tongue, profile=0.35)
    ring(True)
    return px, ()


def icon_dash():
    """Shift: две огненные стрелки рывка, за ними тянется пепел."""
    px = {}
    for x0, colors in ((5.0, (FIRE[1], FIRE[2], FIRE[2])), (12.0, (FIRE[2], FIRE[3], FIRE[4]))):
        for a, b in (((x0, 3.5), (x0 + 7.5, 12.0)), ((x0 + 7.5, 12.0), (x0, 20.5))):
            _stroke(px, [a, b], 4.0, 4.0, [(1, colors[1])], steps=40)
        _thin(px, [(x0 + 0.5, 4.5), (x0 + 6.8, 12.0)], [(1, colors[2])])
        _thin(px, [(x0 + 6.8, 12.0), (x0 + 0.5, 19.5)], [(1, colors[2])])
    # Хвост: искры и пепел позади.
    for y, x1 in ((7, 3), (12, 5), (17, 3)):
        for x in range(0, x1):
            px[(x, y)] = FIRE[0] if x < x1 - 2 else FIRE[1]
    _embers(px, [(3, 4, 1), (1, 9, 0), (4, 15, 2), (2, 21, 1), (6, 22, 0)])
    return px, ()


def icon_exodus():
    """R: души разом вылетают из груди копьями во все стороны."""
    px = {}

    def spear(t, q):
        if t > 0.6:
            return SOUL[5] if q < 0.45 else SOUL[4]
        return SOUL[4] if t > 0.35 and q < 0.5 else SOUL[3] if t > 0.2 else SOUL[2]

    for k in range(8):
        a = math.radians(-90 + 45 * k)
        reach, width = (12.0, 4.4) if k % 2 == 0 else (9.4, 3.4)
        ox, oy = math.cos(a), math.sin(a)
        _blade(px, [(12.0 + ox * 3.4, 12.0 + oy * 3.4), (12.0 + ox * reach, 12.0 + oy * reach)],
               width, spear, profile=0.8, peak=0.72)
    for y in range(9, 16):
        for x in range(9, 16):
            d = math.hypot(x + 0.5 - 12.0, y + 0.5 - 12.0)
            if d < 2.0:
                px[(x, y)] = SOUL[5]
    return px, ()


def icon_souls():
    """Пассивка Пожирателя: багровое пламя души — круглое снизу, кончик изгибается,
    сердце раскалено; рядом кружат искры других душ."""
    px = {}
    base_x, base_y, radius, tip_y = 11.5, 16.0, 6.2, 1.5
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            fx, fy = x + 0.5, y + 0.5
            if fy >= base_y:
                inside = math.hypot(fx - base_x, (fy - base_y) * 1.05) <= radius
                axis = base_x
            else:
                s = (base_y - fy) / (base_y - tip_y)  # 0 у основания, 1 на кончике
                axis = base_x + 3.2 * math.sin(s * math.pi * 0.85) - 1.2 * s
                inside = s <= 1.0 and abs(fx - axis) <= radius * (1.0 - s) ** 1.25
            if not inside:
                continue
            heat = math.hypot((fx - base_x) / 4.2, (fy - 17.5) / 5.5)
            px[(x, y)] = SOUL[5] if heat < 0.42 else SOUL[4] if heat < 0.75 else SOUL[3] if heat < 1.15 \
                else SOUL[2] if heat < 1.7 else SOUL[1]
    for sx, sy in ((2, 7), (20, 9), (19, 19)):
        for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            px[(sx + dx, sy + dy)] = SOUL[4] if (dx, dy) == (0, 0) else SOUL[3]
    return px, ()


def icon_weightless():
    """Пассивка Вихря, Невесомость: шар ветра мягко опускается на подушку из завитков
    воздуха; над ним — редкий след падения."""
    px = {}
    # Подушка: три завитка вплотную, средний выше и светлее.
    for cx, cy, r, c in ((6.0, 19.5, 3.6, ICON_MID), (18.0, 19.5, 3.6, ICON_MID), (12.0, 18.0, 4.2, ICON_LIGHT)):
        for y in range(ICON_SIZE):
            for x in range(ICON_SIZE):
                dx, dy = x + 0.5 - cx, y + 0.5 - cy
                d = math.hypot(dx, dy)
                if d <= r and dy > -r * 0.55:
                    px[(x, y)] = ICON_DEEP if dy > r * 0.45 else c
    _thin(px, [(3, 21), (7, 18), (11, 21)], [(0.5, ICON_LIGHT), (1, ICON_WHITE)])
    _thin(px, [(13, 21), (17, 18), (21, 21)], [(0.5, ICON_LIGHT), (1, ICON_WHITE)])
    # След падения: пунктир сверху к шару.
    for y in (1, 2, 4, 5):
        px[(12, y)] = ICON_MID
        px[(11, y)] = ICON_DEEP
    # Шар, отделённый тёмным кольцом.
    cx, cy, r = 12.0, 10.5, 4.0
    ring = []
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(dx, dy)
            if d <= r:
                if d > r - 1.1 and dx + dy > 1.5:
                    c = ICON_MID
                elif abs(d - 2.4) < 0.55 and dx < -0.3 and dy < -0.3:
                    c = ICON_WHITE  # завиток внутри шара
                else:
                    c = ICON_LIGHT
                px[(x, y)] = c
            elif d <= r + 1.0:
                ring.append((x, y))
    return px, ring



# Земля: камень, охра и мох, согласованные со шрифтом стихии.
EARTH_OUTLINE = (34, 24, 20)
BG_EARTH = [(16, 17, 12), (31, 35, 21), (49, 56, 30), (72, 80, 41), (101, 108, 55), (142, 145, 78)]
STONE = (160, 142, 116)
LIGHT_STONE = (214, 200, 170)
DARK_STONE = (92, 80, 70)
WOOD = (110, 75, 45)
MOSS = (88, 140, 60)


def _earth_poly(px, points, color):
    mask = Image.new("1", (ICON_SIZE, ICON_SIZE))
    ImageDraw.Draw(mask).polygon(points, fill=1)
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            if mask.getpixel((x, y)):
                px[(x, y)] = color


HAMMER_ICON = [
    "........................",
    "..l.....SSSS..DDDD....l.",
    "..l.....SLSS..DSDD....l.",
    ".l......WwWW..WwWW.....l",
    ".l......SLSS..DSDD.....l",
    ".......SLLSSS.DSSDDD....",
    ".....SLLLLLLL#SSSSSDD...",
    "....SLL#######g######D..",
    "....LLSSSSSSS#SSDDDDDD..",
    "....LSSSSSSSSGSDDDDDDD..",
    "....LSSSSSSSSgSDDDDDDD..",
    "....SSSSSSSSSGDDDDDDDD..",
    "....SS#SS#SSS#DD#DD#DD..",
    "....SS#SS#SSS#DD#DD#DD..",
    "....SS#SS#SS##DD#DD#DD..",
    ".....S.SS.SS..DD.DD.D...",
    "........................",
    "..L...................L.",
    ".L....L.....L.....L....L",
    "........................",
    "...cccccccc....cccccc...",
    "........................",
    "........................",
    "........................",
]
HAMMER_COLORS = {
    "L": LIGHT_STONE, "S": STONE, "D": (122, 106, 90), "W": WOOD, "w": (190, 145, 87),
    "G": (170, 222, 92), "g": (236, 255, 170), "M": MOSS, "c": (122, 106, 90), "l": (190, 172, 142),
}


def icon_hammer():
    """ЛКМ Ваятеля: два каменных кулака, сцепленные бок о бок, бьют вниз костяшками;
    сверху — предплечья в корневых обмотках и след взмаха, большие пальцы сцеплены
    поверх, в шве между кулаками — свет воли; внизу — трещина в земле и осколки."""
    px, dark = {}, set()
    for y, row in enumerate(HAMMER_ICON):
        for x, ch in enumerate(row):
            if ch == "#":
                px[(x, y)] = STONE
                dark.add((x, y))
            elif ch in HAMMER_COLORS:
                px[(x, y)] = HAMMER_COLORS[ch]
    return px, dark


def icon_spikes():
    px = {}
    _stroke(px, [(2, 20), (11, 17), (21, 13)], 3, 3, [(1, DARK_STONE)], steps=40)
    for x, y, w, h in [(4, 19, 2, 4), (9, 17, 3, 7), (15, 15, 3, 10), (20, 13, 3, 12)]:
        _earth_poly(px, [(x-w, y), (x, y-h), (x+w, y)], STONE)
        _earth_poly(px, [(x, y-h), (x, y-1), (x-w+1, y-1)], LIGHT_STONE)
    for x, y in [(3, 22), (8, 20), (13, 19), (19, 16)]:
        px[(x, y)] = (190, 172, 142)
    return px, ()


def icon_roots():
    px = {}
    _stroke(px, [(3, 21), (10, 18), (17, 21), (21, 19)], 3, 2, [(1, DARK_STONE)], steps=50)
    _stroke(px, [(7, 20), (2, 13), (5, 5), (12, 5), (20, 5), (20, 15), (13, 16), (10, 16), (9, 13)], 4, 2, [(1, WOOD)], steps=180)
    _thin(px, [(6, 17), (3, 10), (8, 5), (14, 6)], [(1, (190, 145, 87))])
    _stroke(px, [(16, 20), (18, 16), (21, 14), (22, 11)], 3, 1, [(1, (146, 104, 62))], steps=50)
    px[(5, 20)] = MOSS
    px[(18, 20)] = MOSS
    return px, ()


def icon_palisade():
    px = {}
    _earth_poly(px, [(2, 18), (4, 8), (9, 19)], DARK_STONE)
    _earth_poly(px, [(15, 19), (20, 7), (22, 18)], STONE)
    _earth_poly(px, [(5, 20), (8, 5), (12, 18)], STONE)
    _earth_poly(px, [(9, 20), (13, 1), (17, 20)], DARK_STONE)
    _earth_poly(px, [(10, 19), (13, 2), (13, 18)], LIGHT_STONE)
    _earth_poly(px, [(13, 2), (16, 19), (13, 18)], STONE)
    _earth_poly(px, [(3, 20), (6, 18), (9, 20), (12, 19), (15, 20), (19, 18), (22, 20), (20, 22), (4, 22)], (160, 142, 116))
    for pt in [(2, 16), (5, 15), (19, 15), (22, 17), (7, 22), (17, 22)]:
        px[pt] = LIGHT_STONE
    return px, ()


FAULT_ICON = [
    "........................",
    "........................",
    "........................",
    "...........L............",
    "..........LS......L.....",
    "..........LSD....LS.....",
    "....L....LLSD....LSD....",
    "...LS....LSSD...LLSD....",
    "...LSD...LSSD...LSSD....",
    "..LLSD..LLSSDD..LSSDD...",
    "..LSSD..LSSSDD.LLSSDD...",
    "EEEEEEEEEEEEEEEEEEEEEEEE",
    "EEEggEEEEEEEEEEEEEEEEEEE",
    "EEEE#gEEEEEEEEEEEEEEEEEE",
    "EEEEE#gGEEEEEEEEEgEEEEEE",
    "EEEEEEE#gEEEEEEEgG#EEEEE",
    "EEEEEEEEE#ggGEEgG#EEEEEE",
    "EEEEEEEEEEEE#gGg#EEEEEEE",
    "EEEEEEEEEEEEE##EEEEEEEEE",
    "EEEEEEEEEEEEEEEEEEEEEEEE",
    "eeeeeeeeeeeeeeeeeeeeeeee",
    "........................",
    "........................",
    "........................",
]
FAULT_COLORS = {
    "L": LIGHT_STONE, "S": STONE, "D": DARK_STONE, "E": (112, 96, 80), "e": (82, 70, 60),
    "G": (170, 222, 92), "g": (236, 255, 170),
}


def icon_fault():
    """Пассивка Ваятеля: светящаяся трещина в земле, вдоль неё вырываются шипы."""
    px, dark = {}, set()
    for y, row in enumerate(FAULT_ICON):
        for x, ch in enumerate(row):
            if ch == "#":
                px[(x, y)] = (112, 96, 80)
                dark.add((x, y))
            elif ch in FAULT_COLORS:
                px[(x, y)] = FAULT_COLORS[ch]
    for pt in ((1, 13), (22, 12), (8, 19), (20, 18)):
        dark.add(pt)
    return px, dark


# Лёд: кобальтовые грани и бело-фиолетовые блики Застывшего.
ICE_OUTLINE = (12, 16, 46)
BG_ICE = [(10, 12, 34), (19, 24, 66), (29, 40, 104), (42, 62, 153),
          (69, 101, 194), (123, 155, 229)]
ICE_DARK, ICE_SHADE, ICE_BLUE, ICE_LIGHT, ICE_GLINT = (
    (22, 32, 92), (30, 58, 150), (44, 96, 206), (96, 150, 236), (196, 214, 255))


def _ice_shard(px, heel, left, tip, right, ridge):
    """Клинок с освещённым ребром и двумя синими плоскостями."""
    _earth_poly(px, [heel, left, tip, right], ICE_SHADE)
    _earth_poly(px, [heel, left, tip, ridge], ICE_BLUE)
    _earth_poly(px, [left, tip, ridge], ICE_LIGHT)
    _thin(px, [(tip[0] + 0.2, tip[1] + 0.2), (ridge[0] + 0.2, ridge[1] + 0.2)],
          [(0.33, ICE_GLINT), (1, ICE_LIGHT)], steps=32)


def icon_chill():
    """Стужа: снежинка над глыбой с трещиной."""
    px, dark = {}, {}
    _earth_poly(px, [(3, 18), (7, 14), (16, 14), (21, 17), (18, 21), (7, 21)], ICE_SHADE)
    _earth_poly(px, [(3, 18), (7, 14), (16, 14), (21, 17), (9, 19)], ICE_BLUE)
    _earth_poly(px, [(3, 18), (7, 14), (11, 15), (8, 17)], ICE_LIGHT)
    _thin(dark, [(13, 14), (12, 16), (13, 17)], [(1, ICE_DARK)], steps=24)
    _thin(dark, [(13, 17), (10, 18), (9, 21)], [(1, ICE_DARK)], steps=24)
    _thin(dark, [(13, 17), (16, 18), (18, 17)], [(1, ICE_DARK)], steps=24)
    # Шесть лучей с развилками на концах.
    branching = (
        ((11, 2), (9, 3), (13, 3)), ((16, 5), (14, 4), (16, 7)),
        ((16, 10), (16, 8), (14, 11)), ((11, 13), (9, 11), (13, 11)),
        ((6, 10), (6, 8), (8, 11)), ((6, 5), (6, 7), (8, 4)),
    )
    for tip, a, b in branching:
        for start, end in (((11, 7), tip), (tip, a), (tip, b)):
            _thin(px, [start, end], [(1, ICE_LIGHT)], steps=28)
        px[tip] = ICE_GLINT
    px[(11, 7)] = (226, 232, 255)
    return px, dark


def _crescent(px, center, radius, start, end, thickness, colors, taper=True):
    """Ледяной серп: кольцевая дуга от угла start до end (градусы, по часовой от «вправо»),
    толще всего посередине; colors — от внешней кромки внутрь."""
    cx, cy = center
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            r = math.hypot(dx, dy)
            angle = math.degrees(math.atan2(dy, dx)) % 360
            span = (end - start) % 360
            u = ((angle - start) % 360) / span if span else 0
            if u > 1:
                continue
            thick = thickness * (math.sin(math.pi * u) ** 0.6 if taper else 0.4 + 0.6 * u)
            if radius - thick <= r <= radius:
                share = (radius - r) / max(thick, 0.01)
                px[(x, y)] = colors[min(int(share * len(colors)), len(colors) - 1)]


def icon_slash():
    """Удар клинком: ледяной серп наискось, на его конце — клинок."""
    px = {}
    _crescent(px, (4.0, 20.0), 18.0, 275, 15, 5.0, [ICE_GLINT, ICE_LIGHT, ICE_LIGHT, ICE_BLUE])
    _ice_shard(px, (15, 9), (18, 5), (23, 1), (19, 8), (19, 6))
    for pt, color in (((2, 4), ICE_LIGHT), ((22, 17), ICE_LIGHT), ((20, 21), ICE_BLUE)):
        px[pt] = color
    return px, ()


def icon_spin():
    """Круговой разрез: серп кольцом вокруг ядра-кристалла, по краю — два клинка."""
    px = {}
    _crescent(px, (12.0, 12.0), 11.5, 200, 170, 4.5, [ICE_GLINT, ICE_LIGHT, ICE_BLUE], taper=False)
    _ice_shard(px, (12, 16), (10, 11), (12, 6), (14, 11), (12, 11))
    _ice_shard(px, (3, 5), (5, 3), (9, 1), (6, 6), (6, 4))
    _ice_shard(px, (21, 19), (19, 21), (15, 23), (18, 18), (18, 20))
    return px, ()


def icon_slide():
    """Скольжение: клинок-элементаль несётся вправо, позади из земли встают кристаллы."""
    px = {}
    for row, (x0, x1) in ((7, (1, 9)), (10, (0, 11)), (13, (2, 9))):
        _thin(px, [(x0, row), (x1, row)], [(0.5, ICE_SHADE), (1, ICE_BLUE)], steps=24)
    _ice_shard(px, (11, 10), (14, 5), (23, 9), (14, 14), (15, 8))
    for x, h in ((2, 5), (6, 7), (10, 6), (14, 8), (18, 5)):
        _ice_shard(px, (x, 22), (x - 1, 22 - h // 2), (x + 1, 22 - h), (x + 3, 22 - h // 2), (x + 1, 21 - h // 2))
    px[(20, 8)] = ICE_GLINT
    return px, ()


def icon_tomb():
    """Ледяная гробница: три луча стужи веером от острия, на их пути — враг, вмёрзший в глыбу."""
    px, dark = {}, {}
    for angle, length in ((-78, 13), (-45, 11), (-12, 13)):
        rad = math.radians(angle)
        end = (3 + length * math.cos(rad), 20 + length * math.sin(rad))
        _stroke(px, [(3, 20), end], 0.6, 2.2, [(0.5, ICE_BLUE), (1, ICE_LIGHT)], steps=60)
    _earth_poly(px, [(12, 5), (20, 4), (22, 14), (14, 16)], ICE_SHADE)
    _earth_poly(px, [(12, 5), (20, 4), (21, 9), (13, 10)], ICE_LIGHT)
    _earth_poly(px, [(13, 10), (21, 9), (22, 14), (14, 16)], ICE_BLUE)
    _earth_poly(dark, [(15, 8), (18, 7), (19, 13), (16, 14)], ICE_DARK)
    px[(16, 9)] = ICE_GLINT
    px[(18, 9)] = ICE_GLINT
    px[(13, 6)] = ICE_GLINT
    _ice_shard(px, (1, 22), (2, 18), (6, 15), (5, 20), (3, 19))
    return px, dark


def make_ability_icons(earth_only=False, ice_only=False):
    # (имя, рисунок, обводка, фон, откуда светит фон)
    for seed, (name, draw, outline, bg, center) in enumerate((
            ("primary", icon_primary, ICON_OUTLINE, BG_AIR, (15.0, 8.0)),
            ("wave", icon_wave, ICON_OUTLINE, BG_AIR, (8.0, 16.0)),
            ("flight", icon_flight, ICON_OUTLINE, BG_AIR, (16.0, 12.0)),
            ("compression", icon_compression, ICON_OUTLINE, BG_AIR, (12.0, 12.0)),
            ("swipe", icon_swipe, DEVOURER_OUTLINE, BG_EMBER, (12.0, 12.0)),
            ("brand", icon_brand, DEVOURER_OUTLINE, BG_EMBER, (12.0, 17.0)),
            ("dash", icon_dash, DEVOURER_OUTLINE, BG_EMBER, (16.0, 12.0)),
            ("exodus", icon_exodus, DEVOURER_OUTLINE, BG_SOUL, (12.0, 12.0)),
            ("souls", icon_souls, DEVOURER_OUTLINE, BG_SOUL, (11.5, 16.0)),
            # Новые иконки — в конец: номер в списке задаёт искры фона остальных.
            ("weightless", icon_weightless, ICON_OUTLINE, BG_AIR, (12.0, 9.0)),
            ("hammer", icon_hammer, EARTH_OUTLINE, BG_EARTH, (12.0, 12.0)),
            ("spikes", icon_spikes, EARTH_OUTLINE, BG_EARTH, (12.0, 15.0)),
            ("roots", icon_roots, EARTH_OUTLINE, BG_EARTH, (12.0, 13.0)),
            ("palisade", icon_palisade, EARTH_OUTLINE, BG_EARTH, (12.0, 14.0)),
            ("fault", icon_fault, EARTH_OUTLINE, BG_EARTH, (12.0, 15.0)),
            ("chill", icon_chill, ICE_OUTLINE, BG_ICE, (11.0, 10.0)),
            ("slash", icon_slash, ICE_OUTLINE, BG_ICE, (12.0, 12.0)),
            ("spin", icon_spin, ICE_OUTLINE, BG_ICE, (12.0, 12.0)),
            ("slide", icon_slide, ICE_OUTLINE, BG_ICE, (16.0, 12.0)),
            ("tomb", icon_tomb, ICE_OUTLINE, BG_ICE, (10.0, 14.0)))):
        if earth_only and name not in {"hammer", "spikes", "roots", "palisade", "fault"}:
            continue
        if ice_only and name not in {"chill", "slash", "spin", "slide", "tomb"}:
            continue
        pixels, dark = draw()
        _icon_tile(pixels, name, dark, outline, bg, center, seed)
    print("ability icons saved")



# --- Иконки мутаций тела и правил ----------------------------------------------
# Мутации способностей показывают иконку своей способности; у мутаций тела и правил —
# свои рисунки на таких же плитках. Тело — на лиловом фоне плоти, правила — на
# сланцевом: так слой виден сразу, и обе не спутать с иконками способностей.
BG_BODY = [(14, 8, 18), (30, 14, 34), (50, 22, 54), (76, 34, 78), (108, 52, 104), (150, 80, 136)]
BG_RULE = [(8, 10, 14), (18, 20, 30), (30, 32, 48), (46, 48, 70), (68, 70, 98), (100, 100, 134)]
MUT_OUTLINE = (24, 10, 26)
FLESH = [(110, 44, 58), (170, 78, 86), (222, 128, 120), (246, 184, 164), (255, 232, 218)]
BLOOD = [(74, 8, 22), (134, 16, 32), (196, 32, 44), (242, 92, 82), (255, 184, 170)]
LEAF = [(34, 74, 34), (62, 118, 46), (104, 166, 62), (166, 214, 98), (220, 246, 160)]
VIOLET = [(70, 40, 120), (118, 76, 180), (170, 128, 230), (214, 190, 255), (246, 238, 255)]
BONE = [(120, 108, 96), (182, 170, 150), (230, 222, 204), (255, 250, 236)]
CLAY = [(66, 36, 34), (112, 64, 52), (164, 104, 78), (210, 152, 112), (240, 200, 160)]


def _fill(px, inside, paint):
    """Каждая клетка, у которой inside(x, y) (центр клетки), красится в paint(x, y)."""
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            fx, fy = x + 0.5, y + 0.5
            if inside(fx, fy):
                c = paint(fx, fy)
                if c is not None:
                    px[(x, y)] = c


def _shade(colors, level):
    """level 0..1 — от тёмного к светлому цвету палитры."""
    return colors[min(max(int(level * len(colors)), 0), len(colors) - 1)]


def _heart(fx, fy, cx, cy, size):
    """Внутри ли сердце с центром (cx, cy) и полушириной size."""
    x = (fx - cx) / size
    y = (cy - fy) / size + 0.15
    return (x * x + y * y - 1.0) ** 3 - x * x * y ** 3 <= 0.0


def _along(px, pts, half, paint, steps=160):
    """Полоса вдоль кривой Безье полушириной half(t); paint(t, s) — s от -1 (слева
    по ходу) до 1 (справа)."""
    samples = [_bez(pts, i / steps) for i in range(steps + 1)]
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            fx, fy = x + 0.5, y + 0.5
            best = None
            for i, (sx, sy) in enumerate(samples):
                d = math.hypot(fx - sx, fy - sy)
                if best is None or d < best[0]:
                    best = (d, i)
            d, i = best
            t = i / steps
            r = half(t)
            if r <= 0.0 or d > r:
                continue
            a = samples[max(i - 1, 0)]
            b = samples[min(i + 1, steps)]
            side = (b[0] - a[0]) * (fy - a[1]) - (b[1] - a[1]) * (fx - a[0])
            c = paint(t, math.copysign(d / r, side))
            if c is not None:
                px[(x, y)] = c


def mut_light_body():
    """Лёгкое тело: перо наискось, опахало светлее с одной стороны, с парой расщепов."""
    px = {}
    pts = [(4.0, 22.0), (9.0, 13.0), (20.5, 2.0)]
    warm = [(150, 140, 150), (204, 198, 206), (238, 234, 240), (255, 255, 255)]

    def vane(t, s):
        if t < 0.2:
            return None
        # Расщепы опахала: узкие щели поперёк.
        if (s > 0 and 0.52 < t < 0.56) or (s < 0 and 0.38 < t < 0.42):
            return None
        return _shade(warm, 0.75 + 0.25 * (1 - abs(s))) if s < 0 else _shade(warm, 0.3 + 0.3 * (1 - abs(s)))

    _along(px, pts, lambda t: 0.0 if t < 0.2 else 5.0 * math.sin(math.pi * min((t - 0.2) / 0.8, 1.0)) ** 0.6 + 0.3,
           vane)
    _thin(px, [(3, 23), (8.5, 13.5), (20, 2.5)], [(0.25, warm[1]), (1, warm[3])])
    return px, ()


def mut_stone_skin():
    """Каменная кожа: щит из каменных пластин, швы между ними — тёмные."""
    px, dark = {}, set()
    seeds = [(8, 6), (16, 6), (5, 12), (12, 11), (19, 12), (9, 17), (15, 17)]
    shield = [(3.5, 2.5), (20.5, 2.5), (20.5, 12.0), (12.0, 22.5), (3.5, 12.0)]
    mask = {}
    _earth_poly(mask, shield, 1)
    for (x, y) in mask:
        fx, fy = x + 0.5, y + 0.5
        d = sorted((math.hypot(fx - sx, fy - sy), i) for i, (sx, sy) in enumerate(seeds))
        if d[1][0] - d[0][0] < 1.0:
            px[(x, y)] = STONE
            dark.add((x, y))
            continue
        sx, sy = seeds[d[0][1]]
        light = ((sx - fx) + (sy - fy)) / 6.0
        px[(x, y)] = LIGHT_STONE if light > 0.35 else STONE if light > -0.45 else DARK_STONE
    return px, dark


def mut_fury():
    """Ярость: налитый кровью глаз с вертикальным зрачком под сдвинутой бровью."""
    px = {}
    sclera = [(150, 110, 110), (210, 180, 174), (240, 226, 216)]

    def eye(fx, fy):
        x = (fx - 12.0) / 10.5
        return abs(fy - 13.5) <= 6.2 * max(1.0 - x * x, 0.0) ** 0.9

    _fill(px, eye, lambda fx, fy: _shade(sclera, 0.95 - abs(fy - 12.5) / 7.0))
    # Прожилки к радужке.
    for pts in (((2.5, 13.0), (6.0, 12.0), (8.0, 14.0)), ((21.0, 13.5), (18.0, 15.5), (16.5, 13.0)),
                ((5.0, 16.0), (7.0, 16.5))):
        _thin(px, list(pts), [(1, BLOOD[2])], steps=40)
    _fill(px, lambda fx, fy: math.hypot(fx - 12.0, fy - 13.5) <= 4.6,
          lambda fx, fy: _shade([BLOOD[1], BLOOD[2], BLOOD[3], (255, 170, 90)],
                                1.0 - math.hypot(fx - 12.0, fy - 14.5) / 4.6))
    _fill(px, lambda fx, fy: abs(fx - 12.0) <= 0.9 - abs(fy - 13.5) * 0.08 and abs(fy - 13.5) <= 3.6,
          lambda fx, fy: (30, 6, 14))
    px[(10, 11)] = (255, 240, 220)
    # Бровь: тяжёлый клин, вниз к переносице.
    _stroke(px, [(2.0, 3.5), (12.0, 5.0), (21.0, 8.0)], 3.4, 1.6, [(1, BLOOD[1])], steps=60)
    _thin(px, [(2, 3), (12, 4), (20, 7)], [(1, BLOOD[2])])
    return px, ()


def mut_swelling():
    """Разбухание: налитое сердце, вокруг — дуги, будто оно раздаётся вширь."""
    px = {}
    pink = [(120, 22, 44), (186, 44, 66), (232, 88, 98), (255, 150, 150), (255, 224, 220)]
    _fill(px, lambda fx, fy: _heart(fx, fy, 12.0, 12.5, 8.6),
          lambda fx, fy: _shade(pink, 0.95 - math.hypot(fx - 8.0, fy - 8.0) / 13.0))
    for x, y in ((7, 6), (8, 6), (6, 7)):
        px[(x, y)] = pink[4]
    # Дуги роста по углам.
    for a0 in (200, 290):
        rad = [math.radians(a0 + i * 12) for i in range(5)]
        for i in range(4):
            a, b = rad[i], rad[i + 1]
            _thin(px, [(12 + 11.3 * math.cos(a), 12.5 + 11.3 * math.sin(a)),
                       (12 + 11.3 * math.cos(b), 12.5 + 11.3 * math.sin(b))], [(1, pink[3])], steps=12)
    return px, ()


def mut_short_breath():
    """Частое дыхание: два лёгких на трахее, бронхи ветвятся внутри, у трахеи — выдох."""
    px = {}
    lung = [(120, 30, 52), (178, 58, 76), (226, 104, 112), (250, 160, 160)]
    for cx, flip in ((7.0, -1), (17.0, 1)):
        def lobe(fx, fy, cx=cx, flip=flip):
            # Внутренний край прямой, вверху лёгкое сужается к верхушке.
            if (fx - 12.0) * flip < 1.6:
                return False
            x, y = (fx - cx) / 5.0, (fy - 14.0) / 8.4
            return x * x + y * y <= 1.0 and not (fy < 9.0 and (fx - 12.0) * flip < 1.6 + (9.0 - fy) * 0.9)

        _fill(px, lobe, lambda fx, fy, cx=cx: _shade(lung, 0.95 - math.hypot(fx - cx + 1.5, fy - 9.5) / 11.0))
    _stroke(px, [(12.0, 0.5), (12.0, 10.0)], 2.4, 2.4, [(1, BONE[2])], steps=20)
    for y in (2, 4, 6, 8):
        px[(11, y)] = BONE[1]
        px[(12, y)] = BONE[1]
    for flip in (-1, 1):
        _thin(px, [(12, 10), (12 + 3 * flip, 12), (12 + 5 * flip, 16)], [(1, BONE[2])], steps=30)
        _thin(px, [(12 + 3 * flip, 12), (12 + 3 * flip, 18)], [(1, BONE[1])], steps=20)
        _thin(px, [(12 + 4 * flip, 14), (12 + 7 * flip, 13)], [(1, BONE[1])], steps=20)
    return px, ()


def mut_hunger():
    """Голод: раскрытая пасть, клыки сверху и снизу, с клыка тянется слюна."""
    px = {}
    _stroke(px, [(1.5, 5.5), (12.0, 2.5), (22.5, 5.5)], 3.4, 3.4, [(1, BLOOD[2])], steps=60)
    _stroke(px, [(1.5, 18.5), (12.0, 21.5), (22.5, 18.5)], 3.4, 3.4, [(1, BLOOD[2])], steps=60)
    _thin(px, [(2, 4), (12, 1), (22, 4)], [(1, BLOOD[3])])
    teeth = [(4.0, 6.0, 1.6, 3.0), (8.5, 4.6, 2.0, 7.5), (12.0, 4.2, 1.6, 3.5), (15.5, 4.6, 2.0, 7.5),
             (20.0, 6.0, 1.6, 3.0)]
    for x, y, w, h in teeth:
        _earth_poly(px, [(x - w, y), (x + w, y), (x, y + h)], BONE[2])
        _earth_poly(px, [(x - w, y), (x, y), (x, y + h)], BONE[3])
    for x, y, w, h in ((5.5, 18.0, 1.6, 3.5), (10.0, 19.4, 1.8, 6.0), (14.0, 19.4, 1.8, 6.0), (18.5, 18.0, 1.6, 3.5)):
        _earth_poly(px, [(x - w, y), (x + w, y), (x, y - h)], BONE[1])
        _earth_poly(px, [(x - w, y), (x, y), (x, y - h)], BONE[2])
    for y in (12, 13):
        px[(8, y)] = (200, 214, 230)
    px[(8, 14)] = (240, 248, 255)
    return px, ()


def mut_overgrowth():
    """Нарост: из бугра плоти пробивается росток с двумя листьями."""
    px = {}
    _fill(px, lambda fx, fy: fy >= 16.0 and ((fx - 12.0) / 10.0) ** 2 + ((fy - 23.0) / 7.0) ** 2 <= 1.0,
          lambda fx, fy: _shade(FLESH, 0.85 - math.hypot(fx - 9.0, fy - 17.0) / 12.0))
    _stroke(px, [(12.0, 18.0), (11.0, 11.0), (14.0, 4.0)], 1.8, 1.4, [(1, LEAF[2])], steps=60)

    def leaf(t, s):
        return _shade(LEAF, 0.85 - 0.4 * t) if s < 0 else _shade(LEAF, 0.5 - 0.3 * t)

    _along(px, [(11.5, 12.0), (6.0, 7.5), (2.5, 8.5)], lambda t: 2.8 * math.sin(math.pi * t) ** 0.8, leaf)
    _along(px, [(12.8, 8.0), (17.0, 3.5), (21.5, 4.0)], lambda t: 2.4 * math.sin(math.pi * t) ** 0.8, leaf)
    _thin(px, [(10, 11), (6, 8), (3, 8)], [(1, LEAF[1])])
    _thin(px, [(13, 7), (17, 4), (21, 4)], [(1, LEAF[1])])
    for x, y in ((7, 18), (16, 19)):
        px[(x, y)] = FLESH[4]
    return px, ()


def mut_thick_blood():
    """Густая кровь: тяжёлая тёмная капля с бликом, под ней — вторая."""
    px = {}

    def drop(fx, fy, cx, cy, r, tip):
        if fy >= cy:
            return math.hypot(fx - cx, fy - cy) <= r
        s = (cy - fy) / (cy - tip)
        return s <= 1.0 and abs(fx - cx) <= r * math.sqrt(max(1.0 - s, 0.0)) * (1.0 - s * 0.35)

    _fill(px, lambda fx, fy: drop(fx, fy, 10.0, 14.0, 7.0, 1.5),
          lambda fx, fy: _shade(BLOOD, 0.85 - math.hypot(fx - 7.5, fy - 11.5) / 10.0))
    _fill(px, lambda fx, fy: drop(fx, fy, 20.0, 20.5, 2.2, 15.5),
          lambda fx, fy: _shade(BLOOD, 0.75 - math.hypot(fx - 19.0, fy - 19.5) / 4.0))
    for x, y in ((7, 10), (6, 11), (6, 12), (6, 13), (7, 9)):
        px[(x, y)] = BLOOD[4]
    return px, ()


def mut_restlessness():
    """Беспокойство: скрученная спираль ДНК — мутации приходят быстрее."""
    px = {}
    for y in range(2, 23):
        phase = (y - 2) / 21.0 * math.tau * 1.25
        a = 12.0 + 6.5 * math.sin(phase)
        b = 12.0 - 6.5 * math.sin(phase)
        front = math.cos(phase) > 0
        if y % 3 == 0:
            for x in range(int(min(a, b)) + 1, int(max(a, b))):
                px[(x, y)] = VIOLET[1]
        for pos, near in ((a, front), (b, not front)):
            c = VIOLET[4] if near else VIOLET[2]
            for x in (int(pos), int(pos) + (1 if near else 0)):
                px[(x, y)] = c
    return px, ()


def mut_hollow_vortex():
    """Полый вихрь: воронка из витков ветра, пустая внутри."""
    px = {}
    for i, (cy, rx, ry) in enumerate(((4.0, 10.0, 2.6), (8.5, 8.0, 2.2), (12.5, 6.2, 1.9), (16.2, 4.4, 1.6),
                                      (19.5, 2.8, 1.3))):
        cx = 12.0 + (i - 2) * 0.7

        def ring(fx, fy, cx=cx, cy=cy, rx=rx, ry=ry):
            d = math.hypot((fx - cx) / rx, (fy - cy) / ry)
            return 0.62 <= d <= 1.0 + 0.35 / ry

        _fill(px, ring, lambda fx, fy, cy=cy: ICON_WHITE if fy < cy - 0.4 else ICON_LIGHT if fy < cy + 0.6
              else ICON_MID)
    for p in ((13, 22), (14, 23)):
        px[p] = ICON_MID
    return px, ()


def mut_rooting():
    """Укоренение: столб-нога вросла в землю, корни расходятся вглубь."""
    px = {}
    _earth_poly(px, [(0, 14), (24, 14), (24, 24), (0, 24)], (58, 44, 34))
    _thin(px, [(0, 14), (23, 14)], [(1, MOSS)])
    for pts in (((11.5, 14.0), (7.0, 17.0), (2.0, 22.0)), ((12.5, 14.0), (17.0, 17.5), (22.0, 21.0)),
                ((12.0, 14.0), (11.0, 19.0), (12.5, 23.5)), ((10.0, 15.0), (5.0, 16.0), (1.0, 17.0)),
                ((14.0, 15.0), (19.0, 15.5), (23.0, 16.5))):
        _stroke(px, list(pts), 2.2, 0.8, [(0.5, WOOD), (1, (146, 104, 62))], steps=50)
    _earth_poly(px, [(8.5, 2.0), (15.5, 2.0), (16.5, 14.5), (7.5, 14.5)], WOOD)
    _earth_poly(px, [(8.5, 2.0), (11.0, 2.0), (10.5, 14.5), (7.5, 14.5)], (190, 145, 87))
    for y in (5, 9, 12):
        px[(13, y)] = (80, 54, 34)
        px[(14, y - 1)] = (80, 54, 34)
    return px, ()


def mut_storm_core():
    """Штормовое ядро: шар бури, сквозь него бьёт молния, по краю — искры."""
    px = {}
    _fill(px, lambda fx, fy: math.hypot(fx - 12.0, fy - 12.0) <= 7.5,
          lambda fx, fy: _shade([ICON_DEEP, ICON_MID, ICON_LIGHT], 0.9 - math.hypot(fx - 10.0, fy - 10.0) / 9.0))
    bolt = [(14.0, 0.5), (8.5, 11.5), (13.0, 11.0), (9.0, 23.5), (17.0, 9.5), (12.5, 10.0), (17.0, 0.5)]
    _earth_poly(px, bolt, (255, 236, 140))
    _thin(px, [(14, 2), (10, 10)], [(1, (255, 255, 230))])
    for x, y in ((3, 5), (21, 6), (2, 18), (21, 19)):
        px[(x, y)] = (255, 236, 140)
    return px, ()


def mut_last_breath():
    """Последний вздох: почти пустое сердце, на донышке — раскалённый остаток."""
    px = {}

    def band(fx, fy):
        return _heart(fx, fy, 12.0, 12.5, 9.0) and not _heart(fx, fy, 12.0, 12.6, 7.2)

    _fill(px, band, lambda fx, fy: BLOOD[1] if fx > 12.5 else BLOOD[2])
    _fill(px, lambda fx, fy: fy >= 16.0 and _heart(fx, fy, 12.0, 12.6, 7.2),
          lambda fx, fy: (255, 210, 120) if fy < 17.0 else BLOOD[3])
    # Трещина сверху вниз.
    for x, y in ((12, 4), (11, 5), (12, 6), (13, 7)):
        px.pop((x, y), None)
    for x, y, c in ((9, 13, (255, 160, 90)), (14, 11, BLOOD[3]), (12, 9, (255, 210, 120))):
        px[(x, y)] = c
    return px, [(x, y) for x, y in ((12, 4), (11, 5), (12, 6), (13, 7))]


def _soul(px, cx, base_y, radius, tip_y, heat_scale=1.0, bend=2.4):
    for y in range(ICON_SIZE):
        for x in range(ICON_SIZE):
            fx, fy = x + 0.5, y + 0.5
            if fy >= base_y:
                inside = math.hypot(fx - cx, fy - base_y) <= radius
            else:
                s = (base_y - fy) / (base_y - tip_y)
                axis = cx + bend * math.sin(s * math.pi * 0.85) - 1.0 * s
                inside = s <= 1.0 and abs(fx - axis) <= radius * (1.0 - s) ** 1.25
            if inside:
                heat = math.hypot((fx - cx) / radius, (fy - base_y - 1.0) / (radius * 1.3)) / heat_scale
                px[(x, y)] = SOUL[5] if heat < 0.4 else SOUL[4] if heat < 0.7 else SOUL[3] if heat < 1.0 \
                    else SOUL[2]


def mut_greed():
    """Алчность: одна душа разгорелась ярко, две рядом уже гаснут дымом."""
    px = {}
    _soul(px, 6.0, 18.0, 3.4, 10.0, 0.55, bend=1.4)
    _soul(px, 18.5, 18.0, 3.4, 11.0, 0.55, bend=-1.4)
    for x, y in ((5, 8), (6, 6), (5, 4), (19, 9), (18, 7), (19, 5)):
        px[(x, y)] = (96, 80, 96)
    _soul(px, 12.0, 15.0, 5.6, 1.0)
    return px, ()


def mut_fragile_vessel():
    """Хрупкий сосуд: глиняный кувшин в трещине, сквозь неё светит душа, две уже вылетели."""
    px, dark = {}, set()

    def jar(fx, fy):
        if 3.0 <= fy <= 5.0:
            return abs(fx - 12.0) <= 4.6
        if 5.0 < fy <= 9.0:
            return abs(fx - 12.0) <= 2.6 + max(0.0, fy - 7.5) * 1.2
        if 9.0 < fy <= 22.0:
            return abs(fx - 12.0) <= 7.2 * math.sin(math.pi * (fy - 6.5) / 17.0) ** 0.7
        return False

    _fill(px, jar, lambda fx, fy: CLAY[4] if fy <= 4.0 else CLAY[3] if fy <= 5.0
          else _shade(CLAY, 0.95 - math.hypot(fx - 9.0, fy - 12.0) / 10.0))
    _thin(px, [(8, 5), (16, 5)], [(1, CLAY[1])])
    crack = [(13, 8), (12, 11), (14, 13), (12, 15), (13, 18), (11, 20)]
    for i in range(len(crack) - 1):
        _thin(px, [crack[i], crack[i + 1]], [(1, SOUL[4])], steps=12)
    for x, y in ((14, 11), (11, 13), (13, 15), (12, 17)):
        if (x, y) in px:
            dark.add((x, y))
    for cx, cy in ((19, 4), (3, 8)):
        for dx, dy, c in ((0, 0, SOUL[5]), (1, 0, SOUL[4]), (0, 1, SOUL[3]), (1, 1, SOUL[3])):
            px[(cx + dx, cy + dy)] = c
    return px, dark


def mut_blood_price():
    """Кровавая цена: песочные часы, в которых сыплется кровь."""
    px = {}
    for y0 in (1.5, 20.0):
        _earth_poly(px, [(3.5, y0), (20.5, y0), (20.5, y0 + 2.5), (3.5, y0 + 2.5)], WOOD)
        _thin(px, [(4, int(y0)), (20, int(y0))], [(1, (190, 145, 87))])
    glass = (150, 160, 190)

    def bulb(fx, fy):
        if not 4.0 <= fy <= 20.0:
            return False
        half = 1.0 + 6.5 * (abs(fy - 12.0) / 8.0) ** 0.8
        return abs(fx - 12.0) <= half

    _fill(px, lambda fx, fy: bulb(fx, fy) and not bulb(fx - 1.0, fy) or bulb(fx, fy) and not bulb(fx + 1.0, fy),
          lambda fx, fy: glass)
    _fill(px, lambda fx, fy: bulb(fx, fy) and bulb(fx - 1.0, fy) and bulb(fx + 1.0, fy) and 6.5 <= fy <= 10.0,
          lambda fx, fy: BLOOD[3] if fy < 7.5 else BLOOD[2])
    _fill(px, lambda fx, fy: bulb(fx, fy) and bulb(fx - 1.0, fy) and bulb(fx + 1.0, fy)
          and fy >= 16.5 - max(0.0, 2.5 - abs(fx - 12.0)) * 0.8,
          lambda fx, fy: BLOOD[2] if fy < 18.0 else BLOOD[1])
    for y in range(11, 17):
        px[(11 + (y % 2 == 0), y)] = BLOOD[3]
    return px, ()


def mut_forsaken():
    """Отвергнутое: три карты — средняя светится, две крайние перечёркнуты и тускнеют."""
    px, dark = {}, set()

    def card(cx, cy, angle, hu, hv, colors, cross=False):
        a = math.radians(angle)
        ca, sa = math.cos(a), math.sin(a)

        def uv(fx, fy):
            return (fx - cx) * ca + (fy - cy) * sa, -(fx - cx) * sa + (fy - cy) * ca

        def inside(fx, fy):
            u, v = uv(fx, fy)
            return abs(u) <= hu and abs(v) <= hv

        def paint(fx, fy):
            u, v = uv(fx, fy)
            return colors[2] if abs(u) > hu - 1.0 or abs(v) > hv - 1.0 else colors[0] if u + v > 1.0 else colors[1]

        _fill(px, inside, paint)
        if cross:
            for y in range(ICON_SIZE):
                for x in range(ICON_SIZE):
                    u, v = uv(x + 0.5, y + 0.5)
                    if abs(u) <= hu - 1.5 and abs(v) <= hv - 1.5 and abs(abs(u) * hv / hu - abs(v)) < 0.8:
                        dark.add((x, y))

    grey = [(60, 60, 78), (80, 80, 102), (124, 124, 150)]
    card(4.6, 13.0, -14, 3.0, 5.0, grey, cross=True)
    card(19.4, 13.0, 14, 3.0, 5.0, grey, cross=True)
    back = set(px)
    card(12.0, 12.0, 0, 3.6, 6.0, [VIOLET[1], VIOLET[2], VIOLET[4]])
    front = {p for p in px if px[p] in (VIOLET[1], VIOLET[2], VIOLET[4])}
    # Тёмный шов вокруг средней карты отделяет её от крайних.
    seam = {(x + dx, y + dy) for x, y in front for dx, dy in EIGHT} - front
    dark = {p for p in dark if p not in front} | {p for p in seam if p in back}
    for x, y in ((12, 9), (11, 10), (12, 10), (13, 10), (12, 11), (12, 12), (11, 13), (13, 13)):
        px[(x, y)] = VIOLET[4]
    return px, dark


MUTATION_ICONS = (
    ("light_body", mut_light_body, BG_BODY, (12.0, 12.0)),
    ("stone_skin", mut_stone_skin, BG_BODY, (12.0, 11.0)),
    ("fury", mut_fury, BG_BODY, (12.0, 13.0)),
    ("swelling", mut_swelling, BG_BODY, (12.0, 12.0)),
    ("short_breath", mut_short_breath, BG_BODY, (12.0, 12.0)),
    ("hunger", mut_hunger, BG_BODY, (12.0, 12.0)),
    ("overgrowth", mut_overgrowth, BG_BODY, (12.0, 12.0)),
    ("thick_blood", mut_thick_blood, BG_BODY, (11.0, 13.0)),
    ("restlessness", mut_restlessness, BG_BODY, (12.0, 12.0)),
    ("hollow_vortex", mut_hollow_vortex, BG_RULE, (12.0, 10.0)),
    ("rooting", mut_rooting, BG_RULE, (12.0, 10.0)),
    ("storm_core", mut_storm_core, BG_RULE, (12.0, 12.0)),
    ("last_breath", mut_last_breath, BG_RULE, (12.0, 13.0)),
    ("greed", mut_greed, BG_RULE, (12.0, 13.0)),
    ("fragile_vessel", mut_fragile_vessel, BG_RULE, (12.0, 13.0)),
    ("blood_price", mut_blood_price, BG_RULE, (12.0, 12.0)),
    ("forsaken", mut_forsaken, BG_RULE, (12.0, 12.0)),
)


def make_mutation_icons(only=None):
    for seed, (name, draw, bg, center) in enumerate(MUTATION_ICONS):
        if only and name not in only:
            continue
        pixels, dark = draw()
        _icon_tile(pixels, name, dark, MUT_OUTLINE, bg, center, 100 + seed, prefix="mutation")
    print("mutation icons saved")


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["--earth-icons"]:
        make_ability_icons(earth_only=True)
    elif sys.argv[1:] == ["--ice-icons"]:
        make_ability_icons(ice_only=True)
    elif sys.argv[1:2] == ["--mutation-icons"]:
        make_mutation_icons(set(sys.argv[2:]))
    elif not sys.argv[1:]:
        make_font()
        make_ui()
        make_element_ui()
        make_ability_icons()
        make_mutation_icons()
    else:
        raise SystemExit("Usage: python3 tools/gen_ui.py [--earth-icons | --ice-icons | --mutation-icons [name...]]")
