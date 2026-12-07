"""Генератор текстур атак Ваятеля (GDD §2.4). Один тексель — 3 единицы мира.

Листы в attacks/sculptor/ (столбцы — кадры, строки — углы или варианты):
  hammer/hammer_arc.png          7 × 24, ячейка 120 × 120, экранная дуга; углы по 15°
                                 по часовой стрелке, первая строка направлена вправо.
  hammer/hammer_crack.png        1 × 1, 44 × 24, след удара на земле.
  spikes/spike.png               8 × 3, 16 × 34, основание на строке 31.
  roots/root_clump.png           6 × 4, 22 × 14, корни на земле.
  roots/root_tendril.png         6 × 3, 12 × 26, основание на строке 23.
  roots/root_grip.png            6 × 1, 28 × 22, центр у ног на строке 16.
  palisade/palisade_spike.png    9 × 2, 26 × 58, основание на строке 54.
  palisade/stance_ring.png       6 × 1, 264 × 136, радиус стойки.
  palisade/release_burst.png     7 × 1, 96 × 56, ударная волна Частокола.

Наземная геометрия сплющена по вертикали вдвое, кроме экранной дуги молота.
Пиксели непрозрачные или пустые. Шум задаёт форму пыли, решётка Байера — границы тонов.
Запуск: /usr/bin/python3 tools/gen_sculptor_attacks.py [--preview DIR]
"""

import argparse
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "attacks" / "sculptor"
TAU = math.tau
SQUASH = 0.5
INK = (14, 12, 10)
STONE = (INK, (43, 49, 47), (68, 78, 73), (103, 114, 103),
         (147, 157, 139), (192, 199, 178), (221, 222, 192))
OCHRE = ((66, 42, 29), (112, 75, 45), (159, 110, 62), (210, 155, 90), (240, 196, 123))
DUST = ((48, 37, 28), (74, 54, 38), (107, 76, 51), (142, 103, 67),
        (177, 131, 84), (207, 162, 105))
BARK = (INK, (64, 37, 22), (112, 65, 36), (163, 103, 56), (205, 145, 85))
MOSS = ((43, 55, 29), (77, 98, 44), (116, 150, 61), (163, 192, 83), (205, 220, 121))
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16


