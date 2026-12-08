"""Генератор спрайтов Ваятеля — земляного Странника (GDD §2.4).

Элементаль земли, живой обвал: глыбы песчаника, которые держит вместе только воля. Ног нет:
всё тело парит над землёй, ниже груди оно сходит на нет стопкой всё меньших камней, вокруг
которой кружат камешки; под ним на земле — тень. Массивная грудь, широкие плечи с каменными зубцами и мхом, маленькая
голова, вжатая в плечи, с зелёно-золотыми глазами. Руки — отдельные глыбы: плечо,
огромное предплечье в корневой обмотке со светом, кулак больше головы. Глыбы стягивают
корни-жилы; в щелях груди светится тот же свет. Оружия нет: Молот — два сцепленных кулака.
Силуэт — широкая низкая пирамида (Вихрь и Пожиратель — высокие, сужаются книзу).

Модель объёмная, как у Пожирателя (gen_devourer_sprites.py): шары в координатах
персонажа, каждый кадр в VIEWS ракурсах (поворот вокруг вертикали и вид игры сверху под
углом: глубина по земле сжата в GROUND_SQUASH раз), z-буфер, свет по нормалям шаров,
5-тоновые рампы материалов, крупный пиксель (пиксель спрайта = блок 2x2 дизайн-единиц),
контур. Свет, мох и трещины — точки на поверхности: видны, только если их ничто не
закрывает. Руки ставятся обратной кинематикой (ik()); кулак, которому не хватает руки,
отрывается от неё и тянется на корне.

Каждая глыба — своя группа (Figure.ball(…, group)): группа целиком расходится от тела, когда
поза «рыхлая» (loose — Твердь: стоя он сжат, на ходу глыбы расходятся и качаются каждая
сама по себе), и целиком падает на землю при смерти (crumble). Корни-жилы натянуты между
группами, рвутся при смерти.

Координаты модели — дизайн-единицы (2 = пиксель спрайта): X — вперёд, Y — вверх от
земли, Z — вправо от персонажа. Ракурс v смотрит на земле под углом 360 / VIEWS * v от
«вправо по экрану» по часовой стрелке (VIEWS / 4 — вниз, к камере). Зеркал нет.

Анимации (кадры и скорость — FRAMES, FPS; NelvarSculptorBody знает их же):
  idle     ожидание: сжат (Твердь), дышит, парящие камни под грудью покачиваются
  move     ход: глыбы разошлись и качаются, торс подаётся вперёд толчками, кулаки
           качаются
  hammer   Молот (ЛКМ): кулаки сцепляются над головой и обрушиваются вперёд, вытягиваясь
           на корнях, на 5-м кадре (0.33 с)
  spikes   Гряда шипов (ПКМ): заносит правый кулак и вгоняет его в землю на 4-м кадре
  roots    Корни (Shift): левая ладонь у земли, тянет вверх — за ней из земли идут корни
  palisade Частокол (R), стойка: опускается к земле, руки вверх, вокруг поднимаются глыбы
           (держит последний кадр)
  palisade_release  оба кулака в землю, глыбы падают
  hurt     отдача: качнулся назад, глыбы вздрогнули и разошлись
  death    шатается, корни рвутся, свет гаснет, осыпается грудой на землю

Пишет по листу на анимацию — player/sculptor/sprites/sculptor_<имя>.png: строка —
ракурс, столбец — кадр. SpriteFrames собирает из них игра (NelvarSculptorBody.frames()).

Запуск из корня проекта:
    python3 tools/gen_sculptor_sprites.py
    python3 tools/gen_sculptor_sprites.py --preview FILE      # ещё и лист ракурсов x4
    python3 tools/gen_sculptor_sprites.py --preview-only FILE --anims=idle,move
"""

import math
import sys
from dataclasses import dataclass, fields, replace
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "player" / "sculptor" / "sprites"

# Дизайн-сетка кадра и крупный пиксель.
DW, DH = 88, 96
K = 2
W, H = DW // K, DH // K
# Точка на земле под персонажем — в дизайн-единицах кадра.
CX, GROUND = 44.0, 92.0
VIEWS = 24
FRAMES = {"idle": 12, "move": 12, "hammer": 9, "spikes": 7, "roots": 6, "palisade": 6,
          "palisade_release": 6, "hurt": 4, "death": 12}
FPS = {"idle": 8.0, "move": 10.0, "hammer": 12.0, "spikes": 12.0, "roots": 14.0, "palisade": 10.0,
       "palisade_release": 14.0, "hurt": 16.0, "death": 10.0}
LOOPS = {"idle", "move"}
GROUND_SQUASH = 0.5
# Модель крупнее своих дизайн-единиц: столько пикселей сетки на единицу.
SCALE = 1.3
TAU = math.tau
LIGHT = np.array([-0.55, -0.75, 0.55])
LIGHT = LIGHT / np.linalg.norm(LIGHT)

