"""Генератор текстур атак Пожирателя душ (GDD §2.3): огонь демона и бирюзовые души.

Всё рисуется на пиксельной сетке с TEXEL = 3 world-единицы, как игрок и атаки Вихря
(NelvarPixelArt.FIGURE_TEXEL): спрайты не масштабируются и не вращаются в игре, поэтому
направленные эффекты нарисованы во всех ракурсах — строка листа = угол.

Души — багровое пламя (огонь демона — оранжевый). Огонь и души светятся сами: свет не считается, тон пикселя — «жар» формы, нарезанный на
рампу, плюс шум (value noise), чтобы края пламени рвались и жили. Прозрачности нет:
пиксель либо цвета рампы, либо пустой — как весь пиксель-арт игры.

Пишет в attacks/soul_devourer/:
  flame_swipe/flame_swipe_sheet.png  Взмах пламени: 8 кадров x (24 угла x 2 направления замаха)
  flame_swipe/swipe_hit.png          разрез когтями по врагу: 8 кадров x 2 направления замаха
  brand/brand_sigil.png              Клеймо: печать чертится на земле, 10 кадров
  brand/brand_blast.png              взрыв: столб огня, ударная волна, обломки, 14 кадров
  brand/brand_scorch.png             ожог на земле, brand_scorch_cracks.png — его тлеющие трещины
  ash_dash/ash_flame.png             языки пламени следа Рывка, 8 кадров по кругу
  ash_dash/ignite.png                вспышка Рывка на земле: кольцо огня, 9 кадров
  ash_dash/dash_streak.png           хвост кометы за телом в рывке: 4 кадра x 24 угла
  ash_dash/char_spot.png             выжженное пятно под языком следа
  exodus/release_flash.png           звёздная вспышка выплеска, 7 кадров
  exodus/soul_burst.png              копьё-душа попало: взрыв души, 8 кадров
  exodus/exodus_ray.png              копьё-душа: 4 кадра x 24 угла
  soul/soul.png                      душа: призрачный огонёк с глазами, 8 кадров по кругу

Запуск из корня проекта:
    python3 tools/gen_devourer_attacks.py
    python3 tools/gen_devourer_attacks.py --preview DIR   # ещё и увеличенные превью
"""

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "attacks" / "soul_devourer"
TAU = math.tau
ANGLES = 24

# Огонь: тёмно-багровый край -> белый жар.
FIRE = [(60, 14, 22), (130, 32, 26), (206, 72, 30), (248, 136, 44), (255, 204, 96), (255, 244, 204)]
# Пепел и дым.
ASH = [(30, 22, 30), (54, 42, 50), (84, 70, 76)]
# Обугленная земля.
CHAR = [(18, 12, 16), (34, 24, 26), (54, 38, 36)]
# Души: багровое пламя — от запёкшейся крови к розово-белому ядру (огонь демона — оранжевый).
SOUL = [(46, 6, 18), (104, 12, 28), (176, 22, 36), (232, 58, 46), (255, 128, 96), (255, 226, 206)]

BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0


# ------------------------------------------------------------- шум


def _hash(ix, iy, iz, seed):
    h = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def noise(x, y, z=0.0, seed=0):
    """Гладкий value noise 0..1 (numpy-массивы x, y; z — число)."""
    x = np.asarray(x, float)
    y = np.asarray(y, float)
    ix, iy = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    iz = int(math.floor(z))
    fx, fy, fz = x - ix, y - iy, z - iz
    sx, sy, sz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    out = 0.0
    for dz, wz in ((0, 1 - sz), (1, sz)):
        a = _hash(ix, iy, iz + dz, seed)
        b = _hash(ix + 1, iy, iz + dz, seed)
        c = _hash(ix, iy + 1, iz + dz, seed)
        d = _hash(ix + 1, iy + 1, iz + dz, seed)
        out = out + wz * ((a * (1 - sx) + b * sx) * (1 - sy) + (c * (1 - sx) + d * sx) * sy)
    return out


def fbm(x, y, z=0.0, seed=0, octaves=3):
    total, amp, norm = 0.0, 1.0, 0.0
    for o in range(octaves):
        total = total + amp * noise(x * 2 ** o, y * 2 ** o, z * 2 ** o, seed + o * 17)
        norm += amp
        amp *= 0.5
    return total / norm


