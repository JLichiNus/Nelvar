"""Генератор спрайтов Застывшего — ледяного Странника (GDD §2.5).

Элементаль-фехтовальщик из кристаллов, которые ничем не связаны и парят с просветами. Ядро —
грудь и голова разом: высокий гранёный кристалл, на тёмной грани спереди светятся глаза, в
груди — зелёный камень. С плеч остриями вверх торчат кристаллы; рук нет — с плеч свисают
два длинных ледяных клинка. Ног нет: под ядром вьётся хвост северного сияния, от зелёного к
фиолетовому, вокруг него — искры. Рост — как у Пожирателя. Тени и пятна под ним в листах нет:
тень на земле рисует игра.

Как у Ваятеля, X направлен вперёд, Y вверх, Z вправо; те же 24 ракурса и проекция. Грани
рисуются по нормалям с z-буфером на сетке дизайн-единиц, блок 2×2 даёт пиксель; тёмная
кромка ложится там, где ближняя деталь перекрывает дальнюю. Единица модели — полпикселя
спрайта (UNIT дизайн-единиц).

Кадр 40×40, точка на земле (20, 36). Строка листа — ракурс, столбец — кадр.

Анимации (кадры и скорость — FRAMES, FPS; NelvarFrostboundBody знает их же):
  idle     парит, покачивается, хвост вьётся
  move     идёт туда, куда смотрит: ядро подаётся вперёд, клинки и хвост отстают
  move_b   пятится: откинулся назад, хвост и клинки уходят вперёд
  move_l   идёт влево от взгляда: кренится влево, хвост уходит вправо (move_r — зеркально)
  tilt     наклон между idle и move: кадр — доля наклона (TILT), игра выбирает кадр сама,
           пока он разгоняется или тормозит, — наклон не прыгает; tilt_b, tilt_l, tilt_r —
           то же к move_b, move_l, move_r
  slash_r  Удар клинком (ЛКМ) правым: замах сбоку-сзади, рубит наискось вперёд
  slash_l  то же левым
  spin     Круговой разрез (ПКМ): клинки в стороны, полный оборот
  slide    Скольжение (Shift): низко подался вперёд, клинки назад
  tomb     Ледяная гробница (R): клинки вскинуты, затем оба выброшены вперёд
  hurt     отдача: качнулся назад, кристаллы разошлись
  death    свет глаз гаснет, кристаллы падают грудой льда

    python3 tools/gen_frostbound_sprites.py
    python3 tools/gen_frostbound_sprites.py --preview FILE
    python3 tools/gen_frostbound_sprites.py --preview-only FILE --anims=idle,move
"""

import argparse
import math
from dataclasses import dataclass, fields, replace
from pathlib import Path

import numpy as np
from PIL import Image

from gen_sculptor_sprites import (
    CX as SCULPTOR_CX,
    GROUND as SCULPTOR_GROUND,
    GROUND_SQUASH,
    K,
    LIGHT,
    ROOT,
    SCALE as SCULPTOR_SCALE,
    VIEWS,
    Scene as SculptorScene,
    _add,
    _cross,
    _dot,
    _lerp,
    _sub,
    _unit,
    wave,
)

OUT_DIR = ROOT / "player" / "frostbound" / "sprites"
W, H = 40, 40
DW, DH = W * K, H * K
CX, GROUND = DW / 2, DH - 8
# Дизайн-единиц на единицу модели (у Ваятеля — SCULPTOR_SCALE).
UNIT = 1.0
FRAMES = {"idle": 12, "move": 12, "move_b": 12, "move_l": 12, "move_r": 12,
          "tilt": 4, "tilt_b": 4, "tilt_l": 4, "tilt_r": 4, "slash_r": 5, "slash_l": 5, "spin": 6, "slide": 5, "tomb": 6,
          "hurt": 4, "death": 12}
FPS = {"idle": 8, "move": 10, "move_b": 10, "move_l": 10, "move_r": 10,
       "tilt": 1, "tilt_b": 1, "tilt_l": 1, "tilt_r": 1, "slash_r": 18, "slash_l": 18, "spin": 20, "slide": 25, "tomb": 18,
       "hurt": 16, "death": 10}
