"""Генератор спрайтов Вихря — элементаля ветра, Странника Воздуха (GDD §2.2).

Торс с головой и гребнем-потоком, парящие кулаки, вместо ног — смерч. Модель объёмная,
как у Пожирателя (gen_devourer_sprites.py): шары и цепочки шаров в координатах персонажа,
каждый кадр рисуется в VIEWS ракурсах — модель поворачивается вокруг вертикали и
проецируется в вид игры (сверху под углом: высота не сжимается, глубина по земле — в
GROUND_SQUASH раз). Ближнее закрывает дальнее по z-буферу, свет — по нормалям шаров,
потом 5-тоновая палитра неба, крупный пиксель (пиксель спрайта = блок K x K
дизайн-единиц) и контур. Полосы смерча и блик на груди — точки на поверхности модели: видны,
только если их ничто не закрывает. Кольца ветра, пыль и порывы атак — точки в
пространстве: перед телом рисуются поверх, за ним — только мимо него.

Спрайт из двух слоёв, чтобы атаки не останавливали смерч:
  * vortex — смерч, кольца ветра и пыль: idle; move_f / move_b / move_l / move_r (идёт
             вперёд, пятится, шагает вправо или влево от взгляда — хвост смерча тянется
             против хода) и так же fly_*;
  * torso  — торс, голова, гребень, кулаки: idle / move / fly и атаки (attack_primary —
             ЛКМ, attack_wave — ПКМ, attack_compression — R).
Кадров локомоции у всех анимаций поровну (LOCO_FRAMES) — тело синхронизирует слои.
Смерч рисуется целиком (торс над ним качается и клонится — вырез под ним просвечивал
бы), но под торсом у него нет контура. Торс рисуется вместе с верхом смерча: тот
закрывает, но в кадр не попадает — дальний кулак прячется за смерчем, а на стыке нет
контура.

Координаты модели — дизайн-единицы (2 = пиксель спрайта, 1.5 world-единицы): X —
вперёд, Y — вверх от земли, Z — вправо от персонажа. Ракурс v смотрит на земле под
углом 360 / VIEWS * v от направления «вправо по экрану» по часовой стрелке (ракурс
VIEWS / 4 — вниз, к камере). Зеркал нет: свет всегда сверху слева.

Пишет по полосе на анимацию — player/sprites/vortex_<имя>.png и torso_<имя>.png (строка
— ракурс, столбец — кадр) — и SpriteFrames player_vortex_frames.tres и
player_torso_frames.tres с анимациями <имя>_0 … <имя>_<VIEWS-1>.

Запуск из корня проекта:
    python3 tools/gen_vortex_sprites.py
    python3 tools/gen_vortex_sprites.py --preview FILE      # ещё и лист ракурсов
    python3 tools/gen_vortex_sprites.py --preview-only FILE --anims=idle,attack_wave
"""

import math
import re
import sys
from dataclasses import dataclass, fields, replace
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "player" / "sprites"
RES_DIR = "res://player/sprites"

# Дизайн-сетка кадра и крупный пиксель — как у Пожирателя (Body того же масштаба).
DW, DH = 48, 56
K = 2
W, H = DW // K, DH // K
# Точка на земле под смерчем — в дизайн-единицах кадра.
CX, GROUND = 24.0, 53.0
VIEWS = 24
GROUND_SQUASH = 0.5
TAU = math.tau
LIGHT = np.array([-0.55, -0.75, 0.55])
LIGHT = LIGHT / np.linalg.norm(LIGHT)

LOCO_FRAMES = 8
# Слой и анимации: кадров, кадров в секунду, зациклена ли.
VORTEX_ANIMS = ["idle"] + ["%s_%s" % (kind, way) for kind in ("move", "fly") for way in "fblr"]
TORSO_ANIMS = ["idle", "move", "fly", "attack_primary", "attack_wave", "attack_compression"]
FRAMES = {"attack_primary": 3, "attack_wave": 6, "attack_compression": 7}
FPS = {"idle": 8.0, "move": 12.0, "fly": 16.0, "attack_primary": 15.0, "attack_wave": 18.0,
       "attack_compression": 14.0}


def frames_of(name):
    return FRAMES.get(name, LOCO_FRAMES)


def fps_of(name):
    return FPS[name.split("_")[0] if name not in FPS else name]


def loops(name):
    return not name.startswith("attack")


