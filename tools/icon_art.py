"""Иконки навыков второго поколения: крупный символ на тёмной плитке.

Рисунок задаётся векторно (многоугольники, эллипсы, кривые Безье с переменной толщиной)
в координатах арт-пикселей 0..24 и строится в SS раз крупнее; затем сводится к арт-пикселям:
материал клетки — большинство среди её подпикселей, тон — средний тон этого материала.
Тон уходит в лесенку палитры с шахматкой только на стыке двух ступеней.

Материалы: GLOW — светящийся рисунок (лесенка glyph), STONE — твёрдое (лесенка rock),
SEP — разделитель цветом обводки, BACK — тёмная деталь фона (лесенка bg, без обводки).
Поверх: объём (верх-лево рисунка светлее, низ-право темнее), тёмная обводка в пиксель,
ореол фона вокруг рисунка, виньетка, редкие искры, фаска плитки.

Используется tools/gen_ui.py (make_art_icons); палитры — там же.
"""
import math
from dataclasses import dataclass

import numpy as np
from PIL import Image, ImageDraw

N = 24
SS = 8
W = N * SS
BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

NONE, GLOW, STONE, SEP, BACK = 0, 1, 2, 3, 4

_YY, _XX = np.mgrid[0:W, 0:W]
AX = (_XX + 0.5) / SS
AY = (_YY + 0.5) / SS


@dataclass(frozen=True)
class Palette:
    outline: tuple
    bg: list      # от самого тёмного к самому светлому
    glyph: list
    rock: list


def fade(v0, v1):
    """Тон вдоль кривой: от v0 в начале к v1 в конце."""
    return lambda t: np.clip(v0 + (v1 - v0) * t, 0, 1)