LOOPS = {"idle", "move", "move_b", "move_l", "move_r"}
# Доли наклона кадров tilt: от покоя (0) к ходьбе (1), концы — сами idle и move.
TILT = (0.2, 0.4, 0.6, 0.8)

ICE, DEEP, VOID, AURORA, VIOLET = range(5)
RAMPS = np.array([
    [(34, 62, 124), (66, 116, 188), (120, 176, 230), (180, 222, 250), (236, 249, 255)],   # лёд
    [(18, 32, 76), (28, 50, 108), (40, 70, 140), (58, 96, 170), (84, 126, 196)],         # глубина
    [(10, 18, 46)] * 5,                                                                    # грань лица
    [(20, 70, 100), (36, 120, 140), (60, 190, 170), (130, 240, 190), (210, 255, 230)],   # сияние
    [(50, 30, 100), (84, 50, 150), (140, 90, 210), (190, 150, 240), (230, 210, 255)],    # фиолет
], dtype=np.uint8)
EDGE_TONE = np.array([1, 0, 0, 1, 1])
OUTLINE = (14, 22, 52)
EYE = (236, 255, 252)
EYE_DIM = (110, 160, 200)
GLINT = (250, 255, 255)
EDGE_DEPTH = 3.0
SPARKS = ((216, 255, 232), (232, 214, 255))

# Всё тело парит на столько над землёй; торс наклоняется вокруг PIVOT.
HOVER, PIVOT = 6.0, 24.0
# Откуда свисают клинки (в координатах торса в покое) и их длина.
BLADE_ROOT = (0.5, 31.0, 13.5)
BLADE_LENGTH = 26.0
BLADE_PROFILE = ((0, 0.9), (0.1, 2.3), (0.55, 2.0), (0.85, 1.2), (1, 0))

_YS, _XS = np.mgrid[0:DH, 0:DW] + 0.5