# Небо со сдвигом оттенка, как рампы мира: тени уходят в холодный сланцево-синий, блики
# — в тёплый кремовый. Контур — тёмный тон той же рампы.
RAMP = [(75, 106, 142), (110, 156, 188), (165, 207, 220), (221, 238, 230), (251, 248, 232)]
OUTLINE = (40, 54, 82)

# Материалы. HIDDEN — неподвижная часть другого слоя: закрывает, но не рисуется.
BODY, WIND, HIDDEN = 1, 2, 3
MATERIALS = (BODY, WIND, HIDDEN)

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
    """Гармоника цикла: замкнута по p, сдвинута по фазе на shift."""
    return amp * math.sin(TAU * (p - shift))


def _add(a, b, k=1.0):
    return tuple(x + k * y for x, y in zip(a, b))


def _unit(v):
    n = math.sqrt(sum(x * x for x in v)) or 1.0
    return tuple(x / n for x in v)


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


class Scene:
    """Один кадр в одном ракурсе: z-буфер на дизайн-сетке и точки поверх него."""

    def __init__(self, view):
        angle = TAU * view / VIEWS
        self.c, self.s = math.cos(angle), math.sin(angle)
        self.depth = np.full((DH, DW), -np.inf)
        self.val = np.zeros((DH, DW))
        self.mat = np.zeros((DH, DW), int)
        self.far = np.zeros((DH, DW), bool)
        self.glow = {}    # (x, y) крупной сетки -> цвет поверх своего тела
        self.front = {}   # точки в воздухе перед всем: (x, y) -> цвет
        self.behind = {}  # точки в воздухе за телом: рисуются только мимо него
        # Глубина середины торса: всё, что сильно дальше, на тон темнее.
        self.core = self.project((0.0, 22.0, 0.0))[2]

    def project(self, point):
        """Точка модели -> (x, y) дизайн-сетки кадра и глубина (больше — ближе к камере)."""
        x, y, z = point
        east = x * self.c - z * self.s
        south = x * self.s + z * self.c
        return CX + east, GROUND - y + GROUND_SQUASH * south, 0.87 * south + 0.5 * y

    def sphere(self, center, r, mat):
        sx, sy, d = self.project(center)
        dx, dy = _XS - sx, _YS - sy
        q = r * r - dx * dx - dy * dy
        hit = q > 0
        if not hit.any():
            return
        dz = np.sqrt(np.where(hit, q, 0.0))
        depth = d + dz
        win = hit & (depth > self.depth)
        lam = (dx * LIGHT[0] + dy * LIGHT[1] + dz * LIGHT[2]) / r
        self.depth[win] = depth[win]
        self.val[win] = lam[win]
        self.mat[win] = mat
        self.far[win] = d < self.core - 4.0

    def chain(self, pts, r0, r1, mat, steps=24):
        for i in range(steps + 1):
            t = i / steps
            self.sphere(sample3(pts, t), r0 + (r1 - r0) * t, mat)

    def glow_at(self, point, color, tol=1.4):
        """Точка на поверхности своего тела: рисуется, если её ничто не закрывает."""
        sx, sy, d = self.project(point)
        xi, yi = int(sx), int(sy)
        if 0 <= xi < DW and 0 <= yi < DH and self.depth[yi, xi] <= d + tol and self.mat[yi, xi] != HIDDEN:
            self.glow[(int(sx // K), int(sy // K))] = color

    def dot(self, point, color, behind=None):
        """Точка в воздухе: перед телом — поверх, за ним — только мимо него (цветом
        behind, если задан: дальняя сторона кольца темнее)."""
        sx, sy, d = self.project(point)
        xi, yi = int(sx), int(sy)
        if not (0 <= xi < DW and 0 <= yi < DH):
            return
        cell = (int(sx // K), int(sy // K))
        if self.depth[yi, xi] > d:
            self.behind[cell] = behind or color
        else:
            self.front[cell] = color

    def render(self, no_outline=None):
        """Крупная сетка: пиксель покрыт, если покрыта половина блока; материал — того,
        что покрывает больше (при равенстве — ближнего); тон — по среднему свету. Пиксели
        HIDDEN не рисуются, но считаются телом: у шва нет контура."""
        cover = (self.mat > 0).reshape(H, K, W, K).sum(axis=(1, 3))
        union = cover >= 2
        tones = np.zeros((H, W), int)
        mats = np.zeros((H, W), int)
        for y in range(H):
            for x in range(W):
                if not union[y, x]:
                    continue
                block = (slice(y * K, y * K + K), slice(x * K, x * K + K))
                m = self.mat[block].ravel()
                depth = self.depth[block].ravel()
                counts = {k: int((m == k).sum()) for k in MATERIALS}
                best = max(MATERIALS, key=lambda k: (counts[k], depth[m == k].max() if counts[k] else -1e9))
                own = m == best
                mats[y, x] = best
                light = self.val[block].ravel()[own].mean()
                tone = 1 if light < 0.15 else 2 if light < 0.62 else 3
                if self.far[block].ravel()[own].mean() > 0.5:
                    tone -= 1
                tones[y, x] = tone

        def inside(x, y):
            return 0 <= x < W and 0 <= y < H and union[y, x]

        img = Image.new("RGBA", (W, H))
        px = img.load()
        for y in range(H):
            for x in range(W):
                if not union[y, x] or mats[y, x] == HIDDEN:
                    continue
                tone = tones[y, x]
                if not inside(x, y + 1):
                    tone -= 1
                if not inside(x, y - 1):
                    tone += 1
                px[x, y] = RAMP[min(max(tone, 0), 4)] + (255,)
        for y in range(H):
            for x in range(W):
                if union[y, x] or (no_outline is not None and no_outline[y, x]):
                    continue
                if any(inside(x + dx, y + dy) and mats[y + dy, x + dx] != HIDDEN
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    px[x, y] = OUTLINE + (255,)
        for (x, y), color in self.behind.items():
            if 0 <= x < W and 0 <= y < H and not union[y, x]:
                px[x, y] = color + (255,)
        for (x, y), color in self.glow.items():
            if 0 <= x < W and 0 <= y < H and union[y, x] and mats[y, x] != HIDDEN:
                px[x, y] = color + (255,)
        for (x, y), color in self.front.items():
            if 0 <= x < W and 0 <= y < H and not (union[y, x] and mats[y, x] == HIDDEN):
                px[x, y] = color + (255,)
        return img


# ------------------------------------------------------------- модель

# Торс: грудь, низ (входит в смерч), плечи; голова чуть впереди.
CHEST = ((0.0, 23.5, 0.0), 5.4)
BELLY = ((-0.3, 19.5, 0.0), 4.2)
SHOULDER = ((0.2, 25.5, 4.4), 3.0)
HEAD = ((1.6, 30.5, 0.0), 3.8)
# Верх смерча — под торсом (шея смерча), общий для всех кадров.
NECK = (0.0, 18.5, 0.0)
FUNNEL_R0, FUNNEL_R1 = 5.0, 0.8


@dataclass
class Pose:
    """Поза торса. Торс и голова поворачиваются вокруг пояса (upper()); кулаки — сразу в
    координатах модели."""
    lift: float = 0.0               # торс выше (+) или ниже
    lean: float = 0.0               # наклон вперёд вокруг пояса, рад
    yaw: float = 0.0                # поворот вокруг вертикали: + уводит правое плечо назад
    head: tuple = (0.0, 0.0, 0.0)   # сдвиг головы от покоя
    fist_r: tuple = (7.5, 20.5, 8.5)
    fist_l: tuple = (-4.0, 21.0, -9.5)
    r_r: float = 3.0
    r_l: float = 2.7
    crest: float = 1.0              # длина гребня
    crest_lift: float = 0.0         # гребень задран (+) или опущен
    flutter: float = 0.0            # фаза трепета гребня
    flutter_amp: float = 0.6
    links: bool = True              # ветер от плеч к кулакам


def _mix(a, b, t):
    if isinstance(a, bool):
        return a if t < 0.5 else b
    if isinstance(a, tuple):
        return tuple(_mix(x, y, t) for x, y in zip(a, b))
    return a + (b - a) * t


def blend(a, b, t):
    return Pose(**{f.name: _mix(getattr(a, f.name), getattr(b, f.name), t) for f in fields(Pose)})


def upper(pose, point):
    """Точка торса в покое -> точка модели: подъём, поворот и наклон вокруг пояса."""
    x, y, z = point
    pivot = 19.0
    y += pose.lift
    cy, sy = math.cos(pose.yaw), math.sin(pose.yaw)
    x, z = x * cy - z * sy, x * sy + z * cy
    cl, sl = math.cos(pose.lean), math.sin(pose.lean)
    dy = y - pivot
    return (x * cl + dy * sl, pivot - x * sl + dy * cl, z)


def torso(sc, pose, mat=BODY):
    """Торс, голова, гребень и кулаки; mat=HIDDEN — только чтобы закрывать смерч."""
    up = lambda point: upper(pose, point)
    head = lambda point: up(_add(point, pose.head))
    sc.sphere(up(BELLY[0]), BELLY[1], mat)
    sc.sphere(up(CHEST[0]), CHEST[1], mat)
    for side in (1, -1):
        center, r = SHOULDER
        sc.sphere(up((center[0], center[1], center[2] * side)), r, mat)
    sc.chain([up((0.8, 27.0, 0.0)), head((1.4, 29.0, 0.0))], 2.2, 2.2, mat, steps=4)
    sc.sphere(head(HEAD[0]), HEAD[1], mat)
    # Гребень-поток: от темени назад, хвост треплет ветер.
    base = [(1.2, 33.6, 0.0), (-2.2, 35.0, 0.0), (-5.8, 34.4, 0.0), (-9.0, 32.0, 0.0)]
    pts = [head(base[0])]
    for k, (x, y, z) in enumerate(base[1:], start=1):
        t = k / (len(base) - 1)
        x = base[0][0] + (x - base[0][0]) * pose.crest
        y += pose.crest_lift * t + pose.flutter_amp * t * math.sin(TAU * pose.flutter + k * 1.3)
        z += pose.flutter_amp * 0.6 * t * math.sin(TAU * pose.flutter + k * 1.3 + 1.7)
        pts.append(head((x, y, z)))
    sc.chain(pts, 2.6, 0.9, mat, steps=18)
    if mat == HIDDEN:
        return
    sc.sphere(pose.fist_r, pose.r_r, BODY)
    sc.sphere(pose.fist_l, pose.r_l, BODY)
    # Блик-поток по груди.
    for k in range(7):
        a = (k / 6 - 0.5) * 1.6
        cx, cy, cz = CHEST[0]
        sc.glow_at(up((cx + CHEST[1] * math.cos(a), cy + 0.8 - 0.6 * abs(a), CHEST[1] * math.sin(a))),
                   RAMP[3], tol=1.0)
    if pose.links:
        # Ветер от плеча к кулаку — пунктир в воздухе.
        for side, fist, r in ((1, pose.fist_r, pose.r_r), (-1, pose.fist_l, pose.r_l)):
            shoulder = up((0.4, 25.0, 6.6 * side))
            span = math.dist(shoulder, fist) - r
            if span < 2.5:
                continue
            for k in range(1, 4):
                t = k / 4 * span / (span + r)
                p = _add(shoulder, _add(fist, shoulder, -1), t)
                sc.dot((p[0], p[1] + 1.2 * math.sin(math.pi * t), p[2]), RAMP[3] if side > 0 else RAMP[2])


# ------------------------------------------------------------- смерч


def funnel_axis(p, trail, sweep, length, sway):
    """Ось смерча от шеи к кончику. trail — куда тянется хвост (единичный вектор на
    земле, в координатах модели); sweep — насколько далеко, length — какая доля высоты
    до земли, sway — кончик описывает круг."""
    pts = []
    n = 5
    for k in range(n + 1):
        t = k / n
        bend = t ** 1.6
        x = trail[0] * sweep * 8.5 * bend + sway * t * math.cos(TAU * p + k * 0.9)
        z = trail[2] * sweep * 8.5 * bend + sway * t * math.sin(TAU * p + k * 0.9)
        y = NECK[1] - (NECK[1] - 0.8) * length * t
        pts.append((NECK[0] + x, y, NECK[2] + z))
    return pts


def funnel(sc, axis, thick, p, spin, mat=WIND):
    """Смерч по оси и полосы, огибающие его (видна только передняя сторона)."""
    r0, r1 = FUNNEL_R0 * thick, FUNNEL_R1
    sc.chain(axis, r0, r1, mat, steps=30)
    if mat == HIDDEN:
        return
    turns = 2.3
    for strand in range(2):
        for i in range(70):
            t = 0.06 + 0.9 * i / 69
            c = sample3(axis, t)
            d = _unit(_add(sample3(axis, min(t + 0.03, 1.0)), c, -1))
            n1 = _unit(_cross(d, (0.0, 0.0, 1.0))) if abs(d[2]) < 0.9 else _unit(_cross(d, (1.0, 0.0, 0.0)))
            n2 = _cross(d, n1)
            th = TAU * (turns * t - p * spin + strand / 2)
            r = (r0 + (r1 - r0) * t) * 0.98
            point = _add(_add(c, n1, r * math.cos(th)), n2, r * math.sin(th))
            sc.glow_at(point, RAMP[4] if t < 0.25 and strand == 0 else RAMP[3], tol=0.9)


def ring(sc, center, rx, rz, phase, span=1.3, segs=2, tone=4):
    """Вращающиеся дуги кольца ветра вокруг смерча — на высоте центра."""
    for s in range(segs):
        a0 = TAU * (phase + s / segs)
        for i in range(16):
            a = a0 + span * i / 15
            t = tone - (1 if i > 11 else 0)
            sc.dot((center[0] + rx * math.cos(a), center[1], center[2] + rz * math.sin(a)), RAMP[t],
                   RAMP[t - 1])


WAYS = {"f": (1.0, 0.0, 0.0), "b": (-1.0, 0.0, 0.0), "r": (0.0, 0.0, 1.0), "l": (0.0, 0.0, -1.0)}
# Смерч по виду движения: sweep, length, sway, thick, spin.
FUNNEL = {
    "idle": (1.0, 0.95, 0.9, 1.0, 2),
    "move": (1.35, 0.94, 0.7, 1.0, 3),
    "fly": (1.9, 0.6, 0.5, 0.8, 3),
}


def vortex(view, name, i, hide=True):
    """Слой смерча: кадр i анимации name в ракурсе view."""
    sc = Scene(view)
    p = i / LOCO_FRAMES
    kind = name.split("_")[0]
    move = WAYS[name.split("_")[1]] if kind != "idle" else (1.0, 0.0, 0.0)
    trail = (-move[0], 0.0, -move[2])
    sweep, length, sway, thick, spin = FUNNEL[kind]
    axis = funnel_axis(p, trail, sweep, length, sway)
    funnel(sc, axis, thick, p, spin)
    tip = axis[-1]
    if kind == "idle":
        ring(sc, sample3(axis, 0.5), 9.5, 9.5, p, span=1.0, tone=3)
        ring(sc, (tip[0], 0.6, tip[2]), 4.5, 4.5, p * 2, span=1.2, tone=3)
    elif kind == "move":
        ring(sc, _add(sample3(axis, 0.42), trail, 1.5), 9.5, 9.5, p * 1.5, span=1.0, tone=3)
        # Пыль срывается с кончика и летит назад.
        for k in range(3):
            q = (p * 2 + k / 3) % 1.0
            sc.dot(_add((tip[0], 0.6 + q * 4.0, tip[2]), trail, 2.0 + q * 9.0), RAMP[3 if q < 0.5 else 2])
    else:
        ring(sc, _add(sample3(axis, 0.4), trail, 2.0), 8.5, 8.5, p * 2, span=0.9, tone=3)
        # Встречный ветер: штрихи бегут назад от тела.
        for k, (h, shift) in enumerate(((10.0, 0.0), (22.0, 0.35), (30.0, 0.7))):
            q = (p * 2 + shift) % 1.0
            start = _add((0.0, h, 0.0), trail, 9.0 + q * 6.0)
            for j in range(4):
                sc.dot(_add(start, trail, j * 1.6), RAMP[3 if j < 2 else 2])
    # Смерч рисуется целиком, и под торсом тоже: торс качается над ним и клонится, и
    # вырезанное под ним просвечивало бы фоном. Под торсом нет только контура.
    return sc.render(torso_silhouette(view) if hide else None)


_SILHOUETTES = {}


def torso_silhouette(view):
    """Где в ракурсе view торс в покое — крупная сетка."""
    if view not in _SILHOUETTES:
        sc = Scene(view)
        torso(sc, IDLE_REST, HIDDEN)
        _SILHOUETTES[view] = (sc.mat > 0).reshape(H, K, W, K).sum(axis=(1, 3)) >= 2
    return _SILHOUETTES[view]


# ------------------------------------------------------------- торс: локомоция


def idle_pose(p):
    """Ожидание: голова и кулаки покачиваются со своими фазами, гребень треплет ветер."""
    head = wave(p, 0.1, 0.5)
    return Pose(head=(0.0, head, 0.0),
                fist_r=(7.5, 20.5 + wave(p, 0.0, 1.0), 8.5), fist_l=(-4.0, 21.0 + wave(p, 0.35, 1.0), -9.5),
                flutter=p)


IDLE_REST = idle_pose(0.0)


def move_pose(p):
    """Вперёд: клонится, кулаки ходят навстречу друг другу, гребень длиннее."""
    swing = wave(p, 0.0, 1.8)
    return Pose(lean=0.18, head=(0.6, wave(p * 2, 0.1, 0.3), 0.0),
                fist_r=(7.0 + swing, 20.0 + wave(p * 2, 0.0, 0.6), 8.8),
                fist_l=(-3.5 - swing, 20.5 + wave(p * 2, 0.3, 0.6), -9.6),
                crest=1.2, crest_lift=0.4, flutter=p * 2, flutter_amp=0.7)


def fly_pose(p):
    """Полёт: лёг на ветер, кулаки отведены назад и вниз, гребень вытянут потоком."""
    return Pose(lean=0.38, lift=0.5, head=(1.0, -0.3, 0.0),
                fist_r=(4.0, 18.0 + wave(p, 0.0, 0.6), 9.5), fist_l=(-7.0, 19.0 + wave(p, 0.4, 0.6), -9.0),
                crest=1.45, crest_lift=1.2, flutter=p * 2, flutter_amp=0.5)


# ------------------------------------------------------------- торс: атаки


def puff(sc, center, r, count, phase, tone=4):
    """Кольцо порыва поперёк удара (в плоскости YZ) — сгусток ветра срывается с кулака."""
    for k in range(count):
        a = TAU * (k / count + phase)
        sc.dot((center[0], center[1] + r * math.cos(a), center[2] + r * math.sin(a)), RAMP[tone])


def arc(sc, center, radius, a0, a1, y, tone=4, steps=22):
    """Горизонтальная дуга ветра вокруг center от угла a0 до a1 (рад, 0 — вперёд, + — вправо)."""
    for k in range(steps):
        a = a0 + (a1 - a0) * k / (steps - 1)
        t = tone - (1 if k in (0, steps - 1) else 0)
        sc.dot((center[0] + radius * math.cos(a), y, center[2] + radius * math.sin(a)), RAMP[t])


def trail(sc, pts, tone=3, steps=12):
    """След кулака в воздухе."""
    for k in range(steps):
        sc.dot(sample3(pts, k / (steps - 1)), RAMP[tone if k > steps // 3 else tone - 1])


# ЛКМ: короткий тычок правым кулаком, с костяшек срывается порыв.
PRIMARY = [
    (replace(IDLE_REST, yaw=0.25, fist_r=(3.5, 21.0, 8.0), links=False), None),
    (replace(IDLE_REST, yaw=-0.3, lean=0.1, head=(0.6, 0.0, 0.0), fist_r=(14.0, 23.0, 3.0), crest=1.15,
             links=False), lambda sc: (puff(sc, (17.5, 23.0, 3.0), 2.6, 8, 0.0), sc.dot((20.5, 23.0, 3.0), RAMP[4]))),
    (replace(IDLE_REST, yaw=-0.12, fist_r=(10.5, 22.0, 6.0), flutter=0.6),
     lambda sc: puff(sc, (19.5, 23.0, 3.0), 3.6, 6, 0.1, 3)),
]

# ПКМ: широкий мах правым кулаком сверху вниз-вперёд — волна срывается дугой.
WAVE_UP = replace(IDLE_REST, lean=-0.12, yaw=0.3, head=(-0.4, 0.3, 0.0), fist_r=(1.5, 35.0, 7.0),
                  fist_l=(-5.0, 20.0, -9.0), links=False)
WAVE = [
    (WAVE_UP, None),
    (replace(WAVE_UP, yaw=0.15, fist_r=(7.0, 33.0, 6.0), flutter=0.2),
     lambda sc: trail(sc, [(0.0, 36.5, 7.0), (4.0, 36.0, 6.5), (7.5, 34.0, 6.0)], 4)),
    (replace(IDLE_REST, lean=0.22, yaw=-0.25, head=(0.8, -0.3, 0.0), fist_r=(13.5, 21.0, 2.5),
             fist_l=(-5.5, 20.5, -9.0), crest=1.3, crest_lift=0.6, flutter=0.4, links=False),
     lambda sc: (trail(sc, [(4.0, 36.0, 6.5), (11.0, 30.0, 4.5), (14.5, 24.0, 3.0)], 3),
                 arc(sc, (0.0, 0.0, 0.0), 15.0, -0.9, 0.9, 21.0, 4))),
    (replace(IDLE_REST, lean=0.2, yaw=-0.2, fist_r=(13.0, 19.5, 3.0), fist_l=(-5.0, 20.5, -9.0),
             crest=1.25, crest_lift=0.5, flutter=0.6, links=False),
     lambda sc: arc(sc, (0.0, 0.0, 0.0), 19.0, -1.0, 1.0, 20.0, 3, steps=26)),
    (replace(IDLE_REST, lean=0.08, fist_r=(10.0, 20.0, 5.5), flutter=0.8),
     lambda sc: arc(sc, (0.0, 0.0, 0.0), 22.0, -0.8, 0.8, 19.0, 2, steps=12)),
    (replace(IDLE_REST, fist_r=(8.5, 20.5, 7.5), flutter=1.0), None),
]

# R: кулаки взмывают над головой и собирают вихрь, потом вместе сжимают его вперёд.
COMP_UP = replace(IDLE_REST, lean=-0.15, head=(-0.3, 0.4, 0.0), fist_r=(1.5, 36.5, 4.5),
                  fist_l=(1.0, 36.5, -4.5), links=False)
COMP_PUSH = replace(IDLE_REST, lean=0.25, head=(0.8, -0.2, 0.0), fist_r=(14.0, 24.0, 2.6),
                    fist_l=(13.5, 24.0, -2.6), r_r=2.9, r_l=2.8, crest=1.3, crest_lift=0.6, links=False)
COMPRESSION = [
    (replace(IDLE_REST, fist_r=(6.5, 25.0, 8.0), fist_l=(2.0, 25.0, -8.5), links=False), None),
    (replace(blend(IDLE_REST, COMP_UP, 0.6), flutter=0.15),
     lambda sc: ring(sc, (1.0, 37.0, 0.0), 8.0, 8.0, 0.1, span=1.6, tone=3)),
    (replace(COMP_UP, flutter=0.3), lambda sc: ring(sc, (1.0, 40.5, 0.0), 6.0, 6.0, 0.45, span=1.8, tone=4)),
    (replace(blend(COMP_UP, COMP_PUSH, 0.45), flutter=0.5),
     lambda sc: trail(sc, [(1.0, 41.0, 0.0), (7.0, 38.0, 0.0), (12.0, 31.0, 0.0)], 3)),
    (replace(COMP_PUSH, flutter=0.7), lambda sc: (puff(sc, (18.5, 24.0, 0.0), 3.0, 10, 0.0),
                                                  sc.dot((21.5, 24.0, 0.0), RAMP[4]))),
    (replace(COMP_PUSH, fist_r=(13.5, 24.0, 2.4), fist_l=(13.0, 24.0, -2.4), flutter=0.85),
     lambda sc: puff(sc, (19.0, 24.0, 0.0), 1.8, 6, 0.25)),
    (replace(blend(COMP_PUSH, IDLE_REST, 0.7), flutter=1.0), None),
]

ATTACKS = {"attack_primary": PRIMARY, "attack_wave": WAVE, "attack_compression": COMPRESSION}
LOCO = {"idle": idle_pose, "move": move_pose, "fly": fly_pose}


def torso_frame(view, name, i, hide=True):
    """Слой торса: кадр i анимации name в ракурсе view."""
    sc = Scene(view)
    if hide:
        # Верх смерча закрывает дальний кулак и тянет свет без контура на шве.
        funnel(sc, funnel_axis(0.0, (-1.0, 0.0, 0.0), 0.45, 0.35, 0.0), 1.0, 0.0, 0, HIDDEN)
    if name in LOCO:
        torso(sc, LOCO[name](i / LOCO_FRAMES))
    else:
        pose, effect = ATTACKS[name][i]
        torso(sc, pose)
        if effect is not None:
            effect(sc)
    return sc.render()


# ------------------------------------------------------------- вывод


def layer_frame(layer, name, view, i):
    return vortex(view, name, i) if layer == "vortex" else torso_frame(view, name, i)


def sheet(layer, name):
    """Строка — ракурс, столбец — кадр."""
    count = frames_of(name)
    img = Image.new("RGBA", (W * count, H * VIEWS))
    for view in range(VIEWS):
        for i in range(count):
            img.paste(layer_frame(layer, name, view, i), (i * W, view * H))
    return img


def _uid_attr(path: Path) -> str:
    """` uid="uid://..."` из первой строки с uid в файле (пусто, если его нет)."""
    if not path.exists():
        return ""
    match = re.search(r'uid="(uid://[a-z0-9]+)"', path.read_text())
    return f' uid="{match.group(1)}"' if match else ""


def write_frames_tres(layer, names):
    """SpriteFrames слоя: <имя>_<ракурс> для каждой анимации. uid ресурса сохраняется —
    сцена игрока ссылается на него."""
    path = OUT_DIR / ("player_%s_frames.tres" % layer)
    lines, subs, anims = [], [], []
    for k, name in enumerate(names):
        lines.append('[ext_resource type="Texture2D" path="%s/%s_%s.png" id="%d_%s"]'
                     % (RES_DIR, layer, name, k + 1, name))
        for view in range(VIEWS):
            frames = []
            for i in range(frames_of(name)):
                sub = "AtlasTexture_%s_%d_%d" % (name, view, i)
                subs += ['[sub_resource type="AtlasTexture" id="%s"]' % sub,
                         'atlas = ExtResource("%d_%s")' % (k + 1, name),
                         "region = Rect2(%d, %d, %d, %d)" % (i * W, view * H, W, H), ""]
                frames.append('{\n"duration": 1.0,\n"texture": SubResource("%s")\n}' % sub)
            anims.append('{\n"frames": [%s],\n"loop": %s,\n"name": &"%s_%d",\n"speed": %.1f\n}'
                         % (",\n".join(frames), "true" if loops(name) else "false", name, view, fps_of(name)))
    total = len(names) + sum(frames_of(name) for name in names) * VIEWS + 1
    text = ['[gd_resource type="SpriteFrames" load_steps=%d format=3%s]' % (total, _uid_attr(path)), ""]
    text += lines + [""] + subs + ["[resource]", "animations = [%s]" % ", ".join(anims)]
    path.write_text("\n".join(text) + "\n")


def composite(view, vortex_name, torso_name, i, j=None):
    """Оба слоя вместе, как в игре: смерч снизу, торс поверх."""
    img = vortex(view, vortex_name, i % LOCO_FRAMES)
    img.alpha_composite(torso_frame(view, torso_name, i if j is None else j))
    return img


PREVIEW = {
    "idle": ("idle", "idle"), "move_f": ("move_f", "move"), "move_b": ("move_b", "idle"),
    "move_r": ("move_r", "idle"), "fly_f": ("fly_f", "fly"), "fly_b": ("fly_b", "idle"),
    "attack_primary": ("idle", "attack_primary"), "attack_wave": ("idle", "attack_wave"),
    "attack_compression": ("idle", "attack_compression"),
}


def write_preview(path, views=(0, 3, 6, 9, 12, 18), names=None):
    """Кадры каждой анимации в нескольких ракурсах, оба слоя вместе, крупно, на траве."""
    names = names or list(PREVIEW)
    cols = max(frames_of(PREVIEW[name][1]) for name in names)
    rows = [(name, view) for name in names for view in views]
    img = Image.new("RGBA", ((W + 2) * cols, (H + 2) * len(rows)), (112, 136, 92, 255))
    for r, (name, view) in enumerate(rows):
        vortex_name, torso_name = PREVIEW[name]
        for i in range(frames_of(torso_name)):
            img.alpha_composite(composite(view, vortex_name, torso_name, i), (i * (W + 2) + 1, r * (H + 2) + 1))
    img.resize((img.width * 4, img.height * 4), Image.NEAREST).save(path)


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    if "--preview-only" in sys.argv:
        only = [a.split("=", 1)[1] for a in sys.argv if a.startswith("--anims=")]
        views = [a.split("=", 1)[1] for a in sys.argv if a.startswith("--views=")]
        write_preview(sys.argv[sys.argv.index("--preview-only") + 1],
                      views=tuple(int(v) for v in views[0].split(",")) if views else (0, 3, 6, 9, 12, 18),
                      names=only[0].split(",") if only else None)
        return
    for layer, names in (("vortex", VORTEX_ANIMS), ("torso", TORSO_ANIMS)):
        for name in names:
            sheet(layer, name).save(OUT_DIR / ("%s_%s.png" % (layer, name)))
        write_frames_tres(layer, names)
    if "--preview" in sys.argv:
        write_preview(sys.argv[sys.argv.index("--preview") + 1])
    print("wrote", OUT_DIR)


if __name__ == "__main__":
    main()