def bayer(w, h):
    return np.tile(BAYER, (h // 4 + 1, w // 4 + 1))[:h, :w]


# ------------------------------------------------------------- холст


class Canvas:
    """Кадр: индексы рампы (-1 — пусто) поверх одной рампы."""

    def __init__(self, w, h, ramp):
        self.w, self.h, self.ramp = w, h, ramp
        self.idx = np.full((h, w), -1, int)

    def heat(self, value, edges, mask=None, dither=None):
        """Жар -> индекс рампы: edges — пороги по возрастанию для индексов 0..n-1.
        dither (0..1): подмешивает решётку Байера на границах тонов."""
        value = np.asarray(value, float)
        if dither:
            value = value + (bayer(self.w, self.h) - 0.5) * dither
        level = np.full(value.shape, -1)
        for i, edge in enumerate(edges):
            level = np.where(value > edge, i, level)
        if mask is not None:
            level = np.where(mask, level, -1)
        self.idx = np.maximum(self.idx, level)

    def put(self, x, y, i):
        x, y = int(round(x)), int(round(y))
        if 0 <= x < self.w and 0 <= y < self.h:
            self.idx[y, x] = max(self.idx[y, x], i)

    def force(self, x, y, i):
        x, y = int(round(x)), int(round(y))
        if 0 <= x < self.w and 0 <= y < self.h:
            self.idx[y, x] = i

    def image(self):
        img = Image.new("RGBA", (self.w, self.h))
        px = img.load()
        for y in range(self.h):
            for x in range(self.w):
                i = self.idx[y, x]
                if i >= 0:
                    px[x, y] = self.ramp[i] + (255,)
        return img


def grid(w, h):
    ys, xs = np.mgrid[0:h, 0:w]
    return xs + 0.5, ys + 0.5


def sheet(frames, cols):
    """frames — список строк кадров (каждая строка — список PIL-кадров одинакового размера)."""
    fw, fh = frames[0][0].size
    img = Image.new("RGBA", (fw * cols, fh * len(frames)))
    for r, row in enumerate(frames):
        for c, frame in enumerate(row):
            img.paste(frame, (c * fw, r * fh))
    return img


def ease_out(t):
    t = min(max(t, 0.0), 1.0)
    return 1 - (1 - t) ** 3


def ease_in(t):
    t = min(max(t, 0.0), 1.0)
    return t * t


def rng(seed):
    return np.random.default_rng(seed)


# ------------------------------------------------------------- Взмах пламени

# Дуга во столько раз больше исходной (радиусы ниже — исходные): дальность Взмаха
# (NelvarFlameSwipe.REACH) — внешний край пламени, SWIPE_OUTER * SWIPE_SCALE текселей.
SWIPE_SCALE = 1.2
SWIPE_SIZE = 106
SWIPE_FRAMES = 8
# Полуугол дуги замаха и радиусы когтей (пиксели).
SWIPE_HALF = math.radians(68)
CLAWS = tuple(r * SWIPE_SCALE for r in (21.0, 26.5, 32.0))
SWIPE_OUTER = 37.0 * SWIPE_SCALE


def swipe_frame(aim, sweep, f):
    """Три огненных следа когтей по дуге: голова раскалена, хвост остывает в пепел."""
    c = Canvas(SWIPE_SIZE, SWIPE_SIZE, FIRE)
    xs, ys = grid(SWIPE_SIZE, SWIPE_SIZE)
    dx, dy = xs - SWIPE_SIZE / 2, ys - SWIPE_SIZE / 2
    r = np.hypot(dx, dy)
    # Угол относительно прицела; sweep -1 — замах в другую сторону.
    th = np.arctan2(dy, dx) - aim
    th = (th + math.pi) % TAU - math.pi
    th = th * sweep
    t = (f + 0.5) / SWIPE_FRAMES
    head = -SWIPE_HALF + 2 * SWIPE_HALF * ease_out(t / 0.42)
    tail = -SWIPE_HALF + 2 * SWIPE_HALF * ease_in((t - 0.1) / 0.75)
    span = max(head - tail, 1e-3)
    u = np.clip((th - tail) / span, 0.0, 1.0)
    inside = (th >= tail - 0.05) & (th <= head + 0.04)
    # Огибающая вдоль всей дуги: к концам замаха след тоньше.
    along = np.clip((th + SWIPE_HALF) / (2 * SWIPE_HALF), 0.0, 1.0)
    env = np.sin(math.pi * along) ** 0.55
    fade = max(t - 0.55, 0.0) * 1.6
    turb = fbm(th * 9.0 - t * 6.0, r * 0.27, t * 3.0, seed=11 + (sweep > 0))

    # Тело пламени между когтями.
    mid = CLAWS[1]
    width = (2.0 + 10.0 * env) * SWIPE_SCALE
    body = 1.0 - np.abs(r - mid) / width
    heat = body * (0.5 + 0.75 * u ** 1.2) + (turb - 0.5) * 0.5 - fade
    # Языки по внешнему краю рвутся наружу и назад.
    licks = (r > mid) & (r < SWIPE_OUTER + 6.0 * SWIPE_SCALE * turb * env)
    heat = np.where(licks, np.maximum(heat, (turb - 0.35) * 1.3 * u - fade), heat)
    # Три когтя: тонкие раскалённые линии.
    for k, claw in enumerate(CLAWS):
        d = np.abs(r - claw - (k - 1) * 0.6 * np.sin(th * 3.0))
        line = (d < 1.0) & (u > 0.08 + 0.04 * k)
        heat = np.where(line, np.maximum(heat, 0.72 + 0.5 * u - fade * 0.8), heat)
    # Раскалённая голова.
    near_head = (head - th) < math.radians(9)
    heat = np.where(near_head & (body > 0.0), heat + 0.45 * (1.0 - fade), heat)
    c.heat(heat, (0.16, 0.3, 0.44, 0.6, 0.8, 1.0), mask=inside & (r > 12.0 * SWIPE_SCALE), dither=0.08)

    # Пепел за хвостом и искры, уносимые наружу.
    g = rng(int(1000 + aim * 100 + sweep * 7))
    for k in range(22):
        start = g.uniform(0.0, 1.0)
        a0 = -SWIPE_HALF + 2 * SWIPE_HALF * start
        born = (a0 + SWIPE_HALF) / (2 * SWIPE_HALF) * 0.42
        age = t - born
        if age < 0 or age > 0.6:
            continue
        rr = (g.uniform(19.0, 35.0) + age * g.uniform(18.0, 40.0)) * SWIPE_SCALE
        a = a0 * sweep + aim + age * g.uniform(-0.5, 0.5)
        x = SWIPE_SIZE / 2 + rr * math.cos(a)
        y = SWIPE_SIZE / 2 + rr * math.sin(a) - age * 10.0
        c.put(x, y, 5 if age < 0.12 else 4 if age < 0.25 else 3 if age < 0.4 else 1)
    return c


def gen_swipe():
    rows = []
    for view in range(ANGLES):
        aim = TAU * view / ANGLES
        for sweep in (1, -1):
            rows.append([swipe_frame(aim, sweep, f).image() for f in range(SWIPE_FRAMES)])
    return sheet(rows, SWIPE_FRAMES)


# ------------------------------------------------------------- Клеймо

SIGIL_W, SIGIL_H = 64, 36
SIGIL_FRAMES = 10
SQUASH = 0.5


def ground_polar(w, h, cx, cy):
    xs, ys = grid(w, h)
    gx, gy = xs - cx, (ys - cy) / SQUASH
    return np.hypot(gx, gy), np.arctan2(gy, gx)


def sigil_frame(f, ramp=FIRE, rx=21.5, seed=3, glow=True):
    """Печать на земле: внешнее кольцо обводится, внутреннее — навстречу, пентаграмма
    чертится лучами, руны между кольцами вспыхивают по очереди; жар растёт к концу."""
    c = Canvas(SIGIL_W, SIGIL_H, ramp)
    rho, phi = ground_polar(SIGIL_W, SIGIL_H, SIGIL_W / 2, SIGIL_H / 2)
    t = f / (SIGIL_FRAMES - 1)
    hot = 2 + int(round(t * 3))      # индекс рампы линий: 2..5
    traced = (phi + math.pi) / TAU   # 0..1 вокруг
    outer = (np.abs(rho - rx) < 0.9) & (traced <= ease_out(t / 0.5))
    inner = (np.abs(rho - rx * 0.66) < 0.75) & ((1 - traced) <= ease_out((t - 0.2) / 0.45))
    c.heat(np.where(outer | inner, 10.0, -1.0), [0] * 0 + [-0.5] * 1, mask=outer | inner)
    c.idx = np.where(outer | inner, min(hot, 5), c.idx)
    # Пентаграмма: линии из вершины k в k + 2, каждая со своим запаздыванием.
    pts = [(rx * 0.66 * math.cos(-math.pi / 2 + TAU * k / 5), rx * 0.66 * math.sin(-math.pi / 2 + TAU * k / 5))
           for k in range(5)]
    for k in range(5):
        a, b = pts[k], pts[(k + 2) % 5]
        share = ease_out((t - 0.35 - k * 0.07) / 0.3)
        if share <= 0.0:
            continue
        steps = 40
        for s in range(int(steps * share) + 1):
            q = s / steps
            x = a[0] + (b[0] - a[0]) * q
            y = a[1] + (b[1] - a[1]) * q
            c.force(SIGIL_W / 2 + x, SIGIL_H / 2 + y * SQUASH, min(hot, 5) - (1 if q > share - 0.1 else 0))
    # Руны между кольцами: крошечные знаки из 2-3 пикселей.
    glyphs = [((0, 0), (0, -1), (1, -1)), ((0, 0), (1, 0), (1, -1)), ((0, 0), (0, -1), (-1, 0)),
              ((0, 0), (1, -1)), ((0, 0), (-1, -1), (1, -1)), ((0, 0), (0, -1))]
    g = rng(seed)
    for k in range(12):
        lit = t - (0.55 + k * 0.03)
        if lit < 0:
            continue
        a = TAU * k / 12 + 0.26
        x = SIGIL_W / 2 + rx * 0.83 * math.cos(a)
        y = SIGIL_H / 2 + rx * 0.83 * math.sin(a) * SQUASH
        tone = 5 if lit < 0.08 else min(hot, 4)
        for gx, gy in glyphs[g.integers(len(glyphs))]:
            c.force(x + gx, y + gy, tone)
    # Земля внутри разогревается: редкий дизеринг тёмного жара.
    if glow and t > 0.5:
        warm = (rho < rx * 0.62) & (bayer(SIGIL_W, SIGIL_H) < (t - 0.5) * 0.5)
        c.idx = np.where(warm & (c.idx < 0), 0 if t < 0.85 else 1, c.idx)
    return c


def gen_sigil():
    return sheet([[sigil_frame(f).image() for f in range(SIGIL_FRAMES)]], SIGIL_FRAMES)


BLAST_W, BLAST_H = 80, 104
BLAST_GROUND = 86
BLAST_FRAMES = 14


def blast_frame(f):
    """Взрыв Клейма: белая вспышка, огненный шар поднимается на ножке пламени и остывает в
    клубы дыма; у земли — юбка огня и ударная волна, во все стороны летят обломки."""
    c = Canvas(BLAST_W, BLAST_H, FIRE)
    xs, ys = grid(BLAST_W, BLAST_H)
    x = xs - BLAST_W / 2
    hgt = BLAST_GROUND - ys
    t = f / (BLAST_FRAMES - 1)
    turb = fbm(x * 0.16, (hgt - t * 40.0) * 0.14, t * 3.0, seed=5)
    fine = noise(x * 0.5, (hgt - t * 70.0) * 0.45, t * 6.0, seed=6)

    # Огненный шар: растёт и поднимается, край рвётся турбулентностью.
    rise = 6.0 + 44.0 * ease_out(t / 0.75)
    radius = 9.0 + 15.0 * ease_out(t / 0.45)
    d = np.hypot(x, (hgt - rise) * 1.1) / radius
    ball = 1.0 - d + (turb - 0.5) * 0.7 + (fine - 0.5) * 0.25
    # Ножка: столб от земли к шару, тает к концу.
    stem_w = (5.5 + 2.5 * turb) * (1.0 - 0.75 * t)
    stem = np.where((hgt > -1) & (hgt < rise), 1.0 - np.abs(x + (turb - 0.5) * 4) / stem_w, -1.0)
    stem = stem - 1.6 * ease_in((t - 0.35) / 0.45) - np.clip(1.0 - hgt / 6.0, 0, 1) * t
    # Юбка огня по земле в первой половине.
    rho, _ = ground_polar(BLAST_W, BLAST_H, BLAST_W / 2, BLAST_GROUND)
    skirt_r = 14.0 + 12.0 * ease_out(t / 0.4)
    skirt = np.where(hgt > -6, 1.0 - rho / skirt_r - np.clip(hgt, 0, None) / (10.0 * (1 - t) + 1) + (fine - 0.5) * 0.5,
                     -1.0) - t * 1.4
    field = np.maximum(np.maximum(ball, stem * 0.9), skirt * 0.55)
    # Температура: вначале шар раскалён добела, к концу остывает с краёв в дым.
    heat = field * (1.5 - 1.15 * t) + (1 - d) * 0.35 * (1 - t) - 0.05
    c.heat(heat, (0.0, 0.1, 0.25, 0.45, 0.68, 0.92), mask=field > 0.0, dither=0.1)

    # Вспышка в первые кадры: круг с лучами.
    if t < 0.1:
        flash_r = 10.0 + 6.0 * t / 0.1
        ang = np.arctan2(hgt - 6, x)
        spikes = 1.0 + 0.45 * np.maximum(np.cos(ang * 8), 0) ** 6
        flash = np.hypot(x, (hgt - 6) * 1.1) < flash_r * spikes
        c.idx = np.where(flash, np.maximum(c.idx, 5 if t < 0.08 else 4), c.idx)

    # Ударная волна по земле: рваное кольцо бежит и гаснет.
    ring_r = 18.0 + 20.0 * ease_out(t / 0.55)
    ring_noise = noise(np.arctan2((ys - BLAST_GROUND) / SQUASH, x) * 6.0, 0.0, t * 5.0, seed=9)
    ring = (np.abs(rho - ring_r) < 1.2 + ring_noise) & (t < 0.6) & (ring_noise > 0.25 + t * 0.8)
    c.idx = np.where(ring, np.maximum(c.idx, 4 - int(t * 6)), c.idx)

    # Обломки: баллистические дуги, раскалённые в начале.
    g = rng(77)
    for k in range(30):
        ang = g.uniform(-math.pi, 0.0)
        speed = g.uniform(30.0, 80.0)
        vx, vy = math.cos(ang) * speed, math.sin(ang) * speed * 1.25
        tt = t * 0.9
        px = BLAST_W / 2 + vx * tt
        py = BLAST_GROUND - 4 + vy * tt + 95.0 * tt * tt
        if py > BLAST_GROUND + 3:
            continue
        tone = 5 if tt < 0.15 else 4 if tt < 0.35 else 3 if tt < 0.55 else 1
        c.put(px, py, tone)
        if k % 3 == 0 and tt < 0.4:
            c.put(px - vx * 0.03, py - vy * 0.03, max(tone - 1, 0))

    # Дым: где шар остыл — клубы пепла, по шуму (не решёткой).
    img = c.image()
    smoke = (ball > -0.35) & (c.idx < 0) & (t > 0.3) & (fbm(x * 0.2 + 7, (hgt - t * 30) * 0.2, t * 2, seed=8)
                                                     > 0.42 + (1 - t) * 0.12 + (t - 0.6) * 0.35)
    if smoke.any():
        px = img.load()
        shade = fbm(x * 0.35, hgt * 0.35, t * 2, seed=12)
        for yy, xx in zip(*np.nonzero(smoke)):
            tone = ASH[2] if shade[yy, xx] > 0.58 else ASH[1] if shade[yy, xx] > 0.45 else ASH[0]
            px[int(xx), int(yy)] = tone + (255,)
    return img


def gen_blast():
    return sheet([[blast_frame(f) for f in range(BLAST_FRAMES)]], BLAST_FRAMES)


SCORCH_W, SCORCH_H = 52, 28


def gen_scorch():
    """Ожог: обугленное пятно с рваным краем + отдельно тлеющие трещины от центра."""
    rho, phi = ground_polar(SCORCH_W, SCORCH_H, SCORCH_W / 2, SCORCH_H / 2)
    edge = 16.0 + 3.5 * (fbm(np.cos(phi) * 2 + 3, np.sin(phi) * 2 + 3, 0.0, seed=21) - 0.5) * 2
    burn = 1.0 - rho / edge + (fbm(rho * 0.3, phi * 3.0, 0.0, seed=22) - 0.5) * 0.6
    char = Canvas(SCORCH_W, SCORCH_H, CHAR)
    char.heat(burn, (-0.05, 0.25, 0.6), mask=burn > -0.05 - 0.15 * bayer(SCORCH_W, SCORCH_H), dither=0.25)
    cracks = Canvas(SCORCH_W, SCORCH_H, FIRE)
    g = rng(23)
    for k in range(7):
        a = TAU * k / 7 + g.uniform(-0.3, 0.3)
        x, y = SCORCH_W / 2, SCORCH_H / 2
        length = g.uniform(10.0, 19.0)
        for s in range(int(length)):
            a += g.uniform(-0.45, 0.45)
            x += math.cos(a)
            y += math.sin(a) * SQUASH
            tone = 4 if s < length * 0.3 else 3 if s < length * 0.65 else 2
            cracks.force(x, y, tone)
    cracks.force(SCORCH_W / 2, SCORCH_H / 2, 5)
    return char.image(), cracks.image()


# ------------------------------------------------------------- Рывок сквозь пепел

TUFT_W, TUFT_H = 14, 18
TUFT_FRAMES = 8


def tuft_frame(f):
    """Языки пламени, пляшущие на земле следа: три языка разной высоты, кончики рвутся."""
    c = Canvas(TUFT_W, TUFT_H, FIRE)
    xs, ys = grid(TUFT_W, TUFT_H)
    p = f / TUFT_FRAMES
    ground = TUFT_H - 2.0
    hgt = ground - ys
    heat = np.full(xs.shape, -1.0)
    for k, (x0, h0, ph) in enumerate(((4.5, 9.0, 0.0), (8.0, 12.5, 0.37), (10.5, 7.0, 0.71))):
        h = h0 * (0.75 + 0.25 * math.sin(TAU * (p + ph)))
        sway = 1.6 * np.sin(TAU * (p * 2 + ph) + hgt * 0.35) * np.clip(hgt / h, 0, 1)
        width = 2.6 * (1 - np.clip(hgt / h, 0, 1)) ** 0.8 + 0.4
        tongue = 1.0 - np.abs(xs - x0 - sway) / width - np.clip(hgt / h, 0, 1) * 0.55
        heat = np.maximum(heat, np.where((hgt >= -1) & (hgt <= h + 1), tongue, -1.0))
    turb = noise(xs * 0.6, (hgt - p * 24) * 0.5, p * 8, seed=31)
    heat = heat + (turb - 0.5) * 0.45
    c.heat(heat, (0.0, 0.14, 0.3, 0.5, 0.7, 0.92), dither=0.15)
    # Искра над пламенем.
    c.put(7 + 3 * math.sin(TAU * p * 2), ground - 14 - 3 * p, 3)
    return c.image()


def gen_tuft():
    return sheet([[tuft_frame(f) for f in range(TUFT_FRAMES)]], TUFT_FRAMES)


# ------------------------------------------------------------- Исход

RAY_SIZE = 48
RAY_FRAMES = 4


def ray_frame(aim, f):
    """Копьё-душа: раскалённая добела голова в центре кадра, бирюзовое тело тянется назад
    широким пламенем и рвётся на конце; кромки мерцают."""
    c = Canvas(RAY_SIZE, RAY_SIZE, SOUL)
    xs, ys = grid(RAY_SIZE, RAY_SIZE)
    dx, dy = xs - RAY_SIZE / 2, ys - RAY_SIZE / 2
    along = dx * math.cos(aim) + dy * math.sin(aim)        # вперёд по полёту
    side = -dx * math.sin(aim) + dy * math.cos(aim)
    back = -along
    length = 21.0
    share = np.clip(back / length, 0, 1)
    head_d = np.hypot(np.where(back < 0, back * 1.3, back * 0.55), side)
    head = head_d < 3.4
    width = 3.4 * (1 - share) ** 0.6 + 0.6
    turb = noise(back * 0.4 - f * 1.8, side * 0.6, f * 0.9, seed=51)
    wobble = np.sin(back * 0.55 - f * TAU / RAY_FRAMES) * share * 1.4
    body = 1.0 - np.abs(side - wobble) / np.maximum(width + (turb - 0.5) * 2.0, 0.3)
    heat = np.where(back >= 0, body * (1.05 - share * 0.7) + (turb - 0.5) * 0.4, -1.0)
    heat = np.where(head, np.maximum(heat, 1.2 - head_d * 0.18), heat)
    heat = np.where((np.abs(side - wobble) < 0.9) & (back < length * 0.35), heat + 0.22, heat)
    c.heat(heat, (0.05, 0.2, 0.38, 0.58, 0.78, 1.0), mask=back > -4.0, dither=0.1)
    # Хвост рвётся на огоньки, отстающие от копья.
    g = rng(53 + f)
    for k in range(5):
        b = length + g.uniform(-1.0, 6.0)
        w = g.uniform(-2.5, 2.5)
        x = RAY_SIZE / 2 - b * math.cos(aim) - w * math.sin(aim)
        y = RAY_SIZE / 2 - b * math.sin(aim) + w * math.cos(aim)
        c.put(x, y, 3 if k < 2 else 2)
    return c.image()


def gen_ray():
    rows = [[ray_frame(TAU * v / ANGLES, f) for f in range(RAY_FRAMES)] for v in range(ANGLES)]
    return sheet(rows, RAY_FRAMES)


# ------------------------------------------------------------- душа

SOUL_W, SOUL_H = 16, 22
SOUL_FRAMES = 8


def soul_frame(f):
    """Призрачный огонёк: белое ядро, бирюзовое пламя, язычки на макушке колышутся,
    два тёмных глаза в ядре."""
    c = Canvas(SOUL_W, SOUL_H, SOUL)
    xs, ys = grid(SOUL_W, SOUL_H)
    p = f / SOUL_FRAMES
    cx, cy = SOUL_W / 2, SOUL_H - 7.0
    dx, dy = xs - cx, ys - cy
    up = np.clip(-dy / 12.0, 0, 1)
    sway = 1.8 * np.sin(TAU * p + up * 3.0) * up ** 1.3
    width = 5.0 * (1 - up) ** 0.8 + 0.4
    blob = 1.0 - np.hypot((dx - sway) / np.where(dy < 0, width, 5.0), np.where(dy > 0, dy / 4.5, 0.0))
    turb = noise(xs * 0.7, (ys + p * 14) * 0.55, p * 6, seed=61)
    heat = blob * 1.3 - up * 0.3 + (turb - 0.5) * 0.35
    c.heat(heat, (0.0, 0.12, 0.3, 0.5, 0.68, 0.86), dither=0.1)
    for ex in (-1.6, 1.4):
        c.force(cx + ex, cy - 0.5, 1)
    c.force(cx - 0.1, cy + 2.0, 2)
    return c.image()


def gen_soul():
    return sheet([[soul_frame(f) for f in range(SOUL_FRAMES)]], SOUL_FRAMES)


# ------------------------------------------------------------- удары и вспышки

HIT_SIZE = 36
HIT_FRAMES = 8


def swipe_hit_frame(sweep, f):
    """Разрез когтями по врагу: три косые огненные черты прорезаются за пару кадров,
    вспыхивают и осыпаются искрами."""
    c = Canvas(HIT_SIZE, HIT_SIZE, FIRE)
    xs, ys = grid(HIT_SIZE, HIT_SIZE)
    t = f / (HIT_FRAMES - 1)
    a = math.radians(-38.0 if sweep > 0 else 38.0)
    dx, dy = xs - HIT_SIZE / 2, ys - HIT_SIZE / 2
    along = dx * math.cos(a) + dy * math.sin(a)
    across = -dx * math.sin(a) + dy * math.cos(a)
    cut = 30.0 * ease_out(t / 0.28)
    heat = np.full(xs.shape, -1.0)
    for k in (-1, 0, 1):
        off = k * 5.0
        start = -15.0 + abs(k) * 2.0
        s = along - start
        line = 1.0 - np.abs(across - off - 0.08 * s * k) / (1.6 - t)
        inside = (s >= 0) & (s <= cut - abs(k) * 3.0)
        glow = line * (1.35 - t * 1.25) + 0.35 * np.clip(1 - np.abs(s - cut) / 6.0, 0, 1) * (1 - t)
        heat = np.where(inside, np.maximum(heat, glow), heat)
    if t < 0.3:
        flash = np.hypot(dx, dy) < 7.0 * (1 - t * 2.5) + 1.0
        heat = np.where(flash, 1.3, heat)
    c.heat(heat, (0.05, 0.2, 0.38, 0.56, 0.76, 0.98), dither=0.1)
    g = rng(91 + (sweep > 0))
    for k in range(14):
        ang = a + math.pi / 2 * (1 if g.random() < 0.5 else -1) + g.uniform(-0.6, 0.6)
        spd = g.uniform(10.0, 22.0)
        r0 = g.uniform(-10.0, 10.0)
        tt = t * 0.9
        x = HIT_SIZE / 2 + r0 * math.cos(a) + math.cos(ang) * spd * tt * 1.4
        y = HIT_SIZE / 2 + r0 * math.sin(a) + math.sin(ang) * spd * tt * 1.4 + 18 * tt * tt
        if tt > 0.05:
            c.put(x, y, 5 if tt < 0.25 else 4 if tt < 0.45 else 3 if tt < 0.7 else 1)
    return c.image()


def gen_swipe_hit():
    return sheet([[swipe_hit_frame(s, f) for f in range(HIT_FRAMES)] for s in (1, -1)], HIT_FRAMES)


IGNITE_W, IGNITE_H = 64, 44
IGNITE_GROUND = 32
IGNITE_FRAMES = 9


def ignite_frame(f, ramp=FIRE, seed=101):
    """Вспышка на земле: кольцо огня разбегается, из него рвутся вверх языки, в центре —
    белая вспышка; к концу — тлеющий пепельный круг."""
    c = Canvas(IGNITE_W, IGNITE_H, ramp)
    xs, ys = grid(IGNITE_W, IGNITE_H)
    t = f / (IGNITE_FRAMES - 1)
    r = 5.0 + 22.0 * ease_out(t / 0.7)
    heat = np.full(xs.shape, -1.0)
    for k in range(26):
        ang = TAU * k / 26
        bx = IGNITE_W / 2 + r * math.cos(ang)
        by = IGNITE_GROUND + r * math.sin(ang) * SQUASH
        hk = (9.0 + 5.0 * noise(np.array(k * 1.7), np.array(0.0), seed=seed)) * (1 - t) ** 1.2
        hgt = by - ys
        up = np.clip(hgt / max(hk, 0.5), 0, 1)
        width = 2.2 * (1 - up) + 0.4
        sway = math.sin(k * 2.1 + t * 9) * up * 1.2
        tongue = 1.0 - np.abs(xs - bx - sway) / width - up * 0.6
        heat = np.maximum(heat, np.where((hgt > -1.5) & (hgt < hk + 1), tongue, -1.0))
    rho, _ = ground_polar(IGNITE_W, IGNITE_H, IGNITE_W / 2, IGNITE_GROUND)
    band = 1.0 - np.abs(rho - r) / (2.5 * (1 - t) + 0.8)
    heat = np.maximum(heat, band * (1.1 - t))
    heat = heat * (1.25 - 0.7 * t) + (noise(xs * 0.5, ys * 0.5, t * 6, seed=seed + 1) - 0.5) * 0.3
    if t < 0.25:
        heat = np.where(rho < 9.0 * (1 - t * 3), 1.4, heat)
    c.heat(heat, (0.02, 0.16, 0.32, 0.5, 0.72, 0.95), dither=0.12)
    return c.image()


def gen_ignite():
    return sheet([[ignite_frame(f) for f in range(IGNITE_FRAMES)]], IGNITE_FRAMES)


STREAK_SIZE = 80
STREAK_FRAMES = 4


def streak_frame(aim, f):
    """Хвост кометы за телом в рывке: пламя тянется назад от центра кадра, рвётся и
    мерцает; в центре — пусто (там тело)."""
    c = Canvas(STREAK_SIZE, STREAK_SIZE, FIRE)
    xs, ys = grid(STREAK_SIZE, STREAK_SIZE)
    dx, dy = xs - STREAK_SIZE / 2, ys - STREAK_SIZE / 2
    along = dx * math.cos(aim) + dy * math.sin(aim)
    side = -dx * math.sin(aim) + dy * math.cos(aim)
    back = -along
    length = 36.0
    share = np.clip(back / length, 0, 1)
    turb = fbm(back * 0.22 - f * 1.3, side * 0.35, f * 0.8, seed=111)
    width = 9.0 * (1 - share) ** 0.7 + 1.0
    body = 1.0 - np.abs(side + np.sin(back * 0.3 - f * 1.6) * share * 2.0) / (width * (0.75 + 0.5 * turb))
    heat = np.where(back > -3, body * (1.25 - share * 1.0) + (turb - 0.5) * 0.45, -1.0)
    # Огонь гуще у кромки, к оси — раскалённая полоса.
    heat = np.where(np.abs(side) < 1.3, heat + 0.25 * (1 - share), heat)
    c.heat(heat, (0.04, 0.18, 0.34, 0.52, 0.72, 0.95), dither=0.12)
    return c.image()


def gen_streak():
    rows = [[streak_frame(TAU * v / ANGLES, f) for f in range(STREAK_FRAMES)] for v in range(ANGLES)]
    return sheet(rows, STREAK_FRAMES)


def gen_char_spot():
    """Выжженное пятно под языком пламени следа."""
    w, h = 18, 10
    rho, phi = ground_polar(w, h, w / 2, h / 2)
    edge = 7.5 + 1.5 * (fbm(np.cos(phi) * 2 + 1, np.sin(phi) * 2 + 1, 0.0, seed=121) - 0.5) * 2
    burn = 1.0 - rho / edge + (noise(rho * 0.6, phi * 2.0, seed=122) - 0.5) * 0.5
    c = Canvas(w, h, CHAR)
    c.heat(burn, (-0.05, 0.3, 0.65), mask=burn > -0.1 * bayer(w, h) - 0.05, dither=0.3)
    return c.image()


FLASH_SIZE = 96
FLASH_FRAMES = 7


def flash_frame(f):
    """Вспышка выплеска: звезда из лучей разной длины, белая в центре, остывает в багрянец.
    Без кольца: Исход — это сам Пожиратель и его души, кругов на нём нет."""
    c = Canvas(FLASH_SIZE, FLASH_SIZE, SOUL)
    xs, ys = grid(FLASH_SIZE, FLASH_SIZE)
    dx, dy = xs - FLASH_SIZE / 2, ys - FLASH_SIZE / 2
    r = np.hypot(dx, dy)
    ang = np.arctan2(dy, dx)
    t = f / (FLASH_FRAMES - 1)
    spikes = np.zeros_like(r)
    g = rng(151)
    for k in range(16):
        a = TAU * k / 16 + g.uniform(-0.1, 0.1)
        length = g.uniform(24.0, 46.0) * ease_out(t / 0.35 + 0.15)
        da = np.abs((ang - a + math.pi) % TAU - math.pi)
        spike = np.clip(1.0 - da * r / 1.6, 0, None) * np.clip(1.0 - r / length, 0, None)
        spikes = np.maximum(spikes, spike)
    core = 1.0 - r / (10.0 * (1 - t) + 2)
    heat = np.maximum(np.where(spikes > 0, spikes * 1.3, -1.0), core * 1.4) - t * 0.8
    c.heat(heat, (0.02, 0.15, 0.3, 0.5, 0.72, 0.95), dither=0.1)
    return c.image()


def gen_flash():
    return sheet([[flash_frame(f) for f in range(FLASH_FRAMES)]], FLASH_FRAMES)


BURST_SIZE = 40
BURST_FRAMES = 8


def soul_burst_frame(f):
    """Попадание копья-души: багровый взрыв клочьями, искры разлетаются."""
    c = Canvas(BURST_SIZE, BURST_SIZE, SOUL)
    xs, ys = grid(BURST_SIZE, BURST_SIZE)
    dx, dy = xs - BURST_SIZE / 2, ys - BURST_SIZE / 2
    r = np.hypot(dx, dy)
    ang = np.arctan2(dy, dx)
    t = f / (BURST_FRAMES - 1)
    rad = 3.0 + 8.0 * ease_out(t / 0.6)
    turb = fbm(np.cos(ang) * 2 + 3, np.sin(ang) * 2 + 3, t * 3, seed=161)
    shell = 1.0 - np.abs(r - rad * (0.75 + 0.5 * turb)) / (2.4 * (1 - t) + 0.7)
    core = np.clip(1.0 - r / (rad * 0.8), 0, None) * (1.3 - t * 2.2)
    heat = np.maximum(shell * (1.3 - t * 0.9), core)
    heat = np.where((shell <= 0) & (core <= 0), -1.0, heat)
    c.heat(heat, (0.14, 0.24, 0.38, 0.54, 0.72, 0.95), dither=0.08)
    g = rng(162)
    for k in range(12):
        a = g.uniform(0, TAU)
        d = rad * 1.1 + g.uniform(2.0, 7.0) * t
        c.put(BURST_SIZE / 2 + d * math.cos(a), BURST_SIZE / 2 + d * math.sin(a) - 4 * t, 4 if t < 0.4 else 2)
    return c.image()


def gen_soul_burst():
    return sheet([[soul_burst_frame(f) for f in range(BURST_FRAMES)]], BURST_FRAMES)


# ------------------------------------------------------------- вывод


def save(img, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    return path


def main():
    outputs = {
        "flame_swipe/flame_swipe_sheet.png": gen_swipe(),
        "brand/brand_sigil.png": gen_sigil(),
        "brand/brand_blast.png": gen_blast(),
        "ash_dash/ash_flame.png": gen_tuft(),
        "exodus/exodus_ray.png": gen_ray(),
        "soul/soul.png": gen_soul(),
        "flame_swipe/swipe_hit.png": gen_swipe_hit(),
        "ash_dash/ignite.png": gen_ignite(),
        "ash_dash/dash_streak.png": gen_streak(),
        "ash_dash/char_spot.png": gen_char_spot(),
        "exodus/release_flash.png": gen_flash(),
        "exodus/soul_burst.png": gen_soul_burst(),
    }
    char, cracks = gen_scorch()
    outputs["brand/brand_scorch.png"] = char
    outputs["brand/brand_scorch_cracks.png"] = cracks
    for name, img in outputs.items():
        save(img, OUT / name)
    if "--preview" in sys.argv:
        out = Path(sys.argv[sys.argv.index("--preview") + 1])
        out.mkdir(parents=True, exist_ok=True)
        for name, img in outputs.items():
            bg = Image.new("RGBA", img.size, (112, 136, 92, 255))
            bg.alpha_composite(img)
            scale = 6 if img.width * 6 <= 4000 else max(1, 4000 // img.width)
            bg.resize((img.width * scale, img.height * scale), Image.NEAREST).save(
                out / name.replace("/", "__"))
    print("wrote", OUT)


if __name__ == "__main__":
    main()
