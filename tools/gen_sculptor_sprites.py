"""Генератор спрайтов Ваятеля — земляного Странника (GDD §2.4).

Каменный титан: высокий и стройный воин, деревянный каркас в каменных латах. Длинные
ноги в каменных поножах (колени и бёдра — живое дерево), узкая деревянная талия, каменный
нагрудник и широкие наплечники с мхом, голова-шлем с гребнем и щелью, в которой горят
зелёные глаза. Длинный двуручный молот: рукоять-корень и тяжёлый каменный боёк; в покое
и на ходу он лежит на правом плече.

Модель объёмная, как у Пожирателя (gen_devourer_sprites.py): шары и цепочки шаров в
координатах персонажа, каждый кадр в VIEWS ракурсах (поворот вокруг вертикали и вид
игры сверху под углом: глубина по земле сжата в GROUND_SQUASH раз), z-буфер, свет по
нормалям шаров, 5-тоновые рампы материалов, крупный пиксель (пиксель спрайта = блок
2x2 дизайн-единиц), контур. Мох, глаза и швы лат — точки на поверхности: видны, только
если их ничто не закрывает. Ноги и руки ставятся обратной кинематикой (ik()): поза задаёт
ступни и кисти, колени и локти находятся сами — так шаг всегда читается.

Координаты модели — дизайн-единицы (2 = пиксель спрайта): X — вперёд, Y — вверх от
земли, Z — вправо от персонажа. Ракурс v смотрит на земле под углом 360 / VIEWS * v от
«вправо по экрану» по часовой стрелке (VIEWS / 4 — вниз, к камере). Зеркал нет.

Анимации (кадры и скорость — FRAMES, FPS; NelvarSculptorBody знает их же):
  idle     ожидание: стоит широко и твёрдо, дышит, молот на плече
  move     шаг: длинные шаги, таз качается, плечи идут против ног, левая рука машет
  hammer   Молот (ЛКМ): двумя руками замах за голову, удар вниз перед собой на 5-м
           кадре (0.33 с), выпад правой ногой
  spikes   Гряда шипов (ПКМ): припадает на колено и бьёт ладонью в землю на 4-м кадре
  roots    Корни (Shift): левая рука тянет корни из земли снизу вверх
  palisade Частокол (R), стойка: широко встаёт, молот вертикально над головой (держит
           последний кадр)
  palisade_release  вбивает молот в землю перед собой
  hurt     отдача от удара
  death    колени подламываются, падает вперёд и рассыпается грудой камня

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
TAU = math.tau
LIGHT = np.array([-0.55, -0.75, 0.55])
LIGHT = LIGHT / np.linalg.norm(LIGHT)

# Дерево каркаса: тёмное, тёплое.
WOOD_RAMP = [(30, 20, 16), (52, 34, 24), (80, 54, 36), (112, 80, 52), (148, 112, 74)]
# Латы: тёплый серый камень.
STONE_RAMP = [(40, 40, 42), (70, 68, 66), (106, 102, 94), (150, 142, 126), (198, 188, 164)]
# Боёк молота — тёмный плотный камень.
HAMMER_RAMP = [(30, 30, 36), (52, 52, 60), (82, 82, 88), (120, 118, 118), (164, 160, 150)]
OUTLINE = (14, 12, 10)
MOSS = [(52, 84, 36), (84, 124, 50), (128, 168, 72)]
EYE_CORE, EYE_GLOW = (226, 255, 168), (138, 208, 92)
SEAM = (30, 30, 30)
SLIT = (12, 12, 10)

WOOD, STONE, HAMMER = 1, 2, 3
MATERIALS = (WOOD, STONE, HAMMER)
RAMPS = {WOOD: WOOD_RAMP, STONE: STONE_RAMP, HAMMER: HAMMER_RAMP}

# Кости: бедро и голень, плечо и предплечье; рукоять молота.
THIGH, SHIN = 10.5, 10.5
UPPER, FORE = 8.5, 8.5
HAFT = 18.0
# Таз в покое.
PELVIS = 22.0
HEAD_R, HEAD_HALF = 3.6, 4.6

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
        self.glow = {}
        self.core = self.project((0.0, 30.0, 0.0))[2]

    def project(self, point):
        x, y, z = point
        east = x * self.c - z * self.s
        south = x * self.s + z * self.c
        return CX + east, GROUND - y + GROUND_SQUASH * south, 0.87 * south + 0.5 * y

    def sphere(self, center, r, mat):
        sx, sy, d = self.project(center)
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
        self.far[region][win] = d < self.core - 6.0

    def chain(self, pts, r0, r1, mat, steps=None):
        if steps is None:
            steps = max(int(sum(_len(_sub(b, a)) for a, b in zip(pts, pts[1:])) / 0.9), 2)
        for i in range(steps + 1):
            t = i / steps
            self.sphere(sample3(pts, t), r0 + (r1 - r0) * t, mat)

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
            light = self.val[block].ravel()[own].mean()
            tone = 1 if light < 0.2 else 2 if light < 0.58 else 3
            if self.far[block].ravel()[own].mean() > 0.5:
                tone -= 1
            tones[y, x] = tone

        def inside(x, y):
            return 0 <= x < W and 0 <= y < H and union[y, x]

        img = Image.new("RGBA", (W, H))
        px = img.load()
        for y, x in zip(ys, xs):
            tone = tones[y, x]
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
        return img


# ------------------------------------------------------------- модель


@dataclass
class Pose:
    """Поза модели. Торс, плечи и голова заданы в покое и поворачиваются вокруг таза
    (upper()); ступни, кисть правой руки и рукоять — сразу в координатах модели; колени и
    локти находит ik()."""
    lift: float = 0.0              # таз выше (+) или ниже: присед, выпад
    lean: float = 0.0              # наклон торса вперёд вокруг таза, рад
    yaw: float = 0.0               # поворот торса: + уводит правое плечо назад
    hips: float = 0.0              # поворот таза (ноги остаются, где стоят)
    head: tuple = (0.0, 0.0, 0.0)  # сдвиг головы от покоя
    foot_r: tuple = (0.5, 0.0, 5.0)
    foot_l: tuple = (-0.5, 0.0, -5.0)
    hand_r: tuple = (5.5, 31.0, 7.0)
    # Куда смотрит рукоять от правой кисти (к бойку): в покое молот лежит на плече.
    haft: tuple = (-0.5, 0.85, 0.12)
    # Левая кисть на рукояти: столько единиц от правой вдоль неё; < 0 — рука свободна.
    grip: float = -1.0
    hand_l: tuple = (1.5, 19.0, -9.0)
    open_l: float = 0.0            # 1 — левая ладонь раскрыта
    glow: float = 1.0              # глаза: 1 — горят, 0 — погасли
    crumble: float = 0.0           # смерть: вокруг оседают обломки


def _mix(a, b, t):
    if isinstance(a, tuple):
        return tuple(_mix(x, y, t) for x, y in zip(a, b))
    return a + (b - a) * t


def blend(a, b, t):
    return Pose(**{f.name: _mix(getattr(a, f.name), getattr(b, f.name), t) for f in fields(Pose)})


def upper(pose, point, twist=None):
    """Точка торса в покое -> точка модели: подъём, поворот и наклон вокруг таза."""
    x, y, z = point
    pivot = PELVIS + pose.lift
    y += pose.lift
    yaw = pose.yaw if twist is None else twist
    cy, sy = math.cos(yaw), math.sin(yaw)
    x, z = x * cy - z * sy, x * sy + z * cy
    cl, sl = math.cos(pose.lean), math.sin(pose.lean)
    dy = y - pivot
    return (x * cl + dy * sl, pivot - x * sl + dy * cl, z)


def hammer(pose):
    """Боёк: центр, ось бойка (поперёк рукояти, в плоскости замаха), направление рукояти."""
    d = _unit(pose.haft)
    side = (0.0, 0.0, 1.0) if abs(d[2]) < 0.9 else (1.0, 0.0, 0.0)
    axis = _unit(_cross(d, side))
    return _add(pose.hand_r, d, HAFT), axis, d


def figure(view, pose, p):
    """Ваятель в позе `pose`; p — фаза мелкой жизни (0..1)."""
    sc = Scene(view)
    up = lambda point: upper(pose, point)
    hip_turn = lambda point: upper(replace(pose, lean=0.0), point, pose.hips)
    head = lambda point: up(_add(point, pose.head))

    # Ноги: бедро от таза, колено вперёд (ik), голень в поножах, сапог.
    for side, foot in ((1, pose.foot_r), (-1, pose.foot_l)):
        hip = hip_turn((0.0, PELVIS - 1.0, 3.8 * side))
        ankle_target = _add(foot, (0.0, 2.6, 0.0))
        knee, ankle = ik(hip, ankle_target, THIGH, SHIN, (1.0, 0.0, 0.25 * side))
        sc.chain([hip, knee], 2.3, 2.1, WOOD)
        sc.sphere(_lerp(hip, knee, 0.45), 2.8, STONE)
        sc.sphere(knee, 2.4, STONE)
        sc.chain([knee, ankle], 2.4, 2.0, STONE)
        heel = _add(ankle, (-1.2, -1.0, 0.0))
        toe = _add(ankle, (3.4, -1.6, 0.0))
        sc.chain([heel, ankle, toe], 2.2, 1.8, STONE)

    # Таз — каменные набедренники; талия — дерево; грудь, спина, нагрудник.
    sc.sphere(hip_turn((0.0, PELVIS + 0.5, 0.0)), 4.2, STONE)
    for side in (1, -1):
        sc.sphere(hip_turn((0.8, PELVIS - 1.2, 3.2 * side)), 2.6, STONE)
    sc.chain([up((0.0, PELVIS + 2.0, 0.0)), up((0.3, 28.5, 0.0))], 3.0, 3.4, WOOD)
    sc.sphere(up((0.6, 32.5, 0.0)), 5.4, STONE)
    sc.sphere(up((-1.6, 34.0, 0.0)), 4.8, STONE)
    for z in (-2.6, 0.0, 2.6):
        sc.sphere(up((4.2, 32.0 - abs(z) * 0.3, z)), 2.6, STONE)
    # Наплечники: широкие, ступенями.
    for side in (1, -1):
        sc.sphere(up((-0.3, 37.6, 7.6 * side)), 3.6, STONE)
        sc.sphere(up((-0.3, 35.6, 9.4 * side)), 2.6, STONE)
    # Шея и голова-шлем с гребнем.
    sc.chain([up((0.4, 37.0, 0.0)), head((1.2, 40.5, 0.0))], 1.6, 1.6, WOOD)
    sc.sphere(head((1.6, 43.0, 0.0)), HEAD_R, STONE)
    sc.sphere(head((3.0, 41.6, 0.0)), 2.3, STONE)
    sc.chain([head((3.8, 45.4, 0.0)), head((1.0, 47.6, 0.0)), head((-2.6, 47.0, 0.0)), head((-4.4, 44.6, 0.0))],
             1.1, 0.8, STONE)

    # Правая рука держит молот; левая — свободна или тоже на рукояти.
    center, axis, d = hammer(pose)
    hand_l = _add(pose.hand_r, d, pose.grip) if pose.grip >= 0.0 else pose.hand_l
    for side, hand in ((1, pose.hand_r), (-1, hand_l)):
        shoulder = up((0.0, 36.0, 7.2 * side))
        elbow, wrist = ik(shoulder, hand, UPPER, FORE, (-0.6, -0.4, 1.0 * side))
        sc.chain([shoulder, elbow], 2.0, 1.9, WOOD)
        sc.sphere(elbow, 2.0, WOOD)
        sc.chain([elbow, wrist], 2.3, 2.0, STONE)
        sc.sphere(wrist, 2.3, STONE)
        if side == -1 and pose.open_l > 0.5 and pose.grip < 0.0:
            reach = _unit(_sub(wrist, elbow))
            for k in range(3):
                spread = _unit(_add(reach, (0.0, 0.0, (k - 1) * 0.5)))
                sc.chain([_add(wrist, spread, 1.8), _add(wrist, spread, 4.0)], 0.8, 0.6, WOOD, steps=4)

    # Молот: рукоять-корень и каменный боёк.
    sc.chain([_add(pose.hand_r, d, -2.5), pose.hand_r, center], 1.1, 1.1, WOOD)
    sc.chain([_add(center, axis, -HEAD_HALF), center, _add(center, axis, HEAD_HALF)], HEAD_R, HEAD_R, HAMMER,
             steps=10)
    for end in (-1, 1):
        sc.sphere(_add(center, axis, end * (HEAD_HALF + 0.8)), HEAD_R * 0.8, HAMMER)

    # Смерть: вокруг оседают обломки.
    if pose.crumble > 0.05:
        for k in range(8):
            a = k * 2.4 + 0.5
            dist = 6.0 + 8.0 * pose.crumble * (0.6 + 0.4 * math.sin(k * 1.7))
            size = 1.4 + 1.2 * ((k * 37) % 5) / 5
            sc.sphere((4.0 + math.cos(a) * dist, size * 0.6, math.sin(a) * dist),
                      size * min(pose.crumble * 1.5, 1.0), STONE if k % 3 else WOOD)

    _details(sc, pose, up, head, center, axis, d, p)
    return sc.render()


def _surface(center, r, az, el):
    a, e = math.radians(az), math.radians(el)
    return (center[0] + r * math.cos(e) * math.cos(a), center[1] + r * math.sin(e),
            center[2] + r * math.cos(e) * math.sin(a))


def _details(sc, pose, up, head, center, axis, d, p):
    # Мох по верху наплечников и гребню.
    for side in (1, -1):
        for k, (az, el) in enumerate(((0, 70), (90 * side, 60), (180, 65), (-40 * side, 55))):
            sc.glow_at(up(_surface((-0.3, 37.6, 7.6 * side), 3.6, az, el)), MOSS[1 + k % 2], tol=1.2)
    for k, t in enumerate((0.2, 0.5, 0.8)):
        sc.glow_at(head(sample3([(3.8, 45.4, 0.0), (1.0, 47.6, 0.0), (-2.6, 47.0, 0.0)], t)), MOSS[2 - k % 2], tol=1.0)
    # Шов нагрудника и трещина.
    for i in range(5):
        sc.glow_at(up((6.6, 34.0 - i * 1.0, 0.0)), SEAM, tol=1.0)
    for i in range(3):
        sc.glow_at(up((6.0 - i * 0.3, 31.0 - i * 0.9, 1.6 + i * 0.6)), SEAM, tol=1.0)
    # Щель шлема и глаза в ней.
    for k in (-1.8, -0.6, 0.6, 1.8):
        sc.glow_at(head((5.1, 43.4, k)), SLIT, tol=1.2)
    if pose.glow > 0.05:
        bright = pose.glow * (0.8 + 0.2 * math.sin(TAU * p))
        color = EYE_CORE if bright > 0.7 else EYE_GLOW if bright > 0.3 else MOSS[0]
        for side in (1, -1):
            sc.glow_at(head((5.2, 43.4, 1.2 * side)), color, tol=1.2)
    # Мох на бойке.
    for end in (-1, 1):
        sc.glow_at(_add(_add(center, axis, end * HEAD_HALF * 0.6), d, HEAD_R * 0.95), MOSS[1], tol=1.2)


# ------------------------------------------------------------- позы


def idle_pose(p):
    """Ожидание: стоит широко, грудь поднимается, вес чуть переходит с ноги на ногу,
    свободная рука отстаёт."""
    breath = wave(p, 0.0, 0.6)
    shift = wave(p, 0.25, 0.4)
    lag = wave(p, 0.12, 0.6)
    return Pose(lift=breath * 0.3 - 0.4, yaw=shift * 0.04, head=(0.0, breath * 0.25 - lag * 0.3, 0.0),
                foot_r=(1.0, 0.0, 5.6), foot_l=(-1.0, 0.0, -5.6),
                hand_r=(5.5, 31.0 + breath * 0.4, 7.0), haft=(-0.5, 0.85 + shift * 0.03, 0.12),
                hand_l=(1.5 + lag * 0.4, 18.5 + breath * 0.3, -9.0), glow=0.85 + 0.15 * math.cos(TAU * p))


REST = idle_pose(0.0)


def move_pose(p):
    """Шаг: две ступни за цикл, длинный шаг с подъёмом ступни; таз проседает на каждом
    шаге и поворачивается за ногой, плечи — против; левая рука машет против левой ноги."""
    phase = TAU * p
    stride = 7.0
    step = math.sin(phase)
    raise_r = max(0.0, math.cos(phase)) * 3.2
    raise_l = max(0.0, -math.cos(phase)) * 3.2
    bob = -abs(math.sin(phase)) * 1.2 + 0.4
    return replace(REST, lift=bob - 0.6, lean=0.12, yaw=0.1 * step, hips=-0.12 * step,
                   head=(0.4, 0.0, 0.0),
                   foot_r=(stride * step, raise_r, 4.6), foot_l=(-stride * step, raise_l, -4.6),
                   hand_r=(5.5 + 0.8 * step, 30.5 + bob * 0.6, 7.0), haft=(-0.5 + 0.04 * step, 0.85, 0.12),
                   hand_l=(1.5 + 6.0 * step, 19.0 + bob * 0.5 + 1.5 * abs(step), -8.8))


# Молот (ЛКМ): двумя руками за голову, удар вниз перед собой с выпадом правой ногой.
WIND = replace(REST, lean=-0.15, yaw=0.3, lift=0.2, head=(-0.4, 0.3, 0.0),
               hand_r=(-1.0, 41.0, 3.5), haft=(-0.6, 0.75, -0.1), grip=4.0,
               foot_r=(1.5, 0.0, 6.0), foot_l=(-1.5, 0.0, -6.0))
TOP = replace(WIND, lean=-0.22, lift=0.6, hand_r=(0.5, 44.0, 2.5), haft=(-0.92, 0.3, -0.1))
STRIKE = replace(REST, lean=0.45, yaw=-0.15, lift=-3.0, head=(1.0, -0.6, 0.0),
                 foot_r=(7.0, 0.0, 5.0), foot_l=(-5.0, 0.0, -5.5),
                 hand_r=(13.0, 16.0, 1.0), haft=(0.8, -0.6, -0.05), grip=3.5)


def hammer_pose(i):
    return [blend(REST, WIND, 0.5), WIND, TOP, replace(TOP, lift=0.9), STRIKE, replace(STRIKE, lift=-3.4),
            blend(STRIKE, REST, 0.35), blend(STRIKE, REST, 0.65), blend(STRIKE, REST, 0.9)][i]


# Гряда шипов (ПКМ): припадает на правое колено и бьёт левой ладонью в землю.
CROUCH = replace(REST, lean=0.35, lift=-5.0, head=(1.0, -0.6, 0.0),
                 foot_r=(-4.0, 0.0, 5.0), foot_l=(5.0, 0.0, -5.5),
                 hand_l=(9.0, 26.0, -7.0), open_l=1.0, hand_r=(5.0, 25.0, 7.5))
PALM = replace(CROUCH, lean=0.55, lift=-7.0, hand_l=(13.0, 2.5, -5.0))


def spikes_pose(i):
    return [blend(REST, CROUCH, 0.5), CROUCH, blend(CROUCH, PALM, 0.7), PALM, replace(PALM, lift=-7.4),
            blend(PALM, REST, 0.5), blend(PALM, REST, 0.85)][i]


# Корни (Shift): левая рука низко назад, потом с раскрытой ладонью тянет вверх-вперёд.
ROOT_LOW = replace(REST, lean=0.3, lift=-2.5, yaw=-0.2, hand_l=(-3.0, 8.0, -9.0), open_l=1.0,
                   foot_l=(3.0, 0.0, -6.0))
ROOT_PULL = replace(REST, lean=-0.1, lift=0.4, yaw=0.2, hand_l=(10.0, 32.0, -6.0), open_l=1.0,
                    head=(0.4, 0.4, 0.0), foot_l=(3.0, 0.0, -6.0))


def roots_pose(i):
    return [ROOT_LOW, blend(ROOT_LOW, ROOT_PULL, 0.55), ROOT_PULL, replace(ROOT_PULL, lift=0.7),
            blend(ROOT_PULL, REST, 0.5), blend(ROOT_PULL, REST, 0.85)][i]


# Частокол (R), стойка: ноги широко, присед, молот вертикально над головой.
STANCE = replace(REST, lift=-3.0, lean=-0.05, foot_r=(0.5, 0.0, 8.5), foot_l=(0.5, 0.0, -8.5),
                 head=(-0.3, 0.4, 0.0), hand_r=(2.5, 41.0, 1.2), haft=(0.06, 1.0, -0.05), grip=3.5, glow=1.0)
# Удар: молот вбит в землю перед собой.
SLAM = replace(STANCE, lift=-5.0, lean=0.5, head=(1.2, -0.8, 0.0), hand_r=(12.0, 20.0, 0.5),
               haft=(0.25, -1.0, -0.02), grip=3.5)


def palisade_pose(i):
    if i < 3:
        return blend(REST, STANCE, (0.35, 0.7, 1.0)[i])
    shake = (0.35, -0.35, 0.6)[i - 3]
    return replace(STANCE, lift=STANCE.lift + 0.2 * shake, head=_add(STANCE.head, (shake * 0.5, 0.0, 0.0)),
                   hand_r=_add(STANCE.hand_r, (0.0, 0.4 * (i - 2), 0.0)))


def palisade_release_pose(i):
    return [SLAM, replace(SLAM, lift=-5.6), SLAM, blend(SLAM, REST, 0.4), blend(SLAM, REST, 0.7),
            blend(SLAM, REST, 0.92)][i]


# Удар по Ваятелю (hurt): качнулся назад, голова откинута, свободная рука вскинута.
HURT = replace(REST, lean=-0.25, lift=0.3, yaw=0.2, head=(-1.0, 0.4, 0.0),
               hand_l=(-1.0, 33.0, -11.0), open_l=1.0, foot_l=(-3.0, 0.0, -6.0))


def hurt_pose(i):
    return [blend(REST, HURT, 0.85), HURT, blend(HURT, REST, 0.45), blend(HURT, REST, 0.8)][i]


# Смерть: шатается, колени подламываются, падает вперёд и рассыпается; глаза гаснут.
STAGGER = replace(HURT, lean=-0.3, lift=0.2, yaw=0.35, head=(-1.2, 0.3, 0.0))
KNEEL = replace(REST, lift=-10.0, lean=0.55, head=(0.8, -1.2, 0.0), foot_r=(-6.0, 0.0, 5.5), foot_l=(-6.5, 0.0, -5.5),
                hand_r=(9.0, 10.0, 7.0), haft=(0.95, -0.3, 0.1), hand_l=(8.0, 6.0, -8.0), glow=0.5)
HEAP = replace(KNEEL, lift=-16.0, lean=1.2, head=(0.0, -2.0, 0.0), foot_r=(-9.0, 0.0, 5.0), foot_l=(-9.5, 0.0, -5.0),
               hand_r=(12.0, 3.0, 9.0), haft=(0.98, -0.1, 0.15), hand_l=(12.0, 2.5, -8.0), glow=0.0, crumble=1.0)


def death_pose(i):
    if i < 3:
        return blend(REST, STAGGER, (0.6, 1.0, 1.0)[i])
    if i < 6:
        return blend(STAGGER, KNEEL, (i - 2) / 3)
    t = (i - 5) / 6
    return blend(KNEEL, HEAP, 1 - (1 - t) ** 2)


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
    return figure(view, POSES[name](i), (i * 0.27) % 1.0)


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