class Scene:
    """Буфер глубины граней. Проекция и направление света взяты у Ваятеля."""

    def __init__(self, view):
        angle = math.tau * view / VIEWS
        self.c, self.s = math.cos(angle), math.sin(angle)
        self.depth = np.full((DH, DW), -np.inf)
        self.tone = np.zeros((DH, DW), dtype=np.uint8)
        self.mat = np.zeros((DH, DW), dtype=np.uint8)
        self.details = []

    def project(self, point):
        x, y, depth = SculptorScene.project(self, point)
        k = UNIT / SCULPTOR_SCALE
        return CX + (x - SCULPTOR_CX) * k, GROUND + (y - SCULPTOR_GROUND) * k, depth * k

    def face(self, points, inside, shade, min_tone, mat):
        a, b, c = points[:3]
        ab, ac = _sub(b, a), _sub(c, a)
        normal = _unit(_cross(ab, ac))
        if _dot(normal, _sub(inside, a)) > 0:
            normal = tuple(-v for v in normal)
        if normal[2] <= 0.0001:
            return None
        light = _dot(normal, LIGHT)
        tone = max(min_tone, int(np.searchsorted((-0.16, 0.26, 0.65, 1.04), light + shade)))
        x0 = max(0, math.floor(min(p[0] for p in points)))
        x1 = min(DW, math.ceil(max(p[0] for p in points)))
        y0 = max(0, math.floor(min(p[1] for p in points)))
        y1 = min(DH, math.ceil(max(p[1] for p in points)))
        if x0 >= x1 or y0 >= y1:
            return None
        region = np.s_[y0:y1, x0:x1]
        xs, ys = _XS[region], _YS[region]
        hit = np.ones(xs.shape, dtype=bool)
        winding = math.copysign(1, ab[0] * ac[1] - ab[1] * ac[0])
        for p, q in zip(points, points[1:] + points[:1]):
            hit &= winding * ((q[0] - p[0]) * (ys - p[1]) - (q[1] - p[1]) * (xs - p[0])) >= -1e-7
        depth = a[2] - (normal[0] * (xs - a[0]) + normal[1] * (ys - a[1])) / normal[2]
        win = hit & (depth > self.depth[region])
        self.depth[region][win] = depth[win]
        self.tone[region][win] = tone
        self.mat[region][win] = mat
        return tone

    def detail(self, point, color, tolerance=1.3):
        self.details.append((*self.project(point), color, tolerance))

    def render(self):
        def blocks(a):
            return a.reshape(H, K, W, K).transpose(0, 2, 1, 3).reshape(H, W, K * K)

        depth = blocks(self.depth)
        solid = np.isfinite(depth).sum(axis=-1) >= 2
        front = depth.argmax(axis=-1)[..., None]
        near = np.take_along_axis(depth, front, axis=-1)[..., 0]
        tones = np.take_along_axis(blocks(self.tone), front, axis=-1)[..., 0]
        mats = np.take_along_axis(blocks(self.mat), front, axis=-1)[..., 0]

        near = np.where(solid, near, -np.inf)
        padded = np.pad(near, 1, constant_values=-np.inf)
        behind = np.zeros_like(solid)
        for neighbour in (padded[:-2, 1:-1], padded[2:, 1:-1], padded[1:-1, :-2], padded[1:-1, 2:]):
            behind |= neighbour > near + EDGE_DEPTH
        behind &= solid & (mats != VOID)
        tones = np.where(behind, np.minimum(tones, EDGE_TONE[mats]), tones)

        pad = np.pad(solid, 1)
        adjacent = pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
        edge = adjacent & ~solid

        pixels = np.zeros((H, W, 4), dtype=np.uint8)
        pixels[edge] = OUTLINE + (255,)
        pixels[solid, :3] = RAMPS[mats[solid], tones[solid]]
        pixels[solid, 3] = 255
        for sx, sy, d, color, tolerance in self.details:
            x, y = math.floor(sx), math.floor(sy)
            if 0 <= x < DW and 0 <= y < DH and solid[y // K, x // K] and self.depth[y, x] <= d + tolerance:
                pixels[y // K, x // K, :3] = color
        return Image.fromarray(pixels)


class Figure:
    """Кристаллы из колец граней. Каждый может разойтись (spread) и упасть отдельно."""

    def __init__(self, scene, pose, phase, center):
        self.scene, self.pose, self.phase, self.center = scene, pose, phase, center
        self.count = 0

    def crystal(self, start, end, profile, mat=ICE, *, sides=6, width=1.0, twist=0.0, shade=0.0,
                shine=False, min_tone=0, loose=True, flat=None):
        """Огранённый стержень от start к end; радиусы колец вдоль оси, 0 — остриё.
        flat — направление, вдоль которого стержень сплющен в width раз (клинок).
        loose — деталь расходится с остальными (spread) и падает в смерти."""
        axis = _unit(_sub(end, start))
        if flat is not None:
            ref = flat
        else:
            ref = (1, 0, 0) if abs(axis[1]) > 0.82 else (0, 1, 0)
        across = _unit(_add(ref, axis, -_dot(ref, axis)))
        side = _cross(axis, across)
        rings = []
        for t, radius in profile:
            center = _lerp(start, end, t)
            rings.append([_add(_add(center, across, radius * math.cos(a) * width), side, radius * math.sin(a))
                          for a in (math.tau * j / sides + twist for j in range(sides))])
        index = self.count
        self.count += 1
        middle = tuple(np.mean([p for ring in rings for p in ring], axis=0))
        if loose and self.pose.spread:
            away = _sub(middle, self.center)
            push = _add(_lerp((0, 0, 0), _unit(away), self.pose.spread * (3.0 + 2.5 * ((index * 0.618) % 1))),
                        (0.0, self.pose.spread * 1.0, 0.0))
            rings = [[_add(p, push) for p in ring] for ring in rings]
            middle = _add(middle, push)
        if loose and self.pose.breakup:
            rings = self.fall(rings, middle, index)
            middle = tuple(np.mean([p for ring in rings for p in ring], axis=0))
        self.loft(rings, middle, mat, shade, shine, min_tone, index)

    def loft(self, rings, middle, mat, shade, shine, min_tone, index):
        sc = self.scene
        sides = len(rings[0])
        projected = [[sc.project(p) for p in ring] for ring in rings]
        inside = sc.project(middle)
        for layer, (lower, upper_ring) in enumerate(zip(projected, projected[1:])):
            for j in range(sides):
                k = (j + 1) % sides
                face = tuple(dict.fromkeys((lower[j], lower[k], upper_ring[k], upper_ring[j])))
                if len(face) < 3:
                    continue
                tone = sc.face(face, inside, shade, min_tone, mat)
                if shine and tone is not None and tone >= 3 and (j + index) % 2 == 0:
                    t = (self.phase + j / sides + index * 0.19) % 1
                    if 0.2 < t < 0.6:
                        point = _lerp(_lerp(rings[layer][j], rings[layer][k], 0.3),
                                      _lerp(rings[layer + 1][j], rings[layer + 1][k], 0.3), t)
                        sc.detail(point, GLINT, 0.7)
        for ring in (projected[0], projected[-1]):
            if len(set(ring)) >= 3:
                sc.face(tuple(dict.fromkeys(ring)), inside, shade, min_tone, mat)

    def fall(self, rings, center, index):
        angle = index * 2.39996
        spread = 2.0 + 6.0 * ((index * 0.618) % 1)
        radial = (math.cos(angle), 0.0, math.sin(angle))
        turn = _cross((0.0, 1.0, 0.0), radial)
        delay = min(center[1] / 90, 0.4)
        t = min(1.0, max(0.0, (self.pose.breakup - delay) / (1 - delay)))
        spin = t * (1.1 + 0.45 * ((index * 0.37) % 1))
        c, s = math.cos(spin), math.sin(spin)
        rotated = []
        for ring in rings:
            points = []
            for point in ring:
                v = _sub(point, center)
                points.append(_add(_add(_add((0, 0, 0), v, c), _cross(turn, v), s), turn,
                                   _dot(turn, v) * (1 - c)))
            rotated.append(points)
        x = center[0] + (radial[0] * spread - center[0] * 0.5) * t
        z = center[2] + (radial[2] * spread - center[2] * 0.5) * t
        floor = max(-p[1] + t * max(0.0, GROUND_SQUASH * math.hypot(x + p[0], z + p[2]) - 1.0)
                    for ring in rotated for p in ring)
        y = max(floor, center[1] + (floor + (index % 3) * 0.5 - center[1]) * t * t
                + math.sin(math.pi * t) * 1.5)
        return [[_add(p, (x, y, z)) for p in ring] for ring in rotated]


@dataclass
class Pose:
    lean: float = 0.06            # наклон торса вперёд, рад
    roll: float = 0.0             # крен вбок: + — вправо
    bob: float = 0.0              # всё тело выше (+)
    yaw: float = 0.0              # поворот торса: + уводит правое плечо назад
    raise_: float = 0.0           # наплечные кристаллы взмыли вверх
    trail: float = 0.0            # хвост отстаёт на ходу (− — уходит вперёд)
    trail_side: float = 0.0       # хвост уходит влево (+) — когда он идёт вправо
    blade_r: tuple = (0.06, -1.0, 0.2)   # куда смотрит клинок (координаты торса)
    blade_l: tuple = (0.06, -1.0, -0.2)
    glow: float = 0.8
    sway: float = 0.0             # фаза извива хвоста
    spread: float = 0.0           # кристаллы разошлись (отдача)
    breakup: float = 0.0


def _mix(a, b, t):
    if isinstance(a, tuple):
        return tuple(_mix(x, y, t) for x, y in zip(a, b))
    return a + (b - a) * t


def blend(a, b, t):
    return Pose(**{f.name: _mix(getattr(a, f.name), getattr(b, f.name), t) for f in fields(Pose)})


def upper(pose, point):
    """Точка торса в покое -> точка модели: поворот, наклон и крен вокруг PIVOT, парение."""
    x, y, z = point
    c, s = math.cos(pose.yaw), math.sin(pose.yaw)
    x, z = x * c - z * s, x * s + z * c
    c, s = math.cos(pose.lean), math.sin(pose.lean)
    y -= PIVOT
    x, y = x * c + y * s, y * c - x * s
    c, s = math.cos(pose.roll), math.sin(pose.roll)
    y, z = y * c - z * s, z * c + y * s
    return x, PIVOT + HOVER + pose.bob + y, z


def blade(pose, sign):
    """Корень и остриё клинка одной руки (координаты модели) и его плоскость."""
    direction = pose.blade_r if sign > 0 else pose.blade_l
    root = (BLADE_ROOT[0], BLADE_ROOT[1], BLADE_ROOT[2] * sign)
    axis = _unit(direction)
    tip = _add(root, axis, BLADE_LENGTH)
    # Плашмя клинок смотрит наружу, вбок от тела, — к зрителю его видно ребром или плоскостью.
    outward = _unit(_cross(axis, (0.0, 0.0, 1.0)) if abs(axis[2]) < 0.9 else (1.0, 0.0, 0.0))
    return upper(pose, root), upper(pose, tip), _sub(upper(pose, outward), upper(pose, (0, 0, 0)))


def tail_points(pose, phase):
    """Хвост сияния: точки от ядра вниз, извиваются и отстают на ходу."""
    points = []
    count = 9
    for i in range(count):
        t = i / (count - 1)
        sway = math.sin(math.tau * (pose.sway - t * 0.55)) * 3.2 * t
        back = -pose.trail * 7.0 * t * t
        side = sway * 0.9 - pose.trail_side * 7.0 * t * t
        y = 16.0 - t * 14.5
        points.append((back + sway * 0.4, y, side))
    return points


def figure(view, pose, phase):
    sc = Scene(view)
    core_center = upper(pose, (0.0, 30.0, 0.0))
    fig = Figure(sc, pose, phase, core_center)

    def up(point):
        return upper(pose, point)

    # Хвост сияния: от ядра вниз, сначала лёд, потом зелень, внизу фиолет.
    tail = [up(p) for p in tail_points(pose, phase)]
    radii = (4.6, 4.2, 3.8, 3.3, 2.8, 2.3, 1.8, 1.2, 0.6)
    for i, (a, b) in enumerate(zip(tail, tail[1:])):
        mat = ICE if i == 0 else AURORA if i < 4 else VIOLET
        fig.crystal(a, b, ((0, radii[i]), (1, radii[i + 1])), mat, sides=5, twist=0.4 * i, shade=0.12,
                    min_tone=1 if mat != ICE else 0)
    # Искры у хвоста: крошечные кристаллы, кружат вокруг.
    for k in range(3):
        a = math.tau * (phase + k / 3) + pose.sway
        center = (5.5 * math.cos(a) + tail[4][0] * 0.0, 7.0 + 4.0 * k + math.sin(2 * a) * 1.2, 5.5 * math.sin(a))
        fig.crystal(up(_add(center, (0, -0.8, 0))), up(_add(center, (0, 0.8, 0))), ((0, 0), (0.5, 0.9), (1, 0)),
                    AURORA if k != 1 else VIOLET, sides=4, min_tone=3)

    # Ядро: грудь и голова — один высокий кристалл, остриём вверх.
    fig.crystal(up((0.0, 15.0, 0.0)), up((0.4, 43.0, 0.0)), ((0, 0.8), (0.3, 5.0), (0.6, 7.0), (0.82, 5.6), (1, 0)),
                sides=6, width=0.85, twist=0.3, shine=True)
    # Камень в груди.
    fig.crystal(up((3.6, 24.0, 0.0)), up((6.4, 24.0, 0.0)), ((0, 2.0), (0.6, 1.9), (1, 0.8)), AURORA,
                sides=5, width=1.4, min_tone=3)
    # Грань лица: тёмная линза спереди, на ней — глаза.
    facing = sc.project(up((1, 33, 0)))[2] - sc.project(up((0, 33, 0)))[2]
    if facing > -0.2 and pose.breakup < 0.3:
        fig.crystal(up((3.0, 34.0, 0.0)), up((7.0, 33.8, 0.0)), ((0, 4.4), (0.7, 4.4), (1, 3.8)), VOID,
                    sides=6, width=0.7, twist=0.52, loose=False)
        eye = _lerp(EYE_DIM, EYE, min(1.0, max(0.0, pose.glow)))
        if pose.glow > 0.05:
            for z in (2.2, -2.2):
                sc.detail(up((7.3, 34.3, z)), eye, 2.5)

    # Наплечные кристаллы: остриями вверх и в стороны.
    for sign in (1, -1):
        rise = pose.raise_ * 4.0
        fig.crystal(up((-0.5, 35.0, 6.5 * sign)), up((-1.5, 47.0 + rise, 12.5 * sign)),
                    ((0, 1.2), (0.3, 2.4), (1, 0)), sides=5, twist=0.35 * sign, shine=True)

    # Клинки: свисают с плеч, без рук.
    for sign in (1, -1):
        root, tip, flat = blade(pose, sign)
        fig.crystal(root, tip, BLADE_PROFILE, sides=4, width=0.45, twist=0.0, shine=True, flat=flat)
    return sc.render()


# --- Позы ---

REST = Pose()
MOVE = replace(REST, lean=0.26, trail=1.0, blade_r=(-0.12, -1.0, 0.24), blade_l=(-0.12, -1.0, -0.24))
# Пятится: откинут назад, хвост и клинки уходят вперёд.
MOVE_B = replace(REST, lean=-0.2, trail=-0.8, blade_r=(0.3, -1.0, 0.24), blade_l=(0.3, -1.0, -0.24))
# Идёт вправо от взгляда: крен вправо, хвост и клинки уходят влево.
MOVE_R = replace(REST, roll=0.22, trail_side=0.9, blade_r=(0.06, -1.0, 0.0), blade_l=(0.06, -1.0, -0.42))
# Удар правым: замах сбоку-сзади, удар наискось вперёд-влево, проводка.
WIND_R = replace(REST, lean=-0.02, yaw=0.35, blade_r=(-0.5, 0.35, 1.0))
CUT_R = replace(REST, lean=0.22, yaw=-0.25, blade_r=(1.0, -0.15, 0.35))
FOLLOW_R = replace(REST, lean=0.18, yaw=-0.45, blade_r=(0.55, -0.45, -0.9))
SPIN = replace(REST, lean=0.12, blade_r=(0.25, -0.1, 1.0), blade_l=(0.25, -0.1, -1.0), glow=1.0)
SLIDE = replace(REST, lean=0.55, bob=-1.5, trail=1.6, blade_r=(-0.9, -0.55, 0.3), blade_l=(-0.9, -0.55, -0.3),
                glow=1.0)
RAISE = replace(REST, lean=-0.15, raise_=1.0, blade_r=(0.15, 1.0, 0.35), blade_l=(0.15, 1.0, -0.35), glow=1.0)
THRUST = replace(REST, lean=0.32, raise_=0.3, blade_r=(1.0, -0.08, -0.12), blade_l=(1.0, -0.08, 0.12), glow=1.0)
RECOIL = replace(REST, lean=-0.24, yaw=0.14, spread=0.35, blade_r=(-0.3, -1.0, 0.4), blade_l=(-0.2, -1.0, -0.4),
                 glow=0.5)


def mirror(pose):
    def flip(p):
        return p[0], p[1], -p[2]

    return replace(pose, yaw=-pose.yaw, roll=-pose.roll, trail_side=-pose.trail_side,
                   blade_l=flip(pose.blade_r), blade_r=flip(pose.blade_l))


MOVES = {"move": MOVE, "move_b": MOVE_B, "move_r": MOVE_R, "move_l": mirror(MOVE_R)}


def pose_at(name, i):
    phase = i / FRAMES[name]
    if name == "idle":
        return replace(REST, bob=wave(phase, 0.0, 1.0), lean=REST.lean + wave(phase, 0.25, 0.02),
                       glow=REST.glow + wave(phase, 0.0, 0.15), sway=phase,
                       blade_r=_add(REST.blade_r, (0.0, 0.0, wave(phase, 0.15, 0.05))),
                       blade_l=_add(REST.blade_l, (0.0, 0.0, wave(phase, 0.35, -0.05))))
    if name in MOVES:
        base = MOVES[name]
        return replace(base, bob=wave(phase * 2, 0.0, 0.7), sway=phase * 2,
                       blade_r=_add(base.blade_r, (wave(phase, 0.0, 0.12), 0.0, 0.0)),
                       blade_l=_add(base.blade_l, (wave(phase, 0.5, 0.12), 0.0, 0.0)))
    if name.startswith("tilt"):
        return blend(REST, MOVES["move" + name[4:]], TILT[i])
    if name in ("slash_r", "slash_l"):
        pose = (WIND_R, CUT_R, FOLLOW_R, blend(FOLLOW_R, REST, 0.5), blend(FOLLOW_R, REST, 0.85))[i]
        pose = replace(pose, sway=phase)
        return pose if name == "slash_r" else mirror(pose)
    if name == "spin":
        return replace(SPIN, yaw=-math.tau * i / FRAMES[name], sway=phase, bob=0.5)
    if name == "slide":
        return replace(blend(REST, SLIDE, (0.6, 1.0, 1.0, 0.8, 0.4)[i]), sway=phase)
    if name == "tomb":
        if i < 3:
            return replace(blend(REST, RAISE, (0.45, 0.85, 1.0)[i]), sway=phase)
        return replace(blend(THRUST, REST, (0.0, 0.25, 0.6)[i - 3]), sway=phase)
    if name == "hurt":
        return replace(blend(REST, RECOIL, (0.75, 1.0, 0.5, 0.15)[i]), sway=phase)
    stagger = blend(REST, RECOIL, (0.5, 0.8, 1.0, 0.7)[min(i, 3)])
    return replace(stagger, glow=max(0.0, 0.45 - i * 0.1), spread=0.0,
                   breakup=(0, 0, 0, 0, 0.29, 0.47, 0.62, 0.75, 0.85, 0.93, 0.98, 1)[i])


def frame(name, view, i):
    phase = i / FRAMES[name] if name in LOOPS else (i * 0.09) % 1
    return figure(view, pose_at(name, i), phase)


def sheet(name):
    img = Image.new("RGBA", (W * FRAMES[name], H * VIEWS))
    for view in range(VIEWS):
        for i in range(FRAMES[name]):
            img.paste(frame(name, view, i), (i * W, view * H))
    return img


def write_preview(path, names, views=(0, 3, 6, 9, 12, 18), zoom=4):
    cols = max(FRAMES[name] for name in names)
    rows = [(name, view) for name in names for view in views]
    img = Image.new("RGBA", ((W + 2) * cols, (H + 2) * len(rows)), (57, 60, 70, 255))
    for row, (name, view) in enumerate(rows):
        for i in range(FRAMES[name]):
            img.alpha_composite(frame(name, view, i), (i * (W + 2) + 1, row * (H + 2) + 1))
    path.parent.mkdir(parents=True, exist_ok=True)
    img.resize((img.width * zoom, img.height * zoom), Image.Resampling.NEAREST).save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    preview = parser.add_mutually_exclusive_group()
    preview.add_argument("--preview", type=Path)
    preview.add_argument("--preview-only", type=Path)
    parser.add_argument("--anims", default=",".join(FRAMES))
    args = parser.parse_args()
    names = args.anims.split(",")
    for name in names:
        if name not in FRAMES:
            parser.error(f"неизвестная анимация: {name}")

    if not args.preview_only:
        OUT_DIR.mkdir(parents=True, exist_ok=True)
        for name in names:
            sheet(name).save(OUT_DIR / f"frostbound_{name}.png", optimize=True)
            print(f"wrote frostbound_{name}.png", flush=True)
    if args.preview or args.preview_only:
        write_preview(args.preview or args.preview_only, names)


if __name__ == "__main__":
    main()