def _hash(x, y, seed):
    h = (x * 374761393 + y * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535


def noise(x, y, seed):
    ix, iy = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    fx, fy = x - ix, y - iy
    sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = _hash(ix, iy, seed) * (1 - sx) + _hash(ix + 1, iy, seed) * sx
    b = _hash(ix, iy + 1, seed) * (1 - sx) + _hash(ix + 1, iy + 1, seed) * sx
    return a * (1 - sy) + b * sy


def fbm(x, y, seed):
    return (4 * noise(x, y, seed) + 2 * noise(x * 2, y * 2, seed + 17)
            + noise(x * 4, y * 4, seed + 34)) / 7


def grid(size):
    y, x = np.mgrid[:size[1], :size[0]]
    return x, y


def point(x, y, angle, radius, squash=1.0):
    return x + radius * math.cos(angle), y + radius * math.sin(angle) * squash


def blank(w, h):
    return Image.new("RGBA", (w, h))


def pixels(points):
    return [(round(x), round(y)) for x, y in points]


def line(draw, points, color, width=1):
    draw.line(pixels(points), fill=color, width=width)


def polygon(draw, points, color, outline=None):
    draw.polygon(pixels(points), fill=color, outline=outline)


def paint(img, field, ramp, mask):
    x, y = grid(img.size)
    tone = field + (BAYER[y % 4, x % 4] - 0.5) * 0.28
    levels = np.clip(np.floor(tone), 0, len(ramp) - 1).astype(int)
    data = np.asarray(img).copy()
    data[mask, :3] = np.asarray(ramp)[levels[mask]]
    data[mask, 3] = 255
    img.paste(Image.fromarray(data))


def ray(g, x, y, angle, length, squash=SQUASH):
    points = [(x, y)]
    for span in (0.20, 0.23, 0.19, 0.21, 0.17):
        x, y = point(x, y, angle + g.uniform(-0.43, 0.43), length * span, squash)
        points.append((x, y))
    return points


def fissure(draw, points, edge, width=1):
    line(draw, [(x, y + 1) for x, y in points], edge, width)
    line(draw, points, INK, width)


def star(draw, x, y, length, seed, edge, count=7, squash=SQUASH):
    g = np.random.default_rng(seed)
    for k in range(count):
        angle = TAU * k / count + g.uniform(-0.22, 0.22)
        path = ray(g, x, y, angle, length * g.uniform(0.64, 1), squash)
        # Короткий отросток ломает симметрию каждого второго луча.
        if k % 2 == 0:
            branch = ray(g, *path[2], angle + g.choice((-0.85, 0.85)), length * 0.36, squash)
            fissure(draw, branch, edge)
        fissure(draw, path, edge)
    draw.point((round(x), round(y)), fill=INK)


def chip(draw, x, y, size, tilt=0, warm=False):
    if size < 1.45:
        px, py = round(x), round(y)
        draw.point((px, py + 1), fill=INK)
        draw.point((px, py), fill=OCHRE[2] if warm else STONE[4])
        return
    cs, sn = math.cos(tilt), math.sin(tilt)
    shape = [(-0.8, 0.1), (-0.45, -0.65), (0.26, -0.85), (0.79, -0.12),
             (0.46, 0.65), (-0.31, 0.59)]
    p = [(x + size * (u * cs - v * sn), y + size * (u * sn + v * cs)) for u, v in shape]
    polygon(draw, p, OCHRE[1] if warm else STONE[2], INK)
    inset = (x, y)
    polygon(draw, [p[1], p[2], p[3], inset], OCHRE[3] if warm else STONE[5])
    line(draw, [p[1], p[2]], OCHRE[4] if warm else STONE[6])
    line(draw, p + p[:1], INK)


def dust_wave(img, center, radius, squash, width, strength, phase, aim=None):
    x, y = grid(img.size)
    dx, dy = x + 0.5 - center[0], (y + 0.5 - center[1]) / squash
    r, a = np.hypot(dx, dy), np.arctan2(dy, dx)
    angle = a if aim is None else (a - aim + math.pi) % TAU - math.pi
    u, v = np.cos(angle), np.sin(angle)
    coarse = fbm(u * 5 + 7, v * 5 - phase * 0.15, 18)
    lobes = fbm(u * 13, v * 13, 37)
    crest = radius + 8 * (coarse - 0.5) + 2 * np.cos(angle * 11)
    taper = 1.0 if aim is None else np.clip((math.radians(80) - abs(angle)) * 5, 0, 1)
    # Кромка плотная, пологий внутренний склон разбит на клубы.
    delta = r - crest
    profile = 1 - np.abs(delta) / (width * np.where(delta > 0, 0.48, 1.0))
    texture = fbm(dx * 0.23, dy * 0.23 + phase * 0.3, 44)
    body = profile * 0.86 + (lobes - 0.42) * 0.8 + (texture - 0.5) * 0.48
    body = body * taper - (1 - strength) * 0.82
    mask = (body > 0.18) & (taper > 0)
    if aim is not None:
        mask &= r <= 57
    paint(img, body * (5.8 + strength * 1.2) - 0.8, DUST, mask)


def hammer_frame(row, f):
    img = blank(120, 120)
    draw = ImageDraw.Draw(img)
    aim = TAU * row / 24
    g = np.random.default_rng(37)
    if f == 0:
        x, y = point(59.5, 59.5, aim, 31)
        star(draw, x, y, 21, 13, OCHRE[2], count=8, squash=1)
        for k in range(8):
            a = aim + TAU * k / 8 + g.uniform(-0.18, 0.18)
            polygon(draw, [point(x, y, a - 0.55, 3), point(x, y, a, g.uniform(7, 15)),
                           point(x, y, a + 0.42, 4), (x, y)], OCHRE[3], INK)
        polygon(draw, [point(x, y, k * TAU / 6, 4 + k % 2) for k in range(6)], OCHRE[4])
        for k in range(12):
            a = aim + TAU * k / 12
            chip(draw, *point(x, y, a, g.uniform(7, 16)), g.uniform(1, 2.3), a, k % 3 == 0)
        return img

    radius = (0, 17, 29, 41, 53, 55, 56)[f]
    if f <= 4:
        for k in range(9):
            a = aim + math.radians(-70 + 17.5 * k + g.uniform(-5, 5))
            start = g.uniform(6, 13)
            path = ray(g, *point(59.5, 59.5, a, start), a, radius - start, 1)
            fissure(draw, path, OCHRE[1])
            a += g.choice((-0.5, 0.5))
            fissure(draw, ray(g, *path[2], a, (radius - start) * 0.36, 1), OCHRE[2])
    dust_wave(img, (60, 60), radius, 1, (0, 7, 10, 12, 13, 10, 7)[f],
              (0, 0.92, 1, 1, 0.93, 0.53, 0.25)[f], f, aim)
    g = np.random.default_rng(260)
    for k in range(25):
        a = aim + math.radians(-77 + 154 * (k + g.random()) / 25)
        r = min(55, radius + g.uniform(-9, 2))
        size = g.uniform(1, 2.9) * (1 if f < 5 else 0.65)
        if f < 5 or k % (3 if f == 5 else 6) == 0:
            chip(draw, *point(59.5, 59.5, a, r), size, a + f * 0.55, k % 4 == 0)
    # Обломки и кончики трещин тоже ограничены сектором попадания.
    x, y = grid(img.size)
    angle = (np.arctan2(y - 59.5, x - 59.5) - aim + math.pi) % TAU - math.pi
    outside = (abs(angle) > math.radians(80)) | (np.hypot(x - 59.5, y - 59.5) > 57)
    data = np.asarray(img).copy()
    data[outside] = 0
    return Image.fromarray(data)


def hammer_crack():
    img = blank(44, 24)
    draw = ImageDraw.Draw(img)
    star(draw, 21.5, 11.5, 21, 93, OCHRE[2], count=9)
    polygon(draw, [(18, 11), (21, 9), (26, 11), (24, 12), (22, 14), (20, 12)], INK)
    line(draw, [(20, 13), (22, 14), (24, 12)], OCHRE[3])
    return img


def ground_mound(draw, x, y, width, edge):
    p = [(x - width, y), (x - width * 0.6, y - width * 0.3),
         (x + width * 0.22, y - width * 0.39), (x + width * 0.72, y - width * 0.21),
         (x + width, y), (x + width * 0.28, y + width * 0.24),
         (x - width * 0.46, y + width * 0.22)]
    polygon(draw, p, DUST[1], INK)
    line(draw, p[1:4], edge)


def spike_body(img, x, foot, height, width, lean, exposed, cracked, green):
    # Многогранник поднимается из-под уровня земли; первым виден только острый кончик.
    draw = ImageDraw.Draw(img)
    base = foot + height - exposed
    coords = [(-0.95, 0), (-0.87, 0.24), (-0.52, 0.54), (-0.21 + lean * 0.57, 0.77),
              (lean, 1), (0.51 + lean * 0.32, 0.57), (0.42, 0.39), (0.91, 0.11),
              (0.76, -0.035), (-0.3, -0.04)]
    p = [(x + a * width, base - b * height) for a, b in coords]
    ridge = [(x + (-0.02 + lean * 0.59) * width, base - height * 0.72),
             (x - width * 0.08, base - height * 0.41),
             (x + width * 0.21, base - height * 0.16), (x + width * 0.12, base + 1)]
    polygon(draw, p, STONE[2])
    polygon(draw, p[:5] + ridge, STONE[4])
    polygon(draw, [p[2], p[3], p[4], ridge[0], ridge[1]], STONE[5])
    polygon(draw, [p[0], p[1], p[2], ridge[1], ridge[2]], STONE[3])
    polygon(draw, [p[4], p[5], p[6], ridge[1], ridge[0]], STONE[3])
    polygon(draw, [p[6], p[7], p[8], ridge[3], ridge[2]], STONE[1])
    polygon(draw, [p[1], (x - width * 0.47, base - height * 0.27), ridge[2],
                   (x - width * 0.4, base - height * 0.16)], OCHRE[2])
    line(draw, [p[3], p[4], ridge[0]], STONE[6])
    line(draw, ridge[1:3], STONE[4])
    if green:
        seam = [(x - width * 0.49, base - height * 0.12),
                (x - width * 0.35, base - height * 0.23), ridge[2],
                (x + width * 0.3, base - height * 0.28)]
        fissure(draw, seam, MOSS[3])
    if cracked:
        fissure(draw, [p[2], ridge[1], (x + width * 0.04, base - height * 0.49), p[5]], OCHRE[3])
        fissure(draw, [ridge[1], (x - width * 0.33, base - height * 0.31), p[1]], OCHRE[2])
        fissure(draw, [ridge[1], ridge[2], p[7]], OCHRE[2])
    line(draw, p + p[:1], INK)
    draw.rectangle((0, foot + 1, img.width, img.height), fill=(0, 0, 0, 0))


def spike_frame(variant, f, large=False):
    w, h, foot = (26, 58, 54) if large else (16, 34, 31)
    height = (50, 49)[variant] if large else (26, 25, 26)[variant]
    width = (10.4, 8.9)[variant] if large else (5.2, 6.0, 4.4)[variant]
    lean = (0.35, -0.74, 0.92)[variant]
    exposures = (0, 9, 28, height, height, height, 26, 10, 0) if large else (0, 6, 14, height, height, 14, 6, 0)
    x = (w - 1) / 2
    img = blank(w, h)
    draw = ImageDraw.Draw(img)
    ground_mound(draw, x, foot, width + 1, MOSS[2] if large else OCHRE[2])
    if large or f == 0:
        star(draw, x, foot - 1, width + 1.1, 82 + variant, MOSS[3] if large else OCHRE[2], 6)
    exposed = exposures[f]
    g = np.random.default_rng(50 + variant)
    if exposed:
        body = blank(w, h)
        breaking = f >= (6 if large else 5)
        spike_body(body, x, foot, height if not breaking else exposed + 2, width, lean,
                   exposed, f >= (6 if large else 4), large)
        img.alpha_composite(body)
    full = 4 if large else 3
    if f in (1, 2, full) or f > (5 if large else 4):
        count = (12 if large else 6) if f < len(exposures) - 1 else 4
        for k in range(count):
            side = 1 if k % 2 else -1
            spread = g.uniform(width * 0.55, w / 2 - 1.8)
            rise = g.uniform(2, max(4, exposed * 0.85))
            if f == len(exposures) - 1:
                rise = g.uniform(0, 2)
            size = g.uniform(1, 2.15 if large else 1.8)
            chip(draw, x + side * spread, foot - rise, size, side * (k + f) * 0.45, k % 3 == 0)
    if f == (6 if large else 5):
        side = math.copysign(1, lean)
        chip(draw, x + side * width * 0.64, foot - exposed - height * 0.12,
             3.6 if large else 2.35, lean + side * 0.8)
    if f == len(exposures) - 1:
        chip(draw, x - 1.8, foot - 1.6, 3.0 if large else 2.3, lean)
        chip(draw, x + 2.5, foot - 0.8, 2.4 if large else 1.6, -lean, warm=True)
    if large and f == 4:
        # Приземистые комья пыли за боковыми гранями.
        for side in (-1, 1):
            for k in range(3):
                px = x + side * (6 + k * 2.1)
                py = foot - 3 - (2 - k) * 2
                polygon(draw, [(px - 2, py), (px - 1, py - 2), (px + 1, py - 2),
                               (px + 2, py), (px + 1, py + 1)], DUST[3 + k % 2], DUST[1])
    if exposed:
        line(draw, [(x - width * 0.45, foot + 1), (x, foot + 1),
                    (x + width * 0.56, foot)], DUST[0])
    return img


def bezier(points, t):
    a, b, c, d = np.asarray(points, dtype=float)
    t = np.asarray(t)[..., None]
    return (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t ** 2 * c + t ** 3 * d


def root_strand(img, points, width, growth=1, moss=False, taper=1):
    """Растеризация корня по расстоянию до оси, с освещённой верхней кромкой."""
    steps = max(6, round(np.linalg.norm(np.diff(points, axis=0), axis=1).sum() * 3))
    t = np.linspace(0, growth, steps)
    center = bezier(points, t)
    x, y = grid(img.size)
    dx, dy = x[..., None] - center[:, 0], y[..., None] - center[:, 1]
    distance = np.hypot(dx, dy)
    radius = width * (1 - taper * 0.88 * t) ** 0.68
    signed = distance - radius
    nearest = signed.argmin(axis=-1)
    iy, ix = np.indices(x.shape)
    edge = signed[iy, ix, nearest]
    light = -0.46 * dx[iy, ix, nearest] - 0.88 * dy[iy, ix, nearest]
    along = t[nearest]
    grain = np.cos(along * 26)
    shade = 3.12 + light * 0.88 + grain * 0.16
    ridge = edge < -0.66
    thin = np.where(along > growth - 0.11, 2.7, 2.0)
    rim = np.where(radius[nearest] > 1.05, np.where(light > 0.37, 1.5, 0.25), thin)
    shade = np.where(ridge, shade, rim)
    paint(img, shade, BARK, edge <= 0.02)
    if moss:
        tuft = (t[nearest] > 0.21) & (t[nearest] < 0.46) & (light > 0.05) & ridge
        paint(img, 1.8 + light * 0.55, MOSS, tuft)


def root_clump(variant, f):
    img = blank(22, 14)
    draw = ImageDraw.Draw(img)
    x, y = 10.5, 6.5
    growth = (0.16, 0.43, 0.71, 1, 1, 1)[f]
    sway = (0, 0, 0, 0, 0.9, -0.9)[f]
    g = np.random.default_rng(120 + variant)
    ground_mound(draw, x, y, 3 + growth * 1.9, OCHRE[1])
    draw.ellipse((8, 5, 13, 8), fill=INK)
    arms = []
    for k in range(6):
        a = TAU * k / 6 + g.uniform(-0.35, 0.35)
        turn = g.choice((-1, 1))
        length = g.uniform(7.3, 10.6)
        arms.append((a, [(x, y), point(x, y, a - 0.61 * turn, length * 0.63, SQUASH),
                         point(x, y, a + 0.14 * turn, length * 1.18, SQUASH),
                         point(x, y, a + (0.50 + sway * 0.25) * turn, length, SQUASH)]))
    for k, (a, points) in enumerate(sorted(arms, key=lambda arm: math.sin(arm[0]))):
        root_strand(img, points, 1.45 + (k % 3) * 0.19, growth, moss=k in (2, 5),
                    taper=0.85)
    line(draw, [(9, 6), (12, 6)], INK)
    line(draw, [(10, 7), (11, 7)], INK)
    return img


def root_tendril(variant, f):
    img = blank(12, 26)
    draw = ImageDraw.Draw(img)
    foot = 23
    growth = (0.15, 0.43, 0.72, 1, 1, 1)[f]
    sway = (0, 0, 0, 0, -1.15, 1.15)[f]
    ground_mound(draw, 5.5, foot, 4.8, OCHRE[1])
    shape = (
        [(5.6, foot), (1.5, 13.0), (10, 4), (8.5, 2)],
        [(6.0, foot), (10.6, 13), (5, 3), (2.0, 4)],
        [(5.3, foot), (0.0, 14), (4, 3.8), (9.0, 3)],
    )[variant]
    points = [(x + sway * i / 3, y) for i, (x, y) in enumerate(shape)]
    if f >= 2:
        origin = bezier(points, 0.40)
        side = -1 if variant == 1 else 1
        x, y = origin
        root_strand(img, [origin, (x + side * 2.5, y - 2), (x + side * 4, y - 4),
                          (x + side * 4.3, y - 7)], 1.3, growth)
    root_strand(img, points, 2.45, growth, moss=True)
    return img


def root_grip(f):
    img = blank(28, 22)
    progress = (0.40, 0.64, 0.83, 1, 1, 1)[f]
    squeeze = (0, 0, 0, 0, 0.85, -0.3)[f]
    x, y = 13.5, 16
    rx = (10.8 + 0.6 * progress) - squeeze
    # Задняя дуга лежит на земле. Концы корней поднимаются только по бокам.
    root_strand(img, [(x - rx, y), (x - rx, y - 6), (x + rx, y - 6), (x + rx, y)],
                1.2, progress, taper=0.12)
    for side in (-1, 1):
        sx = x + side * (rx - 2)
        root_strand(img, [(sx, y + 1), (sx + side * 3.7, y - 1),
                          (sx + side * 2.8, y - 9), (sx - side * 0.7, y - 10 + squeeze)],
                    1.6, progress, moss=side == 1)
    for k in range(3):
        if f + 1 < k:
            continue
        span = rx - k * 0.9
        cy = y + 0.55 - k * 2.65 * progress
        direction = -1 if k == 1 else 1
        root_strand(img, [(x - direction * span, cy - 1), (x - direction * span, cy + 4.5),
                          (x + direction * span, cy + 5.7), (x + direction * span, cy - 1.6)],
                    1.48 - k * 0.04, min(1, progress + 0.2 - k * 0.12), moss=k == 1, taper=0.23)
    return img


def stance_ring(f):
    img = blank(264, 136)
    draw = ImageDraw.Draw(img)
    x, y = 131.5, 67.5
    g = np.random.default_rng(84)
    for k in range(14):
        a = TAU * (k + g.uniform(-0.24, 0.24)) / 14
        end = g.uniform(104, 125)
        reach = end * (0.19, 0.43, 0.69, 1, 1, 1)[f]
        path = ray(g, x, y, a, end, 63 / 127)
        branch = ray(g, *path[2], a + g.choice((-0.83, 0.83)), end * 0.29)
        # Пропорции лучей и их развилки сохраняются при росте.
        full = int((reach / end) * 5)
        share = (reach / end) * 5 - full
        visible = path[:full + 1]
        if full < 5:
            ax, ay = path[full]
            bx, by = path[full + 1]
            visible.append((ax + share * (bx - ax), ay + share * (by - ay)))
        fissure(draw, visible, MOSS[1 + (f >= 4 and k % 4 == f - 4)])
        if f >= 2:
            fissure(draw, branch[:(3 if f == 2 else 6)], MOSS[1])
    if f >= 3:
        for k in range(56):
            a = TAU * k / 56 + g.uniform(-0.025, 0.025)
            length = g.uniform(0.018, 0.078)
            radial = g.uniform(-1.8, 1.8)
            points = [point(x, y, a + t * length, 127 + radial * (1 - t), 63 / 127)
                      for t in np.linspace(0, 1, 6)]
            if f == 3 and k % 3:
                continue
            fissure(draw, points, MOSS[1 if f == 3 else 2 + ((k + f) % 4 < 2)])
            if f >= 4 and k % 3 == 0:
                px, py = points[2]
                chip(draw, px, py - 1, g.uniform(1.1, 2.25), a - 0.55)
                draw.point((round(px - 1), round(py + 1)), fill=MOSS[4 - (k + f) % 2])
    return img


def release_burst(f):
    img = blank(96, 56)
    draw = ImageDraw.Draw(img)
    radius = (6, 13, 22, 31, 38, 42, 44)[f]
    if f < 3:
        star(draw, 47.5, 27.5, radius + 3, 39, MOSS[3 - f], count=9)
    dust_wave(img, (48, 28), radius, SQUASH, (7, 11, 12, 12, 11, 8, 6)[f],
              (1, 1, 1, 0.94, 0.75, 0.49, 0.20)[f], f)
    g = np.random.default_rng(89)
    for k in range(33):
        a = TAU * (k + g.random()) / 33
        rr = min(45, max(3, radius + g.uniform(-10, 4)))
        x, y = point(47.5, 27.5, a, rr, SQUASH)
        lift = g.uniform(1, 9) * (0.5, 0.9, 1.2, 0.9, 0.55, 0.3, 0.12)[f]
        size = g.uniform(1, 2.9) * (1 if f < 5 else 0.57)
        if f < 4 or k % (f - 2) == 0:
            chip(draw, x, y - lift, size, a + f * 0.7, k % 5 == 0)
    return img


def sheet(frame, columns, rows=1):
    first = frame(0, 0)
    w, h = first.size
    img = blank(w * columns, h * rows)
    for row in range(rows):
        for col in range(columns):
            cell = first if (row, col) == (0, 0) else frame(row, col)
            img.paste(cell, (col * w, row * h))
    return img


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--preview", type=Path, metavar="DIR")
    args = parser.parse_args()
    outputs = {
        "hammer/hammer_arc.png": sheet(hammer_frame, 7, 24),
        "hammer/hammer_crack.png": hammer_crack(),
        "spikes/spike.png": sheet(spike_frame, 8, 3),
        "roots/root_clump.png": sheet(root_clump, 6, 4),
        "roots/root_tendril.png": sheet(root_tendril, 6, 3),
        "roots/root_grip.png": sheet(lambda row, f: root_grip(f), 6),
        "palisade/palisade_spike.png": sheet(lambda row, f: spike_frame(row, f, large=True), 9, 2),
        "palisade/stance_ring.png": sheet(lambda row, f: stance_ring(f), 6),
        "palisade/release_burst.png": sheet(lambda row, f: release_burst(f), 7),
    }
    if args.preview is not None:
        args.preview.mkdir(parents=True, exist_ok=True)
    for name, img in outputs.items():
        path = OUT / name
        path.parent.mkdir(parents=True, exist_ok=True)
        img.save(path)
        if args.preview is not None:
            bg = Image.new("RGB", img.size, (65, 83, 49))
            bg.paste(img, mask=img.getchannel("A"))
            bg.resize((img.width * 4, img.height * 4), Image.Resampling.NEAREST).save(
                args.preview / name.replace("/", "__"))
        print(f"{path.relative_to(OUT.parent.parent)}  {img.width} × {img.height}")


if __name__ == "__main__":
    main()