def bez(pts, t):
    pts = [tuple(p) for p in pts]
    while len(pts) > 1:
        pts = [(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for a, b in zip(pts, pts[1:])]
    return pts[0]


def bez_dir(pts, t):
    a = bez(pts, max(0.0, t - 0.005))
    b = bez(pts, min(1.0, t + 0.005))
    d = math.hypot(b[0] - a[0], b[1] - a[1]) or 1.0
    return (b[0] - a[0]) / d, (b[1] - a[1]) / d


class Art:
    """Холст одной иконки. center — откуда светит фон; sparks — сколько искр на фоне."""

    def __init__(self, center=(12.0, 12.0), outline=True, sparks=0):
        self.mat = np.zeros((W, W), np.uint8)
        self.val = np.zeros((W, W), np.float32)
        self.center = center
        self.outline = outline
        self.sparks = sparks

    def paint(self, mask, value, mat=GLOW):
        v = value(AX, AY) if callable(value) else value
        self.mat[mask] = mat
        self.val[mask] = v[mask] if isinstance(v, np.ndarray) else v

    def poly(self, pts, value, mat=GLOW):
        img = Image.new("L", (W, W), 0)
        ImageDraw.Draw(img).polygon([(x * SS, y * SS) for x, y in pts], fill=255)
        self.paint(np.asarray(img) > 127, value, mat)

    def circle(self, cx, cy, r, value, mat=GLOW):
        self.ellipse(cx, cy, r, r, value, mat)

    def ellipse(self, cx, cy, rx, ry, value, mat=GLOW):
        self.paint(((AX - cx) / rx) ** 2 + ((AY - cy) / ry) ** 2 <= 1.0, value, mat)

    def crescent(self, c1, r1, c2, r2, value, mat=GLOW):
        """Серп: круг (c1, r1) без круга (c2, r2)."""
        self.paint((np.hypot(AX - c1[0], AY - c1[1]) <= r1) & (np.hypot(AX - c2[0], AY - c2[1]) > r2), value, mat)

    def trail(self, points, w0, w1, value, mat=GLOW):
        """Цепочка кругов по точкам с толщиной от w0 к w1; value — число или f(t)."""
        img = Image.new("L", (W, W), 0)
        tv = Image.new("F", (W, W), 0.0)
        d, dt = ImageDraw.Draw(img), ImageDraw.Draw(tv)
        n = len(points) - 1
        for i, (x, y) in enumerate(points):
            k = i / n
            r = ((w0 + (w1 - w0) * k) / 2.0) * SS
            box = (x * SS - r, y * SS - r, x * SS + r, y * SS + r)
            d.ellipse(box, fill=255)
            dt.ellipse(box, fill=float(k))
        mask = np.asarray(img) > 127
        if callable(value):
            vals = value(np.asarray(tv))
            self.mat[mask] = mat
            self.val[mask] = vals[mask]
        else:
            self.paint(mask, value, mat)

    def stroke(self, pts, w0, w1, value, mat=GLOW, steps=300):
        """Кривая Безье с толщиной от w0 к w1; value — число или f(t) вдоль кривой."""
        self.trail([bez(pts, i / steps) for i in range(steps + 1)], w0, w1, value, mat)

    def arc(self, cx, cy, rx, ry, a0, a1, w0, w1, value, mat=GLOW, rot=0.0, steps=300):
        """Дуга эллипса (углы в градусах, по часовой на экране), повёрнутого на rot."""
        cr, sr = math.cos(math.radians(rot)), math.sin(math.radians(rot))
        points = []
        for i in range(steps + 1):
            a = math.radians(a0 + (a1 - a0) * i / steps)
            ex, ey = math.cos(a) * rx, math.sin(a) * ry
            points.append((cx + ex * cr - ey * sr, cy + ex * sr + ey * cr))
        self.trail(points, w0, w1, value, mat)

    def ring(self, cx, cy, rx, ry, w, value, rot=0.0, mat=GLOW):
        """Замкнутый эллипс толщиной w."""
        self.arc(cx, cy, rx, ry, 0, 360, w, w, value, mat=mat, rot=rot)

    def rays(self, cx, cy, n, r0, r1, w0, w1, v=1.0, sy=1.0):
        """n лучей от r0 до r1 по кругу (первый — вверх), по оси y сжатых в sy раз."""
        for i in range(n):
            ang = math.radians(i * 360 / n - 90)
            c, s = math.cos(ang), math.sin(ang)
            self.stroke([(cx + c * r0, cy + s * r0 * sy), (cx + c * r1, cy + s * r1 * sy)], w0, w1, fade(v * 0.6, v))

    def flame(self, x, base, w, h, lean=0.0, v=1.0, mat=GLOW):
        """Язык пламени слоями: тёмный край, светлая середина, ядро у основания.
        Основание — в (x, base), остриё — на h выше, клонится на lean."""
        for scale, k in ((1.0, 0.42), (0.66, 0.72), (0.36, 1.0)):
            hh = h * scale ** 0.55
            left, right = [], []
            for i in range(41):
                t = i / 40
                hw = w / 2 * scale * (1 - t) ** 0.75 * min(1.0, (t + 0.12) / 0.34) ** 0.55
                cx = x + lean * hh * t * t + 0.14 * w * math.sin(2.4 * math.pi * t) * t
                left.append((cx - hw, base - t * hh))
                right.append((cx + hw, base - t * hh))
            self.poly(left + right[::-1], v * k, mat)

    def shard(self, bx, by, tx, ty, w, v=1.0, mat=GLOW):
        """Кристалл: основание в (bx, by), остриё в (tx, ty); одна грань светлая, другая в тени."""
        dx, dy = tx - bx, ty - by
        ln = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / ln, dx / ln
        left = (bx + nx * w / 2, by + ny * w / 2)
        right = (bx - nx * w / 2, by - ny * w / 2)
        mid = (bx + dx * 0.22, by + dy * 0.22)
        lit, dim = (left, right) if nx <= 0 else (right, left)
        self.poly([lit, (tx, ty), mid, (bx, by)], v, mat)
        self.poly([dim, (tx, ty), mid, (bx, by)], v * 0.58, mat)

    def arrowhead(self, tip_from, direction, length, half_width, value=1.0, mat=GLOW):
        """Треугольный наконечник: основание в tip_from, остриё на length по direction."""
        (x, y), (dx, dy) = tip_from, direction
        nx, ny = -dy, dx
        self.poly([(x + dx * length, y + dy * length), (x + nx * half_width, y + ny * half_width),
                   (x - nx * half_width, y - ny * half_width)], value, mat)

    def reduce(self):
        mat = self.mat.reshape(N, SS, N, SS).transpose(0, 2, 1, 3).reshape(N, N, SS * SS)
        val = self.val.reshape(N, SS, N, SS).transpose(0, 2, 1, 3).reshape(N, N, SS * SS)
        out_mat = np.zeros((N, N), np.uint8)
        out_val = np.zeros((N, N), np.float32)
        full = SS * SS
        for y in range(N):
            for x in range(N):
                m = mat[y, x]
                counts = np.bincount(m, minlength=5)
                if counts[[GLOW, STONE, SEP]].sum() >= full * 0.45:
                    best = max((GLOW, STONE, SEP), key=lambda k: counts[k])
                elif counts[BACK] >= full * 0.45:
                    best = BACK
                else:
                    continue
                out_mat[y, x] = best
                out_val[y, x] = val[y, x][m == best].mean()
        return out_mat, out_val


def _ramp(colors, level, x, y):
    top = len(colors) - 1
    level = min(max(level, 0.0), 1.0) * top
    base = int(level)
    frac = level - base
    if frac > 0.62 or (frac > 0.38 and (x + y) % 2 == 0):
        base += 1
    return colors[min(base, top)]


def _hash(*args):
    h = 2166136261
    for a in args:
        h = ((h ^ (int(a) & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF
    return h / 0xFFFFFFFF


class PixelArt:
    """Готовый рисунок старых иконок: {(x, y): rgb} в арт-пикселях; dark — его клетки,
    закрашенные цветом обводки. Рисуется как есть, на фоне и с обводкой второго поколения."""

    def __init__(self, pixels, dark=(), center=(12.0, 12.0), sparks=0):
        self.pixels = dict(pixels)
        self.dark = set(dark)
        self.center = center
        self.sparks = sparks


def _background(p, pal, center, sparks, seed, lights, mat, val):
    """Фон плитки: свет из center, ореол вокруг светящихся клеток lights, виньетка, искры, фаска.
    mat/val — чтобы тёмные детали фона (BACK) легли своим тоном, а искры не попали на рисунок."""
    bg = pal.bg
    top = len(bg) - 1

    def near(x, y):
        return np.min(np.hypot(lights[:, 1] - x, lights[:, 0] - y)) if len(lights) else 99.0

    for y in range(N):
        for x in range(N):
            d = math.hypot(x + 0.5 - center[0], y + 0.5 - center[1]) / 15.5
            level = max(0.0, 1.0 - d) ** 1.35 * (top - 2.6) + 0.35
            g = near(x, y)
            if g < 2.6:
                level += 1.25 if g < 1.6 else 0.6
            rim = min(x, y, N - 1 - x, N - 1 - y)
            if rim < 3:
                level -= (3 - rim) * 0.4
            if mat[y, x] == BACK:
                level = val[y, x] * top
            level = min(max(level, 0.0), float(top))
            base = int(level)
            frac = level - base
            if frac > 0.62 or (frac > 0.38 and BAYER4[y % 4][x % 4] < 8):
                base += 1
            p[x, y] = bg[min(base, top)] + (255,)
    for i in range(sparks):
        x = int(_hash(seed, i, 1) * (N - 6)) + 3
        y = int(_hash(seed, i, 2) * (N - 6)) + 3
        if near(x, y) > 3 and mat[y, x] in (NONE, BACK):
            p[x, y] = pal.glyph[3] + (255,)
    # Фаска плитки: верх и лево светлее, низ и право темнее.
    for i in range(N):
        p[i, 0] = bg[3] + (255,)
        p[0, i] = bg[2] + (255,)
        p[i, N - 1] = bg[0] + (255,)
        p[N - 1, i] = bg[0] + (255,)


def _outline(fig):
    edge = np.zeros_like(fig)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dx or dy:
                edge |= np.roll(np.roll(fig, dy, 0), dx, 1)
    return edge & ~fig


def _render_pixels(art: PixelArt, pal: Palette, seed) -> Image.Image:
    mat = np.zeros((N, N), np.uint8)
    for x, y in art.pixels:
        if 0 <= x < N and 0 <= y < N:
            mat[y, x] = GLOW
    img = Image.new("RGBA", (N, N), (0, 0, 0, 255))
    p = img.load()
    _background(p, pal, art.center, art.sparks, seed, np.argwhere(mat == GLOW), mat, np.zeros((N, N)))
    edge = _outline(mat == GLOW)
    for y, x in np.argwhere(edge):
        if 0 < x < N - 1 and 0 < y < N - 1:
            p[x, y] = pal.outline + (255,)
    for (x, y), c in art.pixels.items():
        if 0 <= x < N and 0 <= y < N:
            p[x, y] = (pal.outline if (x, y) in art.dark else c) + (255,)
    return img


def render(art, pal: Palette, seed=0) -> Image.Image:
    """Плитка N×N арт-пикселей из Art (или из готового рисунка PixelArt)."""
    if isinstance(art, PixelArt):
        return _render_pixels(art, pal, seed)
    mat, val = art.reduce()
    fig = (mat == GLOW) | (mat == STONE) | (mat == SEP)
    glyph = mat == GLOW

    def on(yy, xx):
        return 0 <= yy < N and 0 <= xx < N and glyph[yy, xx]

    # Объём: только у толстых мест рисунка, тонкие линии остаются ровными.
    lit = val.copy()
    for y, x in np.argwhere(glyph):
        if sum(on(y + dy, x + dx) for dy in (-1, 0, 1) for dx in (-1, 0, 1)) < 6:
            continue
        if not on(y + 1, x + 1) or not on(y + 1, x):
            lit[y, x] -= 0.2
        elif not on(y - 1, x - 1) or not on(y - 1, x):
            lit[y, x] += 0.2
    val = np.where(glyph, lit, val)
    edge = _outline(fig) if art.outline else np.zeros_like(fig)

    img = Image.new("RGBA", (N, N), (0, 0, 0, 255))
    p = img.load()
    _background(p, pal, art.center, art.sparks, seed, np.argwhere(glyph), mat, val)
    for y in range(N):
        for x in range(N):
            if 0 < x < N - 1 and 0 < y < N - 1 and edge[y, x]:
                p[x, y] = pal.outline + (255,)
            m = mat[y, x]
            if m == GLOW:
                p[x, y] = _ramp(pal.glyph, val[y, x], x, y) + (255,)
            elif m == STONE:
                p[x, y] = _ramp(pal.rock, val[y, x], x, y) + (255,)
            elif m == SEP:
                p[x, y] = pal.outline + (255,)
    return img