# Глыбы: тёплый песчаник.
STONE_RAMP = [(52, 34, 26), (98, 66, 44), (150, 104, 66), (196, 148, 98), (232, 196, 142)]
# Корни: тёмное дерево.
WOOD_RAMP = [(28, 20, 16), (50, 34, 24), (78, 54, 34), (108, 80, 50), (140, 110, 70)]
OUTLINE = (14, 11, 10)
MOSS = [(52, 84, 36), (84, 124, 50), (128, 168, 72)]
# Свет воли: зеленовато-золотой (огонь — у Пожирателя).
GLOW_CORE, GLOW, GLOW_DIM = (236, 255, 170), (170, 222, 92), (96, 150, 58)
CRACK = (30, 20, 16)

STONE, WOOD = 1, 2
MATERIALS = (STONE, WOOD)
RAMPS = {STONE: STONE_RAMP, WOOD: WOOD_RAMP}
# Где глыбы расходятся тёмными швами.
SEAMED = (STONE,)
# Тень на земле: полупрозрачная, чтобы обводка заслонённого персонажа её не видела.
SHADOW = (0, 0, 0, 84)

# Руки: плечо и предплечье.
UPPER, FORE = 8.5, 8.5
# Торс наклоняется и поворачивается вокруг этой высоты.
PIVOT = 18.0
FIST_R = 4.2

_YS, _XS = np.mgrid[0:DH, 0:DW]
_XS = _XS + 0.5
_YS = _YS + 0.5


def sample3(pts, t):
    """Катмулл-Ром по точкам (любой размерности)."""
    n = len(pts) - 1
    f = min(max(t, 0.0), 1.0) * n
    i = min(int(f), n - 1)
    u = f - i
    p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, n)]
    return tuple(0.5 * ((2 * b) + (-a + c) * u + (2 * a - 5 * b + 4 * c - d) * u * u
                        + (-a + 3 * b - 3 * c + d) * u ** 3) for a, b, c, d in zip(p0, p1, p2, p3))


def wave(p, shift, amp=1.0):
    return amp * math.sin(TAU * (p - shift))


def frac(x):
    return x - math.floor(x)


def _add(a, b, k=1.0):
    return tuple(x + k * y for x, y in zip(a, b))


def _sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def _dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def _len(v):
    return math.sqrt(_dot(v, v))


def _unit(v):
    n = _len(v) or 1.0
    return tuple(x / n for x in v)


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def ik(root, target, l1, l2, pole):
    """Сустав двухзвенной кости от `root` к `target`, согнутый в сторону `pole`; если
    цель дальше вытянутой кости, конец встаёт на её край. -> (сустав, конец)."""
    d = _sub(target, root)
    dist = _len(d)
    direction = _unit(d)
    dist = min(max(dist, abs(l1 - l2) + 0.05), l1 + l2 - 0.05)
    end = _add(root, direction, dist)
    a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
    h = math.sqrt(max(l1 * l1 - a * a, 0.0))
    side = _sub(pole, tuple(c * _dot(pole, direction) for c in direction))
    side = _unit(side) if _len(side) > 1e-6 else (1.0, 0.0, 0.0)
    return _add(_add(root, direction, a), side, h), end


class Scene:
    """Один кадр в одном ракурсе: z-буфер на дизайн-сетке и пиксели свечения."""

    def __init__(self, view):
        angle = TAU * view / VIEWS
        self.c, self.s = math.cos(angle), math.sin(angle)
        self.depth = np.full((DH, DW), -np.inf)
        self.val = np.zeros((DH, DW))
        self.mat = np.zeros((DH, DW), int)
        self.far = np.zeros((DH, DW), bool)
        self.gid = np.zeros((DH, DW), int)
        self.glow = {}
        # Полуось тени по земле, дизайн-единицы модели; 0 — без тени.
        self.shadow = 0.0
        self.core = self.project((0.0, 22.0, 0.0))[2]

    def project(self, point):
        x, y, z = (c * SCALE for c in point)
        east = x * self.c - z * self.s
        south = x * self.s + z * self.c
        return CX + east, GROUND - y + GROUND_SQUASH * south, 0.87 * south + 0.5 * y

    def sphere(self, center, r, mat, gid=0):
        sx, sy, d = self.project(center)
        r *= SCALE
        x0, x1 = max(int(sx - r - 1), 0), min(int(sx + r + 2), DW)
        y0, y1 = max(int(sy - r - 1), 0), min(int(sy + r + 2), DH)
        if x0 >= x1 or y0 >= y1:
            return
        xs, ys = _XS[y0:y1, x0:x1], _YS[y0:y1, x0:x1]
        dx, dy = xs - sx, ys - sy
        q = r * r - dx * dx - dy * dy
        hit = q > 0
        if not hit.any():
            return
        dz = np.sqrt(np.where(hit, q, 0.0))
        depth = d + dz
        region = (slice(y0, y1), slice(x0, x1))
        win = hit & (depth > self.depth[region])
        lam = (dx * LIGHT[0] + dy * LIGHT[1] + dz * LIGHT[2]) / r
        self.depth[region][win] = depth[win]
        self.val[region][win] = lam[win]
        self.mat[region][win] = mat
        self.gid[region][win] = gid
        self.far[region][win] = d < self.core - 7.0

    def chain(self, pts, r0, r1, mat, steps=None, gid=0):
        if steps is None:
            steps = max(int(sum(_len(_sub(b, a)) for a, b in zip(pts, pts[1:])) / 0.9), 2)
        for i in range(steps + 1):
            t = i / steps
            self.sphere(sample3(pts, t), r0 + (r1 - r0) * t, mat, gid)

    def glow_at(self, point, color, tol=1.4):
        sx, sy, d = self.project(point)
        xi, yi = int(sx), int(sy)
        if 0 <= xi < DW and 0 <= yi < DH and self.depth[yi, xi] <= d + tol:
            self.glow[(int(sx // K), int(sy // K))] = color

    def render(self):
        cover = (self.mat > 0).reshape(H, K, W, K).sum(axis=(1, 3))
        union = cover >= 2
        tones = np.zeros((H, W), int)
        mats = np.zeros((H, W), int)
        gids = np.zeros((H, W), int)
        depths = np.full((H, W), -np.inf)
        ys, xs = np.nonzero(union)
        for y, x in zip(ys, xs):
            block = (slice(y * K, y * K + K), slice(x * K, x * K + K))
            m = self.mat[block].ravel()
            depth = self.depth[block].ravel()
            best, best_key = 0, None
            for k in MATERIALS:
                count = int((m == k).sum())
                if not count:
                    continue
                key = (count, depth[m == k].max())
                if best_key is None or key > best_key:
                    best, best_key = k, key
            own = m == best
            mats[y, x] = best
            front = int(np.argmax(np.where(own, depth, -np.inf)))
            gids[y, x] = self.gid[block].ravel()[front]
            depths[y, x] = depth[front]
            light = self.val[block].ravel()[own].mean()
            tone = 1 if light < 0.2 else 2 if light < 0.58 else 3
            if self.far[block].ravel()[own].mean() > 0.5:
                tone -= 1
            tones[y, x] = tone

        def inside(x, y):
            return 0 <= x < W and 0 <= y < H and union[y, x]

        def seam(x, y):
            # Шов между глыбами: соседняя глыба заметно ближе — эта клетка в её тени.
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if inside(nx, ny) and gids[ny, nx] != gids[y, x] and depths[ny, nx] > depths[y, x] + 0.7 \
                        and mats[y, x] in SEAMED:
                    return True
            return False

        img = Image.new("RGBA", (W, H))
        px = img.load()
        for y, x in zip(ys, xs):
            tone = tones[y, x]
            if seam(x, y):
                px[x, y] = RAMPS[mats[y, x]][0] + (255,)
                continue
            if not inside(x, y + 1):
                tone -= 1
            if not inside(x, y - 1):
                tone += 1
            px[x, y] = RAMPS[mats[y, x]][min(max(tone, 0), 4)] + (255,)
        for y in range(H):
            for x in range(W):
                if union[y, x]:
                    continue
                if any(inside(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    px[x, y] = OUTLINE + (255,)
        for (x, y), color in self.glow.items():
            if 0 <= x < W and 0 <= y < H and union[y, x]:
                px[x, y] = color + (255,)
        if self.shadow > 0.0:
            rx = self.shadow * SCALE / K
            ry = rx * GROUND_SQUASH
            cx, cy = CX / K, GROUND / K
            for y in range(int(cy - ry - 1), min(int(cy + ry + 2), H)):
                for x in range(max(int(cx - rx - 1), 0), min(int(cx + rx + 2), W)):
                    if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0 and px[x, y][3] == 0:
                        px[x, y] = SHADOW
        return img


# ------------------------------------------------------------- модель


@dataclass
class Pose:
    """Поза модели. Торс, плечи и голова заданы в покое и поворачиваются вокруг PIVOT
    (upper()); кулаки — сразу в координатах модели; локти находит ik()."""
    hover: float = 5.0             # всё тело парит на столько над землёй
    lift: float = 0.0              # торс выше (+) или ниже
    lean: float = 0.0              # наклон торса вперёд, рад
    yaw: float = 0.0               # поворот торса: + уводит правое плечо назад
    head: tuple = (0.0, 0.0, 0.0)  # сдвиг головы от покоя
    hand_r: tuple = (4.5, 13.0, 14.0)
    hand_l: tuple = (4.5, 13.0, -14.0)
    open_l: float = 0.0            # 1 — левая ладонь раскрыта (Корни)
    loose: float = 0.0             # 0 — сжат (Твердь), 1 — глыбы разошлись
    tendril: float = 0.0           # Корни: доля корней, вытянутых из земли к ладони
    rise: float = 0.0              # Частокол: глыбы вокруг поднялись (1) или лежат (0)
    glow: float = 1.0              # свет: 1 — горит, 0 — погас
    crumble: float = 0.0           # смерть: 1 — всё лежит грудой


def _mix(a, b, t):
    if isinstance(a, tuple):
        return tuple(_mix(x, y, t) for x, y in zip(a, b))
    return a + (b - a) * t


def blend(a, b, t):
    return Pose(**{f.name: _mix(getattr(a, f.name), getattr(b, f.name), t) for f in fields(Pose)})


def upper(pose, point):
    """Точка торса в покое -> точка модели: подъём, поворот и наклон вокруг PIVOT."""
    x, y, z = point
    pivot = PIVOT + pose.lift
    y += pose.lift
    cy, sy = math.cos(pose.yaw), math.sin(pose.yaw)
    x, z = x * cy - z * sy, x * sy + z * cy
    cl, sl = math.cos(pose.lean), math.sin(pose.lean)
    dy = y - pivot
    return (x * cl + dy * sl, pivot - x * sl + dy * cl, z)


class Figure:
    """Глыбы по группам. Группа целиком сдвигается: парит (hover), расходится от тела
    (loose) и падает наземь (crumble); корни и точки света привязаны к группам и едут с
    ними. Группа "ground" лежит на земле и не двигается."""

    def __init__(self, pose, p):
        self.pose, self.p = pose, p
        self.balls = []      # (группа, центр, радиус, материал)
        self.anchor = {}     # группа -> опорная точка (первый шар)
        self.order = []
        self.glows = []      # (группа, точка, цвет, допуск)
        self.roots = []      # (группа, точка, группа, точка, радиус)

    def ball(self, group, center, r, mat):
        if group not in self.anchor:
            self.anchor[group] = (center, r)
            self.order.append(group)
        self.balls.append((group, center, r, mat))

    def chain(self, group, pts, r0, r1, mat, step=0.9):
        steps = max(int(sum(_len(_sub(b, a)) for a, b in zip(pts, pts[1:])) / step), 2)
        for i in range(steps + 1):
            t = i / steps
            self.ball(group, sample3(pts, t), r0 + (r1 - r0) * t, mat)

    def light(self, group, point, color, tol=1.3):
        self.glows.append((group, point, color, tol))

    def root(self, a, pa, b, pb, r=0.95):
        self.roots.append((a, pa, b, pb, r))

    def offset(self, group):
        """Сдвиг группы: рыхлость — от центра тела и покачивание, смерть — падение."""
        if group is None or group == "ground":
            return (0.0, 0.0, 0.0)
        pose = self.pose
        (anchor, r) = self.anchor[group]
        k = self.order.index(group)
        off = (0.0, pose.hover, 0.0)
        if pose.loose > 0.0:
            core = upper(pose, (0.0, 24.0, 0.0))
            out = _sub(anchor, core)
            out = _unit((out[0], out[1] * 0.4, out[2]))
            bob = math.sin(TAU * (2.0 * self.p + k * 0.37))
            off = _add(_add(off, out, 2.2 * pose.loose), (0.0, 1.0, 0.0), 1.1 * pose.loose * bob)
        if pose.crumble > 0.0:
            # Чем выше глыба, тем позже касается земли.
            delay = min(max(anchor[1] / 60.0, 0.0), 0.5)
            t = min(max((pose.crumble - delay) / (1.0 - delay), 0.0), 1.0)
            t = t * t
            a = k * 2.39996
            spread = 2.0 + 7.0 * ((k * 0.618) % 1.0)
            target = (anchor[0] * 0.4 + 1.5 + math.cos(a) * spread, r * 0.6 + max(3.0 - spread * 0.3, 0.0),
                      anchor[2] * 0.4 + math.sin(a) * spread)
            off = _lerp(off, _sub(target, anchor), t)
        return off

    def draw(self, sc):
        offs = {g: self.offset(g) for g in self.order}
        gids = {g: i + 1 for i, g in enumerate(self.order)}
        crumble = self.pose.crumble
        for group, center, r, mat in self.balls:
            c = _add(center, offs.get(group, (0.0, 0.0, 0.0)))
            if crumble > 0.0 and group != "ground":
                # Падая, глыба складывается: её шары сплющиваются к опорной точке.
                anchor = _add(self.anchor[group][0], offs[group])
                c = (c[0], anchor[1] + (c[1] - anchor[1]) * (1.0 - 0.5 * crumble), c[2])
            sc.sphere(c, r, mat, gids[group])
        if crumble < 0.3:
            for a, pa, b, pb, r in self.roots:
                start = _add(pa, offs.get(a, (0.0, 0.0, 0.0)))
                end = _add(pb, offs.get(b, (0.0, 0.0, 0.0)))
                sag = _add(_lerp(start, end, 0.5), (0.0, -0.4 - 0.25 * _len(_sub(end, start)) * 0.15, 0.0))
                sc.chain([start, sag, end], r, r, WOOD, gid=-1)
        for group, point, color, tol in self.glows:
            sc.glow_at(_add(point, offs.get(group, (0.0, 0.0, 0.0))), color, tol)


def _surface(center, r, az, el):
    a, e = math.radians(az), math.radians(el)
    return (center[0] + r * math.cos(e) * math.cos(a), center[1] + r * math.sin(e),
            center[2] + r * math.cos(e) * math.sin(a))


def _glow_color(level):
    return GLOW_CORE if level > 0.75 else GLOW if level > 0.4 else GLOW_DIM if level > 0.12 else None


def figure(view, pose, p):
    """Ваятель в позе `pose`; p — фаза мелкой жизни (0..1)."""
    fig = Figure(pose, p)
    up = lambda point: upper(pose, point)
    head = lambda point: up(_add(point, pose.head))
    glow = _glow_color(pose.glow * (0.85 + 0.15 * math.sin(TAU * p)))

    # Под грудью тело сходит на нет: стопка всё меньших камней, каждый парит сам; вокруг
    # неё кружат камешки.
    for k, (y, r) in enumerate(((13.0, 2.9), (9.0, 2.2), (5.8, 1.5))):
        bob = math.sin(TAU * (p + 0.3 + k * 0.2)) * (0.5 + 0.25 * k)
        name = "stack%d" % k
        fig.ball(name, _add(up((0.4 - k * 0.3, y, 0.0)), (0.0, bob, 0.0)), r, STONE)
        if k == 0:
            fig.ball(name, _add(up((-0.4, 13.6, 1.4)), (0.0, bob, 0.0)), 2.0, STONE)
    for k in range(4):
        a = TAU * (p + k / 4)
        r = 5.5 + 1.2 * (k % 2)
        y = 6.0 + 2.5 * (k % 2) + 0.6 * math.sin(TAU * p * 2 + k)
        fig.ball("orbit%d" % k, (math.cos(a) * r + 2.0 * pose.lean, y, math.sin(a) * r), 0.9 + 0.3 * (k % 2), STONE)

    # Грудь: глыба, передняя плита, горб на спине, низ живота.
    fig.ball("chest", up((0.4, 24.0, 0.0)), 6.6, STONE)
    fig.ball("chest", up((3.2, 22.6, 0.0)), 4.8, STONE)
    fig.ball("chest", up((-3.4, 26.4, 0.0)), 5.6, STONE)
    fig.ball("chest", up((-4.6, 21.6, 0.0)), 3.6, STONE)
    fig.ball("chest", up((1.0, 17.6, 0.0)), 4.2, STONE)
    fig.ball("chest", up((0.2, 18.6, 2.6)), 3.0, STONE)
    fig.ball("chest", up((0.2, 18.6, -2.6)), 3.0, STONE)
    # Трещина со светом по груди и тёмные швы.
    if glow:
        crack = GLOW if glow == GLOW_CORE else glow
        for i in range(5):
            fig.light("chest", up((7.7 - abs(i - 2.0) * 0.3, 26.4 - i * 1.4, (0.0, 0.9, 0.4, -0.5, -0.2)[i])), crack, 1.2)
        for i in range(3):
            fig.light("chest", up((2.0 - i * 0.8, 23.0 - i * 1.0, 6.9 - i * 0.2)), GLOW_DIM, 1.2)
    for i in range(4):
        fig.light("chest", up((4.0 + i * 0.6, 30.4 - i * 0.6, -3.2 + i * 0.9)), CRACK, 1.0)
        fig.light("chest", up((-4.6 - i * 0.4, 28.0 - i * 1.2, -5.0 + i * 0.4)), CRACK, 1.0)

    # Плечи: глыба, нижняя глыба, каменный зубец вверх-наружу, мох; над ними парят осколки.
    for side, name in ((1, "sh_r"), (-1, "sh_l")):
        fig.ball(name, up((-0.4, 29.6, 8.8 * side)), 4.8, STONE)
        fig.ball(name, up((1.0, 27.0, 10.4 * side)), 3.3, STONE)
        fig.chain(name, [up((-1.2, 32.6, 9.0 * side)), up((-2.4, 36.4, 10.4 * side)),
                         up((-3.4, 39.0, 11.4 * side))], 2.7, 0.9, STONE)
        for k, (az, el) in enumerate(((10, 72), (95 * side, 58), (175, 66), (-50 * side, 56))):
            fig.light(name, up(_surface((-0.4, 29.6, 8.8 * side), 4.8, az, el)), MOSS[1 + k % 2], 1.2)
        fig.light(name, up((1.6, 30.2, (8.8 + 0.6) * side)), CRACK, 1.0)
        chip = "chip_r" if side == 1 else "chip_l"
        drift = math.sin(TAU * (p + 0.5 * side)) * 0.6
        fig.ball(chip, up((-1.0, 41.6 + drift, 6.4 * side)), 1.4, STONE)
        fig.root(name, up((0.0, 27.0, 6.0 * side)), "chest", up((0.0, 25.0, 4.0 * side)))

    # Голова: камень, вжатый в плечи, над ним козырёк; глаза светятся из-под него.
    fig.ball("head", head((3.2, 30.6, 0.0)), 3.1, STONE)
    fig.ball("head", head((4.0, 32.4, 0.0)), 2.3, STONE)
    fig.ball("head", head((2.0, 33.0, 0.0)), 2.4, STONE)
    for k, t in enumerate((0.25, 0.6)):
        fig.light("head", head((2.0 + t, 35.2, (t - 0.4) * 2.0)), MOSS[2 - k], 1.0)
    for side in (1, -1):
        fig.light("head", head((6.0, 30.8, 1.6 * side)), glow or CRACK, 1.3)
    fig.root("head", head((2.0, 28.4, 0.0)), "chest", up((1.0, 28.0, 0.0)))

    # Руки: глыба плеча, предплечье в корневой обмотке, кулак. Не хватает руки — кулак
    # отрывается и тянется на корне.
    for side, hand in ((1, pose.hand_r), (-1, pose.hand_l)):
        tag = "r" if side == 1 else "l"
        shoulder = up((-0.2, 27.4, 9.6 * side))
        elbow, wrist = ik(shoulder, hand, UPPER, FORE, (-0.5, -0.4, 1.0 * side))
        ua, fa, fist = "ua_" + tag, "fa_" + tag, "fist_" + tag
        fig.ball(ua, _lerp(shoulder, elbow, 0.55), 3.0, STONE)
        fig.ball(ua, elbow, 2.4, STONE)
        fig.chain(fa, [_lerp(elbow, wrist, 0.18), wrist], 3.1, 3.9, STONE)
        # Корневая обмотка предплечья и свет в ней.
        mid = _lerp(elbow, wrist, 0.56)
        axis = _unit(_sub(wrist, elbow))
        e1 = _unit(_cross(axis, (0.0, 1.0, 0.0) if abs(axis[1]) < 0.9 else (1.0, 0.0, 0.0)))
        e2 = _cross(axis, e1)
        for j in range(12):
            a = TAU * j / 12
            for shift in (-0.7, 0.7):
                ring = _add(_add(_add(mid, e1, math.cos(a) * 3.3), e2, math.sin(a) * 3.3), axis, shift + 0.3 * (j % 2))
                fig.ball(fa, ring, 1.15, WOOD)
            if glow and j % 4 == 0:
                fig.light(fa, _add(_add(mid, e1, math.cos(a) * 4.3), e2, math.sin(a) * 4.3), glow, 1.2)
        reach = _unit(_sub(hand, elbow))
        if side == -1 and pose.open_l > 0.5:
            # Раскрытая ладонь: плоская глыба и три пальца.
            fig.ball(fist, hand, FIST_R * 0.8, STONE)
            for k in range(3):
                spread = _unit(_add(reach, _add((0.0, 0.0, (k - 1) * 0.55), e1, 0.0)))
                fig.chain(fist, [_add(hand, spread, 2.6), _add(hand, spread, 5.0)], 1.3, 1.0, STONE, step=0.6)
        else:
            fig.ball(fist, hand, FIST_R, STONE)
            fig.ball(fist, _add(_add(hand, reach, 2.4), (0.0, 0.6, 0.0)), 2.6, STONE)
            fig.ball(fist, _add(hand, e1, 2.6 * side), 1.8, STONE)
            fig.light(fist, _add(hand, reach, FIST_R + 0.6), CRACK, 1.0)
        fig.root("chest", up((-0.6, 26.0, 6.5 * side)), ua, _lerp(shoulder, elbow, 0.55))
        fig.root(ua, elbow, fa, _lerp(elbow, wrist, 0.18))
        if _len(_sub(hand, wrist)) > 1.5:
            fig.root(fa, wrist, fist, hand, 1.1)
            fig.root(fa, _add(wrist, e1, 1.6), fist, _add(hand, e1, 1.4), 0.9)
        else:
            fig.root(fa, wrist, fist, hand)

    # Корни (Shift): из земли к ладони тянутся корни.
    if pose.tendril > 0.05:
        for k in range(3):
            base = (6.0 + k * 2.0, 0.0, -9.0 - k * 1.5)
            tip = _lerp(base, _add(pose.hand_l, (0.0, -1.0, 0.0)), pose.tendril)
            bend = _add(_lerp(base, tip, 0.5), (1.5 - k, 0.0, -1.5 + k))
            fig.chain("ground", [base, bend, tip], 1.3, 0.8, WOOD, step=0.6)

    # Частокол: вокруг поднимаются глыбы.
    if pose.rise > 0.02:
        for k in range(6):
            a = TAU * k / 6 + 0.4
            height = 1.6 + pose.rise * (9.0 + 3.0 * math.sin(k * 2.1)) + 0.6 * pose.rise * math.sin(TAU * (p + k / 6))
            spot = (math.cos(a) * 17.0, height, math.sin(a) * 17.0)
            fig.ball("ground", spot, 2.3, STONE)
            fig.ball("ground", _add(spot, (0.6, 1.4, 0.3)), 1.5, STONE)

    sc = Scene(view)
    # Тень: чем выше парит, тем меньше; груда на земле — своя, пошире.
    sc.shadow = _lerp((max(9.5 - 0.35 * pose.hover, 6.5),), (10.5,), pose.crumble)[0]
    fig.draw(sc)
    return sc.render()


# ------------------------------------------------------------- позы


def idle_pose(p):
    """Ожидание: сжат, грудь поднимается, кулаки отстают от дыхания."""
    breath = wave(p, 0.0, 0.6)
    lag = wave(p, 0.15, 0.6)
    return Pose(hover=5.0 + wave(p, 0.4, 0.9), lift=breath * 0.5, head=(0.0, breath * 0.2 - lag * 0.25, 0.0),
                hand_r=(4.5 + lag * 0.3, 13.0 + lag * 0.5, 14.0), hand_l=(4.5 - lag * 0.3, 13.0 + lag * 0.5, -14.0),
                glow=0.9 + 0.1 * math.cos(TAU * p))


REST = idle_pose(0.0)


def move_pose(p):
    """Ход: два толчка за цикл — торс подаётся вперёд и оседает; кулаки качаются
    навстречу друг другу; глыбы разошлись."""
    phase = TAU * p
    push = math.sin(2.0 * phase)
    swing = math.sin(phase)
    return replace(REST, lean=0.16 + 0.05 * push, lift=-0.6 + 0.7 * push, head=(0.5, 0.0, 0.0),
                   hand_r=(4.0 + 3.5 * swing, 12.5 + 1.2 * max(swing, 0.0), 14.0),
                   hand_l=(4.0 - 3.5 * swing, 12.5 + 1.2 * max(-swing, 0.0), -14.0),
                   loose=1.0, hover=REST.hover + 0.8 * push)


# Молот (ЛКМ): кулаки сцеплены над головой, затем обрушиваются вперёд и вниз.
WIND = replace(REST, lean=-0.18, yaw=0.0, lift=1.0, head=(-0.5, 0.3, 0.0),
               hand_r=(-1.0, 41.0, 2.6), hand_l=(-1.0, 41.0, -2.6))
TOP = replace(WIND, lean=-0.26, lift=1.6, hand_r=(-3.0, 44.0, 2.2), hand_l=(-3.0, 44.0, -2.2))
STRIKE = replace(REST, lean=0.5, lift=-2.6, head=(1.2, -0.6, 0.0),
                 hand_r=(17.0, 3.0, 2.3), hand_l=(17.0, 3.0, -2.3), loose=0.35, hover=1.6)


def hammer_pose(i):
    return [blend(REST, WIND, 0.5), WIND, TOP, replace(TOP, lift=1.9), STRIKE, replace(STRIKE, lift=-3.0),
            blend(STRIKE, REST, 0.35), blend(STRIKE, REST, 0.65), blend(STRIKE, REST, 0.9)][i]


# Гряда шипов (ПКМ): правый кулак заносит вверх и вгоняет в землю перед собой.
RAISE = replace(REST, lean=-0.1, lift=0.8, yaw=0.25, hand_r=(1.0, 38.0, 9.0), head=(-0.2, 0.2, 0.0))
PLUNGE = replace(REST, lean=0.45, lift=-2.4, yaw=-0.2, head=(1.0, -0.6, 0.0),
                 hand_r=(13.0, 0.4, 4.0), hand_l=(5.0, 10.0, -13.0), loose=0.25, hover=1.0)


def spikes_pose(i):
    return [blend(REST, RAISE, 0.5), RAISE, blend(RAISE, PLUNGE, 0.7), PLUNGE, replace(PLUNGE, lift=-2.8),
            blend(PLUNGE, REST, 0.5), blend(PLUNGE, REST, 0.85)][i]


# Корни (Shift): левая ладонь у земли, затем тянет вверх-вперёд, за ней — корни.
ROOT_LOW = replace(REST, lean=0.3, lift=-1.6, yaw=-0.2, hand_l=(5.0, 0.0, -11.0), open_l=1.0, hover=3.0)
ROOT_PULL = replace(REST, lean=-0.1, lift=0.6, yaw=0.2, hand_l=(9.0, 30.0, -8.0), open_l=1.0,
                    head=(0.4, 0.4, 0.0))


def roots_pose(i):
    return [ROOT_LOW, replace(blend(ROOT_LOW, ROOT_PULL, 0.55), tendril=0.5), replace(ROOT_PULL, tendril=0.85),
            replace(ROOT_PULL, lift=0.9, tendril=0.85), replace(blend(ROOT_PULL, REST, 0.5), tendril=0.4),
            blend(ROOT_PULL, REST, 0.85)][i]


# Частокол (R), стойка: опускается к земле, руки вскинуты, вокруг поднимаются глыбы.
STANCE = replace(REST, lift=-2.0, lean=-0.06, head=(-0.3, 0.4, 0.0), hand_r=(1.0, 38.0, 10.0),
                 hand_l=(1.0, 38.0, -10.0), hover=1.5, rise=1.0, glow=1.0)
# Удар: оба кулака в землю перед собой, глыбы падают.
SLAM = replace(STANCE, lift=-3.0, lean=0.5, head=(1.2, -0.8, 0.0), hand_r=(12.0, 0.4, 6.5),
               hand_l=(12.0, 0.4, -6.5), hover=0.8, rise=0.0, loose=0.3)


def palisade_pose(i):
    if i < 3:
        return blend(REST, STANCE, (0.35, 0.7, 1.0)[i])
    shake = (0.35, -0.35, 0.6)[i - 3]
    return replace(STANCE, lift=STANCE.lift + 0.3 * shake, head=_add(STANCE.head, (shake * 0.5, 0.0, 0.0)),
                   hand_r=_add(STANCE.hand_r, (0.0, 0.4 * (i - 2), 0.0)),
                   hand_l=_add(STANCE.hand_l, (0.0, 0.4 * (i - 2), 0.0)))


def palisade_release_pose(i):
    return [replace(SLAM, rise=0.45), replace(SLAM, lift=-3.6), SLAM, blend(SLAM, REST, 0.4),
            blend(SLAM, REST, 0.7), blend(SLAM, REST, 0.92)][i]


# Удар по Ваятелю (hurt): качнулся назад, глыбы вздрогнули и разошлись.
HURT = replace(REST, lean=-0.25, lift=0.6, yaw=0.2, head=(-1.0, 0.4, 0.0),
               hand_r=(-1.0, 16.0, 15.5), hand_l=(-1.0, 16.0, -15.5), loose=0.8)


def hurt_pose(i):
    return [blend(REST, HURT, 0.85), HURT, blend(HURT, REST, 0.45), blend(HURT, REST, 0.8)][i]


# Смерть: шатается, глыбы расходятся, свет гаснет, всё осыпается грудой на землю.
STAGGER = replace(HURT, lean=-0.3, yaw=0.35, head=(-1.2, 0.3, 0.0), glow=0.7)
SAG = replace(REST, hover=3.0, lean=0.35, lift=-3.0, head=(1.0, -1.0, 0.0), hand_r=(6.0, 6.0, 15.0),
              hand_l=(6.0, 6.0, -15.0), loose=1.6, glow=0.25)
HEAP = replace(SAG, glow=0.0, crumble=1.0, loose=0.6)


def death_pose(i):
    if i < 3:
        return blend(REST, STAGGER, (0.6, 1.0, 1.0)[i])
    if i < 6:
        return blend(STAGGER, SAG, (i - 2) / 3)
    t = (i - 5) / 6
    return blend(SAG, HEAP, 1 - (1 - t) ** 2)


POSES = {
    "idle": idle_pose,
    "move": move_pose,
    "hammer": hammer_pose,
    "spikes": spikes_pose,
    "roots": roots_pose,
    "palisade": palisade_pose,
    "palisade_release": palisade_release_pose,
    "hurt": hurt_pose,
    "death": death_pose,
}


def frame(name, view, i):
    n = FRAMES[name]
    if name in LOOPS:
        return figure(view, POSES[name](i / n), i / n)
    return figure(view, POSES[name](i), (i * 0.09) % 1.0)


# ------------------------------------------------------------- вывод


def sheet(name):
    """Строка — ракурс, столбец — кадр."""
    frames = FRAMES[name]
    img = Image.new("RGBA", (W * frames, H * VIEWS))
    for view in range(VIEWS):
        for i in range(frames):
            img.paste(frame(name, view, i), (i * W, view * H))
    return img


def write_preview(path, views=(0, 3, 6, 9, 12, 18), names=None):
    names = names or list(FRAMES)
    cols = max(FRAMES[name] for name in names)
    rows = [(name, view) for name in names for view in views]
    img = Image.new("RGBA", ((W + 2) * cols, (H + 2) * len(rows)), (104, 128, 84, 255))
    for r, (name, view) in enumerate(rows):
        for i in range(FRAMES[name]):
            img.alpha_composite(frame(name, view, i), (i * (W + 2) + 1, r * (H + 2) + 1))
    img.resize((img.width * 4, img.height * 4), Image.NEAREST).save(path)


def _arg(name):
    for a in sys.argv:
        if a.startswith(name + "="):
            return a.split("=", 1)[1]
    return None


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    anims = _arg("--anims")
    names = anims.split(",") if anims else None
    if "--preview-only" in sys.argv:
        write_preview(sys.argv[sys.argv.index("--preview-only") + 1], names=names)
        return
    for name in names or FRAMES:
        sheet(name).save(OUT_DIR / ("sculptor_%s.png" % name), optimize=True)
        print("wrote", name)
    if "--preview" in sys.argv:
        write_preview(sys.argv[sys.argv.index("--preview") + 1])


if __name__ == "__main__":
    main()
